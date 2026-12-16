-- =========================================================
-- SILVER LAYER: cleansed, typed, conformed
-- One table per source entity (not yet dimensional/star-shaped).
-- Bad/placeholder values resolved, text-typed numerics cast properly,
-- first business-rule calculations applied. Metadata retained.
-- =========================================================

\set ON_ERROR_STOP on
\echo '====== Silver: Starting schema creation ======'

BEGIN;

CREATE SCHEMA IF NOT EXISTS silver;


CREATE TABLE silver.state (
    state_fips_id       TEXT PRIMARY KEY,
    state_abbr          TEXT UNIQUE,
    state_name          TEXT NOT NULL,
    census_region       TEXT NOT NULL,
    census_division     TEXT NOT NULL,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL
                        DEFAULT CURRENT_TIMESTAMP
);

-- NOTE: cfs_area_code is alphanumeric in the actual data (e.g. "04-536" = state
-- FIPS + area number), not numeric. The partner's operational.cfs_area /
-- operational.facility declare it `bigint`, which will fail to load this data
-- as-is -- flag this to them. Silver/gold here use varchar to be safe.
CREATE TABLE silver.cfs_area (
    cfs_area_code       TEXT PRIMARY KEY,
    state_fips          TEXT NOT NULL
                        REFERENCES silver.state(state_fips_id),
    ma_code             BIGINT,
    area_name           TEXT NOT NULL,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL
                        DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE silver.facility (
    facility_id   BIGINT PRIMARY KEY,
    facility_name TEXT NOT NULL,
    facility_type TEXT,
    cfs_area_code TEXT NOT NULL
                  REFERENCES silver.cfs_area(cfs_area_code),
    city          TEXT,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE silver.event_type (
    event_type_id BIGINT PRIMARY KEY,
    event_code    TEXT NOT NULL UNIQUE,
    event_name    TEXT NOT NULL,
    is_exception  BOOLEAN NOT NULL,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL
                        DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE silver.industry_sector (
    sector_code_id TEXT PRIMARY KEY,
    sector_name    TEXT NOT NULL,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL
                        DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE silver.customer (
    customer_id    BIGINT PRIMARY KEY,
    customer_name  TEXT NOT NULL,
    sector_code    TEXT NOT NULL
                   REFERENCES silver.industry_sector(sector_code_id),
    hq_state_fips  TEXT
                   REFERENCES silver.state(state_fips_id),
    customer_since DATE,
    is_active      BOOLEAN,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Already effective-dated in the source; silver just cleans types.
-- This is the direct feed for the Dim_Customer SCD2 build in gold.
CREATE TABLE silver.customer_profile_history (
    customer_id    BIGINT NOT NULL
                   REFERENCES silver.customer(customer_id),
    effective_from DATE NOT NULL,
    effective_to   DATE,
    segment        TEXT NOT NULL,
    credit_tier    TEXT NOT NULL,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (customer_id, effective_from),

    CHECK (
        effective_to IS NULL
        OR effective_to > effective_from
    )
);

CREATE UNIQUE INDEX uq_customer_profile_open_version
    ON silver.customer_profile_history (customer_id)
    WHERE effective_to IS NULL;

CREATE TABLE silver.carrier (
    carrier_id    BIGINT PRIMARY KEY,
    carrier_name  TEXT NOT NULL,
    scac_code     TEXT UNIQUE,
    carrier_type  TEXT,
    safety_rating TEXT,
    is_active     BOOLEAN,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE silver.transport_mode (
    mode_code_id TEXT PRIMARY KEY,
    mode_name    TEXT NOT NULL,
    mode_group   TEXT NOT NULL,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL
                        DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE silver.carrier_mode (
    carrier_id BIGINT NOT NULL
               REFERENCES silver.carrier(carrier_id),
    mode_code  TEXT NOT NULL
               REFERENCES silver.transport_mode(mode_code_id),

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (carrier_id, mode_code)
);

CREATE TABLE silver.carrier_rate (
    rate_id            BIGINT PRIMARY KEY,
    carrier_id         BIGINT NOT NULL,
    mode_code          TEXT NOT NULL,
    effective_from     DATE NOT NULL,
    effective_to       DATE,
    rate_per_mile      NUMERIC(12,2),
    rate_per_cwt       NUMERIC(12,2),
    min_charge         NUMERIC(12,2),
    fuel_surcharge_pct NUMERIC(5,2),

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (carrier_id, mode_code)
        REFERENCES silver.carrier_mode(carrier_id, mode_code),

    CHECK (
        effective_to IS NULL
        OR effective_to > effective_from
    )
);

CREATE TABLE silver.sctg_commodity (
    sctg_code_id TEXT PRIMARY KEY,
    sctg_name    TEXT NOT NULL,
    sctg_group   TEXT NOT NULL,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL
                        DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE silver.shipment (
    shipment_id             BIGINT PRIMARY KEY,
    cfs_shipment_id         BIGINT,
    data_origin             TEXT,
    customer_id             BIGINT NOT NULL
                            REFERENCES silver.customer(customer_id),
    booked_at               TIMESTAMPTZ NOT NULL,
    agreed_customer_charge  NUMERIC(12,2) NOT NULL,
    sctg_code               TEXT NOT NULL
                            REFERENCES silver.sctg_commodity(sctg_code_id),
    shipment_value          NUMERIC(14,2) NOT NULL,
    shipment_weight         NUMERIC(14,2) NOT NULL,
    dist_great_circle       NUMERIC(12,2) NOT NULL,
    origin_facility_id      BIGINT NOT NULL
                            REFERENCES silver.facility(facility_id),
    dest_facility_id        BIGINT NOT NULL
                            REFERENCES silver.facility(facility_id),
    requested_delivery_date DATE,
    carrier_id              BIGINT
                            REFERENCES silver.carrier(carrier_id),
    mode_code               TEXT
                            REFERENCES silver.transport_mode(mode_code_id),
    agreed_carrier_cost     NUMERIC(12,2),
    planned_pickup_at       TIMESTAMPTZ,
    planned_delivery_at     TIMESTAMPTZ,
    temp_controlled         BOOLEAN,
    hazmat_code             TEXT,
    is_export               BOOLEAN,
    export_country          TEXT,
    survey_weight           NUMERIC(14,4),

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (carrier_id, mode_code)
        REFERENCES silver.carrier_mode(carrier_id, mode_code),

    CHECK (shipment_value >= 0),
    CHECK (shipment_weight >= 0),
    CHECK (dist_great_circle >= 0),
    CHECK (agreed_customer_charge >= 0),
    CHECK (agreed_carrier_cost >= 0)
);

CREATE TABLE silver.shipment_event (
    event_id      BIGINT PRIMARY KEY,
    shipment_id   BIGINT NOT NULL
                  REFERENCES silver.shipment(shipment_id),
    event_type_id BIGINT NOT NULL
                  REFERENCES silver.event_type(event_type_id),
    event_ts      TIMESTAMPTZ NOT NULL,
    facility_id   BIGINT
                  REFERENCES silver.facility(facility_id),

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE silver.charge_type (
    charge_type_id BIGINT PRIMARY KEY,
    charge_code    BIGINT NOT NULL UNIQUE,
    charge_name    TEXT NOT NULL,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL
                        DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE silver.invoice (
    invoice_id     BIGINT PRIMARY KEY,
    shipment_id    BIGINT NOT NULL UNIQUE
                   REFERENCES silver.shipment(shipment_id),
    invoice_number BIGINT NOT NULL UNIQUE,
    invoice_date   DATE NOT NULL,
    due_date       DATE NOT NULL,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CHECK (due_date >= invoice_date)
);

CREATE TABLE silver.invoice_line (
    invoice_id     BIGINT NOT NULL
                   REFERENCES silver.invoice(invoice_id),
    line_no        BIGINT NOT NULL,
    charge_type_id BIGINT NOT NULL
                   REFERENCES silver.charge_type(charge_type_id),
    billed_amount  NUMERIC(12,2) NOT NULL,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (invoice_id, line_no),

    CHECK (billed_amount >= 0)
);

CREATE TABLE silver.payment (
    payment_id     BIGINT PRIMARY KEY,
    invoice_id     BIGINT NOT NULL UNIQUE
                   REFERENCES silver.invoice(invoice_id),
    payment_date   DATE NOT NULL,
    amount_paid    NUMERIC(12,2) NOT NULL,
    payment_method TEXT,

    meta_batch_id       UUID NOT NULL,
    meta_source         TEXT NOT NULL,
    meta_load_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CHECK (amount_paid >= 0)
);

-- Example bronze -> silver transform (shipment): cast + clean in one pass
-- INSERT INTO silver.shipment (
--     shipment_id, cfs_shipment_id, data_origin, customer_id, carrier_id, mode_code,
--     sctg_code, origin_facility_id, dest_facility_id, ship_date, delivery_date,
--     shipment_value, shipment_weight_lbs, dist_great_circle_mi, temp_controlled,
--     hazmat_code, is_export, export_country, survey_weight_factor
-- )
-- SELECT
--     shipment_id::bigint, cfs_shipment_id::bigint, data_origin, customer_id::bigint,
--     carrier_id::bigint, mode_code::bigint, sctg_code::bigint, origin_facility_id::bigint,
--     dest_facility_id::bigint, ship_date::date, delivery_date::date,
--     NULLIF(shipment_value, '')::numeric, NULLIF(shipment_weight, '')::numeric,
--     NULLIF(dist_great_circle, '')::numeric, (temp_controlled)::boolean,
--     NULLIF(hazmat_code, '')::bigint, (is_export)::boolean, export_country,
--     NULLIF(survery_weight, '')::numeric
-- FROM bronze.shipment
-- WHERE shipment_id IS NOT NULL;

COMMIT;

\echo '====== Silver: Schema creation committed ======'