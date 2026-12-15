"""Inspect the packaged FFmpeg ELF dependencies, without executing them."""
import io
import json
import struct
import sys
import zipfile


def elf(data):
    if data[:4] != b'\x7fELF':
        return None
    bits = data[4]
    endian = '<' if data[5] == 1 else '>'
    if bits == 2:
        phoff, shoff = struct.unpack_from(endian + 'QQ', data, 32)
        phsize, phnum, shsize, shnum = struct.unpack_from(endian + 'HHHH', data, 54)
        phfmt, shfmt, dynfmt = 'IIQQQQQQ', 'IIQQQQIIQQ', 'qQ'
    else:
        phoff, shoff = struct.unpack_from(endian + 'II', data, 28)
        phsize, phnum, shsize, shnum = struct.unpack_from(endian + 'HHHH', data, 42)
        phfmt, shfmt, dynfmt = 'IIIIIIII', 'IIIIIIIIII', 'iI'
    aligns = []
    for i in range(phnum):
        p = struct.unpack_from(endian + phfmt, data, phoff + i * phsize)
        if p[0] == 1:
            aligns.append(p[-1])
    sections = [struct.unpack_from(endian + shfmt, data, shoff + i * shsize) for i in range(shnum)]
    needed = []
    for s in sections:
        if s[1] != 6:
            continue
        strings = sections[s[6]]
        stringdata = data[strings[4]:strings[4] + strings[5]]
        for offset in range(s[4], s[4] + s[5], s[9]):
            tag, value = struct.unpack_from(endian + dynfmt, data, offset)
            if tag == 1:
                needed.append(stringdata[value:].split(b'\0', 1)[0].decode())
    return {'load_alignment': aligns, 'needed': needed}


def inspect(apk_path, compatible=False):
    problems = []
    with zipfile.ZipFile(apk_path) as apk:
        for abi in ['arm64-v8a', 'x86_64']:
            prefix = f'lib/{abi}/'
            packaged = {p[len(prefix):] for p in apk.namelist() if p.startswith(prefix)}
            with zipfile.ZipFile(io.BytesIO(apk.read(prefix + 'libffmpeg.zip.so'))) as payload:
                available = packaged | {p.rsplit('/', 1)[-1] for p in payload.namelist()}
                replacements = ['libc++_shared.so', 'libsharpyuv.so', 'libwebp.so',
                                'libwebpdecoder.so', 'libwebpdemux.so', 'libwebpmux.so']
                if compatible:
                    for name in replacements:
                        if name not in packaged:
                            problems.append({'abi': abi, 'missing_packaged_dependency': name})
                for path in payload.namelist():
                    if not path.startswith('usr/lib/'):
                        continue
                    name = path.rsplit('/', 1)[-1]
                    data = (apk.read(prefix + name) if compatible and name in replacements and name in packaged
                            else payload.read(path))
                    result = elf(data)
                    if result and (min(result['load_alignment'] or [16384]) < 16384 or
                                   any(n not in available and n == 'libc++_shared.so' for n in result['needed'])):
                        problems.append({'abi': abi, 'path': path, **result,
                                         'missing_cxx': 'libc++_shared.so' not in available})
                if compatible and 'libc++_shared.so' in packaged:
                    result = elf(apk.read(prefix + 'libc++_shared.so'))
                    if not result or min(result['load_alignment']) < 16384:
                        problems.append({'abi': abi, 'invalid_cxx_alignment': result})
    return problems


if __name__ == '__main__':
    compatible = '--require-compatible' in sys.argv
    problems = inspect(sys.argv[1], compatible)
    for problem in problems:
        print(json.dumps(problem))
    print(f'FFmpeg runtime audit: {len(problems)} incompatibilities')
    if compatible and problems:
        sys.exit(1)
