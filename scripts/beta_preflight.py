"""Read-only TestFlight metadata preflight; this never signs or uploads an app."""
import argparse
import json
import pathlib
import re
from urllib.parse import urlsplit

LIMITS = {'name': 30, 'subtitle': 30, 'promotional_text': 170, 'description': 4000, 'keywords': 100}
URL_FIELDS = ('support_url', 'privacy_policy_url')


def metadata_blockers(copy):
    blockers = []
    for key, limit in LIMITS.items():
        value = copy.get(key)
        if not isinstance(value, str) or not value.strip() or len(value) > limit:
            blockers.append(f'{key}: provide non-empty copy within {limit} characters.')
    for key in URL_FIELDS:
        if not copy.get(key):
            blockers.append(f'{key}: supply a real, approved public URL.')
    if copy.get('status') != 'candidate-not-submitted' or copy.get('distribution_url') is not None:
        blockers.append('Candidate metadata must not claim distribution before release.')
    return blockers
