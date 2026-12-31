alter table public.order_refund_requests
  drop constraint if exists order_refund_requests_status_check;

alter table public.order_refund_requests
  add constraint order_refund_requests_status_check
  check (status = any (array[
    'pending'::text,
    'requested'::text,
    'approved'::text,
    'rejected'::text,
    'refund_pending'::text,
    'picked_up'::text,
    'paid'::text
  ]));