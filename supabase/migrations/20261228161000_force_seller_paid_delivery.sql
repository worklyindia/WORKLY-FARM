-- Workly Mart provides free delivery to customers; sellers bear carrier charges.
update public.seller_profiles
set delivery_charge_payer = 'seller'
where delivery_charge_payer is distinct from 'seller';

alter table public.seller_profiles
  alter column delivery_charge_payer set default 'seller';
