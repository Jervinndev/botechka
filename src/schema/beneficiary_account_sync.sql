-- Apply after botechka_complete.sql, or after profile.sql and beneficiaries.sql.
ALTER TABLE public.beneficiaries
    ADD COLUMN IF NOT EXISTS profile_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS user_id UUID;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conname = 'beneficiaries_user_id_fkey'
           AND conrelid = 'public.beneficiaries'::regclass
    ) THEN
        ALTER TABLE public.beneficiaries
            ADD CONSTRAINT beneficiaries_user_id_fkey
            FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conname = 'beneficiaries_user_id_key'
           AND conrelid = 'public.beneficiaries'::regclass
    ) THEN
        ALTER TABLE public.beneficiaries
            ADD CONSTRAINT beneficiaries_user_id_key UNIQUE (user_id);
    END IF;
END;
$$;

ALTER TABLE public.beneficiaries
    ALTER COLUMN suffix DROP NOT NULL,
    ALTER COLUMN beneficiary_type SET DEFAULT 'Regular',
    ALTER COLUMN sex DROP NOT NULL,
    ALTER COLUMN birth_date DROP NOT NULL,
    ALTER COLUMN address DROP NOT NULL,
    ALTER COLUMN registration_date SET DEFAULT CURRENT_DATE,
    ALTER COLUMN eligibility SET DEFAULT 'Pending';

ALTER TABLE public.beneficiaries ENABLE ROW LEVEL SECURITY;

CREATE UNIQUE INDEX IF NOT EXISTS beneficiaries_profile_id_unique
    ON public.beneficiaries (profile_id)
    WHERE profile_id IS NOT NULL;

UPDATE public.beneficiaries
   SET user_id = profile_id
 WHERE user_id IS NULL
   AND profile_id IS NOT NULL;

UPDATE public.beneficiaries
   SET profile_id = user_id
 WHERE profile_id IS NULL
   AND user_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.assign_beneficiary_code()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
    IF NULLIF(BTRIM(NEW.beneficiary_code), '') IS NULL THEN
        NEW.beneficiary_code := 'BEN-' || LPAD(UPPER(TO_HEX(NEW.beneficiary_id)), 6, '0');
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS assign_beneficiary_code ON public.beneficiaries;
CREATE TRIGGER assign_beneficiary_code
BEFORE INSERT ON public.beneficiaries
FOR EACH ROW
EXECUTE FUNCTION public.assign_beneficiary_code();

CREATE OR REPLACE FUNCTION public.ensure_beneficiary_for_profile()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_beneficiary_matches INTEGER;
    v_profile_matches INTEGER;
    v_beneficiary_id BIGINT;
BEGIN
    IF LOWER(NEW.role) <> 'beneficiary' THEN
        RETURN NEW;
    END IF;

    UPDATE public.beneficiaries
       SET user_id = NEW.id
     WHERE profile_id = NEW.id
       AND user_id IS NULL;
    IF FOUND THEN
        RETURN NEW;
    END IF;

    SELECT COUNT(*), MIN(beneficiary.beneficiary_id)
      INTO v_beneficiary_matches, v_beneficiary_id
      FROM public.beneficiaries AS beneficiary
     WHERE beneficiary.profile_id IS NULL
       AND LOWER(BTRIM(beneficiary.first_name)) = LOWER(BTRIM(NEW.fname))
       AND LOWER(BTRIM(beneficiary.last_name)) = LOWER(BTRIM(NEW.lname))
       AND NULLIF(REGEXP_REPLACE(COALESCE(beneficiary.contact_number, ''), '[^0-9]', '', 'g'), '') IS NOT NULL
       AND REGEXP_REPLACE(beneficiary.contact_number, '[^0-9]', '', 'g') =
           REGEXP_REPLACE(COALESCE(NEW.contactnumber, ''), '[^0-9]', '', 'g');

    SELECT COUNT(*)
      INTO v_profile_matches
      FROM public.profiles AS profile
     WHERE LOWER(profile.role) = 'beneficiary'
       AND LOWER(BTRIM(profile.fname)) = LOWER(BTRIM(NEW.fname))
       AND LOWER(BTRIM(profile.lname)) = LOWER(BTRIM(NEW.lname))
       AND NULLIF(REGEXP_REPLACE(COALESCE(profile.contactnumber, ''), '[^0-9]', '', 'g'), '') IS NOT NULL
       AND REGEXP_REPLACE(profile.contactnumber, '[^0-9]', '', 'g') =
           REGEXP_REPLACE(COALESCE(NEW.contactnumber, ''), '[^0-9]', '', 'g');

    IF v_beneficiary_matches = 1 AND v_profile_matches = 1 THEN
        UPDATE public.beneficiaries
           SET profile_id = NEW.id,
               user_id = NEW.id
         WHERE beneficiary_id = v_beneficiary_id
           AND profile_id IS NULL;
        RETURN NEW;
    END IF;

    INSERT INTO public.beneficiaries (
        user_id,
        profile_id,
        beneficiary_type,
        first_name,
        middle_name,
        last_name,
        contact_number,
        barangay,
        eligibility,
        status
    )
    VALUES (
        NEW.id,
        NEW.id,
        'Regular',
        COALESCE(NEW.fname, ''),
        NULLIF(BTRIM(COALESCE(NEW.mname, '')), ''),
        COALESCE(NEW.lname, ''),
        NULLIF(BTRIM(COALESCE(NEW.contactnumber, '')), ''),
        NULLIF(BTRIM(COALESCE(NEW.barangay, '')), ''),
        'Pending',
        'Active'
    )
    ON CONFLICT DO NOTHING;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS ensure_beneficiary_for_profile ON public.profiles;
CREATE TRIGGER ensure_beneficiary_for_profile
AFTER INSERT ON public.profiles
FOR EACH ROW
EXECUTE FUNCTION public.ensure_beneficiary_for_profile();

CREATE OR REPLACE FUNCTION public.create_beneficiary_for_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF COALESCE(LOWER(NEW.raw_user_meta_data ->> 'role'), 'beneficiary') <> 'beneficiary'
       OR NOT EXISTS (
        SELECT 1 FROM public.profiles
         WHERE id = NEW.id AND LOWER(role) = 'beneficiary'
       ) THEN
        RETURN NEW;
    END IF;

    INSERT INTO public.beneficiaries (
        user_id,
        profile_id,
        beneficiary_type,
        first_name,
        middle_name,
        last_name,
        contact_number,
        barangay,
        eligibility,
        status
    )
    VALUES (
        NEW.id,
        NEW.id,
        'Regular',
        COALESCE(NULLIF(BTRIM(NEW.raw_user_meta_data ->> 'first_name'), ''),
                 NULLIF(BTRIM(NEW.raw_user_meta_data ->> 'fname'), ''), ''),
        NULLIF(BTRIM(COALESCE(NEW.raw_user_meta_data ->> 'middle_name',
                              NEW.raw_user_meta_data ->> 'mname', '')), ''),
        COALESCE(NULLIF(BTRIM(NEW.raw_user_meta_data ->> 'last_name'), ''),
                 NULLIF(BTRIM(NEW.raw_user_meta_data ->> 'lname'), ''), ''),
        NULLIF(BTRIM(COALESCE(NEW.raw_user_meta_data ->> 'contact_number',
                              NEW.raw_user_meta_data ->> 'contactnumber', '')), ''),
        NULLIF(BTRIM(COALESCE(NEW.raw_user_meta_data ->> 'barangay', '')), ''),
        'Pending',
        'Active'
    )
    ON CONFLICT DO NOTHING;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.create_beneficiary_for_auth_user() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS zz_create_beneficiary_from_auth_user ON auth.users;
CREATE TRIGGER zz_create_beneficiary_from_auth_user
AFTER INSERT ON auth.users
FOR EACH ROW
EXECUTE FUNCTION public.create_beneficiary_for_auth_user();

-- Link only unambiguous legacy matches before creating records for existing accounts.
WITH matches AS (
    SELECT beneficiary.beneficiary_id,
           profile.id AS profile_id,
           COUNT(*) OVER (PARTITION BY beneficiary.beneficiary_id) AS beneficiary_match_count,
           COUNT(*) OVER (PARTITION BY profile.id) AS profile_match_count
      FROM public.beneficiaries AS beneficiary
      JOIN public.profiles AS profile
        ON LOWER(BTRIM(beneficiary.first_name)) = LOWER(BTRIM(profile.fname))
       AND LOWER(BTRIM(beneficiary.last_name)) = LOWER(BTRIM(profile.lname))
       AND NULLIF(REGEXP_REPLACE(COALESCE(beneficiary.contact_number, ''), '[^0-9]', '', 'g'), '') IS NOT NULL
       AND REGEXP_REPLACE(beneficiary.contact_number, '[^0-9]', '', 'g') =
           REGEXP_REPLACE(COALESCE(profile.contactnumber, ''), '[^0-9]', '', 'g')
     WHERE beneficiary.profile_id IS NULL
       AND LOWER(profile.role) = 'beneficiary'
       AND NOT EXISTS (
           SELECT 1
             FROM public.beneficiaries AS linked
            WHERE linked.profile_id = profile.id
       )
)
UPDATE public.beneficiaries AS beneficiary
   SET profile_id = matches.profile_id,
       user_id = matches.profile_id
  FROM matches
 WHERE beneficiary.beneficiary_id = matches.beneficiary_id
   AND matches.beneficiary_match_count = 1
   AND matches.profile_match_count = 1;

INSERT INTO public.beneficiaries (
    user_id,
    profile_id,
    beneficiary_type,
    first_name,
    middle_name,
    last_name,
    contact_number,
    barangay,
    eligibility,
    status
)
SELECT profile.id,
       profile.id,
       'Regular',
       COALESCE(profile.fname, ''),
       NULLIF(BTRIM(COALESCE(profile.mname, '')), ''),
       COALESCE(profile.lname, ''),
       NULLIF(BTRIM(COALESCE(profile.contactnumber, '')), ''),
       NULLIF(BTRIM(COALESCE(profile.barangay, '')), ''),
       'Pending',
       'Active'
  FROM public.profiles AS profile
 WHERE LOWER(profile.role) = 'beneficiary'
   AND NOT EXISTS (
       SELECT 1
         FROM public.beneficiaries AS beneficiary
        WHERE beneficiary.profile_id = profile.id
   )
ON CONFLICT DO NOTHING;

CREATE OR REPLACE FUNCTION public.protect_beneficiary_profile_updates()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    IF public.is_current_user_staff() THEN
        RETURN NEW;
    END IF;

    IF auth.uid() IS NULL
       OR OLD.user_id IS DISTINCT FROM auth.uid()
       OR NEW.user_id IS DISTINCT FROM OLD.user_id
       OR NEW.profile_id IS DISTINCT FROM OLD.profile_id THEN
        RAISE EXCEPTION 'You may only update your own linked beneficiary record.';
    END IF;

    IF NEW.beneficiary_id IS DISTINCT FROM OLD.beneficiary_id
       OR NEW.beneficiary_code IS DISTINCT FROM OLD.beneficiary_code
       OR NEW.registration_date IS DISTINCT FROM OLD.registration_date
       OR NEW.status IS DISTINCT FROM OLD.status
       OR NEW.next_dispensing_date IS DISTINCT FROM OLD.next_dispensing_date
       OR NEW.annual_beneficiary_budget IS DISTINCT FROM OLD.annual_beneficiary_budget
       OR NEW.budget_threshold IS DISTINCT FROM OLD.budget_threshold
       OR NEW.archived_at IS DISTINCT FROM OLD.archived_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at
       OR NEW.eligibility IS DISTINCT FROM OLD.eligibility THEN
        RAISE EXCEPTION 'Beneficiaries cannot change staff-managed fields.';
    END IF;

    IF NEW.first_name IS DISTINCT FROM OLD.first_name
       OR NEW.middle_name IS DISTINCT FROM OLD.middle_name
       OR NEW.last_name IS DISTINCT FROM OLD.last_name
       OR NEW.suffix IS DISTINCT FROM OLD.suffix
       OR NEW.beneficiary_type IS DISTINCT FROM OLD.beneficiary_type
       OR NEW.birth_date IS DISTINCT FROM OLD.birth_date
       OR NEW.sex IS DISTINCT FROM OLD.sex
       OR NEW.contact_number IS DISTINCT FROM OLD.contact_number
       OR NEW.address IS DISTINCT FROM OLD.address
       OR NEW.barangay IS DISTINCT FROM OLD.barangay THEN
        NEW.eligibility := 'Pending';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS protect_beneficiary_profile_updates ON public.beneficiaries;
CREATE TRIGGER protect_beneficiary_profile_updates
BEFORE UPDATE ON public.beneficiaries
FOR EACH ROW
EXECUTE FUNCTION public.protect_beneficiary_profile_updates();

CREATE OR REPLACE FUNCTION public.protect_beneficiary_profile_insert()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF auth.uid() IS NULL OR public.is_current_user_staff() THEN
        RETURN NEW;
    END IF;

    IF NEW.user_id IS DISTINCT FROM auth.uid()
       OR NEW.profile_id IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'You may only create your own beneficiary record.';
    END IF;

    NEW.eligibility := 'Pending';
    NEW.status := 'Active';
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS protect_beneficiary_profile_insert ON public.beneficiaries;
CREATE TRIGGER protect_beneficiary_profile_insert
BEFORE INSERT ON public.beneficiaries
FOR EACH ROW
EXECUTE FUNCTION public.protect_beneficiary_profile_insert();

DROP POLICY IF EXISTS "Beneficiaries can view own linked record" ON public.beneficiaries;
DROP POLICY IF EXISTS "Staff can view beneficiaries" ON public.beneficiaries;
CREATE POLICY "Staff can view beneficiaries"
    ON public.beneficiaries
    FOR SELECT TO authenticated
    USING (public.is_current_user_staff());

DROP POLICY IF EXISTS "Staff can create beneficiaries" ON public.beneficiaries;
CREATE POLICY "Staff can create beneficiaries"
    ON public.beneficiaries
    FOR INSERT TO authenticated
    WITH CHECK (public.is_current_user_staff());

DROP POLICY IF EXISTS "Staff can update beneficiaries" ON public.beneficiaries;
CREATE POLICY "Staff can update beneficiaries"
    ON public.beneficiaries
    FOR UPDATE TO authenticated
    USING (public.is_current_user_staff())
    WITH CHECK (public.is_current_user_staff());

CREATE POLICY "Beneficiaries can view own linked record"
    ON public.beneficiaries
    FOR SELECT TO authenticated
    USING (
        user_id = (SELECT auth.uid())
        AND EXISTS (
            SELECT 1
              FROM public.profiles AS profile
             WHERE profile.id = (SELECT auth.uid())
               AND LOWER(profile.role) = 'beneficiary'
        )
    );

DROP POLICY IF EXISTS "Beneficiaries can update own linked record" ON public.beneficiaries;
CREATE POLICY "Beneficiaries can update own linked record"
    ON public.beneficiaries
    FOR UPDATE TO authenticated
    USING (
        user_id = (SELECT auth.uid())
        AND EXISTS (
            SELECT 1
              FROM public.profiles AS profile
             WHERE profile.id = (SELECT auth.uid())
               AND LOWER(profile.role) = 'beneficiary'
        )
    )
    WITH CHECK (
        user_id = (SELECT auth.uid())
        AND EXISTS (
            SELECT 1
              FROM public.profiles AS profile
             WHERE profile.id = (SELECT auth.uid())
               AND LOWER(profile.role) = 'beneficiary'
        )
    );

DROP POLICY IF EXISTS "Staff can delete beneficiaries" ON public.beneficiaries;
CREATE POLICY "Staff can delete beneficiaries"
    ON public.beneficiaries
    FOR DELETE TO authenticated
    USING (public.is_current_user_staff());

DROP POLICY IF EXISTS "Beneficiaries can insert own linked record" ON public.beneficiaries;
CREATE POLICY "Beneficiaries can insert own linked record"
    ON public.beneficiaries
    FOR INSERT TO authenticated
    WITH CHECK (
        user_id = (SELECT auth.uid())
        AND profile_id = (SELECT auth.uid())
        AND EXISTS (
            SELECT 1
              FROM public.profiles AS profile
             WHERE profile.id = (SELECT auth.uid())
               AND LOWER(profile.role) = 'beneficiary'
        )
    );

GRANT SELECT, INSERT, UPDATE, DELETE ON public.beneficiaries TO authenticated;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime')
       AND NOT EXISTS (
           SELECT 1
             FROM pg_publication_tables
            WHERE pubname = 'supabase_realtime'
              AND schemaname = 'public'
              AND tablename = 'beneficiaries'
       ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.beneficiaries;
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_my_beneficiary_profile(p_details JSONB)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_first_name TEXT := NULLIF(BTRIM(p_details ->> 'first_name'), '');
    v_middle_name TEXT := NULLIF(BTRIM(p_details ->> 'middle_name'), '');
    v_last_name TEXT := NULLIF(BTRIM(p_details ->> 'last_name'), '');
    v_contact_number TEXT := NULLIF(BTRIM(p_details ->> 'contact_number'), '');
    v_barangay TEXT := NULLIF(BTRIM(p_details ->> 'barangay'), '');
    v_beneficiary public.beneficiaries%ROWTYPE;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'You must be signed in to save beneficiary details.';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM public.profiles
         WHERE id = v_user_id AND LOWER(role) = 'beneficiary'
    ) THEN
        RAISE EXCEPTION 'Only beneficiary accounts can submit beneficiary details.';
    END IF;
    IF v_first_name IS NULL OR v_last_name IS NULL
       OR v_contact_number IS NULL OR v_barangay IS NULL
       OR NULLIF(BTRIM(p_details ->> 'address'), '') IS NULL
       OR NULLIF(BTRIM(p_details ->> 'sex'), '') IS NULL
       OR NULLIF(BTRIM(p_details ->> 'birth_date'), '') IS NULL THEN
        RAISE EXCEPTION 'Complete the required name, contact, location, sex, and birth date fields.';
    END IF;
    IF COALESCE(p_details ->> 'beneficiary_type', '') NOT IN ('Regular', 'Senior', 'PWD') THEN
        RAISE EXCEPTION 'Select a valid beneficiary type.';
    END IF;

    UPDATE public.profiles
       SET fname = v_first_name,
           mname = COALESCE(v_middle_name, ''),
           lname = v_last_name,
           contactnumber = v_contact_number,
           barangay = v_barangay
     WHERE id = v_user_id
       AND LOWER(role) = 'beneficiary';

    UPDATE public.beneficiaries
       SET first_name = v_first_name,
           middle_name = v_middle_name,
           last_name = v_last_name,
           suffix = NULLIF(BTRIM(p_details ->> 'suffix'), ''),
           beneficiary_type = p_details ->> 'beneficiary_type',
           sex = NULLIF(BTRIM(p_details ->> 'sex'), ''),
           birth_date = NULLIF(BTRIM(p_details ->> 'birth_date'), '')::DATE,
           contact_number = v_contact_number,
           address = NULLIF(BTRIM(p_details ->> 'address'), ''),
           barangay = v_barangay
     WHERE user_id = v_user_id
     RETURNING * INTO v_beneficiary;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Your beneficiary record is not linked. Please contact the administrator.';
    END IF;

    RETURN TO_JSONB(v_beneficiary);
END;
$$;

REVOKE ALL ON FUNCTION public.save_my_beneficiary_profile(JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_my_beneficiary_profile(JSONB) TO authenticated;

CREATE OR REPLACE FUNCTION public.ensure_my_beneficiary_record()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_profile public.profiles%ROWTYPE;
    v_metadata JSONB;
    v_beneficiary public.beneficiaries%ROWTYPE;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'You must be signed in to create a beneficiary record.';
    END IF;

    SELECT * INTO v_profile
      FROM public.profiles
     WHERE id = v_user_id
       AND LOWER(role) = 'beneficiary';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Only beneficiary accounts can create a beneficiary record.';
    END IF;

    SELECT raw_user_meta_data INTO v_metadata
      FROM auth.users
     WHERE id = v_user_id;

    INSERT INTO public.beneficiaries (
        user_id,
        profile_id,
        beneficiary_type,
        first_name,
        middle_name,
        last_name,
        contact_number,
        barangay,
        eligibility,
        status
    )
    VALUES (
        v_user_id,
        v_user_id,
        'Regular',
        COALESCE(NULLIF(BTRIM(v_profile.fname), ''),
                 NULLIF(BTRIM(COALESCE(v_metadata ->> 'first_name', v_metadata ->> 'fname', '')), ''), ''),
        COALESCE(NULLIF(BTRIM(v_profile.mname), ''),
                 NULLIF(BTRIM(COALESCE(v_metadata ->> 'middle_name', v_metadata ->> 'mname', '')), '')),
        COALESCE(NULLIF(BTRIM(v_profile.lname), ''),
                 NULLIF(BTRIM(COALESCE(v_metadata ->> 'last_name', v_metadata ->> 'lname', '')), ''), ''),
        COALESCE(NULLIF(BTRIM(v_profile.contactnumber), ''),
                 NULLIF(BTRIM(COALESCE(v_metadata ->> 'contact_number',
                                        v_metadata ->> 'contactnumber', '')), '')),
        COALESCE(NULLIF(BTRIM(v_profile.barangay), ''),
                 NULLIF(BTRIM(COALESCE(v_metadata ->> 'barangay', '')), '')),
        'Pending',
        'Active'
    )
    ON CONFLICT (user_id) DO NOTHING;

    SELECT * INTO v_beneficiary
      FROM public.beneficiaries
     WHERE user_id = v_user_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unable to create or load your beneficiary record.';
    END IF;

    RETURN TO_JSONB(v_beneficiary);
END;
$$;

REVOKE ALL ON FUNCTION public.ensure_my_beneficiary_record() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.ensure_my_beneficiary_record() TO authenticated;
