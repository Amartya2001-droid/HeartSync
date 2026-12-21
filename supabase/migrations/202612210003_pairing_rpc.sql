-- Couple creation + invite-code pairing.
-- Codes: 8 chars from an unambiguous alphabet, shown once to the creator,
-- stored only as sha256(normalized code). 7-day expiry, single use.
-- Redemption is rate limited: max 10 failed attempts per user per hour.
-- NOTE: also enable Supabase Auth rate limits + CAPTCHA in the dashboard;
-- this RPC limit is per-account, not per-IP.

create or replace function public.normalize_invite_code(raw text)
returns text language sql immutable as $$
  select upper(regexp_replace(coalesce(raw, ''), '[^A-Za-z0-9]', '', 'g'));
$$;

create or replace function public.create_couple(anniversary date default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  new_couple uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if exists (select 1 from public.couple_members where user_id = auth.uid()) then
    raise exception 'already_paired';
  end if;
  insert into public.couples (created_by, anniversary_date)
  values (auth.uid(), anniversary) returning id into new_couple;
  insert into public.couple_members (couple_id, user_id, role)
  values (new_couple, auth.uid(), 'owner');
  return new_couple;
end;
$$;

create or replace function public.create_invite(target_couple uuid)
returns text language plpgsql security definer set search_path = public as $$
declare
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; -- no 0/O/1/I/L
  code text := '';
  i int;
  member_count int;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if not public.is_couple_member(target_couple) then raise exception 'not_a_member'; end if;
  select count(*) into member_count from public.couple_members where couple_id = target_couple;
  if member_count >= 2 then raise exception 'couple_full'; end if;
  -- Invalidate earlier unredeemed invites for this couple.
  delete from public.invites
   where couple_id = target_couple and redeemed_at is null;
  for i in 1..8 loop
    code := code || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
  end loop;
  insert into public.invites (couple_id, created_by, code_hash, expires_at)
  values (target_couple, auth.uid(),
          encode(sha256(convert_to(code, 'UTF8')), 'hex'),
          now() + interval '7 days');
  return substr(code, 1, 4) || '-' || substr(code, 5, 4);
end;
$$;

create or replace function public.redeem_invite(raw_code text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  normalized text := public.normalize_invite_code(raw_code);
  invite_row public.invites%rowtype;
  member_count int;
  recent_failures int;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if length(normalized) <> 8 then raise exception 'invalid_code'; end if;
  if exists (select 1 from public.couple_members where user_id = auth.uid()) then
    raise exception 'already_paired';
  end if;
  select count(*) into recent_failures from public.invite_attempts
   where user_id = auth.uid() and not succeeded
     and attempted_at > now() - interval '1 hour';
  if recent_failures >= 10 then raise exception 'rate_limited'; end if;

  select * into invite_row from public.invites
   where code_hash = encode(sha256(convert_to(normalized, 'UTF8')), 'hex')
   for update;
  if not found or invite_row.redeemed_at is not null or invite_row.expires_at <= now() then
    insert into public.invite_attempts (user_id, succeeded) values (auth.uid(), false);
    raise exception 'invalid_code';
  end if;
  if invite_row.created_by = auth.uid() then
    insert into public.invite_attempts (user_id, succeeded) values (auth.uid(), false);
    raise exception 'own_invite';
  end if;
  select count(*) into member_count from public.couple_members
   where couple_id = invite_row.couple_id;
  if member_count >= 2 then raise exception 'couple_full'; end if;

  insert into public.couple_members (couple_id, user_id, role)
  values (invite_row.couple_id, auth.uid(), 'partner');
  update public.invites
     set redeemed_by = auth.uid(), redeemed_at = now()
   where id = invite_row.id;
  insert into public.invite_attempts (user_id, succeeded) values (auth.uid(), true);
  return invite_row.couple_id;
end;
$$;

create or replace function public.leave_couple()
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  delete from public.couple_members where user_id = auth.uid();
end;
$$;

revoke all on function public.create_couple(date) from public, anon;
revoke all on function public.create_invite(uuid) from public, anon;
revoke all on function public.redeem_invite(text) from public, anon;
revoke all on function public.leave_couple() from public, anon;
revoke all on function public.normalize_invite_code(text) from public, anon;
grant execute on function public.create_couple(date) to authenticated;
grant execute on function public.create_invite(uuid) to authenticated;
grant execute on function public.redeem_invite(text) to authenticated;
grant execute on function public.leave_couple() to authenticated;
