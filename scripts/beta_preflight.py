"""Read-only TestFlight metadata preflight; this never signs or uploads an app."""
import argparse
import json
import pathlib
import plistlib
import re
from urllib.parse import urlsplit

LIMITS = {'name': 30, 'subtitle': 30, 'promotional_text': 170, 'description': 4000, 'keywords': 100}
URL_FIELDS = ('support_url', 'privacy_policy_url')


def public_https(value):
    if not isinstance(value, str) or any(ord(char) <= 32 for char in value):
        return False
    try:
        parts = urlsplit(value)
        if parts.scheme != 'https' or parts.username or parts.password or parts.port not in (None, 443):
            return False
        hostname = parts.hostname
    except ValueError:
        return False
    if not hostname or not re.fullmatch(r'(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,63}', hostname):
        return False
    return not (
        hostname.endswith(('.invalid', '.example', '.test', '.local', '.localhost'))
        or hostname in {'example.com', 'example.net', 'example.org'}
        or hostname.endswith(('.example.com', '.example.net', '.example.org'))
    )


def metadata_blockers(copy):
    blockers = []
    for key, limit in LIMITS.items():
        value = copy.get(key)
        if not isinstance(value, str) or not value.strip() or len(value) > limit:
            blockers.append(f'{key}: provide non-empty copy within {limit} characters.')
    for key in URL_FIELDS:
        if not public_https(copy.get(key)):
            blockers.append(f'{key}: supply a real, approved public HTTPS URL (not a placeholder).')
    if copy.get('status') != 'candidate-not-submitted' or copy.get('distribution_url') is not None:
        blockers.append('Candidate metadata must not claim distribution before release.')
    return blockers


def bundle_blockers(info, *, bundle_id, version, build):
    expected = {
        'CFBundleIdentifier': bundle_id,
        'CFBundleShortVersionString': version,
        'CFBundleVersion': build,
    }
    return [f'{key}: built value does not match the intended release identity.'
            for key, expected_value in expected.items() if info.get(key) != expected_value]


def inspect_bundle(bundle, *, bundle_id, version, build):
    with (bundle / 'Info.plist').open('rb') as stream:
        info = plistlib.load(stream)
    return bundle_blockers(info, bundle_id=bundle_id, version=version, build=build)
