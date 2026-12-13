import { supabase } from '../supabase/supabase.js'
import { safeLogAuditActivity } from './AuditTrail.js'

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
    const annualBudget = Number(settings.annual_beneficiary_budget)
    const threshold = Number(settings.budget_threshold)
    if (!Number.isFinite(annualBudget) || annualBudget < 0
        || !Number.isFinite(threshold) || threshold < 0) {
        throw new Error('Enter valid beneficiary budget amounts.')
    }

    const { data, error } = await supabase
        .from('system_beneficiary_budget_settings')
        .upsert({
            singleton: true,
            annual_beneficiary_budget: annualBudget,
            budget_threshold: threshold
        }, { onConflict: 'singleton' })
        .select('annual_beneficiary_budget, budget_threshold')
        .single()

    if (error) throw new Error(error.message)

    await safeLogAuditActivity({
        action: 'settings updated',
        entityType: 'Beneficiary budget',
        entityId: 'singleton',
        details: {
            annual_beneficiary_budget: annualBudget,
            budget_threshold: threshold
        }
    })

    return data
}
