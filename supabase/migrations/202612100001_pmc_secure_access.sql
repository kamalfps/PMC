-- PMC Report Generator: report schema, app-only RLS and access rate limiting.
-- Apply in Supabase SQL Editor before deploying the updated GitHub Pages app.

create table if not exists public.reports (
  id text primary key,
  author text,
  type text not null,
  ts bigint not null,
  p jsonb not null default '{}'::jsonb,
  d jsonb not null default '{}'::jsonb,
  ph jsonb not null default '[]'::jsonb
);

create table if not exists public.report_logs (
  id text primary key,
  ts bigint not null,
  action text not null,
  rid text,
  type text,
  repno text,
  project text,
  by_name text,
  note text,
  snap jsonb
);

alter table public.reports enable row level security;
alter table public.report_logs enable row level security;

-- Remove previous public/broad policies, including names from earlier setup attempts.
drop policy if exists "Public access to PMC reports" on public.reports;
drop policy if exists "Public access to PMC logs" on public.report_logs;
drop policy if exists "Authenticated users can manage PMC reports" on public.reports;
drop policy if exists "Authenticated users can read PMC activity logs" on public.report_logs;
drop policy if exists "Authenticated users can add PMC activity logs" on public.report_logs;
drop policy if exists "PMC app user manages reports" on public.reports;
drop policy if exists "PMC app user reads activity logs" on public.report_logs;
drop policy if exists "PMC app user writes activity logs" on public.report_logs;

-- Remove the currently deployed team-wide policies discovered in the existing database.
drop policy if exists "team delete" on public.reports;
drop policy if exists "team insert" on public.reports;
drop policy if exists "team read" on public.reports;
drop policy if exists "team update" on public.reports;
drop policy if exists "team log insert" on public.report_logs;
drop policy if exists "team log read" on public.report_logs;

-- Only the dedicated Auth user whose app_metadata contains {"pmc_access":"true"}
-- can access the report data. Do not grant this metadata to ordinary users.
create policy "PMC app user manages reports"
on public.reports for all to authenticated
using ((auth.jwt() -> 'app_metadata' ->> 'pmc_access') = 'true')
with check ((auth.jwt() -> 'app_metadata' ->> 'pmc_access') = 'true');

create policy "PMC app user reads activity logs"
on public.report_logs for select to authenticated
using ((auth.jwt() -> 'app_metadata' ->> 'pmc_access') = 'true');

create policy "PMC app user writes activity logs"
on public.report_logs for insert to authenticated
with check ((auth.jwt() -> 'app_metadata' ->> 'pmc_access') = 'true');

revoke all on public.reports from anon;
revoke all on public.report_logs from anon;
grant select, insert, update, delete on public.reports to authenticated;
grant select, insert on public.report_logs to authenticated;

-- Server-side rate limiting. This table is only accessed by service_role.
create table if not exists public.pmc_access_attempts (
  ip_hash text primary key,
  window_started_at timestamptz not null default now(),
  attempts integer not null default 0,
  blocked_until timestamptz
);
alter table public.pmc_access_attempts enable row level security;
revoke all on public.pmc_access_attempts from anon, authenticated;
grant all on public.pmc_access_attempts to service_role;

create or replace function public.pmc_check_access_rate_limit(p_ip_hash text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.pmc_access_attempts%rowtype;
begin
  insert into public.pmc_access_attempts(ip_hash, window_started_at, attempts, blocked_until)
  values (p_ip_hash, now(), 0, null)
  on conflict (ip_hash) do nothing;

  select * into v
  from public.pmc_access_attempts
  where ip_hash = p_ip_hash
  for update;

  if v.blocked_until is not null and v.blocked_until > now() then
    return false;
  end if;

  if v.window_started_at < now() - interval '15 minutes' then
    update public.pmc_access_attempts
       set window_started_at = now(), attempts = 1, blocked_until = null
     where ip_hash = p_ip_hash;
    return true;
  end if;

  if v.attempts >= 9 then
    update public.pmc_access_attempts
       set attempts = attempts + 1, blocked_until = now() + interval '30 minutes'
     where ip_hash = p_ip_hash;
    return false;
  end if;

  update public.pmc_access_attempts
     set attempts = attempts + 1
   where ip_hash = p_ip_hash;
  return true;
end;
$$;

revoke all on function public.pmc_check_access_rate_limit(text) from public, anon, authenticated;
grant execute on function public.pmc_check_access_rate_limit(text) to service_role;

notify pgrst, 'reload schema';
