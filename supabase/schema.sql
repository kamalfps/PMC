-- PMC Report Generator: Supabase schema
-- Run this entire file in Supabase Dashboard -> SQL Editor -> New query.
-- NOTE: The app uses a client-side convenience password (not secure authentication).
-- These anon-role policies allow anyone who can load the public GitHub Pages app
-- or inspect its JavaScript to read/write/delete report rows. Do not use for
-- confidential or personal data. For production, put database access behind a
-- server-side function and enforce real user authentication/authorization.

create table if not exists public.reports (
  id text primary key,
  author text,
  type text not null,
  ts bigint not null,
  p jsonb not null default '{}'::jsonb,
  d jsonb not null default '{}'::jsonb,
  ph jsonb not null default '[]'::jsonb
);

create index if not exists reports_ts_idx on public.reports (ts desc);
create index if not exists reports_project_idx on public.reports ((p->>'project'));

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

create index if not exists report_logs_ts_idx on public.report_logs (ts desc);
create index if not exists report_logs_rid_idx on public.report_logs (rid);

alter table public.reports enable row level security;
alter table public.report_logs enable row level security;

drop policy if exists "PMC reports access" on public.reports;
create policy "PMC reports access" on public.reports
  for all to anon, authenticated
  using (true) with check (true);

drop policy if exists "PMC report logs access" on public.report_logs;
create policy "PMC report logs access" on public.report_logs
  for all to anon, authenticated
  using (true) with check (true);

grant select, insert, update, delete on public.reports to anon, authenticated;
grant select, insert, update, delete on public.report_logs to anon, authenticated;

notify pgrst, 'reload schema';
