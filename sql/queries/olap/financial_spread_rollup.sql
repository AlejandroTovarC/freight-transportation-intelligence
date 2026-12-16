/*
Operation: OLAP-01 - Roll-up
Business Question: BQ-03 - Transportation Cost Efficiency
Fact Grain: One issued customer invoice
Date Basis: Invoice issuance date
Hierarchy: Year -> Quarter
Measures: Estimated gross spread, invoice count

Purpose:
Aggregate quarterly estimated gross spread into
annual totals for commercial performance analysis.

Estimated gross spread does not represent realized profit.
*/

SELECT
    d.year,
    d.quarter,
    CASE
        WHEN GROUPING(d.quarter) = 1 THEN 'Annual total'
        ELSE 'Quarterly total'
    END AS aggregation_level,
    SUM(f.invoice_count) AS invoice_count,
    SUM(f.estimated_gross_spread) AS estimated_gross_spread

FROM gold.fact_invoice AS f

JOIN gold.dim_date AS d
    ON f.invoice_date_key = d.date_key

WHERE d.full_date >= DATE '2024-01-01'
    AND d.full_date < DATE '2025-07-01'

GROUP BY
    d.year,
    ROLLUP(d.quarter)

ORDER BY
    d.year,
    d.quarter NULLS LAST;