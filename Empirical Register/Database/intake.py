"""Read immutable baseline snapshots. Discovery rows are never accepted claims."""
import csv
import hashlib
import json
import os
from pathlib import Path

from model import slug,ident,require

HERE=Path(__file__).resolve().parent
REG=HERE.parent
ROOT=REG.parent
CORPUS=ROOT/'Corpus Taxonomy'
ORIGINAL=REG/'Empirical register.xlsx'
RESEARCH=ROOT/'Research registers.xlsx'
BOOK=ROOT/'Capability codebook.pdf'
WORK=REG/'Working register.xlsx'
DB=HERE/'Research.sqlite'
HOLD='Hold for access review'

def native(file):
    path=str(file.absolute())
    return chr(92)*2+'?'+chr(92)+path if os.name=='nt' and not path.startswith(chr(92)) else path

def digest(f):
    with open(native(f),'rb') as stream:
        return hashlib.file_digest(stream,'sha256').hexdigest()

def register_input(db,file):
    db.execute('INSERT INTO inputs VALUES(?,?,?)',(file.relative_to(ROOT).as_posix(),digest(file),os.stat(native(file)).st_size))

def read_csv(file):
    with open(native(file),encoding='utf-8-sig',newline='') as stream:
        return list(csv.DictReader(stream))

def path_for(rel):
    file=CORPUS/rel
    require(not Path(rel).is_absolute() and '..' not in Path(rel).parts, 'Invalid source path')
    return file

def add_location(db,r,origin):
    sid=r['source_id']
    hold=r['eligibility']==HOLD
    # Protect held titles, filenames and notes even in generic exports.
    path=None if hold else r['copy_path']
    require(os.stat(native(path_for(r['copy_path']))).st_size==int(r['bytes']),f'Size mismatch for {sid}')
    db.execute('INSERT INTO sources VALUES('+','.join(['?']*17)+')',(
        sid,r['canonical_source'],r['sha256'],int(r['bytes']),'Access review required' if hold else r['title'],
        r['folder'],r['category'],r['collection'],r['period'],r['year_basis'],r.get('atlas_code') or None,
        r.get('register_id') or None,r['access'],r['eligibility'],path,origin,
        json.dumps({} if hold else r,ensure_ascii=False)))

def catalog(db,wb):
    file=CORPUS/'Catalogue.csv'
    register_input(db,file)
    original={row[0]:row for row in wb['Sources'].iter_rows(min_row=5,values_only=True)}
    canonical={}
    for r in read_csv(file):
        sid=r['source_id']
        old=original.pop(sid)
        require((old[10],old[18],old[8],old[17])==(r['sha256'],r['canonical_source'],r['eligibility'],r['access']),
                'Inventory disagreement at '+sid)
        add_location(db,r,'Catalogue')
        require(canonical.setdefault(r['sha256'],r['canonical_source'])==r['canonical_source'],'Conflicting canonical ID')
    require(not original and len(canonical)==3501,'Unexpected input snapshot')
    highest=db.execute('SELECT max(CAST(substr(source_id,2) AS INTEGER)) FROM sources').fetchone()[0]
    return canonical,highest

def table(db,table,head,records,name,description,links=None):
    cols=[slug('year '+c if c[0].isdigit() else c) for c in head]
    require(len(set(cols))==len(cols),f'Ambiguous columns in {name}')
    definitions=[]
    for c in cols:
        kind=(links or {}).get(c,'TEXT')
        definitions.append(ident(c)+' '+kind)
    db.execute(f'CREATE TABLE {ident(table)} (sheet_row INTEGER PRIMARY KEY,'+','.join(definitions)+') STRICT')
    data=list(records)
    db.executemany(f'INSERT INTO {ident(table)} VALUES('+','.join(['?']*(len(cols)+1))+')',data)
    db.execute('INSERT INTO register_index VALUES(?,?,?,?)',(table,name,description,len(data)))

def archive(db,canonical,last):
    base,=CORPUS.glob('13 */*Establishment*')
    supp,=CORPUS.glob('13 */*Supplement*')
    source=base/'Source_Register.csv'
    register_input(db,source)
    records=read_csv(source)
    additions=[]
    for r in sorted(records,key=lambda r:int(r['ID'])):
        if r['Archive path']:
            folder=supp if r['Archive volume'].startswith('Research') else base
            additions.append((folder/r['Archive path'],r))
    statutes=sorted(CORPUS.glob('08 */*/*tatute*.pdf'))
    require(len(additions)==258 and len(statutes)==6,'Archive snapshot changed')
    for number,(file,r) in enumerate(additions+[(f,None) for f in statutes],last+1):
        rel=file.relative_to(CORPUS)
        sha=digest(file)
        sid=f'S{number:04d}'
        if r:
            require(sha==r['SHA256'],'Archive hash mismatch '+r['ID'])
            r['Location']=sid
        key=canonical.setdefault(sha,sid)
        new=dict(source_id=sid,canonical_source=key,sha256=sha,bytes=os.stat(native(file)).st_size,
                 title=r['Title'] if r else file.stem, folder=r['Institution'] if r else rel.parts[1],
                 category=rel.parts[0],collection=r['Category'] if r else 'Institutional statutes',
                 period=r['Date'] if r else '',year_basis='Archive date field' if r else '',
                 access='Review before sharing',eligibility='Screen first' if key==sid else 'Alias only',
                 copy_path=rel.as_posix(),archive_id=r['ID'] if r else None)
        add_location(db,new,'Archive v1.3' if r else 'Loose statute')
    for r in records:
        db.execute('INSERT INTO archive_register VALUES(?,?,?,?,?,?,?)',
                   (r['ID'],r['Institution'],r['Category'],r['Title'],r['Status'],r.get('Location'),json.dumps(r,ensure_ascii=False)))
    for file in sorted(base.glob('*.csv')):
        if file==source: continue
        register_input(db,file)
        data=read_csv(file)
        table(db,'archive_'+slug(file.stem),list(data[0]),
              ((i,*r.values()) for i,r in enumerate(data,2)),file.name,'Archive v1.3 • discovery and recovery records')

def screening(db,wb):
    import re
    intro={r[0]:(r[1],r[2]) for r in wb['Start'].iter_rows(min_row=5,values_only=True)}
    known={x[0] for x in db.execute('SELECT source_id FROM sources')}
    linkcols={'source','source_id','source_ids','sources','document','canonical','canonical_source','workbook_source'}
    for s,(expected,description) in intro.items():
        ws=wb[s]
        tab='screen_'+slug(s)
        it=ws.iter_rows(min_row=4,values_only=True)
        head=next(it)
        cols=[slug(c) for c in head]
        constraints={c:'TEXT REFERENCES sources(source_id)' for c in cols if c in
                     ('source_id','canonical','canonical_source','workbook_source')}
        if 'document' in cols:
            constraints['document']='TEXT NOT NULL REFERENCES sources(source_id)'
        if s=='P01 Listings': constraints['listing_id']='TEXT NOT NULL UNIQUE'
        if s=='HEMIS 2005-2024': constraints.update(year='INTEGER',value='REAL')
        data=[]
        refs=[]
        for i,row in enumerate(it,5):
            if not any(v is not None for v in row): continue
            data.append((i,*row))
            ids=set()
            for col,value in zip(cols,row):
                if col in linkcols and value:
                    ids.update(re.findall(r'\bS\d{4,}\b',str(value)))
            require(ids<=known,f'Unknown source in {s} row {i}')
            refs.extend((tab,i,x) for x in sorted(ids))
        require(len(data)==expected,f'{s} expected {expected} rows, read {len(data)}')
        table(db,tab,head,data,s,description,constraints)
        db.executemany('INSERT INTO screening_sources VALUES(?,?,?)',refs)
    for doc,listing,sha in db.execute('SELECT document,listings,sha256 FROM screen_documents'):
        require(db.execute('SELECT 1 FROM sources WHERE source_id=? AND sha256=?',(doc,sha)).fetchone(),
                'Document mismatch '+doc)
        for lid in set(re.findall(r'L\d+',listing or '')):
            db.execute('INSERT INTO listing_matches VALUES(?,?)',(doc,lid))
    db.execute('CREATE UNIQUE INDEX hemis_key ON screen_hemis_2005_2024(university,year,measure)')

def references(db,wb):
    for name,tab in [('R08 Topics','r08_topics'),('Matrix','selection_matrix')]:
        it=wb[name].iter_rows(min_row=4,values_only=True)
        head=next(it)
        data=[(i,*r) for i,r in enumerate(it,5)]
        table(db,tab,head,data,name,'Codebook reference')
    db.execute('CREATE UNIQUE INDEX topic_code ON r08_topics(topic)')
    db.execute('CREATE UNIQUE INDEX matrix_key ON selection_matrix(dimension,driver_family)')
