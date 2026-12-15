import { createClient } from "https://esm.sh/@supabase/supabase-js@2.112.4";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, x-client-info, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const staffRoles = ["personnel", "admin", "super_admin"];
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function respond(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
      return new Response("ok", {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
  }
  if (request.method !== "POST") {
    return respond(405, { error: "Use POST to manage accounts." });
  }

  try {
    const authorization = request.headers.get("Authorization");
    const token = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    if (!authorization || !token) {
      return respond(401, { error: "Sign in before managing accounts." });
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!supabaseUrl || !anonKey || !serviceRoleKey) {
      console.error("Account management requires the Supabase URL, anon key, and service-role key.");
      return respond(500, { error: "Account management is not configured on the server." });
    }

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: { user }, error: authError } = await userClient.auth.getUser(token);
    if (authError || !user) {
      return respond(401, { error: "Your session is invalid or has expired." });
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: caller, error: callerError } = await adminClient
      .from("profiles")
      .select("role")
      .eq("id", user.id)
      .single();
    if (callerError) {
      console.error("Unable to verify the account-management role:", callerError.message);
      return respond(500, { error: "Unable to verify account-management permissions." });
    }

    const callerRole = String(caller.role || "").toLowerCase();
    if (!["admin", "super_admin"].includes(callerRole)) {
      return respond(403, { error: "Only administrators can manage accounts." });
    }

    const body = await request.json();
    if (body?.action === "create_beneficiary") {
      if (!["admin", "super_admin", "personnel"].includes(callerRole)) {
        return respond(403, { error: "Only administrators and staff can manage beneficiary accounts." });
      }
      const email = String(body.email || "").trim().toLowerCase();
      const password = String(body.password || "");
      const beneficiary = body.beneficiary || {};
      if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)
          || password.length < 8 || password.length > 72
          || !String(beneficiary.first_name || "").trim()
          || !String(beneficiary.last_name || "").trim()) {
        return respond(400, { error: "Enter a valid email and password with at least 8 characters." });
      }

      const { data: existingProfile } = await adminClient
        .from("profiles")
        .select("id")
        .eq("email", email)
        .maybeSingle();
      if (existingProfile) return respond(409, { error: "An account with this email already exists." });

      const firstName = String(beneficiary.first_name || "").trim();
      const middleName = String(beneficiary.middle_name || "").trim();
      const lastName = String(beneficiary.last_name || "").trim();
      const { data: created, error: createError } = await adminClient.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        user_metadata: {
          role: "beneficiary",
          fname: firstName,
          mname: middleName,
          lname: lastName,
          contactnumber: String(beneficiary.contact_number || "").trim(),
          barangay: String(beneficiary.barangay || "").trim(),
        },
      });
      if (createError || !created.user) {
        return respond(400, { error: createError?.message || "The beneficiary account could not be created." });
      }

      const userId = created.user.id;
      const cleanup = async () => {
        await adminClient.from("beneficiaries").delete().eq("user_id", userId);
        await adminClient.from("profiles").delete().eq("id", userId);
        await adminClient.auth.admin.deleteUser(userId);
      };

      const { error: profileError } = await adminClient.from("profiles").upsert({
        id: userId,
        email,
        fname: firstName,
        mname: middleName,
        lname: lastName,
        contactnumber: String(beneficiary.contact_number || "").trim(),
        barangay: String(beneficiary.barangay || "").trim(),
        role: "beneficiary",
      });
      if (profileError) {
        await cleanup();
        return respond(500, { error: "The beneficiary profile could not be created." });
      }

      const beneficiaryPayload = { ...beneficiary };
      delete beneficiaryPayload.beneficiary_code;
      delete beneficiaryPayload.email;
      delete beneficiaryPayload.password;
      delete beneficiaryPayload.password_confirmation;
      const { data: savedBeneficiary, error: beneficiaryError } = await adminClient
        .from("beneficiaries")
        .update({ ...beneficiaryPayload, user_id: userId, profile_id: userId })
        .eq("user_id", userId)
        .select("*")
        .maybeSingle();
      if (beneficiaryError || !savedBeneficiary) {
        await cleanup();
        return respond(500, { error: "The beneficiary record could not be linked to the account." });
      }

      return respond(201, { beneficiary: savedBeneficiary, accountEmail: email, temporaryPassword: password });
    }

    if (body?.action === "update_beneficiary_account") {
      if (!["admin", "super_admin", "personnel"].includes(callerRole)) {
        return respond(403, { error: "Only administrators and staff can manage beneficiary accounts." });
      }
      const beneficiaryId = Number(body.beneficiaryId);
      const email = String(body.email || "").trim().toLowerCase();
      const password = String(body.password || "");
      if (!Number.isFinite(beneficiaryId) || !email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)
          || (password && (password.length < 8 || password.length > 72))) {
        return respond(400, { error: "Enter a valid email and password of at least 8 characters." });
      }

      const { data: beneficiary, error: beneficiaryError } = await adminClient
        .from("beneficiaries")
        .select("user_id, profile_id")
        .eq("beneficiary_id", beneficiaryId)
        .maybeSingle();
      if (beneficiaryError || !beneficiary) return respond(404, { error: "Beneficiary not found." });
      let userId = beneficiary.user_id || beneficiary.profile_id;

      if (!userId) {
        if (!password || password.length < 8) {
          return respond(400, { error: "A password of at least 8 characters is required to create the missing account." });
        }
        const { data: created, error: createError } = await adminClient.auth.admin.createUser({
          email,
          password,
          email_confirm: true,
          user_metadata: {
            role: "beneficiary",
            fname: String(body.firstName || "").trim(),
            mname: String(body.middleName || "").trim(),
            lname: String(body.lastName || "").trim(),
            contactnumber: String(body.contactNumber || "").trim(),
            barangay: String(body.barangay || "").trim(),
          },
        });
        if (createError || !created.user) {
          return respond(400, { error: createError?.message || "The beneficiary account could not be created." });
        }
        userId = created.user.id;
        const { error: profileError } = await adminClient.from("profiles").upsert({
          id: userId,
          email,
          fname: String(body.firstName || "").trim(),
          mname: String(body.middleName || "").trim(),
          lname: String(body.lastName || "").trim(),
          contactnumber: String(body.contactNumber || "").trim(),
          barangay: String(body.barangay || "").trim(),
          role: "beneficiary",
        });
        if (profileError) {
          await adminClient.auth.admin.deleteUser(userId);
          return respond(500, { error: "The beneficiary profile could not be created." });
        }
        const { error: linkError } = await adminClient
          .from("beneficiaries")
          .update({ user_id: userId, profile_id: userId })
          .eq("beneficiary_id", beneficiaryId);
        if (linkError) {
          await adminClient.from("profiles").delete().eq("id", userId);
          await adminClient.auth.admin.deleteUser(userId);
          return respond(500, { error: "The beneficiary account could not be linked." });
        }
      }

      const { data: existingProfile } = await adminClient
        .from("profiles")
        .select("id")
        .eq("email", email)
        .neq("id", userId)
        .maybeSingle();
      if (existingProfile) return respond(409, { error: "An account with this email already exists." });

      const authUpdates: Record<string, unknown> = { email };
      if (password) authUpdates.password = password;
      const { error: authError } = await adminClient.auth.admin.updateUserById(userId, authUpdates);
      if (authError) return respond(400, { error: authError.message });

      const profileUpdates: Record<string, unknown> = {
        email,
        fname: String(body.firstName || "").trim(),
        mname: String(body.middleName || "").trim(),
        lname: String(body.lastName || "").trim(),
        contactnumber: String(body.contactNumber || "").trim(),
        barangay: String(body.barangay || "").trim(),
      };
      const { error: profileError } = await adminClient.from("profiles").update(profileUpdates).eq("id", userId);
      if (profileError) return respond(500, { error: "The account email could not be saved." });

      if (body.beneficiary) {
        const beneficiaryPayload = { ...body.beneficiary };
        delete beneficiaryPayload.beneficiary_code;
        delete beneficiaryPayload.email;
        delete beneficiaryPayload.password;
        delete beneficiaryPayload.password_confirmation;
        const { error: updateBeneficiaryError } = await adminClient
          .from("beneficiaries")
          .update(beneficiaryPayload)
          .eq("beneficiary_id", beneficiaryId);
        if (updateBeneficiaryError) {
          return respond(500, { error: "The beneficiary record could not be updated." });
        }
      }

      return respond(200, { userId, accountEmail: email });
    }

    if (body?.action === "reset_beneficiary_password") {
      if (!["admin", "super_admin"].includes(callerRole)) {
        return respond(403, { error: "Only administrators can reset beneficiary passwords." });
      }
      const beneficiaryId = Number(body.beneficiaryId);
      if (!Number.isFinite(beneficiaryId)) return respond(400, { error: "Choose a valid beneficiary." });
      const { data: beneficiary, error: beneficiaryError } = await adminClient
        .from("beneficiaries")
        .select("user_id, profile_id")
        .eq("beneficiary_id", beneficiaryId)
        .maybeSingle();
      if (beneficiaryError || !beneficiary) return respond(404, { error: "Beneficiary not found." });
      const userId = beneficiary.user_id || beneficiary.profile_id;
      if (!userId) return respond(404, { error: "This beneficiary does not have an account yet." });

      const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";
      const bytes = crypto.getRandomValues(new Uint8Array(12));
      let password = "Bt!";
      for (const byte of bytes) password += alphabet[byte % alphabet.length];

      const { error: resetError } = await adminClient.auth.admin.updateUserById(userId, { password });
      if (resetError) return respond(500, { error: "The password could not be reset." });
      return respond(200, { temporaryPassword: password });
    }
    if (body?.action === "create") {
      const email = String(body.email || "").trim().toLowerCase();
      const password = String(body.password || "");
      const role = String(body.role || "").toLowerCase();
      const firstName = String(body.firstName || "").trim();
      const middleName = String(body.middleName || "").trim();
      const lastName = String(body.lastName || "").trim();
      const contactNumber = String(body.contactNumber || "").trim();
      const barangay = String(body.barangay || "").trim();

      if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)
          || password.length < 8 || password.length > 72
          || !firstName || !lastName || !staffRoles.includes(role)) {
        return respond(400, { error: "Enter valid account details and a password between 8 and 72 characters." });
      }
      if (callerRole === "admin" && role !== "personnel") {
        return respond(403, { error: "Admins can create personnel accounts only." });
      }

      const { data, error: createError } = await adminClient.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        user_metadata: {},
      });
      if (createError || !data.user) {
        return respond(400, { error: createError?.message || "The account could not be created." });
      }

      const { data: profile, error: roleError } = await adminClient
        .from("profiles")
        .upsert({
          id: data.user.id,
          email,
          fname: firstName,
          mname: middleName,
          lname: lastName,
          contactnumber: contactNumber,
          barangay,
          role,
        })
        .select("id")
        .maybeSingle();
      if (roleError || !profile) {
        const { error: cleanupError } = await adminClient.auth.admin.deleteUser(data.user.id);
        const cleanupMessage = cleanupError ? ` Account cleanup failed: ${cleanupError.message}` : "";
        console.error("Unable to assign the new account role:", roleError?.message || "Profile was not created.", cleanupMessage);
        return respond(500, { error: `The account role could not be assigned.${cleanupMessage}` });
      }

      return respond(201, { userId: data.user.id });
    }

    if (body?.action === "update_role") {
      const userId = String(body.userId || "");
      const role = String(body.role || "").toLowerCase();
      if (!uuidPattern.test(userId) || !staffRoles.includes(role)) {
        return respond(400, { error: "Choose a valid account and role." });
      }
      if (userId === user.id) {
        return respond(400, { error: "You cannot change your own account role." });
      }
      if (callerRole === "admin" && role !== "personnel") {
        return respond(403, { error: "Admins can assign personnel roles only." });
      }

      const { data: target, error: targetError } = await adminClient
        .from("profiles")
        .select("id, role")
        .eq("id", userId)
        .maybeSingle();
      if (targetError) {
        console.error("Unable to verify the target account:", targetError.message);
        return respond(500, { error: "Unable to verify the selected account." });
      }
      if (!target
          || target.role === "beneficiary"
          || (callerRole === "admin" && target.role !== "personnel")) {
        return respond(404, { error: "This account is not available for your role to manage." });
      }

      if (callerRole === "super_admin" && target.role === "super_admin" && role !== "super_admin") {
        const { count, error: countError } = await adminClient
          .from("profiles")
          .select("id", { count: "exact", head: true })
          .eq("role", "super_admin");
        if (countError) {
          console.error("Unable to verify the remaining super-admin accounts:", countError.message);
          return respond(500, { error: "Unable to verify super-admin account availability." });
        }
        if ((count || 0) <= 1) {
          return respond(400, { error: "At least one super-admin account must remain active." });
        }
      }

      const { error: updateError } = await adminClient
        .from("profiles")
        .update({ role })
        .eq("id", userId);
      if (updateError) {
        console.error("Unable to update the account role:", updateError.message);
        return respond(500, { error: "The account role could not be updated." });
      }

      return respond(200, { userId, role });
    }

    return respond(400, { error: "Choose a supported account-management action." });
  } catch (error) {
    console.error("Account-management request failed:", error);
    return respond(400, { error: error instanceof Error ? error.message : "The account-management request is invalid." });
  }
});
