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
