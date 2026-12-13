CREATE TABLE IF NOT EXISTS public.system_beneficiary_budget_settings (
    singleton BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (singleton),
    annual_beneficiary_budget NUMERIC(10,2) NOT NULL DEFAULT 20000
        CHECK (annual_beneficiary_budget >= 0),
    budget_threshold NUMERIC(10,2) NOT NULL DEFAULT 300
        CHECK (budget_threshold >= 0),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.system_beneficiary_budget_settings (singleton)
VALUES (TRUE)
ON CONFLICT (singleton) DO NOTHING;

ALTER TABLE public.system_beneficiary_budget_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view beneficiary budget settings"
    ON public.system_beneficiary_budget_settings;
CREATE POLICY "Authenticated users can view beneficiary budget settings"
    ON public.system_beneficiary_budget_settings
    FOR SELECT TO authenticated
    USING (TRUE);

DROP POLICY IF EXISTS "Staff can manage beneficiary budget settings"
    ON public.system_beneficiary_budget_settings;
CREATE POLICY "Staff can manage beneficiary budget settings"
    ON public.system_beneficiary_budget_settings
    FOR ALL TO authenticated
    USING (public.is_current_user_staff())
    WITH CHECK (public.is_current_user_staff());

GRANT SELECT, INSERT, UPDATE ON public.system_beneficiary_budget_settings TO authenticated;
