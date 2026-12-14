import json
from pathlib import Path
import unittest
from beta_preflight import metadata_blockers, public_https


def candidate():
    source = Path(__file__).resolve().parents[1] / 'release/APP_STORE_COPY.json'
    return json.loads(source.read_text())


class BetaPreflightTests(unittest.TestCase):
    def test_candidate_reports_missing_destinations_without_claiming_release(self):
        blockers = metadata_blockers(candidate())
        self.assertEqual(len(blockers), 2)
        self.assertTrue(any(row.startswith('support_url:') for row in blockers))
        self.assertTrue(any(row.startswith('privacy_policy_url:') for row in blockers))

    def test_rejects_empty_metadata_and_unverified_live_claim(self):
        data = candidate()
        data.update(name='  ', subtitle='x' * 31, distribution_url='https://example.invalid/live')
        blockers = metadata_blockers(data)
        for part in ('name:', 'subtitle:', 'must not claim'):
            self.assertTrue(any(part in row for row in blockers))

    def test_rejects_placeholder_local_and_credential_bearing_destinations(self):
        for url in ('https://example.com/support', 'https://portal.invalid', 'https://staff.local/',
                    'https://127.0.0.1', 'http://heartsync.app/support', 'https://name:pw@heartsync.app/',
                    'https://heartsync.app:broken', 'https://heart sync.app/', 'https://localhost'):
            with self.subTest(url=url):
                self.assertFalse(public_https(url))
        self.assertTrue(public_https('https://support.heartsync.app/docs'))
