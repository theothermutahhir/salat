#!/usr/bin/env python3
"""Rebuilds ios/Resources/ayat.json, the verses behind Ayah of the day.

The Arabic is the Tanzil Project's Uthmani text (tanzil.net, CC BY 3.0, copied
verbatim). The English is by Talal Itani (ClearQuran.com, CC BY-ND 4.0, wording
unchanged). Run it with network access; it writes only the verses listed here.
"""
import json
from pathlib import Path
from urllib.request import urlopen

ARABIC = "https://tanzil.net/pub/download/index.php?quranType=uthmani&outType=txt-2&agree=true"
ENGLISH = "https://tanzil.net/trans/en.itani"
NAMES = {2: "Al-Baqarah", 3: "Ali ʿImran", 4: "An-Nisa", 7: "Al-Aʿraf", 11: "Hud", 13: "Ar-Raʿd",
         15: "Al-Hijr", 16: "An-Nahl", 17: "Al-Isra", 18: "Al-Kahf", 20: "Ta-Ha", 28: "Al-Qasas",
         29: "Al-ʿAnkabut", 31: "Luqman", 33: "Al-Ahzab", 39: "Az-Zumar", 50: "Qaf", 55: "Ar-Rahman",
         64: "At-Taghabun", 70: "Al-Maʿarij", 73: "Al-Muzzammil", 76: "Al-Insan", 93: "Ad-Duha",
         94: "Ash-Sharh", 95: "At-Tin"}
VERSES = """94:5 2:152 13:28 2:153 39:53 2:186 93:5 11:114 20:14 50:16 29:45 2:45 16:97 2:238 55:60
16:128 17:78 33:41 64:11 70:5 95:4 2:110 7:205 11:115 20:132 29:69 31:17 33:43 73:8 76:25 94:7 94:8
3:200 15:98 15:99 3:8 2:201 18:10 28:24 4:103 2:43 7:56 20:130 55:13""".split()


def load(url):
    verses = {}
    for line in urlopen(url, timeout=60).read().decode("utf-8").splitlines():
        parts = line.split("|", 2)
        if len(parts) == 3 and parts[0].isdigit():
            verses[(int(parts[0]), int(parts[1]))] = parts[2]
    return verses


arabic, english = load(ARABIC), load(ENGLISH)
out = []
for reference in VERSES:
    surah, ayah = map(int, reference.split(":"))
    out.append({"surah": surah, "ayah": ayah, "name": NAMES[surah],
                "arabic": arabic[(surah, ayah)], "text": english[(surah, ayah)]})
target = Path(__file__).resolve().parent.parent / "ios/Resources/ayat.json"
target.write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8")
print(f"wrote {len(out)} verses")
