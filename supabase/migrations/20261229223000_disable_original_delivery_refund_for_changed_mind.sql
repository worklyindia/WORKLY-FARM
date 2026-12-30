update public.refund_product_settings
set refund_original_delivery_on_customer_change_mind = false,
    updated_at = now()
where id = 1;
