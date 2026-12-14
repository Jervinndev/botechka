ALTER TABLE public.medicine_requests
    ADD COLUMN IF NOT EXISTS instructions_seen_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ;

UPDATE public.medicine_requests
   SET approved_at = COALESCE(approved_at, reviewed_at)
 WHERE status = 'approved'
   AND approved_at IS NULL;

DROP FUNCTION IF EXISTS public.mark_instructions_seen(BIGINT);

CREATE OR REPLACE FUNCTION public.mark_instructions_seen(p_request_id BIGINT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'You must be signed in.';
    END IF;

    UPDATE public.medicine_requests
       SET instructions_seen_at = COALESCE(instructions_seen_at, NOW())
     WHERE request_id = p_request_id
       AND requester_id = v_user_id
       AND status = 'approved';
END;
$$;

REVOKE ALL ON FUNCTION public.mark_instructions_seen(BIGINT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_instructions_seen(BIGINT) TO authenticated;

NOTIFY pgrst, 'reload schema';
