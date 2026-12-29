-- Empirical research database, R01-R11. Standalone schema for SQLite 3.37+.
-- Run this file by itself against a new database. All tables start empty.
-- Example: sqlite3 research-empty.sqlite ".read empty-schema.sql"
-- Enable foreign keys on each new connection. The separate research.py build
-- workflow uses schema.sql and review.sql with the local study input files.
PRAGMA foreign_keys = ON;
BEGIN;
PRAGMA user_version = 1;
CREATE TABLE metadata(key TEXT PRIMARY KEY, value TEXT NOT NULL) STRICT;

CREATE TABLE inputs(filename TEXT PRIMARY KEY, sha256 TEXT NOT NULL, bytes INTEGER NOT NULL) STRICT;

CREATE TABLE batches(
  batch_id INTEGER PRIMARY KEY, imported_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  filename TEXT NOT NULL, sha256 TEXT NOT NULL, changed_rows INTEGER NOT NULL DEFAULT 0
) STRICT;

CREATE TABLE revisions(
  revision_id INTEGER PRIMARY KEY, batch_id INTEGER NOT NULL REFERENCES batches,
  table_name TEXT NOT NULL, record_id TEXT NOT NULL, previous_json TEXT,
  current_json TEXT NOT NULL CHECK(json_valid(current_json))
) STRICT;

CREATE TABLE fields(
  sheet TEXT NOT NULL, table_name TEXT NOT NULL, column_name TEXT NOT NULL,
  label TEXT NOT NULL, required TEXT NOT NULL, rule TEXT NOT NULL, guidance TEXT NOT NULL,
  PRIMARY KEY(table_name,column_name)
) STRICT;

CREATE TABLE vocabulary(
  list_name TEXT NOT NULL, value TEXT NOT NULL, position INTEGER NOT NULL,
  PRIMARY KEY(list_name,value)
) STRICT;

CREATE TABLE periods(
  period TEXT PRIMARY KEY, first_year INTEGER NOT NULL, last_year INTEGER NOT NULL,
  use_as TEXT NOT NULL
) STRICT;

CREATE TABLE sources(
  source_id TEXT PRIMARY KEY CHECK(source_id <> 'S0636'),
  canonical_source TEXT NOT NULL, sha256 TEXT NOT NULL CHECK(length(sha256)=64),
  bytes INTEGER NOT NULL CHECK(bytes>=0), title TEXT NOT NULL, folder TEXT,
  category TEXT, collection TEXT, period TEXT, year_basis TEXT,
  atlas_code TEXT UNIQUE CHECK(atlas_code<>'F636'), legacy_id TEXT,
  access TEXT NOT NULL, eligibility TEXT NOT NULL, copy_path TEXT UNIQUE,
  origin TEXT NOT NULL, metadata_json TEXT NOT NULL CHECK(json_valid(metadata_json)),
  UNIQUE(source_id,sha256),
  FOREIGN KEY(canonical_source,sha256) REFERENCES sources(source_id,sha256) DEFERRABLE INITIALLY DEFERRED,
  CHECK(eligibility <> 'Hold for access review' OR copy_path IS NULL)
) STRICT;

CREATE TABLE archive_register(
 archive_id TEXT PRIMARY KEY, institution TEXT, category TEXT, title TEXT,
 status TEXT, source_id TEXT UNIQUE REFERENCES sources, metadata_json TEXT NOT NULL CHECK(json_valid(metadata_json))
) STRICT;

CREATE TABLE register_index(
 table_name TEXT PRIMARY KEY, sheet TEXT NOT NULL, description TEXT NOT NULL,
 baseline_rows INTEGER NOT NULL
) STRICT;

CREATE TABLE screening_sources(
 table_name TEXT NOT NULL REFERENCES register_index, sheet_row INTEGER NOT NULL,
 source_id TEXT NOT NULL REFERENCES sources, PRIMARY KEY(table_name,sheet_row,source_id)
) STRICT;

CREATE TABLE listing_matches(
 document TEXT NOT NULL REFERENCES sources, listing_id TEXT NOT NULL REFERENCES screen_p01_listings(listing_id),
 PRIMARY KEY(document,listing_id)
) STRICT;

CREATE TABLE register_map(
 sheet TEXT PRIMARY KEY, table_name TEXT UNIQUE NOT NULL, id_prefix TEXT NOT NULL UNIQUE,
 description TEXT NOT NULL
) STRICT;

CREATE TABLE "capabilities" (
  "capability_id" TEXT PRIMARY KEY CHECK("capability_id" GLOB 'CAP-[0-9][0-9][0-9][0-9]*' AND substr("capability_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("capability_id"))>0),
  "action" TEXT NOT NULL CHECK(length(trim("action"))>0),
  "performance_test" TEXT NOT NULL CHECK(length(trim("performance_test"))>0),
  "use_context" TEXT NOT NULL CHECK(length(trim("use_context"))>0),
  "topic" TEXT NOT NULL CHECK(length(trim("topic"))>0) CHECK("topic" IN ('MM01','MM02','MM03','MM04','NS01','NS02','NS03','NS04','CS01','CS02','CS03','CS04','CS05','CS06','AI01','AI02','AI03','AI04','X00','X99')),
  "boundary" TEXT CHECK(length(trim("boundary"))>0),
  "lead_source" TEXT CHECK(length(trim("lead_source"))>0) REFERENCES "sources"("source_id") DEFERRABLE INITIALLY DEFERRED
) STRICT;

CREATE TABLE "r01_institutions" (
  "actor_id" TEXT PRIMARY KEY CHECK("actor_id" GLOB 'ORG-[0-9][0-9][0-9][0-9]*' AND substr("actor_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("actor_id"))>0),
  "name" TEXT NOT NULL CHECK(length(trim("name"))>0),
  "alias" TEXT CHECK(length(trim("alias"))>0),
  "sphere" TEXT NOT NULL CHECK(length(trim("sphere"))>0) CHECK("sphere" IN ('University','Industry','Government','Hybrid','Intermediary','Other','Unresolved')),
  "legal_form" TEXT CHECK(length(trim("legal_form"))>0),
  "parent_id" TEXT CHECK(length(trim("parent_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "predecessor_id" TEXT CHECK(length(trim("predecessor_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "valid_from" TEXT CHECK(length(trim("valid_from"))>0),
  "valid_to" TEXT CHECK(length(trim("valid_to"))>0),
  "identity_source" TEXT NOT NULL CHECK(length(trim("identity_source"))>0) REFERENCES "sources"("source_id") DEFERRABLE INITIALLY DEFERRED,
  "identity_locator" TEXT NOT NULL CHECK(length(trim("identity_locator"))>0),
  "name_note" TEXT CHECK(length(trim("name_note"))>0),
  CHECK(actor_id IS NOT parent_id AND actor_id IS NOT predecessor_id)
) STRICT;

CREATE TABLE "episodes" (
  "episode_id" TEXT PRIMARY KEY CHECK("episode_id" GLOB 'EPS-[0-9][0-9][0-9][0-9]*' AND substr("episode_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("episode_id"))>0),
  "capability_id" TEXT NOT NULL CHECK(length(trim("capability_id"))>0) REFERENCES "capabilities"("capability_id") DEFERRABLE INITIALLY DEFERRED,
  "need" TEXT NOT NULL CHECK(length(trim("need"))>0),
  "sponsor_id" TEXT CHECK(length(trim("sponsor_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "reference" TEXT CHECK(length(trim("reference"))>0),
  "decision_date" TEXT CHECK(length(trim("decision_date"))>0),
  "case_stage" TEXT NOT NULL CHECK(length(trim("case_stage"))>0) CHECK("case_stage" IN ('Lead','Screened','Documented decision','Contested','Closed unresolved')),
  "alternative" TEXT CHECK(length(trim("alternative"))>0),
  "open_question" TEXT CHECK(length(trim("open_question"))>0)
) STRICT;

CREATE TABLE "coverage" (
  "search_id" TEXT PRIMARY KEY CHECK("search_id" GLOB 'COV-[0-9][0-9][0-9][0-9]*' AND substr("search_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("search_id"))>0),
  "source_id" TEXT NOT NULL CHECK(length(trim("source_id"))>0) REFERENCES "sources"("source_id") DEFERRABLE INITIALLY DEFERRED,
  "capability_id" TEXT CHECK(length(trim("capability_id"))>0) REFERENCES "capabilities"("capability_id") DEFERRABLE INITIALLY DEFERRED,
  "question" TEXT NOT NULL CHECK(length(trim("question"))>0),
  "scope_searched" TEXT NOT NULL CHECK(length(trim("scope_searched"))>0),
  "method" TEXT NOT NULL CHECK(length(trim("method"))>0),
  "availability" TEXT NOT NULL CHECK(length(trim("availability"))>0) CHECK("availability" IN ('Available','Partial','Unavailable','Restricted','Discovery only')),
  "result" TEXT NOT NULL CHECK(length(trim("result"))>0) CHECK("result" IN ('Located','Explicit negative','No hit','Incomplete','Out of scope')),
  "gaps" TEXT CHECK(length(trim("gaps"))>0),
  "analyst" TEXT NOT NULL CHECK(length(trim("analyst"))>0),
  "checked_on" TEXT NOT NULL CHECK(length(trim("checked_on"))>0)
) STRICT;

CREATE TABLE "r10_evidence" (
  "evidence_id" TEXT PRIMARY KEY CHECK("evidence_id" GLOB 'EVD-[0-9][0-9][0-9][0-9]*' AND substr("evidence_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("evidence_id"))>0),
  "source_id" TEXT NOT NULL CHECK(length(trim("source_id"))>0) REFERENCES "sources"("source_id") DEFERRABLE INITIALLY DEFERRED,
  "search_id" TEXT CHECK(length(trim("search_id"))>0) REFERENCES "coverage"("search_id") DEFERRABLE INITIALLY DEFERRED,
  "locator" TEXT NOT NULL CHECK(length(trim("locator"))>0),
  "exact_extract" TEXT NOT NULL CHECK(length(trim("exact_extract"))>0),
  "capture" TEXT NOT NULL CHECK(length(trim("capture"))>0) CHECK("capture" IN ('Native text','OCR checked','OCR unchecked','Table','Spreadsheet','CSV or JSON','HTML','Manual transcription','Other')),
  "lineage" TEXT NOT NULL CHECK(length(trim("lineage"))>0),
  "query_or_bounds" TEXT CHECK(length(trim("query_or_bounds"))>0),
  "correction" TEXT CHECK(length(trim("correction"))>0),
  "checked_by" TEXT NOT NULL CHECK(length(trim("checked_by"))>0)
) STRICT;

CREATE TABLE "r10_claims" (
  "claim_id" TEXT PRIMARY KEY CHECK("claim_id" GLOB 'CLM-[0-9][0-9][0-9][0-9]*' AND substr("claim_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("claim_id"))>0),
  "capability_id" TEXT NOT NULL CHECK(length(trim("capability_id"))>0) REFERENCES "capabilities"("capability_id") DEFERRABLE INITIALLY DEFERRED,
  "episode_id" TEXT CHECK(length(trim("episode_id"))>0) REFERENCES "episodes"("episode_id") DEFERRABLE INITIALLY DEFERRED,
  "actor_id" TEXT NOT NULL CHECK(length(trim("actor_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "source_voice" TEXT NOT NULL CHECK(length(trim("source_voice"))>0),
  "assertion" TEXT NOT NULL CHECK(length(trim("assertion"))>0),
  "claim_kind" TEXT NOT NULL CHECK(length(trim("claim_kind"))>0) CHECK("claim_kind" IN ('Mandate','Objective','Planned action','Reported activity','Output','Outcome','Constraint','Explicit negative','Definition','Measurement','Decision','Source disagreement')),
  "native_period" TEXT NOT NULL CHECK(length(trim("native_period"))>0),
  "event_date" TEXT CHECK(length(trim("event_date"))>0),
  "time_scope" TEXT NOT NULL CHECK(length(trim("time_scope"))>0) CHECK("time_scope" IN ('Historical context','Study window','Spans windows','Undated','Prospective')),
  "dual_use" TEXT NOT NULL CHECK(length(trim("dual_use"))>0) CHECK("dual_use" IN ('Unassessed','Civilian only evidenced','Military only evidenced','Potential link','Both uses documented','Transfer documented','Contested')),
  "limits" TEXT CHECK(length(trim("limits"))>0),
  "coder" TEXT NOT NULL CHECK(length(trim("coder"))>0),
  "review" TEXT NOT NULL CHECK(length(trim("review"))>0) CHECK("review" IN ('Draft','Pending','Accepted','Revise','Rejected','Superseded')),
  "reviewer" TEXT CHECK(length(trim("reviewer"))>0),
  "reviewed_on" TEXT CHECK(length(trim("reviewed_on"))>0),
  "decision_note" TEXT CHECK(length(trim("decision_note"))>0),
  "replaces" TEXT CHECK(length(trim("replaces"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  CHECK(claim_id IS NOT replaces),
  CHECK(review <> 'Accepted' OR (reviewer IS NOT NULL AND lower(trim(reviewer)) <> lower(trim(coder))
        AND reviewed_on IS NOT NULL AND decision_note IS NOT NULL AND date(reviewed_on,'+0 days') IS reviewed_on))
) STRICT;

CREATE TABLE "links" (
  "link_id" TEXT PRIMARY KEY CHECK("link_id" GLOB 'LNK-[0-9][0-9][0-9][0-9]*' AND substr("link_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("link_id"))>0),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "evidence_id" TEXT NOT NULL CHECK(length(trim("evidence_id"))>0) REFERENCES "r10_evidence"("evidence_id") DEFERRABLE INITIALLY DEFERRED,
  "relation" TEXT NOT NULL CHECK(length(trim("relation"))>0) CHECK("relation" IN ('Supports','Qualifies','Contradicts','Context','Repeats')),
  "reason" TEXT NOT NULL CHECK(length(trim("reason"))>0),
  UNIQUE(claim_id,evidence_id)
) STRICT;

CREATE TABLE "roles" (
  "role_id" TEXT PRIMARY KEY CHECK("role_id" GLOB 'ROL-[0-9][0-9][0-9][0-9]*' AND substr("role_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("role_id"))>0),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "actor_id" TEXT NOT NULL CHECK(length(trim("actor_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "function" TEXT NOT NULL CHECK(length(trim("function"))>0) CHECK("function" IN ('Knowledge production','Wealth creation','Public control','Unresolved')),
  "role" TEXT NOT NULL CHECK(length(trim("role"))>0) CHECK("role" IN ('Sponsor','Funder','Applicant','Approver','Commissioner','Evaluator','Performer','Partner','Buyer','End user','Integrator','Technical authority','Owner','Recipient','Regulator','Convener','Adviser','Declined','Other')),
  "selection" TEXT NOT NULL CHECK(length(trim("selection"))>0) CHECK("selection" IN ('Knowledge','Resources','Human capital','Technology','Institution','Market','Priority','Regulation','None evidenced')),
  "right" TEXT NOT NULL CHECK(length(trim("right"))>0) CHECK("right" IN ('Requirements','Design','Evaluation','Integration','Certification','Acceptance','Change control','Knowledge access','Adaptation','No right shown','Unresolved')),
  "authority_basis" TEXT CHECK(length(trim("authority_basis"))>0),
  "counterparty_id" TEXT CHECK(length(trim("counterparty_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED
) STRICT;

CREATE TABLE "r02_direction" (
  "direction_id" TEXT PRIMARY KEY CHECK("direction_id" GLOB 'DIR-[0-9][0-9][0-9][0-9]*' AND substr("direction_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("direction_id"))>0),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "instrument" TEXT NOT NULL CHECK(length(trim("instrument"))>0) CHECK("instrument" IN ('Act','Regulation','Directive','Ministerial statement','Learning agenda','Review','Strategy','Plan','Consultation','Representation','Mandate','Policy','Other')),
  "provision" TEXT NOT NULL CHECK(length(trim("provision"))>0),
  "responsible_id" TEXT CHECK(length(trim("responsible_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "represented_id" TEXT CHECK(length(trim("represented_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "influence" TEXT NOT NULL CHECK(length(trim("influence"))>0) CHECK("influence" IN ('Named','Invited','Attended','Consulted','Agenda setting','Voting','Decision authority','Unclear','Not applicable')),
  "horizon" TEXT CHECK(length(trim("horizon"))>0),
  "follow_up" TEXT CHECK(length(trim("follow_up"))>0)
) STRICT;

CREATE TABLE "r03_resources" (
  "finance_id" TEXT PRIMARY KEY CHECK("finance_id" GLOB 'FIN-[0-9][0-9][0-9][0-9]*' AND substr("finance_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("finance_id"))>0),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "instrument_key" TEXT NOT NULL CHECK(length(trim("instrument_key"))>0),
  "purpose" TEXT NOT NULL CHECK(length(trim("purpose"))>0) CHECK("purpose" IN ('Research','Development','Infrastructure','Training','Immersion','Bursary','Institutional support','Commercialisation','Acquisition','Maintenance','Other')),
  "stage" TEXT NOT NULL CHECK(length(trim("stage"))>0) CHECK("stage" IN ('Proposed','Budgeted','Allocated','Approved','Contracted','Disbursed','Expended','Reconciled','Cancelled','Unresolved')),
  "from_id" TEXT CHECK(length(trim("from_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "to_id" TEXT CHECK(length(trim("to_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "value_state" TEXT NOT NULL CHECK(length(trim("value_state"))>0) CHECK("value_state" IN ('Reported','Explicit zero','Unreported','Withheld','Not applicable','Unresolved')),
  "raw_amount" TEXT CHECK(length(trim("raw_amount"))>0),
  "amount" REAL,
  "currency" TEXT CHECK(length(trim("currency"))>0),
  "basis" TEXT NOT NULL CHECK(length(trim("basis"))>0) CHECK("basis" IN ('Single event','Cumulative','Annual flow','Stock','Target','Ceiling','Unresolved')),
  "period" TEXT CHECK(length(trim("period"))>0),
  "reconciliation" TEXT CHECK(length(trim("reconciliation"))>0),
  CHECK(CASE value_state WHEN 'Reported' THEN amount IS NOT NULL AND amount<>0 AND currency IS NOT NULL
        WHEN 'Explicit zero' THEN amount IS 0 AND currency IS NOT NULL ELSE amount IS NULL END)
) STRICT;

CREATE TABLE "r04_formation" (
  "formation_id" TEXT PRIMARY KEY CHECK("formation_id" GLOB 'FRM-[0-9][0-9][0-9][0-9]*' AND substr("formation_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("formation_id"))>0),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "holder_id" TEXT NOT NULL CHECK(length(trim("holder_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "component" TEXT NOT NULL CHECK(length(trim("component"))>0) CHECK("component" IN ('Enrolments','Graduates','Professors','Researchers','Technicians','Publications','Research output units','Collaboration','Acknowledged funding','Shared authors','Patents','Software','Prototypes','Facilities','Research units','Industry connections','Technical experience','Commercialisation','Skills','Other')),
  "indicator" TEXT NOT NULL CHECK(length(trim("indicator"))>0),
  "state" TEXT NOT NULL CHECK(length(trim("state"))>0) CHECK("state" IN ('Latent','Demonstrated','Mobilised','Sustained','Unresolved')),
  "value_state" TEXT NOT NULL CHECK(length(trim("value_state"))>0) CHECK("value_state" IN ('Reported','Explicit zero','Unreported','Withheld','Not applicable','Unresolved')),
  "value" REAL,
  "unit" TEXT CHECK(length(trim("unit"))>0),
  "population" TEXT CHECK(length(trim("population"))>0),
  "partner_id" TEXT CHECK(length(trim("partner_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "match" TEXT CHECK(length(trim("match"))>0) CHECK("match" IN ('OpenAlex ID','Affiliation text','Documented','Unresolved','Not applicable')),
  "availability_test" TEXT CHECK(length(trim("availability_test"))>0),
  CHECK(CASE value_state WHEN 'Reported' THEN value IS NOT NULL AND value<>0
        WHEN 'Explicit zero' THEN value IS 0 ELSE value IS NULL END)
) STRICT;

CREATE TABLE "r05_requirements" (
  "requirement_id" TEXT PRIMARY KEY CHECK("requirement_id" GLOB 'REQ-[0-9][0-9][0-9][0-9]*' AND substr("requirement_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("requirement_id"))>0),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "need_key" TEXT NOT NULL CHECK(length(trim("need_key"))>0),
  "buyer_id" TEXT NOT NULL CHECK(length(trim("buyer_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "specification" TEXT NOT NULL CHECK(length(trim("specification"))>0),
  "state" TEXT NOT NULL CHECK(length(trim("state"))>0) CHECK("state" IN ('Recognised','Articulated','Resourced','Commissioned','Contracted','Satisfied','Unresolved')),
  "route" TEXT NOT NULL CHECK(length(trim("route"))>0) CHECK("route" IN ('Requirement','Research call','RFI','RFP','Tender','Direct appointment','Agreement','Purchase','Internal development','Licence','Other')),
  "candidate_id" TEXT CHECK(length(trim("candidate_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "eligibility" TEXT CHECK(length(trim("eligibility"))>0),
  "outcome" TEXT NOT NULL CHECK(length(trim("outcome"))>0) CHECK("outcome" IN ('Open','Selected','Declined','Unsuccessful','No qualifying bid','Cancelled','Deferred','Awarded','Delivered','Accepted','Unresolved')),
  "reason" TEXT CHECK(length(trim("reason"))>0)
) STRICT;

CREATE TABLE "r06_coordination" (
  "coordination_id" TEXT PRIMARY KEY CHECK("coordination_id" GLOB 'COR-[0-9][0-9][0-9][0-9]*' AND substr("coordination_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("coordination_id"))>0),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "mechanism" TEXT NOT NULL CHECK(length(trim("mechanism"))>0) CHECK("mechanism" IN ('Forum','Board','Committee','Working group','Consortium','Joint programme','MoU','Placement','Shared facility','Review','Other')),
  "body" TEXT NOT NULL CHECK(length(trim("body"))>0),
  "lead_id" TEXT NOT NULL CHECK(length(trim("lead_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "participant_id" TEXT CHECK(length(trim("participant_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "depth" TEXT NOT NULL CHECK(length(trim("depth"))>0) CHECK("depth" IN ('Information exchange','Consultation','Joint planning','Resource commitment','Joint implementation','Shared decision')),
  "authority" TEXT CHECK(length(trim("authority"))>0),
  "follow_up" TEXT CHECK(length(trim("follow_up"))>0)
) STRICT;

CREATE TABLE "r07_retention" (
  "retention_id" TEXT PRIMARY KEY CHECK("retention_id" GLOB 'RET-[0-9][0-9][0-9][0-9]*' AND substr("retention_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("retention_id"))>0),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "holder_id" TEXT NOT NULL CHECK(length(trim("holder_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "aspect" TEXT NOT NULL CHECK(length(trim("aspect"))>0) CHECK("aspect" IN ('Adoption','Operational integration','Industrialisation','Technology transfer','IP control','Domestic retention','Foreign dependence','Substitutability','Resilience','Erosion','Unresolved')),
  "control" TEXT NOT NULL CHECK(length(trim("control"))>0) CHECK("control" IN ('Own','Licence','Maintain','Modify','Replace','External control','Mixed','Unknown')),
  "dependency" TEXT CHECK(length(trim("dependency"))>0),
  "substitute" TEXT CHECK(length(trim("substitute"))>0),
  "as_of" TEXT NOT NULL CHECK(length(trim("as_of"))>0),
  "test" TEXT NOT NULL CHECK(length(trim("test"))>0),
  "baseline_claim" TEXT CHECK(length(trim("baseline_claim"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED
) STRICT;

CREATE TABLE "r08_tags" (
  "tag_id" TEXT PRIMARY KEY CHECK("tag_id" GLOB 'TAG-[0-9][0-9][0-9][0-9]*' AND substr("tag_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("tag_id"))>0),
  "capability_id" TEXT NOT NULL CHECK(length(trim("capability_id"))>0) REFERENCES "capabilities"("capability_id") DEFERRABLE INITIALLY DEFERRED,
  "topic" TEXT NOT NULL CHECK(length(trim("topic"))>0) CHECK("topic" IN ('MM01','MM02','MM03','MM04','NS01','NS02','NS03','NS04','CS01','CS02','CS03','CS04','CS05','CS06','AI01','AI02','AI03','AI04','X00','X99')),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "rationale" TEXT NOT NULL CHECK(length(trim("rationale"))>0),
  UNIQUE(capability_id,topic,claim_id)
) STRICT;

CREATE TABLE "r09_comparison" (
  "comparison_id" TEXT PRIMARY KEY CHECK("comparison_id" GLOB 'CMP-[0-9][0-9][0-9][0-9]*' AND substr("comparison_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("comparison_id"))>0),
  "capability_id" TEXT NOT NULL CHECK(length(trim("capability_id"))>0) REFERENCES "capabilities"("capability_id") DEFERRABLE INITIALLY DEFERRED,
  "level" TEXT NOT NULL CHECK(length(trim("level"))>0) CHECK("level" IN ('Institutional','Domestic requirement','International','Longitudinal')),
  "mode" TEXT NOT NULL CHECK(length(trim("mode"))>0) CHECK("mode" IN ('Observation','Scenario')),
  "focal_claim" TEXT NOT NULL CHECK(length(trim("focal_claim"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "comparator_claim" TEXT NOT NULL CHECK(length(trim("comparator_claim"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "comparison_basis" TEXT NOT NULL CHECK(length(trim("comparison_basis"))>0),
  "horizon" TEXT NOT NULL CHECK(length(trim("horizon"))>0),
  "position" TEXT NOT NULL CHECK(length(trim("position"))>0) CHECK("position" IN ('Relative strength','Relative weakness','Mixed','Comparable','Unresolved')),
  "asymmetry" TEXT NOT NULL CHECK(length(trim("asymmetry"))>0),
  "trajectory" TEXT NOT NULL CHECK(length(trim("trajectory"))>0),
  "dependency" TEXT CHECK(length(trim("dependency"))>0),
  "assumptions" TEXT CHECK(length(trim("assumptions"))>0),
  "contrary_claim" TEXT CHECK(length(trim("contrary_claim"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "uncertainty" TEXT NOT NULL CHECK(length(trim("uncertainty"))>0),
  "confidence" TEXT NOT NULL CHECK(length(trim("confidence"))>0) CHECK("confidence" IN ('Low','Moderate','High','Unresolved')),
  "review" TEXT NOT NULL CHECK(length(trim("review"))>0) CHECK("review" IN ('Draft','Pending','Accepted','Revise','Rejected','Superseded')),
  "reviewer" TEXT CHECK(length(trim("reviewer"))>0),
  CHECK(focal_claim<>comparator_claim),
  CHECK(mode<>'Scenario' OR assumptions IS NOT NULL),
  CHECK(review<>'Accepted' OR reviewer IS NOT NULL)
) STRICT;

CREATE TABLE "r11_interpretation" (
  "interpretation_id" TEXT PRIMARY KEY CHECK("interpretation_id" GLOB 'INT-[0-9][0-9][0-9][0-9]*' AND substr("interpretation_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("interpretation_id"))>0),
  "capability_id" TEXT NOT NULL CHECK(length(trim("capability_id"))>0) REFERENCES "capabilities"("capability_id") DEFERRABLE INITIALLY DEFERRED,
  "episode_id" TEXT CHECK(length(trim("episode_id"))>0) REFERENCES "episodes"("episode_id") DEFERRABLE INITIALLY DEFERRED,
  "dimension" TEXT NOT NULL CHECK(length(trim("dimension"))>0) CHECK("dimension" IN ('Epistemic','Cultural','Structural','Strategic')),
  "driver" TEXT NOT NULL CHECK(length(trim("driver"))>0) CHECK("driver" IN ('Orchestration','Incentives','Political climate','Organisational climate')),
  "test" TEXT NOT NULL CHECK(length(trim("test"))>0) CHECK("test" IN ('R1 Capability deficit','R2 Form based sorting','R3 Organisational legacy','R4 Ownership gap','R5 Diagnosis without action','R6 Industrial gatekeeping','R7 State absorption limits','R8 Deliberate distance','Other','Open')),
  "premise_claim" TEXT NOT NULL CHECK(length(trim("premise_claim"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "outcome_claim" TEXT CHECK(length(trim("outcome_claim"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "mechanism" TEXT NOT NULL CHECK(length(trim("mechanism"))>0),
  "effect" TEXT NOT NULL CHECK(length(trim("effect"))>0) CHECK("effect" IN ('Enables','Constrains','Mixed','Unresolved')),
  "rival_explanation" TEXT NOT NULL CHECK(length(trim("rival_explanation"))>0),
  "counterclaim" TEXT CHECK(length(trim("counterclaim"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "disconfirming_test" TEXT NOT NULL CHECK(length(trim("disconfirming_test"))>0),
  "comparison_id" TEXT CHECK(length(trim("comparison_id"))>0) REFERENCES "r09_comparison"("comparison_id") DEFERRABLE INITIALLY DEFERRED,
  "confidence" TEXT NOT NULL CHECK(length(trim("confidence"))>0) CHECK("confidence" IN ('Low','Moderate','High','Unresolved')),
  "review" TEXT NOT NULL CHECK(length(trim("review"))>0) CHECK("review" IN ('Draft','Pending','Accepted','Revise','Rejected','Superseded')),
  "reviewer" TEXT CHECK(length(trim("reviewer"))>0),
  CHECK(review<>'Accepted' OR reviewer IS NOT NULL),
  CHECK(effect='Unresolved' OR outcome_claim IS NOT NULL),
  CHECK(premise_claim IS NOT outcome_claim)
) STRICT;

CREATE TABLE "r01_entities" (
  "institution_id" TEXT PRIMARY KEY CHECK("institution_id" GLOB 'INS-[0-9][0-9][0-9][0-9]*' AND substr("institution_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("institution_id"))>0),
  "preferred_name" TEXT NOT NULL CHECK(length(trim("preferred_name"))>0),
  "boundary_note" TEXT NOT NULL CHECK(length(trim("boundary_note"))>0)
) STRICT;

CREATE TABLE "r01_forms" (
  "form_id" TEXT PRIMARY KEY CHECK("form_id" GLOB 'FRMORG-[0-9][0-9][0-9][0-9]*' AND substr("form_id",8) NOT GLOB '*[^0-9]*') CHECK(length(trim("form_id"))>0),
  "institution_id" TEXT NOT NULL CHECK(length(trim("institution_id"))>0) REFERENCES "r01_entities"("institution_id") DEFERRABLE INITIALLY DEFERRED,
  "actor_id" TEXT NOT NULL CHECK(length(trim("actor_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "identity_basis" TEXT NOT NULL CHECK(length(trim("identity_basis"))>0),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  UNIQUE(actor_id)
) STRICT;

CREATE TABLE "r01_events" (
  "event_id" TEXT PRIMARY KEY CHECK("event_id" GLOB 'EVT-[0-9][0-9][0-9][0-9]*' AND substr("event_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("event_id"))>0),
  "event_type" TEXT NOT NULL CHECK(length(trim("event_type"))>0) CHECK("event_type" IN ('Establishment','Merger','Incorporation','Renaming','Redesignation','Transfer','Separation','Restructuring','Dissolution','Amendment','Other')),
  "effective_date" TEXT NOT NULL CHECK(length(trim("effective_date"))>0),
  "description" TEXT NOT NULL CHECK(length(trim("description"))>0),
  "instrument_id" TEXT CHECK(length(trim("instrument_id"))>0) REFERENCES "r01_instruments"("instrument_id") DEFERRABLE INITIALLY DEFERRED,
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED
) STRICT;

CREATE TABLE "r01_genealogy" (
  "genealogy_id" TEXT PRIMARY KEY CHECK("genealogy_id" GLOB 'GEN-[0-9][0-9][0-9][0-9]*' AND substr("genealogy_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("genealogy_id"))>0),
  "event_id" TEXT NOT NULL CHECK(length(trim("event_id"))>0) REFERENCES "r01_events"("event_id") DEFERRABLE INITIALLY DEFERRED,
  "from_id" TEXT NOT NULL CHECK(length(trim("from_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "to_id" TEXT NOT NULL CHECK(length(trim("to_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "scope" TEXT NOT NULL CHECK(length(trim("scope"))>0),
  "legal_continuity" TEXT NOT NULL CHECK(length(trim("legal_continuity"))>0) CHECK("legal_continuity" IN ('Established','Partial','Absent','Unresolved')),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  CHECK(from_id <> to_id),
  UNIQUE(event_id,from_id,to_id,scope)
) STRICT;

CREATE TABLE "r01_instruments" (
  "instrument_id" TEXT PRIMARY KEY CHECK("instrument_id" GLOB 'LAW-[0-9][0-9][0-9][0-9]*' AND substr("instrument_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("instrument_id"))>0),
  "title" TEXT NOT NULL CHECK(length(trim("title"))>0),
  "version" TEXT NOT NULL CHECK(length(trim("version"))>0),
  "source_id" TEXT NOT NULL CHECK(length(trim("source_id"))>0) REFERENCES "sources"("source_id") DEFERRABLE INITIALLY DEFERRED,
  "locator" TEXT NOT NULL CHECK(length(trim("locator"))>0),
  "published" TEXT CHECK(length(trim("published"))>0),
  "effective" TEXT CHECK(length(trim("effective"))>0),
  "amends_id" TEXT CHECK(length(trim("amends_id"))>0) REFERENCES "r01_instruments"("instrument_id") DEFERRABLE INITIALLY DEFERRED,
  CHECK(instrument_id IS NOT amends_id)
) STRICT;

CREATE TABLE "r01_mandates" (
  "mandate_id" TEXT PRIMARY KEY CHECK("mandate_id" GLOB 'MAN-[0-9][0-9][0-9][0-9]*' AND substr("mandate_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("mandate_id"))>0),
  "actor_id" TEXT NOT NULL CHECK(length(trim("actor_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "instrument_id" TEXT NOT NULL CHECK(length(trim("instrument_id"))>0) REFERENCES "r01_instruments"("instrument_id") DEFERRABLE INITIALLY DEFERRED,
  "clause" TEXT NOT NULL CHECK(length(trim("clause"))>0),
  "provision" TEXT NOT NULL CHECK(length(trim("provision"))>0),
  "valid_from" TEXT CHECK(length(trim("valid_from"))>0),
  "valid_to" TEXT CHECK(length(trim("valid_to"))>0),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED
) STRICT;

CREATE TABLE "r01_relationships" (
  "relationship_id" TEXT PRIMARY KEY CHECK("relationship_id" GLOB 'REL-[0-9][0-9][0-9][0-9]*' AND substr("relationship_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("relationship_id"))>0),
  "from_id" TEXT NOT NULL CHECK(length(trim("from_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "to_id" TEXT NOT NULL CHECK(length(trim("to_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "relationship" TEXT NOT NULL CHECK(length(trim("relationship"))>0) CHECK("relationship" IN ('Unit of','Overseen by','Accountable to','Owned by','Represented on','Dependent on','Partner of','Other')),
  "scope" TEXT NOT NULL CHECK(length(trim("scope"))>0),
  "valid_from" TEXT CHECK(length(trim("valid_from"))>0),
  "valid_to" TEXT CHECK(length(trim("valid_to"))>0),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  CHECK(from_id <> to_id)
) STRICT;

CREATE TABLE "r01_authority" (
  "authority_id" TEXT PRIMARY KEY CHECK("authority_id" GLOB 'AUT-[0-9][0-9][0-9][0-9]*' AND substr("authority_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("authority_id"))>0),
  "actor_id" TEXT NOT NULL CHECK(length(trim("actor_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "right" TEXT NOT NULL CHECK(length(trim("right"))>0) CHECK("right" IN ('Requirements','Design','Evaluation','Integration','Certification','Acceptance','Change control','Knowledge access','Adaptation','No right shown','Unresolved')),
  "basis" TEXT NOT NULL CHECK(length(trim("basis"))>0) CHECK("basis" IN ('Formal','Delegated','Exercised','Contested','Constrained')),
  "scope" TEXT NOT NULL CHECK(length(trim("scope"))>0),
  "instrument_id" TEXT CHECK(length(trim("instrument_id"))>0) REFERENCES "r01_instruments"("instrument_id") DEFERRABLE INITIALLY DEFERRED,
  "valid_from" TEXT CHECK(length(trim("valid_from"))>0),
  "valid_to" TEXT CHECK(length(trim("valid_to"))>0),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED
) STRICT;

CREATE TABLE "r01_inheritance" (
  "inheritance_id" TEXT PRIMARY KEY CHECK("inheritance_id" GLOB 'INH-[0-9][0-9][0-9][0-9]*' AND substr("inheritance_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("inheritance_id"))>0),
  "genealogy_id" TEXT NOT NULL CHECK(length(trim("genealogy_id"))>0) REFERENCES "r01_genealogy"("genealogy_id") DEFERRABLE INITIALLY DEFERRED,
  "object" TEXT NOT NULL CHECK(length(trim("object"))>0),
  "baseline_claim" TEXT CHECK(length(trim("baseline_claim"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "transfer_claim" TEXT CHECK(length(trim("transfer_claim"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "follow_up_claim" TEXT CHECK(length(trim("follow_up_claim"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "continuity" TEXT NOT NULL CHECK(length(trim("continuity"))>0) CHECK("continuity" IN ('Established','Partial','Absent','Unresolved')),
  "limitations" TEXT NOT NULL CHECK(length(trim("limitations"))>0),
  CHECK(continuity='Unresolved' OR (baseline_claim IS NOT NULL AND follow_up_claim IS NOT NULL))
) STRICT;

CREATE TABLE "r01_functions" (
  "function_id" TEXT PRIMARY KEY CHECK("function_id" GLOB 'FNC-[0-9][0-9][0-9][0-9]*' AND substr("function_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("function_id"))>0),
  "actor_id" TEXT NOT NULL CHECK(length(trim("actor_id"))>0) REFERENCES "r01_institutions"("actor_id") DEFERRABLE INITIALLY DEFERRED,
  "technical_function" TEXT NOT NULL CHECK(length(trim("technical_function"))>0) CHECK("technical_function" IN ('Fundamental research','Applied research','Design and engineering','Prototyping','Testing and qualification','Manufacturing','Systems integration','Deployment and commissioning','Operations and maintenance','Training and skills formation','Technology transfer','Adaptation and upgrading')),
  "capacity_or_assignment" TEXT NOT NULL CHECK(length(trim("capacity_or_assignment"))>0) CHECK("capacity_or_assignment" IN ('Mandated','Demonstrated','Assigned','Exercised','Unresolved')),
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED
) STRICT;

CREATE TABLE "opportunity_links" (
  "match_id" TEXT PRIMARY KEY CHECK("match_id" GLOB 'OPL-[0-9][0-9][0-9][0-9]*' AND substr("match_id",5) NOT GLOB '*[^0-9]*') CHECK(length(trim("match_id"))>0),
  "listing_id" TEXT NOT NULL CHECK(length(trim("listing_id"))>0) REFERENCES "screen_p01_listings"("listing_id") DEFERRABLE INITIALLY DEFERRED,
  "lot" TEXT NOT NULL CHECK(length(trim("lot"))>0),
  "need_key" TEXT NOT NULL CHECK(length(trim("need_key"))>0),
  "episode_id" TEXT NOT NULL CHECK(length(trim("episode_id"))>0) REFERENCES "episodes"("episode_id") DEFERRABLE INITIALLY DEFERRED,
  "claim_id" TEXT NOT NULL CHECK(length(trim("claim_id"))>0) REFERENCES "r10_claims"("claim_id") DEFERRABLE INITIALLY DEFERRED,
  "reason" TEXT NOT NULL CHECK(length(trim("reason"))>0)
) STRICT;

CREATE TABLE "r08_topics" (sheet_row INTEGER PRIMARY KEY,"topic" TEXT,"domain" TEXT,"subdomain" TEXT,"include" TEXT,"exclude_or_review" TEXT) STRICT;

CREATE TABLE "selection_matrix" (sheet_row INTEGER PRIMARY KEY,"test" TEXT,"dimension" TEXT,"driver_family" TEXT,"question" TEXT,"look_for" TEXT,"possible_challenge" TEXT) STRICT;

CREATE TABLE "archive_acquisition_gaps" (sheet_row INTEGER PRIMARY KEY,"gap_id" TEXT,"institution" TEXT,"target" TEXT,"period" TEXT,"acquisition_status" TEXT,"priority" TEXT,"verified_lead_or_finding" TEXT,"evidence_url" TEXT,"related_archive_ids" TEXT,"next_route" TEXT,"why_it_matters" TEXT) STRICT;

CREATE TABLE "archive_catalogue_acquisition_gaps" (sheet_row INTEGER PRIMARY KEY,"catalogue_id" TEXT,"institution" TEXT,"record_type" TEXT,"document" TEXT,"acquisition_priority" TEXT,"recovery_status" TEXT,"archive_ids" TEXT,"archive_volume" TEXT,"archive_path_s" TEXT,"source_url" TEXT,"retrieved_source_url_s" TEXT,"verification_remaining_gap" TEXT) STRICT;

CREATE TABLE "archive_catalogue_crosswalk" (sheet_row INTEGER PRIMARY KEY,"catalogue_id" TEXT,"institution" TEXT,"record_type" TEXT,"document" TEXT,"acquisition_priority" TEXT,"recovery_status" TEXT,"archive_ids" TEXT,"archive_volume" TEXT,"archive_path_s" TEXT,"source_url" TEXT,"retrieved_source_url_s" TEXT,"verification_remaining_gap" TEXT) STRICT;

CREATE TABLE "archive_catalogue_retrieval_attempts" (sheet_row INTEGER PRIMARY KEY,"attempt" TEXT,"requested_url" TEXT,"result" TEXT,"bytes" TEXT,"resolved_url" TEXT,"outcome" TEXT) STRICT;

CREATE TABLE "archive_critical_records_evidence" (sheet_row INTEGER PRIMARY KEY,"evidence_id" TEXT,"institution" TEXT,"category" TEXT,"period" TEXT,"finding" TEXT,"source_ids" TEXT,"locator" TEXT,"evidence_classification_limitation" TEXT) STRICT;

CREATE TABLE "archive_critical_records_recovery_matrix" (sheet_row INTEGER PRIMARY KEY,"institution" TEXT,"category" TEXT,"period" TEXT,"original_target" TEXT,"recovery_status" TEXT,"best_evidence_not_substitute" TEXT,"archive_ids" TEXT,"next_acquisition_action" TEXT,"custodian_and_access_route" TEXT) STRICT;

CREATE TABLE "archive_pqm_evidence_register" (sheet_row INTEGER PRIMARY KEY,"evidence_id" TEXT,"institution" TEXT,"reported_event_finding" TEXT,"event_date_or_period" TEXT,"source_id" TEXT,"page_or_locator" TEXT,"evidence_class" TEXT,"important_limitation" TEXT) STRICT;

CREATE TABLE "archive_pqm_institution_recovery_matrix" (sheet_row INTEGER PRIMARY KEY,"institution" TEXT,"names_and_predecessor_records_to_request" TEXT,"year_2002_high_level_profile" TEXT,"detailed_checked_schedules_2003" TEXT,"year_2005_06_approval_schedule" TEXT,"recovered_evidence_and_limitations" TEXT,"archive_ids" TEXT,"custodian_targeted_request" TEXT) STRICT;

CREATE TABLE "screen_coverage" (sheet_row INTEGER PRIMARY KEY,"institution" TEXT,"series" TEXT,"year" TEXT,"status" TEXT,"source_ids" TEXT,"basis" TEXT) STRICT;

CREATE TABLE "screen_p01_listings" (sheet_row INTEGER PRIMARY KEY,"listing_id" TEXT NOT NULL UNIQUE,"opportunity_id" TEXT,"review" TEXT,"source" TEXT,"source_row" TEXT,"institution" TEXT,"source_type" TEXT,"tender_reference" TEXT,"description" TEXT,"publication_date" TEXT,"status" TEXT,"ocid" TEXT,"source_page_or_dataset" TEXT,"published_attachment_count" TEXT,"recovered_distinct_documents" TEXT) STRICT;

CREATE TABLE "screen_p02_requirements" (sheet_row INTEGER PRIMARY KEY,"document" TEXT NOT NULL REFERENCES sources(source_id),"buyer" TEXT,"role" TEXT,"reference" TEXT,"listings" TEXT,"title" TEXT,"review" TEXT,"need_id" TEXT,"requirement" TEXT,"technical_function" TEXT,"locator" TEXT,"claim_id" TEXT) STRICT;

CREATE TABLE "screen_p03_eligibility" (sheet_row INTEGER PRIMARY KEY,"document" TEXT NOT NULL REFERENCES sources(source_id),"buyer" TEXT,"role" TEXT,"reference" TEXT,"listings" TEXT,"title" TEXT,"review" TEXT,"eligibility" TEXT,"participation" TEXT,"qualification" TEXT,"locator" TEXT,"claim_id" TEXT) STRICT;

CREATE TABLE "screen_p04_decisions" (sheet_row INTEGER PRIMARY KEY,"document" TEXT NOT NULL REFERENCES sources(source_id),"buyer" TEXT,"role" TEXT,"reference" TEXT,"listings" TEXT,"title" TEXT,"review" TEXT,"decision_date" TEXT,"candidate" TEXT,"outcome" TEXT,"value" TEXT,"locator" TEXT,"claim_id" TEXT) STRICT;

CREATE TABLE "screen_p05_acceptance" (sheet_row INTEGER PRIMARY KEY,"document" TEXT NOT NULL REFERENCES sources(source_id),"buyer" TEXT,"role" TEXT,"reference" TEXT,"listings" TEXT,"title" TEXT,"review" TEXT,"delivery_date" TEXT,"acceptance_date" TEXT,"accepting_actor" TEXT,"evidence_id" TEXT,"follow_up" TEXT) STRICT;

CREATE TABLE "screen_p06_recovery" (sheet_row INTEGER PRIMARY KEY,"source" TEXT,"source_row" TEXT,"buyer" TEXT,"reference" TEXT,"status" TEXT,"members" TEXT,"issues" TEXT,"url" TEXT) STRICT;

CREATE TABLE "screen_genealogy" (sheet_row INTEGER PRIMARY KEY,"actor" TEXT,"name" TEXT,"form" TEXT,"earlier_names" TEXT,"successor" TEXT,"first_observed" TEXT,"last_observed" TEXT,"sources" TEXT,"verification" TEXT) STRICT;

CREATE TABLE "screen_documents" (sheet_row INTEGER PRIMARY KEY,"document" TEXT NOT NULL REFERENCES sources(source_id),"buyer" TEXT,"role" TEXT,"year" TEXT,"basis" TEXT,"reference" TEXT,"listings" TEXT,"title" TEXT,"access" TEXT,"review" TEXT,"volume" TEXT,"member" TEXT,"sha256" TEXT) STRICT;

CREATE TABLE "screen_occurrences" (sheet_row INTEGER PRIMARY KEY,"document" TEXT NOT NULL REFERENCES sources(source_id),"listings" TEXT,"basis" TEXT,"source" TEXT,"source_row" TEXT,"reference" TEXT,"date" TEXT,"url" TEXT,"member" TEXT) STRICT;

CREATE TABLE "screen_capability_and_demand" (sheet_row INTEGER PRIMARY KEY,"document" TEXT NOT NULL REFERENCES sources(source_id),"buyer" TEXT,"role" TEXT,"reference" TEXT,"listings" TEXT,"title" TEXT,"review" TEXT,"capability_id" TEXT,"holder_id" TEXT,"episode_id" TEXT,"technical_function" TEXT,"prior_capability_claim" TEXT,"demand_claim" TEXT,"finding" TEXT) STRICT;

CREATE TABLE "screen_hemis_2005_2024" (sheet_row INTEGER PRIMARY KEY,"university" TEXT,"year" INTEGER,"measure" TEXT,"value" REAL,"source" TEXT,"locator" TEXT,"check" TEXT,"basis" TEXT,"reported_label" TEXT) STRICT;

CREATE TABLE "screen_historical_tables" (sheet_row INTEGER PRIMARY KEY,"source" TEXT,"year" TEXT,"table" TEXT,"scope" TEXT,"sheets" TEXT,"file" TEXT) STRICT;

CREATE TABLE "screen_news_reconciliation" (sheet_row INTEGER PRIMARY KEY,"university" TEXT,"date" TEXT,"title" TEXT,"status" TEXT,"workbook_source" TEXT REFERENCES sources(source_id),"mentions_row" TEXT,"archive_file" TEXT,"row" TEXT,"url" TEXT) STRICT;

CREATE TABLE "screen_access_review" (sheet_row INTEGER PRIMARY KEY,"source" TEXT,"canonical" TEXT REFERENCES sources(source_id),"flag" TEXT,"reason" TEXT,"action" TEXT) STRICT;

CREATE TABLE "screen_networks" (sheet_row INTEGER PRIMARY KEY,"source" TEXT,"organisation" TEXT,"collection" TEXT,"title" TEXT,"period" TEXT,"role" TEXT,"canonical" TEXT REFERENCES sources(source_id),"access" TEXT) STRICT;

CREATE TABLE "screen_accountability" (sheet_row INTEGER PRIMARY KEY,"source" TEXT,"organisation" TEXT,"collection" TEXT,"title" TEXT,"period" TEXT,"role" TEXT,"canonical" TEXT REFERENCES sources(source_id),"access" TEXT) STRICT;

CREATE TABLE "screen_duplicates" (sheet_row INTEGER PRIMARY KEY,"source_id" TEXT REFERENCES sources(source_id),"canonical_source" TEXT REFERENCES sources(source_id),"sha256" TEXT,"category" TEXT,"access" TEXT) STRICT;

CREATE TABLE "screen_news_coverage" (sheet_row INTEGER PRIMARY KEY,"university" TEXT,"full_name" TEXT,"years_searched" TEXT,"candidate_addresses" TEXT,"pages_fetched" TEXT,"not_archived_or_failed" TEXT,"readable_articles" TEXT,"dated_articles_in_the_years_searched" TEXT,"dated_outside_the_years_searched" TEXT,"no_publication_date_found" TEXT,"duplicates_same_title_and_date" TEXT,"matching_articles" TEXT,"matching_pages_without_a_date" TEXT,"earliest_matching_date" TEXT,"latest_matching_date" TEXT,"repeated_paragraphs_ignored" TEXT,"script_version" TEXT,"run_date" TEXT) STRICT;

CREATE TABLE "screen_taxonomy" (sheet_row INTEGER PRIMARY KEY,"category" TEXT,"scope" TEXT,"collection" TEXT,"locations" TEXT,"source_ids" TEXT) STRICT;

CREATE TABLE "screen_undated_news" (sheet_row INTEGER PRIMARY KEY,"university" TEXT,"date" TEXT,"title" TEXT,"bodies_mentioned" TEXT,"excerpt_one_mention" TEXT,"link" TEXT,"nrf_mentions" TEXT,"csir_mentions" TEXT,"denel_mentions" TEXT,"sentech_mentions" TEXT,"armscor_mentions" TEXT,"sandf_mentions" TEXT,"sita_mentions" TEXT,"tia_mentions" TEXT,"year" TEXT,"site_category" TEXT,"how_found" TEXT,"check" TEXT,"archived_copy" TEXT,"date_source" TEXT) STRICT;

CREATE INDEX by_content ON sources(sha256);

CREATE INDEX by_collection ON sources(category,folder);

CREATE INDEX by_screening_source ON screening_sources(source_id);

CREATE INDEX idx_capabilities_lead_source ON "capabilities"("lead_source");

CREATE INDEX idx_r01_institutions_parent_id ON "r01_institutions"("parent_id");

CREATE INDEX idx_r01_institutions_predecessor_id ON "r01_institutions"("predecessor_id");

CREATE INDEX idx_r01_institutions_identity_source ON "r01_institutions"("identity_source");

CREATE INDEX idx_episodes_capability_id ON "episodes"("capability_id");

CREATE INDEX idx_episodes_sponsor_id ON "episodes"("sponsor_id");

CREATE INDEX idx_coverage_source_id ON "coverage"("source_id");

CREATE INDEX idx_coverage_capability_id ON "coverage"("capability_id");

CREATE INDEX idx_r10_evidence_source_id ON "r10_evidence"("source_id");

CREATE INDEX idx_r10_evidence_search_id ON "r10_evidence"("search_id");

CREATE INDEX idx_r10_claims_capability_id ON "r10_claims"("capability_id");

CREATE INDEX idx_r10_claims_episode_id ON "r10_claims"("episode_id");

CREATE INDEX idx_r10_claims_actor_id ON "r10_claims"("actor_id");

CREATE INDEX idx_r10_claims_replaces ON "r10_claims"("replaces");

CREATE INDEX idx_links_claim_id ON "links"("claim_id");

CREATE INDEX idx_links_evidence_id ON "links"("evidence_id");

CREATE INDEX idx_roles_claim_id ON "roles"("claim_id");

CREATE INDEX idx_roles_actor_id ON "roles"("actor_id");

CREATE INDEX idx_roles_counterparty_id ON "roles"("counterparty_id");

CREATE INDEX idx_r02_direction_claim_id ON "r02_direction"("claim_id");

CREATE INDEX idx_r02_direction_responsible_id ON "r02_direction"("responsible_id");

CREATE INDEX idx_r02_direction_represented_id ON "r02_direction"("represented_id");

CREATE INDEX idx_r03_resources_claim_id ON "r03_resources"("claim_id");

CREATE INDEX idx_r03_resources_from_id ON "r03_resources"("from_id");

CREATE INDEX idx_r03_resources_to_id ON "r03_resources"("to_id");

CREATE INDEX idx_r04_formation_claim_id ON "r04_formation"("claim_id");

CREATE INDEX idx_r04_formation_holder_id ON "r04_formation"("holder_id");

CREATE INDEX idx_r04_formation_partner_id ON "r04_formation"("partner_id");

CREATE INDEX idx_r05_requirements_claim_id ON "r05_requirements"("claim_id");

CREATE INDEX idx_r05_requirements_buyer_id ON "r05_requirements"("buyer_id");

CREATE INDEX idx_r05_requirements_candidate_id ON "r05_requirements"("candidate_id");

CREATE INDEX idx_r06_coordination_claim_id ON "r06_coordination"("claim_id");

CREATE INDEX idx_r06_coordination_lead_id ON "r06_coordination"("lead_id");

CREATE INDEX idx_r06_coordination_participant_id ON "r06_coordination"("participant_id");

CREATE INDEX idx_r07_retention_claim_id ON "r07_retention"("claim_id");

CREATE INDEX idx_r07_retention_holder_id ON "r07_retention"("holder_id");

CREATE INDEX idx_r07_retention_baseline_claim ON "r07_retention"("baseline_claim");

CREATE INDEX idx_r08_tags_capability_id ON "r08_tags"("capability_id");

CREATE INDEX idx_r08_tags_claim_id ON "r08_tags"("claim_id");

CREATE INDEX idx_r09_comparison_capability_id ON "r09_comparison"("capability_id");

CREATE INDEX idx_r09_comparison_focal_claim ON "r09_comparison"("focal_claim");

CREATE INDEX idx_r09_comparison_comparator_claim ON "r09_comparison"("comparator_claim");

CREATE INDEX idx_r09_comparison_contrary_claim ON "r09_comparison"("contrary_claim");

CREATE INDEX idx_r11_interpretation_capability_id ON "r11_interpretation"("capability_id");

CREATE INDEX idx_r11_interpretation_episode_id ON "r11_interpretation"("episode_id");

CREATE INDEX idx_r11_interpretation_premise_claim ON "r11_interpretation"("premise_claim");

CREATE INDEX idx_r11_interpretation_outcome_claim ON "r11_interpretation"("outcome_claim");

CREATE INDEX idx_r11_interpretation_counterclaim ON "r11_interpretation"("counterclaim");

CREATE INDEX idx_r11_interpretation_comparison_id ON "r11_interpretation"("comparison_id");

CREATE INDEX idx_r01_forms_institution_id ON "r01_forms"("institution_id");

CREATE INDEX idx_r01_forms_actor_id ON "r01_forms"("actor_id");

CREATE INDEX idx_r01_forms_claim_id ON "r01_forms"("claim_id");

CREATE INDEX idx_r01_events_instrument_id ON "r01_events"("instrument_id");

CREATE INDEX idx_r01_events_claim_id ON "r01_events"("claim_id");

CREATE INDEX idx_r01_genealogy_event_id ON "r01_genealogy"("event_id");

CREATE INDEX idx_r01_genealogy_from_id ON "r01_genealogy"("from_id");

CREATE INDEX idx_r01_genealogy_to_id ON "r01_genealogy"("to_id");

CREATE INDEX idx_r01_genealogy_claim_id ON "r01_genealogy"("claim_id");

CREATE INDEX idx_r01_instruments_source_id ON "r01_instruments"("source_id");

CREATE INDEX idx_r01_instruments_amends_id ON "r01_instruments"("amends_id");

CREATE INDEX idx_r01_mandates_actor_id ON "r01_mandates"("actor_id");

CREATE INDEX idx_r01_mandates_instrument_id ON "r01_mandates"("instrument_id");

CREATE INDEX idx_r01_mandates_claim_id ON "r01_mandates"("claim_id");

CREATE INDEX idx_r01_relationships_from_id ON "r01_relationships"("from_id");

CREATE INDEX idx_r01_relationships_to_id ON "r01_relationships"("to_id");

CREATE INDEX idx_r01_relationships_claim_id ON "r01_relationships"("claim_id");

CREATE INDEX idx_r01_authority_actor_id ON "r01_authority"("actor_id");

CREATE INDEX idx_r01_authority_instrument_id ON "r01_authority"("instrument_id");

CREATE INDEX idx_r01_authority_claim_id ON "r01_authority"("claim_id");

CREATE INDEX idx_r01_inheritance_genealogy_id ON "r01_inheritance"("genealogy_id");

CREATE INDEX idx_r01_inheritance_baseline_claim ON "r01_inheritance"("baseline_claim");

CREATE INDEX idx_r01_inheritance_transfer_claim ON "r01_inheritance"("transfer_claim");

CREATE INDEX idx_r01_inheritance_follow_up_claim ON "r01_inheritance"("follow_up_claim");

CREATE INDEX idx_r01_functions_actor_id ON "r01_functions"("actor_id");

CREATE INDEX idx_r01_functions_claim_id ON "r01_functions"("claim_id");

CREATE INDEX idx_opportunity_links_listing_id ON "opportunity_links"("listing_id");

CREATE INDEX idx_opportunity_links_episode_id ON "opportunity_links"("episode_id");

CREATE INDEX idx_opportunity_links_claim_id ON "opportunity_links"("claim_id");

CREATE UNIQUE INDEX topic_code ON r08_topics(topic);

CREATE UNIQUE INDEX matrix_key ON selection_matrix(dimension,driver_family);

CREATE UNIQUE INDEX hemis_key ON screen_hemis_2005_2024(university,year,measure);

CREATE VIEW source_index AS
 SELECT source_id,canonical_source,title,folder,period,category,collection,copy_path,sha256,origin
 FROM sources WHERE eligibility NOT IN ('Hold for access review','Alias only')
 AND source_id=canonical_source;

CREATE VIEW claim_trace AS
 SELECT c.claim_id,c.actor_id,c.capability_id,c.episode_id,c.assertion,c.review,
 l.relation,l.reason,e.evidence_id,e.locator,e.lineage,e.capture,e.checked_by,
 s.source_id,s.canonical_source,s.title,s.sha256,s.eligibility,
 CASE WHEN l.relation='Supports' AND e.capture<>'OCR unchecked'
   AND lower(trim(e.checked_by))<>'pending' AND s.source_id=s.canonical_source
   AND s.eligibility IN ('Screen first','Primary','Reference','Analytical output','Validation only')
   THEN 1 ELSE 0 END verified_support
 FROM r10_claims c LEFT JOIN links l ON l.claim_id=c.claim_id
 LEFT JOIN r10_evidence e ON e.evidence_id=l.evidence_id
 LEFT JOIN sources s ON s.source_id=e.source_id;

CREATE VIEW claim_review_queue AS
 SELECT claim_id,review,sum(verified_support) support_count,
 count(DISTINCT CASE WHEN verified_support THEN lineage END) independent_lineages_to_check,
 sum(CASE WHEN relation='Contradicts' THEN 1 ELSE 0 END) contrary_links
 FROM claim_trace GROUP BY claim_id,review;

CREATE VIEW reviewed_claims AS
 SELECT c.* FROM r10_claims c JOIN claim_review_queue q USING(claim_id)
 WHERE c.review='Accepted' AND q.support_count>0;

CREATE VIEW validation_errors AS
 SELECT claim_id record_id,'Accepted claim lacks checked support' problem
 FROM claim_review_queue WHERE review='Accepted' AND support_count=0
 UNION ALL SELECT c.claim_id,'Claim and episode refer to different capabilities'
 FROM r10_claims c JOIN episodes p USING(episode_id) WHERE c.capability_id<>p.capability_id
 UNION ALL SELECT e.evidence_id,'Search and evidence refer to different source versions'
 FROM r10_evidence e JOIN coverage h USING(search_id) WHERE e.source_id<>h.source_id
 UNION ALL SELECT e.evidence_id,'Use the canonical source and record the consulted location in bounds'
 FROM r10_evidence e JOIN sources s USING(source_id) WHERE e.source_id<>s.canonical_source
 UNION ALL SELECT t.tag_id,'Tag must match the claim capability and differ from the primary topic'
 FROM r08_tags t JOIN capabilities k USING(capability_id) JOIN r10_claims c USING(claim_id)
 WHERE c.capability_id<>t.capability_id OR k.topic=t.topic
 UNION ALL SELECT o.match_id,'Unmatched episode, need or decision claim'
 FROM opportunity_links o JOIN r10_claims c USING(claim_id)
 WHERE c.episode_id IS NOT o.episode_id OR NOT EXISTS
 (SELECT 1 FROM r05_requirements r WHERE r.claim_id=o.claim_id AND r.need_key=o.need_key)
 UNION ALL SELECT x.comparison_id,'Accepted comparison requires reviewed underlying claims'
 FROM r09_comparison x WHERE x.review='Accepted' AND
 (x.focal_claim NOT IN (SELECT claim_id FROM reviewed_claims WHERE capability_id=x.capability_id)
 OR x.comparator_claim NOT IN (SELECT claim_id FROM reviewed_claims)
 OR (x.contrary_claim IS NOT NULL AND x.contrary_claim NOT IN (SELECT claim_id FROM reviewed_claims)))
 UNION ALL SELECT x.interpretation_id,'Accepted interpretation has an unresolved evidence dependency'
 FROM r11_interpretation x WHERE x.review='Accepted' AND
 (x.premise_claim NOT IN (SELECT claim_id FROM reviewed_claims)
 OR (x.outcome_claim IS NOT NULL AND x.outcome_claim NOT IN
    (SELECT claim_id FROM reviewed_claims WHERE capability_id=x.capability_id))
 OR (x.counterclaim IS NOT NULL AND x.counterclaim NOT IN (SELECT claim_id FROM reviewed_claims))
 OR (x.comparison_id IS NOT NULL AND x.comparison_id NOT IN
    (SELECT comparison_id FROM r09_comparison WHERE review='Accepted' AND capability_id=x.capability_id)));

CREATE VIEW r01_population AS
 SELECT g.actor,g.name,g.form,g.earlier_names,g.sources,g.verification,
 (SELECT count(*) FROM archive_register a WHERE a.institution=g.actor AND a.source_id IS NOT NULL) archive_files,
 (SELECT count(*) FROM screen_coverage s WHERE s.institution=g.actor AND s.status='Gap') baseline_gaps
 FROM screen_genealogy g;

CREATE VIEW r01_timeline AS
 SELECT e.event_id,e.effective_date,e.event_type,g.from_id,p.name AS earlier,
 g.to_id,n.name AS later,g.scope,g.legal_continuity,e.claim_id event_claim,g.claim_id genealogy_claim
 FROM r01_events e JOIN r01_genealogy g USING(event_id)
 JOIN r01_institutions p ON p.actor_id=g.from_id JOIN r01_institutions n ON n.actor_id=g.to_id
 JOIN reviewed_claims ec ON ec.claim_id=e.claim_id JOIN reviewed_claims gc ON gc.claim_id=g.claim_id;

CREATE VIEW r01_profiles AS
 SELECT a.actor_id,a.name,a.sphere,a.legal_form,a.valid_from,a.valid_to,f.institution_id,
 (SELECT count(*) FROM r01_mandates m JOIN reviewed_claims c USING(claim_id) WHERE m.actor_id=a.actor_id) mandates,
 (SELECT count(*) FROM r01_authority d JOIN reviewed_claims c USING(claim_id) WHERE d.actor_id=a.actor_id) rights,
 (SELECT count(DISTINCT c.capability_id) FROM r04_formation r JOIN reviewed_claims c USING(claim_id)
 WHERE r.holder_id=a.actor_id AND r.state IN ('Demonstrated','Mobilised','Sustained')) demonstrated_or_later,
 (SELECT count(DISTINCT c.episode_id) FROM roles r JOIN reviewed_claims c USING(claim_id)
 WHERE r.actor_id=a.actor_id) episodes_with_role
 FROM r01_institutions a LEFT JOIN r01_forms f ON f.actor_id=a.actor_id
 AND f.claim_id IN (SELECT claim_id FROM reviewed_claims);

CREATE VIEW procurement_queue AS
 SELECT d.document,d.buyer,d.role,d.reference,d.title,d.listings,d.review,
 EXISTS(SELECT 1 FROM listing_matches m WHERE m.document=d.document) AS has_listing_lead
 FROM screen_capability_and_demand d JOIN sources s ON s.source_id=d.document
 WHERE d.review='Screen first' AND s.eligibility='Screen first';

CREATE VIEW r01_new_sources AS
 SELECT s.source_id,s.canonical_source,s.title,s.folder,s.collection,s.eligibility,
 a.archive_id,a.category,a.status FROM sources s LEFT JOIN archive_register a USING(source_id)
 WHERE s.origin<>'Catalogue';

CREATE VIEW reviewed_assignments AS
 SELECT c.capability_id,c.episode_id,r.need_key,r.buyer_id,r.candidate_id,r.state,r.outcome,
 c.native_period,c.event_date,c.claim_id FROM r05_requirements r JOIN reviewed_claims c USING(claim_id);

CREATE VIEW register_progress AS SELECT m.sheet,m.table_name,m.id_prefix,
 (SELECT count(DISTINCT v.record_id) FROM revisions v WHERE v.table_name=m.table_name) imported_ids
 FROM register_map m;

CREATE TRIGGER guard_coverage_INSERT BEFORE INSERT ON coverage
                WHEN EXISTS (SELECT 1 FROM sources WHERE source_id=NEW.source_id
                             AND eligibility='Hold for access review')  AND NEW.availability NOT IN ('Restricted','Unavailable')
                BEGIN SELECT RAISE(ABORT,'Source on access hold'); END;

CREATE TRIGGER guard_coverage_UPDATE BEFORE UPDATE ON coverage
                WHEN EXISTS (SELECT 1 FROM sources WHERE source_id=NEW.source_id
                             AND eligibility='Hold for access review')  AND NEW.availability NOT IN ('Restricted','Unavailable')
                BEGIN SELECT RAISE(ABORT,'Source on access hold'); END;

CREATE TRIGGER guard_r10_evidence_INSERT BEFORE INSERT ON r10_evidence
                WHEN EXISTS (SELECT 1 FROM sources WHERE source_id=NEW.source_id
                             AND eligibility='Hold for access review') 
                BEGIN SELECT RAISE(ABORT,'Source on access hold'); END;

CREATE TRIGGER guard_r10_evidence_UPDATE BEFORE UPDATE ON r10_evidence
                WHEN EXISTS (SELECT 1 FROM sources WHERE source_id=NEW.source_id
                             AND eligibility='Hold for access review') 
                BEGIN SELECT RAISE(ABORT,'Source on access hold'); END;

CREATE TRIGGER guard_r01_institutions_INSERT BEFORE INSERT ON r01_institutions
                WHEN EXISTS (SELECT 1 FROM sources WHERE source_id=NEW.identity_source
                             AND eligibility='Hold for access review') 
                BEGIN SELECT RAISE(ABORT,'Source on access hold'); END;

CREATE TRIGGER guard_r01_institutions_UPDATE BEFORE UPDATE ON r01_institutions
                WHEN EXISTS (SELECT 1 FROM sources WHERE source_id=NEW.identity_source
                             AND eligibility='Hold for access review') 
                BEGIN SELECT RAISE(ABORT,'Source on access hold'); END;

CREATE TRIGGER guard_r01_instruments_INSERT BEFORE INSERT ON r01_instruments
                WHEN EXISTS (SELECT 1 FROM sources WHERE source_id=NEW.source_id
                             AND eligibility='Hold for access review') 
                BEGIN SELECT RAISE(ABORT,'Source on access hold'); END;

CREATE TRIGGER guard_r01_instruments_UPDATE BEFORE UPDATE ON r01_instruments
                WHEN EXISTS (SELECT 1 FROM sources WHERE source_id=NEW.source_id
                             AND eligibility='Hold for access review') 
                BEGIN SELECT RAISE(ABORT,'Source on access hold'); END;

CREATE TRIGGER guard_capabilities_INSERT BEFORE INSERT ON capabilities
                WHEN EXISTS (SELECT 1 FROM sources WHERE source_id=NEW.lead_source
                             AND eligibility='Hold for access review') 
                BEGIN SELECT RAISE(ABORT,'Source on access hold'); END;

CREATE TRIGGER guard_capabilities_UPDATE BEFORE UPDATE ON capabilities
                WHEN EXISTS (SELECT 1 FROM sources WHERE source_id=NEW.lead_source
                             AND eligibility='Hold for access review') 
                BEGIN SELECT RAISE(ABORT,'Source on access hold'); END;

COMMIT;
