#!/usr/bin/env python3
"""Export reproducible whole-word Zipf scores from wordfreq 3.1.1."""
from importlib.metadata import version
from pathlib import Path
import hashlib
import json
import re
import zlib
from wordfreq import top_n_list, zipf_frequency

VERSION = "3.1.1"
LIMITS = {"en": 100_000, "ru": 150_000}
if version("wordfreq") != VERSION:
    raise SystemExit(f"Install wordfreq=={VERSION}")
root = Path(__file__).resolve().parents[1]
output = root / "Packages/NikSwitcherCore/Sources/InputCore/Resources"
output.mkdir(parents=True, exist_ok=True)
manifest = {"source": "wordfreq", "version": VERSION, "license": "CC-BY-SA-4.0", "format": "tsv-deflate", "languages": {}}
for language, alphabet in [("en", r"[a-z]{1,64}"), ("ru", r"[а-яё]{1,64}")]:
    limit = LIMITS[language]
    seen = set()
    rows = []
    for word in top_n_list(language, limit * 3, wordlist="large"):
        word = word.lower()
        if word in seen or re.fullmatch(alphabet, word) is None:
            continue
        seen.add(word)
        score = round(zipf_frequency(word, language, wordlist="large") * 100)
        if score <= 0:
            continue
        rows.append((word, score))
        if len(rows) == limit:
            break
    path = output / f"lexicon-{language}.deflate"
    data = "".join(f"{word}\t{score}\n" for word, score in rows).encode("utf-8")
    codec = zlib.compressobj(9, wbits=-15)
    compressed = codec.compress(data) + codec.flush()
    path.write_bytes(compressed)
    manifest["languages"][language] = {"entries": len(rows), "sha256": hashlib.sha256(compressed).hexdigest()}
    print(language, len(rows), len(data), len(compressed))
(output / "lexicon-manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
