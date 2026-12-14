-- Lua3D Engine: player stats and the profile page.
-- Run AFTER supabase_profiles_chat.sql, supabase_bans.sql and
-- supabase_report_block.sql.
-- Paste ALL of this into Supabase: SQL Editor -> New query -> Run.
--
-- The game adds kills, deaths and play time to the signed-in account every
-- couple of minutes. The website shows them on a player's profile card.
-- Amounts are capped by how much time really passed since the last save, so a
-- changed game can't add a million kills at once.

create table if not exists public.player_stats (
  id uuid primary key references auth.users(id) on delete cascade,
  kills integer not null default 0,
  deaths integer not null default 0,
  play_seconds bigint not null default 0,
  updated_at timestamptz not null default now()
);
alter table public.player_stats enable row level security;
revoke all on table public.player_stats from anon, authenticated;

-- The game: add to my stats. Returns true when saved.
create or replace function public.add_my_stats(p_kills integer, p_deaths integer, p_seconds integer)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  last timestamptz;
  passed integer;
  secs integer;
begin
  if me is null then return false; end if;
  select updated_at into last from player_stats where id = me;
  if last is null then
    passed := 900;
  else
    passed := least(900, greatest(0, extract(epoch from now() - last)::integer) + 30);
  end if;
  secs := least(greatest(coalesce(p_seconds, 0), 0), passed);
  insert into player_stats as s (id, kills, deaths, play_seconds, updated_at)
  values (me,
          least(greatest(coalesce(p_kills, 0), 0), passed),
          least(greatest(coalesce(p_deaths, 0), 0), passed / 5 + 3),
          secs, now())
  on conflict (id) do update set
    kills = s.kills + excluded.kills,
    deaths = s.deaths + excluded.deaths,
    play_seconds = s.play_seconds + excluded.play_seconds,
    updated_at = now();
  return true;
end $$;

-- The website: one player's profile card. Nothing for banned players, or when
-- one of us blocked the other.
create or replace function public.player_profile(p_username text)
returns table (username text, avatar text, frame text, joined date,
               kills integer, deaths integer, play_minutes integer,
               friends integer, is_me boolean, is_friend boolean)
language sql stable security definer set search_path = public, auth as $$
  select upper(lem_name(u.id)), p.avatar, coalesce(p.frame, 'none'),
         u.created_at::date,
         coalesce(s.kills, 0), coalesce(s.deaths, 0),
         (coalesce(s.play_seconds, 0) / 60)::integer,
         (select count(*)::integer from friendships f
            where u.id in (f.a, f.b) and f.status = 'friends'),
         u.id = auth.uid(),
         are_friends(u.id, auth.uid())
  from auth.users u
  left join profiles p on p.id = u.id
  left join player_stats s on s.id = u.id
  where auth.uid() is not null
    and u.id = account_by_name(p_username)
    and not is_blocked(u.id, auth.uid())
    and not exists (select 1 from banned_accounts b where b.username = lem_name(u.id));
$$;

revoke all on function public.add_my_stats(integer, integer, integer) from public;
revoke all on function public.player_profile(text) from public;
grant execute on function public.add_my_stats(integer, integer, integer) to authenticated;
grant execute on function public.player_profile(text) to authenticated;
