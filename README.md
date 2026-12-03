# Blocket Cars – End-to-End Data Engineering Pipeline

An end-to-end data engineering project that collects Swedish car listings from the Blocket API and automatically processes daily batches through each layer of a DuckDB data warehouse for analysis and BI.

The project demonstrates data ingestion, workflow orchestration, SQL transformations, dimensional modeling, data quality testing, and pseudonymization using best practices.

## 1. Tech Stack

| Technology | Purpose |
|---|---|
| Python | API integration and ETL |
| SQL | Data transformations (ELT) and analytics |
| Apache Airflow | Workflow orchestration and scheduling |
| Docker | Containerized development environment |
| DuckDB | Analytical data warehouse |
| dbt | SQL model maintenance, testing, and automated batch processing |


## 2. Analytics & KPIs

![Power BI report page 4](images/power-bi/power-bi-04.png)

![Power BI report page 3](images/power-bi/power-bi-03.png)

![Power BI report page 2](images/power-bi/power-bi-02.png)

![Power BI report page 1](images/power-bi/power-bi-01.png)

## 3. Architecture

The project separates API collection, file storage, warehouse transformations,
and analytical consumption. Python collects listing batches and dbt loads and
transforms them inside DuckDB. Airflow schedules ingestion in Docker. Each successful scheduled ingestion triggers dbt for the same batch date.
The Power BI Desktop report is shown in [Analytics & KPIs](#2-analytics--kpis).

```mermaid
flowchart TD
    API["Blocket API"] --> PY["Python ingestion"]
    PY --> FILES["Data/: daily JSONL gzip files"]

    subgraph warehouse ["DuckDB: datawarehouse/dwh.duckdb"]
        RAW["raw: incremental batch table"]
        STG["stg: cleaning and deduplication view"]
        INT["int: history views and geography table"]
        MART["mart: dimension and fact tables"]
        REF["reference: county geometries"]
        RAW --> STG --> INT --> MART
        REF --> INT
    end

    FILES --> RAW
    GEO["reference/counties_2026.geojson"] -->|One-time preparation| REF
    MART -. Reporting .-> BI["Power BI Desktop report"]

    subgraph orchestration ["Docker: Airflow orchestration"]
        ING["blocket_daily_dag: 15:00"]
        DBT["blocket_dbt_dag"]
        ING -->|Successful scheduled ingestion| DBT
        PG[("PostgreSQL: Airflow metadata")]
    end

    ING -. Runs .-> PY
    DBT -. Runs dbt build and tests .-> RAW
```


## 4. Data Pipeline

### Data Ingestion

- Fetches Swedish used-car listings using the Blocket API.
- Collects listing information across Swedish regions.
- Saves listing records as compressed JSONL after adding pseudonymized VIN and registration fields.
- Scheduled through Apache Airflow for daily execution.

### Data Transformation

Transformations are implemented with SQL and dbt.

| Layer | Responsibility |
|---|---|
| Raw | Preserve ingested data |
| Staging | Flatten, standardize, deduplicate, clean, and validate |
| Intermediate | Apply business rules and calculate new columns |
| Mart | Build a star schema for KPI analysis |

## 5. Data Warehouse Design

The analytical warehouse is stored in `datawarehouse/dwh.duckdb`. PostgreSQL is
used separately for Airflow metadata, not for the analytical models.

### Layers and Materialization

| Schema | Object | Materialization and responsibility |
|---|---|---|
| `raw` | `blocket_car_listings` | Incremental table retaining loaded batches; rerunning a non-empty file replaces rows with the same `source_file`. |
| `stg` | `stg_blocket_car_listings` | View that flattens nested fields, normalizes text, assigns types, and deduplicates observations. |
| `int` | `int_blocket_car_listing_versions` | View adding sale type, previous price, price changes, price validity, and car age. |
| `int` | `int_blocket_car_listing_geography` | Table adding county/region from coordinates; fully rebuilt when the model runs. |
| `mart` | Four dimensions and two facts | Four dimension tables and `fact_listing_versions` are rebuilt when their models run. The `fact_listing_latest` view selects the latest observation per listing. |
| `reference` | `region_geo_boundaries` | Prepared county geometry table used by the geography model. |
| `dbt_test__audit` | Saved test results | Latest result tables for tests configured with `store_failures=true`. |

Raw duplicates are preserved. Staging keeps one observation per
`(listing_id, uploaded_at, source_file)`. The same listing and publication
timestamp in different source files remain separate observations. If records
with the same three-field key have different values, the current deduplication
has no defined winner between them.

### Mart Star Schema

| Model | Grain: what one row represents | Key |
|---|---|---|
| `dim_car` | One distinct combination of make, series, model, specification, model year, transmission, fuel, and registration class. | `car_key` |
| `dim_seller` | One distinct combination of seller identity and descriptive attributes. | `seller_key` |
| `dim_location` | One distinct `(region, location)` combination. | `location_key` |
| `dim_date` | One calendar day between the earliest and latest publication dates, including days without observations. | `date_key` |
| `fact_listing_versions` | One listing observation per `(listing_id, uploaded_at, source_file)`. | `listing_version_key` |
| `fact_listing_latest` | One selected latest observation per `listing_id`. | `listing_id` is unique; the selected row retains its `listing_version_key`. |

```mermaid
erDiagram
    dim_car ||--o{ fact_listing_versions : car_key
    dim_seller ||--o{ fact_listing_versions : seller_key
    dim_location ||--o{ fact_listing_versions : location_key
    dim_date ||--o{ fact_listing_versions : date_key
```


## 6. Project Structure

```text
Datapipe/
|-- airflow/                        # Docker Compose and Airflow DAGs
|   |-- dags/
|   |   |-- blocket_daily.py
|   |   `-- blocket_dbt.py
|   |-- docker-compose.yaml
|   `-- Dockerfile
|-- datawarehouse/                  # Local DuckDB warehouse directory
|-- dbt/blocket_cars_pipeline/
|   |-- macros/
|   |-- models/
|   |   |-- raw/
|   |   |-- stg/
|   |   |-- int/
|   |   `-- mart/
|   |-- tests/                      # Raw and staging checks
|   |-- dbt_project.yml
|   |-- packages.yml
|   `-- profiles.yml
|-- images/power-bi/                # Four Power BI report screenshots
|-- reference/                      # County boundaries and import SQL
|-- src/                            # API ingestion, pseudonymization, and file output
|-- pyproject.toml
`-- README.md
```

The `Data/` batches, DuckDB database files, `.env` files, and configured output folders under `dbt/` and `airflow/` are excluded by `.gitignore`. The optional local historical reload script
`load_all_local_to_raw.sql` is also ignored and is not included in the repository.

## 7. Technical Design Decisions

### Why DuckDB?

DuckDB provides a free, local alternative to cloud-based OLAP databases.

### Why dbt?

dbt organizes SQL transformation logic, automates testing, and encourages a standardized pipeline structure.

### Why Apache Airflow?

Airflow provides workflow orchestration, scheduling, task dependencies, monitoring, and catchup runs after downtime.

### Why Dimensional Modeling?

A star schema simplifies analytical queries, supports BI tools, and separates measurable business events from descriptive attributes.

### Why Pseudonymize VINs and Registration Numbers?

VINs (chassis numbers) and registration numbers can be linked to individual vehicle owners. Pseudonymization reduces direct exposure of these identifiers while preserving the ability to match records for the same vehicle across batches.

## 8. Limitations

- Listing locations are entered by users and may be inaccurate. The region is derived from GPS coordinates and used as the authoritative region for each row.
- Data collection depends on the availability and structure of the external API.
- The 24-hour ingestion window can miss price changes on older listings. Tracking them would require fetching all active Blocket car listings daily, most with unchanged prices. The shorter window is more appropriate for running the pipeline on my personal computer.

## 9. Next Steps / Future Improvements

- Expand data quality checks.
- Add checks that listing locations fall within their assigned regions.
