-- Continental Circuit Logistics (CCL) — Operational OLTP schema
-- Revised from the Milestone 2 pgAdmin-generated ddl_all_tables.sql.
-- Run with psql against freight_transportation_intelligence.
-- Designed for an EMPTY ops schema. No implicit destructive reset is performed.
-- Business rules spanning multiple tables are validated during generation/Talend QA.
\set ON_ERROR_STOP on
\echo '====== CCL OLTP: Starting schema creation ======'
BEGIN;
CREATE SCHEMA IF NOT EXISTS ops;

\echo '==== Reference: state ===='
CREATE TABLE ops.state (
    state_fips_id TEXT NOT NULL,
    state_abbr TEXT,
    state_name TEXT,
    census_region TEXT,
    census_division TEXT,
    CONSTRAINT pk_state PRIMARY KEY (state_fips_id),
    CONSTRAINT uq_state_abbr UNIQUE (state_abbr)
);

\echo '==== Reference: cfs_area ===='
CREATE TABLE ops.cfs_area (
    cfs_area_code TEXT NOT NULL,
    state_fips TEXT,
    ma_code BIGINT,
    area_name TEXT,
    CONSTRAINT pk_cfs_area PRIMARY KEY (cfs_area_code),
    CONSTRAINT fk_cfs_area_state FOREIGN KEY (state_fips) REFERENCES ops.state (state_fips_id)
);

\echo '==== Reference: facility ===='
CREATE TABLE ops.facility (
    facility_id BIGINT NOT NULL,
    facility_name TEXT NOT NULL,
    facility_type TEXT,
    cfs_area_code TEXT NOT NULL,
    city TEXT,
    CONSTRAINT pk_facility PRIMARY KEY (facility_id),
    CONSTRAINT fk_facility_cfs_area FOREIGN KEY (cfs_area_code) REFERENCES ops.cfs_area (cfs_area_code)
);

\echo '==== Reference: industry_sector ===='
CREATE TABLE ops.industry_sector (
    sector_code_id TEXT NOT NULL,
    sector_name TEXT NOT NULL,
    CONSTRAINT pk_industry_sector PRIMARY KEY (sector_code_id)
);

\echo '==== Reference: sctg_commodity ===='
CREATE TABLE ops.sctg_commodity (
    sctg_code_id TEXT NOT NULL,
    sctg_name TEXT NOT NULL,
    sctg_group TEXT,
    CONSTRAINT pk_sctg_commodity PRIMARY KEY (sctg_code_id)
);

\echo '==== Reference: transport_mode ===='
CREATE TABLE ops.transport_mode (
    mode_code_id TEXT NOT NULL,
    mode_name TEXT,
    mode_group TEXT,
    CONSTRAINT pk_transport_mode PRIMARY KEY (mode_code_id)
);

\echo '==== Master: carrier ===='
CREATE TABLE ops.carrier (
    carrier_id BIGINT NOT NULL,
    carrier_name TEXT,
    scac_code TEXT,
    carrier_type TEXT,
    safety_rating TEXT,
    is_active BOOLEAN,
    CONSTRAINT pk_carrier PRIMARY KEY (carrier_id),
    CONSTRAINT uq_carrier_scac_code UNIQUE (scac_code)
);

\echo '==== Association: carrier_mode ===='
CREATE TABLE ops.carrier_mode (
    carrier_id BIGINT NOT NULL,
    mode_code TEXT NOT NULL,
    CONSTRAINT pk_carrier_mode PRIMARY KEY (carrier_id, mode_code),
    CONSTRAINT fk_carrier_mode_carrier FOREIGN KEY (carrier_id) REFERENCES ops.carrier (carrier_id),
    CONSTRAINT fk_carrier_mode_transport_mode FOREIGN KEY (mode_code) REFERENCES ops.transport_mode (mode_code_id)
);

\echo '==== Master: customer ===='
CREATE TABLE ops.customer (
    customer_id BIGINT NOT NULL,
    customer_name TEXT,
    sector_code TEXT,
    hq_state_fips TEXT,
    customer_since DATE,
    is_active BOOLEAN,
    CONSTRAINT pk_customer PRIMARY KEY (customer_id),
    CONSTRAINT fk_customer_industry_sector FOREIGN KEY (sector_code) REFERENCES ops.industry_sector (sector_code_id),
    CONSTRAINT fk_customer_state FOREIGN KEY (hq_state_fips) REFERENCES ops.state (state_fips_id)
);

\echo '==== History: customer_profile_history ===='
CREATE TABLE ops.customer_profile_history (
    customer_id BIGINT NOT NULL,
    effective_from DATE NOT NULL,
    effective_to DATE,
    segment TEXT,
    credit_tier TEXT,
    CONSTRAINT pk_customer_profile_history PRIMARY KEY (customer_id, effective_from),
    CONSTRAINT fk_customer_profile_history_customer FOREIGN KEY (customer_id) REFERENCES ops.customer (customer_id)
);

\echo '==== Reference: carrier_rate ===='
CREATE TABLE ops.carrier_rate (
    rate_id BIGINT NOT NULL,
    carrier_id BIGINT NOT NULL,
    mode_code TEXT NOT NULL,
    effective_from DATE NOT NULL,
    effective_to DATE,
    rate_per_mile NUMERIC(12,2),
    rate_per_cwt NUMERIC(12,2),
    min_charge NUMERIC(12,2),
    fuel_surcharge_pct NUMERIC(5,2),
    CONSTRAINT pk_carrier_rate PRIMARY KEY (rate_id),
    CONSTRAINT fk_carrier_rate_carrier_mode FOREIGN KEY (carrier_id, mode_code)
        REFERENCES ops.carrier_mode (carrier_id, mode_code)
);

\echo '==== Transaction: shipment ===='
CREATE TABLE ops.shipment (
    shipment_id BIGINT NOT NULL,
    cfs_shipment_id BIGINT,
    data_origin TEXT,
    customer_id BIGINT NOT NULL,
    booked_at TIMESTAMPTZ NOT NULL,
    agreed_customer_charge NUMERIC(12,2) NOT NULL,
    sctg_code TEXT,
    shipment_value NUMERIC(14,2),
    shipment_weight NUMERIC(14,2),
    dist_great_circle NUMERIC(12,2),
    origin_facility_id BIGINT,
    dest_facility_id BIGINT,
    requested_delivery_date DATE,
    carrier_id BIGINT,
    mode_code TEXT,
    agreed_carrier_cost NUMERIC(12,2),
    planned_pickup_at TIMESTAMPTZ,
    planned_delivery_at TIMESTAMPTZ,
    temp_controlled BOOLEAN,
    hazmat_code TEXT,
    is_export BOOLEAN,
    export_country TEXT,
    survey_weight NUMERIC(14,4),
    CONSTRAINT pk_shipment PRIMARY KEY (shipment_id),
    CONSTRAINT fk_shipment_customer FOREIGN KEY (customer_id) REFERENCES ops.customer (customer_id),
    CONSTRAINT fk_shipment_sctg_commodity FOREIGN KEY (sctg_code) REFERENCES ops.sctg_commodity (sctg_code_id),
    CONSTRAINT fk_shipment_origin_facility FOREIGN KEY (origin_facility_id) REFERENCES ops.facility (facility_id),
    CONSTRAINT fk_shipment_dest_facility FOREIGN KEY (dest_facility_id) REFERENCES ops.facility (facility_id),
    -- MATCH SIMPLE allows a mode to be selected before a carrier is confirmed.
    CONSTRAINT fk_shipment_carrier_mode FOREIGN KEY (carrier_id, mode_code)
        REFERENCES ops.carrier_mode (carrier_id, mode_code)
);

\echo '==== Reference: event_type ===='
CREATE TABLE ops.event_type (
    event_type_id BIGINT NOT NULL,
    event_code TEXT NOT NULL,
    event_name TEXT NOT NULL,
    is_exception BOOLEAN NOT NULL DEFAULT FALSE,
    CONSTRAINT pk_event_type PRIMARY KEY (event_type_id),
    CONSTRAINT uq_event_type_code UNIQUE (event_code)
);

\echo '==== Transaction: shipment_event ===='
CREATE TABLE ops.shipment_event (
    event_id BIGINT NOT NULL,
    shipment_id BIGINT NOT NULL,
    event_type_id BIGINT NOT NULL,
    event_ts TIMESTAMPTZ NOT NULL,
    facility_id BIGINT,
    CONSTRAINT pk_shipment_event PRIMARY KEY (event_id),
    CONSTRAINT fk_shipment_event_shipment FOREIGN KEY (shipment_id) REFERENCES ops.shipment (shipment_id),
    CONSTRAINT fk_shipment_event_event_type FOREIGN KEY (event_type_id) REFERENCES ops.event_type (event_type_id),
    CONSTRAINT fk_shipment_event_facility FOREIGN KEY (facility_id) REFERENCES ops.facility (facility_id)
);

\echo '==== Reference: charge_type ===='
CREATE TABLE ops.charge_type (
    charge_type_id BIGINT NOT NULL,
    charge_code BIGINT NOT NULL,
    charge_name TEXT NOT NULL,
    CONSTRAINT pk_charge_type PRIMARY KEY (charge_type_id),
    CONSTRAINT uq_charge_type_code UNIQUE (charge_code)
);

\echo '==== Transaction: invoice ===='
CREATE TABLE ops.invoice (
    invoice_id BIGINT NOT NULL,
    shipment_id BIGINT NOT NULL,
    invoice_number BIGINT NOT NULL,
    invoice_date DATE NOT NULL,
    due_date DATE NOT NULL,
    CONSTRAINT pk_invoice PRIMARY KEY (invoice_id),
    CONSTRAINT uq_invoice_shipment UNIQUE (shipment_id),
    CONSTRAINT uq_invoice_number UNIQUE (invoice_number),
    CONSTRAINT fk_invoice_shipment FOREIGN KEY (shipment_id) REFERENCES ops.shipment (shipment_id)
);

\echo '==== Transaction: invoice_line ===='
CREATE TABLE ops.invoice_line (
    invoice_id BIGINT NOT NULL,
    line_no BIGINT NOT NULL,
    charge_type_id BIGINT NOT NULL,
    billed_amount NUMERIC(12,2) NOT NULL,
    CONSTRAINT pk_invoice_line PRIMARY KEY (invoice_id, line_no),
    CONSTRAINT fk_invoice_line_invoice FOREIGN KEY (invoice_id) REFERENCES ops.invoice (invoice_id),
    CONSTRAINT fk_invoice_line_charge_type FOREIGN KEY (charge_type_id) REFERENCES ops.charge_type (charge_type_id)
);

\echo '==== Transaction: payment ===='
CREATE TABLE ops.payment (
    payment_id BIGINT NOT NULL,
    invoice_id BIGINT NOT NULL,
    payment_date DATE NOT NULL,
    amount_paid NUMERIC(12,2) NOT NULL,
    payment_method TEXT,
    CONSTRAINT pk_payment PRIMARY KEY (payment_id),
    CONSTRAINT uq_payment_invoice UNIQUE (invoice_id),
    CONSTRAINT fk_payment_invoice FOREIGN KEY (invoice_id) REFERENCES ops.invoice (invoice_id)
);

COMMIT;
\echo '====== CCL OLTP: Schema creation committed ======'
