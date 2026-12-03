
import { supabase } from '../supabase/supabase.js'

export async function getMyBeneficiaryDashboardData() {
    const { data: { user }, error: authError } =
        await supabase.auth.getUser()

    if (authError) throw new Error(authError.message)
    if (!user) throw new Error('You must be signed in to view your dashboard.')

    const { data: linkedBeneficiary, error: linkedBeneficiaryError } =
        await supabase
            .from('beneficiaries')
            .select('beneficiary_id, profile_id')
            .eq('profile_id', user.id)
            .maybeSingle()

    if (linkedBeneficiaryError) {
        throw new Error(linkedBeneficiaryError.message)
    }

    if (!linkedBeneficiary) {
        return { beneficiary: null, history: [] }
    }

    // Get current annual benefit
    const { data: annualBenefit, error: budgetError } =
        await supabase
            .from('beneficiary_annual_benefits')
            .select('benefit_year, limit_amount, used_amount')
            .eq('requester_id', user.id)
            .eq('benefit_year', new Date().getFullYear())
            .maybeSingle()

    if (budgetError) throw new Error(budgetError.message)

    // Get beneficiary information
    const { data: beneficiary, error: beneficiaryError } =
        await supabase
            .from('beneficiaries')
            .select(`
                beneficiary_id,
                eligibility,
                next_dispensing_date
            `)
            .eq('beneficiary_id', linkedBeneficiary.beneficiary_id)
            .maybeSingle()

    if (beneficiaryError) {
        throw new Error(beneficiaryError.message)
    }

    const limitAmount = Number(annualBenefit?.limit_amount || 20000)
    const usedAmount = Number(annualBenefit?.used_amount || 0)

    const beneficiaryWithBudget = {
        ...beneficiary,
        budget_year: annualBenefit?.benefit_year || new Date().getFullYear(),
        annual_budget_amount: limitAmount,
        budget_used_amount: usedAmount,
        budget_remaining_amount: Math.max(0, limitAmount - usedAmount),
        budget_outstanding_amount: 0,
        budget_carryover_amount: 0
    }

    // Get dispensing history
    const { data: history, error: historyError } =
        await supabase
            .from('distribution_transactions')
            .select(`
                distribution_transaction_id,
                distribution_date,
                purpose,
                distribution_items(
                    quantity,
                    medicine_name,
                    unit,
                    unit_price,
                    distribution_returns(beneficiary_credit)
                )
            `)
            .eq('beneficiary_id', beneficiary.beneficiary_id)
            .is('returned_at', null)
            .is('voided_at', null)
            .order('distribution_date', { ascending: false })

    if (historyError) throw new Error(historyError.message)

    return {
        beneficiary: beneficiaryWithBudget,
        history: history || []
    }
}
