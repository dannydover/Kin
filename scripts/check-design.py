#!/usr/bin/env python3
"""Keep new Kin UI on the design system: colors, fonts and radii come from Theme.swift.

Rules are described in Development/DesignSystem.md#enforced-rules. Theme.swift is
the only file allowed to define raw values. Existing occurrences that predate this
check are counted in scripts/design-baseline.json; a file may not exceed its
baseline. Lower the baseline when you remove one. Raising it, or marking a line
with `// design-exception: <reason>`, needs the owner's design review.

Usage: python3 scripts/check-design.py [ROOT]
"""
from pathlib import Path
import json
import re
import sys

TOKEN_SOURCE = 'Kin/Views/Theme.swift'
SOURCE_DIR = 'Kin'
BASELINE = 'scripts/design-baseline.json'
EXCEPTION_MARKER = 'design-exception:'
NAMED = r'(?:red|orange|yellow|green|mint|teal|cyan|blue|indigo|purple|pink|brown|gray|black|white)'
STYLE_CALL = r'(?:foregroundStyle|foregroundColor|tint|fill|stroke|background|accentColor)'

RULES = {
    'raw-color': (
        re.compile(r'\b(?:UI)?Color\(\s*(?:red|white|hue|displayP3Red|hex)\s*:|#colorLiteral|\bColor\(\s*"'),
        'Use a KinTheme color. New colors are named assets added to KinTheme after design review.'),
    'named-system-color': (
        re.compile(r'\b(?:Color|UIColor)\.(?:system)?' + NAMED + r'\b|' + STYLE_CALL + r'\(\s*\.' + NAMED + r'\b'),
        'System colors ignore the warm palette. Use KinTheme (KinTheme.destructive for red).'),
    'system-hierarchical-style': (
        re.compile(STYLE_CALL + r'\(\s*\.(?:primary|secondary|tertiary|quaternary)\b'),
        'Use KinTheme.text, KinTheme.secondary or KinTheme.helperText instead of system hierarchy.'),
    'custom-font': (
        re.compile(r'\bFont\.custom\(|\.custom\(\s*"|UIFont\(\s*name:'),
        'Use KinTitle / KinTheme.titleFont for the serif and system text styles for everything else.'),
    'fixed-font-size': (
        re.compile(r'\.system\(\s*size\s*:'),
        'Use a Dynamic Type text style (.body, .subheadline, .caption) or a KinTitleSize with KinTitle.'),
    'radius-literal': (
        re.compile(r'\b(?:cornerRadius|radius)\s*:\s*[0-9]'),
        'Use a KinRadius token.'),
}


def scan_text(text):
    """Return [(line_number, rule)] for one Swift file's text."""
    hits = []
    for number, line in enumerate(text.splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith('//') or EXCEPTION_MARKER in line:
            continue
        code = line.split('//', 1)[0] if '"' not in line else line
        for rule, (pattern, _) in RULES.items():
            if pattern.search(code):
                hits.append((number, rule))
    return hits


def check(root):
    root = Path(root)
    baseline = json.loads((root / BASELINE).read_text())
    errors, notes = [], []
    counts = {}
    for path in sorted((root / SOURCE_DIR).rglob('*.swift')):
        name = path.relative_to(root).as_posix()
        if name == TOKEN_SOURCE:
            continue
        for number, rule in scan_text(path.read_text(encoding='utf-8')):
            counts.setdefault(name, {}).setdefault(rule, []).append(number)
    for name in sorted(set(counts) | set(baseline)):
        for rule in sorted(set(counts.get(name, {})) | set(baseline.get(name, {}))):
            lines = counts.get(name, {}).get(rule, [])
            allowed = baseline.get(name, {}).get(rule, 0)
            if len(lines) > allowed:
                where = ', '.join(str(n) for n in lines)
                errors.append(f'{name}:{lines[0]}: {rule} ({len(lines)} found, {allowed} allowed; lines {where}). '
                              + RULES[rule][1])
            elif len(lines) < allowed:
                notes.append(f'{name}: {rule} dropped to {len(lines)}; lower {BASELINE} to {len(lines)}.')
    return errors, notes


def main(argv):
    errors, notes = check(argv[1] if len(argv) > 1 else Path(__file__).resolve().parents[1])
    for note in notes:
        print('note: ' + note)
    for error in errors:
        print('design: ' + error, file=sys.stderr)
    if errors:
        print('See Development/DesignSystem.md#enforced-rules.', file=sys.stderr)
        return 1
    print('Design system check passed.')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
