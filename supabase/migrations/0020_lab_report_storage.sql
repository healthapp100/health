-- Private storage for lab result files (PDF / photo of a report).
--
-- Objects are keyed `{patient_id}/{lab_order_id}/{filename}`. The bucket is NOT public: a result
-- is sensitive health data, so the app never stores a public URL — it stores the object path in
-- lab_results.result_file_url and mints a short-lived signed URL when a permitted user opens it.
--   write  : lab staff, admins and doctors (the roles that may create lab_results — see 0019)
--   read   : the same staff, plus the patient whose id is the first path segment
-- File type and size are constrained at the bucket so nobody can use it to host arbitrary files.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'lab-reports', 'lab-reports', false, 10485760,
  array['application/pdf', 'image/jpeg', 'image/png']
)
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

create policy "lab-reports: staff upload" on storage.objects
  for insert with check (
    bucket_id = 'lab-reports'
    and (public.is_admin() or public.current_user_role() in ('lab_staff', 'doctor'))
  );

create policy "lab-reports: staff update" on storage.objects
  for update using (
    bucket_id = 'lab-reports'
    and (public.is_admin() or public.current_user_role() in ('lab_staff', 'doctor'))
  );

create policy "lab-reports: staff delete" on storage.objects
  for delete using (
    bucket_id = 'lab-reports'
    and (public.is_admin() or public.current_user_role() in ('lab_staff', 'doctor'))
  );

create policy "lab-reports: staff read" on storage.objects
  for select using (
    bucket_id = 'lab-reports'
    and (public.is_admin() or public.current_user_role() in ('lab_staff', 'doctor'))
  );

create policy "lab-reports: patient read own" on storage.objects
  for select using (
    bucket_id = 'lab-reports' and (storage.foldername(name))[1] = auth.uid()::text
  );

-- Profile photos are public-read by design (0012); still cap what can be uploaded there.
update storage.buckets
  set file_size_limit = 5242880,
      allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp']
  where id = 'avatars';
