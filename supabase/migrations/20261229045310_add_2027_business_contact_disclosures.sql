alter table public.business_identity_settings
 add column if not exists branch_addresses text,
 add column if not exists customer_care_landline text,
 add column if not exists customer_care_mobile text,
 add column if not exists grievance_officer_landline text,
 add column if not exists grievance_officer_mobile text;

alter table public.business_identity_public
 add column if not exists branch_addresses text,
 add column if not exists customer_care_landline text,
 add column if not exists customer_care_mobile text,
 add column if not exists grievance_officer_landline text,
 add column if not exists grievance_officer_mobile text;

create or replace function public.sync_business_identity_public_contacts()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
 update public.business_identity_public
 set branch_addresses=new.branch_addresses,
     customer_care_landline=new.customer_care_landline,
     customer_care_mobile=new.customer_care_mobile,
     grievance_officer_landline=new.grievance_officer_landline,
     grievance_officer_mobile=new.grievance_officer_mobile
 where id=new.id;
 return new;
end;
$$;
revoke all on function public.sync_business_identity_public_contacts() from public, anon, authenticated;

drop trigger if exists business_identity_public_contacts_sync on public.business_identity_settings;
create trigger business_identity_public_contacts_sync
after insert or update on public.business_identity_settings
for each row execute function public.sync_business_identity_public_contacts();

update public.business_identity_public p
set branch_addresses=s.branch_addresses,
    customer_care_landline=s.customer_care_landline,
    customer_care_mobile=s.customer_care_mobile,
    grievance_officer_landline=s.grievance_officer_landline,
    grievance_officer_mobile=s.grievance_officer_mobile
from public.business_identity_settings s
where p.id=s.id and s.id=1;
