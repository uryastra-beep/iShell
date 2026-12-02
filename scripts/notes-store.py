#!/usr/bin/env python3
"""Local Notes store. JSON-line protocol; never indexes or searches user files."""
from __future__ import annotations
import json, os, sqlite3, sys, time, uuid, shutil, mimetypes
from pathlib import Path

class Store:
    def __init__(self, root=None):
        self.root=Path(root or Path(os.environ.get('XDG_DATA_HOME',Path.home()/'.local/share'))/'ishell/notes')
        self.root.mkdir(mode=0o700,parents=True,exist_ok=True)
        self.db=sqlite3.connect(self.root/'notes.sqlite3')
        os.chmod(self.root/'notes.sqlite3',0o600)
        self.db.row_factory=sqlite3.Row
        self.db.executescript('''PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL;
          CREATE TABLE IF NOT EXISTS folders(id TEXT PRIMARY KEY,name TEXT NOT NULL);
          CREATE TABLE IF NOT EXISTS notes(id TEXT PRIMARY KEY,folder TEXT NOT NULL,title TEXT NOT NULL DEFAULT '',html TEXT NOT NULL DEFAULT '',plain TEXT NOT NULL DEFAULT '',created REAL NOT NULL,modified REAL NOT NULL,pinned INTEGER NOT NULL DEFAULT 0,deleted INTEGER NOT NULL DEFAULT 0);
          INSERT OR IGNORE INTO folders VALUES('notes','Notas');''')
        self.db.commit()
    def snapshot(self):
        return {'notes':[dict(r) for r in self.db.execute('SELECT * FROM notes ORDER BY modified DESC')], 'folders':[dict(r) for r in self.db.execute('SELECT * FROM folders ORDER BY rowid')]}
    def note(self, ident):
        row=self.db.execute('SELECT * FROM notes WHERE id=?',(ident,)).fetchone()
        if row is None:raise ValueError('Esta nota ya no existe.')
        return row
    def handle(self, req):
        op=req.get('op','list'); ident=req.get('id',''); result={}
        with self.db:
            if op=='list':pass
            elif op=='new':
                folder=req.get('folder','notes')
                if not self.db.execute('SELECT 1 FROM folders WHERE id=?',(folder,)).fetchone():folder='notes'
                ident=uuid.uuid4().hex; now=time.time()
                self.db.execute('INSERT INTO notes(id,folder,created,modified) VALUES(?,?,?,?)',(ident,folder,now,now));result['selected']=ident
            elif op=='edit':
                self.note(ident)
                html=str(req.get('html',''));plain=str(req.get('plain',''))
                if len(html)>16_000_000:raise ValueError('La nota supera el límite de 16 MB de texto.')
                title=next((line.strip() for line in plain.splitlines() if line.strip()),'')[:250]
                self.db.execute('UPDATE notes SET html=?,plain=?,title=?,modified=? WHERE id=?',(html,plain,title,time.time(),ident))
                return {'ok':True,'op':op,'id':ident,'seq':req.get('seq')}
            elif op in ('pin','trash','restore','move'):
                row=self.note(ident)
                if op=='pin':self.db.execute('UPDATE notes SET pinned=? WHERE id=?',(int(not row['pinned']),ident))
                elif op=='trash':self.db.execute('UPDATE notes SET deleted=1 WHERE id=?',(ident,))
                elif op=='restore':self.db.execute('UPDATE notes SET deleted=0 WHERE id=?',(ident,))
                else:
                    folder=req['folder']
                    if not self.db.execute('SELECT 1 FROM folders WHERE id=?',(folder,)).fetchone():raise ValueError('La carpeta ya no existe.')
                    self.db.execute('UPDATE notes SET folder=? WHERE id=?',(folder,ident))
            elif op=='delete':
                row=self.note(ident)
                if not row['deleted']:raise ValueError('Primero mueve la nota a Eliminadas.')
                self.db.execute('DELETE FROM notes WHERE id=?',(ident,))
            elif op=='folder':
                name=str(req.get('name','')).strip()[:120]
                if not name:raise ValueError('Escribe un nombre para la carpeta.')
                fid=uuid.uuid4().hex;self.db.execute('INSERT INTO folders VALUES(?,?)',(fid,name));result['folder']=fid
            elif op=='rename-folder':
                name=str(req.get('name','')).strip()[:120]
                if not name:raise ValueError('Escribe un nombre para la carpeta.')
                self.db.execute('UPDATE folders SET name=? WHERE id=?',(name,ident))
            elif op=='delete-folder':
                if ident=='notes':raise ValueError('La carpeta Notas es permanente.')
                self.db.execute("UPDATE notes SET folder='notes' WHERE folder=?",(ident,));self.db.execute('DELETE FROM folders WHERE id=?',(ident,))
            elif op=='export':
                row=self.note(ident)
                dest=Path(req['path']).expanduser()
                if not dest.parent.is_dir():raise ValueError('La carpeta de destino no existe.')
                # The save dialog explicitly selects the output path.
                import tempfile
                fd,tmp=tempfile.mkstemp(prefix='.ishell-note-',dir=dest.parent)
                try:
                    with os.fdopen(fd,'w',encoding='utf-8') as out:
                        out.write(row['html']);out.flush();os.fsync(out.fileno())
                    os.replace(tmp,dest)
                finally:
                    if os.path.exists(tmp):os.unlink(tmp)
                return {'ok':True,'op':op}
            elif op=='attach':
                self.note(ident)
                source=Path(req['path']).expanduser()
                # Reading happens only after explicit file-picker selection. No traversal.
                if not source.is_file():raise ValueError('El archivo seleccionado no existe.')
                if source.stat().st_size>100*1024*1024:raise ValueError('El adjunto supera los 100 MB.')
                destdir=self.root/'attachments'/ident;destdir.mkdir(mode=0o700,parents=True,exist_ok=True)
                dest=destdir/(uuid.uuid4().hex+source.suffix.lower())
                shutil.copyfile(source,dest);os.chmod(dest,0o600)
                return {'ok':True,'op':op,'id':ident,'url':dest.as_uri(),'name':source.name,'image':source.suffix.lower() in ('.png','.jpg','.jpeg','.gif','.webp','.bmp')}
            elif op=='drawing':
                self.note(ident);destdir=self.root/'attachments'/ident;destdir.mkdir(mode=0o700,parents=True,exist_ok=True)
                dest=destdir/(uuid.uuid4().hex+'.png')
                return {'ok':True,'op':op,'id':ident,'path':str(dest),'url':dest.as_uri()}
            else:raise ValueError('Acción desconocida.')
        return {'ok':True,'op':op,**result,**self.snapshot()}

def main():
    Path(os.environ.get("XDG_CONFIG_HOME",Path.home()/".config"),"ishell").mkdir(mode=0o700,parents=True,exist_ok=True)
    store=Store()
    for line in sys.stdin:
        req={}
        try:
            req=json.loads(line);reply=store.handle(req)
        except Exception as e:reply={'ok':False,'error':str(e),'op':req.get('op'),'id':req.get('id'),'seq':req.get('seq')}
        print(json.dumps(reply,ensure_ascii=False),flush=True)
if __name__=='__main__':main()
