import json, re, sys
SPEC = re.compile(r'%(?:(\d+)\$)?(@|lld|d|f|%)')
def specs(s): return sorted((m.group(1) or '', m.group(2)) for m in SPEC.finditer(s))
src = json.load(open('ios/Localization/en.source.json'))
bad = 0
for code in sys.argv[1:]:
    try: t = json.load(open(f'ios/Localization/{code}.json'))
    except Exception as e: print(code, 'cannot read:', e); bad += 1; continue
    for k in src:
        if k not in t: print(code, 'MISSING', repr(k)); bad += 1; continue
        v = t[k]
        if not isinstance(v, str) or not v.strip(): print(code, 'EMPTY', repr(k)); bad += 1; continue
        if specs(v) != specs(src[k]): print(code, 'SPECIFIERS', repr(k), '->', repr(v), 'need', specs(src[k])); bad += 1
        e = src[k]; lim = len(e) + 10 if len(e) < 25 else len(e) * 1.6
        wide = code in ('ja', 'ko', 'zh-Hans', 'zh-Hant', 'th')
        n = len(v) * (1.8 if wide and code != 'th' else 1)
        if n > lim and k != "Don't Let It Die": print(code, 'LONG', repr(e), '->', repr(v), len(v)); bad += 1
        if v == e and len(e) > 3 and k not in ("Don't Let It Die", 'OK') and code not in (): print(code, 'SAME AS ENGLISH (fine only if intended)', repr(e))
        if v != v.strip(): print(code, 'SPACES', repr(k)); bad += 1
    for k in t:
        if k not in src: print(code, 'EXTRA', repr(k)); bad += 1
print('OK' if not bad else f'{bad} problems')
