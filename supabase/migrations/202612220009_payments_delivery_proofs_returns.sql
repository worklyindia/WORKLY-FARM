-- Production foundations: online payments, live delivery telemetry, delivery proof and returns.
create table public.payment_transactions (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  customer_id uuid not null references public.profiles(id) on delete restrict,
  provider text not null default 'razorpay' check (provider in ('razorpay','cashfree')),
  provider_order_id text unique,
  provider_payment_id text unique,
  amount numeric(12,2) not null check (amount > 0),
  currency text not null default 'INR' check (currency = 'INR'),
  status text not null default 'created' check (status in ('created','authorized','captured','failed','partially_refunded','refunded')),
  signature_verified boolean not null default false,
  webhook_event_id text unique,
  failure_code text,
  failure_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  captured_at timestamptz
);
create index payment_transactions_order_idx on public.payment_transactions(order_id, created_at desc);
alter table public.payment_transactions enable row level security;
create policy "Customers read own payment transactions" on public.payment_transactions
  for select to authenticated using (customer_id = (select auth.uid()) or exists (
    select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'
  ));
grant select on public.payment_transactions to authenticated;
revoke insert, update, delete on public.payment_transactions from anon, authenticated;

create table public.delivery_location_updates (
  id bigint generated always as identity primary key,
  assignment_id uuid not null references public.delivery_assignments(id) on delete cascade,
  partner_id uuid not null references public.delivery_partner_profiles(id) on delete cascade,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  accuracy_m double precision check (accuracy_m is null or accuracy_m between 0 and 10000),
  recorded_at timestamptz not null default now()
);
create index delivery_location_assignment_time_idx on public.delivery_location_updates(assignment_id, recorded_at desc);
alter table public.delivery_location_updates enable row level security;
create policy "Customers and assigned partners read delivery locations" on public.delivery_location_updates
  for select to authenticated using (
    exists (select 1 from public.orders o join public.delivery_assignments da on da.order_id=o.id
      where da.id=assignment_id and o.customer_id=(select auth.uid()))
    or exists (select 1 from public.delivery_partner_profiles dp
      where dp.id=partner_id and dp.user_id=(select auth.uid()))
    or exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin')
  );
create policy "Approved partners publish own delivery locations" on public.delivery_location_updates
  for insert to authenticated with check (
    exists (select 1 from public.delivery_partner_profiles dp
      join public.delivery_assignments da on da.partner_id=dp.id
      where dp.id=partner_id and dp.user_id=(select auth.uid())
        and dp.verification_status='approved' and da.id=assignment_id
        and da.status in ('assigned','picked_up','out_for_delivery'))
  );
grant select, insert on public.delivery_location_updates to authenticated;
grant usage, select on sequence public.delivery_location_updates_id_seq to authenticated;

do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime'
    and schemaname='public' and tablename='delivery_location_updates') then
    alter publication supabase_realtime add table public.delivery_location_updates;
  end if;
end $$;

create table public.delivery_proofs (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null unique references public.delivery_assignments(id) on delete cascade,
  order_id uuid not null references public.orders(id) on delete cascade,
  partner_id uuid not null references public.delivery_partner_profiles(id) on delete restrict,
  recipient_name text not null,
  photo_path text not null,
  signature_path text,
  note text,
  captured_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
alter table public.delivery_proofs enable row level security;
create policy "Customer partner admin read delivery proof" on public.delivery_proofs
  for select to authenticated using (
    exists (select 1 from public.orders o where o.id=order_id and o.customer_id=(select auth.uid()))
    or exists (select 1 from public.delivery_partner_profiles dp where dp.id=partner_id and dp.user_id=(select auth.uid()))
    or exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin')
  );
create policy "Assigned partner inserts delivery proof" on public.delivery_proofs
  for insert to authenticated with check (
    exists (select 1 from public.delivery_partner_profiles dp
      join public.delivery_assignments da on da.partner_id=dp.id
      where dp.id=partner_id and dp.user_id=(select auth.uid())
        and dp.verification_status='approved' and da.id=assignment_id
        and da.order_id=order_id and da.status='out_for_delivery')
  );
grant select, insert on public.delivery_proofs to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('delivery-proofs','delivery-proofs',false,10485760,array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
create policy "Assigned partners upload delivery proof files" on storage.objects
  for insert to authenticated with check (
    bucket_id='delivery-proofs'
    and exists (
      select 1 from public.delivery_partner_profiles dp
      join public.delivery_assignments da on da.partner_id=dp.id
      where dp.user_id=(select auth.uid()) and dp.verification_status='approved'
        and da.id::text = (storage.foldername(name))[1]
        and da.status='out_for_delivery'
    )
  );
create policy "Customer partner admin read delivery proof files" on storage.objects
  for select to authenticated using (
    bucket_id='delivery-proofs' and exists (
      select 1 from public.delivery_proofs proof
      left join public.delivery_partner_profiles dp on dp.id=proof.partner_id
      where (proof.photo_path=name or proof.signature_path=name)
        and (exists (select 1 from public.orders o where o.id=proof.order_id and o.customer_id=(select auth.uid()))
          or dp.user_id=(select auth.uid())
          or exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'))
    )
  );

create table public.return_requests (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  customer_id uuid not null references public.profiles(id) on delete restrict,
  reason text not null,
  description text,
  requested_items jsonb not null default '[]'::jsonb check (jsonb_typeof(requested_items)='array'),
  status text not null default 'requested'
    check (status in ('requested','approved','rejected','pickup_scheduled','received','refund_pending','refunded','closed')),
  admin_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index return_requests_order_idx on public.return_requests(order_id,created_at desc);
alter table public.return_requests enable row level security;
create policy "Customers read own return requests and admins read all" on public.return_requests
  for select to authenticated using (customer_id=(select auth.uid()) or exists (
    select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'
  ));
create policy "Customers request returns for own delivered orders" on public.return_requests
  for insert to authenticated with check (
    customer_id=(select auth.uid()) and exists (
      select 1 from public.orders o where o.id=order_id and o.customer_id=(select auth.uid()) and o.status='delivered'
    )
  );
grant select, insert on public.return_requests to authenticated;

create table public.refund_transactions (
  id uuid primary key default gen_random_uuid(),
  return_request_id uuid not null references public.return_requests(id) on delete restrict,
  payment_transaction_id uuid references public.payment_transactions(id) on delete restrict,
  provider text not null check (provider in ('razorpay','cashfree','manual')),
  provider_refund_id text unique,
  amount numeric(12,2) not null check (amount > 0),
  status text not null default 'pending' check (status in ('pending','processed','failed')),
  failure_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.refund_transactions enable row level security;
create policy "Customers and admins read refunds" on public.refund_transactions
  for select to authenticated using (
    exists (select 1 from public.return_requests rr where rr.id=return_request_id and rr.customer_id=(select auth.uid()))
    or exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin')
  );
grant select on public.refund_transactions to authenticated;
revoke insert, update, delete on public.refund_transactions from anon, authenticated;
