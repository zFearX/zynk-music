"""Check the owner's protected MP3 baseline without rewriting it."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath


def text_hash(data):
    return hashlib.sha256(data.replace(b'\r\n', b'\n')).hexdigest()


def check(root, manifest_path=None):
    root = Path(root).resolve()
    manifest_path = Path(manifest_path) if manifest_path else root / '.zynk/mp3-protected.json'
    manifest = json.loads(manifest_path.read_text(encoding='utf-8'))
    if manifest.get('version') != 1 or not manifest.get('files'):
        raise ValueError('Invalid or empty MP3 protection manifest')
    errors = []
    for name, spec in manifest['files'].items():
        relative = PurePosixPath(name)
        if relative.is_absolute() or '..' in relative.parts or ':' in name or '\\' in name:
            raise ValueError('Unsafe protected path')
        target = (root / name).resolve()
        if root not in target.parents:
            raise ValueError('Protected path escapes repository')
        if not target.is_file():
            errors.append(f'MISSING: {name}')
            continue
        data = target.read_bytes()
        if 'sha256' in spec and text_hash(data) != spec['sha256']:
            errors.append(f'CHANGED: {name}')
        if 'contains' in spec:
            text = data.decode('utf-8')
            for marker in spec['contains']:
                if marker not in text:
                    errors.append(f'MISSING INTEGRATION: {name}: {marker}')
        if 'sha256' not in spec and not spec.get('contains'):
            raise ValueError('Unprotected manifest entry')
    return errors


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[1])
    p.add_argument('--manifest', type=Path)
    a = p.parse_args()
    try:
        errors = check(a.root, a.manifest)
    except (OSError, ValueError, KeyError, TypeError) as error:
        p.exit(1, f'MP3 protection error: {error}\n')
    if errors:
        p.exit(1, '\n'.join(errors) + '\nRestore the protected implementation or review an explicitly authorized change.\n')
    print('PASS: protected MP3 files and integrations are intact')
