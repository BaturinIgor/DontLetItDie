#!/usr/bin/env python3
"""Prints `small=<udid>` and `large=<udid>` for the newest iOS on this Mac. Creates an iPhone SE when none exists."""
import json, subprocess


def simctl(*args):
    return subprocess.run(["xcrun", "simctl", *args], check=True, capture_output=True, text=True).stdout


runtimes = [r for r in json.loads(simctl("list", "runtimes", "-j"))["runtimes"] if r["isAvailable"] and r["platform"] == "iOS"]
newest = max(runtimes, key=lambda r: [int(p) for p in r["version"].split(".")])
types = {t["name"]: t["identifier"] for t in newest["supportedDeviceTypes"]}


def make(label, names):
    name = next(n for n in names if n in types)
    print(f"{label}={simctl('create', 'Kevin ' + label, types[name], newest['identifier']).strip()}")


make("small", ["iPhone SE (3rd generation)", "iPhone 13 mini", "iPhone 17e", "iPhone 16e"] + sorted(n for n in types if n.startswith("iPhone")))
make("large", ["iPhone 18 Pro Max", "iPhone 17 Pro Max", "iPhone 16 Pro Max"] + sorted((n for n in types if "Pro Max" in n), reverse=True))
