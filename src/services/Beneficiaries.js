import { supabase } from '../supabase/supabase.js'
import { getBeneficiaryBudgetSettings } from './BeneficiaryBudget.js'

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

// Ipalit sa kasalukuyang getBeneficiaries sa services/Beneficiaries.js
// Siguraduhing may import ng supabase sa taas ng file (nandoon na malamang):
// import { supabase } from '../supabase/supabase'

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

export async function addBeneficiary(beneficiaryData) {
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
        console.error('Error in addBeneficiary service:', error.message)
        return { data: null, error }
    }
}

export async function updateBeneficiary(beneficiaryId, beneficiaryData) {
    try {
        const payload = { ...beneficiaryData }
        delete payload.beneficiary_code
        const { data, error } = await supabase
            .from('beneficiaries')
            .update(payload)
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
