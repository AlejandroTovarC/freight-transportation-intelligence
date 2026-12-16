/*
Operation: OLAP-07 - Drill-through
Business Question: BQ-02 - Service Reliability
Fact Grain: One completed delivery
Date Basis: Actual delivery date
Output Grain: Individual delivered shipment
Measure: Lateness hours

Purpose:
Retrieve individual late-delivery records underlying
a selected corridor/carrier/quarter aggregate.

Starting point: OLAP-06 - Drill-across.

NOTE:
Replace illustrative facility and carrier IDs with
business identifiers from a selected OLAP-06 result.

Gold stores planned and actual delivery dates,
not precise delivery timestamps.
*/

SELECT
    f.shipment_id,

    c.carrier_id,
    c.carrier_name,

    m.mode_code_id,
    m.mode_name,

    o.facility_id AS origin_facility_id,
    o.facility_name AS origin_facility_name,

    l.facility_id AS destination_facility_id,
    l.facility_name AS destination_facility_name,

    p.full_date AS planned_delivery_date,
    a.full_date AS actual_delivery_date,

    a.year,
    a.quarter,

    f.lateness_hours

FROM gold.fact_delivery AS f

JOIN gold.dim_carrier AS c
    ON f.carrier_key = c.carrier_key

JOIN gold.dim_transport_mode AS m
    ON f.transport_mode_key = m.transport_mode_key

JOIN gold.dim_location AS o
    ON f.origin_location_key = o.location_key

JOIN gold.dim_location AS l
    ON f.destination_location_key = l.location_key

JOIN gold.dim_date AS p
    ON f.planned_delivery_date_key = p.date_key

JOIN gold.dim_date AS a
    ON f.actual_delivery_date_key = a.date_key

WHERE f.on_time_flag = 0
    AND o.facility_id = 1
    AND l.facility_id = 2
    AND c.carrier_id = 1
    AND a.year = 2025
    AND a.quarter = 1

ORDER BY
    f.lateness_hours DESC,
    f.shipment_id;