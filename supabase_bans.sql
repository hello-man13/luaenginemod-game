-- Lua3D Engine: removing accounts (run AFTER supabase_accounts.sql).
-- Paste ALL of this into Supabase: SQL Editor -> New query -> Run.
-- (Then run supabase_same_network.sql, which replaces announce_my_server and
-- list_servers with versions that also help players on the same network.)
--
-- To remove a player: Supabase -> Table Editor -> banned_accounts -> Insert row
--   username = their username in lowercase (for example: ryu)
--   reason   = what they did (for example: breaking the rules, inappropriate chat)
-- They get signed out and see "ACCOUNT REMOVED" with the reason, can't sign in
-- to multiplayer or host, and their server disappears from the list.
-- To give the account back: delete that row.

create table if not exists public.banned_accounts (
  username text primary key,
  reason text not null default 'breaking the rules',
  banned_at timestamptz not null default now()
);

alter table public.banned_accounts enable row level security;
revoke all on table public.banned_accounts from anon, authenticated;

-- Signed-in player: "was my account removed?" -> the reason, or null.
create or replace function public.my_account_status()
returns text
language sql security definer set search_path = public as $$
  select reason from banned_accounts
  where username = lower(split_part((select email from auth.users where id = auth.uid()), '@', 1));
$$;

-- Hosting: removed accounts can't put a server on the list.
create or replace function public.announce_my_server(
  p_port integer, p_players integer, p_max_players integer, p_portals boolean
) returns boolean
language plpgsql security definer set search_path = public as $$
declare
  account uuid := auth.uid();
  client_address text;
  host_name text; -- (not "username": banned_accounts has a column with that name)
begin
  if account is null then return false; end if;
  select upper(split_part(email, '@', 1)) into host_name from auth.users where id = account;
  if exists (select 1 from banned_accounts where banned_accounts.username = lower(host_name)) then
    delete from account_servers where owner = account;
    return false;
  end if;
  client_address := trim(split_part(coalesce(
    current_setting('request.headers', true)::json->>'x-forwarded-for', ''), ',', 1));
  if client_address = '' then return false; end if;
  insert into account_servers (owner, name, address, port, players, max_players, portals, updated_at)
  values (account, left(coalesce(host_name, 'PLAYER'), 32) || ' SERVER', client_address,
    greatest(1, least(65535, p_port)), greatest(0, p_players),
    greatest(1, least(64, p_max_players)), p_portals, now())
  on conflict (owner) do update set
    name = excluded.name, address = excluded.address, port = excluded.port,
    players = excluded.players, max_players = excluded.max_players,
    portals = excluded.portals, updated_at = now();
  return true;
end $$;

-- The list hides servers of removed accounts.
create or replace function public.list_servers()
returns table (id uuid, name text, address text, port integer,
  players integer, max_players integer, portals boolean)
language sql security definer set search_path = public as $$
  select * from (
    select s.owner as id, s.name, s.address, s.port, s.players, s.max_players, s.portals
    from account_servers s
    join auth.users u on u.id = s.owner
    where s.updated_at > now() - interval '90 seconds'
      and not exists (select 1 from banned_accounts b
        where b.username = lower(split_part(u.email, '@', 1)))
    union all
    select id, name, address, port, players, max_players, portals
    from servers where updated_at > now() - interval '90 seconds'
  ) live
  order by players desc, name
  limit 50;
$$;

revoke all on function public.my_account_status() from public;
revoke all on function public.announce_my_server(integer, integer, integer, boolean) from public;
revoke all on function public.list_servers() from public;
grant execute on function public.my_account_status() to authenticated;
grant execute on function public.announce_my_server(integer, integer, integer, boolean) to authenticated;
grant execute on function public.list_servers() to anon, authenticated;

-- Show the username in Authentication -> Users -> "Display name" for accounts
-- made before this update (new accounts get it automatically from the game).
update auth.users
set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb)
  || jsonb_build_object('display_name', split_part(email, '@', 1))
where email like '%@players.lua3d.example'
  and coalesce(raw_user_meta_data->>'display_name', '') = '';
