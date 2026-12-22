-- Delivery partner onboarding, admin dispatch and customer-visible tracking.
alter type public.marketplace_role add value if not exists 'delivery_partner';

create table public.delivery_partner_profiles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  full_name text not null,
  phone text not null,
  vehicle_type text not null default 'two_wheeler',
  vehicle_number text,
  service_area text,
  verification_status text not null default 'pending'
    check (verification_status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.delivery_assignments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete cascade,
  partner_id uuid not null references public.delivery_partner_profiles(id) on delete restrict,
  status text not null default 'assigned'
    check (status in ('assigned','picked_up','out_for_delivery','delivered','failed')),
  assigned_by uuid not null references public.profiles(id),
  assigned_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  proof_note text
);

create index delivery_assignments_partner_status_idx
  on public.delivery_assignments(partner_id, status, assigned_at desc);
create index delivery_assignments_order_idx on public.delivery_assignments(order_id);
alter table public.delivery_partner_profiles enable row level security;
alter table public.delivery_assignments enable row level security;

create policy "Partners read own delivery profile"
on public.delivery_partner_profiles for select to authenticated
using (user_id = (select auth.uid()) or exists (
  select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'
));
create policy "Users submit own delivery application"
on public.delivery_partner_profiles for insert to authenticated
with check (user_id = (select auth.uid()) and verification_status = 'pending');
create policy "Partners update own contact details"
on public.delivery_partner_profiles for update to authenticated
using (user_id = (select auth.uid()) and verification_status <> 'approved')
with check (user_id = (select auth.uid()) and verification_status <> 'approved');

create policy "Customers and assigned partners read delivery tracking"
on public.delivery_assignments for select to authenticated
using (
  exists (select 1 from public.orders o where o.id = order_id and o.customer_id = (select auth.uid()))
  or exists (select 1 from public.delivery_partner_profiles dp where dp.id = partner_id and dp.user_id = (select auth.uid()))
  or exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin')
);
grant select on public.delivery_partner_profiles, public.delivery_assignments to authenticated;
grant insert, update on public.delivery_partner_profiles to authenticated;

create or replace function public.admin_review_delivery_partner(p_partner_id uuid, p_status text)
returns void language plpgsql security definer set search_path = ''
as $$
declare v_user uuid;
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles where id = auth.uid() and role = 'admin'
  ) then raise exception 'Admin access required'; end if;
  if p_status not in ('approved','rejected') then raise exception 'Invalid review status'; end if;
  update public.delivery_partner_profiles
    set verification_status = p_status, updated_at = now()
    where id = p_partner_id returning user_id into v_user;
  if v_user is null then raise exception 'Delivery partner application not found'; end if;
  if p_status = 'approved' then
    update public.profiles set role = 'delivery_partner' where id = v_user;
  else
    update public.profiles set role = 'customer' where id = v_user and role = 'delivery_partner';
  end if;
end;
$$;
revoke all on function public.admin_review_delivery_partner(uuid,text) from public, anon;
grant execute on function public.admin_review_delivery_partner(uuid,text) to authenticated;

create or replace function public.admin_assign_delivery_partner(p_order_id uuid, p_partner_id uuid)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare v_assignment uuid;
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles where id = auth.uid() and role = 'admin'
  ) then raise exception 'Admin access required'; end if;
  if not exists (
    select 1 from public.delivery_partner_profiles
    where id = p_partner_id and verification_status = 'approved'
  ) then raise exception 'Approved delivery partner required'; end if;
  if not exists (select 1 from public.orders where id = p_order_id) then
    raise exception 'Order not found';
  end if;
  if exists (
    select 1 from public.seller_order_fulfillments
    where order_id = p_order_id and status not in ('shipped','delivered')
  ) then raise exception 'All sellers must mark their items shipped before dispatch';
  end if;
  insert into public.delivery_assignments(order_id, partner_id, assigned_by)
  values (p_order_id, p_partner_id, auth.uid())
  on conflict (order_id) do update
    set partner_id = excluded.partner_id, assigned_by = excluded.assigned_by,
        assigned_at = now(), updated_at = now(), status = 'assigned', proof_note = null
  returning id into v_assignment;
  return v_assignment;
end;
$$;
revoke all on function public.admin_assign_delivery_partner(uuid,uuid) from public, anon;
grant execute on function public.admin_assign_delivery_partner(uuid,uuid) to authenticated;

create or replace function public.update_delivery_assignment(p_assignment_id uuid, p_status text, p_proof_note text default null)
returns void language plpgsql security definer set search_path = ''
as $$
declare v_partner uuid; v_current text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_status not in ('picked_up','out_for_delivery','delivered','failed') then
    raise exception 'Invalid delivery status';
  end if;
  select da.partner_id, da.status into v_partner, v_current
  from public.delivery_assignments da
  join public.delivery_partner_profiles dp on dp.id = da.partner_id
  where da.id = p_assignment_id and dp.user_id = auth.uid()
    and dp.verification_status = 'approved'
  for update of da;
  if v_partner is null then raise exception 'Assigned delivery not found'; end if;
  if not (
    (v_current = 'assigned' and p_status in ('picked_up','failed'))
    or (v_current = 'picked_up' and p_status in ('out_for_delivery','failed'))
    or (v_current = 'out_for_delivery' and p_status in ('delivered','failed'))
  ) then raise exception 'Invalid delivery transition: % to %', v_current, p_status; end if;
  update public.delivery_assignments
    set status = p_status, updated_at = now(),
        proof_note = case when p_status = 'delivered' then nullif(trim(p_proof_note),'') else proof_note end
    where id = p_assignment_id;
  if p_status = 'delivered' then
    update public.orders set status = 'delivered' where id = (
      select order_id from public.delivery_assignments where id = p_assignment_id
    );
  end if;
end;
$$;
revoke all on function public.update_delivery_assignment(uuid,text,text) from public, anon;
grant execute on function public.update_delivery_assignment(uuid,text,text) to authenticated;
