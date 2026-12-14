import io
from pathlib import Path
import json
import subprocess
import sys
import tempfile
from datetime import date
import unittest
from beta_summary import FIELDS, read_rows, summarize


def parse(*rows):
    return read_rows(io.StringIO(','.join(FIELDS) + '\n' + '\n'.join(rows)))


class BetaSummaryTests(unittest.TestCase):
    def test_rejects_identifying_columns_and_duplicate_pair_codes(self):
        with self.assertRaisesRegex(ValueError, 'exact beta columns'):
            read_rows(io.StringIO('name,email,note\nFixture,noreply@example.invalid,hello'))
        row = 'B001,2026-01-01,yes,,,'
        with self.assertRaisesRegex(ValueError, 'unique'):
            parse(row, row)
        with self.assertRaisesRegex(ValueError, 'unique'):
            parse('Name,2026-01-01,yes,,,')
        with self.assertRaisesRegex(ValueError, 'number of columns'):
            parse('B001,2026-01-01,yes')
        self.assertEqual(len(parse(row)), 1)

    def test_rejects_invalid_dates_and_unobserved_outcomes(self):
        for row, reason in [
            ('B001,2026-02-30,yes,,,', 'invalid calendar'),
            ('B001,2026-01-01,maybe,,,', 'expected yes'),
            ('B001,2026-01-01,yes,,yes,', 'follow-up date'),
            ('B001,2026-01-01,no,2026-01-01,no,', 'after the first'),
            ('B001,2026-01-01,no,2026-01-02,,', 'whether the pair returned'),
        ]:
            with self.subTest(reason=reason), self.assertRaisesRegex(ValueError, reason):
                parse(row)

    def test_retention_uses_mature_observed_pairs_not_enrolled_pairs(self):
        rows = parse('B001,2026-01-01,yes,2026-01-08,yes,',
                     'B002,2026-01-01,yes,2026-01-08,no,',
                     'B003,2026-01-01,no,2026-01-03,no,',
                     'B004,2026-01-07,no,,,')
        result = summarize(rows, as_of=date(2026, 1, 8))
        self.assertEqual(result['first_session'], {'completed_unassisted': 2, 'observed': 4})
        self.assertEqual(result['week_one'], {'eligible': 3, 'observed': 2, 'returned': 1, 'missing_followup': 1})
        with self.assertRaisesRegex(ValueError, 'later'):
            summarize(rows, as_of=date(2026, 1, 7))

    def test_optional_pack_interest_excludes_unanswered_and_is_not_revenue(self):
        rows = parse('B001,2026-01-01,yes,2026-01-08,yes,yes',
                     'B002,2026-01-01,yes,2026-01-08,no,no',
                     'B003,2026-01-01,no,2026-01-08,no,')
        pack = summarize(rows, as_of=date(2026, 1, 8))['optional_pack']
        self.assertEqual((pack['interested'], pack['answered']), (1, 2))
        self.assertIn('no purchase', pack['note'])

    def test_cli_outputs_only_aggregate_counts(self):
        with tempfile.TemporaryDirectory() as temp:
            cohort = Path(temp) / 'cohort.csv'
            cohort.write_text(','.join(FIELDS) + '\nB013,2026-01-01,yes,2026-01-08,yes,yes\n')
            script = Path(__file__).with_name('beta_summary.py')
            output = subprocess.check_output([sys.executable, str(script), str(cohort),
                                              '--as-of', '2026-01-08'], text=True)
            self.assertNotIn('B013', output)
            self.assertEqual(json.loads(output)['week_one']['returned'], 1)
