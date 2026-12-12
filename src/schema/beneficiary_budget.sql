-- Apply after the beneficiary, distribution, and beneficiary workflow schemas.

ALTER TABLE public.distribution_transactions
    ADD COLUMN IF NOT EXISTS total_value NUMERIC(10,2) NOT NULL DEFAULT 0
        CHECK (total_value >= 0);

UPDATE public.distribution_transactions AS dist
   SET total_value = transaction_total.total_value
  FROM (
      SELECT item.distribution_transaction_id,
             SUM(item.unit_price * item.quantity)::NUMERIC(10,2) AS total_value
        FROM public.distribution_items AS item
       GROUP BY item.distribution_transaction_id
  ) AS transaction_total
 WHERE dist.distribution_transaction_id = transaction_total.distribution_transaction_id
   AND dist.total_value = 0;

ALTER TABLE public.beneficiaries
    ADD COLUMN IF NOT EXISTS budget_year INTEGER NOT NULL
        DEFAULT EXTRACT(YEAR FROM timezone('Asia/Manila', NOW()))::INTEGER,
    ADD COLUMN IF NOT EXISTS annual_budget_amount NUMERIC(10,2) NOT NULL DEFAULT 20000,
    ADD COLUMN IF NOT EXISTS budget_used_amount NUMERIC(10,2) NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS budget_remaining_amount NUMERIC(10,2) NOT NULL DEFAULT 20000,
    ADD COLUMN IF NOT EXISTS budget_outstanding_amount NUMERIC(10,2) NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS budget_carryover_amount NUMERIC(10,2) NOT NULL DEFAULT 0;

ALTER TABLE public.beneficiaries
    DROP CONSTRAINT IF EXISTS beneficiaries_budget_outstanding_amount_check,
    DROP CONSTRAINT IF EXISTS beneficiaries_budget_carryover_amount_check;

UPDATE public.beneficiaries
   SET annual_budget_amount = 20000,
       budget_used_amount = GREATEST(COALESCE(budget_used_amount, 0), 0),
       budget_remaining_amount = GREATEST(20000 - GREATEST(COALESCE(budget_used_amount, 0), 0), 0),
       budget_outstanding_amount = GREATEST(GREATEST(COALESCE(budget_used_amount, 0), 0) - 20000, 0),
       budget_carryover_amount = GREATEST(COALESCE(budget_carryover_amount, 0), 0);

ALTER TABLE public.beneficiaries
    ALTER COLUMN eligibility SET DEFAULT 'Normal',
    DROP CONSTRAINT IF EXISTS beneficiaries_annual_budget_amount_check,
    ADD CONSTRAINT beneficiaries_annual_budget_amount_check CHECK (annual_budget_amount = 20000),
    DROP CONSTRAINT IF EXISTS beneficiaries_budget_used_amount_check,
    ADD CONSTRAINT beneficiaries_budget_used_amount_check CHECK (budget_used_amount >= 0),
    DROP CONSTRAINT IF EXISTS beneficiaries_budget_remaining_amount_check,
    ADD CONSTRAINT beneficiaries_budget_remaining_amount_check CHECK (budget_remaining_amount >= 0),
    DROP CONSTRAINT IF EXISTS beneficiaries_budget_outstanding_amount_check,
    ADD CONSTRAINT beneficiaries_budget_outstanding_amount_check
        CHECK (budget_outstanding_amount >= 0),
    DROP CONSTRAINT IF EXISTS beneficiaries_budget_carryover_amount_check,
    ADD CONSTRAINT beneficiaries_budget_carryover_amount_check
        CHECK (budget_carryover_amount >= 0);

WITH current_year_usage AS (
    SELECT dist.beneficiary_id,
           SUM(GREATEST(
               item.unit_price * item.quantity - COALESCE(returns.returned_value, 0),
               0
           ))::NUMERIC(10,2) AS amount_used
      FROM public.distribution_transactions AS dist
      JOIN public.distribution_items AS item
        ON item.distribution_transaction_id = dist.distribution_transaction_id
      LEFT JOIN LATERAL (
          SELECT SUM(distribution_return.beneficiary_credit) AS returned_value
            FROM public.distribution_returns AS distribution_return
           WHERE distribution_return.distribution_item_id = item.distribution_item_id
      ) AS returns ON TRUE
     WHERE dist.voided_at IS NULL
       AND EXTRACT(YEAR FROM timezone('Asia/Manila', dist.distribution_date))::INTEGER =
           EXTRACT(YEAR FROM timezone('Asia/Manila', NOW()))::INTEGER
     GROUP BY dist.beneficiary_id
)
UPDATE public.beneficiaries AS beneficiary
   SET budget_year = EXTRACT(YEAR FROM timezone('Asia/Manila', NOW()))::INTEGER,
       annual_budget_amount = 20000,
       budget_used_amount = COALESCE(usage.amount_used, 0),
       budget_carryover_amount = 0,
       budget_remaining_amount = GREATEST(20000 - COALESCE(usage.amount_used, 0), 0),
       budget_outstanding_amount = GREATEST(COALESCE(usage.amount_used, 0) - 20000, 0),
       eligibility = CASE
           WHEN COALESCE(usage.amount_used, 0) >= 20300 THEN 'Not Eligible'
           WHEN COALESCE(usage.amount_used, 0) >= 19500 THEN 'Low Budget'
           ELSE 'Normal'
       END
  FROM (SELECT beneficiary_id FROM public.beneficiaries) AS all_beneficiaries
  LEFT JOIN current_year_usage AS usage
    ON usage.beneficiary_id = all_beneficiaries.beneficiary_id
 WHERE beneficiary.beneficiary_id = all_beneficiaries.beneficiary_id;

CREATE OR REPLACE FUNCTION public.prepare_beneficiary_budget(p_beneficiary_id BIGINT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_year INTEGER := EXTRACT(YEAR FROM timezone('Asia/Manila', NOW()))::INTEGER;
    v_budget public.beneficiaries%ROWTYPE;
    v_carryover NUMERIC(10,2);
BEGIN
    SELECT * INTO v_budget
      FROM public.beneficiaries
     WHERE beneficiary_id = p_beneficiary_id
     FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Beneficiary record was not found.';
    END IF;

    IF v_budget.budget_year < v_year THEN
        v_carryover := v_budget.budget_outstanding_amount;
        UPDATE public.beneficiaries
           SET budget_year = v_year,
               annual_budget_amount = 20000,
               budget_used_amount = 0,
               budget_carryover_amount = v_carryover,
               budget_outstanding_amount = 0,
               budget_remaining_amount = 20000,
               eligibility = 'Normal'
         WHERE beneficiary_id = p_beneficiary_id;
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_my_annual_benefit()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_beneficiary public.beneficiaries%ROWTYPE;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'You must be signed in to view your annual benefit.';
    END IF;

    SELECT * INTO v_beneficiary
      FROM public.beneficiaries
     WHERE profile_id = v_user_id
       AND archived_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Your account is not linked to an active beneficiary record.';
    END IF;

    PERFORM public.prepare_beneficiary_budget(v_beneficiary.beneficiary_id);
    SELECT * INTO v_beneficiary
      FROM public.beneficiaries
     WHERE beneficiary_id = v_beneficiary.beneficiary_id;

    RETURN jsonb_build_object(
        'year', v_beneficiary.budget_year,
        'limit', v_beneficiary.annual_budget_amount,
        'used', v_beneficiary.budget_used_amount,
        'remaining', v_beneficiary.budget_remaining_amount,
        'outstanding', v_beneficiary.budget_outstanding_amount,
        'carryover', v_beneficiary.budget_carryover_amount,
        'status', v_beneficiary.eligibility,
        'dispensable', v_beneficiary.budget_remaining_amount
            + GREATEST(300 - v_beneficiary.budget_outstanding_amount, 0)
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_annual_benefit() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_annual_benefit() TO authenticated;
REVOKE ALL ON FUNCTION public.prepare_beneficiary_budget(BIGINT) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.refresh_beneficiary_budgets()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_beneficiary_id BIGINT;
BEGIN
    IF auth.uid() IS NULL OR NOT public.is_current_user_staff() THEN
        RAISE EXCEPTION 'Only signed-in staff can refresh beneficiary budgets.';
    END IF;

    FOR v_beneficiary_id IN
        SELECT beneficiary_id
          FROM public.beneficiaries
         WHERE archived_at IS NULL
         ORDER BY beneficiary_id
    LOOP
        PERFORM public.prepare_beneficiary_budget(v_beneficiary_id);
    END LOOP;
END;
$$;

REVOKE ALL ON FUNCTION public.refresh_beneficiary_budgets() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.refresh_beneficiary_budgets() TO authenticated;
REVOKE ALL ON FUNCTION public.refresh_beneficiary_budget_totals(BIGINT) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.refresh_beneficiary_budget_totals(p_beneficiary_id BIGINT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_budget public.beneficiaries%ROWTYPE;
    v_used NUMERIC(10,2);
    v_remaining NUMERIC(10,2);
    v_outstanding NUMERIC(10,2);
BEGIN
    PERFORM public.prepare_beneficiary_budget(p_beneficiary_id);
    SELECT * INTO v_budget
      FROM public.beneficiaries
     WHERE beneficiary_id = p_beneficiary_id
     FOR UPDATE;

    SELECT COALESCE(SUM(GREATEST(
               item.unit_price * item.quantity - COALESCE(returns.returned_value, 0),
               0
           )), 0)::NUMERIC(10,2)
      INTO v_used
      FROM public.distribution_transactions AS dist
      JOIN public.distribution_items AS item
        ON item.distribution_transaction_id = dist.distribution_transaction_id
      LEFT JOIN LATERAL (
          SELECT SUM(distribution_return.beneficiary_credit) AS returned_value
            FROM public.distribution_returns AS distribution_return
           WHERE distribution_return.distribution_item_id = item.distribution_item_id
      ) AS returns ON TRUE
     WHERE dist.beneficiary_id = p_beneficiary_id
       AND dist.voided_at IS NULL
       AND EXTRACT(YEAR FROM timezone('Asia/Manila', dist.distribution_date))::INTEGER =
           v_budget.budget_year;

    v_remaining := GREATEST(v_budget.annual_budget_amount - v_used, 0);
    v_outstanding := GREATEST(v_used - v_budget.annual_budget_amount, 0);

    UPDATE public.beneficiaries
       SET budget_used_amount = v_used,
           budget_remaining_amount = v_remaining,
           budget_outstanding_amount = v_outstanding,
           eligibility = CASE
               WHEN v_remaining = 0 AND v_outstanding >= 300 THEN 'Not Eligible'
               WHEN v_remaining <= 500 THEN 'Low Budget'
               ELSE 'Normal'
           END
     WHERE beneficiary_id = p_beneficiary_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.refresh_budget_after_return_or_void()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_beneficiary_id BIGINT;
BEGIN
    IF TG_TABLE_NAME = 'distribution_returns' THEN
        SELECT dist.beneficiary_id
          INTO v_beneficiary_id
          FROM public.distribution_transactions AS dist
         WHERE dist.distribution_transaction_id = NEW.distribution_transaction_id;
    ELSE
        v_beneficiary_id := NEW.beneficiary_id;
    END IF;

    PERFORM public.refresh_beneficiary_budget_totals(v_beneficiary_id);
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS refresh_budget_after_distribution_return ON public.distribution_returns;
CREATE TRIGGER refresh_budget_after_distribution_return
    AFTER INSERT ON public.distribution_returns
    FOR EACH ROW EXECUTE FUNCTION public.refresh_budget_after_return_or_void();

DROP TRIGGER IF EXISTS refresh_budget_after_distribution_void ON public.distribution_transactions;
CREATE TRIGGER refresh_budget_after_distribution_void
    AFTER UPDATE OF voided_at ON public.distribution_transactions
    FOR EACH ROW
    WHEN (OLD.voided_at IS DISTINCT FROM NEW.voided_at)
    EXECUTE FUNCTION public.refresh_budget_after_return_or_void();

UPDATE public.medicine_requests
   SET budget_reserved = FALSE
 WHERE budget_reserved;

CREATE OR REPLACE FUNCTION public.submit_medicine_request_multi(
    p_medicines JSONB,
    p_purpose TEXT,
    p_beneficiary_type TEXT,
    p_prescription_path TEXT
)
RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_profile RECORD;
    v_medicine RECORD;
    v_first_medicine RECORD;
    v_items JSONB := '[]'::JSONB;
    v_request_id BIGINT;
    v_beneficiary_id BIGINT;
    v_item_count INTEGER;
    v_seen_count INTEGER := 0;
    v_year INTEGER := EXTRACT(YEAR FROM timezone('Asia/Manila', NOW()))::INTEGER;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'You must be signed in to submit a medicine request.';
    END IF;

    SELECT profile.fname, profile.mname, profile.lname, LOWER(profile.role) AS role
      INTO v_profile
      FROM public.profiles AS profile
     WHERE profile.id = v_user_id;

    IF v_profile.role IS DISTINCT FROM 'beneficiary' THEN
        RAISE EXCEPTION 'Only beneficiary accounts can submit medicine requests.';
    END IF;

    SELECT beneficiary.beneficiary_id
      INTO v_beneficiary_id
      FROM public.beneficiaries AS beneficiary
     WHERE beneficiary.profile_id = v_user_id
       AND beneficiary.archived_at IS NULL;
    IF v_beneficiary_id IS NULL THEN
        RAISE EXCEPTION 'Your beneficiary account must be linked to an active beneficiary record before requesting medicines.';
    END IF;
    PERFORM public.prepare_beneficiary_budget(v_beneficiary_id);
    IF EXISTS (
        SELECT 1 FROM public.beneficiaries
         WHERE beneficiary_id = v_beneficiary_id
           AND eligibility = 'Not Eligible'
    ) THEN
        RAISE EXCEPTION 'Your annual budget and outstanding balance limit have been reached.';
    END IF;

    IF p_beneficiary_type IS NULL
       OR p_beneficiary_type NOT IN ('Senior Citizen', 'PWD', 'General') THEN
        RAISE EXCEPTION 'Choose a valid beneficiary type.';
    END IF;

    IF p_purpose IS NULL OR NOT EXISTS (
        SELECT 1 FROM public.distribution_purposes
         WHERE LOWER(purpose_name) = LOWER(BTRIM(p_purpose))
    ) THEN
        RAISE EXCEPTION 'Choose a valid medicine request purpose.';
    END IF;

    IF p_medicines IS NULL OR jsonb_typeof(p_medicines) <> 'array'
       OR jsonb_array_length(p_medicines) = 0 THEN
        RAISE EXCEPTION 'Select at least one medicine.';
    END IF;

    SELECT COUNT(*)
      INTO v_item_count
      FROM jsonb_to_recordset(p_medicines) AS item(medicine_id UUID, quantity INTEGER);

    IF EXISTS (
        SELECT 1
          FROM jsonb_to_recordset(p_medicines) AS item(medicine_id UUID, quantity INTEGER)
         WHERE item.medicine_id IS NULL OR item.quantity IS NULL OR item.quantity < 1
    ) OR v_item_count <> (
        SELECT COUNT(DISTINCT item.medicine_id)
          FROM jsonb_to_recordset(p_medicines) AS item(medicine_id UUID, quantity INTEGER)
    ) THEN
        RAISE EXCEPTION 'Each medicine must be selected once with a positive quantity.';
    END IF;

    IF NULLIF(BTRIM(CONCAT_WS(' ', v_profile.fname, v_profile.mname, v_profile.lname)), '') IS NULL THEN
        RAISE EXCEPTION 'Your profile must include your name before submitting a request.';
    END IF;

    IF p_prescription_path IS NULL
       OR split_part(p_prescription_path, '/', 1) <> v_user_id::TEXT
       OR p_prescription_path LIKE '%..%'
       OR NOT EXISTS (
            SELECT 1 FROM storage.objects AS object
             WHERE object.bucket_id = 'medicine-prescriptions'
               AND object.name = p_prescription_path
       ) THEN
        RAISE EXCEPTION 'Upload a valid prescription before submitting.';
    END IF;

    FOR v_medicine IN
        SELECT medicine.id,
               medicine.medicine_name,
               medicine.dosage,
               medicine.unit,
               medicine.price,
               medicine.quantity AS current_stock,
               requested.quantity AS requested_quantity
          FROM jsonb_to_recordset(p_medicines) AS requested(medicine_id UUID, quantity INTEGER)
          JOIN public.medicines AS medicine ON medicine.id = requested.medicine_id
         WHERE medicine.archived_at IS NULL
         ORDER BY medicine.id
         FOR UPDATE OF medicine
    LOOP
        v_seen_count := v_seen_count + 1;
        IF v_medicine.current_stock < v_medicine.requested_quantity THEN
            RAISE EXCEPTION 'Requested quantity exceeds available stock for % (available: %).',
                v_medicine.medicine_name, v_medicine.current_stock;
        END IF;

        IF v_seen_count = 1 THEN
            v_first_medicine := v_medicine;
        END IF;

        v_items := v_items || jsonb_build_array(jsonb_build_object(
            'medicine_id', v_medicine.id,
            'medicine_name', v_medicine.medicine_name,
            'medicine_dosage', v_medicine.dosage,
            'medicine_unit', v_medicine.unit,
            'quantity', v_medicine.requested_quantity,
            'unit_price', v_medicine.price
        ));
    END LOOP;

    IF v_seen_count <> v_item_count THEN
        RAISE EXCEPTION 'One or more selected medicines are unavailable.';
    END IF;

    INSERT INTO public.medicine_requests (
        requester_id, beneficiary_name, beneficiary_type, medicine_id, medicine_name,
        medicine_dosage, medicine_unit, quantity, purpose, prescription_path,
        budget_reserved, benefit_year
    )
    VALUES (
        v_user_id,
        BTRIM(CONCAT_WS(' ', v_profile.fname, v_profile.mname, v_profile.lname)),
        p_beneficiary_type,
        v_first_medicine.id,
        v_first_medicine.medicine_name,
        v_first_medicine.dosage,
        v_first_medicine.unit,
        v_first_medicine.requested_quantity,
        BTRIM(p_purpose),
        p_prescription_path,
        FALSE,
        v_year
    )
    RETURNING request_id INTO v_request_id;

    INSERT INTO public.medicine_request_items (
        request_id, medicine_id, medicine_name, medicine_dosage, medicine_unit, quantity, unit_price
    )
    SELECT v_request_id, item.medicine_id, item.medicine_name, item.medicine_dosage,
           item.medicine_unit, item.quantity, item.unit_price
      FROM jsonb_to_recordset(v_items) AS item(
          medicine_id UUID, medicine_name TEXT, medicine_dosage TEXT,
          medicine_unit TEXT, quantity INTEGER, unit_price NUMERIC
      );

    RETURN v_request_id;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_medicine_request_multi(JSONB, TEXT, TEXT, TEXT)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_medicine_request_multi(JSONB, TEXT, TEXT, TEXT)
    TO authenticated;

CREATE OR REPLACE FUNCTION public.dispense_distribution_workflow(
    p_beneficiary_id BIGINT,
    p_distribution_date TIMESTAMPTZ,
    p_purpose TEXT,
    p_items JSONB,
    p_remarks TEXT DEFAULT NULL,
    p_medicine_request_id BIGINT DEFAULT NULL,
    p_dispenser_id UUID DEFAULT NULL,
    p_dispenser_name TEXT DEFAULT NULL,
    p_dispenser_role TEXT DEFAULT NULL
)
RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_distribution_date TIMESTAMPTZ := clock_timestamp();
    v_dispenser public.profiles%ROWTYPE;
    v_dispenser_name TEXT;
    v_dispenser_role TEXT;
    v_beneficiary RECORD;
    v_request public.medicine_requests%ROWTYPE;
    v_expected_count INTEGER;
    v_actual_count INTEGER;
    v_total NUMERIC(10,2) := 0;
    v_year INTEGER;
    v_transaction_id BIGINT;
    v_new_used NUMERIC(10,2);
    v_new_outstanding NUMERIC(10,2);
    v_updated_count INTEGER;
BEGIN
    IF v_user_id IS NULL OR NOT public.is_current_user_staff() THEN
        RAISE EXCEPTION 'Only signed-in staff can dispense medicines.';
    END IF;
    IF p_dispenser_id IS NOT NULL AND p_dispenser_id IS DISTINCT FROM v_user_id THEN
        RAISE EXCEPTION 'The dispenser must be the signed-in user.';
    END IF;

    SELECT * INTO v_dispenser
      FROM public.profiles
     WHERE id = v_user_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'The signed-in staff profile could not be found.';
    END IF;

    v_dispenser_name := COALESCE(NULLIF(BTRIM(CONCAT_WS(' ',
        NULLIF(BTRIM(v_dispenser.fname), ''),
        NULLIF(BTRIM(v_dispenser.mname), ''),
        NULLIF(BTRIM(v_dispenser.lname), '')
    )), ''), 'Unknown User');
    v_dispenser_role := REPLACE(COALESCE(NULLIF(BTRIM(v_dispenser.role), ''), 'N/A'), '_', ' ');

    IF p_dispenser_name IS NOT NULL AND p_dispenser_name IS DISTINCT FROM v_dispenser_name THEN
        RAISE EXCEPTION 'The dispenser name does not match the signed-in profile.';
    END IF;
    IF p_dispenser_role IS NOT NULL AND p_dispenser_role IS DISTINCT FROM v_dispenser_role THEN
        RAISE EXCEPTION 'The dispenser role does not match the signed-in profile.';
    END IF;

    PERFORM public.prepare_beneficiary_budget(p_beneficiary_id);
    SELECT beneficiary.beneficiary_id, beneficiary.profile_id,
           beneficiary.annual_budget_amount, beneficiary.budget_used_amount,
           beneficiary.budget_remaining_amount, beneficiary.budget_outstanding_amount,
           beneficiary.budget_carryover_amount
      INTO v_beneficiary
      FROM public.beneficiaries AS beneficiary
     WHERE beneficiary.beneficiary_id = p_beneficiary_id
       AND beneficiary.archived_at IS NULL
     FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Choose an active beneficiary.';
    END IF;

    IF p_medicine_request_id IS NOT NULL THEN
        SELECT * INTO v_request
          FROM public.medicine_requests
         WHERE request_id = p_medicine_request_id
         FOR UPDATE;
        IF NOT FOUND OR v_request.status NOT IN ('approved', 'ready_to_dispense') THEN
            RAISE EXCEPTION 'Only approved requests can be dispensed.';
        END IF;
        IF v_beneficiary.profile_id IS DISTINCT FROM v_request.requester_id THEN
            RAISE EXCEPTION 'The selected beneficiary does not own this request.';
        END IF;

        SELECT COUNT(*) INTO v_expected_count
          FROM public.medicine_request_items AS item
         WHERE item.request_id = v_request.request_id;
        SELECT COUNT(*) INTO v_actual_count
          FROM jsonb_to_recordset(p_items) AS requested(medicine_id UUID, quantity INTEGER);
        IF v_expected_count <> v_actual_count OR EXISTS (
            SELECT 1
              FROM public.medicine_request_items AS requested
              FULL JOIN jsonb_to_recordset(p_items) AS supplied(medicine_id UUID, quantity INTEGER)
                ON supplied.medicine_id = requested.medicine_id
             WHERE requested.request_id = v_request.request_id
               AND (supplied.medicine_id IS NULL OR supplied.quantity IS DISTINCT FROM requested.quantity)
        ) OR EXISTS (
            SELECT 1
              FROM jsonb_to_recordset(p_items) AS supplied(medicine_id UUID, quantity INTEGER)
             WHERE NOT EXISTS (
                 SELECT 1 FROM public.medicine_request_items AS requested
                  WHERE requested.request_id = v_request.request_id
                    AND requested.medicine_id = supplied.medicine_id
             )
        ) THEN
            RAISE EXCEPTION 'Dispensing quantities must match the approved request.';
        END IF;

        SELECT COALESCE(SUM(item.unit_price * item.quantity), 0)
          INTO v_total
          FROM public.medicine_request_items AS item
         WHERE item.request_id = v_request.request_id;
    ELSE
        SELECT COALESCE(SUM(medicine.price * requested.quantity), 0)
          INTO v_total
          FROM jsonb_to_recordset(p_items) AS requested(medicine_id UUID, quantity INTEGER)
          JOIN public.medicines AS medicine
            ON medicine.id = requested.medicine_id
           AND medicine.archived_at IS NULL;
    END IF;

    IF v_total > v_beneficiary.budget_remaining_amount
        + GREATEST(300 - v_beneficiary.budget_outstanding_amount, 0) THEN
        RAISE EXCEPTION 'This dispensing exceeds the remaining budget and ₱300 outstanding balance limit. Remaining budget: ₱%; outstanding balance: ₱%.',
            v_beneficiary.budget_remaining_amount,
            v_beneficiary.budget_outstanding_amount;
    END IF;

    v_year := EXTRACT(YEAR FROM timezone('Asia/Manila', v_distribution_date))::INTEGER;
    IF v_year <> v_beneficiary.budget_year THEN
        RAISE EXCEPTION 'Dispensing date must be in the beneficiary''s current budget year.';
    END IF;

    v_transaction_id := public.dispense_distribution(
        p_beneficiary_id, v_distribution_date, p_purpose, p_items, p_remarks
    );

    UPDATE public.distribution_transactions
       SET dispensed_by_name = v_dispenser_name,
           dispensed_by_role = v_dispenser_role,
           total_value = v_total
     WHERE distribution_transaction_id = v_transaction_id;

    IF p_medicine_request_id IS NOT NULL THEN
        UPDATE public.distribution_items AS distribution_item
           SET unit_price = requested.unit_price
          FROM public.medicine_request_items AS requested
         WHERE distribution_item.distribution_transaction_id = v_transaction_id
           AND requested.request_id = p_medicine_request_id
           AND requested.medicine_id = distribution_item.medicine_id;

        UPDATE public.distribution_transactions
           SET medicine_request_id = p_medicine_request_id
         WHERE distribution_transaction_id = v_transaction_id;

        UPDATE public.medicine_requests
           SET status = 'completed',
               fulfilled_at = NOW(),
               budget_reserved = FALSE
         WHERE request_id = p_medicine_request_id;
        GET DIAGNOSTICS v_updated_count = ROW_COUNT;
        IF v_updated_count <> 1 THEN
            RAISE EXCEPTION 'The medicine request could not be marked completed.';
        END IF;
    ELSE
        UPDATE public.distribution_items AS distribution_item
           SET unit_price = medicine.price
          FROM public.medicines AS medicine
         WHERE distribution_item.distribution_transaction_id = v_transaction_id
           AND medicine.id = distribution_item.medicine_id;
    END IF;

    v_new_used := v_beneficiary.budget_used_amount + v_total;
    v_new_outstanding := GREATEST(
        v_new_used - v_beneficiary.annual_budget_amount,
        0
    );
    IF v_new_outstanding > 300 THEN
        RAISE EXCEPTION 'This dispensing exceeds the ₱300 outstanding balance limit.';
    END IF;

    UPDATE public.beneficiaries
       SET budget_used_amount = v_new_used,
           budget_remaining_amount = GREATEST(
           annual_budget_amount - v_new_used,
               0
           ),
           budget_outstanding_amount = v_new_outstanding,
           eligibility = CASE
               WHEN v_new_outstanding >= 300
                   AND v_new_used >= annual_budget_amount
                   THEN 'Not Eligible'
               WHEN annual_budget_amount - v_new_used <= 500
                   THEN 'Low Budget'
               ELSE 'Normal'
           END
     WHERE beneficiary_id = p_beneficiary_id;

    RETURN v_transaction_id;
END;
$$;

REVOKE ALL ON FUNCTION public.dispense_distribution_workflow(BIGINT, TIMESTAMPTZ, TEXT, JSONB, TEXT, BIGINT, UUID, TEXT, TEXT)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.dispense_distribution_workflow(BIGINT, TIMESTAMPTZ, TEXT, JSONB, TEXT, BIGINT, UUID, TEXT, TEXT)
    TO authenticated;
REVOKE EXECUTE ON FUNCTION public.dispense_distribution(BIGINT, TIMESTAMPTZ, TEXT, JSONB, TEXT)
    FROM authenticated;

REVOKE INSERT, UPDATE ON public.distribution_transactions, public.distribution_items
    FROM authenticated;
REVOKE ALL ON FUNCTION public.refresh_budget_after_return_or_void() FROM PUBLIC, anon, authenticated;
