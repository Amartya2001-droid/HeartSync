"""Static guards for Supabase migrations: every public table must have RLS,
invite codes must be hashed, and no real keys may be committed. This is not
a substitute for applying migrations to a real Postgres/Supabase project."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
MIGRATIONS = sorted((ROOT / 'supabase' / 'migrations').glob('*.sql'))
SQL = '\n'.join(p.read_text() for p in MIGRATIONS)


class BackendMigrationTests(unittest.TestCase):
    def test_migrations_exist_and_are_ordered(self):
        self.assertGreaterEqual(len(MIGRATIONS), 4)
        names = [p.name for p in MIGRATIONS]
        self.assertEqual(names, sorted(names))

    def test_every_public_table_has_rls(self):
        tables = re.findall(r'create table public\.(\w+)', SQL)
        self.assertGreaterEqual(len(tables), 13)
        for table in tables:
            self.assertIn(
                f'alter table public.{table} enable row level security;', SQL,
                f'{table} is missing row level security')

    def test_invite_codes_are_hashed_and_single_use(self):
        self.assertIn('code_hash', SQL)
        self.assertIn('sha256', SQL)
        self.assertIn('redeemed_at', SQL)
        self.assertIn('rate_limited', SQL)
        invites = SQL.split('create table public.invites')[1].split(');')[0]
        self.assertNotRegex(invites, r'^\s+code\s+text', 'plaintext invite code column')

    def test_no_committed_keys(self):
        for path in (ROOT / 'supabase').rglob('*'):
            if path.is_file():
                text = path.read_text(errors='ignore')
                self.assertNotRegex(text, r'eyJ[A-Za-z0-9_-]{20,}',
                                    f'possible JWT committed in {path}')
                self.assertNotIn('service_role', text.replace(
                    'never ship the service-role key', '').replace(
                    'service role', ''))


if __name__ == '__main__':
    unittest.main()
