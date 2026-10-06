-- Pre-launch hardening, round two (follows 0017).
--
-- 1. PRIVILEGE ESCALATION: 0001's "profiles: self update" policy was `for update using
--    (id = auth.uid())` with no WITH CHECK and no column restriction, so any signed-in patient
--    could `update profiles set role = 'super_admin' where id = auth.uid()` using nothing but the
--    public anon key (which ships inside every app build by design) — and from there read and
--    write every other patient's health data. RLS WITH CHECK cannot compare against the OLD row,
--    so the guard is a trigger: a role change is only allowed when the caller is a database
--    superuser/service_role (auth.uid() is null — the SQL editor, migrations, Edge Functions with
--    the service key) or an existing admin. Admins cannot mint a super_admin unless they already
--    are one.
-- 2. Seminar meeting links: join_url / meeting_password lived on `seminars`, whose read policy is
--    `using (true)` (public, anonymous included). Anyone could scrape every online seminar's
--    meeting link and password. They move to their own table readable only by staff and by
--    patients registered for that exact seminar.

create or replace function public.guard_profile_role_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- phone/email mirror auth.users (set by the 0002 signup trigger); the app never edits them, so
  -- a signed-in user may not rewrite their own identity columns through the API.
  if (new.phone is distinct from old.phone or new.email is distinct from old.email)
     and auth.uid() is not null and not public.is_admin() then
    raise exception 'Phone and email cannot be changed here.' using errcode = '42501';
  end if;

  if new.role is distinct from old.role then
    -- service_role / SQL editor / migrations run with no end-user JWT.
    if auth.uid() is null then
      return new;
    end if;
    if not public.is_admin() then
      raise exception 'Only an administrator can change a user role.' using errcode = '42501';
    end if;
    if old.role = 'super_admin' and public.current_user_role() <> 'super_admin' then
      raise exception 'Only a super admin can change a super admin.' using errcode = '42501';
    end if;
    if new.role = 'super_admin' and public.current_user_role() <> 'super_admin' then
      raise exception 'Only a super admin can grant the super admin role.' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_guard_role_change on public.profiles;
create trigger profiles_guard_role_change
  before update on public.profiles
  for each row execute function public.guard_profile_role_change();

-- Belt and braces: the self-update policy may never move a row to a different owner.
drop policy "profiles: self update" on public.profiles;
create policy "profiles: self update" on public.profiles
  for update using (id = auth.uid()) with check (id = auth.uid());

-- ---- Seminar join details ----

create table public.seminar_join_details (
  seminar_id uuid primary key references public.seminars (id) on delete cascade,
  join_url text,
  meeting_password text,
  updated_at timestamptz not null default now()
);

insert into public.seminar_join_details (seminar_id, join_url, meeting_password)
select id, join_url, meeting_password
from public.seminars
where join_url is not null or meeting_password is not null;

alter table public.seminars drop column join_url;
alter table public.seminars drop column meeting_password;

alter table public.seminar_join_details enable row level security;

create policy "seminar_join_details: staff manage" on public.seminar_join_details
  for all using (public.is_staff()) with check (public.is_staff());

create policy "seminar_join_details: registered patient read" on public.seminar_join_details
  for select using (
    exists (
      select 1 from public.seminar_registrations r
      where r.seminar_id = seminar_join_details.seminar_id
        and r.patient_id = auth.uid()
    )
  );
