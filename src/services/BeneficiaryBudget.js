import { supabase } from '../supabase/supabase.js'

export const DEFAULT_BENEFICIARY_BUDGET = {
    annual_beneficiary_budget: 20000,
    budget_threshold: 300
}

export async function getBeneficiaryBudgetSettings() {
    const { data, error } = await supabase
        .from('system_beneficiary_budget_settings')
        .select('annual_beneficiary_budget, budget_threshold')
        .eq('singleton', true)
        .maybeSingle()

    if (error) throw new Error(error.message)

    return {
        ...DEFAULT_BENEFICIARY_BUDGET,
        ...(data || {})
    }
}

export async function saveBeneficiaryBudgetSettings(settings) {
    const { data, error } = await supabase
        .from('system_beneficiary_budget_settings')
        .upsert({
            singleton: true,
            annual_beneficiary_budget: settings.annual_beneficiary_budget,
            budget_threshold: settings.budget_threshold
        }, { onConflict: 'singleton' })
        .select('annual_beneficiary_budget, budget_threshold')
        .single()

    if (error) throw new Error(error.message)

    return data
}
