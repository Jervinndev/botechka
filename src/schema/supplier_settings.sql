CREATE TABLE IF NOT EXISTS public.suppliers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    supplier_code TEXT NOT NULL UNIQUE,
    company_name TEXT NOT NULL,
    contact_person TEXT,
    contact_number TEXT,
    email TEXT,
    location TEXT,
    supplier_type TEXT NOT NULL DEFAULT 'Private',
    archived_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.suppliers
    ADD COLUMN IF NOT EXISTS archived_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE SEQUENCE IF NOT EXISTS public.suppliers_supplier_code_seq AS BIGINT START WITH 1;

DO $$
DECLARE
    max_supplier_number BIGINT;
    sequence_value BIGINT;
    sequence_called BOOLEAN;
BEGIN
    SELECT MAX((regexp_match(supplier_code, '^SUP-([0-9]{1,18})$'))[1]::BIGINT)
    INTO max_supplier_number
    FROM public.suppliers;

    SELECT last_value, is_called
    INTO sequence_value, sequence_called
    FROM public.suppliers_supplier_code_seq;

    IF max_supplier_number IS NOT NULL
       AND (max_supplier_number > sequence_value
            OR (max_supplier_number = sequence_value AND NOT sequence_called)) THEN
        PERFORM setval('public.suppliers_supplier_code_seq', max_supplier_number, TRUE);
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.generate_supplier_code()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF NEW.supplier_code IS NULL OR BTRIM(NEW.supplier_code) = '' THEN
        NEW.supplier_code := 'SUP-' || LPAD(NEXTVAL('public.suppliers_supplier_code_seq')::TEXT, 4, '0');
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS generate_supplier_code_before_insert ON public.suppliers;
CREATE TRIGGER generate_supplier_code_before_insert
BEFORE INSERT ON public.suppliers
FOR EACH ROW
EXECUTE FUNCTION public.generate_supplier_code();

ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Staff can manage suppliers" ON public.suppliers;
CREATE POLICY "Staff can manage suppliers"
ON public.suppliers
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = (SELECT auth.uid())
          AND LOWER(role) IN ('admin', 'personnel')
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = (SELECT auth.uid())
          AND LOWER(role) IN ('admin', 'personnel')
    )
);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.suppliers TO authenticated;
