-- Campus database relationships migration
-- Apply in Supabase SQL Editor or through migrations after reviewing.
-- Uses nullable relationship columns to avoid guessing existing data.

begin;

alter table public.profiles add column if not exists auth_user_id uuid;
create unique index if not exists profiles_auth_user_id_uidx
  on public.profiles(auth_user_id) where auth_user_id is not null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'profiles_auth_user_id_fkey'
      and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_auth_user_id_fkey
      foreign key (auth_user_id) references auth.users(id) on delete set null;
  end if;
end $$;

alter table public.school add column if not exists admin_profile_id bigint;
alter table public.school_membership add column if not exists school_id bigint, add column if not exists profile_id bigint;
alter table public.parents add column if not exists profile_id bigint;
alter table public.staff add column if not exists school_id bigint, add column if not exists profile_id bigint;
alter table public.students add column if not exists school_id bigint, add column if not exists profile_id bigint;
alter table public.student_parents add column if not exists student_id bigint, add column if not exists parent_id bigint;
alter table public.classes add column if not exists school_id bigint;
alter table public.student_enrollment add column if not exists school_id bigint, add column if not exists student_id bigint, add column if not exists class_id bigint;
alter table public.subjects add column if not exists school_id bigint, add column if not exists class_id bigint;
alter table public.application_schools add column if not exists school_id bigint, add column if not exists student_id bigint, add column if not exists parent_id bigint;
alter table public.school_requests add column if not exists school_id bigint, add column if not exists requested_by_profile_id bigint, add column if not exists reviewed_by_profile_id bigint;
alter table public.assignments add column if not exists school_id bigint, add column if not exists class_id bigint, add column if not exists subject_id bigint, add column if not exists staff_id bigint;
alter table public.attendance add column if not exists school_id bigint, add column if not exists student_id bigint, add column if not exists class_id bigint, add column if not exists marked_by_staff_id bigint;
alter table public."assessment results" add column if not exists school_id bigint, add column if not exists student_id bigint, add column if not exists subject_id bigint, add column if not exists recorded_by_staff_id bigint;
alter table public.results_projects add column if not exists school_id bigint, add column if not exists student_id bigint, add column if not exists subject_id bigint, add column if not exists staff_id bigint;
alter table public.timetable_entries add column if not exists school_id bigint, add column if not exists class_id bigint, add column if not exists subject_id bigint, add column if not exists staff_id bigint;
alter table public.school_events add column if not exists school_id bigint, add column if not exists created_by_staff_id bigint;
alter table public.documents add column if not exists school_id bigint, add column if not exists student_id bigint, add column if not exists parent_id bigint, add column if not exists uploaded_by_profile_id bigint;
alter table public.fees add column if not exists school_id bigint;
alter table public.fee_invoice add column if not exists school_id bigint, add column if not exists student_id bigint, add column if not exists parent_id bigint;
alter table public.fee_payments add column if not exists invoice_id bigint, add column if not exists parent_id bigint, add column if not exists recorded_by_staff_id bigint, add column if not exists mpesa_payment_id uuid;
alter table public.school_fee_invoices add column if not exists school_record_id bigint, add column if not exists student_record_id bigint, add column if not exists parent_profile_id bigint;
alter table public.mpesa_payments add column if not exists profile_id bigint, add column if not exists fee_invoice_record_id bigint;
alter table public.campus_subscriptions add column if not exists profile_id bigint;
alter table public.subscriptions add column if not exists profile_id bigint, add column if not exists school_id bigint;
alter table public.notifications add column if not exists profile_id bigint, add column if not exists school_id bigint;
alter table public.feedback add column if not exists profile_id bigint, add column if not exists school_id bigint;
alter table public.audit_logs add column if not exists actor_profile_id bigint, add column if not exists school_id bigint;
alter table public.beta_chat_messages add column if not exists profile_id bigint, add column if not exists school_id bigint;
alter table public.health_records add column if not exists student_id bigint, add column if not exists school_id bigint;
alter table public."inventory items" add column if not exists school_id bigint, add column if not exists managed_by_staff_id bigint;
alter table public.library_books add column if not exists school_id bigint;
alter table public.library_loans add column if not exists book_id bigint, add column if not exists student_id bigint, add column if not exists issued_by_staff_id bigint;
alter table public.sports_records add column if not exists school_id bigint, add column if not exists student_id bigint, add column if not exists staff_id bigint;
alter table public.staff_attendance add column if not exists school_id bigint, add column if not exists staff_id bigint;
alter table public.transporter_routers add column if not exists school_id bigint, add column if not exists student_id bigint;
alter table public.dsmas_app_state add column if not exists profile_id bigint;

do $$
declare
  r record;
  constraint_name text;
begin
  for r in
    select * from (values
      ('school','admin_profile_id','profiles','id'),
      ('school_membership','school_id','school','id'),('school_membership','profile_id','profiles','id'),
      ('parents','profile_id','profiles','id'),
      ('staff','school_id','school','id'),('staff','profile_id','profiles','id'),
      ('students','school_id','school','id'),('students','profile_id','profiles','id'),
      ('student_parents','student_id','students','id'),('student_parents','parent_id','parents','id'),
      ('classes','school_id','school','id'),
      ('student_enrollment','school_id','school','id'),('student_enrollment','student_id','students','id'),('student_enrollment','class_id','classes','id'),
      ('subjects','school_id','school','id'),('subjects','class_id','classes','id'),
      ('application_schools','school_id','school','id'),('application_schools','student_id','students','id'),('application_schools','parent_id','parents','id'),
      ('school_requests','school_id','school','id'),('school_requests','requested_by_profile_id','profiles','id'),('school_requests','reviewed_by_profile_id','profiles','id'),
      ('assignments','school_id','school','id'),('assignments','class_id','classes','id'),('assignments','subject_id','subjects','id'),('assignments','staff_id','staff','id'),
      ('attendance','school_id','school','id'),('attendance','student_id','students','id'),('attendance','class_id','classes','id'),('attendance','marked_by_staff_id','staff','id'),
      ('assessment results','school_id','school','id'),('assessment results','student_id','students','id'),('assessment results','subject_id','subjects','id'),('assessment results','recorded_by_staff_id','staff','id'),
      ('results_projects','school_id','school','id'),('results_projects','student_id','students','id'),('results_projects','subject_id','subjects','id'),('results_projects','staff_id','staff','id'),
      ('timetable_entries','school_id','school','id'),('timetable_entries','class_id','classes','id'),('timetable_entries','subject_id','subjects','id'),('timetable_entries','staff_id','staff','id'),
      ('school_events','school_id','school','id'),('school_events','created_by_staff_id','staff','id'),
      ('documents','school_id','school','id'),('documents','student_id','students','id'),('documents','parent_id','parents','id'),('documents','uploaded_by_profile_id','profiles','id'),
      ('fees','school_id','school','id'),
      ('fee_invoice','school_id','school','id'),('fee_invoice','student_id','students','id'),('fee_invoice','parent_id','parents','id'),
      ('fee_payments','invoice_id','fee_invoice','id'),('fee_payments','parent_id','parents','id'),('fee_payments','recorded_by_staff_id','staff','id'),
      ('school_fee_invoices','school_record_id','school','id'),('school_fee_invoices','student_record_id','students','id'),('school_fee_invoices','parent_profile_id','profiles','id'),
      ('mpesa_payments','profile_id','profiles','id'),
      ('subscriptions','profile_id','profiles','id'),('subscriptions','school_id','school','id'),
      ('notifications','profile_id','profiles','id'),('notifications','school_id','school','id'),
      ('feedback','profile_id','profiles','id'),('feedback','school_id','school','id'),
      ('audit_logs','actor_profile_id','profiles','id'),('audit_logs','school_id','school','id'),
      ('beta_chat_messages','profile_id','profiles','id'),('beta_chat_messages','school_id','school','id'),
      ('health_records','student_id','students','id'),('health_records','school_id','school','id'),
      ('inventory items','school_id','school','id'),('inventory items','managed_by_staff_id','staff','id'),
      ('library_books','school_id','school','id'),
      ('library_loans','book_id','library_books','id'),('library_loans','student_id','students','id'),('library_loans','issued_by_staff_id','staff','id'),
      ('sports_records','school_id','school','id'),('sports_records','student_id','students','id'),('sports_records','staff_id','staff','id'),
      ('staff_attendance','school_id','school','id'),('staff_attendance','staff_id','staff','id'),
      ('transporter_routers','school_id','school','id'),('transporter_routers','student_id','students','id'),
      ('dsmas_app_state','profile_id','profiles','id')
    ) as links(table_name,column_name,referenced_table,referenced_column)
  loop
    constraint_name := 'rel_' || substr(md5(r.table_name || '.' || r.column_name),1,16);
    if not exists (
      select 1 from pg_constraint
      where conrelid = format('public.%I',r.table_name)::regclass
        and conname = constraint_name
    ) then
      execute format('alter table public.%I add constraint %I foreign key (%I) references public.%I(%I) on delete set null',r.table_name,constraint_name,r.column_name,r.referenced_table,r.referenced_column);
    end if;
  end loop;

  if not exists (select 1 from pg_constraint where conrelid='public.fee_payments'::regclass and conname='fee_payments_mpesa_payment_fkey') then
    alter table public.fee_payments add constraint fee_payments_mpesa_payment_fkey foreign key (mpesa_payment_id) references public.mpesa_payments(id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.mpesa_payments'::regclass and conname='mpesa_payments_fee_invoice_record_fkey') then
    alter table public.mpesa_payments add constraint mpesa_payments_fee_invoice_record_fkey foreign key (fee_invoice_record_id) references public.fee_invoice(id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.campus_subscriptions'::regclass and conname='campus_subscriptions_profile_id_fkey') then
    alter table public.campus_subscriptions add constraint campus_subscriptions_profile_id_fkey foreign key (profile_id) references public.profiles(id) on delete set null;
  end if;
end $$;

create index if not exists school_membership_school_idx on public.school_membership(school_id);
create index if not exists school_membership_profile_idx on public.school_membership(profile_id);
create index if not exists staff_school_idx on public.staff(school_id);
create index if not exists students_school_idx on public.students(school_id);
create index if not exists student_parents_student_idx on public.student_parents(student_id);
create index if not exists student_parents_parent_idx on public.student_parents(parent_id);
create index if not exists applications_school_idx on public.application_schools(school_id);
create index if not exists applications_student_idx on public.application_schools(student_id);
create index if not exists enrollment_student_idx on public.student_enrollment(student_id);
create index if not exists enrollment_class_idx on public.student_enrollment(class_id);
create index if not exists timetable_class_idx on public.timetable_entries(class_id);
create index if not exists timetable_staff_idx on public.timetable_entries(staff_id);
create index if not exists school_fee_invoice_student_idx on public.school_fee_invoices(student_record_id);
create index if not exists school_fee_invoice_school_idx on public.school_fee_invoices(school_record_id);

commit;
