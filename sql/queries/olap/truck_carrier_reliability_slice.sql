/*
Operation: OLAP-03 - Slice
Business Question: BQ-02 - Service Reliability
Fact Grain: One completed delivery
Date Basis: Actual delivery date
Fixed Dimension: Transportation mode (111 - For-hire truck)
Measures: Completed deliveries, on-time delivery rate,
          average lateness among late deliveries

Purpose:
Compare carrier delivery reliability within
the for-hire truck transportation mode.
*/

SELECT
    c.carrier_id,
    c.carrier_name,
    m.mode_name,

    SUM(f.delivery_count) AS delivery_count,

    ROUND(
        100.0 * SUM(f.on_time_flag)
        / NULLIF(SUM(f.delivery_count), 0),
        2
    ) AS on_time_delivery_rate_pct,

    ROUND(
        AVG(f.lateness_hours)
            FILTER (WHERE f.on_time_flag = 0),
        2
    ) AS avg_lateness_hours

FROM gold.fact_delivery AS f

JOIN gold.dim_carrier AS c
    ON f.carrier_key = c.carrier_key

JOIN gold.dim_transport_mode AS m
    ON f.transport_mode_key = m.transport_mode_key

JOIN gold.dim_date AS d
    ON f.actual_delivery_date_key = d.date_key

WHERE m.mode_code_id = 111
    AND d.full_date >= DATE '2024-01-01'
    AND d.full_date < DATE '2025-07-01'

GROUP BY
    c.carrier_id,
    c.carrier_name,
    m.mode_name

ORDER BY
    on_time_delivery_rate_pct DESC,
    delivery_count DESC,
    c.carrier_id;