/*
Operation: OLAP-05 - Pivot
Business Question: BQ-02 - Service Reliability
Fact Grain: One completed delivery
Date Basis: Actual delivery date
Rows: Transportation mode
Columns: 2024 Q1 through 2025 Q2
Measure: Average lateness hours among late deliveries

Purpose:
Compare the severity of late deliveries across
transportation modes and analytical quarters.

NULL indicates no late deliveries in the group,
not zero hours of lateness.
*/

SELECT
    m.mode_code_id,
    m.mode_name,

    ROUND(AVG(f.lateness_hours)
            FILTER (WHERE d.year = 2024 AND d.quarter = 1),
        2) AS avg_lateness_hours_2024_q1,

    ROUND(AVG(f.lateness_hours)
            FILTER (WHERE d.year = 2024 AND d.quarter = 2),
        2) AS avg_lateness_hours_2024_q2,

    ROUND(AVG(f.lateness_hours)
            FILTER (WHERE d.year = 2024 AND d.quarter = 3),
        2) AS avg_lateness_hours_2024_q3,

    ROUND(AVG(f.lateness_hours)
            FILTER (WHERE d.year = 2024 AND d.quarter = 4),
        2) AS avg_lateness_hours_2024_q4,

    ROUND(AVG(f.lateness_hours)
            FILTER (WHERE d.year = 2025 AND d.quarter = 1),
        2) AS avg_lateness_hours_2025_q1,

    ROUND(AVG(f.lateness_hours)
            FILTER (WHERE d.year = 2025 AND d.quarter = 2),
        2) AS avg_lateness_hours_2025_q2

FROM gold.fact_delivery AS f

JOIN gold.dim_transport_mode AS m
    ON f.transport_mode_key = m.transport_mode_key

JOIN gold.dim_date AS d
    ON f.actual_delivery_date_key = d.date_key

WHERE f.on_time_flag = 0
    AND d.full_date >= DATE '2024-01-01'
    AND d.full_date < DATE '2025-07-01'

GROUP BY
    m.mode_code_id,
    m.mode_name

ORDER BY
    m.mode_code_id;