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
