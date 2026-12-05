#!/usr/bin/env python3
"""Fail when the committed iOS fixture differs from Android's numeric program contract."""
from pathlib import Path
import json
import re
import sys

root = Path(__file__).resolve().parents[2]
source = (root / 'app/src/main/java/com/example/data/model/TrainingProgram.kt').read_text()
pattern = re.compile(r'TrainingProgram\(\s*id\s*=\s*"([^"]+)".*?sets\s*=\s*listOf\(([^)]+)\),\s*restTimeSeconds\s*=\s*(\d+)', re.S)
programs = [{'id': identifier, 'sets': [int(n.strip()) for n in sets.split(',')], 'restTimeSeconds': int(rest)} for identifier, sets, rest in pattern.findall(source)]
if len(programs) != 4:
    raise SystemExit('Android program format changed. Review and update the contract extractor.')
destination = root / 'ios/PushupCore/Tests/PushupCoreTests/Fixtures/android-programs.json'
expected = json.dumps(programs, indent=2) + '\n'
if '--write' in sys.argv:
    destination.write_text(expected)
elif not destination.exists() or destination.read_text() != expected:
    raise SystemExit('Android programs changed. Regenerate with --write and update the iOS implementation in the same change.')
print('Android program IDs, sets and rest periods match the iOS test fixture.')
