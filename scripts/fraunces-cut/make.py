"""Makes app/Resources/Fraunces.ttf, the app's heading font, in the weight asked for.

The file is one static cut of the variable font Fraunces (SIL Open Font License 1.1): optical size 14,
sharp (SOFT 0), not wonky (WONK 0), overlapping outlines merged, and only the characters the app's cut
has always had (222, Latin). Made this way at weight 600, it is the cut the app had through 2.3.1 to
within a hair's breadth at 320 px: the same 245 glyphs, widths, kerning pairs and line measures.

The source is not in this repository. Download it once, into a folder of its own:
  https://github.com/google/fonts/blob/main/ofl/fraunces/Fraunces%5BSOFT%2CWONK%2Copsz%2Cwght%5D.ttf
  ("Version 1.000;[b76b70a41]", 360,440 bytes; its sha256 is SOURCE_SHA256 below, and any other file is refused)

  uv run --with fonttools==4.69.1 --with skia-pathops==0.9.2 python -I scripts/fraunces-cut/make.py <source.ttf> 400 Regular

With those two versions the Regular cut comes out the same file each time (1 Jan 2027):
sha256 89d3d14b9ef516292606d0ec97db2719af8a8e873a5332b512830f48e260807a
(Medium, weight 500, which the app had for a few hours: c75d8b8ee7bfb7cdd1b880bda70e077be7f78e327c8a5aec2898777d2db35e09).

Then set `OWFont.serifFace` in app/Sources/OpenWhisperer/Theme.swift to the family the script prints
("Fraunces Regular"), run HookTests (`bundledFontFailures()` holds the name against the file) and draw
the windows and the README's pictures again: every heading changes.
"""
from __future__ import annotations

import hashlib
import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import OverlapMode, instantiateVariableFont

SOURCE_SHA256 = "177ff6c0f14e5550a3c624247cd1189611d4eb65d000b14944c63d967958abbb"
TARGET = Path(__file__).resolve().parents[2] / "app" / "Resources" / "Fraunces.ttf"
DESIGN = {"opsz": 14, "SOFT": 0, "WONK": 0}
FEATURES = ["liga", "rvrn", "kern"]


def make(source: Path, weight: int, style: str, target: Path = TARGET) -> str:
    """Writes the cut of `weight` to `target`, with the characters `target` holds now. Returns its family name."""
    if hashlib.sha256(source.read_bytes()).hexdigest() != SOURCE_SHA256:
        raise SystemExit(f"{source} is not the source this cut is made from (another sha256): see the top of this file")
    if not 100 <= weight <= 900:
        raise SystemExit("the weight is a number from 100 to 900")
    characters = sorted(TTFont(target).getBestCmap())
    family = f"Fraunces {style}"

    # The source's own date stays in the file: made twice, the cut is the same file, byte for byte.
    font = instantiateVariableFont(TTFont(source, recalcTimestamp=False), {"wght": weight, **DESIGN}, overlap=OverlapMode.REMOVE)
    options = subset.Options()
    options.layout_features = FEATURES
    options.name_IDs = ["*"]
    options.name_languages = ["*"]
    options.notdef_outline = True
    options.glyph_names = True
    options.hinting = False
    options.drop_tables += ["DSIG"]
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=characters)
    subsetter.subset(font)

    # One family with one face, as the cut before it: SwiftUI and NSFont find it by this name.
    names = {1: family, 2: "Regular", 3: f"1.000;UCT;Fraunces-{style}", 4: family, 6: f"Fraunces-{style}"}
    table = font["name"]
    table.names = [record for record in table.names if record.nameID not in (16, 17, 21, 22, 25)]
    for record in table.names:
        if record.nameID in names:
            record.string = names[record.nameID]
    font["OS/2"].usWeightClass = weight
    font["OS/2"].fsSelection = (font["OS/2"].fsSelection & ~0b100001) | 0b1000000  # regular: not bold, not italic
    font["head"].macStyle = 0
    font.save(target)

    written = TTFont(target)
    if sorted(written.getBestCmap()) != characters:
        raise SystemExit(f"{target} lost or gained characters: not as before")
    return str(written["name"].getDebugName(1))


if __name__ == "__main__":
    if len(sys.argv) != 4 or not sys.argv[2].isdigit():
        raise SystemExit("usage: make.py <Fraunces variable source .ttf> <weight, as 400> <style name, as Regular>")
    family = make(Path(sys.argv[1]), int(sys.argv[2]), sys.argv[3])
    print(f'{TARGET}: "{family}", weight {sys.argv[2]}. Now set OWFont.serifFace to "{family}".')
