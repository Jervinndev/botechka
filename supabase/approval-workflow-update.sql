ALTER TABLE public.medicine_requests
    ADD COLUMN IF NOT EXISTS pickup_date DATE,
    ADD COLUMN IF NOT EXISTS pickup_time TIME;

ALTER TABLE public.medicine_request_items
    ADD COLUMN IF NOT EXISTS requested_quantity INTEGER,
    ADD COLUMN IF NOT EXISTS approved_quantity INTEGER,
    ADD COLUMN IF NOT EXISTS change_status TEXT,
    ADD COLUMN IF NOT EXISTS original_medicine_id UUID REFERENCES public.medicines(id) ON DELETE RESTRICT,
    ADD COLUMN IF NOT EXISTS original_medicine_name TEXT;

UPDATE public.medicine_request_items
   SET requested_quantity = COALESCE(requested_quantity, quantity),
       approved_quantity = COALESCE(approved_quantity, quantity),
       change_status = COALESCE(change_status, 'unchanged'),
       original_medicine_id = COALESCE(original_medicine_id, medicine_id),
       original_medicine_name = COALESCE(original_medicine_name, medicine_name)
 WHERE requested_quantity IS NULL
    OR approved_quantity IS NULL
    OR change_status IS NULL
    OR original_medicine_id IS NULL
    OR original_medicine_name IS NULL;

ALTER TABLE public.medicine_request_items
    ALTER COLUMN requested_quantity SET NOT NULL,
    ALTER COLUMN approved_quantity SET NOT NULL,
    ALTER COLUMN change_status SET NOT NULL;

ALTER TABLE public.medicine_request_items
    DROP CONSTRAINT IF EXISTS medicine_request_items_change_status_check,
    ADD CONSTRAINT medicine_request_items_change_status_check
        CHECK (change_status IN ('unchanged', 'quantity_adjusted', 'replaced', 'added', 'removed'));

ALTER TABLE public.medicine_request_items
    DROP CONSTRAINT IF EXISTS medicine_request_items_requested_quantity_check,
    ADD CONSTRAINT medicine_request_items_requested_quantity_check
        CHECK (requested_quantity > 0);

ALTER TABLE public.medicine_request_items
    DROP CONSTRAINT IF EXISTS medicine_request_items_approved_quantity_check,
    ADD CONSTRAINT medicine_request_items_approved_quantity_check
        CHECK (approved_quantity >= 0);

CREATE OR REPLACE FUNCTION public.review_medicine_request(
    p_request_id BIGINT,
    p_status TEXT,
    p_rejection_reason_code TEXT DEFAULT NULL,
    p_rejection_reason_other TEXT DEFAULT NULL,
    p_pickup_instructions TEXT DEFAULT NULL,
    p_pickup_date DATE DEFAULT NULL,
    p_pickup_time TEXT DEFAULT NULL,
    p_items JSONB DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_request public.medicine_requests%ROWTYPE;
    v_reason TEXT;
    v_item JSONB;
    v_medicine public.medicines%ROWTYPE;
    v_status TEXT;
    v_requested INTEGER;
    v_approved INTEGER;
    v_original_id UUID;
    v_original_name TEXT;
BEGIN
    IF v_user_id IS NULL OR NOT public.is_current_user_staff() THEN
        RAISE EXCEPTION 'Only signed-in staff can review medicine requests.';
    END IF;
    IF p_status IS NULL OR p_status NOT IN ('approved', 'rejected') THEN
        RAISE EXCEPTION 'Choose approve or reject.';
    END IF;

    SELECT * INTO v_request
      FROM public.medicine_requests
     WHERE request_id = p_request_id
     FOR UPDATE;

    IF NOT FOUND OR v_request.status <> 'pending' THEN
        RAISE EXCEPTION 'This request has already been reviewed or is no longer available.';
    END IF;

    IF p_status = 'rejected' THEN
        IF p_rejection_reason_code IS NULL OR p_rejection_reason_code NOT IN (
            'Incomplete or invalid prescription',
            'Request does not meet eligibility criteria',
            'Requested quantity exceeds allowable limit',
            'Medicine unavailable',
            'Duplicate request',
            'Others'
        ) THEN
            RAISE EXCEPTION 'Choose a predefined rejection reason.';
        END IF;
        IF p_rejection_reason_code = 'Others'
           AND NULLIF(BTRIM(p_rejection_reason_other), '') IS NULL THEN
            RAISE EXCEPTION 'Enter an explanation for Other.';
        END IF;

        v_reason := CASE
            WHEN p_rejection_reason_code = 'Others'
                THEN 'Others: ' || BTRIM(p_rejection_reason_other)
            ELSE p_rejection_reason_code
        END;

        UPDATE public.medicine_requests
           SET status = 'rejected',
               reviewed_at = NOW(),
               reviewed_by = v_user_id,
               rejection_reason_code = p_rejection_reason_code,
               rejection_reason_other = CASE WHEN p_rejection_reason_code = 'Others'
                   THEN BTRIM(p_rejection_reason_other) ELSE NULL END,
               rejection_reason = v_reason,
               pickup_instructions = NULL,
               pickup_date = NULL,
               pickup_time = NULL,
               budget_reserved = FALSE
         WHERE request_id = p_request_id;
        RETURN;
    END IF;

    IF p_pickup_date IS NULL OR p_pickup_date < CURRENT_DATE THEN
        RAISE EXCEPTION 'Pickup date cannot be in the past.';
    END IF;
    IF EXTRACT(ISODOW FROM p_pickup_date) IN (6, 7) THEN
        RAISE EXCEPTION 'Pickup date cannot fall on a weekend.';
    END IF;
    IF p_pickup_time IS NULL
       OR p_pickup_time::TIME < TIME '08:00'
       OR p_pickup_time::TIME > TIME '16:00' THEN
        RAISE EXCEPTION 'Pickup time must be within operating hours.';
    END IF;
    IF p_items IS NULL OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'The approved medicine list cannot be empty.';
    END IF;

    DELETE FROM public.medicine_request_items
     WHERE request_id = p_request_id;

    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items)
    LOOP
        v_status := COALESCE(v_item->>'status', 'unchanged');
        v_requested := NULLIF(v_item->>'requested_quantity', '')::INTEGER;
        v_approved := NULLIF(v_item->>'approved_quantity', '')::INTEGER;
        v_original_id := NULLIF(v_item->>'original_medicine_id', '')::UUID;
        v_original_name := NULLIF(BTRIM(v_item->>'original_medicine_name'), '');

        IF v_status NOT IN ('unchanged', 'quantity_adjusted', 'replaced', 'added', 'removed') THEN
            RAISE EXCEPTION 'Invalid medicine change status.';
        END IF;
        IF v_status <> 'removed' THEN
            IF v_approved IS NULL OR v_approved < 1 THEN
                RAISE EXCEPTION 'Approved quantities must be at least one.';
            END IF;
            SELECT * INTO v_medicine
              FROM public.medicines
             WHERE id = NULLIF(v_item->>'medicine_id', '')::UUID
               AND COALESCE(quantity, 0) >= v_approved
               AND archived_at IS NULL;
            IF NOT FOUND THEN
                RAISE EXCEPTION 'A selected medicine is unavailable or has insufficient stock.';
            END IF;
        END IF;

        IF v_status IN ('unchanged', 'quantity_adjusted', 'replaced') AND v_requested IS NULL THEN
            v_requested := v_approved;
        END IF;
        IF v_status = 'added' THEN
            v_requested := v_approved;
        END IF;
        IF v_status = 'removed' THEN
            v_requested := GREATEST(COALESCE(v_requested, v_approved, 1), 1);
            v_approved := 0;
            v_original_id := COALESCE(v_original_id, NULLIF(v_item->>'medicine_id', '')::UUID);
            v_original_name := COALESCE(v_original_name, NULLIF(BTRIM(v_item->>'medicine_name'), ''));
        END IF;

        INSERT INTO public.medicine_request_items (
            request_id,
            medicine_id,
            medicine_name,
            medicine_dosage,
            medicine_unit,
            quantity,
            requested_quantity,
            approved_quantity,
            change_status,
            original_medicine_id,
            original_medicine_name,
            unit_price
        )
        SELECT p_request_id,
               COALESCE(medicine.id, v_original_id),
               COALESCE(medicine.medicine_name,
                        v_original_name,
                        NULLIF(BTRIM(v_item->>'medicine_name'), ''),
                        'Removed medicine'),
               medicine.dosage,
               medicine.unit,
               v_approved,
               v_requested,
               v_approved,
               v_status,
               v_original_id,
               v_original_name,
               COALESCE(medicine.price, 0)
          FROM public.medicines AS medicine
         WHERE medicine.id = COALESCE(
                   NULLIF(v_item->>'medicine_id', '')::UUID,
                   v_original_id
               )
            OR (v_status = 'removed' AND NOT EXISTS (
                SELECT 1 FROM public.medicines AS removed_medicine
                 WHERE removed_medicine.id = v_original_id
            ));
    END LOOP;

    UPDATE public.medicine_requests
       SET status = 'approved',
           reviewed_at = NOW(),
           approved_at = NOW(),
           reviewed_by = v_user_id,
           rejection_reason_code = NULL,
           rejection_reason_other = NULL,
           rejection_reason = NULL,
           pickup_instructions = NULLIF(BTRIM(p_pickup_instructions), ''),
           pickup_date = p_pickup_date,
           pickup_time = p_pickup_time::TIME,
           budget_reserved = budget_reserved
     WHERE request_id = p_request_id;
END;
$$;

REVOKE ALL ON FUNCTION public.review_medicine_request(
    BIGINT, TEXT, TEXT, TEXT, TEXT, DATE, TEXT, JSONB
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.review_medicine_request(
    BIGINT, TEXT, TEXT, TEXT, TEXT, DATE, TEXT, JSONB
) TO authenticated;
