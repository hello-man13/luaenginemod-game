-- Lua3D Engine: website accounts - profiles, rename, password, delete, friends
-- and chat. Run AFTER supabase_accounts.sql and supabase_bans.sql.
-- Paste ALL of this into Supabase: SQL Editor -> New query -> Run.
--
-- Everything goes through the functions below (security definer), so a player
-- can only ever read or change what belongs to them or to a chat they are in.
-- Tables have row level security on and no direct access.

-- ---------------------------------------------------------------- profiles
-- The picture is a small copy (at most about 60 KB) made on the player's own
-- computer, after the AI check there. No picture storage bucket is used.
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  avatar text check (avatar is null or (char_length(avatar) <= 80000 and avatar like 'data:image/%')),
  frame text not null default 'none' check (frame in ('none','orange','snow','lava','night','gold')),
  updated_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
revoke all on table public.profiles from anon, authenticated;

-- the username of an account (from its made-up email), lower case
create or replace function public.lem_name(account uuid)
returns text language sql stable security definer set search_path = public as $$
  select lower(split_part(email, '@', 1)) from auth.users where id = account;
$$;
revoke all on function public.lem_name(uuid) from public;

-- My profile: username, picture, frame.
create or replace function public.my_profile()
returns table (username text, avatar text, frame text)
language sql security definer set search_path = public as $$
  select upper(lem_name(auth.uid())), p.avatar, coalesce(p.frame, 'none')
  from (select auth.uid() as id) me left join profiles p on p.id = me.id
  where auth.uid() is not null;
$$;

-- Change my picture (null = no picture) and frame.
create or replace function public.set_my_profile(p_avatar text, p_frame text)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return false; end if;
  insert into profiles (id, avatar, frame, updated_at)
  values (auth.uid(), p_avatar, coalesce(p_frame, 'none'), now())
  on conflict (id) do update set avatar = excluded.avatar, frame = excluded.frame, updated_at = now();
  return true;
end $$;

-- ---------------------------------------------------------------- rename
-- The username is the part before "@" of the account's made-up email, so a
-- rename changes that email. Removed (banned) accounts can't rename, and no one
-- can take a banned or used name. Returns '' when done, or what went wrong.
create or replace function public.rename_me(p_new text)
returns text language plpgsql security definer set search_path = public, auth as $$
declare
  me uuid := auth.uid();
  new_name text := lower(coalesce(p_new, ''));
  new_email text;
begin
  if me is null then return 'not signed in'; end if;
  if new_name !~ '^[a-z0-9_]{3,16}$' then return 'username: 3 to 16 letters, numbers or _'; end if;
  if exists (select 1 from public.banned_accounts b where b.username = public.lem_name(me)) then
    return 'this account was removed';
  end if;
  if exists (select 1 from public.banned_accounts b where b.username = new_name) then
    return 'that username is taken';
  end if;
  new_email := new_name || '@players.lua3d.example';
  if exists (select 1 from auth.users u where lower(u.email) = new_email and u.id <> me) then
    return 'that username is taken';
  end if;
  update auth.users set email = new_email,
    raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb)
      || jsonb_build_object('username', new_name, 'display_name', new_name),
    updated_at = now()
  where id = me;
  update auth.identities set identity_data = jsonb_set(identity_data, '{email}', to_jsonb(new_email)),
    updated_at = now()
  where user_id = me and provider = 'email';
  return '';
end $$;

-- ---------------------------------------------------------------- delete
-- The website asks "Are you sure?" and checks the password (by signing in
-- again) first. Deleting the account removes its profile, friends, chats it
-- made alone, messages and server (on delete cascade).
create or replace function public.delete_my_account()
returns boolean language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then return false; end if;
  delete from auth.users where id = auth.uid();
  return true;
end $$;

-- ---------------------------------------------------------------- friends
-- One row per pair, smaller id first. status: 'pending' (asked_by waits for
-- the other one) or 'friends'.
create table if not exists public.friendships (
  a uuid not null references auth.users(id) on delete cascade,
  b uuid not null references auth.users(id) on delete cascade,
  asked_by uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','friends')),
  created_at timestamptz not null default now(),
  primary key (a, b),
  check (a < b)
);
alter table public.friendships enable row level security;
revoke all on table public.friendships from anon, authenticated;

create or replace function public.are_friends(x uuid, y uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from friendships
    where a = least(x, y) and b = greatest(x, y) and status = 'friends');
$$;
revoke all on function public.are_friends(uuid, uuid) from public;

-- Ask someone to be friends (or accept, if they already asked me).
create or replace function public.add_friend(p_username text)
returns text language plpgsql security definer set search_path = public, auth as $$
declare
  me uuid := auth.uid();
  them uuid;
  fr friendships%rowtype;
begin
  if me is null then return 'not signed in'; end if;
  select id into them from auth.users
  where lower(email) = lower(coalesce(p_username, '')) || '@players.lua3d.example';
  if them is null then return 'no player with that username'; end if;
  if them = me then return 'that is you'; end if;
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

-- Accept or say no to a friend request, or remove a friend.
create or replace function public.answer_friend(p_other uuid, p_accept boolean)
returns boolean language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then return false; end if;
  if p_accept then
    update friendships set status = 'friends'
    where a = least(me, p_other) and b = greatest(me, p_other) and asked_by <> me and status = 'pending';
  else
    delete from friendships where a = least(me, p_other) and b = greatest(me, p_other);
  end if;
  return found;
end $$;

-- My friends and requests, with their pictures.
create or replace function public.list_friends()
returns table (id uuid, username text, avatar text, frame text, status text)
language sql security definer set search_path = public as $$
  select other, upper(lem_name(other)), p.avatar, coalesce(p.frame, 'none'),
    case when f.status = 'friends' then 'friends'
         when f.asked_by = auth.uid() then 'sent' else 'incoming' end
  from (select f.*, case when f.a = auth.uid() then f.b else f.a end as other
        from friendships f where auth.uid() in (f.a, f.b)) f
  left join profiles p on p.id = f.other
  order by 5 desc, 2;
$$;

-- ---------------------------------------------------------------- chat
-- A chat is private (two friends) or a team (a name and up to 20 friends).
create table if not exists public.chats (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('private','team')),
  name text check (name is null or char_length(name) between 1 and 30),
  private_key text unique, -- 'smallid:bigid' for a private chat, so there is only one per pair
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create table if not exists public.chat_members (
  chat bigint not null references public.chats(id) on delete cascade,
  member uuid not null references auth.users(id) on delete cascade,
  primary key (chat, member)
);
create table if not exists public.messages (
  id bigint generated always as identity primary key,
  chat bigint not null references public.chats(id) on delete cascade,
  sender uuid references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  sent_at timestamptz not null default now()
);
create index if not exists messages_chat_id on public.messages (chat, id);
alter table public.chats enable row level security;
alter table public.chat_members enable row level security;
alter table public.messages enable row level security;
revoke all on table public.chats, public.chat_members, public.messages from anon, authenticated;

create or replace function public.in_chat(p_chat bigint)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from chat_members where chat = p_chat and member = auth.uid());
$$;
revoke all on function public.in_chat(bigint) from public;

-- Open (or make) the private chat with a friend. Returns the chat id, or 0.
create or replace function public.open_private_chat(p_friend uuid)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  k text;
  c bigint;
begin
  if me is null or not are_friends(me, p_friend) then return 0; end if;
  k := least(me, p_friend)::text || ':' || greatest(me, p_friend)::text;
  select id into c from chats where private_key = k;
  if c is null then
    insert into chats (kind, private_key, created_by) values ('private', k, me) returning id into c;
    insert into chat_members values (c, me), (c, p_friend);
  end if;
  return c;
end $$;

-- Make a team chat with some of my friends. Returns the chat id, or 0.
create or replace function public.create_team(p_name text, p_friends uuid[])
returns bigint language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  c bigint;
  f uuid;
begin
  if me is null or char_length(coalesce(trim(p_name), '')) not between 1 and 30 then return 0; end if;
  if coalesce(array_length(p_friends, 1), 0) not between 1 and 20 then return 0; end if;
  insert into chats (kind, name, created_by) values ('team', trim(p_name), me) returning id into c;
  insert into chat_members values (c, me);
  foreach f in array p_friends loop
    if are_friends(me, f) then insert into chat_members values (c, f) on conflict do nothing; end if;
  end loop;
  return c;
end $$;

-- Leave a team chat (the chat goes away when nobody is left).
create or replace function public.leave_chat(p_chat bigint)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  delete from chat_members where chat = p_chat and member = auth.uid()
    and exists (select 1 from chats where id = p_chat and kind = 'team');
  delete from chats where id = p_chat and not exists (select 1 from chat_members where chat = p_chat);
  return true;
end $$;

-- My chats: newest message first. For a private chat, the name and picture are the friend's.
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
  left join lateral (select body, sent_at, id from messages where chat = c.id order by id desc limit 1) l on true
  order by coalesce(l.sent_at, c.created_at) desc;
$$;

-- Messages in a chat after a message id (0 = the last 100).
create or replace function public.chat_messages(p_chat bigint, p_after bigint)
returns table (id bigint, sender text, mine boolean, body text, sent_at timestamptz)
language sql security definer set search_path = public as $$
  select * from (
    select m.id, upper(lem_name(m.sender)), m.sender = auth.uid(), m.body, m.sent_at
    from messages m
    where in_chat(p_chat) and m.chat = p_chat and m.id > coalesce(p_after, 0)
    order by m.id desc limit 100
  ) x order by id;
$$;

-- Send a message. Removed (banned) accounts can't send.
create or replace function public.send_message(p_chat bigint, p_body text)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  n bigint;
  b text := trim(coalesce(p_body, ''));
begin
  if auth.uid() is null or not in_chat(p_chat) then return 0; end if;
  if char_length(b) not between 1 and 500 then return 0; end if;
  if exists (select 1 from banned_accounts where username = lem_name(auth.uid())) then return 0; end if;
  insert into messages (chat, sender, body) values (p_chat, auth.uid(), b) returning id into n;
  return n;
end $$;

-- ---------------------------------------------------------------- access
revoke all on function public.my_profile() from public;
revoke all on function public.set_my_profile(text, text) from public;
revoke all on function public.rename_me(text) from public;
revoke all on function public.delete_my_account() from public;
revoke all on function public.add_friend(text) from public;
revoke all on function public.answer_friend(uuid, boolean) from public;
revoke all on function public.list_friends() from public;
revoke all on function public.open_private_chat(uuid) from public;
revoke all on function public.create_team(text, uuid[]) from public;
revoke all on function public.leave_chat(bigint) from public;
revoke all on function public.list_chats() from public;
revoke all on function public.chat_messages(bigint, bigint) from public;
revoke all on function public.send_message(bigint, text) from public;
grant execute on function public.my_profile() to authenticated;
grant execute on function public.set_my_profile(text, text) to authenticated;
grant execute on function public.rename_me(text) to authenticated;
grant execute on function public.delete_my_account() to authenticated;
grant execute on function public.add_friend(text) to authenticated;
grant execute on function public.answer_friend(uuid, boolean) to authenticated;
grant execute on function public.list_friends() to authenticated;
grant execute on function public.open_private_chat(uuid) to authenticated;
grant execute on function public.create_team(text, uuid[]) to authenticated;
grant execute on function public.leave_chat(bigint) to authenticated;
grant execute on function public.list_chats() to authenticated;
grant execute on function public.chat_messages(bigint, bigint) to authenticated;
grant execute on function public.send_message(bigint, text) to authenticated;
