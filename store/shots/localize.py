#!/usr/bin/env python3
"""Writes shots-<locale>.swift for every locale in titles.json: the English builder with its nine titles replaced.
Usage: localize.py <shots.swift from the branch store-screens> <titles.json> <out dir>"""
import json, re, sys

src = open(sys.argv[1], encoding="utf-8").read()
calls = re.findall(r'^(?:art|app)\("(\d)", "[^"]+", ("(?:[^"\\]|\\.)*")', src, flags=re.M)
assert [n for n, _ in calls] == list("123456789"), calls
for loc, titles in json.load(open(sys.argv[2], encoding="utf-8")).items():
    out = src
    for (_, old), new in zip(calls, titles):
        assert out.count(old) == 1, old
        out = out.replace(old, json.dumps(new, ensure_ascii=False))
    open(f"{sys.argv[3]}/shots-{loc}.swift", "w", encoding="utf-8").write(out)
    print(loc)
