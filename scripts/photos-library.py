#!/usr/bin/env python3
"""Local media index for IShell Photos. Never follows hidden directories or symlinks."""
import argparse
import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from PIL import Image, ImageOps

IMAGES = {'.jpg', '.jpeg', '.png', '.webp', '.bmp', '.gif', '.tif', '.tiff', '.avif', '.heic', '.heif'}
VIDEOS = {'.mp4', '.m4v', '.mov', '.mkv', '.webm', '.avi'}

def visible(path):
    # Check both lexical and resolved paths so aliases cannot expose hidden directories.
    p = Path(os.path.abspath(os.path.expanduser(str(path))))
    return not any(part.startswith('.') for part in p.parts) and not any(part.startswith('.') for part in p.resolve().parts)

def state_path():
    return Path(os.environ.get('XDG_DATA_HOME', str(Path.home() / '.local/share'))) / 'ishell/photos.json'

def read_state():
    try:
        return json.loads(state_path().read_text())
    except (OSError, ValueError):
        return {'favorites': [], 'folder': ''}

def write_state(data):
    target = state_path()
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile('w', dir=target.parent, delete=False) as f:
        json.dump(data, f)
        name = f.name
    os.replace(name, target)

def default_folder():
    saved = read_state().get('folder', '')
    if saved and visible(saved) and Path(saved).is_dir():
        return saved
    try:
        p = subprocess.run(['xdg-user-dir', 'PICTURES'], capture_output=True, text=True, timeout=2).stdout.strip()
        if p and Path(p) != Path.home() and visible(p):
            return p
    except (OSError, subprocess.TimeoutExpired):
        pass
    return str(Path.home() / 'Pictures')

def thumbnail(path, kind, cache):
    st = path.stat()
    key = hashlib.sha256(f'{path}:{st.st_mtime_ns}:{st.st_size}'.encode()).hexdigest()
    out = cache / (key + '.jpg')
    if not out.exists():
        temp = out.with_suffix('.tmp.jpg')
        try:
            if kind == 'video':
                subprocess.run(['ffmpeg', '-nostdin', '-v', 'error', '-y', '-i', str(path), '-frames:v', '1', '-vf', 'scale=384:384:force_original_aspect_ratio=decrease', str(temp)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=8, check=True)
            else:
                with Image.open(path) as im:
                    im = ImageOps.exif_transpose(im)
                    im.thumbnail((384, 384))
                    if im.mode != 'RGB':
                        im = im.convert('RGB')
                    im.save(temp, quality=85)
            os.replace(temp, out)
        except (OSError, ValueError, subprocess.SubprocessError):
            temp.unlink(missing_ok=True)
            if kind == 'image':
                try:
                    subprocess.run(['ffmpeg', '-nostdin', '-v', 'error', '-y', '-i', str(path), '-frames:v', '1', '-vf', 'scale=384:384:force_original_aspect_ratio=decrease', str(temp)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=8, check=True)
                    os.replace(temp, out)
                except (OSError, subprocess.SubprocessError):
                    temp.unlink(missing_ok=True)
                    return ''
            else:
                return ''
    return out.as_uri()

def describe(path, favorites, cache):
    try:
        kind = 'video' if path.suffix.lower() in VIDEOS else 'image'
        st = path.stat()
        return {'path': str(path), 'url': path.as_uri(), 'name': path.name, 'kind': kind,
                'mtime': st.st_mtime, 'size': st.st_size, 'favorite': str(path) in favorites,
                'thumbnail': thumbnail(path, kind, cache)}
    except OSError:
        return None

def scan(source):
    source = Path(os.path.abspath(os.path.expanduser(source or default_folder())))
    if not visible(source):
        raise ValueError('Hidden folders are excluded from Photos. Choose a visible folder.')
    selected = str(source) if source.is_file() else ''
    folder = source.parent if selected else source
    if not folder.is_dir():
        raise ValueError('Folder not found. Choose another folder.')
    state = read_state()
    cache = Path(os.environ.get('XDG_CACHE_HOME', str(Path.home() / '.cache'))) / 'ishell/photos'
    cache.mkdir(parents=True, exist_ok=True)
    files = []
    # Explicit file: index its siblings only. Folder: recurse, pruning dot folders before entry.
    for base, dirs, names in os.walk(folder, followlinks=False, onerror=lambda e: None):
        dirs[:] = sorted(d for d in dirs if not d.startswith('.') and not Path(base, d).is_symlink()) if not selected else []
        for name in names:
            p = Path(base, name)
            if name.startswith('.') or p.is_symlink() or p.suffix.lower() not in IMAGES | VIDEOS:
                continue
            if visible(p):
                files.append(p)
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        rows = list(pool.map(lambda p: describe(p, set(state.get('favorites', [])), cache), files))
    rows = sorted((r for r in rows if r), key=lambda r: (r['mtime'], r['name']), reverse=True)
    return {'items': rows, 'folder': str(folder), 'selected': selected, 'error': ''}

def info(path):
    if not visible(path):
        raise ValueError('Hidden folders are excluded from Photos.')
    p = Path(path)
    data = {'name': p.name, 'path': str(p), 'size': p.stat().st_size, 'format': p.suffix[1:].upper()}
    if p.suffix.lower() in VIDEOS:
        r = subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'stream=width,height,codec_name:format=duration', '-of', 'json', str(p)], capture_output=True, text=True, timeout=8, check=True)
        j = json.loads(r.stdout)
        video = next((s for s in j.get('streams', []) if s.get('width')), {})
        data.update(width=video.get('width', 0), height=video.get('height', 0), duration=float(j.get('format', {}).get('duration', 0)))
    else:
        with Image.open(p) as im:
            exif = im.getexif()
            data.update(width=im.width, height=im.height, camera=' '.join(str(exif.get(k, '')) for k in (271, 272)).strip(), taken=str(exif.get(36867, exif.get(306, ''))))
            for key, tag in [('iso',34855), ('aperture',33437), ('focal',37386), ('exposure',33434)]:
                value = exif.get(tag)
                if value is not None:
                    try: data[key] = float(value)
                    except (ValueError, TypeError): pass
    return data

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('action', choices=['scan', 'info', 'favorite', 'trash', 'remember'])
    parser.add_argument('path', nargs='?', default='')
    args = parser.parse_args()
    try:
        if args.action == 'scan':
            result = scan(args.path)
        elif args.action == 'info':
            result = info(args.path)
        else:
            if not visible(args.path):
                raise ValueError('Hidden folders are excluded from Photos.')
            state = read_state()
            if args.action == 'favorite':
                favs = set(state.get('favorites', []))
                if args.path in favs:
                    favs.remove(args.path)
                else:
                    favs.add(args.path)
                state['favorites'] = sorted(favs)
                result = {'favorite': args.path in favs, 'path': args.path}
            elif args.action == 'remember':
                state['folder'] = args.path
                result = {'ok': True}
            else:
                subprocess.run(['gio', 'trash', '--', args.path], check=True, capture_output=True, timeout=8)
                state['favorites'] = [p for p in state.get('favorites', []) if p != args.path]
                result = {'trashed': args.path}
            write_state(state)
        print(json.dumps(result, ensure_ascii=True))
    except Exception as e:
        print(json.dumps({'error': str(e), 'items': []}))
        return 1
    return 0

if __name__ == '__main__':
    sys.exit(main())
