-- Beneficiary verification status and account credential support.
ALTER TABLE public.beneficiaries
    ADD COLUMN IF NOT EXISTS verification_status TEXT NOT NULL DEFAULT 'not_verified'
        CHECK (verification_status IN ('verified', 'not_verified')),
    ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS verified_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL;

UPDATE public.beneficiaries
   SET verification_status = 'not_verified'
 WHERE verification_status IS NULL;

CREATE OR REPLACE FUNCTION public.set_beneficiary_verification(
    p_beneficiary_id BIGINT,
    p_status TEXT
)
RETURNS public.beneficiaries
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_result public.beneficiaries%ROWTYPE;
BEGIN
    IF auth.uid() IS NULL OR NOT EXISTS (
        SELECT 1
        FROM public.profiles
        WHERE id = auth.uid()
          AND LOWER(role) IN ('super_admin', 'admin', 'personnel')
    ) THEN
        RAISE EXCEPTION 'Only staff can change beneficiary verification status.';
    END IF;

    IF p_status NOT IN ('verified', 'not_verified') THEN
        RAISE EXCEPTION 'Unsupported verification status.';
    END IF;

    UPDATE public.beneficiaries
       SET verification_status = p_status,
           verified_at = CASE WHEN p_status = 'verified' THEN NOW() ELSE NULL END,
           verified_by = CASE WHEN p_status = 'verified' THEN auth.uid() ELSE NULL END
     WHERE beneficiary_id = p_beneficiary_id
       AND archived_at IS NULL
    RETURNING * INTO v_result;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Beneficiary not found.';
    END IF;

    RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.set_beneficiary_verification(BIGINT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_beneficiary_verification(BIGINT, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_beneficiaries_page(
    p_search TEXT DEFAULT NULL,
    p_type TEXT DEFAULT 'All',
    p_limit INTEGER DEFAULT 10,
    p_offset INTEGER DEFAULT 0
)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
    WITH filtered AS (
        SELECT status.*,
               beneficiary.verification_status,
               beneficiary.verified_at,
               beneficiary.verified_by,
               CONCAT_WS(' ',
                   verifier.fname,
                   verifier.mname,
                   verifier.lname) AS verified_by_name,
               COALESCE(beneficiary.user_id, beneficiary.profile_id) AS account_user_id,
               account.email AS account_email
        FROM public.beneficiary_dispensing_status AS status
        LEFT JOIN public.beneficiaries AS beneficiary
          ON beneficiary.beneficiary_id = status.beneficiary_id
        LEFT JOIN public.profiles AS account
          ON account.id = COALESCE(beneficiary.user_id, beneficiary.profile_id)
        LEFT JOIN public.profiles AS verifier
          ON verifier.id = beneficiary.verified_by
        WHERE status.archived_at IS NULL
          AND (
              NULLIF(BTRIM(COALESCE(p_type, '')), '') IS NULL
              OR LOWER(p_type) = 'all'
              OR LOWER(status.beneficiary_type) = LOWER(p_type)
          )
          AND (
              NULLIF(BTRIM(COALESCE(p_search, '')), '') IS NULL
              OR CONCAT_WS(' ',
                  status.beneficiary_code,
                  status.first_name,
                  status.middle_name,
                  status.last_name,
                  status.suffix,
                  status.barangay,
                  status.eligibility,
                  status.beneficiary_type,
                  account.email
              ) ILIKE '%' || BTRIM(p_search) || '%'
          )
    ),
    paged AS (
        SELECT filtered.*
        FROM filtered
        ORDER BY filtered.created_at DESC
        LIMIT GREATEST(COALESCE(p_limit, 10), 1)
        OFFSET GREATEST(COALESCE(p_offset, 0), 0)
    )
    SELECT jsonb_build_object(
        'rows',
        COALESCE(
            (SELECT jsonb_agg(to_jsonb(paged) ORDER BY paged.created_at DESC)
               FROM paged),
            '[]'::jsonb
        ),
        'total',
        (SELECT COUNT(*) FROM filtered)
    );
$$;

REVOKE ALL ON FUNCTION public.get_beneficiaries_page(TEXT, TEXT, INTEGER, INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_beneficiaries_page(TEXT, TEXT, INTEGER, INTEGER) TO authenticated;
