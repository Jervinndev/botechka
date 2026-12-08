import { supabase } from '../supabase/supabase.js'

export async function getBeneficiaries() {
    try {
        const { data, error } = await supabase
            .from('beneficiaries')
            .select('*')
            .is('archived_at', null)
            .order('created_at', { ascending: false })

        if (error) throw error
        return { data, error: null }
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
