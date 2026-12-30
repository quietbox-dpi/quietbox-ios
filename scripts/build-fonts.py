#!/usr/bin/env python3
"""Writes Support/Fonts: Roboto and Material Symbols, cut down to what the app shows. Needs fonttools.
Run it after adding a case to `Symbol` in Sources/QuietboxApp/Material.swift."""
import io, re, urllib.request
from pathlib import Path
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Support/Fonts"
ROBOTO = "https://github.com/google/fonts/raw/main/ofl/roboto/"
SYMBOLS = "https://github.com/google/material-design-icons/raw/master/"


def get(url):
    return urllib.request.urlopen(url).read()


def cut(data, axes, family, style, unicodes, features):
    font = instantiateVariableFont(TTFont(io.BytesIO(data)), axes)
    options = subset.Options(layout_features=features, hinting=False, name_IDs=[0, 1, 2, 3, 4, 5, 6, 13, 14])
    s = subset.Subsetter(options)
    s.populate(unicodes=unicodes)
    s.subset(font)
    names = {1: f"{family} {style}", 2: "Regular", 3: f"{family}-{style}", 4: f"{family} {style}", 6: f"{family}-{style}"}
    for i, text in names.items():
        font["name"].setName(text, i, 3, 1, 0x409)
    font.save(OUT / f"{family}-{style}.ttf")


OUT.mkdir(exist_ok=True)
roboto = get(ROBOTO + "Roboto%5Bwdth,wght%5D.ttf")
# Latin with the Turkish letters, Russian, and general punctuation; iOS falls back to its own font for the rest
letters = [*range(0x20, 0x7F), *range(0xA0, 0x180), 0x401, *range(0x410, 0x450), 0x451, *range(0x2010, 0x2040)]
for style, weight in ("Regular", 400), ("Medium", 500):
    cut(roboto, {"wght": weight, "wdth": 100}, "Roboto", style, letters, ["kern", "mark", "mkmk", "ccmp", "locl", "tnum"])

symbols = get(SYMBOLS + "variablefont/MaterialSymbolsRounded%5BFILL,GRAD,opsz,wght%5D.ttf")
source = (ROOT / "Sources/QuietboxApp/Material.swift").read_text()
used = [int(c, 16) for c in re.findall(r'case \w+ = "\\u\{(\w+)\}"', source)]
assert used, "no symbols found in Material.swift"
for style, fill in ("Regular", 0), ("Filled", 1):
    cut(symbols, {"FILL": fill, "GRAD": 0, "opsz": 24, "wght": 400}, "QuietboxSymbols", style, used, [])

(OUT / "LICENSE-Roboto.txt").write_bytes(get(ROBOTO + "OFL.txt"))
(OUT / "LICENSE-MaterialSymbols.txt").write_bytes(get(SYMBOLS + "LICENSE"))
