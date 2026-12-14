-- Lua3D Engine player accounts (run AFTER supabase_setup.sql).
-- Paste ALL of this into Supabase: SQL Editor -> New query -> Run.
--
-- Players make an account (username + password) in the game. Supabase keeps
-- the passwords (scrambled). Each account can host one server, and only that
-- account can change or remove it. The username is the part before "@" of the
-- account's (made-up) email, e.g. ryu@players.lua3d.example -> RYU.

create table if not exists public.account_servers (
  owner uuid primary key references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  address text not null,
  port integer not null default 27015,
  players integer not null default 0,
  max_players integer not null default 12,
  portals boolean not null default true,
  updated_at timestamptz not null default now()
);

alter table public.account_servers enable row level security;
revoke all on table public.account_servers from anon, authenticated;

-- Host (signed in): add or refresh MY server. The address is where the
-- request came from; the name comes from my account.
create or replace function public.announce_my_server(
  p_port integer, p_players integer, p_max_players integer, p_portals boolean
) returns boolean
language plpgsql security definer set search_path = public as $$
declare
  account uuid := auth.uid();
  client_address text;
  username text;
begin
  if account is null then return false; end if;
  client_address := trim(split_part(coalesce(
    current_setting('request.headers', true)::json->>'x-forwarded-for', ''), ',', 1));
  if client_address = '' then return false; end if;
  select upper(split_part(email, '@', 1)) into username from auth.users where id = account;
  insert into account_servers (owner, name, address, port, players, max_players, portals, updated_at)
  values (account, left(coalesce(username, 'PLAYER'), 32) || ' SERVER', client_address,
    greatest(1, least(65535, p_port)), greatest(0, p_players),
    greatest(1, least(64, p_max_players)), p_portals, now())
  on conflict (owner) do update set
    name = excluded.name, address = excluded.address, port = excluded.port,
    players = excluded.players, max_players = excluded.max_players,
    portals = excluded.portals, updated_at = now();
  return true;
end $$;

-- Host (signed in): remove MY server.
create or replace function public.remove_my_server()
returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return false; end if;
  delete from account_servers where owner = auth.uid();
  return found;
end $$;

-- Everyone: servers seen in the last 90 seconds (account servers, plus any
-- from the older secret-based list).
create or replace function public.list_servers()
returns table (id uuid, name text, address text, port integer,
  players integer, max_players integer, portals boolean)
language sql security definer set search_path = public as $$
  select * from (
    select owner as id, name, address, port, players, max_players, portals
    from account_servers where updated_at > now() - interval '90 seconds'
    union all
    select id, name, address, port, players, max_players, portals
    from servers where updated_at > now() - interval '90 seconds'
  ) live
  order by players desc, name
  limit 50;
$$;

revoke all on function public.announce_my_server(integer, integer, integer, boolean) from public;
revoke all on function public.remove_my_server() from public;
revoke all on function public.list_servers() from public;
grant execute on function public.announce_my_server(integer, integer, integer, boolean) to authenticated;
grant execute on function public.remove_my_server() to authenticated;
grant execute on function public.list_servers() to anon, authenticated;
