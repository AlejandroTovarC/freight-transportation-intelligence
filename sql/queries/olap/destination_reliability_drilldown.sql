/*
Operation: OLAP-02 - Drill-down
Business Question: BQ-02 - Service Reliability
Fact Grain: One completed delivery
Date Basis: Actual delivery date
Hierarchy: State -> CFS Area -> Facility
Measures: Completed deliveries, on-time delivery rate,
          average lateness among late deliveries

Purpose:
Examine delivery reliability at progressively finer
levels of destination geography.
*/

SELECT
    CASE
        WHEN GROUPING(l.cfs_area_code) = 1 THEN 'State'
        WHEN GROUPING(l.facility_id) = 1 THEN 'CFS Area'
        ELSE 'Facility'
    END AS aggregation_level,

    l.state_fips_id,
    l.state_name,
    l.cfs_area_code,
    l.cfs_area_name,
    l.facility_id,
    l.facility_name,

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

JOIN gold.dim_location AS l
    ON f.destination_location_key = l.location_key

JOIN gold.dim_date AS d
    ON f.actual_delivery_date_key = d.date_key

WHERE d.full_date >= DATE '2024-01-01'
    AND d.full_date < DATE '2025-07-01'

GROUP BY GROUPING SETS (
    (l.state_fips_id, l.state_name),

    (l.state_fips_id, l.state_name,
     l.cfs_area_code, l.cfs_area_name),

    (l.state_fips_id, l.state_name,
     l.cfs_area_code, l.cfs_area_name,
     l.facility_id, l.facility_name)
)

ORDER BY
    l.state_name,
    l.cfs_area_name NULLS FIRST,
    l.facility_name NULLS FIRST;