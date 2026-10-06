-- Pre-launch hardening, round three (follows 0018).
--
-- Found by reading every policy as each role in turn:
--  a. is_staff() was used as "may read/write any patient's health data". That includes `support`
--     (a moderator role) and every doctor/nutritionist regardless of whether they have ever
--     treated that patient. Health-data access now requires a real care relationship.
--  b. meal_plans and monitoring_calls "owner manage" policies only checked created_by/coach_id =
--     auth.uid(), so ANY signed-in user (a patient included) could insert a meal plan or a
--     wellness-call record onto ANOTHER patient's account.
--  c. The patient "cancel own" update policies (0010) allowed a patient to rewrite any column of
--     their own appointment/call — status = 'completed', the provider's consultation notes,
--     the provider, the time. Provider update policies likewise let a provider re-point a row
--     at a different patient. RLS cannot restrict columns, so BEFORE UPDATE triggers do.
--  d. A patient could insert an appointment with any status (e.g. 'confirmed') against any
--     profile id, verified provider or not.
--  e. audit_log existed (0006) but nothing ever wrote to it.
--  f. DPDP data-access (export) and erasure had no implementation.

-- ---------------------------------------------------------------------------------------------
-- Care-relationship helpers
-- ---------------------------------------------------------------------------------------------

create or replace function public.has_care_relationship(p_patient_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.appointments a
                   where a.patient_id = p_patient_id and a.provider_id = auth.uid())
      or exists (select 1 from public.monitoring_calls m
                   where m.patient_id = p_patient_id and m.coach_id = auth.uid())
      or exists (select 1 from public.meal_plans mp
                   where mp.patient_id = p_patient_id and mp.created_by = auth.uid())
      or exists (select 1 from public.lab_orders lo
                   where lo.patient_id = p_patient_id and lo.ordered_by = auth.uid());
$$;

create or replace function public.is_care_provider()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.current_user_role() in ('doctor', 'nutritionist', 'admin', 'super_admin');
$$;

-- ---------------------------------------------------------------------------------------------
-- (a) Health-data reads/writes require a care relationship (admins and lab staff excepted where
--     their job needs it).
-- ---------------------------------------------------------------------------------------------

create policy "profiles: admin update" on public.profiles
  for update using (public.is_admin()) with check (public.is_admin());

drop policy "profiles: staff read patient profiles" on public.profiles;
create policy "profiles: care team read patient profiles" on public.profiles
  for select using (
    role = 'patient'
    and (public.current_user_role() = 'lab_staff' or public.has_care_relationship(id))
  );

drop policy "vitals: staff read" on public.vitals;
create policy "vitals: care team read" on public.vitals
  for select using (public.is_admin() or public.has_care_relationship(patient_id));

drop policy "lab_orders: staff manage" on public.lab_orders;
create policy "lab_orders: care team manage" on public.lab_orders
  for all
  using (
    public.is_admin() or public.current_user_role() = 'lab_staff'
    or public.has_care_relationship(patient_id)
  )
  with check (
    public.is_admin() or public.current_user_role() = 'lab_staff'
    or (public.is_care_provider() and public.has_care_relationship(patient_id))
  );

drop policy "lab_results: staff manage" on public.lab_results;
create policy "lab_results: care team manage" on public.lab_results
  for all
  using (
    public.is_admin() or public.current_user_role() = 'lab_staff'
    or public.has_care_relationship(patient_id)
  )
  with check (
    public.is_admin() or public.current_user_role() = 'lab_staff'
    or (public.is_care_provider() and public.has_care_relationship(patient_id))
  );

-- ---------------------------------------------------------------------------------------------
-- (b) Only credentialed care providers may author meal plans / monitoring calls, and only for
--     patients they have a relationship with (admins assign that by scheduling the first call).
-- ---------------------------------------------------------------------------------------------

drop policy "meal_plans: creator manage" on public.meal_plans;
create policy "meal_plans: care provider manage" on public.meal_plans
  for all
  using (created_by = auth.uid() and public.is_care_provider())
  with check (
    created_by = auth.uid() and public.is_care_provider()
    and (public.is_admin() or public.has_care_relationship(patient_id))
  );

drop policy "monitoring_calls: coach own" on public.monitoring_calls;
create policy "monitoring_calls: coach manage" on public.monitoring_calls
  for all
  using (coach_id = auth.uid() and public.is_care_provider())
  with check (coach_id = auth.uid() and public.is_care_provider());

-- ---------------------------------------------------------------------------------------------
-- (c)/(d) Column-level guards
-- ---------------------------------------------------------------------------------------------

create or replace function public.guard_appointment_write()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or public.is_admin() then
    return coalesce(new, old);
  end if;

  if tg_op = 'INSERT' then
    -- A patient can only ever *request* a visit, with a verified provider, for themselves.
    new.status := 'requested';
    new.notes := null;
    new.call_room_id := null;
    if not exists (select 1 from public.provider_directory d where d.profile_id = new.provider_id) then
      raise exception 'That provider is not available for booking.' using errcode = '42501';
    end if;
    return new;
  end if;

  -- UPDATE
  if old.patient_id = auth.uid() then
    -- Patient side: the only permitted change is cancelling a visit that has not happened yet.
    if new.status is distinct from 'cancelled'
       or old.status not in ('requested', 'confirmed')
       or new.patient_id is distinct from old.patient_id
       or new.provider_id is distinct from old.provider_id
       or new.scheduled_at is distinct from old.scheduled_at
       or new.mode is distinct from old.mode
       or new.reason is distinct from old.reason
       or new.notes is distinct from old.notes
       or new.call_room_id is distinct from old.call_room_id then
      raise exception 'Patients may only cancel an upcoming appointment.' using errcode = '42501';
    end if;
  else
    -- Provider side: free to progress status and write notes, never to re-point the visit.
    if new.patient_id is distinct from old.patient_id
       or new.provider_id is distinct from old.provider_id then
      raise exception 'The patient and provider on an appointment cannot be changed.' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists appointments_guard_write on public.appointments;
create trigger appointments_guard_write
  before insert or update on public.appointments
  for each row execute function public.guard_appointment_write();

create or replace function public.guard_monitoring_call_update()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or public.is_admin() then
    return new;
  end if;

  if old.patient_id = auth.uid() then
    if new.status is distinct from 'cancelled'
       or old.status not in ('requested', 'confirmed')
       or new.patient_id is distinct from old.patient_id
       or new.coach_id is distinct from old.coach_id
       or new.scheduled_at is distinct from old.scheduled_at
       or new.notes is distinct from old.notes
       or new.escalated_to_appointment_id is distinct from old.escalated_to_appointment_id then
      raise exception 'Patients may only cancel an upcoming check-in.' using errcode = '42501';
    end if;
  elsif new.patient_id is distinct from old.patient_id
     or new.coach_id is distinct from old.coach_id then
    raise exception 'The patient and coach on a check-in cannot be changed.' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists monitoring_calls_guard_update on public.monitoring_calls;
create trigger monitoring_calls_guard_update
  before update on public.monitoring_calls
  for each row execute function public.guard_monitoring_call_update();

-- ---------------------------------------------------------------------------------------------
-- (e) Audit trail. audit_log has no insert policy, so only these security-definer triggers (or
--     service_role) can write — an end user can never forge or erase an entry.
-- ---------------------------------------------------------------------------------------------

-- A deleted account must not be blocked by (or erase) the history of what it did.
alter table public.audit_log drop constraint if exists audit_log_actor_id_fkey;
alter table public.audit_log
  add constraint audit_log_actor_id_fkey foreign key (actor_id) references public.profiles (id)
  on delete set null;

create or replace function public.audit_record(
  p_action text, p_table text, p_target uuid, p_meta jsonb
) returns void
language sql
security definer
set search_path = public
as $$
  -- actor_id is resolved through profiles so a row written while the actor's own account is being
  -- erased (cascade deletes fire these triggers after the profile row is gone) records a null
  -- actor instead of failing the foreign key and blocking the erasure.
  insert into public.audit_log (actor_id, action, target_table, target_id, metadata)
  values ((select id from public.profiles where id = auth.uid()),
          p_action, p_table, p_target, coalesce(p_meta, '{}'::jsonb));
$$;
revoke all on function public.audit_record(text, text, uuid, jsonb) from public;

create or replace function public.audit_profile_changes()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.role is distinct from old.role then
    perform public.audit_record('profile.role_changed', 'profiles', new.id,
      jsonb_build_object('from', old.role, 'to', new.role));
  end if;
  return new;
end; $$;
drop trigger if exists profiles_audit on public.profiles;
create trigger profiles_audit after update on public.profiles
  for each row execute function public.audit_profile_changes();

create or replace function public.audit_provider_verification()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' or new.verified is distinct from old.verified then
    perform public.audit_record('provider.verification_changed', 'provider_credentials', new.profile_id,
      jsonb_build_object('verified', new.verified, 'registration_number', new.registration_number));
  end if;
  return new;
end; $$;
drop trigger if exists provider_credentials_audit on public.provider_credentials;
create trigger provider_credentials_audit after insert or update on public.provider_credentials
  for each row execute function public.audit_provider_verification();

create or replace function public.audit_lab_results()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    perform public.audit_record('lab_result.deleted', 'lab_results', old.id,
      jsonb_build_object('patient_id', old.patient_id));
    return old;
  end if;
  perform public.audit_record(
    case tg_op when 'INSERT' then 'lab_result.created' else 'lab_result.updated' end,
    'lab_results', new.id, jsonb_build_object('patient_id', new.patient_id));
  return new;
end; $$;
drop trigger if exists lab_results_audit on public.lab_results;
create trigger lab_results_audit after insert or update or delete on public.lab_results
  for each row execute function public.audit_lab_results();

create or replace function public.audit_appointment_status()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' or new.status is distinct from old.status then
    perform public.audit_record('appointment.status_changed', 'appointments', new.id,
      jsonb_build_object('status', new.status, 'patient_id', new.patient_id,
                         'provider_id', new.provider_id));
  end if;
  return new;
end; $$;
drop trigger if exists appointments_audit on public.appointments;
create trigger appointments_audit after insert or update on public.appointments
  for each row execute function public.audit_appointment_status();

-- ---------------------------------------------------------------------------------------------
-- (f) DPDP: right of access (export) and right to erasure.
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
    'appointments', coalesce((select jsonb_agg(to_jsonb(a) order by a.scheduled_at) from public.appointments a
                          where a.patient_id = v_uid), '[]'::jsonb),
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
    'consent_records', coalesce((select jsonb_agg(to_jsonb(cr) order by cr.created_at) from public.consent_records cr
                          where cr.profile_id = v_uid), '[]'::jsonb)
  );
end;
$$;
revoke all on function public.export_my_data() from public;
grant execute on function public.export_my_data() to authenticated;

-- Erasure: deleting the auth.users row cascades to profiles and from there to every table that
-- references profiles(id) on delete cascade (vitals, reminders, appointments, labs, consents,
-- dependents, registrations ...). audit_log keeps its rows with actor_id set to null.
-- Staff and admin accounts are excluded: they carry authorship of clinical/content records and
-- must be offboarded by an administrator, not self-deleted.
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Not signed in.' using errcode = '42501';
  end if;
  if public.current_user_role() <> 'patient' then
    raise exception 'Staff accounts must be removed by an administrator.' using errcode = '42501';
  end if;
  perform public.audit_record('account.deleted', 'profiles', v_uid, '{}'::jsonb);
  delete from auth.users where id = v_uid;
end;
$$;
revoke all on function public.delete_my_account() from public;
grant execute on function public.delete_my_account() to authenticated;
