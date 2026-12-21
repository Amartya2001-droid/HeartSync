# HeartSync expansion roadmap (approved Dec 21, 2026)

Goal: from shared-device local journal to a connected couples platform.
Local-first stays the default; accounts/pairing are optional.

## Sprint 1 — Backend & authentication (this PR)
Supabase schema + RLS + invite pairing RPCs, Sign in with Apple code path,
profile onboarding, pairing UI, sync outbox (last-write-wins), local-data
migration mapping, AI consent default-off, privacy manifest update.
**Blocked on Amartya:** create Supabase project, apply migrations, enable
Sign in with Apple (App ID capability), supply URL + anon key via build
settings. Nothing is live and nothing was submitted/published.

## Sprint 2 — Pairing & real-time sync
Realtime subscriptions, partner presence, check-in/answer sync end-to-end,
conflict surfacing, account deletion + data export.
## Sprint 3 — AI relationship engine (opt-in only)
Edge Function holding the OpenAI key; insights, conversation starters,
weekly reports, conflict assistant, date ideas. Explicit per-feature
consent before any relationship data leaves the device.
## Sprint 4 — UI/UX redesign
Pastel couple home (daily question, Connect & Play, Memories/Notes/
Statistics), mood-scale check-in, insights cards, memories timeline,
animations, haptics, dark mode, typography, loading states, accessibility.
## Sprint 5 — Memories, goals, notifications
Photo memories, shared goals, milestones/anniversaries, APNs push +
check-in reminders, home-screen widgets.
## Sprint 6 — Subscription infrastructure
StoreKit 2 monthly $6.99 / annual $39.99 / lifetime $99.99 CAD (proposed),
one membership covers both partners, server-side entitlement verification,
lifetime AI allowance cap.
## Sprint 7 — Security, privacy, data protection
RLS audit with two real accounts, pen-test pairing codes, retention/deletion
policy, privacy policy + App Store answers.
## Sprint 8 — Testing & optimization
Two-device E2E, offline/online transitions, performance, TestFlight.
