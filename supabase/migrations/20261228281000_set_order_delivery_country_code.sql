create or replace function public.set_order_delivery_country_code()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.delivery_country_code := upper(coalesce(new.delivery_address->>'country_code','IN'));
  if new.delivery_country_code !~ '^[A-Z]{2}$' then
    raise exception 'A valid destination country code is required';
  end if;
  return new;
end;
$$;

drop trigger if exists orders_set_delivery_country_code on public.orders;
create trigger orders_set_delivery_country_code
before insert or update of delivery_address on public.orders
for each row execute function public.set_order_delivery_country_code();
