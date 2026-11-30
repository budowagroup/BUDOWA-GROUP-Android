import unittest
from android_version import calendar_version, local_day_bounds

def run(number, stamp, branch='release/production', run_id=None):
    return {
        'id': number if run_id is None else run_id,
        'run_number': number,
        'created_at': stamp,
        'head_branch': branch,
    }

class CalendarVersionTest(unittest.TestCase):
    def test_first_numbered_build_ignores_legacy_build(self):
        current = run(85, '2026-11-30T11:30:00Z')
        self.assertEqual(calendar_version(current, [run(84, '2026-11-30T10:00:00Z'), current]), ('26.11.30.1', 1085))

    def test_same_day_next_build_counts_only_prior_production_runs(self):
        current = run(90, '2026-11-30T18:30:00Z')
        history = [current, run(86, '2026-11-30T13:00:00Z'),
                   run(85, '2026-11-30T11:30:00Z'),
                   run(87, '2026-11-30T15:00:00Z', 'main'),
                   run(91, '2026-11-30T20:00:00Z')]
        self.assertEqual(calendar_version(current, history), ('26.11.30.3', 1090))

    def test_midnight_warsaw_resets_counter(self):
        current = run(92, '2026-11-30T23:00:00Z')
        history = [run(90, '2026-11-30T22:59:59Z'), current]
        self.assertEqual(calendar_version(current, history), ('26.12.01.1', 1092))

    def test_rerun_duplicate_does_not_increment(self):
        current = run(86,'2026-11-30T13:00:00Z')
        history = [run(85,'2026-11-30T11:30:00Z'), current, current]
        self.assertEqual(calendar_version(current,history), ('26.11.30.2', 1086))

    def test_missing_current_run_fails_closed(self):
        with self.assertRaises(ValueError):
            calendar_version(run(85,'2026-11-30T11:30:00Z'), [])

    def test_branch_isolated(self):
        current = run(85,'2026-11-30T11:30:00Z','main')
        with self.assertRaises(ValueError):
            calendar_version(current,[current])

    def test_midnight_date_bounds_include_dst(self):
        self.assertEqual(local_day_bounds('2026-03-29T07:00:00Z'),
                         ('2026-03-28T23:00:00Z','2026-03-29T21:59:59Z'))
        self.assertEqual(local_day_bounds('2026-11-30T11:30:00Z'),
                         ('2026-11-29T23:00:00Z','2026-11-30T22:59:59Z'))

if __name__ == '__main__':
    unittest.main()
