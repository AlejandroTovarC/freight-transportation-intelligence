# CCL — Warehouse Requirements & OLTP-to-OLAP Handoff

**Project:** Freight Transportation Intelligence (on-premises, Milestone 3)  
**Organization:** Continental Circuit Logistics (CCL), fictional electronics-sector freight intermediary  
**Status:** Working requirements register — **not** approved physical dimensional DDL  
**Version:** 0.8 (reconciled with `ddl_all_tables_revised.sql`)  
**Source schema reviewed:** `ops` in `ddl_all_tables_revised.sql`  
**Related reference:** `ccl_business_operational_context.md`  
**Primary decision-maker:** VP of Transportation & Logistics

## 1. Purpose and ownership

Use this document as the **handoff** between two parallel streams:

| Stream | Owns | Sends to the other stream |
|---|---|---|
| **OLTP / business operations** | Five-stage operational process, SQL source entities, source attributes, referential/data integrity, realistic event generation | Confirmed fields, source relationships, constraints and changes to business rules |
| **OLAP / analytics (Milestone 3)** | Executive questions, KPI definitions, fact grains, measure aggregation, dimensions/hierarchies, 7–9 OLAP operations | Required attributes, analytical assumptions, missing source elements, ambiguity to resolve |

**Decision protocol:** The operational context document governs the agreed *business story*. The **latest version-controlled OLTP DDL** governs fields that physically exist. This document governs *candidate warehouse analytical requirements*. Update the mapping whenever the OLTP DDL changes; do **not** infer that a candidate fact is an approved physical table.

## 2. Fixed business assumptions

- CCL arranges transportation through **external carriers**; no CCL-operated fleet or drivers.
- Its core problem is **fragmented historical visibility**, *not* proven poor service, excessive costs or unfavorable contracts.
- Primary operating stages: **shipment booked → carrier assignment confirmed → pickup and delivery → customer invoice issued → full customer payment received**.
- One confirmed carrier and primary mode per shipment; shipments may be booked before carrier confirmation. No assignment/reassignment history is modeled.
- One invoice per shipment, potentially **multiple invoice lines**; at most one full payment per paid invoice. Some invoices can be unpaid at cutoff.
- A customer-requested delivery date differs from the **confirmed planned delivery timestamp**. Service performance compares confirmed plan to actual milestone.
- Customer charge is separate from agreed/estimated carrier cost; their difference is **estimated gross spread**, not realized net profit.
- Fictional operations cover **2024-01-01 through 2025-06-30**; primary comparisons are quarterly. Narrated VP initiative is in 2025 Q2.
- CFS/PUMS informs shipment patterns and references; survey records are **not actual CCL operational transactions**. `survey_weight` is not an ordinary CCL shipment multiplier.
- Exclude fleet capacity, traffic telemetry, multi-leg routing, carrier accounts payable, partial payments, root-cause attribution, and automated carrier optimization.

## 3. Three executive business questions

| ID | Focus | Decision supported | Candidate KPI / analytical outputs |
|---|---|---|---|
| **BQ-01** | Transportation network performance | Which carriers, modes, corridors and commodities contribute the most activity or concentration? | Shipment counts; shipment weight; carrier's share of shipments; carrier's share **within** corridor; concentration by mode/region/quarter |
| **BQ-02** | Service reliability | Where do late pickups/deliveries cluster, considering carrier, mode, corridor and period? | Eligible delivered shipments; on-time delivery rate; late delivery rate; average late-delivery duration; on-time pickup / pickup delay (candidate) |
| **BQ-03** | Transportation cost efficiency | How do customer charges and agreed carrier costs differ across comparable transportation arrangements? | Customer billed charges; agreed/estimated carrier costs; charge per invoiced shipment; estimated gross spread and spread % (secondary) |

**Interpretation guardrails:** High concentration is an *exposure indicator*, not proof of poor resilience. Observed carrier reliability does not prove capacity to take extra volume. Higher cost does not automatically imply waste. Invoice timeliness and payment collection are supporting/future analyses rather than BQ-03's core operational decision.

## 4. Fact / measure / dimension register (candidate logical design)

The source mappings below name **actual attributes in the revised OLTP DDL**. Dimensional names are conceptual, not approved warehouse table names.

| Candidate fact / process | Grain | Base measures and flags | Exact OLTP sources / attributes | Candidate dimensions / roles | Derived KPI(s) | BQ / state |
|---|---|---|---|---|---|---|
| **Shipment activity** | One `ops.shipment` record | Shipment count = 1; `shipment_weight`; `shipment_value`; optional `dist_great_circle` | `ops.shipment(shipment_id, customer_id, booked_at, carrier_id, mode_code, sctg_code, origin_facility_id, dest_facility_id, shipment_weight, shipment_value, dist_great_circle, data_origin)` | Booking date/quarter, customer, carrier (nullable before confirmation), mode, commodity, origin facility/geography, destination facility/geography | Shipment count/share by carrier, corridor, mode, commodity; shipment weight | **BQ-01 / mapped** |
| **Service performance** | One shipment with appropriate milestone evidence (possible shipment-grain fact or view) | Eligible delivered count; on-time count; late count; **sum of late delivery minutes/hours**; transit duration | `ops.shipment(shipment_id, carrier_id, mode_code, origin_facility_id, dest_facility_id, planned_pickup_at, planned_delivery_at)`; `ops.shipment_event(event_id, shipment_id, event_type_id, event_ts)`; `ops.event_type(event_type_id, event_code, event_name, is_exception)` | Carrier, mode, corridor; confirmed planned delivery date, actual delivery date; quarter based on an **explicitly selected date role** | On-time delivery rate; late delivery rate; average delay **among late deliveries** | **BQ-02 / fields exist; event semantics/eligibility to validate** |
| **Carrier assignment / cost** | One **confirmed assignment per shipment** (no separate assignment table in revised DDL) | Agreed/estimated carrier cost; assigned shipment count | `ops.shipment(shipment_id, carrier_id, mode_code, agreed_carrier_cost, planned_pickup_at, planned_delivery_at, booked_at)`; optional *reference*, not necessarily calculation source: `ops.carrier_rate(rate_id, carrier_id, mode_code, effective_from, effective_to, rate_per_mile, rate_per_cwt, min_charge, fuel_surcharge_pct)` | Carrier, mode, origin/destination corridor, booking quarter or another agreed date role | Average agreed carrier cost per assigned shipment | **BQ-03 / amount exists; assignment confirmation timestamp not explicit** |
| **Customer invoicing** | One `ops.invoice_line` (`invoice_id`, `line_no`) | `billed_amount`; invoice-line count = 1 | `ops.invoice(invoice_id, shipment_id, invoice_date, due_date)` → `ops.invoice_line(invoice_id, line_no, charge_type_id, billed_amount)` → `ops.charge_type(charge_type_id, charge_code, charge_name)` | Invoice date, customer (via shipment), charge type, carrier/mode/corridor (via shipment) | Total billed charges; average billed charge per **distinct invoiced shipment** | **BQ-03 / mapped; guard against fanout** |
| **Payment collection (supporting)** | One payment (`payment_id`); maximum one payment per invoice in current rules | `amount_paid`; payment count = 1 | `ops.payment(payment_id, invoice_id, payment_date, amount_paid, payment_method)` → `ops.invoice(invoice_id, shipment_id, invoice_date, due_date)` | Payment date, customer, payment method; invoice reference | Paid amount; days from invoice to payment (supporting) | **Deferred / mapped** |

### Critical grain / calculation rules

1. **Do not sum or average percentages across groups.** Calculate on-time rate from `SUM(on_time_count) / SUM(eligible_delivered_count)` and carrier share from the matching numerator and **correctly scoped** denominator.
2. **Do not join invoice lines directly to shipment-level costs and sum both**: the one-to-many invoice lines would multiply the cost. Aggregate billed lines to one amount per shipment before comparing with `agreed_carrier_cost`, or model processes separately and reconcile by shipment.
3. A shipment booked before assignment can have null `carrier_id`, `mode_code` or carrier cost. Define analysis eligibility and an **unassigned/unknown** dimensional handling rule; do not silently drop these shipments from total booking volume.
4. `planned_delivery_at` is a confirmed plan (per business narrative), while actual delivery comes from the appropriate **delivered** `shipment_event` timestamp. `ops.shipment.requested_delivery_date` is **not** the on-time commitment.
5. As-of the Q2 2025 cutoff, exclude shipments not yet delivered from the on-time delivery *denominator*, not from all shipment counts. Do not generate milestone knowledge after cutoff.
6. Date-role distinction is essential: `booked_at`, `planned_pickup_at`, `planned_delivery_at`, actual pickup/delivery event timestamps, `invoice_date` and `payment_date` have different analytical meanings.
7. `agreed_customer_charge` in `ops.shipment` is a booking-stage amount; `SUM(invoice_line.billed_amount)` is the later invoiced amount. Decide which supports each KPI; they should not be assumed identical. `agreed_carrier_cost` is estimated/agreed cost, not carrier accounts-payable expenditure.

## 5. Candidate dimension-to-OLTP mappings

| Candidate dimension | Revised OLTP tables and actual attributes | Hierarchy / role to consider | Confirmation note |
|---|---|---|---|
| Date (role-playing) | `ops.shipment.booked_at`, `planned_pickup_at`, `planned_delivery_at`, `requested_delivery_date`; `ops.shipment_event.event_ts`; `ops.invoice.invoice_date`; `ops.payment.payment_date` | Day → month → quarter → year; booking / plan / actual / invoice / payment roles | **Mapped**; choose a date role per metric/report |
| Carrier | `ops.carrier(carrier_id, carrier_name, scac_code, carrier_type, safety_rating, is_active)` | Carrier / carrier type | **Mapped**; nullable for unassigned shipments |
| Transport mode | `ops.transport_mode(mode_code_id, mode_name, mode_group)` via `shipment.mode_code` | Mode → mode group | **Mapped**; optional mode without assigned carrier |
| Commodity | `ops.sctg_commodity(sctg_code_id, sctg_name, sctg_group)` via `shipment.sctg_code` | SCTG code → group | **Mapped** |
| Facility / geography (origin and destination roles) | `ops.facility(facility_id, facility_name, facility_type, cfs_area_code, city)` → `ops.cfs_area(cfs_area_code, state_fips, area_name)` → `ops.state(state_fips_id, state_abbr, state_name, census_region, census_division)` | Facility → CFS area → state → census division/region, **validate strictness of hierarchy and nulls** | **Mapped**; model origin and destination roles separately |
| Customer | `ops.customer(customer_id, customer_name, sector_code, hq_state_fips, customer_since, is_active)` → `ops.industry_sector(sector_code_id, sector_name)` | Customer → industry | **Mapped**; `ops.customer_profile_history(customer_id, effective_from, effective_to, segment, credit_tier)` is potential historical enrichment, SCD rules not yet chosen |
| Event type (if event-grain fact chosen) | `ops.event_type(event_type_id, event_code, event_name, is_exception)` | Event code/type | **Mapped**; late milestones are determined from planned versus actual timestamps, not necessarily `is_exception` |
| Charge type | `ops.charge_type(charge_type_id, charge_code, charge_name)` | Charge type | **Mapped** |
| Corridor (derived grouping) | `ops.shipment.origin_facility_id`, `dest_facility_id` through facility/geography | Directional origin → destination pair, at **specified geography level** | **Derived**; no explicit `ops.corridor` table required |

## 6. Milestone 3 — preliminary 8 OLAP exercises

Operations below are **candidates**; demonstrate an actual change in aggregation level, selection or orientation. Simple different `GROUP BY` queries alone may not establish distinct OLAP demonstrations.

| # | Operation | Analysis | BQ | Measures |
|---|---|---|---|---|
| 1 | Roll-up | Facility/CFS-area shipment activity to state or census region (after verifying valid levels) | 01 | Shipment count, weight |
| 2 | Drill-down | Regional activity into origin–destination corridors and/or facilities | 01 | Shipment count, share |
| 3 | Slice | Fix one transportation mode and inspect shipment activity | 01 | Shipment count, weight |
| 4 | Dice | Select quarter(s), mode(s) and commodity group(s) together | 01 | Shipment count, value |
| 5 | Roll-up | Summarize delivered-shipment on-time components to quarter | 02 | On-time count, eligible count, derived rate |
| 6 | Drill-down | Decompose reliability by carrier and directional corridor | 02 | Late count, late duration, denominator |
| 7 | Slice | Inspect billed customer charges for one carrier or mode | 03 | Sum of billed charges; invoiced shipment count |
| 8 | Pivot | Re-orient mode × quarter or carrier × corridor financial comparison | 03 | Aggregated customer charges and agreed carrier costs, at compatible grain |

**Coursework checkpoint:** Define the conceptual and logical multidimensional models, document primary business events and 7–9 OLAP operations, and implement a relational OLAP schema in PostgreSQL. This document assists that work but **does not substitute for the user's own MultiDim design**.

## 7. Revised DDL: confirmed updates and remaining handoff checks

### Confirmed in `ddl_all_tables_revised.sql`

- Uses `ops` schema; revised SQL is intended for an **empty** `ops` schema and does not implicitly reset it.
- `ops.shipment` now has typed `booked_at`, `planned_pickup_at`, `planned_delivery_at`, `agreed_customer_charge`, `agreed_carrier_cost`, numeric shipment weight/value, `data_origin`, `survey_weight`.
- `ops.shipment_event.event_ts` is `TIMESTAMPTZ` and joins to `ops.event_type`.
- Composite FK `shipment(carrier_id, mode_code)` references `carrier_mode(carrier_id, mode_code)` and allows incomplete assignment under nullable fields.
- Invoice uniqueness on `invoice.shipment_id` and payment uniqueness on `payment.invoice_id` reflect simplified one-invoice and one-payment rules.

### Validation tasks (do not silently treat as resolved)

| Check | Why it matters | Owner / status |
|---|---|---|
| Choose unambiguous event codes for **actual pickup** and **actual delivery**; define event cardinality / corrections | Reliable milestone extraction and on-time KPIs | OLTP + synthetic generation / **open** |
| Confirm `planned_*` values are final commitments and recorded before the actual events | Avoid measuring against overwritten or retrospectively assigned plans | OLTP / **open** |
| Clarify exact carrier assignment event/date semantics | Current DDL has assignment-associated fields, **no separate assignment timestamp** | OLTP / **open, optional depending on analytics** |
| Decide count eligibility for bookings vs assignments vs deliveries vs invoices | Incomplete lifecycle at cutoff changes denominators | OLAP / **open** |
| Confirm directional corridor geography and quarter attribution | Carrier share within corridor depends on consistent grouping and date role | OLAP / **open** |
| Define invoiced charge vs agreed customer charge KPI use; check any reconciling differences | Prevent mixing revenue-like booked quote with actual billed charges | OLAP + generator / **open** |
| Validate formula for estimated gross spread and which shipments have invoices + cost | Prevent premature profit claims or null-induced bias | OLAP / **open** |
| Ensure generated events and financial dates follow booking → assignment → pickup → delivery → invoice → payment ordering | Realistic synthetic data and trusted facts | OLTP + QA / **open** |
| Confirm whether shipment records represent only simulated CCL operations, with CFS data used for patterns, and segregate any other data origin | Prevent using survey weight on synthetic operational counts | OLTP + sourcing / **open** |

## 8. Physical modeling readiness gate

**Proceed with physical `wh.dim_*` and `wh.fact_*` definitions when:**

1. Essential business processes and events are represented coherently in the OLTP.
2. Each proposed physical fact has a declared **grain** and compatible measures.
3. Required source attributes and joins are verified in the revised DDL (or explicitly mapped as derivations).
4. Each business KPI has a defensible formula, denominator and date role.
5. The 7–9 OLAP operations can be demonstrated from the proposed model.

Do **not** wait for a perfect dashboard, future optional KPIs, or fully implemented ETL before creating the Milestone 3 physical model. Equally, do **not** create five physical fact tables merely because this register groups five processes.

## 9. Change log and next handoff

| Version | Change |
|---|---|
| 0.8 | Reconciled source attribute names and types with `ddl_all_tables_revised.sql`; corrected earlier claims that planned dates, numeric shipment fields and agreed carrier cost were missing; distinguished booked charges from invoice-line charges; documented open event/denominator/grain decisions. |

**Next work in OLAP chat:** Validate BQ-01 concentration KPI definitions and dimensional roles, then advance BQ-02/BQ-03; refresh this register after significant decisions.  
**Next work in OLTP chat:** Finalize event semantics/data generation and schema integrity; publish updated DDL or change summary for source mapping refresh.
