"""Portable guards for release preparation that must stay gated.

These checks exist so a future edit cannot silently reintroduce CI test
retries, publish the privacy/support drafts, or make the TestFlight
workflow run without Amartya's explicit manual dispatch and secrets.
"""
import pathlib
import plistlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
WORKFLOWS = ROOT / '.github' / 'workflows'


def workflow(name):
    return (WORKFLOWS / name).read_text()


class ReleasePrepTests(unittest.TestCase):
    def test_ci_never_retries_tests(self):
        ci = workflow('ci.yml')
        for flag in ('-retry-tests-on-failure', '-test-iterations'):
            self.assertNotIn(flag, ci, 'Flaky tests must be root-caused, not retried')
        self.assertIn('bootstatus', ci, 'CI must wait for the simulator to finish booting')
        self.assertIn('branches: [main]', ci,
                      'Push trigger must be main-only so PR branches do not run twice')
        captures = workflow('release-captures.yml')
        self.assertIn('branches: [main]', captures,
                      'Captures push trigger must be main-only for the same reason')

    def test_pages_workflow_is_manual_and_placeholder_gated(self):
        pages = workflow('pages.yml')
        self.assertIn('workflow_dispatch', pages)
        for trigger in ('push:', 'pull_request:', 'schedule:'):
            self.assertNotIn(trigger, pages, 'Pages must never publish automatically')
        self.assertIn('[AMARTYA:', pages, 'Pages run must refuse unresolved placeholders')
        for page in ('privacy.html', 'support.html'):
            text = (ROOT / 'release' / 'site' / page).read_text()
            self.assertIn('[AMARTYA:', text,
                          'Draft placeholders stay until Amartya supplies identity/contact')

    def test_testflight_workflow_is_manual_and_secret_gated(self):
        testflight = workflow('testflight.yml')
        self.assertIn('workflow_dispatch', testflight)
        for trigger in ('push:', 'pull_request:', 'schedule:'):
            self.assertNotIn(trigger, testflight, 'TestFlight upload must be manual only')
        for secret in ('ASC_KEY_ID', 'ASC_ISSUER_ID', 'ASC_PRIVATE_KEY'):
            self.assertIn(f'secrets.{secret}', testflight)
        self.assertIn('Missing repository secret', testflight,
                      'Missing secrets must fail clearly before any archive/upload')

    def test_export_options_match_project_signing(self):
        with (ROOT / 'release' / 'ExportOptions.plist').open('rb') as stream:
            options = plistlib.load(stream)
        self.assertEqual(options['method'], 'app-store-connect')
        self.assertEqual(options['destination'], 'export')
        self.assertEqual(options['signingStyle'], 'automatic')
        project = (ROOT / 'HeartSync.xcodeproj' / 'project.pbxproj').read_text()
        self.assertIn(f"DEVELOPMENT_TEAM = {options['teamID']};", project)
        self.assertIn('CODE_SIGN_STYLE = Automatic;', project)
        self.assertNotIn('CODE_SIGN_ENTITLEMENTS', project,
                         'No entitlements file is expected until a capability needs one')


if __name__ == '__main__':
    unittest.main()
