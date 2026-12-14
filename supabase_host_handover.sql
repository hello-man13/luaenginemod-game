-- Lua3D Engine: host hand-over (run AFTER supabase_same_network.sql).
-- Paste ALL of this into Supabase: SQL Editor -> New query -> Run.
--
-- Each game has a hidden game id. When the host leaves, another player
-- takes over and announces the SAME game id from their own computer; the
-- others find the game again by that id (the list gives the new host's
-- address, never shown in the game). Everything from
-- supabase_same_network.sql stays (home address only for the same network).
--
-- (Below: the same-network version, with the game id added.)
-- Lua3D Engine: join a friend on the SAME home network from the server list
-- (run AFTER supabase_accounts.sql and supabase_bans.sql).
-- Paste ALL of this into Supabase: SQL Editor -> New query -> Run.
--
-- The host also sends its address inside its home network (like 192.168.x.x).
-- list_servers gives that address ONLY to a player whose public IP is the
-- same as the host's (same home network, or the same computer), so they can
-- join without going out through the router and back in. Everyone else gets
-- only the public address, as before. The game never shows either address.

alter table public.account_servers add column if not exists local_address text;
alter table public.account_servers add column if not exists game_id text;

-- Hosting (old games send 4 values, new ones 5: both work)
drop function if exists public.announce_my_server(integer, integer, integer, boolean);
drop function if exists public.announce_my_server(integer, integer, integer, boolean, text);
drop function if exists public.announce_my_server(integer, integer, integer, boolean, text, text);
create function public.announce_my_server(
  p_port integer, p_players integer, p_max_players integer, p_portals boolean,
  p_local_address text default null, p_game_id text default null
) returns boolean
language plpgsql security definer set search_path = public as $$
declare
  account uuid := auth.uid();
  client_address text;
  host_name text; -- (not "username": banned_accounts has a column with that name)
  home_address text;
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
  -- only a private home-network address is kept (10.x, 172.16-31.x, 192.168.x)
  if p_local_address ~ '^(10\.\d{1,3}|172\.(1[6-9]|2\d|3[01])|192\.168)\.\d{1,3}\.\d{1,3}$' then
    home_address := p_local_address;
  end if;
  insert into account_servers (owner, name, address, local_address, game_id, port, players, max_players, portals, updated_at)
  values (account, left(coalesce(host_name, 'PLAYER'), 32) || ' SERVER', client_address, home_address,
    case when p_game_id ~ '^[A-Za-z0-9-]{8,40}$' then p_game_id end,
    greatest(1, least(65535, p_port)), greatest(0, p_players),
    greatest(1, least(64, p_max_players)), p_portals, now())
  on conflict (owner) do update set
    name = excluded.name, address = excluded.address, local_address = excluded.local_address,
    game_id = excluded.game_id,
    port = excluded.port, players = excluded.players, max_players = excluded.max_players,
    portals = excluded.portals, updated_at = now();
  return true;
end $$;

-- The list: local_address is filled in only for players on the host's network
drop function if exists public.list_servers();
create function public.list_servers()
returns table (id uuid, name text, address text, port integer,
  players integer, max_players integer, portals boolean, local_address text, game_id text)
language plpgsql security definer set search_path = public as $$
declare
  caller text := trim(split_part(coalesce(
    current_setting('request.headers', true)::json->>'x-forwarded-for', ''), ',', 1));
begin
  return query
  select * from (
    select s.owner as id, s.name, s.address, s.port, s.players, s.max_players, s.portals,
      case when caller <> '' and caller = s.address then s.local_address end as local_address,
      s.game_id
    from account_servers s
    join auth.users u on u.id = s.owner
    where s.updated_at > now() - interval '90 seconds'
      and not exists (select 1 from banned_accounts b
        where b.username = lower(split_part(u.email, '@', 1)))
    union all
    select o.id, o.name, o.address, o.port, o.players, o.max_players, o.portals, null::text, null::text
    from servers o where o.updated_at > now() - interval '90 seconds'
  ) live
  order by live.players desc, live.name
  limit 50;
end $$;

revoke all on function public.announce_my_server(integer, integer, integer, boolean, text, text) from public;
revoke all on function public.list_servers() from public;
grant execute on function public.announce_my_server(integer, integer, integer, boolean, text, text) to authenticated;
grant execute on function public.list_servers() to anon, authenticated;
