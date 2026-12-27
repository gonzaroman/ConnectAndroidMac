#!/usr/bin/env python3
"""Every L("…") in the code must be translated, with the same % arguments, and nothing should be left over."""
import pathlib, re, sys
root = pathlib.Path(__file__).resolve().parent.parent
used = set()
for f in (root / "Sources/ConnectAndroidMac").glob("*.swift"):
    used |= set(re.findall(r'\bL\("((?:[^"\\]|\\.)*)"', f.read_text()))
bad = False
for f in sorted((root / "Resources").glob("*.lproj/Localizable.strings")):
    if f.parent.name == "en.lproj":
        continue
    pairs = dict(re.findall(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";$', f.read_text(), re.M))
    args = lambda s: sorted(re.findall(r"%(?:\d+\$)?([@d%])", s))
    for label, keys in [("missing", used - set(pairs)), ("unused", set(pairs) - used),
                        ("arguments", {k for k, v in pairs.items() if args(k) != args(v)})]:
        for k in sorted(keys):
            bad = True
            print(f"{f.parent.name}: {label}: {k}", file=sys.stderr)
sys.exit(bad)
