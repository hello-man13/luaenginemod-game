-- Lua3D Engine: report and block in the website chat.
-- Run AFTER supabase_profiles_chat.sql.
-- Paste ALL of this into Supabase: SQL Editor -> New query -> Run.
--
-- Block: the blocked player stops being your friend, can't send you a friend
--   request, can't write in your private chat, and you no longer see their
--   messages in team chats. Only you can see who you blocked.
-- Report: saves a copy of the message (or the player's name and picture) for
--   you, the owner, to look at. Players never see reports.
--
-- To look at reports: Supabase -> Table Editor -> (schema public) view
--   "reports_to_review", or SQL Editor: select * from reports_to_review;
-- To remove a player after a report: add them to banned_accounts (see
--   supabase_bans.sql). Then mark the report done:
--   update reports set handled = true where id = <the report id>;

-- ---------------------------------------------------------------- tables
create table if not exists public.blocks (
  blocker uuid not null references auth.users(id) on delete cascade,
  blocked uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker, blocked),
  check (blocker <> blocked)
);
alter table public.blocks enable row level security;
revoke all on table public.blocks from anon, authenticated;

create table if not exists public.reports (
  id bigint generated always as identity primary key,
  reporter uuid references auth.users(id) on delete set null,
  reported uuid references auth.users(id) on delete set null,
  reported_name text not null,          -- kept even if the account is deleted
  reason text not null check (reason in ('bad words','bullying','spam','bad picture','other')),
  message_id bigint,                    -- null when a player (not a message) was reported
  message_body text,                    -- copy, in case the message goes away
  avatar text,                          -- copy of their picture for 'bad picture'
  created_at timestamptz not null default now(),
  handled boolean not null default false
);
create unique index if not exists reports_once_per_message on public.reports (reporter, message_id) where message_id is not null;
create index if not exists reports_open on public.reports (handled, created_at);
alter table public.reports enable row level security;
revoke all on table public.reports from anon, authenticated;

-- For the owner only (Supabase dashboard). Players can't read it.
create or replace view public.reports_to_review as
  select r.id, r.created_at, upper(r.reported_name) as reported,
    upper(coalesce(lem_name(r.reporter), 'deleted player')) as reported_by,
    r.reason, r.message_body, r.avatar is not null as has_picture,
    (select count(distinct x.reporter) from reports x where x.reported = r.reported and not x.handled) as open_reports_on_player,
    exists (select 1 from banned_accounts b where b.username = r.reported_name) as already_removed
  from reports r
  where not r.handled
  order by open_reports_on_player desc, r.created_at;
revoke all on table public.reports_to_review from anon, authenticated;

-- ---------------------------------------------------------------- helpers
create or replace function public.is_blocked(x uuid, y uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from blocks where (blocker = x and blocked = y) or (blocker = y and blocked = x));
$$;
revoke all on function public.is_blocked(uuid, uuid) from public;

create or replace function public.account_by_name(p_username text)
returns uuid language sql stable security definer set search_path = public, auth as $$
  select id from auth.users
  where lower(email) = lower(coalesce(trim(p_username), '')) || '@players.lua3d.example';
$$;
revoke all on function public.account_by_name(text) from public;

-- ---------------------------------------------------------------- block
-- Block a player by username. Returns '' or a reason it didn't work.
create or replace function public.block_player(p_username text)
returns text language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  them uuid := account_by_name(p_username);
begin
  if me is null then return 'not signed in'; end if;
  if them is null then return 'no player with that username'; end if;
  if them = me then return 'that is you'; end if;
  insert into blocks (blocker, blocked) values (me, them) on conflict do nothing;
  delete from friendships where a = least(me, them) and b = greatest(me, them);
  return '';
end $$;

create or replace function public.unblock_player(p_username text)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  delete from blocks where blocker = auth.uid() and blocked = account_by_name(p_username);
  return found;
end $$;

create or replace function public.list_blocked()
returns table (username text)
language sql security definer set search_path = public as $$
  select upper(lem_name(blocked)) from blocks where blocker = auth.uid() order by 1;
$$;

-- ---------------------------------------------------------------- report
-- Report a message in a chat I'm in. Returns '' or a reason it didn't work.
create or replace function public.report_message(p_message bigint, p_reason text)
returns text language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  m messages%rowtype;
begin
  if me is null then return 'not signed in'; end if;
  if p_reason not in ('bad words','bullying','spam','bad picture','other') then return 'pick a reason'; end if;
  select * into m from messages where id = p_message;
  if not found or not in_chat(m.chat) then return 'message not found'; end if;
  if m.sender = me then return 'that is your own message'; end if;
  if (select count(*) from reports where reporter = me and created_at > now() - interval '1 hour') >= 20 then
    return 'too many reports - try again later';
  end if;
  insert into reports (reporter, reported, reported_name, reason, message_id, message_body)
  values (me, m.sender, coalesce(lem_name(m.sender), 'deleted player'), p_reason, m.id, m.body)
  on conflict do nothing;
  return '';
end $$;

-- Report a player (for example their picture or username).
create or replace function public.report_player(p_username text, p_reason text)
returns text language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  them uuid := account_by_name(p_username);
begin
  if me is null then return 'not signed in'; end if;
  if them is null then return 'no player with that username'; end if;
  if them = me then return 'that is you'; end if;
  if p_reason not in ('bad words','bullying','spam','bad picture','other') then return 'pick a reason'; end if;
  if (select count(*) from reports where reporter = me and created_at > now() - interval '1 hour') >= 20 then
    return 'too many reports - try again later';
  end if;
  insert into reports (reporter, reported, reported_name, reason, avatar)
  values (me, them, lem_name(them), p_reason, (select avatar from profiles where id = them));
  return '';
end $$;

-- ------------------------------------------- existing functions, now with blocks
-- (same names and answers as in supabase_profiles_chat.sql)
create or replace function public.add_friend(p_username text)
returns text language plpgsql security definer set search_path = public, auth as $$
declare
  me uuid := auth.uid();
  them uuid;
  fr friendships%rowtype;
begin
  if me is null then return 'not signed in'; end if;
  them := account_by_name(p_username);
  if them is null then return 'no player with that username'; end if;
  if them = me then return 'that is you'; end if;
  if exists (select 1 from blocks where blocker = me and blocked = them) then return 'you blocked this player - unblock them first'; end if;
  if exists (select 1 from blocks where blocker = them and blocked = me) then return 'you can''t add this player'; end if;
  select * into fr from friendships where a = least(me, them) and b = greatest(me, them);
  if found then
    if fr.status = 'friends' then return 'you are already friends'; end if;
    if fr.asked_by = me then return 'you already asked - waiting for them'; end if;
    update friendships set status = 'friends' where a = fr.a and b = fr.b;
    return 'friends';
  end if;
  insert into friendships (a, b, asked_by) values (least(me, them), greatest(me, them), me);
  return 'asked';
end $$;

-- Hides messages from players I blocked. 'sender_id' is not given out; the
-- website reports by message id.
create or replace function public.chat_messages(p_chat bigint, p_after bigint)
returns table (id bigint, sender text, mine boolean, body text, sent_at timestamptz)
language sql security definer set search_path = public as $$
  select * from (
    select m.id, upper(lem_name(m.sender)), m.sender = auth.uid(), m.body, m.sent_at
    from messages m
    where in_chat(p_chat) and m.chat = p_chat and m.id > coalesce(p_after, 0)
      and not exists (select 1 from blocks b where b.blocker = auth.uid() and b.blocked = m.sender)
    order by m.id desc limit 100
  ) x order by id;
$$;

-- Can't write in a private chat when either player blocked the other.
create or replace function public.send_message(p_chat bigint, p_body text)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  n bigint;
  b text := trim(coalesce(p_body, ''));
begin
  if auth.uid() is null or not in_chat(p_chat) then return 0; end if;
  if char_length(b) not between 1 and 500 then return 0; end if;
  if exists (select 1 from banned_accounts where username = lem_name(auth.uid())) then return 0; end if;
  if exists (select 1 from chats c join chat_members o on o.chat = c.id and o.member <> auth.uid()
             where c.id = p_chat and c.kind = 'private' and is_blocked(auth.uid(), o.member)) then
    return -1;
  end if;
  insert into messages (chat, sender, body) values (p_chat, auth.uid(), b) returning id into n;
  return n;
end $$;

-- The chat list's "last message" skips players I blocked.
create or replace function public.list_chats()
returns table (id bigint, kind text, name text, avatar text, frame text, members text, last_body text, last_at timestamptz, last_id bigint)
language sql security definer set search_path = public as $$
  select c.id, c.kind,
    case when c.kind = 'team' then c.name else upper(lem_name(o.member)) end,
    case when c.kind = 'private' then p.avatar end,
    case when c.kind = 'private' then coalesce(p.frame, 'none') else 'none' end,
    (select string_agg(upper(lem_name(m.member)), ', ' order by upper(lem_name(m.member))) from chat_members m where m.chat = c.id),
    l.body, l.sent_at, l.id
  from chats c
  join chat_members mine on mine.chat = c.id and mine.member = auth.uid()
  left join lateral (select member from chat_members m where m.chat = c.id and m.member <> auth.uid() limit 1) o on c.kind = 'private'
  left join profiles p on p.id = o.member
  left join lateral (select body, sent_at, id from messages x where x.chat = c.id
      and not exists (select 1 from blocks b where b.blocker = auth.uid() and b.blocked = x.sender)
      order by x.id desc limit 1) l on true
  order by coalesce(l.sent_at, c.created_at) desc;
$$;

-- ---------------------------------------------------------------- access
revoke all on function public.block_player(text) from public;
revoke all on function public.unblock_player(text) from public;
revoke all on function public.list_blocked() from public;
revoke all on function public.report_message(bigint, text) from public;
revoke all on function public.report_player(text, text) from public;
revoke all on function public.add_friend(text) from public;
revoke all on function public.chat_messages(bigint, bigint) from public;
revoke all on function public.send_message(bigint, text) from public;
revoke all on function public.list_chats() from public;
grant execute on function public.block_player(text) to authenticated;
grant execute on function public.unblock_player(text) to authenticated;
grant execute on function public.list_blocked() to authenticated;
grant execute on function public.report_message(bigint, text) to authenticated;
grant execute on function public.report_player(text, text) to authenticated;
grant execute on function public.add_friend(text) to authenticated;
grant execute on function public.chat_messages(bigint, bigint) to authenticated;
grant execute on function public.send_message(bigint, text) to authenticated;
grant execute on function public.list_chats() to authenticated;
