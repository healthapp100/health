-- Four patient-facing features, each behind row-level security from the first line:
--   1. medicine_dose_logs      dose-by-dose "taken / skipped" record behind Medicine Reminders
--   2. emergency_contacts      up to three people to call in an emergency
--      medical_ids             blood group, allergies, conditions, current medicines
--   3. content_bookmarks       saved articles / blog posts / topic pages
--   4. appointment_messages    text messages between a patient and their provider for one visit
-- Also replaces export_my_data() (0019) so the DPDP export includes the new tables.

-- ---------------------------------------------------------------------------------------------
-- 1. Dose logs
-- ---------------------------------------------------------------------------------------------

create table public.medicine_dose_logs (
  id uuid primary key default gen_random_uuid(),
  patient_id uuid not null references public.profiles (id) on delete cascade,
  reminder_id uuid not null references public.medicine_reminders (id) on delete cascade,
  scheduled_for timestamptz not null, -- the dose time the patient is answering for
  status text not null check (status in ('taken', 'skipped')),
  recorded_at timestamptz not null default now(),
  unique (reminder_id, scheduled_for)
);

create index medicine_dose_logs_patient_idx on public.medicine_dose_logs (patient_id, scheduled_for desc);

alter table public.medicine_dose_logs enable row level security;

create policy "dose_logs: patient manage own" on public.medicine_dose_logs
  for all
  using (patient_id = auth.uid())
  with check (
    patient_id = auth.uid()
    and exists (select 1 from public.medicine_reminders r
                where r.id = reminder_id and r.patient_id = auth.uid())
  );

create policy "dose_logs: care team read" on public.medicine_dose_logs
  for select using (public.is_admin() or public.has_care_relationship(patient_id));

-- ---------------------------------------------------------------------------------------------
-- 2. Emergency contacts and medical ID
-- ---------------------------------------------------------------------------------------------

create table public.emergency_contacts (
  id uuid primary key default gen_random_uuid(),
  patient_id uuid not null references public.profiles (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  phone text not null check (phone ~ '^\+?[0-9 ()-]{6,20}$'),
  relationship text check (relationship is null or char_length(relationship) <= 40),
  created_at timestamptz not null default now()
);

create index emergency_contacts_patient_idx on public.emergency_contacts (patient_id, created_at);

create or replace function public.limit_emergency_contacts()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if (select count(*) from public.emergency_contacts where patient_id = new.patient_id) >= 3 then
    raise exception 'You can save up to three emergency contacts.' using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

create trigger emergency_contacts_limit
  before insert on public.emergency_contacts
  for each row execute function public.limit_emergency_contacts();

alter table public.emergency_contacts enable row level security;

create policy "emergency_contacts: patient manage own" on public.emergency_contacts
  for all using (patient_id = auth.uid()) with check (patient_id = auth.uid());

create table public.medical_ids (
  patient_id uuid primary key references public.profiles (id) on delete cascade,
  blood_group text check (blood_group is null
    or blood_group in ('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-')),
  allergies text check (allergies is null or char_length(allergies) <= 500),
  conditions text check (conditions is null or char_length(conditions) <= 500),
  current_medicines text check (current_medicines is null or char_length(current_medicines) <= 500),
  notes text check (notes is null or char_length(notes) <= 500),
  updated_at timestamptz not null default now()
);

alter table public.medical_ids enable row level security;

create policy "medical_ids: patient manage own" on public.medical_ids
  for all using (patient_id = auth.uid()) with check (patient_id = auth.uid());

create policy "medical_ids: care team read" on public.medical_ids
  for select using (public.is_admin() or public.has_care_relationship(patient_id));

-- ---------------------------------------------------------------------------------------------
-- 3. Bookmarks
-- ---------------------------------------------------------------------------------------------

create table public.content_bookmarks (
  patient_id uuid not null references public.profiles (id) on delete cascade,
  content_type text not null check (content_type in ('article', 'blog', 'subtopic')),
  content_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (patient_id, content_type, content_id)
);

create index content_bookmarks_recent_idx on public.content_bookmarks (patient_id, created_at desc);

alter table public.content_bookmarks enable row level security;

create policy "bookmarks: patient manage own" on public.content_bookmarks
  for all using (patient_id = auth.uid()) with check (patient_id = auth.uid());

-- ---------------------------------------------------------------------------------------------
-- 4. Appointment messages
--    Visit records are clinical records: there is deliberately no update or delete policy, so a
--    message cannot be edited or erased by either side after it is sent.
-- ---------------------------------------------------------------------------------------------

create table public.appointment_messages (
  id uuid primary key default gen_random_uuid(),
  appointment_id uuid not null references public.appointments (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);

create index appointment_messages_thread_idx on public.appointment_messages (appointment_id, created_at);

create or replace function public.is_appointment_participant(p_appointment_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.appointments a
    where a.id = p_appointment_id
      and (a.patient_id = auth.uid() or a.provider_id = auth.uid())
  );
$$;

-- A thread is open for a visit that has not been cancelled, and a patient cannot flood it.
create or replace function public.guard_appointment_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_status public.appointment_status;
begin
  select status into v_status from public.appointments where id = new.appointment_id;
  if v_status is null or v_status = 'cancelled' then
    raise exception 'Messages are closed for this visit.' using errcode = '42501';
  end if;
  if (select count(*) from public.appointment_messages
        where appointment_id = new.appointment_id
          and sender_id = new.sender_id
          and created_at > now() - interval '1 minute') >= 20 then
    raise exception 'You are sending messages too quickly. Wait a moment.' using errcode = '54000';
  end if;
  return new;
end;
$$;

create trigger appointment_messages_guard
  before insert on public.appointment_messages
  for each row execute function public.guard_appointment_message();

alter table public.appointment_messages enable row level security;

create policy "appointment_messages: participants read" on public.appointment_messages
  for select using (public.is_appointment_participant(appointment_id) or public.is_admin());

create policy "appointment_messages: participants send" on public.appointment_messages
  for insert with check (
    sender_id = auth.uid() and public.is_appointment_participant(appointment_id)
  );

alter publication supabase_realtime add table public.appointment_messages;
alter publication supabase_realtime add table public.medicine_dose_logs;

-- ---------------------------------------------------------------------------------------------
-- DPDP export now covers the new tables
-- ---------------------------------------------------------------------------------------------

create or replace function public.export_my_data()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Not signed in.' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'exported_at', now(),
    'profile', (select to_jsonb(p) from public.profiles p where p.id = v_uid),
    'dependents', coalesce((select jsonb_agg(to_jsonb(c)) from public.care_relationships c
                              where c.guardian_profile_id = v_uid), '[]'::jsonb),
    'vitals', coalesce((select jsonb_agg(to_jsonb(v) order by v.recorded_at) from public.vitals v
                          where v.patient_id = v_uid), '[]'::jsonb),
    'medicine_reminders', coalesce((select jsonb_agg(to_jsonb(r)) from public.medicine_reminders r
                          where r.patient_id = v_uid), '[]'::jsonb),
    'medicine_dose_logs', coalesce((select jsonb_agg(to_jsonb(d) order by d.scheduled_for)
                          from public.medicine_dose_logs d where d.patient_id = v_uid), '[]'::jsonb),
    'appointments', coalesce((select jsonb_agg(to_jsonb(a) order by a.scheduled_at) from public.appointments a
                          where a.patient_id = v_uid), '[]'::jsonb),
    'appointment_messages', coalesce((select jsonb_agg(to_jsonb(m) order by m.created_at)
                          from public.appointment_messages m
                          where m.sender_id = v_uid
                             or m.appointment_id in (select id from public.appointments where patient_id = v_uid)),
                          '[]'::jsonb),
    'monitoring_calls', coalesce((select jsonb_agg(to_jsonb(m)) from public.monitoring_calls m
                          where m.patient_id = v_uid), '[]'::jsonb),
    'meal_plans', coalesce((select jsonb_agg(to_jsonb(mp)) from public.meal_plans mp
                          where mp.patient_id = v_uid), '[]'::jsonb),
    'lab_orders', coalesce((select jsonb_agg(to_jsonb(o)) from public.lab_orders o
                          where o.patient_id = v_uid), '[]'::jsonb),
    'lab_results', coalesce((select jsonb_agg(to_jsonb(lr)) from public.lab_results lr
                          where lr.patient_id = v_uid), '[]'::jsonb),
    'seminar_registrations', coalesce((select jsonb_agg(to_jsonb(s)) from public.seminar_registrations s
                          where s.patient_id = v_uid), '[]'::jsonb),
    'emergency_contacts', coalesce((select jsonb_agg(to_jsonb(e)) from public.emergency_contacts e
                          where e.patient_id = v_uid), '[]'::jsonb),
    'medical_id', (select to_jsonb(mi) from public.medical_ids mi where mi.patient_id = v_uid),
    'bookmarks', coalesce((select jsonb_agg(to_jsonb(b)) from public.content_bookmarks b
                          where b.patient_id = v_uid), '[]'::jsonb),
    'consent_records', coalesce((select jsonb_agg(to_jsonb(cr) order by cr.created_at) from public.consent_records cr
                          where cr.profile_id = v_uid), '[]'::jsonb)
  );
end;
$$;
revoke all on function public.export_my_data() from public;
grant execute on function public.export_my_data() to authenticated;
