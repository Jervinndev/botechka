import { supabase } from '../supabase/supabase.js'
import { safeLogAuditActivity } from './AuditTrail.js'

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

    await safeLogAuditActivity({
        action: 'medicine return processed',
        entityType: 'Medicine return',
        entityId: transactionId,
        details: { items }
    })

    return data
}

export async function voidDistributionTransaction(transactionId) {
    const { data, error } = await supabase.rpc('void_distribution_with_benefit_credit', {
        p_distribution_transaction_id: transactionId
    })

    if (error) throw new Error(error.message)

    await safeLogAuditActivity({
        action: 'dispensing voided',
        entityType: 'Distribution',
        entityId: transactionId,
        details: {}
    })

    return data
}

export async function dispenseDistribution({
    beneficiaryId,
    purpose,
    items,
    medicineRequestId = null,
    remarks = null
}) {
    if (!Array.isArray(items) || items.length === 0) {
        throw new Error('Select at least one medicine before dispensing.')
    }

    // Get authenticated user
    const {
        data: { user },
        error: authError
    } = await supabase.auth.getUser()

    if (authError) throw new Error(authError.message)
    if (!user) throw new Error('You must be signed in to dispense medicines.')

    // Get dispenser profile
    const { data: profile, error: profileError } = await supabase
        .from('profiles')
        .select('id, fname, mname, lname, role')
        .eq('id', user.id)
        .single()

    if (profileError) throw new Error(profileError.message)

    const dispenserName = [
        profile.fname,
        profile.mname,
        profile.lname
    ].filter(Boolean).join(' ')

    if (!dispenserName || !profile.role) {
        throw new Error('Unable to retrieve dispenser name or role.')
    }

   // Validate selected medicines
    const selectedItems = items.map(item => ({
        medicineId: item.id,
        quantity: Number(item.quantity),
        unit: item.unit ?? null,
        price: Number(item.price ?? item.unit_price ?? 0),
        imageUrl: item.image_url ?? item.medicine_image_url ?? null
    }))

    if (selectedItems.some(item =>
        !item.medicineId ||
        !Number.isInteger(item.quantity) ||
        item.quantity <= 0 ||
        !Number.isFinite(item.price) ||
        item.price < 0
    )) {
        throw new Error('Each selected medicine must have a valid ID, quantity, and price.')
    }

    if (new Set(selectedItems.map(item => item.medicineId)).size !== selectedItems.length) {
        throw new Error('A medicine can only be listed once in a dispensing transaction.')
    }

    // Call SQL function using its parameters
    const { data, error } = await supabase.rpc('dispense_distribution_workflow', {
        p_beneficiary_id: beneficiaryId,
        p_dispenser_id: user.id,
        p_dispenser_name: dispenserName,
        p_dispenser_role: profile.role,
        p_distribution_date: new Date().toISOString(),
        p_items: selectedItems.map(item => ({
            medicine_id: item.medicineId,
            quantity: item.quantity,
            unit: item.unit,
            price: item.price,
            image_url: item.imageUrl
        })),
        p_medicine_request_id: medicineRequestId,
        p_purpose: purpose,
    })

    if (error) throw new Error(error.message)

    await safeLogAuditActivity({
        action: 'dispensed',
        entityType: 'Distribution',
        entityId: data,
        details: { beneficiary_id: beneficiaryId, purpose, item_count: items.length }
    })

    return data
}
