"""Prints a version's part of CHANGELOG.md, for its GitHub release.

    python3 tools/release-notes.py 0.1.0
"""
import re
import sys
from pathlib import Path

text = (Path(__file__).resolve().parent.parent / "CHANGELOG.md").read_text(encoding="utf-8")
found = re.search(rf"^## \[{re.escape(sys.argv[1])}\b[^\n]*\n(.*?)(?=^## \[|\Z)", text, re.M | re.S)
if not found:
    sys.exit(f"error: CHANGELOG.md has nothing for {sys.argv[1]}")
sys.stdout.reconfigure(encoding="utf-8")
# GitHub keeps line breaks in release notes: join the wrapped lines.
print(re.sub(r'(?<=\S)\n(?![\n#-]) *', ' ', found.group(1).strip()))
