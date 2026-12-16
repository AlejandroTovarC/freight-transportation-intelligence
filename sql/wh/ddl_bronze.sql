-- =========================================================
-- BRONZE LAYER: raw landing zone
-- Direct extraction from source (operational DB / CSVs), no transformation.
-- Every column is kept as text; only metadata columns are added.
-- =========================================================

\set ON_ERROR_STOP on
\echo '====== Bronze: Starting schema creation ======'

BEGIN;

CREATE SCHEMA IF NOT EXISTS bronze;

CREATE TABLE bronze.state (
    state_fips_id   text,
    state_abbr      text,
    state_name      text,
    census_region   text,
        census_division text,
    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.cfs_area (
    cfs_area_code text,
    state_fips    text,
    ma_code       text,
    area_name     text,
    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.facility (
    facility_id   text,
    facility_name text,
    facility_type text,
    cfs_area_code text,
    city          text,
    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.event_type (
    event_type_id text,
    event_code    text,
    event_name    text,
    is_exception  text,
    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.industry_sector (
    sector_code_id text,
    sector_name    text,
    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.customer (
    customer_id     text,
    customer_name   text,
    sector_code     text,
    hq_state_fips   text,
    customer_since  text,
    is_active       text,
    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.customer_profile_history (
    customer_id    TEXT,
    effective_from TEXT,
    effective_to   TEXT,
    segment        TEXT,
    credit_tier    TEXT,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.carrier (
    carrier_id     text,
    carrier_name   text,
    scac_code      text,
    carrier_type   text,
    safety_rating  text,
    is_active      text,
    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.transport_mode (
    mode_code_id text,
    mode_name    text,
    mode_group   text,
    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.carrier_mode (
    carrier_id   text,
    mode_code    text,
    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.carrier_rate (
    rate_id            text,
    carrier_id         text,
    mode_code          text,
    effective_from     text,
    effective_to       text,
    rate_per_mile      text,
    rate_per_cwt       text,
    min_charge         text,
    fuel_surcharge_pct text,
    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.sctg_commodity (
    sctg_code_id text,
    sctg_name    text,
    sctg_group   text,
    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.shipment (
    shipment_id             TEXT,
    cfs_shipment_id         TEXT,
    data_origin             TEXT,
    customer_id             TEXT,
    booked_at               TEXT,
    agreed_customer_charge  TEXT,
    sctg_code               TEXT,
    shipment_value          TEXT,
    shipment_weight         TEXT,
    dist_great_circle       TEXT,
    origin_facility_id      TEXT,
    dest_facility_id        TEXT,
    requested_delivery_date TEXT,
    carrier_id              TEXT,
    mode_code               TEXT,
    agreed_carrier_cost     TEXT,
    planned_pickup_at       TEXT,
    planned_delivery_at     TEXT,
    temp_controlled         TEXT,
    hazmat_code             TEXT,
    is_export               TEXT,
    export_country          TEXT,
    survey_weight           TEXT,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.shipment_event (
    event_id      TEXT,
    shipment_id   TEXT,
    event_type_id TEXT,
    event_ts      TEXT,
    facility_id   TEXT,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.invoice (
    invoice_id     TEXT,
    shipment_id    TEXT,
    invoice_number TEXT,
    invoice_date   TEXT,
    due_date       TEXT,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.invoice_line (
    invoice_id     TEXT,
    line_no        TEXT,
    charge_type_id TEXT,
    billed_amount  TEXT,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.charge_type (
    charge_type_id text,
    charge_code    text,
    charge_name    text,
    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE bronze.payment (
    payment_id     TEXT,
    invoice_id     TEXT,
    payment_date   TEXT,
    amount_paid    TEXT,
    payment_method TEXT,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Example load (repeat per CSV, via psql \copy or a Talend/Python job):
-- \copy bronze.shipment(shipment_id, cfs_shipment_id, data_origin, customer_id, carrier_id,
--   mode_code, sctg_code, origin_facility_id, dest_facility_id, ship_date, delivery_date,
--   shipment_value, shipment_weight, dist_great_circle, temp_controlled, hazmat_code,
--   is_export, export_country, survery_weight)
--   FROM 'data/synthetic/shipment.csv' WITH (FORMAT csv, HEADER true);
-- UPDATE bronze.shipment SET _source_file = 'shipment.csv' WHERE _source_file IS NULL;

COMMIT;

\echo '====== Bronze: Schema creation committed ======'