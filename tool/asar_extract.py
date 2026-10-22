#!/usr/bin/env python3
"""Minimal Electron asar extractor (regular files only; unpacked/links skipped).

usage: python3 -I tool/asar_extract.py <app.asar> <out-dir>
"""
import json
import os
import struct
import sys


def main(src, dst):
    with open(src, 'rb') as f:
        _, header_size, _, json_size = struct.unpack('<IIII', f.read(16))
        header = json.loads(f.read(json_size))
        base = 8 + header_size

        def walk(node, path):
            for name, entry in node.get('files', {}).items():
                target = os.path.join(path, name)
                if not os.path.realpath(target).startswith(os.path.realpath(dst)):
                    raise ValueError(f'path escapes output dir: {name}')
                if 'files' in entry:
                    os.makedirs(target, exist_ok=True)
                    walk(entry, target)
                elif entry.get('unpacked') or 'link' in entry:
                    continue
                else:
                    f.seek(base + int(entry['offset']))
                    with open(target, 'wb') as out:
                        out.write(f.read(entry['size']))

        os.makedirs(dst, exist_ok=True)
        walk(header, dst)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
