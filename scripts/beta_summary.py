"""Summarize local, anonymous pilot checklist rows. Never read app backups."""
import csv
import re
from datetime import date

FIELDS = ('pair_code', 'first_session', 'first_completed_unassisted', 'followup_day', 'returned', 'pack_interest')
PAIR_CODE = re.compile(r'B[0-9]{3}')


def read_rows(stream):
    reader = csv.DictReader(stream)
    if tuple(reader.fieldnames or ()) != FIELDS:
        raise ValueError('Use the exact beta columns; do not include names, contact details or reflections.')
    seen = set()
    rows = []
    for number, row in enumerate(reader, start=2):
        if None in row or None in row.values():
            raise ValueError(f'Row {number}: incorrect number of columns.')
        code = row['pair_code']
        if not PAIR_CODE.fullmatch(code) or code in seen:
            raise ValueError(f'Row {number}: pair code must be a unique B plus three digits.')
        seen.add(code)
        rows.append(row)
    return rows
