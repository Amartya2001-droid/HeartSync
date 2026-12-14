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
        rows.append(parse_observation(row, number))
    return rows


def parse_observation(row, number):
    def read_day(field, required=False):
        raw = row[field]
        if not raw and not required:
            return None
        if not re.fullmatch(r'[0-9]{4}-[0-9]{2}-[0-9]{2}', raw):
            raise ValueError(f'Row {number}: use YYYY-MM-DD for session dates.')
        try:
            return date.fromisoformat(raw)
        except ValueError:
            raise ValueError(f'Row {number}: invalid calendar date.') from None

    def read_answer(field, required=False):
        raw = row[field]
        if raw not in ('yes', 'no') and (raw or required):
            raise ValueError(f'Row {number}: expected yes, no, or blank where allowed.')
        return {'yes': True, 'no': False}.get(raw)

    start = read_day('first_session', required=True)
    followup = read_day('followup_day')
    unassisted = read_answer('first_completed_unassisted', required=True)
    returned = read_answer('returned')
    interest = read_answer('pack_interest')
    if followup is None and (returned is not None or interest is not None):
        raise ValueError(f'Row {number}: record a follow-up date before entering follow-up answers.')
    if followup and followup <= start:
        raise ValueError(f'Row {number}: the follow-up date must be after the first session.')
    if followup and returned is None:
        raise ValueError(f'Row {number}: record whether the pair returned.')
    return dict(start=start, followup=followup, unassisted=unassisted, returned=returned, interest=interest)
