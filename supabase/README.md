# HeartSync backend (Supabase)

Sprint 1 foundation. **No live project exists yet and no keys are committed.**
The app stays fully local-first until Amartya creates a project and supplies
the URL + anon (publishable) key through build settings / Info.plist.

## Amartya's setup steps
1. Create a Supabase project (region close to users, e.g. Canada Central).
2. Apply migrations in order: `supabase db push` (CLI) or paste each file in
   `migrations/` into the SQL editor in filename order.
3. Auth settings: enable Sign in with Apple (needs Apple Developer App ID
   with Sign in with Apple capability + Services ID/key), keep email auth
   off unless wanted, turn on CAPTCHA and tighten auth rate limits.
4. Copy the project URL and anon/publishable key into the app's
   `SUPABASE_URL` / `SUPABASE_ANON_KEY` build settings (see
   `HeartSync/Backend/SupabaseConfig.swift`). The anon key is safe to ship
   **only because RLS is on for every table**; never ship the service-role key.
5. Later sprints: APNs key for push, Edge Function holding the OpenAI key
   for opt-in AI features (never in the app binary).

## Design rules
- One active couple per person (v1); one premium membership covers both.
- Invite codes: 8 unambiguous characters, shown once, stored sha256-hashed,
  7-day expiry, single use, redemption rate-limited per account.
- Private check-ins/notes are author-only even inside a couple.
- AI consent defaults to off (no row = no consent), per person per feature.
- Subscriptions are written server-side after StoreKit verification only.
