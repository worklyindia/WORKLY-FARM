-- Separate public-facing Customer and Seller IDs for Workly Mart.
create sequence if not exists public.workly_customer_id_seq;
create sequence if not exists public.workly_seller_id_seq;
alter table public.profiles add column if not exists customer_code text;
alter table public.seller_profiles add column if not exists seller_code text;
create unique index if not exists profiles_customer_code_uidx on public.profiles(customer_code) where customer_code is not null;
create unique index if not exists seller_profiles_seller_code_uidx on public.seller_profiles(seller_code) where seller_code is not null;
with numbered as (select id,row_number() over(order by created_at,id) n from public.profiles where customer_code is null)
update public.profiles p set customer_code='WM-CUS-'||lpad(nextval('public.workly_customer_id_seq')::text,6,'0') from numbered n where p.id=n.id;
with numbered as (select id,row_number() over(order by created_at,id) n from public.seller_profiles where seller_code is null)
update public.seller_profiles s set seller_code='WM-SEL-'||lpad(nextval('public.workly_seller_id_seq')::text,6,'0') from numbered n where s.id=n.id;
create or replace function public.assign_workly_customer_code() returns trigger language plpgsql set search_path='' as $$
begin if new.customer_code is null or btrim(new.customer_code)='' then new.customer_code:='WM-CUS-'||lpad(nextval('public.workly_customer_id_seq')::text,6,'0'); end if; return new; end $$;
create or replace function public.assign_workly_seller_code() returns trigger language plpgsql set search_path='' as $$
begin if new.seller_code is null or btrim(new.seller_code)='' then new.seller_code:='WM-SEL-'||lpad(nextval('public.workly_seller_id_seq')::text,6,'0'); end if; return new; end $$;
drop trigger if exists profiles_assign_customer_code on public.profiles;
create trigger profiles_assign_customer_code before insert on public.profiles for each row execute function public.assign_workly_customer_code();
drop trigger if exists seller_profiles_assign_seller_code on public.seller_profiles;
create trigger seller_profiles_assign_seller_code before insert on public.seller_profiles for each row execute function public.assign_workly_seller_code();
select setval('public.workly_customer_id_seq',greatest(coalesce((select max((substring(customer_code from 9))::bigint) from public.profiles where customer_code ~ '^WM-CUS-[0-9]+$'),0),1),exists(select 1 from public.profiles where customer_code ~ '^WM-CUS-[0-9]+$'));
select setval('public.workly_seller_id_seq',greatest(coalesce((select max((substring(seller_code from 9))::bigint) from public.seller_profiles where seller_code ~ '^WM-SEL-[0-9]+$'),0),1),exists(select 1 from public.seller_profiles where seller_code ~ '^WM-SEL-[0-9]+$'));
