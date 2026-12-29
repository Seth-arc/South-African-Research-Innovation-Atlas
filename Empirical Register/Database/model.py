"""Codebook 1.1 contracts and additional R01 observation tables."""
import re

# Each dated actor remains the shared ORG key in the original workbook.
# Entity links group only those forms for which continuity is evidenced.
EXTRA = {
    'R01 Entities': ('INS', 'One persistent institution. Give separate entities distinct keys.', [
        ('Institution ID', 'text'), ('Preferred name', 'text'), ('Boundary note', 'text')]),
    'R01 Forms': ('FRMORG', 'Connect dated ORG identities to a persistent entity with documentary support.', [
        ('Form ID', 'text'), ('Institution ID', 'R01 Entities'), ('Actor ID', 'R01 Institutions'),
        ('Identity basis', 'text'), ('Claim ID', 'R10 Claims')]),
    'R01 Events': ('EVT', 'One historical event. Keep effective dates separate from publication dates.', [
        ('Event ID', 'text'), ('Event type', 'List • Event'), ('Effective date', 'text'),
        ('Description', 'text'), ('Instrument ID?', 'R01 Instruments'), ('Claim ID', 'R10 Claims')]),
    'R01 Genealogy': ('GEN', 'One dated connection per predecessor, successor and event. Document partial transfers.', [
        ('Genealogy ID', 'text'), ('Event ID', 'R01 Events'), ('From ID', 'R01 Institutions'),
        ('To ID', 'R01 Institutions'), ('Scope', 'text'), ('Legal continuity', 'List • Continuity'),
        ('Claim ID', 'R10 Claims')]),
    'R01 Instruments': ('LAW', 'One legal or governance instrument per version. Retain amendments as separate rows.', [
        ('Instrument ID', 'text'), ('Title', 'text'), ('Version', 'text'), ('Source ID', 'Sources'),
        ('Locator', 'text'), ('Published?', 'text'), ('Effective?', 'text'), ('Amends ID?', 'R01 Instruments')]),
    'R01 Mandates': ('MAN', 'One duty, power or limit at a precise clause. Use R02 for policy follow-up.', [
        ('Mandate ID', 'text'), ('Actor ID', 'R01 Institutions'), ('Instrument ID', 'R01 Instruments'),
        ('Clause', 'text'), ('Provision', 'text'), ('Valid from?', 'text'), ('Valid to?', 'text'),
        ('Claim ID', 'R10 Claims')]),
    'R01 Relationships': ('REL', 'One dated relationship including oversight, units, governance or dependency.', [
        ('Relationship ID', 'text'), ('From ID', 'R01 Institutions'), ('To ID', 'R01 Institutions'),
        ('Relationship', 'List • Relationship'), ('Scope', 'text'), ('Valid from?', 'text'),
        ('Valid to?', 'text'), ('Claim ID', 'R10 Claims')]),
    'R01 Authority': ('AUT', 'Distinguish formal and exercised powers. Record episode-specific exercise in Roles.', [
        ('Authority ID', 'text'), ('Actor ID', 'R01 Institutions'), ('Right', 'List • Right'),
        ('Basis', 'List • Authority'), ('Scope', 'text'), ('Instrument ID?', 'R01 Instruments'),
        ('Valid from?', 'text'), ('Valid to?', 'text'), ('Claim ID', 'R10 Claims')]),
    'R01 Inheritance': ('INH', 'One object of transfer. Use separate claims for baseline, transfer and later continuity.', [
        ('Inheritance ID', 'text'), ('Genealogy ID', 'R01 Genealogy'), ('Object', 'text'),
        ('Baseline claim?', 'R10 Claims'), ('Transfer claim?', 'R10 Claims'),
        ('Follow up claim?', 'R10 Claims'), ('Continuity', 'List • Continuity'), ('Limitations', 'text')]),
    'R01 Functions': ('FNC', 'One technical function at a dated actor. Link actual assignments through episodes.', [
        ('Function ID', 'text'), ('Actor ID', 'R01 Institutions'), ('Technical function', 'List • Technical'),
        ('Capacity or assignment', 'List • Observation'), ('Claim ID', 'R10 Claims')]),
    'Opportunity links': ('OPL', 'Connect one reconciled listing and lot to an episode. Repeat for additional listings.', [
        ('Match ID', 'text'), ('Listing ID', 'P01 Listings'), ('Lot', 'text'), ('Need key', 'text'),
        ('Episode ID', 'Episodes'), ('Claim ID', 'R10 Claims'), ('Reason', 'text')]),
}
EXTRA_LISTS = {
    'Event': ['Establishment','Merger','Incorporation','Renaming','Redesignation','Transfer',
              'Separation','Restructuring','Dissolution','Amendment','Other'],
    'Continuity': ['Established','Partial','Absent','Unresolved'],
    'Relationship': ['Unit of','Overseen by','Accountable to','Owned by','Represented on',
                     'Dependent on','Partner of','Other'],
    'Authority': ['Formal','Delegated','Exercised','Contested','Constrained'],
    'Observation': ['Mandated','Demonstrated','Assigned','Exercised','Unresolved'],
    'Technical': ['Fundamental research','Applied research','Design and engineering','Prototyping',
                  'Testing and qualification','Manufacturing','Systems integration','Deployment and commissioning',
                  'Operations and maintenance','Training and skills formation','Technology transfer','Adaptation and upgrading']
}

def slug(label):
    return re.sub('[^a-z0-9]+', '_', label.lower()).strip('_')

def ident(label):
    if not re.fullmatch('[a-z][a-z0-9_]*', label):
        raise ValueError(f'Invalid SQL identifier {label!r}')
    return '"' + label + '"'

def require(ok, message):
    if not ok:
        raise ValueError(message)

def literal(value):
    return "'" + value.replace("'", "''") + "'"

CHECKS = {
    'r01_institutions': ['actor_id IS NOT parent_id AND actor_id IS NOT predecessor_id'],
    'r01_forms': ['UNIQUE(actor_id)'],
    'r01_genealogy': ['from_id <> to_id', 'UNIQUE(event_id,from_id,to_id,scope)'],
    'r01_relationships': ['from_id <> to_id'],
    'r01_instruments': ['instrument_id IS NOT amends_id'],
    'r01_inheritance': ["continuity='Unresolved' OR (baseline_claim IS NOT NULL AND follow_up_claim IS NOT NULL)"],
    'r10_claims': ['claim_id IS NOT replaces',
        """review <> 'Accepted' OR (reviewer IS NOT NULL AND lower(trim(reviewer)) <> lower(trim(coder))
        AND reviewed_on IS NOT NULL AND decision_note IS NOT NULL AND date(reviewed_on,'+0 days') IS reviewed_on)"""],
    'links': ['UNIQUE(claim_id,evidence_id)'],
    'r03_resources': ["""CASE value_state WHEN 'Reported' THEN amount IS NOT NULL AND amount<>0 AND currency IS NOT NULL
        WHEN 'Explicit zero' THEN amount IS 0 AND currency IS NOT NULL ELSE amount IS NULL END"""],
    'r04_formation': ["""CASE value_state WHEN 'Reported' THEN value IS NOT NULL AND value<>0
        WHEN 'Explicit zero' THEN value IS 0 ELSE value IS NULL END"""],
    'r08_tags': ['UNIQUE(capability_id,topic,claim_id)'],
    'r09_comparison': ['focal_claim<>comparator_claim', "mode<>'Scenario' OR assumptions IS NOT NULL",
                       "review<>'Accepted' OR reviewer IS NOT NULL"],
    'r11_interpretation': ["review<>'Accepted' OR reviewer IS NOT NULL",
                           "effect='Unresolved' OR outcome_claim IS NOT NULL", 'premise_claim IS NOT outcome_claim']
}

def create_model(db, sheet):
    """Derive required fields, pick lists and foreign keys directly from the frozen dictionary."""
    starts = {r[0]: (r[1],r[4]) for r in sheet['Start'].iter_rows(min_row=5,max_row=23,values_only=True)
              if r[1] != 'Reference'}
    specs = {s: [] for s in starts}
    for name,label,needed,kind,guide in sheet['Dictionary'].iter_rows(min_row=5,values_only=True):
        specs[name].append((label,needed,kind,guide))
    require(sum(map(len,specs.values())) == 187 and len(starts)==17, 'Unexpected codebook edition')
    picks = {col[0]:[v for v in col[1:] if v] for col in zip(*sheet['Choices'].iter_rows(min_row=4,values_only=True))}
    require(len(picks)==39,'Choice lists changed')
    picks.update(EXTRA_LISTS)
    for name, opts in picks.items():
        db.executemany('INSERT INTO vocabulary VALUES (?,?,?)',[(name,v,i+1) for i,v in enumerate(opts)])
    for name,(prefix,desc,fields) in EXTRA.items():
        starts[name]=(prefix,desc)
        specs[name]=[(label.rstrip('?'), 'If relevant' if label.endswith('?') else 'Yes',
                      kind if kind=='text' or kind.startswith('List') else 'ID from '+kind, desc)
                     for label,kind in fields]
    keys = {s:(slug(s),slug(fields[0][0])) for s,fields in specs.items()}
    keys.update({'Sources':('sources','source_id'),'P01 Listings':('screen_p01_listings','listing_id')})
    for s,fields in specs.items():
        table,pk=keys[s]
        prefix,desc=starts[s]
        db.execute('INSERT INTO register_map VALUES (?,?,?,?)',(s,table,prefix,desc))
        cols, refs=[],[]
        for label,required,rule,guide in fields:
            field=slug(label)
            db.execute('INSERT INTO fields VALUES (?,?,?,?,?,?,?)',(s,table,field,label,required,rule,guide))
            col=ident(field)
            code=col+(' REAL' if rule=='number' else ' TEXT')
            if field==pk:
                code+=f" PRIMARY KEY CHECK({col} GLOB '{prefix}-[0-9][0-9][0-9][0-9]*' AND substr({col},{len(prefix)+2}) NOT GLOB '*[^0-9]*')"
            elif required=='Yes':
                code+=' NOT NULL'
            if rule!='number':
                code+=f" CHECK(length(trim({col}))>0)"
            if rule.startswith('ID from '):
                target,key=keys[rule[8:]]
                code+=f' REFERENCES {ident(target)}({ident(key)}) DEFERRABLE INITIALLY DEFERRED'
                refs.append(col)
            if rule.startswith('List'):
                allowed=','.join(map(literal,picks[rule.split('• ')[1]]))
                code+=f' CHECK({col} IN ({allowed}))'
            cols.append(code)
        for check in CHECKS.get(table,[]):
            cols.append(check if check.startswith('UNIQUE') else f'CHECK({check})')
        db.execute(f'CREATE TABLE {ident(table)} (\n  '+',\n  '.join(cols)+'\n) STRICT')
        for col in refs:
            db.execute(f'CREATE INDEX idx_{table}_{col.strip(chr(34))} ON {ident(table)}({col})')
