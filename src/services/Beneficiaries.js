import { supabase } from '../supabase/supabase.js'

const annualBudget = 20000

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
        .select('beneficiary_id, user_id, total_value, distribution_date, created_at, voided_at, returned_at')
        .gte('distribution_date', `${year}-01-01T00:00:00+08:00`)
        .lt('distribution_date', `${year + 1}-01-01T00:00:00+08:00`)
        .is('voided_at', null)
        .is('returned_at', null)
        .in('beneficiary_id', ids)

    if (error) throw new Error(error.message)

    for (const transaction of data || []) {
        const beneficiaryId = String(transaction.beneficiary_id)
        const total = Number(transaction.total_value) || 0
        totals.set(beneficiaryId, (totals.get(beneficiaryId) || 0) + total)
    }

    return { year, totals }
}

export function withBudgetSummary(beneficiary, usedAmount, year) {
    const used = Math.max(0, Number(usedAmount) || 0)
    return {
        ...beneficiary,
        budget_year: year,
        annual_budget_amount: annualBudget,
        budget_used_amount: used,
        budget_remaining_amount: Math.max(0, annualBudget - used),
        budget_outstanding_amount: Math.max(0, used - annualBudget)
    }
}

export async function getBeneficiaries() {
    try {
        const { data, error } = await supabase
            .from('beneficiaries')
            .select('*')
            .is('archived_at', null)
            .order('created_at', { ascending: false })

        if (error) throw error
        const beneficiaries = data || []
        const { year, totals } = await getCurrentYearDispensedTotals(
            beneficiaries.map((beneficiary) => beneficiary.beneficiary_id)
        )

        return {
            data: beneficiaries.map((beneficiary) => withBudgetSummary(
                beneficiary,
                totals.get(String(beneficiary.beneficiary_id)) || 0,
                year
            )),
            error: null
        }
    } catch (error) {
        console.error('Error in getBeneficiaries service:', error.message)
        return { data: null, error }
    }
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
        const { data, error } = await supabase
            .from('beneficiaries')
            .insert([beneficiaryData])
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
        const { data, error } = await supabase
            .from('beneficiaries')
            .update(beneficiaryData)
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
