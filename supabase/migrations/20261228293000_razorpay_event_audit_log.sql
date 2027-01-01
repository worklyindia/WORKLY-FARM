create extension if not exists pgcrypto;

create table if not exists public.razorpay_events (
  id uuid primary key default gen_random_uuid(),
  event_id text unique,
  event_type text not null,
  category text not null default 'other',
  account_id text,
  entity_type text,
  entity_id text,
  amount_paise bigint,
  currency text,
  status text,
  contact text,
  email text,
  error_code text,
  error_description text,
  notes jsonb,
  payload jsonb not null default '{}'::jsonb,
  signature_verified boolean not null default false,
  handled boolean not null default false,
  handler_note text,
  event_created_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists razorpay_events_created_at_idx on public.razorpay_events(created_at desc);
create index if not exists razorpay_events_type_idx on public.razorpay_events(event_type);
create index if not exists razorpay_events_category_idx on public.razorpay_events(category);
create index if not exists razorpay_events_entity_idx on public.razorpay_events(entity_id);

alter table public.razorpay_events enable row level security;
revoke all on public.razorpay_events from anon, authenticated;
grant select on public.razorpay_events to authenticated;
grant all on public.razorpay_events to service_role;

drop policy if exists "Admins can read Razorpay events" on public.razorpay_events;
create policy "Admins can read Razorpay events"
on public.razorpay_events for select to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = (select auth.uid()) and p.role = 'admin'
));
