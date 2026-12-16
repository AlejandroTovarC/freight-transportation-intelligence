/*
Operation: OLAP-04 - Dice
Business Question: BQ-03 - Transportation Cost Efficiency
Fact Grain: One issued customer invoice
Date Basis: Invoice issuance date
Dimensions: Customer segment, transportation mode, quarter
Measures: Invoice count, invoice amount,
          estimated gross spread, gross spread margin

Purpose:
Examine financial performance within a selected
multidimensional subset.

Customer segment reflects the original booking-date
SCD Type 2 version.

NOTE: Verify the selected segment label after data loading.
*/

SELECT
    c.segment,
    m.mode_code_id,
    m.mode_name,
    d.year,
    d.quarter,

    SUM(f.invoice_count) AS invoice_count,
    SUM(f.invoice_amount) AS invoice_amount,
    SUM(f.estimated_gross_spread) AS estimated_gross_spread,

    ROUND(
        100.0 * SUM(f.estimated_gross_spread)
        / NULLIF(SUM(f.invoice_amount), 0),
        2
    ) AS estimated_gross_spread_margin_pct

FROM gold.fact_invoice AS f

JOIN gold.dim_customer AS c
    ON f.customer_key = c.customer_key

JOIN gold.dim_transport_mode AS m
    ON f.transport_mode_key = m.transport_mode_key

JOIN gold.dim_date AS d
    ON f.invoice_date_key = d.date_key

WHERE c.segment = 'Enterprise'
    AND m.mode_code_id IN (111, 14)
    AND d.year = 2025
    AND d.quarter = 1

GROUP BY
    c.segment,
    m.mode_code_id,
    m.mode_name,
    d.year,
    d.quarter

ORDER BY
    estimated_gross_spread DESC,
    m.mode_code_id;