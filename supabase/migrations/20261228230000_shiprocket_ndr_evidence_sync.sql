alter table public.shiprocket_shipments
  add column if not exists ndr_reason text,
  add column if not exists ndr_payload jsonb not null default '{}'::jsonb,
  add column if not exists ndr_last_synced_at timestamptz,
  add column if not exists ndr_review_status text not null default 'not_available'
    check (ndr_review_status in ('not_available','pending_review','reviewed_no_fault','verified_fault'));

create index if not exists shiprocket_shipments_ndr_review_idx
  on public.shiprocket_shipments(ndr_review_status, ndr_last_synced_at desc)
  where ndr_review_status in ('pending_review','verified_fault');
