import io
import unittest
from beta_summary import FIELDS, read_rows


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
