# Frequency resources

The two derived DEFLATE-compressed TSV files are generated from **wordfreq 3.1.1**, copyright 2022 Robyn Speer.

- Source: https://github.com/rspeer/wordfreq
- Package: https://pypi.org/project/wordfreq/3.1.1/
- Source notices: https://github.com/rspeer/wordfreq/blob/master/NOTICE.md
- Data license: Creative Commons Attribution-ShareAlike 4.0 International
  (https://creativecommons.org/licenses/by-sa/4.0/).

The derived frequency resources are distributed under CC BY-SA 4.0. The source code of NikSwitcher is distributed under the repository's Apache License 2.0. The original source notice is included as wordfreq-NOTICE.md.

Modifications: filtered to whole English or Russian alphabetic words of 1–64 letters (short entries protect legitimate input), normalized lowercase, retained 100,000 English and 150,000 Russian entries, exported Zipf frequency multiplied by 100 and compressed each TSV with raw DEFLATE. No text from NikSwitcher users is included.

Reproduce from the repository root with Python and wordfreq==3.1.1:

    python3 Scripts/generate_lexicons.py

The JSON manifest identifies the resource version, entry counts and hashes.
