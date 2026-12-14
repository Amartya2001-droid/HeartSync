"""Summarize local, anonymous pilot checklist rows. Never read app backups."""
import argparse
import csv
import json
from pathlib import Path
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


def summarize(rows, *, as_of):
    """Count independently observed signals; never infer wins from missing follow-ups."""
    for row in rows:
        if row['start'] > as_of or (row['followup'] and row['followup'] > as_of):
            raise ValueError('Observations cannot be later than the report date.')
    completed = sum(row['unassisted'] for row in rows)
    eligible = [row for row in rows if (as_of - row['start']).days >= 7]
    # At least a full week must have elapsed before asking whether a return happened on days 1–7.
    observed = [row for row in eligible if row['followup'] and (row['followup'] - row['start']).days >= 7]
    pack_answers = [row['interest'] for row in observed if row['interest'] is not None]
    return {
        'first_session': {'completed_unassisted': completed, 'observed': len(rows)},
        'optional_pack': {'interested': sum(pack_answers), 'answered': len(pack_answers),
                          'note': 'Stated interest only; no purchase, willingness to pay or revenue verified.'},
        'week_one': {'eligible': len(eligible), 'observed': len(observed),
                     'returned': sum(row['returned'] for row in observed),
                     'missing_followup': len(eligible) - len(observed)},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('csv', type=Path, help='Private, consented cohort checklist')
    parser.add_argument('--as-of', required=True, type=date.fromisoformat)
    args = parser.parse_args()
    try:
        with args.csv.open(encoding='utf-8', newline='') as stream:
            report = summarize(read_rows(stream), as_of=args.as_of)
    except (ValueError, OSError) as error:
        parser.exit(1, f'Pilot report unavailable: {error}\n')
    print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == '__main__':
    main()
