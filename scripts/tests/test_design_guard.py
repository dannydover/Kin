"""Synthetic cases for the design-system check in scripts/check-design.py."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location(
    'design', Path(__file__).resolve().parents[1] / 'check-design.py')
design = importlib.util.module_from_spec(spec)
spec.loader.exec_module(design)


def rules(line):
    return [rule for _, rule in design.scan_text(line)]


class DesignRuleTests(unittest.TestCase):
    def test_off_system_values_are_flagged(self):
        cases = {
            'Text("x").foregroundStyle(Color(red: 0.2, green: 0.1, blue: 0))': 'raw-color',
            'let c = UIColor(white: 0.5, alpha: 1)': 'raw-color',
            'let c = Color("KinAccent")': 'raw-color',
            'Text("x").foregroundStyle(.blue)': 'named-system-color',
            'Text("x").foregroundColor(Color.red)': 'named-system-color',
            'Image(systemName: "x").tint(.orange)': 'named-system-color',
            'Text("x").foregroundStyle(.secondary)': 'system-hierarchical-style',
            'Text("x").font(.custom("Georgia", size: 12))': 'custom-font',
            'Image(systemName: "x").font(.system(size: 48))': 'fixed-font-size',
            'RoundedRectangle(cornerRadius: 12)': 'radius-literal',
            'view.kinPanel(radius: 20)': 'radius-literal',
        }
        for line, rule in cases.items():
            with self.subTest(line=line):
                self.assertIn(rule, rules(line))

    def test_tokens_and_native_styles_pass(self):
        for line in [
            'Text("x").foregroundStyle(KinTheme.secondary)',
            'RoundedRectangle(cornerRadius: KinRadius.node)',
            'view.kinPanel(radius: KinRadius.card)',
            'Text("x").font(.subheadline.weight(.semibold))',
            'KinTitle(text: name, size: KinTitleSize.row)',
            'Color.clear.frame(width: 10)',
            'Button("Delete", role: .destructive) {}',
        ]:
            with self.subTest(line=line):
                self.assertEqual(rules(line), [])

    def test_comments_and_reviewed_exceptions_are_skipped(self):
        self.assertEqual(rules('// RoundedRectangle(cornerRadius: 12)'), [])
        self.assertEqual(rules('Path(roundedRect: r, cornerRadius: 5) // design-exception: key miniature'), [])


class DesignBaselineTests(unittest.TestCase):
    def run_check(self, source, baseline):
        with tempfile.TemporaryDirectory() as root:
            root = Path(root)
            (root / 'Kin/Views').mkdir(parents=True)
            (root / 'scripts').mkdir()
            (root / 'Kin/Views/Theme.swift').write_text('let c = Color(red: 1, green: 0, blue: 0)\n')
            (root / 'Kin/Views/Example.swift').write_text(source)
            (root / design.BASELINE).write_text(json.dumps(baseline))
            return design.check(root)

    def test_theme_is_the_token_source(self):
        self.assertEqual(self.run_check('let x = 1\n', {}), ([], []))

    def test_new_occurrence_beyond_baseline_fails(self):
        errors, _ = self.run_check('RoundedRectangle(cornerRadius: 12)\nRoundedRectangle(cornerRadius: 9)\n',
                                   {'Kin/Views/Example.swift': {'radius-literal': 1}})
        self.assertEqual(len(errors), 1)
        self.assertIn('radius-literal', errors[0])
        self.assertIn('KinRadius', errors[0])

    def test_baseline_allows_existing_and_asks_to_ratchet_down(self):
        errors, notes = self.run_check('RoundedRectangle(cornerRadius: 12)\n',
                                       {'Kin/Views/Example.swift': {'radius-literal': 2}})
        self.assertEqual(errors, [])
        self.assertEqual(len(notes), 1)


if __name__ == '__main__':
    unittest.main()
