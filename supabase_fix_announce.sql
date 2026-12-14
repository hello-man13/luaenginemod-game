-- Lua3D Engine: fix for hosting ("column reference username is ambiguous").
-- Paste ALL of this into Supabase: SQL Editor -> New query -> Run.
-- (Same function as in supabase_bans.sql, already fixed there.)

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

revoke all on function public.announce_my_server(integer, integer, integer, boolean) from public;
grant execute on function public.announce_my_server(integer, integer, integer, boolean) to authenticated;
