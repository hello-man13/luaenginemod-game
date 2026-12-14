-- Lua3D Engine: owner can read every report decision and fix wrong ones.
-- Run AFTER supabase_strikes.sql.
-- Paste ALL of this into Supabase: SQL Editor -> New query -> Run.
--
-- * A report the AI (or the owner) decided was fine is a "false report". Nothing
--   happens to the player who sent it; it is only marked for the owner to read.
-- * mod_history: the last decisions, newest first, with how many false reports
--   each reporter has sent in the last 30 days.
-- * mod_change: the owner changes a decision. Undoing a warning removes it (and
--   lifts the ban if they drop below 4 warnings); turning a false report into a
--   real one gives the warning.

create or replace function public.mod_history(p_filter text)
returns table (id bigint, reason text, reported text, reported_by text, message_body text,
  avatar text, verdict text, ai_note text, decided_at timestamptz, reporter_false integer,
  reported_warnings integer, reported_banned boolean)
language sql security definer set search_path = public as $$
  select r.id, r.reason, upper(r.reported_name), upper(coalesce(lem_name(r.reporter), 'deleted player')),
    r.message_body, r.avatar, r.verdict, r.ai_note, r.decided_at,
    (select count(*)::int from reports f where f.reporter = r.reporter and f.verdict = 'ok'
       and f.decided_at > now() - interval '30 days'),
    (select count(*)::int from strikes s where s.account = r.reported),
    exists (select 1 from banned_accounts b where b.username = r.reported_name)
  from reports r
  where is_moderator() and r.handled and r.verdict is not null
    and (coalesce(p_filter, 'all') = 'all'
      or (p_filter = 'warnings' and r.verdict = 'breaks')
      or (p_filter = 'false' and r.verdict = 'ok'))
  order by r.decided_at desc nulls last, r.id desc
  limit 100;
$$;

-- Returns 'warning removed', 'warning removed, ban lifted', a mod_decide answer
-- ('warning 2', 'banned', ...), 'no change', 'not decided yet' or 'not allowed'.
create or replace function public.mod_change(p_report bigint, p_breaks boolean, p_note text)
returns text language plpgsql security definer set search_path = public as $$
declare
  r reports%rowtype;
  n integer;
  lifted boolean := false;
begin
  if not is_moderator() then return 'not allowed'; end if;
  select * into r from reports where id = p_report for update;
  if not found or not r.handled or r.verdict is null then return 'not decided yet'; end if;
  if (p_breaks and r.verdict = 'breaks') or (not p_breaks and r.verdict = 'ok') then return 'no change'; end if;

  if not p_breaks then
    -- undo the warning this report gave
    -- (the reports decided together with this one: same message, or same player and reason)
    delete from strikes s where s.account = r.reported
      and (s.report_id in (select id from reports where (id = r.id or (r.message_id is not null and message_id = r.message_id)
      or (r.message_id is null and message_id is null and reported = r.reported and reason = r.reason and decided_at = r.decided_at)))
        or (r.message_id is not null and s.message_id = r.message_id));
    update reports set verdict = 'ok', ai_note = left('owner changed: ' || coalesce(p_note, ''), 300), decided_at = now()
    where (id = r.id or (r.message_id is not null and message_id = r.message_id)
      or (r.message_id is null and message_id is null and reported = r.reported and reason = r.reason and decided_at = r.decided_at));
    select count(*) into n from strikes where account = r.reported;
    if n < 4 then
      delete from banned_accounts b where b.username = r.reported_name
        and b.reason like 'banned forever - broke the rules%';
      lifted := found;
    end if;
    return case when lifted then 'warning removed, ban lifted' else 'warning removed' end;
  end if;

  -- a false report that was real after all: decide it again as breaking the rules
  update reports set handled = false, verdict = null
  where (id = r.id or (r.message_id is not null and message_id = r.message_id)
      or (r.message_id is null and message_id is null and reported = r.reported and reason = r.reason and decided_at = r.decided_at));
  return mod_decide(r.id, true, 'owner changed: ' || coalesce(p_note, ''));
end $$;

revoke all on function public.mod_history(text) from public;
revoke all on function public.mod_change(bigint, boolean, text) from public;
grant execute on function public.mod_history(text) to authenticated;
grant execute on function public.mod_change(bigint, boolean, text) to authenticated;
