# Vypise report.json citelne; skonci chybou, kdyz neco neproslo nebo samokontrola nedobehla.
import json, sys
try:
    r = json.load(open('out/report.json', encoding='utf-8'))
except Exception as e:
    print('REPORT CHYBI:', e); sys.exit(1)
sys.stdout.reconfigure(encoding='utf-8')
print(f"== {r['os']} {r['version']} ({r['mode']}) dobehlo: {r['done']}")
bad = 0
for s in r['steps']:
    bad += not s['ok']
    print(('OK   ' if s['ok'] else 'CHYBA'), s['name'], f"{s['ms']} ms", s.get('info', ''))
for e in r['errors']:
    print('FLUTTER', e)
sys.exit(1 if bad or not r['done'] or r['errors'] else 0)
