"""Run with py -3.11 -B test_register.py. Uses only private temporary copies."""
from contextlib import closing
from pathlib import Path
from tempfile import TemporaryDirectory
import sqlite3
import unittest
from openpyxl import load_workbook
from intake import DB,WORK,ORIGINAL
from research import apply_batch,connect,scalar,verify
from workbook import check_copy,read_entries

class RegisterTests(unittest.TestCase):
    def setUp(self):
        self.db=sqlite3.connect(':memory:')
        self.addCleanup(self.db.close)
        self.db.row_factory=sqlite3.Row
        self.db.execute('PRAGMA foreign_keys=ON')
        with closing(connect(DB)) as db:
            db.backup(self.db)
        self.db.execute('PRAGMA trusted_schema=OFF')
        self.claim=dict(claim_id='CLM-9901',capability_id='CAP-9901',actor_id='ORG-9901',
                        source_voice='Fixture',assertion='Synthetic demonstration',claim_kind='Definition',
                        native_period='2005',time_scope='Study window',dual_use='Unassessed',coder='AA',
                        review='Accepted',reviewer='BB',reviewed_on='2026-12-28',decision_note='Test only')
        self.actor=dict(actor_id='ORG-9901',name='Synthetic institution',sphere='University',
                        identity_source='S0001',identity_locator='Test')
        self.ability=dict(capability_id='CAP-9901',action='Test',performance_test='Test',
                          use_context='Fixture',topic='X00')
        self.extract=dict(evidence_id='EVD-9901',source_id='S0001',locator='Test',exact_extract='Fixture',
                          capture='Native text',lineage='Test',checked_by='BB')
        self.link=dict(link_id='LNK-9901',claim_id='CLM-9901',evidence_id='EVD-9901',relation='Supports',reason='Test')
        self.base=[('r01_institutions',self.actor),('capabilities',self.ability),('r10_evidence',self.extract),
                   ('r10_claims',self.claim),('links',self.link)]

    def run_batch(self,pairs,**opts):
        # Fill optional columns exactly as a workbook read would.
        entries=[]
        for table,values in pairs:
            fields=[r[1] for r in self.db.execute('PRAGMA table_info('+table+')')]
            self.assertFalse(set(values)-set(fields))
            entries.append((table,{key:values.get(key) for key in fields},'fixture'))
        return apply_batch(self.db,entries,'fixture','0'*64,**opts)

    def test_structure(self):
        verify(self.db)
        check_copy(self.db,WORK)
        self.assertEqual(scalar(self.db,'SELECT count(*) FROM sources'),3865)
        self.assertEqual(scalar(self.db,'SELECT count(DISTINCT sha256) FROM sources'),3721)
        self.assertEqual(scalar(self.db,'SELECT count(*) FROM procurement_queue'),320)
        self.assertEqual(scalar(self.db,'SELECT count(*) FROM r01_population'),42)
        self.assertEqual(scalar(self.db,"SELECT count(*) FROM sources WHERE source_id='S0636'"),0)
        self.assertEqual(scalar(self.db,"SELECT count(*) FROM sources WHERE canonical_source='S0051'"),3)

    def test_real_excel_round_trip(self):
        with TemporaryDirectory() as temp:
            path=Path(temp)/'batch.xlsx'
            with closing(load_workbook(WORK)) as wb:
                for tab,values in self.base:
                    sheet=scalar(self.db,'SELECT sheet FROM register_map WHERE table_name=?',tab)
                    from model import slug
                    for col in wb[sheet][4]:
                        key=slug(col.value)
                        if key in values:
                            wb[sheet].cell(5,col.column,values[key])
                wb.save(path)
            entries=read_entries(self.db,path)
            self.assertEqual(apply_batch(self.db,entries,'test','x',dry=True),5)
            self.assertEqual(scalar(self.db,'SELECT count(*) FROM revisions'),0)
            self.assertEqual(apply_batch(self.db,entries,'test','x'),5)
            self.assertEqual(apply_batch(self.db,entries,'test','x'),0)
            self.assertEqual(scalar(self.db,'SELECT count(*) FROM reviewed_claims'),1)
            self.assertEqual(scalar(self.db,'SELECT count(*) FROM revisions'),5)

    def test_rollback(self):
        for change in [
            {'checked_by':'Pending'}, {'capture':'OCR unchecked'}, {'source_id':'S0634'},
            {'source_id':'S0636'}, {'source_id':'S1705'}]:
            self.base[2]=('r10_evidence',{**self.extract,**change})
            with self.assertRaises(ValueError):
                self.run_batch(self.base)
            self.assertEqual(scalar(self.db,'SELECT count(*) FROM revisions'),0)
        self.base[2]=('r10_evidence',self.extract)
        with self.assertRaisesRegex(ValueError,'checked support'):
            self.run_batch(self.base[:-1])
        self.claim['reviewer']='aa'
        with self.assertRaises(ValueError):
            self.run_batch(self.base)
        self.assertEqual(scalar(self.db,'SELECT count(*) FROM batches'),0)

    def test_review_and_revision(self):
        self.claim['review']='Pending'
        self.run_batch(self.base)
        self.assertEqual(scalar(self.db,'SELECT count(*) FROM reviewed_claims'),0)
        self.claim['review']='Accepted'
        with self.assertRaises(ValueError):
            self.run_batch(self.base)
        self.assertEqual(self.run_batch(self.base,allow_updates=True),1)
        self.assertEqual(scalar(self.db,'SELECT count(*) FROM reviewed_claims'),1)
        self.claim['assertion']='Different meaning'
        with self.assertRaises(ValueError):
            self.run_batch(self.base,allow_updates=True)
        self.assertEqual(scalar(self.db,'SELECT count(*) FROM revisions'),6)

    def test_multiple_predecessors(self):
        extra=[('r01_institutions',{**self.actor,'actor_id':'ORG-9902'}),
               ('r01_institutions',{**self.actor,'actor_id':'ORG-9903'}),
               ('r01_events',dict(event_id='EVT-9901',event_type='Merger',effective_date='2005',
                                  description='Fixture',claim_id='CLM-9901'))]
        for i in (2,3):
            extra.append(('r01_genealogy',dict(genealogy_id=f'GEN-990{i}',event_id='EVT-9901',
                          from_id=f'ORG-990{i}',to_id='ORG-9901',scope='Fixture',
                          legal_continuity='Unresolved',claim_id='CLM-9901')))
        self.run_batch(self.base+extra)
        self.assertEqual(scalar(self.db,'SELECT count(*) FROM r01_timeline'),2)

if __name__=='__main__':
    unittest.main(verbosity=2)
