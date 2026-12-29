"""Private single-user research database. Run with Python 3.11 + openpyxl 3.1."""
import argparse
from contextlib import closing
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import sqlite3
import sys
from tempfile import TemporaryDirectory

from openpyxl import load_workbook
from intake import (DB, WORK, REG, ROOT, ORIGINAL, RESEARCH, BOOK, CORPUS, HERE, HOLD,
                    digest, register_input, read_csv, catalog, archive, references, screening, path_for)
from model import create_model, ident, require
from workbook import working_copy, read_entries

def connect(file, mode='ro'):
    db=sqlite3.connect(file.as_uri()+'?mode='+mode,uri=True)
    db.row_factory=sqlite3.Row
    db.execute('PRAGMA foreign_keys=ON')
    db.execute('PRAGMA trusted_schema=OFF')
    return db

def scalar(db,sql,*args):
    return db.execute(sql,args).fetchone()[0]

def schema(db):
    db.executescript((HERE/'schema.sql').read_text(encoding='utf8'))
    for f in (ORIGINAL,RESEARCH,BOOK):
        register_input(db,f)
    with closing(load_workbook(ORIGINAL,read_only=True)) as wb:
        create_model(db,wb)
        references(db,wb)
        archive(db,*catalog(db,wb))
    with closing(load_workbook(RESEARCH,read_only=True)) as wb:
        screening(db,wb)
    db.execute("INSERT INTO metadata VALUES('codebook','1.1')")
    db.execute("INSERT INTO metadata VALUES('built_utc',CURRENT_TIMESTAMP)")
    db.execute("INSERT INTO metadata VALUES('scope','Private working database. Local extensions are provisional.')")
    db.executescript((HERE/'review.sql').read_text(encoding='utf8'))
    for tab,col in [('coverage','source_id'),('r10_evidence','source_id'),('r01_institutions','identity_source'),
                    ('r01_instruments','source_id'),('capabilities','lead_source')]:
        for action in ('INSERT','UPDATE'):
            allowed=" AND NEW.availability NOT IN ('Restricted','Unavailable')" if tab=='coverage' else ''
            db.execute(f"""CREATE TRIGGER guard_{tab}_{action} BEFORE {action} ON {tab}
                WHEN EXISTS (SELECT 1 FROM sources WHERE source_id=NEW.{col}
                             AND eligibility='{HOLD}') {allowed}
                BEGIN SELECT RAISE(ABORT,'Source on access hold'); END""")
    db.commit()

def validate(db):
    fk=db.execute('PRAGMA foreign_key_check').fetchmany(5)
    if fk:
        errors=[]
        for tab,rowid,parent,_ in fk:
            record=scalar(db,f'SELECT * FROM {ident(tab)} WHERE rowid=?',rowid)
            errors.append(f'{tab} {record} needs a valid key from {parent}')
        raise ValueError(' | '.join(errors))
    errors=db.execute('SELECT * FROM validation_errors LIMIT 8').fetchall()
    require(not errors,' | '.join(f'{k}: {why}' for k,why in errors))
    require(not scalar(db,"""SELECT count(*) FROM sources s JOIN sources c ON c.source_id=s.canonical_source
                             WHERE c.source_id<>c.canonical_source OR c.sha256<>s.sha256"""),'Invalid canonical chain')
    require(not scalar(db,"""SELECT count(*) FROM screen_documents d JOIN sources s ON s.source_id=d.document
        WHERE d.sha256<>s.sha256 OR (d.review='Hold')<>(s.eligibility='Hold for access review')"""),'Screening mismatch')
    require(not scalar(db,"""SELECT count(*) FROM screen_duplicates d LEFT JOIN sources s USING(source_id)
        WHERE d.sha256 IS NOT s.sha256 OR d.canonical_source IS NOT s.canonical_source"""),'Duplicate crosswalk mismatch')

def verify(db,files=False):
    require(scalar(db,'PRAGMA integrity_check')=='ok','SQLite integrity check failed')
    validate(db)
    for name, in db.execute("SELECT name FROM sqlite_schema WHERE type='view'"):
        db.execute('SELECT * FROM '+ident(name)+' LIMIT 1').fetchall()
    for tab,n in db.execute('SELECT table_name,baseline_rows FROM register_index'):
        require(scalar(db,'SELECT count(*) FROM '+ident(tab))==n,'Reference count changed in '+tab)
    for filename,sha in db.execute('SELECT filename,sha256 FROM inputs'):
        require(digest(ROOT/filename)==sha,'Input snapshot changed: '+filename)
    if files:
        paths={r['source_id']:r['copy_path'] for r in read_csv(CORPUS/'Catalogue.csv')}
        count=0
        for sid,rel,sha in db.execute('SELECT source_id,copy_path,sha256 FROM sources'):
            require(digest(path_for(rel or paths[sid]))==sha,'Changed source '+sid)
            count+=1
        print(f'{count} file hashes verified')
    print('Integrity, relationships, reference counts, views and input fingerprints passed.')

def status(db):
    print('Sources | locations | distinct contents')
    for row in db.execute("""SELECT origin,count(*),count(DISTINCT sha256) FROM sources GROUP BY origin
                       UNION ALL SELECT 'Total',count(*),count(DISTINCT sha256) FROM sources"""):
        print(*row,sep=' | ')
    print('Access holds:',scalar(db,'SELECT count(*) FROM sources WHERE eligibility=?',HOLD))
    print('Procurement candidates outside holds:',scalar(db,'SELECT count(*) FROM procurement_queue'))
    print('Archive entries without attached documents:',scalar(db,'SELECT count(*) FROM archive_register WHERE source_id IS NULL'))
    print('Accepted claims with checked support:',scalar(db,'SELECT count(*) FROM reviewed_claims'))
    print('Entry sheets:',scalar(db,'SELECT count(*) FROM register_map'))
    for name,n in db.execute('SELECT sheet,imported_ids FROM register_progress WHERE imported_ids>0'):
        print(' ',name,n)

def backup(db):
    stamp=datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')
    target=HERE/'snapshots'/('Research-'+stamp+'.sqlite')
    target.parent.mkdir(exist_ok=True)
    target.touch(exist_ok=False)
    with closing(connect(target,'rw')) as copy:
        db.backup(copy)
        require(scalar(copy,'PRAGMA integrity_check')=='ok','Snapshot failed')
    print('Snapshot:',target.name)
    return target

def apply_batch(db,entries,filename,sha,allow_updates=False,dry=False):
    """Apply an additive batch atomically. Never interpret an absent row as a deletion."""
    db.execute('BEGIN IMMEDIATE')
    try:
        batch=db.execute('INSERT INTO batches(filename,sha256) VALUES(?,?)',(filename,sha)).lastrowid
        changed=0
        for tab,record,where in entries:
            pk=next(iter(record))
            key=record[pk]
            table=ident(tab)
            old=db.execute(f'SELECT * FROM {table} WHERE {ident(pk)}=?',(key,)).fetchone()
            if old and dict(old)==record: continue
            try:
                if old:
                    require(allow_updates, f'{key} exists with different values. Check the difference before using --update.')
                    if tab=='r10_evidence':
                        require(all(old[k]==v for k,v in record.items() if k not in ('checked_by','capture')),
                                'Changed evidence needs a new ID')
                    if tab in ('r10_claims','r09_comparison','r11_interpretation'):
                        if tab=='r10_claims' or old['review']=='Accepted':
                            require(all(old[k]==v for k,v in record.items() if k not in
                                    ('review','reviewer','reviewed_on','decision_note')),
                                    'Changed meaning needs a new ID')
                    cols=[k for k in record if k!=pk]
                    sql=','.join(ident(k)+'=?' for k in cols)
                    db.execute(f'UPDATE {table} SET {sql} WHERE {ident(pk)}=?',[record[k] for k in cols]+[key])
                else:
                    cols=','.join(map(ident,record))
                    db.execute(f'INSERT INTO {table} ({cols}) VALUES ('+','.join('?' for _ in record)+')',tuple(record.values()))
                db.execute('INSERT INTO revisions(batch_id,table_name,record_id,previous_json,current_json) VALUES(?,?,?,?,?)',
                           (batch,tab,key,json.dumps(dict(old)) if old else None,json.dumps(record)))
                changed+=1
            except (sqlite3.Error,ValueError) as exc:
                raise ValueError(f'{where} ({key}): {exc}') from exc
        validate(db)
        if dry or not changed:
            db.rollback()
        else:
            db.execute('UPDATE batches SET changed_rows=? WHERE batch_id=?',(changed,batch))
            db.commit()
        return changed
    except BaseException:
        db.rollback()
        raise

def build():
    require(not DB.exists() and not WORK.exists(),'Build only creates new files. Existing working data is protected.')
    with TemporaryDirectory(dir=HERE) as tmp:
        # The workbook links are relative to the register directory. Check them at the final path.
        staged=Path(tmp)/DB.name
        with closing(connect(staged,'rwc')) as db:
            schema(db)
            entries=read_entries(db,ORIGINAL)
            apply_batch(db,entries,ORIGINAL.name,digest(ORIGINAL))
            verify(db)
            status(db)
            working_copy(db,Path(tmp)/WORK.name)
        # Exclusive publishing on Windows. Refuse to replace any working file.
        for target in (DB,WORK):
            os.link(Path(tmp)/target.name,target)
    with closing(connect(DB)) as db:
        backup(db)

def browse(db):
    """Search eligible canonical sources without displaying restricted records."""
    term=input('Source ID, institution, title or collection: ').strip().casefold()
    if not term:
        return
    matches=[]
    for row in db.execute("""SELECT source_id,folder,title,period,collection FROM source_index
                           ORDER BY source_id"""):
        label=' | '.join(str(v) for v in row if v)
        if term in label.casefold():
            matches.append(label)
    for label in matches[:30]:
        print(label)
    print(f'{len(matches)} matches. Up to 30 shown. Open the S key on the Sources sheet.')

def run():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command',choices=['build','status','check','validate','import','backup','search'])
    parser.add_argument('--files',action='store_true',help='Hash every registered source during check')
    parser.add_argument('--workbook',type=Path,default=WORK)
    parser.add_argument('--update',action='store_true',help='Permit explicit changes to existing rows and record revisions')
    args=parser.parse_args()
    if args.command=='build': return build()
    require(DB.exists(),'No local Research.sqlite found')
    with closing(connect(DB,'rw' if args.command=='import' else 'ro')) as db:
        if args.command=='check': verify(db,args.files)
        elif args.command=='status': status(db)
        elif args.command=='search': browse(db)
        elif args.command=='backup': backup(db)
        else:
            file=args.workbook
            sha=digest(file)
            entries=read_entries(db,file)
            require(sha==digest(file),'Workbook changed during reading')
            batch=(entries,file.name,sha,args.update)
            with closing(sqlite3.connect(':memory:')) as trial:
                trial.row_factory=sqlite3.Row
                trial.execute('PRAGMA foreign_keys=ON')
                db.backup(trial)
                n=apply_batch(trial,*batch,dry=True)
            print(f'Validated {len(entries)} rows. {n} additions or changes.')
            if n and args.command=='import':
                backup(db)
                print('Imported:',apply_batch(db,*batch))

if __name__=='__main__':
    try: run()
    except (ValueError,sqlite3.Error,OSError) as exc:
        sys.exit('Database: '+str(exc))
