-- Lua3D Engine: profile pictures in the game.
-- Run AFTER supabase_profiles_chat.sql.
-- Paste ALL of this into Supabase: SQL Editor -> New query -> Run.
--
-- The game shows website profile pictures (already AI-checked when they were
-- uploaded) next to player names in the Tab scoreboard and the lobby.
-- Signed-in players can ask for up to 16 usernames at a time (a full server).
-- Banned accounts' pictures are not given out.

create or replace function public.profile_pictures(p_usernames text[])
returns table (username text, avatar text, frame text)
language sql stable security definer set search_path = public, auth as $$
  select lower(split_part(u.email, '@', 1)), p.avatar, coalesce(p.frame, 'none')
  from auth.users u
  join profiles p on p.id = u.id
  where auth.uid() is not null
    and lower(u.email) in (
      select lower(n) || '@players.lua3d.example'
      from unnest(p_usernames[1:16]) as n
      where n ~ '^[A-Za-z0-9_]{3,16}$')
    and not exists (select 1 from banned_accounts b
      where b.username = lower(split_part(u.email, '@', 1)));
$$;

revoke all on function public.profile_pictures(text[]) from public;
grant execute on function public.profile_pictures(text[]) to authenticated;
