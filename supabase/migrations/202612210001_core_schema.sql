-- HeartSync Sprint 1: core schema for separate partner accounts.
-- Local-first remains the default in the app; these tables only hold data a
-- signed-in, paired couple chooses to sync. No AI processing happens here.
create extension if not exists pgcrypto;

create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 200),
  avatar_url text check (avatar_url is null or char_length(avatar_url) <= 2048),
  timezone text not null default 'UTC' check (char_length(timezone) <= 64),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.couples (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references public.profiles(id) on delete restrict,
  anniversary_date date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.couple_members (
  couple_id uuid not null references public.couples(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'partner' check (role in ('owner','partner')),
  joined_at timestamptz not null default now(),
  primary key (couple_id, user_id),
  unique (user_id)  -- v1: one active couple per person
);

create table public.invites (
  id uuid primary key default gen_random_uuid(),
  couple_id uuid not null references public.couples(id) on delete cascade,
  created_by uuid not null references public.profiles(id) on delete cascade,
  code_hash text not null unique,  -- sha256 hex of normalized code; plaintext shown once
  expires_at timestamptz not null,
  redeemed_by uuid references public.profiles(id) on delete set null,
  redeemed_at timestamptz,
  created_at timestamptz not null default now(),
  check (expires_at > created_at),
  check ((redeemed_by is null) = (redeemed_at is null))
);
create index invites_couple_idx on public.invites(couple_id);

-- Failed redemption attempts, for rate limiting in redeem_invite().
create table public.invite_attempts (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  attempted_at timestamptz not null default now(),
  succeeded boolean not null default false
);
create index invite_attempts_user_time_idx on public.invite_attempts(user_id, attempted_at desc);

create table public.check_ins (
  id uuid primary key,
  couple_id uuid not null references public.couples(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  checkin_date date not null,
  energy int not null check (energy between 1 and 5),
  connection int not null check (connection between 1 and 5),
  note text not null default '' check (char_length(note) <= 2000),
  intention text not null default '' check (char_length(intention) <= 500),
  visibility text not null default 'shared' check (visibility in ('shared','private')),
  device_id text check (device_id is null or char_length(device_id) <= 128),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (couple_id, author_id, checkin_date)
);
create index check_ins_couple_date_idx on public.check_ins(couple_id, checkin_date desc);

create table public.daily_questions (
  id uuid primary key default gen_random_uuid(),
  prompt text not null check (char_length(prompt) between 1 and 500),
  category text not null default 'connection' check (char_length(category) <= 64),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.daily_answers (
  id uuid primary key,
  couple_id uuid not null references public.couples(id) on delete cascade,
  question_id uuid not null references public.daily_questions(id) on delete restrict,
  author_id uuid not null references public.profiles(id) on delete cascade,
  answer_date date not null,
  answer text not null check (char_length(answer) between 1 and 2000),
  device_id text check (device_id is null or char_length(device_id) <= 128),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (couple_id, question_id, author_id, answer_date)
);

create table public.memories (
  id uuid primary key,
  couple_id uuid not null references public.couples(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  body text not null default '' check (char_length(body) <= 5000),
  photo_path text check (photo_path is null or char_length(photo_path) <= 1024),
  occurred_on date,
  device_id text check (device_id is null or char_length(device_id) <= 128),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index memories_couple_idx on public.memories(couple_id, occurred_on desc nulls last);

create table public.goals (
  id uuid primary key,
  couple_id uuid not null references public.couples(id) on delete cascade,
  created_by uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  detail text not null default '' check (char_length(detail) <= 2000),
  status text not null default 'active' check (status in ('active','done','archived')),
  target_date date,
  device_id text check (device_id is null or char_length(device_id) <= 128),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.milestones (
  id uuid primary key,
  couple_id uuid not null references public.couples(id) on delete cascade,
  created_by uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  detail text not null default '' check (char_length(detail) <= 2000),
  milestone_date date not null,
  repeats_yearly boolean not null default false,
  device_id text check (device_id is null or char_length(device_id) <= 128),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.notes (
  id uuid primary key,
  couple_id uuid not null references public.couples(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 5000),
  visibility text not null default 'shared' check (visibility in ('shared','private')),
  device_id text check (device_id is null or char_length(device_id) <= 128),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- One membership covers both partners: entitlement hangs off the couple.
create table public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  couple_id uuid not null references public.couples(id) on delete cascade,
  purchaser_id uuid not null references public.profiles(id) on delete restrict,
  product_id text not null check (char_length(product_id) <= 128),
  status text not null check (status in ('active','expired','revoked','grace')),
  is_lifetime boolean not null default false,
  expires_at timestamptz,
  original_transaction_id text check (original_transaction_id is null or char_length(original_transaction_id) <= 128),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (is_lifetime or expires_at is not null)
);
create index subscriptions_couple_idx on public.subscriptions(couple_id, status);

-- AI is opt-in per person per feature; default is no row = no consent.
create table public.ai_consents (
  user_id uuid not null references public.profiles(id) on delete cascade,
  couple_id uuid references public.couples(id) on delete cascade,
  feature text not null check (feature in ('insights','conversation_starters','weekly_report','conflict_assistant','date_ideas')),
  granted boolean not null default false,
  granted_at timestamptz,
  revoked_at timestamptz,
  updated_at timestamptz not null default now(),
  primary key (user_id, feature)
);

create table public.push_tokens (
  user_id uuid not null references public.profiles(id) on delete cascade,
  token text not null check (char_length(token) between 8 and 512),
  platform text not null default 'ios' check (platform in ('ios')),
  device_id text check (device_id is null or char_length(device_id) <= 128),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, token)
);

do $$
declare t text;
begin
  foreach t in array array['profiles','couples','check_ins','daily_answers','memories','goals','milestones','notes','subscriptions','ai_consents','push_tokens']
  loop
    execute format('create trigger %I_set_updated_at before update on public.%I for each row execute function public.set_updated_at()', t, t);
  end loop;
end $$;

-- Create a profile row automatically when an auth user is created.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'display_name', ''))
  on conflict (id) do nothing;
  return new;
end;
$$;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
