"""Converts the Clue icon SVGs (plain paths, optional full-size clip) to
Android VectorDrawable XML. Usage: svg2vd.py <assets dir> <res/drawable dir>"""
import os, re, sys, xml.etree.ElementTree as ET

NS = '{http://www.w3.org/2000/svg}'

def res_name(prefix, name):
    special = {'#': 'hash', '@': 'at'}
    if name in special: n = special[name]
    else:
        n = re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', name).lower()
        n = n.replace('%', 'pct').replace('-', '_')
        n = re.sub(r'[^a-z0-9_]', '_', n)
    return f'{prefix}_{n}'

def color(value):
    if value in (None, 'none'): return None
    if value == 'currentColor': return '#FF000000'
    if value == 'white': return '#FFFFFFFF'
    if value.startswith('#') and len(value) == 7: return '#FF' + value[1:].upper()
    raise ValueError(value)

def convert(path):
    root = ET.parse(path).getroot()
    vb = [float(v) for v in root.get('viewBox').split()]
    w, h = vb[2], vb[3]
    has_clip = root.find(f'.//{NS}clipPath') is not None
    out = [f'<vector xmlns:android="http://schemas.android.com/apk/res/android"',
           f'    android:width="{w:g}dp" android:height="{h:g}dp"',
           f'    android:viewportWidth="{w:g}" android:viewportHeight="{h:g}">']
    indent = '    '
    if has_clip:
        out.append('    <group>')
        out.append(f'        <clip-path android:pathData="M0,0H{w:g}V{h:g}H0Z" />')
        indent = '        '
    for p in root.iter(f'{NS}path'):
        if any(p is c for clip in root.iter(f'{NS}clipPath') for c in clip.iter()): continue
        attrs = [f'android:pathData="{p.get("d")}"']
        fill = color(p.get('fill', root.get('fill') if root.get('fill') != 'none' else 'currentColor'))
        if fill: attrs.append(f'android:fillColor="{fill}"')
        if p.get('fill-rule') == 'evenodd': attrs.append('android:fillType="evenOdd"')
        stroke = color(p.get('stroke'))
        if stroke:
            attrs.append(f'android:strokeColor="{stroke}"')
            attrs.append(f'android:strokeWidth="{p.get("stroke-width", "1")}"')
        out.append(f'{indent}<path ' + ' '.join(attrs) + ' />')
    if has_clip: out.append('    </group>')
    out.append('</vector>')
    return '\n'.join(out) + '\n'

assets, dest = sys.argv[1], sys.argv[2]
seen = {}
jobs = [('ic_item', os.path.join(assets, 'icons')), ('ic_line', os.path.join(assets, 'icons/line')), ('ic_solid', os.path.join(assets, 'icons/solid'))]
for prefix, folder in jobs:
    for f in sorted(os.listdir(folder)):
        if not f.endswith('.svg'): continue
        name = res_name(prefix, f[:-4])
        if name in seen: raise SystemExit(f'collision {name}: {f} vs {seen[name]}')
        seen[name] = f
        open(os.path.join(dest, name + '.xml'), 'w').write(convert(os.path.join(folder, f)))
open(os.path.join(dest, 'empty_note_blue.xml'), 'w').write(convert(os.path.join(assets, 'empty_note_blue.svg')))
print(len(seen), 'icons')
