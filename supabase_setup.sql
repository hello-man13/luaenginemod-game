-- Lua3D Engine public server list.
-- Paste ALL of this into Supabase: SQL Editor -> New query -> Run.
--
-- Everyone can READ the list (server name, players, address to connect).
-- Only the host that created a server can UPDATE or REMOVE it: each host has a
-- secret (kept on their own computer); Supabase stores only a scrambled hash.
-- Nobody can touch the table directly with the public key: everything goes
-- through the three functions below.

create extension if not exists pgcrypto with schema extensions;

create table if not exists public.servers (
  id uuid primary key,
  owner_secret_hash text not null,
  name text not null check (char_length(name) between 1 and 32),
  address text not null,
  port integer not null default 27015,
  players integer not null default 0,
  max_players integer not null default 12,
  portals boolean not null default true,
  updated_at timestamptz not null default now()
);

alter table public.servers enable row level security;
revoke all on table public.servers from anon, authenticated;

-- Host: add or refresh my server. The address is taken from where the request
-- came from (the host's public IP), so hosts don't need to look it up.
create or replace function public.announce_server(
  p_id uuid, p_secret text, p_name text, p_port integer,
  p_players integer, p_max_players integer, p_portals boolean
) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare
  existing_hash text;
  client_address text;
begin
  if p_secret is null or char_length(p_secret) < 16 then return false; end if;
  client_address := trim(split_part(coalesce(
    current_setting('request.headers', true)::json->>'x-forwarded-for', ''), ',', 1));
  if client_address = '' then return false; end if;
  select owner_secret_hash into existing_hash from servers where id = p_id;
  if existing_hash is null then
    insert into servers (id, owner_secret_hash, name, address, port, players, max_players, portals)
    values (p_id, crypt(p_secret, gen_salt('bf')), left(p_name, 32), client_address,
      greatest(1, least(65535, p_port)), greatest(0, p_players),
      greatest(1, least(64, p_max_players)), p_portals);
    return true;
  elsif crypt(p_secret, existing_hash) = existing_hash then
    update servers set name = left(p_name, 32), address = client_address,
      port = greatest(1, least(65535, p_port)), players = greatest(0, p_players),
      max_players = greatest(1, least(64, p_max_players)), portals = p_portals,
      updated_at = now()
    where id = p_id;
    return true;
  end if;
  return false; -- not the owner
end $$;

-- Host: remove my server (only with the right secret).
create or replace function public.remove_server(p_id uuid, p_secret text)
returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare existing_hash text;
begin
  select owner_secret_hash into existing_hash from servers where id = p_id;
  if existing_hash is not null and crypt(p_secret, existing_hash) = existing_hash then
    delete from servers where id = p_id;
    return true;
  end if;
  return false;
end $$;

-- Everyone: the list of servers seen in the last 90 seconds (no secrets).
create or replace function public.list_servers()
returns table (id uuid, name text, address text, port integer,
  players integer, max_players integer, portals boolean)
language sql security definer set search_path = public as $$
  select id, name, address, port, players, max_players, portals
  from servers where updated_at > now() - interval '90 seconds'
  order by players desc, name
  limit 50;
$$;

revoke all on function public.announce_server(uuid, text, text, integer, integer, integer, boolean) from public;
revoke all on function public.remove_server(uuid, text) from public;
revoke all on function public.list_servers() from public;
grant execute on function public.announce_server(uuid, text, text, integer, integer, integer, boolean) to anon;
grant execute on function public.remove_server(uuid, text) to anon;
grant execute on function public.list_servers() to anon;
