{{ config(materialized='view', schema='mart') }}

SELECT
    listing_version_key,
    listing_id,
    uploaded_at,
    date_key,
    car_key,
    seller_key,
    location_key,
    latitude,
    longitude,
    listing_title,
    listing_url,
    main_image_url,
    image_urls,
    service_documents,
    regnbr_encrypted,
    vin_encrypted,
    listing_type_code,
    sales_form_code,
    sale_type,
    listing_flags,
    listing_labels,
    price,
    price_ex_vat,
    previous_price,
    price_change,
    price_change_pct,
    valid_price,
    mileage_mil,
    car_age,
    warranty_duration,
    driving_range,
    volume,
    source_file,
    valid_price_change
FROM {{ ref('fact_listing_versions') }}
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY listing_id
    ORDER BY
        uploaded_at DESC,
        TRY_STRPTIME(
            REGEXP_EXTRACT(
                source_file,
                '([0-9]{4}_[0-9]{2}_[0-9]{2})[.]jsonl[.]gz$',
                1
            ),
            '%Y_%m_%d'
        ) DESC NULLS LAST,
        source_file DESC
) = 1
