
import { supabase } from '../supabase/supabase.js'
import {
    getMyBeneficiaryBudgetSummary
} from './Beneficiaries.js'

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

    // Use the same transaction-based budget summary as the Medicine Budget page.
    const budgetSummary = await getMyBeneficiaryBudgetSummary()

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

    const beneficiaryWithBudget = {
        ...beneficiary,
        budget_year: budgetSummary.year,
        annual_budget_amount: budgetSummary.limit,
        budget_used_amount: budgetSummary.used,
        budget_remaining_amount: budgetSummary.remaining,
        budget_outstanding_amount: budgetSummary.outstanding
    }

    // Get dispensing history
    const { data: history, error: historyError } =
        await supabase
            .from('distribution_transactions')
            .select(`
                distribution_transaction_id,
                distribution_date,
                purpose,
                total_value,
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
