# Supabase Pro Readiness — Workly Mart

Status: preparation checklist; the existing project remains on its current plan. No paid plan, project, region, compute, or billing setting is changed by this document.

## Current production project snapshot

- Project ref: `bwbzcohfordgshszwggg`
- Project status at verification: `ACTIVE_HEALTHY`
- Current region: `eu-west-1` (Ireland)
- PostgreSQL engine: 17
- Public tables observed: 46; all 46 have RLS enabled.
- Latest live database audit: 181 public indexes and 155 applied migrations. The latest three applied migrations are `add_missing_foreign_key_indexes_20261231`, `revoke_client_access_to_internal_return_shipments_20261231`, and `explicit_deny_client_policies_internal_tables_20261231`.
- Active Edge Functions observed: 12, including Razorpay and Shiprocket integrations.
- Live data at the time of inspection was small (for example, 1 seller profile and 6 orders); this is not representative of production-scale traffic.

## Pro activation runbook

1. The account owner upgrades the existing Supabase organization/project to Pro in the Supabase dashboard and reviews the displayed subscription and usage charges.
2. Keep the existing project ref and API URL unless a separately approved regional migration is planned. A plan upgrade does not move the project to another region.
3. After upgrade, verify project status, compute size, database disk usage, connection limits/pooler settings, API availability, Auth, Storage, Realtime (if used), and Edge Function quotas in the dashboard.
4. Confirm database backups/PITR options and retention available on the selected plan; configure and test restore procedures before relying on them.
5. Confirm production secrets and environment variables for Razorpay, Shiprocket, webhook signing, and app/web deployments. Never put service-role or secret keys in client apps.
6. Apply only committed, ordered Supabase migrations. Verify migration history before and after any deployment; do not replay migrations blindly.
7. Run smoke tests: sign-in/session, seller application, product browse, cart, checkout, payment webhook, order creation, courier quote, shipment webhook, cancellation/refund, wallet ledger, and admin permissions.
8. Run load tests against an isolated staging project with production-like schema and synthetic data. Do not load-test production or run high-volume tests against the Free project.
9. Monitor database CPU/memory, disk, connection saturation, query latency, API/Edge Function errors, webhook retries, payment reconciliation, and spend. Set usage alerts/budgets where available.
10. Increase compute or add read replicas only after measured bottlenecks and plan eligibility are confirmed. Read replicas are read-only and do not replace primary write capacity.

## Known items to resolve before declaring production-ready

- Current project is in Ireland. If India-region latency/data residency is required, create a separate Mumbai-region project and perform a separately approved migration and cutover. Pro upgrade alone will not change region.
- Supabase advisors currently report SECURITY DEFINER RPC warnings, including the intentionally public limited seller-badge RPC, plus disabled leaked-password protection. Review each function's authorization checks individually; do not blanket-revoke functions used by the app. Enable leaked-password protection in Auth settings and verify.
- Performance advisors currently report 55 unused-index notices; the 10 previously unindexed foreign keys have now been indexed. Unused-index findings on a small/low-traffic database are not sufficient evidence to drop indexes. Review query plans and representative traffic first.
- The 1 crore seller / 10 crore customer target has not been load-tested. Current small live row counts cannot validate that capacity.
- A previously observed failed ₹10 Razorpay refund remains a payment reconciliation item. Do not retry or alter it without confirming the payment and obtaining explicit authorization.


## Latest database remediation — 2026-12-31

- Added and verified 10 foreign-key indexes for `business_identity_settings.updated_by`, `cod_refund_payouts.reviewed_by`, `marketplace_trust_events.created_by/order_id`, `order_refund_requests.reviewed_by`, `refund_product_settings.updated_by`, `seller_fulfillment_charges.order_id`, `seller_wallet_withdrawals.bank_account_id`, `shared_delivery_cost_settings.updated_by`, and `shiprocket_return_shipments.seller_id`.
- Restricted both internal tables `razorpay_orphan_payment_refunds` and `shiprocket_return_shipments` from `anon` and `authenticated`, and added explicit deny-all RLS policies for those client roles. Follow-up privilege checks confirmed `anon` and `authenticated` have no SELECT/INSERT grants on either table, while `service_role` retains SELECT/INSERT access to both. Both explicit deny policies are present. The RLS-no-policy advisor findings cleared.
- Authorization review: all 14 `admin_*` SECURITY DEFINER functions inspected include an admin-role guard. 16 customer/seller/delivery RPCs were inspected for authenticated-user scoping and fail-closed behavior. Unauthenticated SQL guard tests passed for all 14 admin RPCs and all 16 user-scoped RPC checks (including courier-handover fail-closed behavior). These tests did not mutate live business records.
- Remaining SECURITY DEFINER advisor notices are not blindly revoked: 31 authenticated RPCs are required by the app and were individually reviewed for admin or current-user ownership checks. The public seller-badge RPC remains intentionally callable by anon and returns only public badge fields; its restricted public path was previously tested.
- Current advisor state after remediation: no health lints; no RLS-enabled/no-policy findings; one intentional public seller-badge SECURITY DEFINER notice; 31 authenticated SECURITY DEFINER notices; leaked-password protection remains disabled; 55 unused-index notices. Latest direct database counts: 46 public tables, 46 RLS-enabled tables, 181 public indexes, and 155 applied migrations. The 55 unused-index notices are not grounds for mass deletion, especially with the small live workload and newly added FK indexes.
- Leaked-password protection is a Supabase Auth dashboard setting and was not changed by the available database connector. The project owner must enable it in Authentication → Settings → Password Security.
- No plan upgrade, region migration, payment retry, or production load test was performed.

## Acceptance criteria after Pro activation

- Project remains healthy and all app endpoints pass smoke tests.
- Migration history matches the repository; no schema drift or failed migration.
- RLS and RPC authorization tests pass for anon, customer, seller, and admin roles.
- Razorpay/Shiprocket webhooks are idempotent and retries reconcile without duplicate financial ledger entries.
- Backup/restore drill succeeds.
- Staging load test meets agreed latency/error-rate targets at a documented concurrency and dataset size.
- Monitoring and billing alerts are enabled and an owner is assigned to respond.

This runbook is not a capacity guarantee. Scale claims require measured load-test results on the selected compute and realistic workload.
