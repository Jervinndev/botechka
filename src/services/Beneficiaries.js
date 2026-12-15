import { supabase } from '../supabase/supabase.js'
import { getBeneficiaryBudgetSettings } from './BeneficiaryBudget.js'

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/

/* -------------------------------------------------------------------------
 * Budget helpers
 * ---------------------------------------------------------------------- */

export async function getCurrentYearDispensedTotals(beneficiaryIds = []) {
    const year = Number(new Intl.DateTimeFormat('en-US', {
        timeZone: 'Asia/Manila',
        year: 'numeric'
    }).format(new Date()))
    const totals = new Map()
    const ids = beneficiaryIds.map(String)

    if (!ids.length) return { year, totals }

    const { data, error } = await supabase
        .from('distribution_transactions')
        .select(`
            beneficiary_id,
            total_value,
            distribution_date,
            voided_at,
            distribution_items(
                quantity,
                unit_price,
                distribution_returns(beneficiary_credit)
            )
        `)
        .gte('distribution_date', `${year}-01-01T00:00:00+08:00`)
        .lt('distribution_date', `${year + 1}-01-01T00:00:00+08:00`)
        .is('voided_at', null)
        .in('beneficiary_id', ids)

    if (error) throw new Error(error.message)

    for (const transaction of data || []) {
        const beneficiaryId = String(transaction.beneficiary_id)
        const items = transaction.distribution_items || []
        let total = 0

        if (items.length) {
            for (const item of items) {
                const originalValue = (Number(item.unit_price) || 0)
                    * (Number(item.quantity) || 0)
                const returnedValue = (item.distribution_returns || [])
                    .reduce((sum, itemReturn) =>
                        sum + (Number(itemReturn.beneficiary_credit) || 0), 0)
                total += Math.max(0, originalValue - returnedValue)
            }
        } else {
            total = Number(transaction.total_value) || 0
        }
        totals.set(beneficiaryId, (totals.get(beneficiaryId) || 0) + total)
    }

    return { year, totals }
}

export function withBudgetSummary(beneficiary, usedAmount, year, limitAmount = 20000, thresholdAmount = 300) {
    const used = Math.max(0, Number(usedAmount) || 0)
    const limit = Number(limitAmount) || 20000
    const threshold = Number(thresholdAmount) || 300
    return {
        ...beneficiary,
        budget_year: year,
        annual_budget_amount: limit,
        budget_used_amount: used,
        budget_remaining_amount: Math.max(0, limit - used),
        budget_outstanding_amount: Math.max(0, used - limit),
        budget_threshold: threshold
    }
}

export async function getMyBeneficiaryBudgetSummary() {
    const { data: { user }, error: authError } =
        await supabase.auth.getUser()
    if (authError) throw new Error(authError.message)
    if (!user) throw new Error('You must be signed in to view your budget.')

    const { data: linkedBeneficiary, error: beneficiaryError } = await supabase
        .from('beneficiaries')
        .select('beneficiary_id, eligibility, profile_id')
        .eq('profile_id', user.id)
        .is('archived_at', null)
        .maybeSingle()

    if (beneficiaryError) throw new Error(beneficiaryError.message)
    if (!linkedBeneficiary) {
        throw new Error('Your account is not linked to an active beneficiary record.')
    }

    const { year, totals } = await getCurrentYearDispensedTotals([
        linkedBeneficiary.beneficiary_id
    ])
    const used = totals.get(String(linkedBeneficiary.beneficiary_id)) || 0
    const settings = await getBeneficiaryBudgetSettings()
    const limit = Number(settings.annual_beneficiary_budget) || 20000
    const threshold = Number(settings.budget_threshold) || 300
    const summary = withBudgetSummary(linkedBeneficiary, used, year, limit, threshold)
    const remaining = summary.budget_remaining_amount
    const outstanding = summary.budget_outstanding_amount
    const status = used >= limit + threshold
        ? 'Not Eligible'
        : remaining <= 500
            ? 'Low Budget'
            : 'Normal'

    return {
        year,
        limit,
        threshold,
        used: summary.budget_used_amount,
        remaining,
        outstanding,
        carryover: 0,
        status,
        dispensable: Math.max(limit + threshold - used, 0)
    }
}

/* -------------------------------------------------------------------------
 * Read
 * ---------------------------------------------------------------------- */

export async function getBeneficiaries({
    search = '',
    type = 'All',
    page = 1,
    pageSize = 10
} = {}) {
    const { data, error } = await supabase.rpc('get_beneficiaries_page', {
        p_limit: pageSize,
        p_offset: (page - 1) * pageSize,
        p_search: search?.trim() || null,
        p_type: type === 'All' ? null : type
    })

    if (error) return { data: [], count: 0, error }

    return {
        data: data?.rows ?? [],
        count: data?.total ?? 0,
        error: null
    }
}

export async function getBeneficiaryDispensingEligibility(beneficiaryId) {
    const { data, error } = await supabase.rpc('get_beneficiary_dispensing_eligibility', {
        p_beneficiary_id: beneficiaryId
    })

    if (error) throw new Error(error.message)
    return Array.isArray(data) ? data[0] || null : data
}

export async function getBeneficiaryCount() {
    const { data, error } = await supabase.rpc('get_beneficiary_count')

    if (error) {
        console.error('Error in getBeneficiaryCount:', error.message)
        return { count: 0, error }
    }
    return { count: data, error: null }
}

/* -------------------------------------------------------------------------
 * Create / update (beneficiary + login account)
 * ---------------------------------------------------------------------- */

export async function addBeneficiary(beneficiaryData) {
    try {
        const payload = { ...beneficiaryData }
        delete payload.beneficiary_code
        const email = String(payload.email || '').trim().toLowerCase()
        const password = String(payload.password || '')

        if (!email || !EMAIL_PATTERN.test(email)) {
            throw new Error('Enter a valid beneficiary email address.')
        }
        if (password.length < 8) {
            throw new Error('Password must be at least 8 characters.')
        }
        if (payload.password_confirmation !== undefined
            && password !== payload.password_confirmation) {
            throw new Error('Passwords do not match.')
        }

        // The account credentials travel as top-level fields, not inside the
        // beneficiary record.
        delete payload.email
        delete payload.password
        delete payload.password_confirmation

        const { data, error } = await supabase.functions.invoke('manage-accounts', {
            body: { action: 'create_beneficiary', email, password, beneficiary: payload }
        })
        if (error) throw error
        if (data?.error) throw new Error(data.error)

        return {
            data: data?.beneficiary,
            temporaryPassword: data?.temporaryPassword || null,
            accountEmail: data?.accountEmail || email,
            error: null
        }
    } catch (error) {
        console.error('Error in addBeneficiary service:', error.message)
        return { data: null, temporaryPassword: null, accountEmail: null, error }
    }
}

export async function addBeneficiaryRecordOnly(beneficiaryData) {
    try {
        const payload = { ...beneficiaryData }
        delete payload.beneficiary_code
        const { data, error } = await supabase
            .from('beneficiaries')
            .insert([payload])
            .select()
            .single()

        if (error) throw error
        return { data, error: null }
    } catch (error) {
        console.error('Error in addBeneficiaryRecordOnly service:', error.message)
        return { data: null, error }
    }
}

export async function updateBeneficiary(beneficiaryId, beneficiaryData) {
    try {
        const payload = { ...beneficiaryData }
        delete payload.beneficiary_code
        const email = String(payload.email || '').trim().toLowerCase()
        const password = String(payload.password || '')

        if (email && !EMAIL_PATTERN.test(email)) {
            throw new Error('Enter a valid beneficiary email address.')
        }
        if (password && password.length < 8) {
            throw new Error('Password must be at least 8 characters.')
        }
        if (payload.password_confirmation !== undefined
            && payload.password_confirmation !== password) {
            throw new Error('Passwords do not match.')
        }

        const beneficiaryPayload = { ...payload }
        delete beneficiaryPayload.email
        delete beneficiaryPayload.password
        delete beneficiaryPayload.password_confirmation

        // Never let an edit form overwrite verification data.
        delete beneficiaryPayload.verification_status
        delete beneficiaryPayload.verified_at
        delete beneficiaryPayload.verified_by

        if (email) {
            const { data: accountData, error: accountError } =
                await supabase.functions.invoke('manage-accounts', {
                    body: {
                        action: 'update_beneficiary_account',
                        beneficiaryId,
                        email,
                        password,
                        beneficiary: beneficiaryPayload,
                        firstName: beneficiaryPayload.first_name,
                        middleName: beneficiaryPayload.middle_name,
                        lastName: beneficiaryPayload.last_name,
                        contactNumber: beneficiaryPayload.contact_number,
                        barangay: beneficiaryPayload.barangay
                    }
                })
            if (accountError) throw accountError
            if (accountData?.error) throw new Error(accountData.error)

            const { data, error } = await supabase
                .from('beneficiaries')
                .select('*')
                .eq('beneficiary_id', beneficiaryId)
                .single()
            if (error) throw error
            return { data, error: null }
        }

        // No email entered: update the beneficiary record only.
        const { data, error } = await supabase
            .from('beneficiaries')
            .update(beneficiaryPayload)
            .eq('beneficiary_id', beneficiaryId)
            .select()
            .single()
        if (error) throw error
        return { data, error: null }
    } catch (error) {
        console.error('Error in updateBeneficiary service:', error.message)
        return { data: null, error }
    }
}

export async function resetBeneficiaryPassword(beneficiaryId) {
    try {
        const { data, error } = await supabase.functions.invoke('manage-accounts', {
            body: { action: 'reset_beneficiary_password', beneficiaryId }
        })
        if (error) throw error
        if (data?.error) throw new Error(data.error)
        return { temporaryPassword: data?.temporaryPassword || null, error: null }
    } catch (error) {
        console.error('Error resetting beneficiary password:', error.message)
        return { temporaryPassword: null, error }
    }
}

/* -------------------------------------------------------------------------
 * Verification (separate from eligibility)
 * ---------------------------------------------------------------------- */

export async function setBeneficiaryVerification(beneficiaryId, verificationStatus) {
    if (!['verified', 'not_verified'].includes(verificationStatus)) {
        return { data: null, error: new Error('Unsupported verification status.') }
    }

    try {
        const { data, error } = await supabase.rpc('set_beneficiary_verification', {
            p_beneficiary_id: beneficiaryId,
            p_status: verificationStatus
        })
        if (error) throw error

        const row = Array.isArray(data) ? data[0] : data
        if (!row || row.verification_status !== verificationStatus) {
            throw new Error('Verification was not saved. Please try again.')
        }
        return { data: row, error: null }
    } catch (error) {
        console.error('Error updating beneficiary verification:', error.message)
        return { data: null, error }
    }
}

/* -------------------------------------------------------------------------
 * Eligibility / delete
 * ---------------------------------------------------------------------- */

export async function setBeneficiaryEligibility(beneficiaryId, eligibility) {
    if (!['Pending', 'Approved', 'Rejected'].includes(eligibility)) {
        return { data: null, error: new Error('Unsupported beneficiary eligibility status.') }
    }

    try {
        const { data, error } = await supabase
            .from('beneficiaries')
            .update({ eligibility })
            .eq('beneficiary_id', beneficiaryId)
            .select()
            .single()

        if (error) throw error
        return { data, error: null }
    } catch (error) {
        console.error('Error updating beneficiary eligibility:', error.message)
        return { data: null, error }
    }
}

export async function deleteBeneficiary(beneficiaryId) {
    try {
        const { error } = await supabase
            .from('beneficiaries')
            .delete()
            .eq('beneficiary_id', beneficiaryId)

        if (error) throw error
        return { error: null }
    } catch (error) {
        console.error('Error deleting beneficiary:', error.message)
        return { error }
    }
}