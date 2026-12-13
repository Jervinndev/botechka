import { createClient } from '@supabase/supabase-js'
import { supabase, supabaseUrl, supabaseKey } from '../supabase/supabase.js'
import { safeLogAuditActivity } from './AuditTrail.js'

export async function getManagedAccounts() {
    const { data, error } = await supabase
        .from('profiles')
        .select('id, fname, mname, lname, contactnumber, barangay, email, role, created_at, avatar_url')
        .order('created_at', { ascending: false })

    if (error) throw new Error(error.message)

    return data
}

export async function getManagedAccountCounts() {
    const { data, error } = await supabase
        .from('profiles')
        .select('role')
    if (error) throw new Error(error.message)

    const counts = {
        super_admin: 0,
        admin: 0,
        personnel: 0,
        beneficiary: 0
    }
    for (const profile of data || []) {
        const role = String(profile.role || '').toLowerCase()
        if (Object.prototype.hasOwnProperty.call(counts, role)) counts[role] += 1
    }
    return counts
}

export async function createManagedAccount(account) {
    if (!['super_admin', 'admin', 'personnel'].includes(account.role)) {
        throw new Error('Beneficiary accounts cannot be created from Account Management.')
    }

    const { data: { user }, error: authError } = await supabase.auth.getUser()
    if (authError) throw new Error(authError.message)
    if (!user) throw new Error('You must sign in to create an account.')

    const { data: currentProfile, error: profileError } = await supabase
        .from('profiles')
        .select('role')
        .eq('id', user.id)
        .single()
    if (profileError) throw new Error(profileError.message)

    const callerRole = currentProfile.role?.toLowerCase()
    if (callerRole === 'admin' && account.role !== 'personnel') {
        throw new Error('Admins can create personnel accounts only.')
    }
    if (!['admin', 'super_admin'].includes(callerRole)) {
        throw new Error('Only administrators can create accounts.')
    }

    const tempSupabase = createClient(supabaseUrl, supabaseKey, {
        auth: {
            persistSession: false,
            autoRefreshToken: false
        }
    })

    const { data: signUpData, error: signUpError } = await tempSupabase.auth.signUp({
        email: account.email.trim().toLowerCase(),
        password: account.password,
        options: {
            data: {
                fname: account.firstName.trim(),
                mname: account.middleName?.trim() || '',
                lname: account.lastName.trim(),
                contactnumber: account.contactNumber.trim(),
                barangay: account.barangay.trim(),
                role: account.role
            }
        }
    })
    if (signUpError) throw new Error(signUpError.message)
    if (!signUpData.user) throw new Error('The account could not be created.')

    const profile = {
        id: signUpData.user.id,
        fname: account.firstName.trim(),
        mname: account.middleName?.trim() || '',
        lname: account.lastName.trim(),
        contactnumber: account.contactNumber.trim(),
        barangay: account.barangay.trim(),
        email: account.email.trim().toLowerCase(),
        role: account.role
    }

    const { data: savedProfile, error: profileUpdateError } = await supabase
        .from('profiles')
        .update({
            fname: profile.fname,
            mname: profile.mname,
            lname: profile.lname,
            contactnumber: profile.contactnumber,
            barangay: profile.barangay,
            email: profile.email,
            role: profile.role
        })
        .eq('id', profile.id)
        .select('id')
        .maybeSingle()

    if (profileUpdateError) throw new Error(profileUpdateError.message)
    if (!savedProfile) throw new Error('The profile record could not be saved.')

    await tempSupabase.auth.signOut()
    await safeLogAuditActivity({
        action: 'account created',
        entityType: 'Account',
        entityId: signUpData.user.id,
        details: { email: profile.email, role: profile.role, name: `${profile.fname} ${profile.lname}`.trim() }
    })
    return { userId: signUpData.user.id }
}

export async function updateManagedAccountRole(userId, role) {
    if (!['super_admin', 'admin', 'personnel'].includes(role)) {
        throw new Error('Choose a supported staff account role.')
    }
    const { data: { user }, error: authError } = await supabase.auth.getUser()
    if (authError) throw new Error(authError.message)
    if (!user) throw new Error('You must sign in to update account roles.')

    const { data: currentProfile, error: profileError } = await supabase
        .from('profiles')
        .select('role')
        .eq('id', user.id)
        .single()
    if (profileError) throw new Error(profileError.message)

    const callerRole = currentProfile.role?.toLowerCase()
    if (!['admin', 'super_admin'].includes(callerRole)) {
        throw new Error('Only administrators can change account roles.')
    }

    const { data: target, error: targetError } = await supabase
        .from('profiles')
        .select('id, role')
        .eq('id', userId)
        .maybeSingle()
    if (targetError) throw new Error(targetError.message)
    if (!target) throw new Error('The selected account was not found.')
    if (target.role?.toLowerCase() === 'beneficiary') {
        throw new Error('Beneficiary roles cannot be assigned from Account Management.')
    }

    if (callerRole === 'admin') {
        if (role !== 'personnel') {
            throw new Error('Admins can assign personnel roles only.')
        }
        if (target.role?.toLowerCase() !== 'personnel') {
            throw new Error('This account is not available for an admin to manage.')
        }
    }

    if (callerRole === 'super_admin' && userId === user.id) {
        throw new Error('You cannot change your own account role.')
    }

    if (callerRole === 'super_admin'
        && target.role?.toLowerCase() === 'super_admin'
        && role !== 'super_admin') {
        const { count, error: countError } = await supabase
            .from('profiles')
            .select('id', { count: 'exact', head: true })
            .eq('role', 'super_admin')
        if (countError) throw new Error(countError.message)
        if ((count || 0) <= 1) {
            throw new Error('At least one super-admin account must remain active.')
        }
    }

    const { data, error } = await supabase
        .from('profiles')
        .update({ role })
        .eq('id', userId)
        .select('id, role')
        .single()

    if (error) throw new Error(error.message)
    await safeLogAuditActivity({
        action: 'role changed',
        entityType: 'Account',
        entityId: userId,
        details: { previous_role: target.role, new_role: role }
    })
    return data
}
