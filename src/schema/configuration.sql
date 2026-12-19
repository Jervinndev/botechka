ALTER TABLE public.medicine_dosages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.medicine_units ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.distribution_purposes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admins can read medicine dosages" ON public.medicine_dosages;
CREATE POLICY "Admins can read medicine dosages"
    ON public.medicine_dosages
    FOR SELECT TO authenticated
    USING (public.is_current_user_admin());

DROP POLICY IF EXISTS "Admins can insert medicine dosages" ON public.medicine_dosages;
CREATE POLICY "Admins can insert medicine dosages"
    ON public.medicine_dosages
    FOR INSERT TO authenticated
    WITH CHECK (public.is_current_user_admin());

DROP POLICY IF EXISTS "Admins can update medicine dosages" ON public.medicine_dosages;
CREATE POLICY "Admins can update medicine dosages"
    ON public.medicine_dosages
    FOR UPDATE TO authenticated
    USING (public.is_current_user_admin())
    WITH CHECK (public.is_current_user_admin());

DROP POLICY IF EXISTS "Admins can delete medicine dosages" ON public.medicine_dosages;
CREATE POLICY "Admins can delete medicine dosages"
    ON public.medicine_dosages
    FOR DELETE TO authenticated
    USING (public.is_current_user_admin());

DROP POLICY IF EXISTS "Admins can read medicine units" ON public.medicine_units;
CREATE POLICY "Admins can read medicine units"
    ON public.medicine_units
    FOR SELECT TO authenticated
    USING (public.is_current_user_admin());

DROP POLICY IF EXISTS "Admins can insert medicine units" ON public.medicine_units;
CREATE POLICY "Admins can insert medicine units"
    ON public.medicine_units
    FOR INSERT TO authenticated
    WITH CHECK (public.is_current_user_admin());

DROP POLICY IF EXISTS "Admins can update medicine units" ON public.medicine_units;
CREATE POLICY "Admins can update medicine units"
    ON public.medicine_units
    FOR UPDATE TO authenticated
    USING (public.is_current_user_admin())
    WITH CHECK (public.is_current_user_admin());

DROP POLICY IF EXISTS "Admins can delete medicine units" ON public.medicine_units;
CREATE POLICY "Admins can delete medicine units"
    ON public.medicine_units
    FOR DELETE TO authenticated
    USING (public.is_current_user_admin());

DROP POLICY IF EXISTS "Admins can read distribution purposes" ON public.distribution_purposes;
CREATE POLICY "Admins can read distribution purposes"
    ON public.distribution_purposes
    FOR SELECT TO authenticated
    USING (public.is_current_user_admin());

DROP POLICY IF EXISTS "Admins can insert distribution purposes" ON public.distribution_purposes;
CREATE POLICY "Admins can insert distribution purposes"
    ON public.distribution_purposes
    FOR INSERT TO authenticated
    WITH CHECK (public.is_current_user_admin());

DROP POLICY IF EXISTS "Admins can update distribution purposes" ON public.distribution_purposes;
CREATE POLICY "Admins can update distribution purposes"
    ON public.distribution_purposes
    FOR UPDATE TO authenticated
    USING (public.is_current_user_admin())
    WITH CHECK (public.is_current_user_admin());

DROP POLICY IF EXISTS "Admins can delete distribution purposes" ON public.distribution_purposes;
CREATE POLICY "Admins can delete distribution purposes"
    ON public.distribution_purposes
    FOR DELETE TO authenticated
    USING (public.is_current_user_admin());

GRANT SELECT, INSERT, UPDATE, DELETE ON public.medicine_dosages TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.medicine_units TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.distribution_purposes TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.distribution_purposes_purpose_id_seq TO authenticated;
