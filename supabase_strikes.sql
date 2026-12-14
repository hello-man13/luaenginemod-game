-- Lua3D Engine: warnings and bans from reports (AI-checked).
-- Run AFTER supabase_report_block.sql.
-- Paste ALL of this into Supabase: SQL Editor -> New query -> Run.
--
-- How it works:
--  * Players report messages or players on the website (supabase_report_block.sql).
--  * The owner signs in to the website. In Settings -> "Reports (owner)", the AI
--    in the owner's own browser reads each report (the text AI for messages and
--    names, the picture AI for pictures) and decides: breaks the rules, OK, or
--    not sure (then the owner decides).
--  * Breaks the rules -> the player gets a warning (shown on the website).
--    Warnings 1, 2 and 3 are chances. Breaking the rules a 4th time bans the
--    account forever (it goes into banned_accounts, which the game also uses).
--  * Only accounts in the "moderators" table can decide, so nobody can fake
--    an AI answer to get someone banned.
--
-- To undo a ban: delete the player's row in banned_accounts (and their rows in
-- strikes if you want their warnings gone too).

-- ---------------------------------------------------------------- owner
create table if not exists public.moderators (
  username text primary key   -- lower case game username
);
alter table public.moderators enable row level security;
revoke all on table public.moderators from anon, authenticated;

create or replace function public.is_moderator()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from moderators where username = lem_name(auth.uid()));
$$;

-- ---------------------------------------------------------------- tables
alter table public.reports add column if not exists verdict text check (verdict in ('breaks','ok'));
alter table public.reports add column if not exists ai_note text;
alter table public.reports add column if not exists decided_at timestamptz;

create table if not exists public.strikes (
  id bigint generated always as identity primary key,
  account uuid not null references auth.users(id) on delete cascade,
  report_id bigint references public.reports(id) on delete set null,
  message_id bigint,
  reason text not null,
  note text,               -- what the AI found, e.g. "insult 98%"
  message_body text,
  seen boolean not null default false,
  created_at timestamptz not null default now()
);
create unique index if not exists strikes_once_per_message on public.strikes (account, message_id) where message_id is not null;
alter table public.strikes enable row level security;
revoke all on table public.strikes from anon, authenticated;

-- ---------------------------------------------------------------- owner: review
-- Open reports, oldest first, with what the AI needs.
create or replace function public.mod_pending_reports()
returns table (id bigint, reason text, reported text, reported_by text, message_body text,
  avatar text, is_message boolean, burst integer, repeats integer, strikes integer, created_at timestamptz)
language sql security definer set search_path = public as $$
  select r.id, r.reason, upper(r.reported_name), upper(coalesce(lem_name(r.reporter), 'deleted player')),
    r.message_body, r.avatar, r.message_id is not null,
    -- spam hints: messages by the same player in that chat within 30 seconds, and
    -- how many times they sent the exact same text in 10 minutes
    coalesce((select count(*)::int from messages m join messages x on x.id = r.message_id
      where m.chat = x.chat and m.sender = x.sender
        and m.sent_at between x.sent_at - interval '30 seconds' and x.sent_at + interval '30 seconds'), 0),
    coalesce((select count(*)::int from messages m join messages x on x.id = r.message_id
      where m.sender = x.sender and m.body = x.body
        and m.sent_at between x.sent_at - interval '10 minutes' and x.sent_at + interval '10 minutes'), 0),
    (select count(*)::int from strikes s where s.account = r.reported),
    r.created_at
  from reports r
  where is_moderator() and not r.handled
  order by r.created_at
  limit 50;
$$;

-- Decide a report. Returns 'ok', 'warning 1'..'warning 3', 'banned',
-- 'already decided' or 'not allowed'.
create or replace function public.mod_decide(p_report bigint, p_breaks boolean, p_note text)
returns text language plpgsql security definer set search_path = public as $$
declare
  r reports%rowtype;
  n integer;
begin
  if not is_moderator() then return 'not allowed'; end if;
  select * into r from reports where id = p_report for update;
  if not found or r.handled then return 'already decided'; end if;

  -- the same message (or, for player reports, the same player) is decided once
  update reports set handled = true, verdict = case when p_breaks then 'breaks' else 'ok' end,
    ai_note = left(p_note, 300), decided_at = now()
  where not handled and (id = r.id
    or (r.message_id is not null and message_id = r.message_id)
    or (r.message_id is null and message_id is null and reported = r.reported and reason = r.reason));

  if not p_breaks then return 'ok'; end if;
  if r.reported is null then return 'deleted player'; end if;

  insert into strikes (account, report_id, message_id, reason, note, message_body)
  values (r.reported, r.id, r.message_id, r.reason, left(p_note, 300), r.message_body)
  on conflict do nothing;
  if r.reason = 'bad picture' then
    update profiles set avatar = null, updated_at = now() where profiles.id = r.reported;
  end if;

  select count(*) into n from strikes where account = r.reported;
  if n >= 4 then
    insert into banned_accounts (username, reason)
    values (r.reported_name, 'banned forever - broke the rules ' || n || ' times (last: ' || r.reason || ')')
    on conflict (username) do update set reason = excluded.reason, banned_at = now();
    return 'banned';
  end if;
  return 'warning ' || n;
end $$;

-- ---------------------------------------------------------------- player: my warnings
create or replace function public.my_warnings()
returns table (id bigint, num integer, reason text, message_body text, seen boolean, created_at timestamptz)
language sql security definer set search_path = public as $$
  select s.id, (row_number() over (order by s.id))::int, s.reason, s.message_body, s.seen, s.created_at
  from strikes s where s.account = auth.uid() order by s.id;
$$;

create or replace function public.mark_warnings_seen()
returns boolean language sql security definer set search_path = public as $$
  update strikes set seen = true where account = auth.uid() and not seen;
  select true;
$$;

-- ---------------------------------------------------------------- access
revoke all on function public.is_moderator() from public;
revoke all on function public.mod_pending_reports() from public;
revoke all on function public.mod_decide(bigint, boolean, text) from public;
revoke all on function public.my_warnings() from public;
revoke all on function public.mark_warnings_seen() from public;
grant execute on function public.is_moderator() to authenticated;
grant execute on function public.mod_pending_reports() to authenticated;
grant execute on function public.mod_decide(bigint, boolean, text) to authenticated;
grant execute on function public.my_warnings() to authenticated;
grant execute on function public.mark_warnings_seen() to authenticated;

-- ---------------------------------------------------------------- the owner
-- (your game username, lower case)
insert into public.moderators (username) values ('back') on conflict do nothing;
