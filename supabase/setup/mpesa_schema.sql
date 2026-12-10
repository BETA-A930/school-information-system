-- Apply this script in Supabase SQL Editor (or have your database administrator apply it).
-- Payment and invoice writes are service-role only; parents can read their own records.
create table if not exists public.school_fee_invoices (
  id uuid primary key default gen_random_uuid(),
  parent_user_id uuid not null references auth.users(id) on delete cascade,
  school_id uuid,
  student_id uuid,
  amount_due bigint not null check (amount_due >= 0),
  amount_paid bigint not null default 0 check (amount_paid >= 0),
  status text not null default 'unpaid' check (status in ('unpaid','partial','paid')),
  description text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (amount_paid <= amount_due)
);

create table if not exists public.mpesa_payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  payment_type text not null check (payment_type in ('subscription','school_fee')),
  invoice_id uuid references public.school_fee_invoices(id),
  amount bigint not null check (amount > 0),
  phone text not null,
  checkout_request_id text unique,
  merchant_request_id text,
  mpesa_receipt text unique,
  status text not null default 'initiating' check (status in ('initiating','pending','paid','failed')),
  callback_payload jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((payment_type = 'school_fee' and invoice_id is not null) or (payment_type = 'subscription' and invoice_id is null))
);
create index if not exists mpesa_payments_user_created_idx on public.mpesa_payments(user_id, created_at desc);
create index if not exists mpesa_payments_checkout_idx on public.mpesa_payments(checkout_request_id);

create table if not exists public.campus_subscriptions (
  user_id uuid primary key references auth.users(id) on delete cascade,
  paid_until timestamptz not null,
  status text not null default 'active' check (status in ('active','expired','suspended')),
  updated_at timestamptz not null default now()
);

alter table public.school_fee_invoices enable row level security;
alter table public.mpesa_payments enable row level security;
alter table public.campus_subscriptions enable row level security;
drop policy if exists "Parents can read their own invoices" on public.school_fee_invoices;
create policy "Parents can read their own invoices" on public.school_fee_invoices for select to authenticated using ((select auth.uid()) = parent_user_id);
drop policy if exists "Users can read their own M-Pesa payments" on public.mpesa_payments;
create policy "Users can read their own M-Pesa payments" on public.mpesa_payments for select to authenticated using ((select auth.uid()) = user_id);
drop policy if exists "Users can read their own subscription" on public.campus_subscriptions;
create policy "Users can read their own subscription" on public.campus_subscriptions for select to authenticated using ((select auth.uid()) = user_id);
revoke insert, update, delete on public.school_fee_invoices from anon, authenticated;
revoke insert, update, delete on public.mpesa_payments from anon, authenticated;
revoke insert, update, delete on public.campus_subscriptions from anon, authenticated;
grant select on public.school_fee_invoices, public.mpesa_payments, public.campus_subscriptions to authenticated;
grant all on public.school_fee_invoices, public.mpesa_payments, public.campus_subscriptions to service_role;

create or replace function public.apply_mpesa_payment(p_checkout_id text, p_receipt text, p_payload jsonb)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  payment_row public.mpesa_payments%rowtype;
  next_paid bigint;
begin
  select * into payment_row from public.mpesa_payments where checkout_request_id = p_checkout_id for update;
  if not found then raise exception 'Payment not found'; end if;
  if payment_row.status = 'paid' then return; end if;
  if payment_row.status <> 'pending' then raise exception 'Payment is not pending'; end if;
  update public.mpesa_payments set status = 'paid', mpesa_receipt = p_receipt, callback_payload = p_payload, updated_at = now() where id = payment_row.id;
  if payment_row.payment_type = 'school_fee' then
    update public.school_fee_invoices set amount_paid = least(amount_due, amount_paid + payment_row.amount),
      status = case when amount_paid + payment_row.amount >= amount_due then 'paid' else 'partial' end,
      updated_at = now() where id = payment_row.invoice_id;
  else
    insert into public.campus_subscriptions(user_id, paid_until, status, updated_at)
      values(payment_row.user_id, now() + interval '1 month', 'active', now())
      on conflict (user_id) do update set paid_until = greatest(public.campus_subscriptions.paid_until, now()) + interval '1 month', status = 'active', updated_at = now();
  end if;
end;
$$;
revoke all on function public.apply_mpesa_payment(text,text,jsonb) from public, anon, authenticated;
grant execute on function public.apply_mpesa_payment(text,text,jsonb) to service_role;
