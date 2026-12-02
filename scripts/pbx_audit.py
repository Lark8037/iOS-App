#!/usr/bin/env python3
"""Audit an Xcode project.pbxproj: per-target phase files, missing paths,
duplicate memberships, IDs without object definitions.

Usage: pbx_audit.py path/to/project.pbxproj --targets App AppTV Tests [--list TARGET]
Run from the repo root (paths resolve relative to it).
"""
import argparse, os, re
from collections import Counter

ID = r'[0-9A-F]{16,24}'


def parse_objects(pb):
    objs = {}
    for m in re.finditer(r'^\t\t(' + ID + r') /\* .*? \*/ = (\{[^\n]*\});$', pb, re.M):
        objs[m.group(1)] = m.group(2)
    for m in re.finditer(r'^\t\t(' + ID + r')(?: /\* [^\n]*? \*/)? = \{\n(.*?)\n\t\t\};$', pb, re.M | re.S):
        objs[m.group(1)] = m.group(2)
    return objs


def resolver(objs):
    parent = {}
    for oid, body in objs.items():
        if re.search(r'isa = PBX(Variant)?Group;', body):
            ch = re.search(r'children = \((.*?)\);', body, re.S)
            for c in re.findall(ID, ch.group(1) if ch else ''):
                parent[c] = oid

    def attr(oid, key):
        m = re.search(r'\b' + key + r' = ("(?:[^"\\]|\\.)*"|[^;]+);', objs.get(oid, ''))
        if not m:
            return None
        v = m.group(1)
        return v[1:-1] if v.startswith('"') else v

    cache = {}

    def path_of(oid):
        if oid in cache:
            return cache[oid]
        p, st = attr(oid, 'path'), attr(oid, 'sourceTree')
        if st == 'SOURCE_ROOT':
            res = p or ''
        elif st in ('<group>', None):
            base = path_of(parent[oid]) if oid in parent else ''
            res = os.path.normpath(os.path.join(base or '', p)) if p else (base or '')
        else:
            res = None
        cache[oid] = res
        return res

    return parent, path_of


def phase_files(pb, objs, path_of, target, phase):
    m = re.search(r'/\* ' + re.escape(target) + r' \*/ = \{\n\t\t\tisa = PBXNativeTarget;(.*?)\n\t\t\};', pb, re.S)
    out = []
    for ph in re.findall('(' + ID + r') /\* ' + phase + r' \*/', m.group(1)):
        files = objs[ph].split('files = (')[1].split(');')[0]
        for bid in re.findall(ID, files):
            r = re.search(r'(?:fileRef|productRef) = (' + ID + ')', objs.get(bid, ''))
            if r:
                out.append(path_of(r.group(1)))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('pbxproj')
    ap.add_argument('--targets', nargs='+', required=True)
    ap.add_argument('--list')
    a = ap.parse_args()
    pb = open(a.pbxproj).read()
    objs = parse_objects(pb)
    _, path_of = resolver(objs)
    for t in a.targets:
        for ph in ('Sources', 'Resources'):
            fl = phase_files(pb, objs, path_of, t, ph)
            missing = [p for p in fl if p and not os.path.exists(p)]
            dups = [k for k, v in Counter(fl).items() if v > 1]
            print(f'{t} {ph}: {len(fl)} files, missing={missing[:10]}, duplicates={dups[:10]}')
    used = set(re.findall(r'\b(' + ID + r')\b', pb))
    print('IDs without object definition:', sorted(i for i in used if i not in objs))
    if a.list:
        for p in sorted(phase_files(pb, objs, path_of, a.list, 'Sources')):
            print(p)


if __name__ == '__main__':
    main()
