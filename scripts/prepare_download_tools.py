"""Install pinned official download engines; never execute downloaded installers."""
import argparse
import hashlib
import json
import shutil
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOCK = json.loads((ROOT / 'scripts/download-tools.lock.json').read_text())


def fetch(name, cache):
    spec = LOCK[name]
    target = cache / (name + '.bin')
    if target.exists() and hashlib.sha256(target.read_bytes()).hexdigest() == spec['sha256']:
        return target
    temporary = target.with_suffix('.part')
    request = urllib.request.Request(spec['url'], headers={'User-Agent': 'ZynkMusic-build'})
    with urllib.request.urlopen(request, timeout=60) as source, temporary.open('wb') as dest:
        shutil.copyfileobj(source, dest)
    if hashlib.sha256(temporary.read_bytes()).hexdigest() != spec['sha256']:
        temporary.unlink()
        raise RuntimeError(f'Checksum mismatch for {name}; installation stopped')
    temporary.replace(target)
    return target


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--platform', required=True, choices=['windows', 'android'])
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    cache = ROOT / '.dart_tool/download-tools'
    cache.mkdir(parents=True, exist_ok=True)
    args.output.mkdir(parents=True, exist_ok=True)
    if args.platform == 'android':
        shutil.copyfile(fetch('yt_dlp_android', cache), args.output / 'zynk_ytdlp_engine')
        shutil.copytree(ROOT / 'third_party/download_licenses',
                        ROOT / 'android/app/src/main/assets/zynk-download-licenses', dirs_exist_ok=True)
        print('Pinned Android yt-dlp engine verified and installed')
        return
    for name, filename in [('yt_dlp_windows', 'yt-dlp.exe'), ('quickjs_windows', 'qjs.exe')]:
        shutil.copyfile(fetch(name, cache), args.output / filename)
    with zipfile.ZipFile(fetch('ffmpeg_windows', cache)) as archive:
        for filename in ['ffmpeg.exe', 'ffprobe.exe']:
            matches = [entry for entry in archive.infolist() if Path(entry.filename).name == filename]
            if len(matches) != 1:
                raise RuntimeError(f'Expected exactly one {filename} in official FFmpeg archive')
            with archive.open(matches[0]) as source, (args.output / filename).open('wb') as dest:
                shutil.copyfileobj(source, dest)
        for entry in archive.infolist():
            if Path(entry.filename).name.lower() in ['license', 'license.txt', 'copying', 'copying.gplv3']:
                (args.output / 'FFMPEG-LICENSE.txt').write_bytes(archive.read(entry))
                break
    shutil.copyfile(ROOT / 'THIRD_PARTY_DOWNLOAD_TOOLS.md', args.output / 'THIRD_PARTY_DOWNLOAD_TOOLS.md')
    shutil.copytree(ROOT / 'third_party/download_licenses', args.output / 'licenses', dirs_exist_ok=True)
    print('Windows yt-dlp, QuickJS, FFmpeg and ffprobe verified and installed')


if __name__ == '__main__':
    main()
