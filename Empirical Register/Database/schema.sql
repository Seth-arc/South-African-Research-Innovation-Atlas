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
INSERT INTO periods VALUES
 ('1979–1993',1979,1993,'Historical context'), ('1994–2004',1994,2004,'Historical context'),
 ('2005–2014',2005,2014,'Study window'), ('2015–2025',2015,2025,'Study window'),
 ('2026–2035',2026,2035,'Scenarios only');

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
CREATE INDEX by_content ON sources(sha256);
CREATE INDEX by_collection ON sources(category,folder);
CREATE VIEW source_index AS
 SELECT source_id,canonical_source,title,folder,period,category,collection,copy_path,sha256,origin
 FROM sources WHERE eligibility NOT IN ('Hold for access review','Alias only')
 AND source_id=canonical_source;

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
CREATE INDEX by_screening_source ON screening_sources(source_id);
CREATE TABLE listing_matches(
 document TEXT NOT NULL REFERENCES sources, listing_id TEXT NOT NULL REFERENCES screen_p01_listings(listing_id),
 PRIMARY KEY(document,listing_id)
) STRICT;
CREATE TABLE register_map(
 sheet TEXT PRIMARY KEY, table_name TEXT UNIQUE NOT NULL, id_prefix TEXT NOT NULL UNIQUE,
 description TEXT NOT NULL
) STRICT;
-- The workbook-derived register tables, indexes and enumerations are created
-- from the field dictionary before the views and review rules are installed.
