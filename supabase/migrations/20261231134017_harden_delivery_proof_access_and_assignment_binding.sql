DROP POLICY IF EXISTS "Assigned partner inserts delivery proof" ON public.delivery_proofs;

CREATE POLICY "Assigned partner inserts delivery proof"
ON public.delivery_proofs
FOR INSERT
TO authenticated
WITH CHECK (
  EXISTS (
    SELECT 1
    FROM public.delivery_partner_profiles AS dp
    JOIN public.delivery_assignments AS da
      ON da.partner_id = dp.id
    WHERE dp.user_id = (SELECT auth.uid())
      AND dp.verification_status = 'approved'
      AND da.id = delivery_proofs.assignment_id
      AND da.partner_id = delivery_proofs.partner_id
      AND da.order_id = delivery_proofs.order_id
      AND da.status = 'out_for_delivery'
  )
);

REVOKE ALL PRIVILEGES ON TABLE public.delivery_proofs FROM anon;
REVOKE ALL PRIVILEGES (id, assignment_id, order_id, partner_id, recipient_name, photo_path, signature_path, note, captured_at, created_at)
ON TABLE public.delivery_proofs FROM anon;
