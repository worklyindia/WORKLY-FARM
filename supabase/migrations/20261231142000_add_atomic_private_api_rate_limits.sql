CREATE TABLE IF NOT EXISTS public.api_rate_limits (
  subject_id uuid NOT NULL,
  scope text NOT NULL,
  window_started_at timestamptz NOT NULL,
  request_count integer NOT NULL DEFAULT 0 CHECK (request_count >= 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (subject_id, scope)
);

ALTER TABLE public.api_rate_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.api_rate_limits FROM anon, authenticated;
GRANT ALL ON TABLE public.api_rate_limits TO service_role;

CREATE OR REPLACE FUNCTION public.consume_api_rate_limit(
  p_subject_id uuid,
  p_scope text,
  p_limit integer,
  p_window_seconds integer
)
RETURNS TABLE(allowed boolean, retry_after_seconds integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_now timestamptz := clock_timestamp();
  v_started timestamptz;
  v_count integer;
BEGIN
  IF p_subject_id IS NULL OR p_scope IS NULL OR length(p_scope) > 80
     OR p_limit < 1 OR p_limit > 1000
     OR p_window_seconds < 1 OR p_window_seconds > 86400 THEN
    RAISE EXCEPTION 'Invalid rate limit parameters';
  END IF;

  INSERT INTO public.api_rate_limits(subject_id, scope, window_started_at, request_count, updated_at)
  VALUES (p_subject_id, p_scope, v_now, 1, v_now)
  ON CONFLICT (subject_id, scope) DO UPDATE
    SET window_started_at = CASE
          WHEN public.api_rate_limits.window_started_at <= v_now - make_interval(secs => p_window_seconds)
          THEN v_now ELSE public.api_rate_limits.window_started_at END,
        request_count = CASE
          WHEN public.api_rate_limits.window_started_at <= v_now - make_interval(secs => p_window_seconds)
          THEN 1 ELSE public.api_rate_limits.request_count + 1 END,
        updated_at = v_now
  RETURNING public.api_rate_limits.window_started_at, public.api_rate_limits.request_count
  INTO v_started, v_count;

  RETURN QUERY SELECT
    v_count <= p_limit,
    CASE WHEN v_count <= p_limit THEN 0
         ELSE GREATEST(1, CEIL(EXTRACT(EPOCH FROM (v_started + make_interval(secs => p_window_seconds) - v_now)))::integer)
    END;
END;
$$;

REVOKE ALL ON FUNCTION public.consume_api_rate_limit(uuid, text, integer, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_api_rate_limit(uuid, text, integer, integer) TO service_role;

CREATE INDEX IF NOT EXISTS api_rate_limits_updated_at_idx
  ON public.api_rate_limits(updated_at);

COMMENT ON TABLE public.api_rate_limits IS 'Private per-user API abuse throttling counters; accessible only to service_role.';
