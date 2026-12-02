#!/usr/bin/env python3
"""Local Calendar, JSON-line protocol. Reads only its own database."""
from __future__ import annotations
import calendar, datetime as dt, json, os, re, sqlite3, sys, uuid
from pathlib import Path

def parse(value):
    if not isinstance(value,str) or not re.fullmatch(r'\d{4}-\d{2}-\d{2}T\d{2}:\d{2}',value):
        raise ValueError('Revisa las fechas y horas del evento.')
    return dt.datetime.fromisoformat(value)

def occurrences(event, lower, upper):
    """Expand floating local wall times, preserving recurrence dates across DST."""
    start=parse(event['start']);duration=parse(event['end'])-start
    repeat=event['repeat'];until=dt.date.fromisoformat(event['until']) if event['until'] else None
    if repeat=='none':indices=range(1)
    elif repeat in ('daily','weekly'):
        step=1 if repeat=='daily' else 7
        low=max(0,((lower-start-duration).days//step))
        high=max(0,((upper-start).days//step)+2)
        indices=range(low,high)
    elif repeat=='monthly':
        delta=(lower.year-start.year)*12+lower.month-start.month
        indices=range(max(0,delta-duration.days//28-2),max(0,(upper.year-start.year)*12+upper.month-start.month+2))
    else:indices=range(max(0,lower.year-start.year-duration.days//365-1),max(0,upper.year-start.year+2))
    for i in indices:
        try:
            if repeat=='daily':when=start+dt.timedelta(days=i)
            elif repeat=='weekly':when=start+dt.timedelta(weeks=i)
            elif repeat=='monthly':
                year,month=divmod(start.year*12+start.month-1+i,12);when=start.replace(year=year,month=month+1)
            elif repeat=='yearly':when=start.replace(year=start.year+i)
            else:when=start
        except (ValueError,OverflowError):continue  # Jan 31 and leap-day rules skip invalid dates.
        if until and when.date()>until:continue
        end=when+duration
        if when<upper and end>lower:
            yield {**event,'occurrence':when.isoformat(timespec='minutes'),'finish':end.isoformat(timespec='minutes'),'key':event['id']+'@'+when.isoformat(timespec='minutes')}

class Store:
    def __init__(self,root=None):
        self.root=Path(root or Path(os.environ.get('XDG_DATA_HOME',Path.home()/'.local/share'))/'ishell/calendar')
        self.root.mkdir(parents=True,exist_ok=True,mode=0o700)
        self.db=sqlite3.connect(self.root/'calendar.sqlite3');os.chmod(self.root/'calendar.sqlite3',0o600)
        self.db.row_factory=sqlite3.Row
        self.db.executescript('''PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL;
          CREATE TABLE IF NOT EXISTS calendars(id TEXT PRIMARY KEY,name TEXT NOT NULL,color TEXT NOT NULL,visible INTEGER NOT NULL DEFAULT 1);
          CREATE TABLE IF NOT EXISTS events(id TEXT PRIMARY KEY,calendar_id TEXT NOT NULL,title TEXT NOT NULL,location TEXT NOT NULL DEFAULT '',notes TEXT NOT NULL DEFAULT '',start TEXT NOT NULL,end TEXT NOT NULL,all_day INTEGER NOT NULL DEFAULT 0,repeat TEXT NOT NULL DEFAULT 'none',until TEXT NOT NULL DEFAULT '');
          INSERT OR IGNORE INTO calendars VALUES('personal','Personal','#3498db',1);
          INSERT OR IGNORE INTO calendars VALUES('work','Trabajo','#a55eea',1);''');self.db.commit()
    def snapshot(self,req):
        calendars=[dict(r) for r in self.db.execute('SELECT * FROM calendars ORDER BY rowid')]
        events=[dict(r) for r in self.db.execute('SELECT * FROM events ORDER BY start')]
        today=dt.date.today();a=dt.datetime.fromisoformat(req.get('from',today.replace(day=1).isoformat()));b=dt.datetime.fromisoformat(req.get('to',(today+dt.timedelta(days=45)).isoformat()))
        if b<=a or (b-a).days>400:raise ValueError('El intervalo debe estar entre 1 y 400 días.')
        instances=[o for event in events for o in occurrences(event,a,b)]
        instances.sort(key=lambda e:(e['occurrence'],e['title']))
        glass=Path(__file__).resolve().parent.parent/'plugins/canopy/canopy-glass.frag.qsb'
        return {'calendars':calendars,'events':events,'instances':instances,'from':a.date().isoformat(),'to':b.date().isoformat(),'glass':str(glass) if glass.is_file() else ''}
    def handle(self,req):
        op=req.get('op','list');ident=req.get('id','');selected=None
        with self.db:
            if op=='list':pass
            elif op=='save':
                title=str(req.get('title','')).strip()[:500]
                if not title:raise ValueError('Escribe el nombre del evento.')
                start=parse(req.get('start'));end=parse(req.get('end'))
                if end<=start:raise ValueError('La fecha de fin debe ser posterior al inicio.')
                cal=req.get('calendar_id','personal')
                if not self.db.execute('SELECT 1 FROM calendars WHERE id=?',(cal,)).fetchone():raise ValueError('Elige un calendario existente.')
                repeat=req.get('repeat','none')
                if repeat not in ('none','daily','weekly','monthly','yearly'):raise ValueError('Repetición no válida.')
                until=req.get('until','')
                if until and dt.date.fromisoformat(until)<start.date():raise ValueError('La repetición debe terminar después de la fecha de inicio.')
                all_day=int(bool(req.get('all_day',False)))
                if all_day and (start.time()!=dt.time() or end.time()!=dt.time()):raise ValueError('Los eventos de todo el día deben comenzar y terminar a medianoche.')
                if ident and not self.db.execute('SELECT 1 FROM events WHERE id=?',(ident,)).fetchone():raise ValueError('Este evento ya no existe.')
                ident=ident or uuid.uuid4().hex
                self.db.execute('INSERT INTO events VALUES(?,?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET calendar_id=excluded.calendar_id,title=excluded.title,location=excluded.location,notes=excluded.notes,start=excluded.start,end=excluded.end,all_day=excluded.all_day,repeat=excluded.repeat,until=excluded.until',
                    (ident,cal,title,str(req.get('location',''))[:2000],str(req.get('notes',''))[:20000],start.isoformat(timespec='minutes'),end.isoformat(timespec='minutes'),all_day,repeat,until))
                selected=ident
            elif op=='delete':self.db.execute('DELETE FROM events WHERE id=?',(ident,))
            elif op=='calendar':
                name=str(req.get('name','')).strip()[:100];color=str(req.get('color','#3498db'))
                if not name:raise ValueError('Escribe el nombre del calendario.')
                if not re.fullmatch(r'#[0-9a-fA-F]{6}',color):raise ValueError('Elige un color válido.')
                ident=ident or uuid.uuid4().hex
                self.db.execute('INSERT INTO calendars(id,name,color) VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name,color=excluded.color',(ident,name,color))
            elif op=='toggle':self.db.execute('UPDATE calendars SET visible=1-visible WHERE id=?',(ident,))
            elif op=='delete-calendar':
                if self.db.execute('SELECT count(*) FROM calendars').fetchone()[0]<=1:raise ValueError('Conserva al menos un calendario.')
                if self.db.execute('SELECT 1 FROM events WHERE calendar_id=?',(ident,)).fetchone():raise ValueError('Mueve o elimina sus eventos antes de quitar este calendario.')
                self.db.execute('DELETE FROM calendars WHERE id=?',(ident,))
            else:raise ValueError('Acción desconocida.')
        return {'ok':True,'op':op,'selected':selected,'request':req.get('request'),**self.snapshot(req)}

def main():
    Path(os.environ.get('XDG_CONFIG_HOME',Path.home()/'.config'),'ishell').mkdir(parents=True,exist_ok=True)
    store=Store()
    for line in sys.stdin:
        req={}
        try:
            req=json.loads(line)
            if not isinstance(req,dict):req={};raise ValueError('Petición inválida.')
            response=store.handle(req)
        except Exception as e:response={'ok':False,'error':str(e),'op':req.get('op'),'request':req.get('request')}
        print(json.dumps(response,ensure_ascii=False),flush=True)
if __name__=='__main__':main()
