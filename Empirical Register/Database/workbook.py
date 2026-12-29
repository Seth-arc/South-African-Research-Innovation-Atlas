"""Excel is an editable batch input. The original workbooks are preserved."""
import json
from copy import copy
from datetime import date, datetime
from urllib.parse import quote,unquote
from pathlib import Path
from zipfile import ZipFile
from xml.etree import ElementTree as ET

from openpyxl import load_workbook
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.utils import get_column_letter
from openpyxl.worksheet.datavalidation import DataValidation
from openpyxl.worksheet.hyperlink import Hyperlink
from intake import BOOK, WORK, ORIGINAL, native, digest, HOLD
from model import EXTRA, EXTRA_LISTS, ident, require, slug

def extension(wb, name, prefix, description, fields):
    ws=wb.create_sheet(name)
    ws.freeze_panes='B5'
    ws.sheet_view.showGridLines=False
    ws.sheet_view.zoomScale=85
    ws.sheet_properties.tabColor='A24C2D'
    ws.auto_filter.ref='A4:'+get_column_letter(len(fields))+'504'
    for i,value in enumerate([name,description,f'{prefix}-0001 and up.   * Required.    Enter IDs and dates as text.    Return to Start'],1):
        ws.merge_cells(start_row=i,start_column=1,end_row=i,end_column=len(fields))
        c=ws.cell(i,1,value)
        c.font=Font(name='Aptos',size=15 if i==1 else 11,bold=i==1,color='FFFFFF' if i==1 else '163B42')
        c.fill=PatternFill('solid',fgColor='163B42' if i==1 else 'E5EEEC')
        c.alignment=Alignment(vertical='center',wrap_text=True,indent=1)
        ws.row_dimensions[i].height=34 if i==1 else 39
    ws['A3'].hyperlink=Hyperlink(ref='A3',location="'Start'!A1")
    for j,(key,kind) in enumerate(fields,1):
        title=key.rstrip('?')+('' if key.endswith('?') else ' *')
        col=get_column_letter(j)
        ws.column_dimensions[col].width=43 if kind=='text' and 'ID' not in key else 29
        c=ws.cell(4,j,title)
        c.font=Font(name='Aptos',bold=True,color='FFFFFF')
        c.fill=PatternFill('solid',fgColor='2F5B60')
        c.alignment=Alignment(vertical='center',wrap_text=True,indent=1)
        ws.row_dimensions[4].height=33
        if kind.startswith('List'):
            opts=kind.split('• ')[1]
            if opts in EXTRA_LISTS:
                formula='"'+','.join(EXTRA_LISTS[opts])+'"'
                if len(formula)>255:
                    formula='TechnicalFunctions'
            else:
                formula='Pick_'+opts
        elif kind=='Sources': formula='IDs_Sources'
        elif kind in ('R01 Institutions','Episodes','R10 Claims'): formula='IDs_'+kind.replace(' ','_')
        elif kind in EXTRA: formula='IDs_'+kind.replace(' ','_')
        else: formula=None
        if formula:
            dv=DataValidation(type='list',formula1=formula,allow_blank=True,showErrorMessage=True)
            dv.error='Choose a registered value or add the parent record first.'
            ws.add_data_validation(dv)
            dv.add(f'{col}5:{col}504')
        for i in range(5,505):
            c=ws.cell(i,j)
            c.number_format='@'
            c.alignment=Alignment(wrap_text=True,vertical='top')
            c.font=Font(name='Aptos',color='155A92',size=11)
            if i%2==0: c.fill=PatternFill('solid',fgColor='F0F6F5')

def working_copy(db,target):
    from openpyxl.workbook.defined_name import DefinedName
    wb=load_workbook(ORIGINAL)
    start=wb['Start']
    start['A3'].hyperlink='../'+quote(BOOK.name)
    ws=wb['Sources']
    initial=ws.max_row
    extras=db.execute("SELECT * FROM sources WHERE origin<>'Catalogue' ORDER BY source_id").fetchall()
    for r in extras:
        meta=json.loads(r['metadata_json'])
        values=[r['source_id'],r['folder'],r['title'],'Open',r['period'],None,r['year_basis'],None,
                r['eligibility'],('Archive '+meta['archive_id']) if meta['archive_id'] else None,r['sha256'],
                r['canonical_source'] if r['source_id']!=r['canonical_source'] else None,r['copy_path'],
                r['collection'],None,r['category'],None,r['access'],r['canonical_source'],None,r['origin'],
                'File hash checked. Screen contents.',None]
        ws.append(values)
        i=ws.max_row
        ws.row_dimensions[i].height=85
        for j in range(1,24):
            c=ws.cell(i,j)
            c._style=copy(ws.cell(initial,j)._style)
            if c.data_type=='f': c.data_type='s'
    for i in range(5,ws.max_row+1):
        path=ws.cell(i,13).value
        if ws.cell(i,9).value!=HOLD:
            require(path and '..' not in Path(path).parts,'Bad path at source row '+str(i))
            ws.cell(i,4).hyperlink='../Corpus%20Taxonomy/'+quote(path,safe='/')
    ws.auto_filter.ref=f'A4:W{ws.max_row}'
    wb.defined_names['IDs_Sources'].attr_text=f"'Sources'!$A$5:$A${ws.max_row}"
    ws['A1']='Source inventory   /   Catalogue + institutional archive and statutes'
    start['A2']=f"Working copy   •   Codebook 1.1 + local R01 extensions   •   {ws.max_row-4:,} locations   •   {db.execute('SELECT count(DISTINCT sha256) FROM sources').fetchone()[0]:,} distinct contents"
    start['E5']='Original S keys retained. Additional institutional sources begin at S3603. Use canonical keys.'
    start['A33']='Local extensions   /   SQL checks run on import'
    start['A33']._style=copy(start['A1']._style)
    start.merge_cells('A33:E33')
    start.row_dimensions[33].height=32
    for i,(name,(prefix,desc,fields)) in enumerate(EXTRA.items(),34):
        wb.defined_names.add(DefinedName('IDs_'+name.replace(' ','_'),attr_text=f"'{name}'!$A$5:$A$504"))
        extension(wb,name,prefix,desc,fields)
        for j,v in enumerate([name,prefix,f'=COUNTA(\'{name}\'!A5:A504)','',desc],1):
            c=start.cell(i,j,v)
            c._style=copy(start.cell(6,j)._style)
            c.alignment=Alignment(vertical='center',wrap_text=True)
        start.row_dimensions[i].height=45
        start.cell(i,1).hyperlink=Hyperlink(ref='A'+str(i),location=f"'{name}'!A1")
    choices=wb['Choices']
    col=choices.max_column+1
    letter=get_column_letter(col)
    choices.column_dimensions[letter].width=40
    for i,value in enumerate(['Technical']+EXTRA_LISTS['Technical'],4):
        c=choices.cell(i,col,value)
        c._style=copy(choices.cell(i,1)._style)
    wb.defined_names.add(DefinedName('TechnicalFunctions',attr_text=f"'Choices'!${letter}$5:${letter}$16"))
    wb.calculation.fullCalcOnLoad=True
    with target.open('xb') as stream:
        wb.save(stream)
    wb.close()
    check_copy(db,target)

def check_copy(db,file):
    with ZipFile(file) as z:
        require(z.testzip() is None,'Workbook ZIP error')
        links=ET.fromstring(z.read('xl/worksheets/_rels/sheet2.xml.rels'))
        paths={unquote(t.attrib['Target']) for t in links}
        expected={'../Corpus Taxonomy/'+r[0] for r in db.execute('SELECT copy_path FROM sources WHERE copy_path IS NOT NULL')}
        require(expected==paths and len(paths)==len(links),'Missing or extra source links')
        require(all(Path(native((WORK.parent/p).resolve())).is_file() for p in paths),'Bad local workbook links')
        require(quote(BOOK.name) in z.read('xl/worksheets/_rels/sheet1.xml.rels').decode(),'Missing codebook link')
    wb=load_workbook(file,read_only=True)
    try:
        require(wb['Sources'].max_row==db.execute('SELECT count(*)+4 FROM sources').fetchone()[0],'Incorrect source rows')
        require(all(n in wb.sheetnames for n in EXTRA),'Missing extension sheets')
        require('Pick_Right' in wb.defined_names,'Missing named range')
        require(wb['R10 Claims']['B5'].data_type=='f','Original validation formula missing')
    finally:
        wb.close()

def clean(cell):
    v=cell.value
    if v is None or (isinstance(v,str) and not v.strip()): return None
    require(cell.data_type not in ('e','f'), 'Use literal values, not errors or formulas, in data fields')
    if isinstance(v,datetime): return v.date().isoformat() if v.time()==datetime.min.time() else v.isoformat()
    if isinstance(v,date): return v.isoformat()
    return v

def read_entries(db,file):
    wb=load_workbook(file,read_only=True)
    entries=[]
    try:
        for name,tab in db.execute('SELECT sheet,table_name FROM register_map ORDER BY rowid'):
            if name in EXTRA and name not in wb.sheetnames: continue
            data=wb[name].iter_rows(min_row=4)
            header=next(data)
            positions=[j for j,c in enumerate(header) if c.value and c.value!='Row check']
            columns=[slug(header[j].value) for j in positions]
            expected=[r[0] for r in db.execute('SELECT column_name FROM fields WHERE table_name=? ORDER BY rowid',(tab,))]
            require(columns==expected,f'{name}: changed columns')
            seen=set()
            for rowno,row in enumerate(data,5):
                try:
                    values=[clean(row[j]) for j in positions]
                    if all(v is None for v in values): continue
                    require(values[0] and values[0] not in seen,'Missing or repeated ID')
                    seen.add(values[0])
                    entries.append((tab,dict(zip(columns,values)),f'{name} row {rowno}'))
                except ValueError as exc:
                    raise ValueError(f'{name} row {rowno}: {exc}') from exc
    finally:
        wb.close()
    return entries
