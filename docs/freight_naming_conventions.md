# Freight Transportation Intelligence - Naming Conventions v1.1

> **Project:** Freight Transportation Intelligence  
> **Repository:** freight-transportation-intelligence  
> **Purpose:** Standardized naming across PostgreSQL, Talend, Python, Tableau, documentation, and Git  
> **Current Scope:** Operational database and medallion warehouse  
> **Architecture Direction:** Operational + Bronze / Silver / Gold schemas  
> **Database Platform:** PostgreSQL  
> **ETL:** Talend  
> **Orchestration:** Python (optional/lightweight)  
> **Visualization:** Tableau

---

## 1. General Principles

- **Naming style:** Use lowercase `snake_case` for database objects, folders, files, Python variables/functions, and most technical artifacts.
- **Language:** Use English for all technical names.
- **Clarity over brevity:** Prefer descriptive names instead of unnecessary abbreviations.
- **Consistency over perfection:** Once a pattern is selected, use it consistently across the project.
- **Avoid reserved words:** Do not use PostgreSQL, Python, Talend, or other tool-reserved words as object names.
- **Domain alignment:** Names should reflect freight transportation and supply-chain concepts when appropriate.
- **Documentation over overloaded names:** Do not force source type, business meaning, or reference/static status into object names when the EER model, data dictionary, or project documentation already explains it.
- **Conditional sequencing:** Numeric prefixes are used only when visible execution or workflow order improves readability.
- **Execution order:** File numbering is a human-navigation aid. Python orchestration, Talend job flow, or other explicit orchestration logic is the authoritative execution order.

---

## 2. Repository and Folder Naming

### Repository

**Pattern:** `kebab-case`

```text
freight-transportation-intelligence
```

The repository name may use hyphens for readability.

### Internal Folders

**Pattern:** `snake_case`

Examples:

```text
sql/
python/
talend/
data/
docs/
notebooks/
outputs/
config/
tests/
```

If multi-word folders are needed:

```text
source_data/
reference_data/
quality_checks/
project_docs/
```

Use `snake_case` internally for broad cross-tool compatibility.

---

## 3. PostgreSQL Database and Schema Naming

### Database

**Database name:**

```text
freight_transportation_intelligence
```

### Current Schemas

```text
ops
bronze
silver
gold
```

- `ops` → normalized operational database objects
- `bronze` → raw landing layer
- `silver` → cleansed and typed layer
- `gold` → dimensional analytical layer

These schemas live in the same PostgreSQL database.

### Architecture Note

The original Milestone 2 `wh` schema convention is superseded by `bronze`, `silver`, and `gold`. Existing Bronze/Silver definitions will be reconciled separately; this document does not imply their implementation has been updated.

---

## 4. Table Naming Conventions

### General Rule

Use **singular nouns** for tables.

Examples:

```text
shipment
carrier
commodity
location
customer
invoice
payment
```

Rationale:

- Aligns naturally with EER entities.
- Makes PK/FK relationships easier to scan.
- Avoids mixing entity names with collection semantics.

### Operational Tables (`ops`)

**Pattern:** `<entity>`

Examples:

```text
ops.shipment
ops.carrier
ops.commodity
ops.location
```

Do not add prefixes such as `ref_` for static/reference data by default. The table name should represent the business entity; documentation should describe whether the table is transactional, static, reference, generated, or externally sourced.

### Warehouse Tables (`gold`)

#### Dimensions

**Pattern:** `dim_<entity>`

Examples:

```text
gold.dim_carrier
gold.dim_commodity
gold.dim_location
gold.dim_date
```

#### Facts

**Pattern:** `fact_<business_process>`

Examples:

```text
gold.fact_shipment
gold.fact_invoice
gold.fact_delivery
```

Fact names should represent the business process or measurable event at the declared grain.

#### Aggregates

**Pattern:** `agg_<subject>_<grain>`

Examples:

```text
gold.agg_shipment_monthly
gold.agg_mode_quarterly
```

Only create aggregate tables when there is a real analytical or performance need.

#### Bridge Tables

Bridge tables are not currently planned. If a genuine many-to-many warehouse relationship later requires one, define the convention at that time rather than reserving unused patterns now.

---

## 5. Column Naming Conventions

### General Columns

Use lowercase `snake_case` and descriptive business terminology.

Examples:

```text
shipment_date
shipment_weight
shipment_value
transport_mode
origin_state
```

Avoid abbreviations unless they are included in the approved abbreviation glossary.

---

## 6. Primary and Foreign Key Naming

### Operational Primary Keys

**Pattern:** `<entity>_id`

Examples:

```text
shipment_id
carrier_id
commodity_id
location_id
```

Use `_id` for operational identifiers, natural/business identifiers, or operational surrogate identifiers.

### Operational Foreign Keys

Foreign keys should **match the referenced key name exactly**.

Example:

```text
ops.carrier.carrier_id
ops.shipment.carrier_id
```

This is the preferred convention for readability and easier join recognition.

### Warehouse Surrogate Keys

**Pattern:** `<entity>_key`

Examples:

```text
carrier_key
commodity_key
location_key
date_key
```

Use `_key` for warehouse surrogate keys.

### Warehouse Foreign Keys

Fact-table foreign keys should match the referenced warehouse surrogate key, except role-playing references, which use `<role>_<entity>_key` (e.g. `origin_location_key`, `destination_location_key`, `booking_date_key`). Preserve source business identifiers such as `facility_id`, `mode_code_id`, and `sctg_code_id` in dimensions.

Example:

```text
gold.dim_carrier.carrier_key
gold.fact_shipment.carrier_key
```

### `_id` vs `_key`

- `_id` → operational or source/business identifier
- `_key` → warehouse surrogate key

Where useful, dimensions may retain the original operational/source identifier alongside the surrogate key.

Example:

```text
carrier_key
carrier_id
```

---

### Gold physical conventions

- Descriptive strings use `TEXT` unless a genuine business limit justifies otherwise.
- Dimension and fact surrogate keys use `BIGINT` identity; `dim_date.date_key` uses deterministic `INTEGER` YYYYMMDD.
- Preserve source-compatible business identifiers and exact numeric monetary types.
- Special carrier and mode members reserve key `-1` and have NULL source IDs; pending dates and costs remain NULL.
- Customer is the only Type 2-capable dimension; uniqueness is version-aware.

## 7. Metadata Columns

### Prefix

**Pattern:** `meta_<description>`

Use `meta_` for system-generated, lineage, orchestration, audit, or load-management fields in any of `ops`, `bronze`, `silver`, or `gold`.

Examples:

```text
meta_created_at
meta_updated_at
meta_load_timestamp
meta_source
meta_source_file
meta_batch_id
meta_quality_flag
```

### Guideline

Do not use `dwh_` as the general technical prefix because metadata may also exist on the operational side.

Only add metadata fields that support an actual audit, lineage, loading, or quality requirement.

---

## 8. SQL File Naming

### General Pattern

```text
<number>_<action>_<object_or_scope>.sql
```

Use numbering only when files belong to an intentionally ordered workflow.

### Ordered Setup Example

```text
01_create_schema.sql
02_create_reference_tables.sql
03_create_transaction_tables.sql
04_create_constraints.sql
05_seed_reference_data.sql
```

### Warehouse Example

```text
01_create_schema.sql
02_create_dimensions.sql
03_create_facts.sql
04_create_aggregates.sql
```

### Independent Queries

Do **not** number independent queries unless numbering genuinely helps organization.

Preferred:

```text
shipment_mode_analysis.sql
commodity_flow_analysis.sql
route_volume_analysis.sql
```

Avoid artificial sequencing such as:

```text
01_shipment_mode_analysis.sql
02_commodity_flow_analysis.sql
```

when those files are logically independent.

---

## 9. Python Naming

### Files

**Pattern:** `snake_case.py`

Examples:

```text
run_pipeline.py
db_connection.py
validate_load.py
export_results.py
```

Use numeric prefixes only when a Python script itself belongs to a human-readable ordered workflow.

### Variables and Functions

Use `snake_case`.

Functions should generally follow a `verb_noun()` pattern.

Examples:

```python
load_config()
run_sql_script()
validate_row_count()
execute_pipeline()
export_query_results()
```

### Classes

Use `PascalCase`.

Examples:

```python
PipelineRunner
DatabaseManager
LoadValidator
```

### Constants

Use `UPPER_SNAKE_CASE`.

Examples:

```python
DATABASE_NAME = "freight_transportation_intelligence"
DEFAULT_BATCH_SIZE = 1000
```

---

## 10. Python Orchestration Naming and Ordering

Python may be used as a lightweight orchestrator for ordered SQL or ETL steps.

A dictionary-based structure is acceptable when semantic labels make pipeline stages easier to understand.

Conceptual example:

```python
pipeline_steps = {
    "create_schemas": "01_create_schemas.sql",
    "create_reference_tables": "02_create_reference_tables.sql",
    "create_transaction_tables": "03_create_transaction_tables.sql",
    "load_reference_data": "04_load_reference_data.sql",
}
```

The orchestrator is the authoritative source of execution order. Numeric prefixes remain a readability aid and may be removed later if they become redundant.

---

## 11. Talend Naming Conventions

Talend is new to this project, so begin with a simple convention and refine it only when repeated patterns emerge.

### Jobs

**Pattern:** `job_<action>_<target_or_entity>`

Examples:

```text
job_load_ops_shipment
job_load_ops_reference_data
job_load_gold_dimensions
job_load_gold_fact_shipment
job_incremental_shipment_load
```

### Guidelines

- Start every Talend job name with `job_`.
- Use action-oriented names.
- Include the destination or business entity when useful.
- Prefer descriptive names over tool-specific abbreviations.
- Do not encode complex dependency order into the job name unless there is a clear benefit.
- Let Talend orchestration/subjob design communicate actual execution relationships.

This section should be revisited after several jobs have been built in Milestone 4.

---

## 12. Tableau Naming

Physical database names should remain technical and consistent.

Tableau-facing names may be converted into business-readable labels.

Examples:

```text
shipment_weight       → Shipment Weight
shipment_value        → Shipment Value
transport_mode        → Transport Mode
```

Calculated fields should use clear business terminology rather than implementation-focused names.

Avoid unnecessary abbreviations in dashboard-facing labels.

---

## 13. Data, Export, and Result File Naming

### General Data Files

Use descriptive `snake_case` names.

Examples:

```text
freight_pums.csv
commodity_reference.csv
location_reference.csv
```

### Date Suffixes

**Pattern:** `YYYY_MM_DD`

Use date suffixes only when the file represents a time-specific export, snapshot, report, or generated result.

Examples:

```text
shipment_summary_2026_10_04.csv
data_quality_report_2026_10_04.csv
```

Do not append dates to normal source code, SQL scripts, or documentation solely for versioning.

Git should handle normal source-file version history.

---

## 14. Temporary and Scratch Files

Use one of these prefixes for temporary work:

```text
temp_
scratch_
```

Examples:

```text
temp_subset.csv
scratch_query.sql
scratch_analysis.ipynb
```

Temporary and scratch artifacts should normally be excluded from Git.

---

## 15. Approved Abbreviations

The freight-specific abbreviation glossary will evolve during Milestone 2 rather than being guessed in advance.

### Initial Technical Abbreviations

| Abbreviation | Meaning | Usage |
|---|---|---|
| `etl` | Extract, Transform, Load | Jobs, documentation, pipeline references |
| `olap` | Online Analytical Processing | Warehouse/analysis documentation |
| `scd` | Slowly Changing Dimension | Warehouse/ETL documentation |
| `dim` | Dimension | Warehouse table prefix |
| `fact` | Fact | Warehouse table prefix |
| `kpi` | Key Performance Indicator | Metrics/documentation |
| `sql` | Structured Query Language | File/folder/tool references |

### Rule

Do not introduce freight-specific abbreviations casually. Add them to this glossary when repeated use clearly improves readability.

---

## 16. Git Naming Standards

The detailed collaboration workflow is documented separately in `github_guide.md`.

### Commit Messages

**Pattern:**

```text
<type>(<scope>): <description>
```

Examples:

```text
feat(ops): add shipment table
schema(gold): add initial dimensions
etl(talend): add shipment load job
fix(ops): correct carrier foreign key
docs(model): update EER documentation
```

### Branch Names

**Pattern:**

```text
<type>/<short-description>
```

Examples:

```text
feature/ops-schema
feature/shipment-entity
feature/talend-shipment-load
fix/carrier-foreign-key
docs/eer-update
```

### Branch Flow

```text
feature/* → dev → main
```

- Feature/fix/docs branches merge into `dev` through Pull Requests.
- `dev` is the integration branch.
- `main` is reserved for clean, milestone-ready work.
- `dev` merges into `main` at milestone or release checkpoints.
- Avoid direct pushes to `main` or `dev`.

---

## 17. Pre-Commit Naming Checklist

Before committing, verify:

- [ ] Filenames use lowercase `snake_case` unless the repo name is intentionally kebab-case.
- [ ] Table names are singular.
- [ ] Operational PKs use `<entity>_id`.
- [ ] Warehouse surrogate keys use `<entity>_key`.
- [ ] Foreign keys match referenced keys or use explicit role prefixes for role-playing dimensions.
- [ ] Technical metadata uses the `meta_` prefix.
- [ ] Numeric file prefixes are used only where order is meaningful.
- [ ] Temporary or scratch files are not being committed accidentally.
- [ ] New abbreviations are documented if they are expected to persist.
- [ ] Git branch and commit names follow the project convention.

---

## 18. Change Log

| Version | Date | Changes |
|---|---|---|
| v1.0 | 2026-10-04 | Initial Freight Transportation Intelligence naming standard |
| v1.1 | 2026-12-15 | Adopt medallion schema naming, Gold key/role and descriptive type conventions |

---

## 19. Guiding Rule

When in doubt:

> **Clarity first. Consistency second. Sequence only when it communicates something real.**

This document is a living standard. Update it when repeated project patterns justify a new convention.
