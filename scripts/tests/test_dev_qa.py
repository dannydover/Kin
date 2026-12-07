import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('dev_qa', Path(__file__).resolve().parents[1] / 'dev-qa.py')
dev_qa = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dev_qa)


def case(identifier, result):
    return {'nodeType': 'Test Case', 'nodeIdentifier': identifier, 'result': result}


def report(*cases):
    return {'testNodes': [{'nodeType': 'Test Plan', 'children': [
        {'nodeType': 'UI test bundle', 'name': 'KinUITests', 'children': [
            {'nodeType': 'Test Suite', 'children': list(cases)}]}]}]}


class DevQATests(unittest.TestCase):
    def test_tally_keeps_results_separate_and_lists_non_passes(self):
        counts, others, identifiers = dev_qa.tally(report(
            case('A/testOne()', 'Passed'), case('A/testTwo()', 'Failed'), case('A/testThree()', 'Skipped')))
        self.assertEqual(counts, {'Passed': 1, 'Failed': 1, 'Skipped': 1, 'Expected Failure': 0})
        self.assertEqual(others, [('Failed', 'KinUITests/A/testTwo()'), ('Skipped', 'KinUITests/A/testThree()')])
        self.assertEqual(len(identifiers), 3)

    def test_tally_rejects_unfinished_results_and_missing_tree(self):
        with self.assertRaises(ValueError):
            dev_qa.tally(report(case('A/testOne()', None)))
        with self.assertRaises(ValueError):
            dev_qa.tally({})

    def summary(self, records, release='passed', focused=False):
        with tempfile.TemporaryDirectory() as folder:
            return dev_qa.write_summary(Path(folder), {'Commit': 'synthetic'}, records, release, focused)

    def record(self, group, **counts):
        base = dict.fromkeys(dev_qa.RESULTS, 0)
        base.update(counts)
        return {'group': group, 'counts': base, 'others': [], 'complete': True, 'simulator_deleted': True}

    def test_summary_is_clean_only_when_everything_ran_and_passed(self):
        self.assertTrue(self.summary([self.record('unit', Passed=3)]))
        self.assertFalse(self.summary([self.record('unit', Passed=3, Failed=1)]))
        self.assertFalse(self.summary([self.record('unit', Passed=3, Skipped=1)]))
        self.assertFalse(self.summary([self.record('unit', Passed=3)], release='failed (x)'))
        missing = {'group': 'ui-0', 'problem': 'no bundle', 'simulator_deleted': True}
        self.assertFalse(self.summary([self.record('unit', Passed=3), missing]))
        leaked = self.record('unit', Passed=3)
        leaked['simulator_deleted'] = False
        self.assertFalse(self.summary([leaked]))

    def test_one_granted_contacts_skip_is_covered_only_by_a_passing_denied_run(self):
        shard = self.record('ui-0', Passed=5, Skipped=1)
        self.assertTrue(self.summary([shard, self.record('denied-contacts', Passed=1)]))
        self.assertFalse(self.summary([shard, self.record('denied-contacts', Failed=1)]))
        self.assertFalse(self.summary([self.record('ui-0', Passed=5, Skipped=2),
                                       self.record('denied-contacts', Passed=1)]))


if __name__ == '__main__':
    unittest.main()
