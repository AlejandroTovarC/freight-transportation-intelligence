/*
Operation: OLAP-06 - Drill-across
Business Questions: BQ-01 - Transportation Network Performance
                    BQ-02 - Service Reliability
Fact Grains: One booked shipment; one completed delivery
Date Bases: Booking date and actual delivery date
Analytical Grain: Directional corridor, carrier, quarter
Measures: Shipment count, delivery count,
          on-time delivery rate

Purpose:
Compare transportation activity with delivery reliability
across shared corridor, carrier and calendar dimensions.

Aggregate facts independently before joining.

Same-quarter bookings and deliveries do not necessarily
represent the same shipment cohort.
*/

WITH shipment_activity AS (
    SELECT
        f.origin_location_key,
        f.destination_location_key,
        f.carrier_key,
        d.year,
        d.quarter,

        SUM(f.shipment_count) AS booked_shipment_count

    FROM gold.fact_shipment AS f

    JOIN gold.dim_date AS d
        ON f.booking_date_key = d.date_key

    WHERE d.full_date >= DATE '2024-01-01'
        AND d.full_date < DATE '2025-07-01'

    GROUP BY
        f.origin_location_key,
        f.destination_location_key,
        f.carrier_key,
        d.year,
        d.quarter
),

delivery_reliability AS (
    SELECT
        f.origin_location_key,
        f.destination_location_key,
        f.carrier_key,
        d.year,
        d.quarter,

        SUM(f.delivery_count) AS completed_delivery_count,
        SUM(f.on_time_flag) AS on_time_delivery_count

    FROM gold.fact_delivery AS f

    JOIN gold.dim_date AS d
        ON f.actual_delivery_date_key = d.date_key

    WHERE d.full_date >= DATE '2024-01-01'
        AND d.full_date < DATE '2025-07-01'

    GROUP BY
        f.origin_location_key,
        f.destination_location_key,
        f.carrier_key,
        d.year,
        d.quarter
)

SELECT
    COALESCE(s.year, r.year) AS year,
    COALESCE(s.quarter, r.quarter) AS quarter,

    o.facility_id AS origin_facility_id,
    o.facility_name AS origin_facility_name,
    l.facility_id AS destination_facility_id,
    l.facility_name AS destination_facility_name,

    c.carrier_id,
    c.carrier_name,

    COALESCE(s.booked_shipment_count, 0)
        AS booked_shipment_count,

    COALESCE(r.completed_delivery_count, 0)
        AS completed_delivery_count,

    ROUND(
        100.0 * r.on_time_delivery_count
        / NULLIF(r.completed_delivery_count, 0),
        2
    ) AS on_time_delivery_rate_pct

FROM shipment_activity AS s

FULL OUTER JOIN delivery_reliability AS r
    ON s.origin_location_key = r.origin_location_key
    AND s.destination_location_key = r.destination_location_key
    AND s.carrier_key = r.carrier_key
    AND s.year = r.year
    AND s.quarter = r.quarter

JOIN gold.dim_location AS o
    ON o.location_key = COALESCE(
        s.origin_location_key,
        r.origin_location_key
    )

JOIN gold.dim_location AS l
    ON l.location_key = COALESCE(
        s.destination_location_key,
        r.destination_location_key
    )

JOIN gold.dim_carrier AS c
    ON c.carrier_key = COALESCE(
        s.carrier_key,
        r.carrier_key
    )

ORDER BY
    year,
    quarter,
    booked_shipment_count DESC,
    o.facility_id,
    l.facility_id,
    c.carrier_key;