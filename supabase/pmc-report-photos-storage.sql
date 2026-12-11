-- PMC report photo storage
-- Run once in Supabase Dashboard > SQL Editor.
-- Creates a private bucket and restricts every object to the signed-in PMC user.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'pmc-report-photos',
  'pmc-report-photos',
  false,
  10485760,
  array['image/jpeg']
)
on conflict (id) do update
set public = false,
    file_size_limit = 10485760,
    allowed_mime_types = array['image/jpeg'];

drop policy if exists "PMC users can read their report photos" on storage.objects;
create policy "PMC users can read their report photos"
on storage.objects for select
to authenticated
using (
  bucket_id = 'pmc-report-photos'
  and (storage.foldername(name))[1] = (select auth.uid()::text)
  and (select auth.jwt() -> 'app_metadata' ->> 'pmc_access') = 'true'
);

drop policy if exists "PMC users can upload their report photos" on storage.objects;
create policy "PMC users can upload their report photos"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'pmc-report-photos'
  and (storage.foldername(name))[1] = (select auth.uid()::text)
  and (select auth.jwt() -> 'app_metadata' ->> 'pmc_access') = 'true'
);

drop policy if exists "PMC users can update their report photos" on storage.objects;
create policy "PMC users can update their report photos"
on storage.objects for update
to authenticated
using (
  bucket_id = 'pmc-report-photos'
  and (storage.foldername(name))[1] = (select auth.uid()::text)
  and (select auth.jwt() -> 'app_metadata' ->> 'pmc_access') = 'true'
)
with check (
  bucket_id = 'pmc-report-photos'
  and (storage.foldername(name))[1] = (select auth.uid()::text)
  and (select auth.jwt() -> 'app_metadata' ->> 'pmc_access') = 'true'
);

drop policy if exists "PMC users can delete their report photos" on storage.objects;
create policy "PMC users can delete their report photos"
on storage.objects for delete
to authenticated
using (
  bucket_id = 'pmc-report-photos'
  and (storage.foldername(name))[1] = (select auth.uid()::text)
  and (select auth.jwt() -> 'app_metadata' ->> 'pmc_access') = 'true'
);
