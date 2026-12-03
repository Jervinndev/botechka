import { supabase } from '../supabase/supabase.js'

export async function getDistributionPurposes() {
    const { data, error } = await supabase
        .from('distribution_purposes')
        .select('purpose_id, purpose_name, description')
        .order('purpose_name', { ascending: true })

    if (error) throw new Error(error.message)

    return data
}

export async function addDistributionPurpose({ purposeName, description }) {
    const { data, error } = await supabase
        .from('distribution_purposes')
        .insert({
            purpose_name: purposeName.trim(),
            description: description.trim() || null
        })
        .select('purpose_id, purpose_name, description')
        .single()

    if (error) throw new Error(error.message)

    return data
}

export async function getDistributionTransactions() {
    const { data, error } = await supabase
        .from('distribution_transactions')
        .select(`
            distribution_transaction_id,
            medicine_request_id,
            distribution_date,
            purpose,
            remarks,
            total_value,
            user_id,
            created_by,
            dispensed_by_name,
            dispensed_by_role,
            beneficiaries(first_name, middle_name, last_name, suffix, beneficiary_type),
            returned_at,
            voided_at,
            distribution_items(
                distribution_item_id, quantity, unit_price, medicine_name, medicine_image_url, unit,
                medicine:medicines(category, dosage, unit),
                distribution_returns(*)
            )
        `)
        .order('distribution_date', { ascending: false })

    if (error) throw new Error(error.message)

    return data
}

export async function returnDistributionItems({ transactionId, items }) {
    const { data, error } = await supabase.rpc('return_distribution_items', {
        p_distribution_transaction_id: transactionId,
        p_items: items.map(({ distributionItemId, quantity, condition }) => ({
            distribution_item_id: distributionItemId,
            quantity: Number(quantity),
            medicine_condition: condition
        }))
    })

    if (error) throw new Error(error.message)

    return data
}

export async function voidDistributionTransaction(transactionId) {
    const { data, error } = await supabase.rpc('void_distribution_with_benefit_credit', {
        p_distribution_transaction_id: transactionId
    })

    if (error) throw new Error(error.message)

    return data
}

export async function dispenseDistribution({
    beneficiaryId,
    distributionDate,
    purpose,
    items,
    medicineRequestId = null,
    remarks = null
}) {
    if (!Array.isArray(items) || items.length === 0) {
        throw new Error('Select at least one medicine before dispensing.')
    }

    const selectedItems = items.map(({ id, quantity }) => ({
        medicineId: id,
        quantity: Number(quantity)
    }))
    if (selectedItems.some(({ medicineId, quantity }) =>
        !medicineId || !Number.isInteger(quantity) || quantity <= 0
    )) {
        throw new Error('Each selected medicine must have a valid ID and a positive whole-number quantity.')
    }
    if (new Set(selectedItems.map(({ medicineId }) => medicineId)).size !== selectedItems.length) {
        throw new Error('A medicine can only be listed once in a dispensing transaction.')
    }

    const { data, error } = await supabase.rpc('dispense_distribution_workflow', {
        p_beneficiary_id: beneficiaryId,
        p_distribution_date: distributionDate,
        p_purpose: purpose,
        p_items: selectedItems.map(({ medicineId, quantity }) => ({
            medicine_id: medicineId,
            quantity
        })),
        p_remarks: remarks,
        p_medicine_request_id: medicineRequestId
    })

    if (error) throw new Error(error.message)

    return data
}
