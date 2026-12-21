-- Row Level Security: a signed-in user sees their own data plus shared data
-- of the one couple they belong to. Private rows stay author-only even
-- inside a couple. No anon access anywhere.
alter table public.profiles enable row level security;
alter table public.couples enable row level security;
alter table public.couple_members enable row level security;
alter table public.invites enable row level security;
alter table public.invite_attempts enable row level security;
alter table public.check_ins enable row level security;
alter table public.daily_questions enable row level security;
alter table public.daily_answers enable row level security;
alter table public.memories enable row level security;
alter table public.goals enable row level security;
alter table public.milestones enable row level security;
alter table public.notes enable row level security;
alter table public.subscriptions enable row level security;
alter table public.ai_consents enable row level security;
alter table public.push_tokens enable row level security;

create or replace function public.is_couple_member(target_couple uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.couple_members
    where couple_id = target_couple and user_id = auth.uid()
  );
$$;

create or replace function public.my_couple_id()
returns uuid language sql stable security definer set search_path = public as $$
  select couple_id from public.couple_members where user_id = auth.uid() limit 1;
$$;

create or replace function public.is_partner(target_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1
    from public.couple_members mine
    join public.couple_members theirs on theirs.couple_id = mine.couple_id
    where mine.user_id = auth.uid() and theirs.user_id = target_user
  );
$$;

revoke all on function public.is_couple_member(uuid) from public, anon;
revoke all on function public.my_couple_id() from public, anon;
revoke all on function public.is_partner(uuid) from public, anon;
grant execute on function public.is_couple_member(uuid) to authenticated;
grant execute on function public.my_couple_id() to authenticated;
grant execute on function public.is_partner(uuid) to authenticated;

-- Profiles: self + partner readable; only self writable.
create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_partner(id));
create policy profiles_insert on public.profiles for insert to authenticated
  with check (id = auth.uid());
create policy profiles_update on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- Couples: members read; creator inserts (membership added by RPC/trigger path).
create policy couples_select on public.couples for select to authenticated
  using (public.is_couple_member(id) or created_by = auth.uid());
create policy couples_insert on public.couples for insert to authenticated
  with check (created_by = auth.uid());
create policy couples_update on public.couples for update to authenticated
  using (public.is_couple_member(id)) with check (public.is_couple_member(id));

-- Membership rows: members of that couple can see both rows; writes only via
-- security-definer RPCs (create_couple / redeem_invite), never directly.
create policy couple_members_select on public.couple_members for select to authenticated
  using (public.is_couple_member(couple_id));

-- Invites/attempts: no direct client access; RPCs only.
-- (RLS enabled with no policies = deny all for authenticated/anon.)

-- Shared couple content. Author writes own rows; partner reads shared rows.
create policy check_ins_select on public.check_ins for select to authenticated
  using (public.is_couple_member(couple_id) and (visibility = 'shared' or author_id = auth.uid()));
create policy check_ins_insert on public.check_ins for insert to authenticated
  with check (author_id = auth.uid() and public.is_couple_member(couple_id));
create policy check_ins_update on public.check_ins for update to authenticated
  using (author_id = auth.uid()) with check (author_id = auth.uid() and public.is_couple_member(couple_id));
create policy check_ins_delete on public.check_ins for delete to authenticated
  using (author_id = auth.uid());

create policy daily_questions_select on public.daily_questions for select to authenticated
  using (is_active);

create policy daily_answers_select on public.daily_answers for select to authenticated
  using (public.is_couple_member(couple_id));
create policy daily_answers_insert on public.daily_answers for insert to authenticated
  with check (author_id = auth.uid() and public.is_couple_member(couple_id));
create policy daily_answers_update on public.daily_answers for update to authenticated
  using (author_id = auth.uid()) with check (author_id = auth.uid() and public.is_couple_member(couple_id));
create policy daily_answers_delete on public.daily_answers for delete to authenticated
  using (author_id = auth.uid());

create policy memories_select on public.memories for select to authenticated
  using (public.is_couple_member(couple_id));
create policy memories_insert on public.memories for insert to authenticated
  with check (author_id = auth.uid() and public.is_couple_member(couple_id));
create policy memories_update on public.memories for update to authenticated
  using (author_id = auth.uid()) with check (author_id = auth.uid() and public.is_couple_member(couple_id));
create policy memories_delete on public.memories for delete to authenticated
  using (author_id = auth.uid());

-- Goals/milestones are jointly owned: either member may edit.
create policy goals_select on public.goals for select to authenticated
  using (public.is_couple_member(couple_id));
create policy goals_insert on public.goals for insert to authenticated
  with check (created_by = auth.uid() and public.is_couple_member(couple_id));
create policy goals_update on public.goals for update to authenticated
  using (public.is_couple_member(couple_id)) with check (public.is_couple_member(couple_id));
create policy goals_delete on public.goals for delete to authenticated
  using (public.is_couple_member(couple_id));

create policy milestones_select on public.milestones for select to authenticated
  using (public.is_couple_member(couple_id));
create policy milestones_insert on public.milestones for insert to authenticated
  with check (created_by = auth.uid() and public.is_couple_member(couple_id));
create policy milestones_update on public.milestones for update to authenticated
  using (public.is_couple_member(couple_id)) with check (public.is_couple_member(couple_id));
create policy milestones_delete on public.milestones for delete to authenticated
  using (public.is_couple_member(couple_id));

create policy notes_select on public.notes for select to authenticated
  using (public.is_couple_member(couple_id) and (visibility = 'shared' or author_id = auth.uid()));
create policy notes_insert on public.notes for insert to authenticated
  with check (author_id = auth.uid() and public.is_couple_member(couple_id));
create policy notes_update on public.notes for update to authenticated
  using (author_id = auth.uid()) with check (author_id = auth.uid() and public.is_couple_member(couple_id));
create policy notes_delete on public.notes for delete to authenticated
  using (author_id = auth.uid());

-- Subscriptions: both partners read the couple entitlement; writes happen
-- server-side after StoreKit verification (service role), not from clients.
create policy subscriptions_select on public.subscriptions for select to authenticated
  using (public.is_couple_member(couple_id));

-- AI consent is personal: only the owner reads/writes it.
create policy ai_consents_select on public.ai_consents for select to authenticated
  using (user_id = auth.uid());
create policy ai_consents_insert on public.ai_consents for insert to authenticated
  with check (user_id = auth.uid());
create policy ai_consents_update on public.ai_consents for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy ai_consents_delete on public.ai_consents for delete to authenticated
  using (user_id = auth.uid());

create policy push_tokens_select on public.push_tokens for select to authenticated
  using (user_id = auth.uid());
create policy push_tokens_insert on public.push_tokens for insert to authenticated
  with check (user_id = auth.uid());
create policy push_tokens_update on public.push_tokens for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy push_tokens_delete on public.push_tokens for delete to authenticated
  using (user_id = auth.uid());
