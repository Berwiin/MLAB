#!/usr/bin/env python3
"""Zdroj MLAB pro FlareStore, SideStore a AltStore.

python3 ci/source.py            prepise apps.json podle vydani na GitHubu
python3 ci/source.py body v1.1.0   text k vydani z CHANGELOG.md
python3 ci/source.py check      ma verze z pubspec.yaml popis v CHANGELOG.md?
"""
import hashlib
import json
import os
import plistlib
import re
import sys
import tempfile
import urllib.request
import zipfile

REPO = 'Berwiin/MLAB'
BUNDLE = 'cz.m.lab'
RAW = f'https://raw.githubusercontent.com/{REPO}/main'
SHOTS = ['1_camera', '2_overlay', '3_points', '4_look', '5_grid', '6_dithr', '7_infra', '8_grain', '9_film']
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')


def read(name):
    with open(os.path.join(ROOT, name), encoding='utf-8') as f:
        return f.read()


def notes(version, lang):
    m = re.search(rf'^## {re.escape(version)}\n(.*?)(?=^## |\Z)', read('CHANGELOG.md'), re.M | re.S)
    m = m and re.search(rf'^### {lang}\n(.*?)(?=^### |\Z)', m[1], re.M | re.S)
    return m[1].strip() if m else ''


def plain(version):
    """Popis verze pro telefon, bez markdownu."""
    return '\n\n'.join(x.replace('* ', '• ') for x in (notes(version, 'Česky'), notes(version, 'English')) if x)


def get(url, api=False):
    h = {'User-Agent': 'MLAB'}
    if api:
        h['Accept'] = 'application/vnd.github+json'
        if os.environ.get('GH_TOKEN'):
            h['Authorization'] = 'Bearer ' + os.environ['GH_TOKEN']
    return urllib.request.urlopen(urllib.request.Request(url, headers=h), timeout=120)


def ipa_info(url):
    """Skutecne cislo verze a opravneni primo ze souboru, aby sedely na to, co se nainstaluje."""
    with tempfile.NamedTemporaryFile(suffix='.ipa') as f:
        sha = hashlib.sha256()
        with get(url) as r:
            while b := r.read(1 << 20):
                sha.update(b)
                f.write(b)
        f.flush()
        with zipfile.ZipFile(f.name) as z:
            name = next(n for n in z.namelist() if re.fullmatch(r'Payload/[^/]+\.app/Info\.plist', n))
            return plistlib.loads(z.read(name)), sha.hexdigest(), os.path.getsize(f.name)


def build():
    with get(f'https://api.github.com/repos/{REPO}/releases?per_page=100', api=True) as r:
        releases = json.load(r)
    versions, privacy = [], None
    for rel in sorted(releases, key=lambda x: x['published_at'] or '', reverse=True):
        ipa = next((a for a in rel['assets'] if a['name'] == 'MLAB.ipa'), None)
        if rel['draft'] or rel['prerelease'] or not ipa:
            continue
        info, sha, size = ipa_info(ipa['browser_download_url'])
        if info['CFBundleIdentifier'] != BUNDLE:
            print('preskoceno, jina aplikace:', rel['tag_name'])
            continue
        v = info['CFBundleShortVersionString']
        if privacy is None:
            privacy = {k: x for k, x in sorted(info.items()) if k.endswith('UsageDescription')}
        versions.append({
            'version': v,
            'buildVersion': info['CFBundleVersion'],
            'date': rel['published_at'],
            'localizedDescription': plain(v) or f'MLAB {v}',
            'downloadURL': ipa['browser_download_url'],
            'size': size,
            'sha256': sha,
            'minOSVersion': info['MinimumOSVersion'],
        })
        print(v, info['CFBundleVersion'], size)
    if not versions:
        sys.exit('Zadne vydani s MLAB.ipa')
    new = versions[0]
    icon = f'{RAW}/docs/source/icon.png'
    app = {
        'name': 'MLAB',
        'bundleIdentifier': BUNDLE,
        'developerName': 'Berwiin',
        'subtitle': 'Foťák s živými efekty a čtyři foto laboratoře',
        'localizedDescription': 'Foťák s živými efekty, overlay pro hyperlapsy, body a mřížkami. K tomu čtyři laboratoře pro fotky i videa: DITHR, GRAIN, '
        'INFRA a FILM, tedy dithering, analogový film, infračervený film a filmové emulace. Střih videa, vrstvy a masky. '
        'Zdarma, bez účtu, všechno zůstává v telefonu.\n\n'
        'A camera with live effects, an overlay for hyperlapses, points and grids. Plus four labs for photos and videos: '
        'dithering, analog film, infrared film and film emulations. Video editing, layers and masks. Free, no account, everything stays on your device.',
        'iconURL': icon,
        'tintColor': 'C6FF1A',
        'category': 'photo-video',
        'screenshots': [f'{RAW}/docs/source/{s}.jpg' for s in SHOTS],
        'screenshotURLs': [f'{RAW}/docs/source/{s}.jpg' for s in SHOTS],
        'versions': versions,
        'appPermissions': {'entitlements': [], 'privacy': privacy},
        # starsi obchody neznaji pole versions
        'version': new['version'],
        'versionDate': new['date'],
        'versionDescription': new['localizedDescription'],
        'downloadURL': new['downloadURL'],
        'size': new['size'],
    }
    src = {
        'name': 'MLAB',
        'identifier': 'cz.m.lab.source',
        'subtitle': 'DITHR, GRAIN, INFRA a FILM',
        'description': 'Oficiální zdroj aplikace MLAB. / The official MLAB source.',
        'iconURL': icon,
        'website': f'https://github.com/{REPO}',
        'sourceURL': f'{RAW}/apps.json',
        'tintColor': 'C6FF1A',
        'featuredApps': [BUNDLE],
        'apps': [app],
        'news': [],
    }
    with open(os.path.join(ROOT, 'apps.json'), 'w', encoding='utf-8') as f:
        json.dump(src, f, ensure_ascii=False, indent=2)
        f.write('\n')


def body(tag):
    v = tag.lstrip('v')
    return f"""MLAB: DITHR, GRAIN, INFRA a FILM v jedné aplikaci. / Four labs in one app.

**Co je nového**

{notes(v, 'Česky')}

**What's new**

{notes(v, 'English')}

| Soubor / File | Systém / System |
| --- | --- |
| MLAB.ipa | iPhone, iPad, iOS 15+ (FlareStore, SideStore) |
| MLAB.apk | Android 7+ |
| MLAB-macOS.dmg | macOS 13+ (přetáhni do Aplikací / drag to Applications) |
| MLAB-macOS-portable.zip | macOS 13+, jen aplikace, spustíš ji odkudkoliv / just the app, runs from anywhere |
| MLAB.exe | Windows 10, 11, jeden soubor bez instalace / one file, no installation |

Zdroj pro FlareStore a SideStore, který sám hlídá aktualizace / Source with automatic updates:
`{RAW}/apps.json`

[Podpoř projekt na Ko-fi / Support MLAB on Ko-fi](https://ko-fi.com/martinfilip)
"""


if __name__ == '__main__':
    cmd = sys.argv[1] if len(sys.argv) > 1 else 'build'
    if cmd == 'body':
        print(body(sys.argv[2]))
    elif cmd == 'check':
        v = re.search(r'^version: *([0-9.]+)', read('pubspec.yaml'), re.M)[1]
        if not (notes(v, 'Česky') and notes(v, 'English')):
            sys.exit(f'V CHANGELOG.md chybi popis verze {v}')
        print('popis verze', v, 'je v poradku')
    else:
        build()
