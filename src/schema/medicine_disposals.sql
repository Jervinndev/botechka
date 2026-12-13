ALTER TABLE public.medicines
    ADD COLUMN IF NOT EXISTS brand_name TEXT;

ALTER TABLE public.medicine_batches
    ADD COLUMN IF NOT EXISTS disposed_quantity INTEGER NOT NULL DEFAULT 0
        CHECK (disposed_quantity >= 0),
    ADD COLUMN IF NOT EXISTS disposed_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS disposed_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS disposed_by_name TEXT,
    ADD COLUMN IF NOT EXISTS disposed_by_role TEXT,
    ADD COLUMN IF NOT EXISTS disposal_reason TEXT;

CREATE TABLE IF NOT EXISTS public.medicine_disposals (
    disposal_id BIGSERIAL PRIMARY KEY,
    medicine_batch_id UUID NOT NULL REFERENCES public.medicine_batches(id) ON DELETE RESTRICT,
    medicine_id UUID NOT NULL REFERENCES public.medicines(id) ON DELETE RESTRICT,
    medicine_name TEXT NOT NULL,
    brand_name TEXT,
    batch_number TEXT NOT NULL,
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    expiration_date DATE NOT NULL,
    reason TEXT NOT NULL,
    disposed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    processed_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    processed_by_name TEXT NOT NULL,
    processed_by_role TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS medicine_disposals_batch_idx
    ON public.medicine_disposals (medicine_batch_id, disposed_at DESC);
CREATE INDEX IF NOT EXISTS medicine_disposals_disposed_at_idx
    ON public.medicine_disposals (disposed_at DESC);

ALTER TABLE public.medicine_disposals ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Staff can view medicine disposals" ON public.medicine_disposals;
CREATE POLICY "Staff can view medicine disposals"
    ON public.medicine_disposals
    FOR SELECT TO authenticated
    USING (public.is_current_user_staff());

GRANT SELECT ON public.medicine_disposals TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.medicine_disposals_disposal_id_seq TO authenticated;

CREATE OR REPLACE FUNCTION public.create_medicine_with_batch(p_medicine JSONB)
RETURNS SETOF public.medicines
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
DECLARE
    saved_medicine public.medicines%ROWTYPE;
BEGIN
    INSERT INTO public.medicines (
        medicine_id,
        medicine_name,
        brand_name,
        category,
        quantity,
        price,
        restock_level,
        dosage,
        unit,
        batch_number,
        supplier,
        manufacturing_date,
        expiration_date,
        image_url
    )
    VALUES (
        p_medicine ->> 'medicine_id',
        p_medicine ->> 'medicine_name',
        NULLIF(BTRIM(p_medicine ->> 'brand_name'), ''),
        p_medicine ->> 'category',
        (p_medicine ->> 'quantity')::INTEGER,
        COALESCE((p_medicine ->> 'price')::NUMERIC, 0),
        COALESCE((p_medicine ->> 'restock_level')::INTEGER, 10),
        p_medicine ->> 'dosage',
        p_medicine ->> 'unit',
        p_medicine ->> 'batch_number',
        p_medicine ->> 'supplier',
        (p_medicine ->> 'manufacturing_date')::DATE,
        (p_medicine ->> 'expiration_date')::DATE,
        p_medicine ->> 'image_url'
    )
    RETURNING * INTO saved_medicine;

    INSERT INTO public.medicine_batches (
        medicine_id,
        batch_number,
        quantity,
        supplier,
        manufacturing_date,
        expiration_date,
        image_url
    )
    VALUES (
        saved_medicine.id,
        saved_medicine.batch_number,
        saved_medicine.quantity,
        saved_medicine.supplier,
        saved_medicine.manufacturing_date,
        saved_medicine.expiration_date,
        saved_medicine.image_url
    );

    RETURN NEXT saved_medicine;
END;
$$;

CREATE OR REPLACE FUNCTION public.dispose_expired_medicine_batch(
    p_batch_id UUID,
    p_reason TEXT
)
RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_profile public.profiles%ROWTYPE;
    v_medicine public.medicines%ROWTYPE;
    v_batch public.medicine_batches%ROWTYPE;
    v_medicine_id UUID;
    v_reason TEXT := NULLIF(BTRIM(p_reason), '');
    v_today DATE := (clock_timestamp() AT TIME ZONE 'Asia/Manila')::DATE;
    v_disposal_id BIGINT;
BEGIN
    IF v_user_id IS NULL OR NOT public.is_current_user_staff() THEN
        RAISE EXCEPTION 'Only signed-in staff can dispose medicine batches.';
    END IF;
    IF p_batch_id IS NULL OR v_reason IS NULL OR LENGTH(v_reason) > 1000 THEN
        RAISE EXCEPTION 'A batch and disposal reason of 1000 characters or fewer are required.';
    END IF;

    SELECT medicine_id INTO v_medicine_id
      FROM public.medicine_batches
     WHERE id = p_batch_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Medicine batch was not found.';
    END IF;

    SELECT * INTO v_medicine
      FROM public.medicines
     WHERE id = v_medicine_id
     FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Medicine record was not found.';
    END IF;

    SELECT * INTO v_batch
      FROM public.medicine_batches
     WHERE id = p_batch_id
     FOR UPDATE;
    IF NOT FOUND OR LOWER(COALESCE(v_batch.status, '')) = 'disposed' THEN
        RAISE EXCEPTION 'This batch has already been disposed or no longer exists.';
    END IF;
    IF v_batch.expiration_date >= v_today THEN
        RAISE EXCEPTION 'Only batches with a passed expiration date can be disposed.';
    END IF;
    IF v_batch.quantity <= 0 THEN
        RAISE EXCEPTION 'This expired batch has no remaining quantity to dispose.';
    END IF;

    SELECT * INTO v_profile
      FROM public.profiles
     WHERE id = v_user_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'The signed-in staff profile could not be found.';
    END IF;

    INSERT INTO public.medicine_disposals (
        medicine_batch_id,
        medicine_id,
        medicine_name,
        brand_name,
        batch_number,
        quantity,
        expiration_date,
        reason,
        processed_by,
        processed_by_name,
        processed_by_role
    )
    VALUES (
        v_batch.id,
        v_medicine.id,
        v_medicine.medicine_name,
        v_medicine.brand_name,
        v_batch.batch_number,
        v_batch.quantity,
        v_batch.expiration_date,
        v_reason,
        v_user_id,
        COALESCE(NULLIF(BTRIM(CONCAT_WS(' ',
            NULLIF(BTRIM(v_profile.fname), ''),
            NULLIF(BTRIM(v_profile.mname), ''),
            NULLIF(BTRIM(v_profile.lname), '')
        )), ''), v_profile.email, 'Unknown user'),
        COALESCE(v_profile.role, 'N/A')
    )
    RETURNING disposal_id INTO v_disposal_id;

    UPDATE public.medicine_batches
       SET quantity = 0,
           status = 'Disposed',
           disposed_quantity = v_batch.quantity,
           disposed_at = NOW(),
           disposed_by = v_user_id,
           disposed_by_name = COALESCE(NULLIF(BTRIM(CONCAT_WS(' ',
               NULLIF(BTRIM(v_profile.fname), ''),
               NULLIF(BTRIM(v_profile.mname), ''),
               NULLIF(BTRIM(v_profile.lname), '')
           )), ''), v_profile.email, 'Unknown user'),
           disposed_by_role = COALESCE(v_profile.role, 'N/A'),
           disposal_reason = v_reason
     WHERE id = v_batch.id;

    UPDATE public.medicines
       SET quantity = GREATEST(quantity - v_batch.quantity, 0)
     WHERE id = v_medicine.id;

    RETURN v_disposal_id;
END;
$$;

REVOKE ALL ON FUNCTION public.dispose_expired_medicine_batch(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.dispose_expired_medicine_batch(UUID, TEXT) TO authenticated;
REVOKE ALL ON FUNCTION public.create_medicine_with_batch(JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_medicine_with_batch(JSONB) TO authenticated;

CREATE TABLE IF NOT EXISTS public.distribution_item_batch_allocations (
    distribution_item_id BIGINT NOT NULL
        REFERENCES public.distribution_items(distribution_item_id) ON DELETE CASCADE,
    medicine_batch_id UUID NOT NULL
        REFERENCES public.medicine_batches(id) ON DELETE RESTRICT,
    allocated_quantity INTEGER NOT NULL CHECK (allocated_quantity > 0),
    restored_quantity INTEGER NOT NULL DEFAULT 0
        CHECK (restored_quantity >= 0 AND restored_quantity <= allocated_quantity),
    PRIMARY KEY (distribution_item_id, medicine_batch_id)
);

ALTER TABLE public.distribution_item_batch_allocations ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.allocate_distribution_item_batches(
    p_distribution_item_id BIGINT,
    p_medicine_id UUID,
    p_quantity INTEGER
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_batch RECORD;
    v_remaining INTEGER := p_quantity;
    v_allocated INTEGER;
    v_today DATE := (clock_timestamp() AT TIME ZONE 'Asia/Manila')::DATE;
BEGIN
    FOR v_batch IN
        SELECT id, quantity
          FROM public.medicine_batches
         WHERE medicine_id = p_medicine_id
           AND quantity > 0
           AND expiration_date >= v_today
           AND LOWER(COALESCE(status, 'available')) NOT IN ('disposed', 'archived')
         ORDER BY expiration_date, created_at, id
         FOR UPDATE
    LOOP
        EXIT WHEN v_remaining = 0;
        v_allocated := LEAST(v_remaining, v_batch.quantity);

        UPDATE public.medicine_batches
           SET quantity = quantity - v_allocated
         WHERE id = v_batch.id;

        INSERT INTO public.distribution_item_batch_allocations (
            distribution_item_id, medicine_batch_id, allocated_quantity
        )
        VALUES (p_distribution_item_id, v_batch.id, v_allocated);

        v_remaining := v_remaining - v_allocated;
    END LOOP;

    IF v_remaining > 0 THEN
        RAISE EXCEPTION 'The requested quantity exceeds the remaining non-expired batch stock.';
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.restore_distribution_item_batch_stock(
    p_distribution_item_id BIGINT,
    p_quantity INTEGER
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_allocation RECORD;
    v_remaining INTEGER := p_quantity;
    v_restore INTEGER;
    v_medicine_id UUID;
    v_batch_id UUID;
    v_today DATE := (clock_timestamp() AT TIME ZONE 'Asia/Manila')::DATE;
BEGIN
    IF p_quantity IS NULL OR p_quantity <= 0 THEN
        RETURN;
    END IF;

    FOR v_allocation IN
        SELECT allocation.medicine_batch_id,
               allocation.allocated_quantity - allocation.restored_quantity AS remaining_quantity
          FROM public.distribution_item_batch_allocations AS allocation
         WHERE allocation.distribution_item_id = p_distribution_item_id
           AND allocation.allocated_quantity > allocation.restored_quantity
         ORDER BY allocation.medicine_batch_id
         FOR UPDATE
    LOOP
        EXIT WHEN v_remaining = 0;
        v_restore := LEAST(v_remaining, v_allocation.remaining_quantity);

        UPDATE public.medicine_batches
           SET quantity = quantity + v_restore
         WHERE id = v_allocation.medicine_batch_id
           AND expiration_date >= v_today
           AND LOWER(COALESCE(status, 'available')) NOT IN ('disposed', 'archived');

        UPDATE public.distribution_item_batch_allocations
           SET restored_quantity = restored_quantity + v_restore
         WHERE distribution_item_id = p_distribution_item_id
           AND medicine_batch_id = v_allocation.medicine_batch_id;

        v_remaining := v_remaining - v_restore;
    END LOOP;

    IF v_remaining > 0 AND NOT EXISTS (
        SELECT 1
          FROM public.distribution_item_batch_allocations
         WHERE distribution_item_id = p_distribution_item_id
    ) THEN
        SELECT medicine_id INTO v_medicine_id
          FROM public.distribution_items
         WHERE distribution_item_id = p_distribution_item_id;

        SELECT id INTO v_batch_id
          FROM public.medicine_batches
         WHERE medicine_id = v_medicine_id
           AND expiration_date >= v_today
           AND LOWER(COALESCE(status, 'available')) NOT IN ('disposed', 'archived')
         ORDER BY expiration_date, created_at, id
         LIMIT 1
         FOR UPDATE;

        IF v_batch_id IS NOT NULL THEN
            UPDATE public.medicine_batches
               SET quantity = quantity + v_remaining
             WHERE id = v_batch_id;
        END IF;
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.allocate_distribution_item_batches(BIGINT, UUID, INTEGER)
    FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.restore_distribution_item_batch_stock(BIGINT, INTEGER)
    FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.sync_returned_distribution_batch_stock()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF NEW.medicine_condition = 'Good' AND NEW.inventory_restored_quantity > 0 THEN
        PERFORM public.restore_distribution_item_batch_stock(
            NEW.distribution_item_id,
            NEW.inventory_restored_quantity
        );
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS sync_returned_distribution_batch_stock ON public.distribution_returns;
CREATE TRIGGER sync_returned_distribution_batch_stock
    AFTER INSERT ON public.distribution_returns
    FOR EACH ROW EXECUTE FUNCTION public.sync_returned_distribution_batch_stock();
REVOKE ALL ON FUNCTION public.sync_returned_distribution_batch_stock() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.sync_voided_distribution_batch_stock()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_item RECORD;
BEGIN
    IF OLD.voided_at IS NULL AND NEW.voided_at IS NOT NULL THEN
        FOR v_item IN
            SELECT item.distribution_item_id,
                   item.quantity - COALESCE((
                       SELECT SUM(returned.quantity)
                         FROM public.distribution_returns AS returned
                        WHERE returned.distribution_item_id = item.distribution_item_id
                   ), 0) AS remaining_quantity
              FROM public.distribution_items AS item
             WHERE item.distribution_transaction_id = NEW.distribution_transaction_id
        LOOP
            PERFORM public.restore_distribution_item_batch_stock(
                v_item.distribution_item_id,
                v_item.remaining_quantity
            );
        END LOOP;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS sync_voided_distribution_batch_stock ON public.distribution_transactions;
CREATE TRIGGER sync_voided_distribution_batch_stock
    AFTER UPDATE OF voided_at ON public.distribution_transactions
    FOR EACH ROW EXECUTE FUNCTION public.sync_voided_distribution_batch_stock();
REVOKE ALL ON FUNCTION public.sync_voided_distribution_batch_stock() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.dispense_distribution(
    p_beneficiary_id BIGINT,
    p_distribution_date TIMESTAMPTZ,
    p_purpose TEXT,
    p_items JSONB,
    p_remarks TEXT DEFAULT NULL
)
RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_role TEXT;
    v_transaction_id BIGINT;
    v_item_count INTEGER;
    v_locked_count INTEGER := 0;
    v_item RECORD;
    v_distribution_item_id BIGINT;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required to dispense medicines.';
    END IF;

    SELECT LOWER(profile.role)
      INTO v_role
      FROM public.profiles AS profile
     WHERE profile.id = v_user_id;

    IF v_role IS NULL OR v_role NOT IN ('personnel', 'admin') THEN
        RAISE EXCEPTION 'You are not authorized to dispense medicines.';
    END IF;
    IF p_beneficiary_id IS NULL OR p_distribution_date IS NULL
       OR NULLIF(BTRIM(p_purpose), '') IS NULL THEN
        RAISE EXCEPTION 'Beneficiary, distribution date, and purpose are required.';
    END IF;
    IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'At least one medicine is required.';
    END IF;

    SELECT COUNT(*) INTO v_item_count
      FROM jsonb_to_recordset(p_items) AS item(medicine_id UUID, quantity INTEGER);

    IF EXISTS (
        SELECT 1
          FROM jsonb_to_recordset(p_items) AS item(medicine_id UUID, quantity INTEGER)
         WHERE item.medicine_id IS NULL OR item.quantity IS NULL OR item.quantity < 1
    ) THEN
        RAISE EXCEPTION 'Medicine IDs and positive integer quantities are required.';
    END IF;
    IF v_item_count <> (
        SELECT COUNT(DISTINCT item.medicine_id)
          FROM jsonb_to_recordset(p_items) AS item(medicine_id UUID, quantity INTEGER)
    ) THEN
        RAISE EXCEPTION 'A medicine may only appear once in a distribution.';
    END IF;

    INSERT INTO public.distribution_transactions (
        beneficiary_id, user_id, distribution_date, purpose, remarks, created_by
    )
    VALUES (
        p_beneficiary_id, v_user_id, p_distribution_date, BTRIM(p_purpose), p_remarks, v_user_id
    )
    RETURNING distribution_transaction_id INTO v_transaction_id;

    FOR v_item IN
        SELECT medicine.id,
               medicine.medicine_name,
               medicine.image_url,
               medicine.unit,
               medicine.quantity AS current_stock,
               requested.quantity AS requested_quantity
          FROM jsonb_to_recordset(p_items) AS requested(medicine_id UUID, quantity INTEGER)
          JOIN public.medicines AS medicine ON medicine.id = requested.medicine_id
         ORDER BY medicine.id
         FOR UPDATE OF medicine
    LOOP
        v_locked_count := v_locked_count + 1;
        IF v_item.current_stock IS NULL OR v_item.current_stock < v_item.requested_quantity THEN
            RAISE EXCEPTION
                'Insufficient Quantity: The quantity entered (%) exceeds the available stock for this medicine (%). Current stock: %.',
                v_item.requested_quantity, v_item.medicine_name, COALESCE(v_item.current_stock, 0);
        END IF;

        INSERT INTO public.distribution_items (
            distribution_transaction_id, medicine_id, medicine_name,
            medicine_image_url, quantity, unit
        )
        VALUES (
            v_transaction_id, v_item.id, v_item.medicine_name,
            v_item.image_url, v_item.requested_quantity, v_item.unit
        )
        RETURNING distribution_item_id INTO v_distribution_item_id;

        PERFORM public.allocate_distribution_item_batches(
            v_distribution_item_id, v_item.id, v_item.requested_quantity
        );

        UPDATE public.medicines
           SET quantity = quantity - v_item.requested_quantity
         WHERE id = v_item.id;
    END LOOP;

    IF v_locked_count <> v_item_count THEN
        RAISE EXCEPTION 'One or more selected medicines no longer exist in inventory.';
    END IF;

    RETURN v_transaction_id;
END;
$$;

REVOKE ALL ON FUNCTION public.dispense_distribution(BIGINT, TIMESTAMPTZ, TEXT, JSONB, TEXT)
    FROM PUBLIC, anon, authenticated;
