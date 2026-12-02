#!/usr/bin/env python3
"""Local Reminders JSON-line store. Never scans documents or connects to cloud accounts."""
import calendar
import datetime as dt
import json
import os
import re
from pathlib import Path
import select
import sqlite3
import subprocess
import sys
import uuid
from zoneinfo import ZoneInfo

class Store:
    def __init__(self, folder):
        folder=Path(folder);folder.mkdir(parents=True,exist_ok=True)
        self.db=sqlite3.connect(folder/'reminders.sqlite3');self.db.row_factory=sqlite3.Row
        self.db.execute('PRAGMA foreign_keys=ON')
        self.db.executescript('''
          CREATE TABLE IF NOT EXISTS siri_inline_dates(task_id TEXT PRIMARY KEY,title TEXT NOT NULL);
          CREATE TABLE IF NOT EXISTS lists(id TEXT PRIMARY KEY,name TEXT NOT NULL,color TEXT NOT NULL);
          CREATE TABLE IF NOT EXISTS tasks(id TEXT PRIMARY KEY,list_id TEXT NOT NULL REFERENCES lists(id),title TEXT NOT NULL,
          notes TEXT NOT NULL DEFAULT '',url TEXT NOT NULL DEFAULT '',due TEXT NOT NULL DEFAULT '',has_time INTEGER NOT NULL DEFAULT 0,
          flagged INTEGER NOT NULL DEFAULT 0,priority INTEGER NOT NULL DEFAULT 0,tags TEXT NOT NULL DEFAULT '',
          section TEXT NOT NULL DEFAULT '',parent_id TEXT REFERENCES tasks(id) ON DELETE CASCADE,completed INTEGER NOT NULL DEFAULT 0,
          repeat TEXT NOT NULL DEFAULT 'none',notified INTEGER NOT NULL DEFAULT 0,created TEXT NOT NULL);
        ''')
        self.db.execute("INSERT OR IGNORE INTO lists VALUES('reminders','Recordatorios','#007aff')");self.db.commit()

    @staticmethod
    def infer_due(title,now=None):
        zone=ZoneInfo('America/Costa_Rica');now=now or dt.datetime.now(zone)
        if now.tzinfo is None:now=now.replace(tzinfo=zone)
        else:now=now.astimezone(zone)
        text=title.lower().translate(str.maketrans('áéíóú','aeiou'))
        match=re.search(r'(?<!\d)(\d{1,2})(?::(\d{2}))?\s*(a\.?\s*m\.?|p\.?\s*m\.?|de la manana|de la tarde|de la noche)\s*[.!]?$',text)
        if not match:return ''
        hour=int(match[1]);minute=int(match[2] or 0)
        if not 1<=hour<=12 or minute>59:return ''
        period=match[3].replace('.','').replace(' ','')
        hour=hour%12+(0 if period in ('am','delamanana') else 12)
        due=now.replace(hour=hour,minute=minute,second=0,microsecond=0)
        if 'manana' in text[:match.start()]:due+=dt.timedelta(days=1)
        elif due<=now and not re.search(r'\bhoy\b',text):due+=dt.timedelta(days=1)
        return due.replace(tzinfo=None).isoformat(timespec='minutes')

    def snapshot(self):
        return {'lists':[dict(r) for r in self.db.execute('SELECT * FROM lists ORDER BY rowid')],
                'tasks':[dict(r) for r in self.db.execute('SELECT * FROM tasks ORDER BY created,rowid')]}

    def task(self,ident):
        row=self.db.execute('SELECT * FROM tasks WHERE id=?',(ident,)).fetchone()
        if not row:raise ValueError('El recordatorio ya no existe.')
        return dict(row)

    def handle(self,r):
        op=r.get('op','list');selected=''
        with self.db:
            if op=='save':
                ident=r.get('id') or uuid.uuid4().hex
                old=self.task(ident) if r.get('id') else {}
                v=dict(list_id='reminders',title='',notes='',url='',due='',has_time=0,flagged=0,priority=0,tags='',section='',parent_id=None,repeat='none');v.update(old)
                for key in v:
                    if key in r:v[key]=r[key]
                v['title']=str(v['title']).strip()
                if not v['title']:raise ValueError('Escribe un título para el recordatorio.')
                if not self.db.execute('SELECT 1 FROM lists WHERE id=?',(v['list_id'],)).fetchone():raise ValueError('Selecciona una lista existente.')
                if not v['due'] and 'due' not in r:
                    inferred=self.infer_due(v['title'])
                    if inferred:v.update(due=inferred,has_time=1)
                if v['due']:
                    
                    if not re.fullmatch(r'\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2})?',v['due']):raise ValueError('Fecha no válida.')
                    dt.datetime.fromisoformat(v['due'])
                if v['repeat'] not in ('none','daily','weekly','monthly','yearly'):raise ValueError('Repetición no válida.')
                if v['repeat']!='none' and not v['due']:raise ValueError('Añade una fecha para repetir el recordatorio.')
                if v['priority'] not in (0,1,2,3):raise ValueError('Prioridad no válida.')
                if v['url'] and not str(v['url']).startswith(('https://','http://')):raise ValueError('La URL debe empezar con https:// o http://.')
                if v['parent_id']:
                    parent=self.task(v['parent_id'])
                    if parent['id']==ident or parent['parent_id']:raise ValueError('Solo se permite un nivel de subtareas.')
                    if parent['list_id']!=v['list_id']:raise ValueError('La subtarea debe estar en la misma lista.')
                    v['section']=parent['section']
                if old and old['list_id']!=v['list_id']:
                    self.db.execute('UPDATE tasks SET list_id=? WHERE parent_id=?',(v['list_id'],ident))
                keys=['list_id','title','notes','url','due','has_time','flagged','priority','tags','section','parent_id','repeat']
                if old:
                    self.db.execute('UPDATE tasks SET '+','.join(k+'=?' for k in keys)+',notified=? WHERE id=?',[v[k] for k in keys]+[0 if (old['due'],old['has_time'])!=(v['due'],v['has_time']) else old['notified'],ident])
                else:
                    self.db.execute('INSERT INTO tasks(id,'+','.join(keys)+',created) VALUES('+','.join('?' for _ in range(len(keys)+2))+')',[ident]+[v[k] for k in keys]+[dt.datetime.now().isoformat()])
                if old and not v['parent_id']:
                    self.db.execute('UPDATE tasks SET section=? WHERE parent_id=?',(v['section'],ident))
                self.db.execute('INSERT OR REPLACE INTO siri_inline_dates VALUES(?,?)',(ident,v['title']))
                selected=ident
            elif op=='toggle':
                task=self.task(r['id']);completed=not task['completed']
                self.db.execute('UPDATE tasks SET completed=? WHERE id=? OR parent_id=?',(completed,task['id'],task['id']))
                if not completed and task['parent_id']:
                    self.db.execute('UPDATE tasks SET completed=0 WHERE id=?',(task['parent_id'],))
                if completed and task['repeat']!='none' and task['due']:
                    date=dt.datetime.fromisoformat(task['due'])
                    if task['repeat']=='daily':date+=dt.timedelta(days=1)
                    elif task['repeat']=='weekly':date+=dt.timedelta(days=7)
                    else:
                        year=date.year+(task['repeat']=='yearly');month=date.month+(task['repeat']=='monthly')
                        if month==13:year+=1;month=1
                        date=date.replace(year=year,month=month,day=min(date.day,calendar.monthrange(year,month)[1]))
                    # Move the same series forward: no duplicate recurrence on uncomplete/recomplete.
                    self.db.execute('UPDATE tasks SET due=?,completed=0,notified=0 WHERE id=?',(date.isoformat(timespec='minutes'),task['id']))
                    self.db.execute('UPDATE tasks SET completed=0 WHERE parent_id=?',(task['id'],))
            elif op=='delete':self.db.execute('DELETE FROM tasks WHERE id=?',(r['id'],))
            elif op=='clear-completed':
                if not r.get('list_id'):raise ValueError('Selecciona una lista antes de borrar completados.')
                self.db.execute('DELETE FROM tasks WHERE completed=1 AND list_id=?',(r['list_id'],))
            elif op=='list-save':
                name=str(r.get('name','')).strip();color=r.get('color','#007aff')
                if not name:raise ValueError('Escribe el nombre de la lista.')
                if len(color)!=7 or color[0]!='#' or any(c not in '0123456789abcdefABCDEF' for c in color[1:]):raise ValueError('Color no válido.')
                ident=r.get('id') or uuid.uuid4().hex
                self.db.execute('INSERT INTO lists VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name,color=excluded.color',(ident,name,color));selected=ident
            elif op=='list-delete':
                if self.db.execute('SELECT count(*) FROM lists').fetchone()[0]<=1:raise ValueError('Conserva al menos una lista.')
                if self.db.execute('SELECT 1 FROM tasks WHERE list_id=?',(r['id'],)).fetchone():raise ValueError('Mueve o elimina los recordatorios antes de quitar la lista.')
                self.db.execute('DELETE FROM lists WHERE id=?',(r['id'],))
            elif op!='list':raise ValueError('Operación desconocida.')
        return dict(ok=True,op=op,request=r.get('request'),selected=selected,**self.snapshot())

    def due_alerts(self,now):
        out=[]
        with self.db:
            for row in self.db.execute("SELECT * FROM tasks WHERE completed=0 AND notified=0 AND due!='' AND due<=?",(now.isoformat(timespec='minutes'),)).fetchall():
                task=dict(row)
                # Date-only reminders notify at 9am, timed reminders at their time.
                if not task['has_time'] and now<dt.datetime.fromisoformat(task['due']).replace(hour=9,minute=0):continue
                out.append(task)
        return out


def siri_running():
    try:
        runtime=Path(os.environ['XDG_RUNTIME_DIR'])/'ishell-siri'
        record=json.loads((runtime/'voice-worker.json').read_text())
        args=(Path('/proc')/str(int(record['pid']))/'cmdline').read_bytes().decode().split('\0')
        return any(arg.startswith('/') and Path(arg).resolve()==Path(__file__).with_name('siri-voice.py').resolve() for arg in args) and (runtime/'voice.sock').exists()
    except (OSError,KeyError,ValueError):return False


def main():
    folder=Path(os.environ.get('XDG_DATA_HOME',str(Path.home()/'.local/share')))/'ishell/reminders';store=Store(folder)
    while True:
        ready,_,_=select.select([sys.stdin],[],[],20)
        if ready:
            line=sys.stdin.readline()
            if not line:break
            try:r=json.loads(line);result=store.handle(r)
            except Exception as e:result={'ok':False,'error':str(e),'request':locals().get('r',{}).get('request')}
            print(json.dumps(result,ensure_ascii=False),flush=True)
        if os.environ.get('ISHELL_REMINDERS_NOTIFY','1')=='1' and not siri_running():
            for task in store.due_alerts(dt.datetime.now()):
                try:
                    with store.db:
                        claimed=store.db.execute('UPDATE tasks SET notified=1 WHERE id=? AND notified=0 AND completed=0',(task['id'],)).rowcount
                    if not claimed:continue
                    sent=subprocess.run(['notify-send','--app-name=Reminders','--',task['title'],task['notes']],check=False,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=5)
                    if sent.returncode!=0:
                        with store.db:store.db.execute('UPDATE tasks SET notified=0 WHERE id=?',(task['id'],))
                except (OSError,subprocess.TimeoutExpired):
                    with store.db:store.db.execute('UPDATE tasks SET notified=0 WHERE id=?',(task['id'],))
    store.db.close()
if __name__=='__main__':main()
