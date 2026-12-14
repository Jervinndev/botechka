-- Beneficiary dispensing eligibility
-- Run this migration in Supabase after the existing beneficiary and distribution schemas.

CREATE OR REPLACE VIEW public.beneficiary_dispensing_status AS
WITH params AS (
    SELECT
        EXTRACT(YEAR FROM timezone('Asia/Manila', clock_timestamp()))::INTEGER AS benefit_year,
        (date_trunc('month', timezone('Asia/Manila', clock_timestamp()))
            AT TIME ZONE 'Asia/Manila') AS month_start,
        ((date_trunc('month', timezone('Asia/Manila', clock_timestamp()))
            + INTERVAL '1 month') AT TIME ZONE 'Asia/Manila') AS next_month_start,
        (date_trunc('year', timezone('Asia/Manila', clock_timestamp()))
            AT TIME ZONE 'Asia/Manila') AS year_start,
        ((date_trunc('year', timezone('Asia/Manila', clock_timestamp()))
            + INTERVAL '1 year') AT TIME ZONE 'Asia/Manila') AS next_year_start
),
settings AS (
    SELECT COALESCE(
        (SELECT annual_beneficiary_budget
           FROM public.system_beneficiary_budget_settings
          WHERE singleton = TRUE),
        20000
    )::NUMERIC(10,2) AS annual_limit
),
year_usage AS (
    SELECT
        transaction_row.beneficiary_id,
        SUM(
            CASE
                WHEN EXISTS (
                    SELECT 1
                    FROM public.distribution_items AS item
                    WHERE item.distribution_transaction_id =
                          transaction_row.distribution_transaction_id
                )
                THEN (
                    SELECT COALESCE(SUM(
                        (item.unit_price * item.quantity)
                        - COALESCE((
                            SELECT SUM(distribution_return.beneficiary_credit)
                            FROM public.distribution_returns AS distribution_return
                            WHERE distribution_return.distribution_item_id =
                                  item.distribution_item_id
                        ), 0)
                    ), 0)
                    FROM public.distribution_items AS item
                    WHERE item.distribution_transaction_id =
                          transaction_row.distribution_transaction_id
                )
                ELSE COALESCE(transaction_row.total_value, 0)
            END
        )::NUMERIC(10,2) AS used_amount
    FROM public.distribution_transactions AS transaction_row
    CROSS JOIN params
    WHERE transaction_row.voided_at IS NULL
      AND transaction_row.returned_at IS NULL
      AND transaction_row.distribution_date >= params.year_start
      AND transaction_row.distribution_date < params.next_year_start
    GROUP BY transaction_row.beneficiary_id
),
dispense_summary AS (
    SELECT
        transaction_row.beneficiary_id,
        MAX(transaction_row.distribution_date) AS last_dispensed_at,
        BOOL_OR(
            transaction_row.distribution_date >= params.month_start
            AND transaction_row.distribution_date < params.next_month_start
        ) AS dispensed_this_month
    FROM public.distribution_transactions AS transaction_row
    CROSS JOIN params
    WHERE transaction_row.voided_at IS NULL
      AND transaction_row.returned_at IS NULL
    GROUP BY transaction_row.beneficiary_id
)
SELECT
    beneficiary.beneficiary_id,
    beneficiary.beneficiary_code,
    beneficiary.beneficiary_type,
    beneficiary.first_name,
    beneficiary.middle_name,
    beneficiary.last_name,
    beneficiary.suffix,
    beneficiary.birth_date,
    beneficiary.registration_date,
    beneficiary.eligibility,
    beneficiary.next_dispensing_date,
    beneficiary.contact_number,
    beneficiary.address,
    beneficiary.barangay,
    beneficiary.status,
    beneficiary.profile_id,
    beneficiary.archived_at,
    beneficiary.created_at,
    beneficiary.annual_beneficiary_budget,
    beneficiary.annual_budget_amount,
    beneficiary.budget_used_amount,
    beneficiary.budget_outstanding_amount,
    dispense_summary.last_dispensed_at,
    GREATEST(
        COALESCE(
            annual_benefit.limit_amount,
            beneficiary.annual_beneficiary_budget,
            beneficiary.annual_budget_amount,
            settings.annual_limit,
            20000
        ) - COALESCE(
            annual_benefit.used_amount,
            year_usage.used_amount,
            0
        ),
        0
    )::NUMERIC(10,2) AS remaining_budget,
    CASE
        WHEN LOWER(COALESCE(beneficiary.eligibility, '')) <> 'approved'
            THEN FALSE
        WHEN GREATEST(
            COALESCE(
                annual_benefit.limit_amount,
                beneficiary.annual_beneficiary_budget,
                beneficiary.annual_budget_amount,
                settings.annual_limit,
                20000
            ) - COALESCE(
                annual_benefit.used_amount,
                year_usage.used_amount,
                0
            ),
            0
        ) <= 0
            THEN FALSE
        WHEN COALESCE(dispense_summary.dispensed_this_month, FALSE)
            THEN FALSE
        WHEN beneficiary.archived_at IS NOT NULL
            OR LOWER(COALESCE(beneficiary.status, '')) <> 'active'
            THEN FALSE
        ELSE TRUE
    END AS is_eligible,
    CASE
        WHEN LOWER(COALESCE(beneficiary.eligibility, '')) <> 'approved'
            THEN 'Not yet approved'
        WHEN GREATEST(
            COALESCE(
                annual_benefit.limit_amount,
                beneficiary.annual_beneficiary_budget,
                beneficiary.annual_budget_amount,
                settings.annual_limit,
                20000
            ) - COALESCE(
                annual_benefit.used_amount,
                year_usage.used_amount,
                0
            ),
            0
        ) <= 0
            THEN 'No remaining budget'
        WHEN COALESCE(dispense_summary.dispensed_this_month, FALSE)
            THEN 'Already received this month'
        WHEN beneficiary.archived_at IS NOT NULL
            OR LOWER(COALESCE(beneficiary.status, '')) <> 'active'
            THEN 'Archived or inactive'
        ELSE NULL
    END AS ineligible_reason
FROM public.beneficiaries AS beneficiary
CROSS JOIN settings
CROSS JOIN params
LEFT JOIN public.beneficiary_annual_benefits AS annual_benefit
  ON annual_benefit.requester_id = beneficiary.profile_id
 AND annual_benefit.benefit_year = params.benefit_year
LEFT JOIN year_usage
  ON year_usage.beneficiary_id = beneficiary.beneficiary_id
LEFT JOIN dispense_summary
  ON dispense_summary.beneficiary_id = beneficiary.beneficiary_id;

GRANT SELECT ON public.beneficiary_dispensing_status TO authenticated;

CREATE OR REPLACE FUNCTION public.get_beneficiary_dispensing_eligibility(
    p_beneficiary_id BIGINT
)
RETURNS TABLE (
    is_eligible BOOLEAN,
    ineligible_reason TEXT,
    last_dispensed_at TIMESTAMPTZ,
    remaining_budget NUMERIC
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
    SELECT
        status.is_eligible,
        status.ineligible_reason,
        status.last_dispensed_at,
        status.remaining_budget
    FROM public.beneficiary_dispensing_status AS status
    WHERE status.beneficiary_id = p_beneficiary_id;
$$;

REVOKE ALL ON FUNCTION public.get_beneficiary_dispensing_eligibility(BIGINT)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_beneficiary_dispensing_eligibility(BIGINT)
    TO authenticated;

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
        SELECT status.*
        FROM public.beneficiary_dispensing_status AS status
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
                  status.beneficiary_type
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
        'data',
        COALESCE(
            (SELECT jsonb_agg(to_jsonb(paged) ORDER BY paged.created_at DESC)
               FROM paged),
            '[]'::jsonb
        ),
        'count',
        (SELECT COUNT(*) FROM filtered)
    );
$$;

REVOKE ALL ON FUNCTION public.get_beneficiaries_page(TEXT, TEXT, INTEGER, INTEGER)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_beneficiaries_page(TEXT, TEXT, INTEGER, INTEGER)
    TO authenticated;

CREATE OR REPLACE FUNCTION public.check_beneficiary_dispense_eligibility()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_status public.beneficiary_dispensing_status%ROWTYPE;
    v_month_start TIMESTAMPTZ;
    v_existing_count INTEGER;
BEGIN
    PERFORM pg_advisory_xact_lock(
        hashtext('beneficiary-month:' || NEW.beneficiary_id::TEXT
            || ':' || to_char(timezone('Asia/Manila', clock_timestamp()), 'YYYY-MM'))
    );

    SELECT *
      INTO v_status
      FROM public.beneficiary_dispensing_status
     WHERE beneficiary_id = NEW.beneficiary_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Choose an active beneficiary.';
    END IF;
    IF LOWER(COALESCE(v_status.eligibility, '')) <> 'approved' THEN
        RAISE EXCEPTION 'Beneficiary is not eligible: Not yet approved';
    END IF;
    IF v_status.archived_at IS NOT NULL
       OR LOWER(COALESCE(v_status.status, '')) <> 'active' THEN
        RAISE EXCEPTION 'Beneficiary is not eligible: Archived or inactive';
    END IF;

    v_month_start := (
        date_trunc('month', timezone('Asia/Manila', NEW.distribution_date))
        AT TIME ZONE 'Asia/Manila'
    );

    SELECT COUNT(*)
      INTO v_existing_count
      FROM public.distribution_transactions AS transaction_row
     WHERE transaction_row.beneficiary_id = NEW.beneficiary_id
       AND transaction_row.voided_at IS NULL
       AND transaction_row.returned_at IS NULL
       AND transaction_row.distribution_date >= v_month_start
       AND transaction_row.distribution_date <
           (v_month_start + INTERVAL '1 month');

    IF v_existing_count > 0 THEN
        RAISE EXCEPTION 'Beneficiary is not eligible: Already received this month';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.check_beneficiary_dispense_eligibility() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS enforce_beneficiary_dispense_eligibility
    ON public.distribution_transactions;
CREATE TRIGGER enforce_beneficiary_dispense_eligibility
    BEFORE INSERT ON public.distribution_transactions
    FOR EACH ROW
    EXECUTE FUNCTION public.check_beneficiary_dispense_eligibility();

CREATE OR REPLACE FUNCTION public.set_next_beneficiary_dispensing_date()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    UPDATE public.beneficiaries
       SET next_dispensing_date = (
           (date_trunc('month', timezone('Asia/Manila', NEW.distribution_date))
            + INTERVAL '1 month')::DATE
       )
     WHERE beneficiary_id = NEW.beneficiary_id;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.set_next_beneficiary_dispensing_date() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS set_beneficiary_next_dispensing_date
    ON public.distribution_transactions;
CREATE TRIGGER set_beneficiary_next_dispensing_date
    AFTER INSERT ON public.distribution_transactions
    FOR EACH ROW
    EXECUTE FUNCTION public.set_next_beneficiary_dispensing_date();
