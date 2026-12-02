#!/usr/bin/env python3
"""Private local Voice Memos store and explicit microphone capture. No auto recording."""
import array
import json
import math
import os
from pathlib import Path
import shutil
import sqlite3
import struct
import subprocess
import sys
import threading
import time
import uuid
import wave
from ishell_activities import AudioActivity
from urllib.parse import unquote,urlparse

class Capture:
    def __init__(self,path,emit,source=None):
        self.path=Path(path);self.emit=emit;self.source=source;self.paused=False;self.frames=0;self.error='';self.proc=None;self.thread=None;self.stopping=False
    def start(self):
        command=self.source or ['ffmpeg','-nostdin','-v','error','-f','pulse','-i','default','-ac','1','-ar','48000','-f','s16le','pipe:1']
        self.proc=subprocess.Popen(command,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL)
        self.thread=threading.Thread(target=self.run,daemon=True);self.thread.start()
    def run(self):
        try:
            with wave.open(str(self.path),'wb') as output:
                output.setnchannels(1);output.setsampwidth(2);output.setframerate(48000)
                last=0
                while True:
                    data=self.proc.stdout.read(4800)
                    if not data:break
                    if len(data)%2:data=data[:-1]
                    if self.paused:continue
                    output.writeframesraw(data);self.frames+=len(data)//2
                    samples=array.array('h',data)
                    if sys.byteorder!='little':samples.byteswap()
                    peak=max((abs(v) for v in samples),default=0)/32768
                    if time.monotonic()-last>=0.09:
                        self.emit({'event':'level','duration':self.frames/48000,'peak':peak});last=time.monotonic()
            if not self.stopping and self.proc.poll() not in (None,0):self.error='No se pudo acceder al micrófono. Revisa la entrada de audio del sistema.'
        except Exception as e:self.error=str(e)
        finally:
            if not self.stopping:self.emit({'event':'capture-ended','error':self.error})
    def stop(self):
        self.stopping=True
        if self.proc and self.proc.poll() is None:
            self.proc.terminate()
            try:self.proc.wait(timeout=3)
            except subprocess.TimeoutExpired:self.proc.kill();self.proc.wait(timeout=3)
        if self.thread:self.thread.join(timeout=5)
        if self.thread and self.thread.is_alive():raise RuntimeError('La grabación sigue cerrándose. Conserva la ventana abierta.')
        if self.proc and self.proc.stdout:self.proc.stdout.close()
        return self.frames/48000

class Store:
    def __init__(self,folder):
        self.folder=Path(folder).resolve();self.folder.mkdir(parents=True,exist_ok=True);(self.folder/'recordings').mkdir(exist_ok=True);(self.folder/'originals').mkdir(exist_ok=True)
        self.db=sqlite3.connect(self.folder/'voice-memos.sqlite3');self.db.row_factory=sqlite3.Row
        self.db.execute('CREATE TABLE IF NOT EXISTS memos(id TEXT PRIMARY KEY,title TEXT NOT NULL,file TEXT NOT NULL,created REAL NOT NULL,duration REAL NOT NULL DEFAULT 0,peaks TEXT NOT NULL DEFAULT "[]",favorite INTEGER NOT NULL DEFAULT 0,deleted INTEGER NOT NULL DEFAULT 0,status TEXT NOT NULL DEFAULT "draft")');self.db.commit()
        # Recover a finalized WAV left behind by interruption; never inspect outside this library.
        for row in self.db.execute("SELECT * FROM memos WHERE status='draft'").fetchall():
            try:self.commit(row['id'])
            except Exception:pass
    def row(self,ident):
        row=self.db.execute('SELECT * FROM memos WHERE id=?',(ident,)).fetchone()
        if not row:raise ValueError('La grabación ya no existe.')
        return dict(row)
    def path(self,row):
        p=(self.folder/'recordings'/row['file']).resolve()
        if p.parent!=self.folder/'recordings':raise ValueError('Ruta fuera de la biblioteca.')
        return p
    def reserve(self):
        ident=uuid.uuid4().hex
        with self.db:self.db.execute('INSERT INTO memos(id,title,file,created) VALUES(?,?,?,?)',(ident,'Nueva grabación',ident+'.wav',time.time()))
        return ident,self.folder/'recordings'/(ident+'.wav')
    def analyze(self,path):
        with wave.open(str(path),'rb') as audio:
            rate=audio.getframerate();total=audio.getnframes();channels=audio.getnchannels();width=audio.getsampwidth()
            if width!=2:raise ValueError('Formato de audio no compatible.')
            duration=total/rate
            if not total:raise ValueError('No se recibió audio. Revisa el micrófono.')
            step=max(1,math.ceil(total/800));peaks=[]
            while True:
                raw=audio.readframes(step)
                if not raw:break
                vals=array.array('h',raw)
                if sys.byteorder!='little':vals.byteswap()
                peaks.append(round(max((abs(v) for v in vals),default=0)/32768,5))
            return duration,peaks
    def commit(self,ident):
        row=self.row(ident);path=self.path(row)
        # Our capture writes PCM16 WAV. Repair its own draft header after interruption.
        if row['status']=='draft' and path.exists() and path.stat().st_size>=44:
            with path.open('r+b') as f:
                header=f.read(44)
                if header[:4]==b'RIFF' and header[36:40]==b'data':
                    size=path.stat().st_size;f.seek(4);f.write(struct.pack('<I',size-8));f.seek(40);f.write(struct.pack('<I',size-44))
        duration,peaks=self.analyze(path)
        with self.db:self.db.execute("UPDATE memos SET duration=?,peaks=?,status='ready' WHERE id=?",(duration,json.dumps(peaks),ident))
    def snapshot(self):
        result=[]
        for row in self.db.execute("SELECT * FROM memos WHERE status='ready' ORDER BY created DESC"):
            value=dict(row);value['peaks']=json.loads(value['peaks']);value['url']=self.path(value).as_uri();result.append(value)
        return result
    def edit_audio(self,ident,start,end,remove=False):
        row=self.row(ident);source=self.path(row);duration=row['duration']
        if not (math.isfinite(start) and math.isfinite(end) and 0<=start<end<=duration+0.001):raise ValueError('Selecciona un intervalo dentro de la grabación.')
        if remove and end-start>=duration-0.001:raise ValueError('No puedes eliminar toda la grabación con Recortar.')
        dest=source.with_name(source.stem+'.edit.wav')
        if remove:
            filt=f'[0:a]atrim=0:{start},asetpts=PTS-STARTPTS[a];[0:a]atrim=start={end},asetpts=PTS-STARTPTS[b];[a][b]concat=n=2:v=0:a=1[out]'
            args=['-filter_complex',filt,'-map','[out]']
        else:args=['-ss',str(start),'-t',str(end-start)]
        try:
            subprocess.run(['ffmpeg','-nostdin','-v','error','-y','-i',str(source)]+args+['-acodec','pcm_s16le',str(dest)],check=True,stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,timeout=120)
            self.analyze(dest)
            original=self.folder/'originals'/row['file']
            if not original.exists():shutil.copy2(source,original)
            os.replace(dest,source);self.commit(ident)
        finally:dest.unlink(missing_ok=True)
    def handle(self,r):
        op=r.get('op','list');selected=r.get('id','')
        if op=='rename':
            name=str(r.get('title','')).strip()
            if not name:raise ValueError('Escribe un nombre para la grabación.')
            with self.db:self.db.execute('UPDATE memos SET title=? WHERE id=?',(name,r['id']))
        elif op in ('favorite','delete','restore'):
            row=self.row(r['id']);field='favorite' if op=='favorite' else 'deleted';value=not row[field] if op=='favorite' else op=='delete'
            with self.db:self.db.execute('UPDATE memos SET '+field+'=? WHERE id=?',(value,r['id']))
        elif op=='trim':self.edit_audio(r['id'],float(r['start']),float(r['end']),bool(r.get('remove')))
        elif op=='revert':
            row=self.row(r['id']);original=self.folder/'originals'/row['file']
            if not original.exists():raise ValueError('Esta grabación no tiene un recorte que deshacer.')
            temp=self.path(row).with_suffix('.restore.wav');shutil.copy2(original,temp);os.replace(temp,self.path(row));self.commit(row['id'])
        elif op=='export':
            row=self.row(r['id']);url=urlparse(r['url'])
            if url.scheme!='file' or url.netloc not in ('','localhost'):raise ValueError('Selecciona un archivo local.')
            target=Path(unquote(url.path)).resolve()
            if target==self.path(row) or self.folder in target.parents:raise ValueError('Exporta fuera de la biblioteca interna.')
            if target.suffix.lower() not in ('.wav','.m4a'):raise ValueError('Exporta como WAV o M4A.')
            if target.suffix.lower()=='.wav':shutil.copy2(self.path(row),target)
            else:subprocess.run(['ffmpeg','-nostdin','-v','error','-y','-i',str(self.path(row)),'-c:a','aac','-b:a','192k',str(target)],check=True,stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,timeout=120)
        elif op!='list':raise ValueError('Operación desconocida.')
        return {'ok':True,'op':op,'request':r.get('request'),'selected':selected,'memos':self.snapshot()}

def main():
    os.umask(0o077)
    store=Store(Path(os.environ.get('XDG_DATA_HOME',str(Path.home()/'.local/share')))/'ishell/voice-memos');capture=None;recording_id='';lock=threading.Lock();activity=AudioActivity()
    def emit(data):
        if data.get('event')=='level':activity.update(data.get('duration',0),data.get('peak',0))
        elif data.get('event')=='capture-ended':activity.end()
        with lock:print(json.dumps(data,ensure_ascii=False),flush=True)
    def finish():
        nonlocal capture,recording_id
        if capture:
            capture.stop();activity.end();store.commit(recording_id);capture=None
    try:
        for line in sys.stdin:
            r={}
            try:
                r=json.loads(line);op=r.get('op','list')
                if op=='record':
                    if capture:raise ValueError('Ya hay una grabación en curso.')
                    recording_id,path=store.reserve();capture=Capture(path,emit);activity.start(recording_id);capture.start();result={'ok':True,'op':op,'recording':recording_id,'request':r.get('request')}
                elif op=='pause':
                    if not capture:raise ValueError('No hay una grabación en curso.')
                    capture.paused=not capture.paused;activity.update(capture.frames/48000,paused=capture.paused,force=True);result={'ok':True,'op':op,'paused':capture.paused,'request':r.get('request')}
                elif op=='stop':
                    ident=recording_id
                    try:finish()
                    finally:
                        if capture and (not capture.thread or not capture.thread.is_alive()):capture=None
                    result={'ok':True,'op':op,'selected':ident,'memos':store.snapshot(),'request':r.get('request')}
                else:
                    if capture and op not in ('list',):raise ValueError('Termina la grabación antes de editar la biblioteca.')
                    result=store.handle(r)
                emit(result)
            except Exception as e:
                if r.get('op')=='record' and capture and capture.thread is None:capture=None;activity.end()
                emit({'ok':False,'op':r.get('op'),'error':str(e),'request':r.get('request')})
    finally:
        try:finish()
        except Exception:pass
        activity.end()
        store.db.close()
if __name__=='__main__':main()
