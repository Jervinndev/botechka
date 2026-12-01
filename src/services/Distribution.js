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
    const { data: { user }, error: authError } = await supabase.auth.getUser()
    if (authError) throw new Error(authError.message)
    if (!user) throw new Error('You must be signed in to dispense medicines.')
    if (!Array.isArray(items) || items.length === 0) {
        throw new Error('Select at least one medicine before dispensing.')
    }

    const { data: profile, error: profileError } = await supabase
        .from('profiles')
        .select('fname, mname, lname, role')
        .eq('id', user.id)
        .single()

    if (profileError) throw new Error(profileError.message)
    if (!['admin', 'personnel'].includes(String(profile.role || '').toLowerCase())) {
        throw new Error('Only signed-in staff can dispense medicines.')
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

    let request = null
    let requestItems = []
    if (medicineRequestId) {
        const { data, error } = await supabase
            .from('medicine_requests')
            .select(`
                request_id,
                requester_id,
                status,
                medicine_request_items(medicine_id, quantity, unit_price)
            `)
            .eq('request_id', medicineRequestId)
            .single()

        if (error) throw new Error(error.message)
        if (!['approved', 'ready_to_dispense'].includes(data.status)) {
            throw new Error('Only approved requests can be dispensed.')
        }
        request = data
        requestItems = data.medicine_request_items || []

        const { data: beneficiary, error: beneficiaryError } = await supabase
            .from('beneficiaries')
            .select('profile_id')
            .eq('beneficiary_id', beneficiaryId)
            .is('archived_at', null)
            .maybeSingle()

        if (beneficiaryError) throw new Error(beneficiaryError.message)
        if (!beneficiary || beneficiary.profile_id !== request.requester_id) {
            throw new Error('The selected beneficiary does not own this medicine request.')
        }

        const requestItemByMedicine = new Map(requestItems.map((item) => [item.medicine_id, item]))
        if (requestItems.length !== selectedItems.length || selectedItems.some(({ medicineId, quantity }) => {
            const requestedItem = requestItemByMedicine.get(medicineId)
            return !requestedItem || Number(requestedItem.quantity) !== quantity
        })) {
            throw new Error('Dispensing quantities must match the approved request.')
        }
    }

    const medicineIds = selectedItems.map(({ medicineId }) => medicineId)
    const { data: medicines, error: medicinesError } = await supabase
        .from('medicines')
        .select('id, medicine_name, image_url, unit, price, quantity')
        .in('id', medicineIds)
        .is('archived_at', null)

    if (medicinesError) throw new Error(medicinesError.message)

    const medicineById = new Map((medicines || []).map((medicine) => [medicine.id, medicine]))
    const requestItemByMedicine = new Map(requestItems.map((item) => [item.medicine_id, item]))
    const preparedItems = selectedItems.map(({ medicineId, quantity }) => {
        const medicine = medicineById.get(medicineId)
        if (!medicine) throw new Error('A selected medicine is no longer available in inventory.')

        const availableQuantity = Number(medicine.quantity)
        if (!Number.isInteger(availableQuantity) || quantity > availableQuantity) {
            throw new Error(
                `Insufficient Quantity: ${medicine.medicine_name} has ${Math.max(0, availableQuantity || 0)} available.`
            )
        }

        const unitPrice = Number(request
            ? requestItemByMedicine.get(medicineId).unit_price
            : medicine.price)
        if (!Number.isFinite(unitPrice) || unitPrice < 0) {
            throw new Error(`Invalid unit price for ${medicine.medicine_name}.`)
        }

        return {
            medicineId,
            quantity,
            medicine,
            availableQuantity,
            unitPrice
        }
    })
    const totalValue = preparedItems.reduce(
        (total, item) => total + Math.round(item.unitPrice * 100) * item.quantity,
        0
    ) / 100
    const now = new Date().toISOString()
    const dispenserName = [profile.fname, profile.mname, profile.lname]
        .map((name) => String(name || '').trim())
        .filter(Boolean)
        .join(' ') || 'Unknown User'
    const dispenserRole = String(profile.role || 'N/A').replace(/_/g, ' ')
    const updatedStock = []
    let transactionId = null

    try {
        const { data: transaction, error: transactionError } = await supabase
            .from('distribution_transactions')
            .insert({
                beneficiary_id: beneficiaryId,
                user_id: user.id,
                distribution_date: distributionDate,
                purpose,
                remarks,
                created_by: user.id,
                created_at: now,
                updated_by: user.id,
                updated_at: now,
                returned_at: null,
                voided_at: null,
                medicine_request_id: medicineRequestId,
                dispensed_by_name: dispenserName,
                dispensed_by_role: dispenserRole,
                total_value: totalValue
            })
            .select('distribution_transaction_id')
            .single()

        if (transactionError) throw transactionError
        transactionId = transaction.distribution_transaction_id

        const distributionItems = preparedItems.map((item) => ({
            distribution_transaction_id: transactionId,
            medicine_id: item.medicineId,
            medicine_name: item.medicine.medicine_name,
            medicine_image_url: item.medicine.image_url,
            quantity: item.quantity,
            unit: item.medicine.unit,
            unit_price: item.unitPrice
        }))
        const { error: itemsError } = await supabase
            .from('distribution_items')
            .insert(distributionItems)

        if (itemsError) throw itemsError

        for (const item of preparedItems) {
            const remainingQuantity = item.availableQuantity - item.quantity
            const { data, error } = await supabase
                .from('medicines')
                .update({ quantity: remainingQuantity })
                .eq('id', item.medicineId)
                .eq('quantity', item.availableQuantity)
                .select('id')
                .maybeSingle()

            if (error) throw error
            if (!data) {
                throw new Error(
                    `Stock for ${item.medicine.medicine_name} changed during dispensing. Refresh inventory and try again.`
                )
            }
            updatedStock.push({
                medicineId: item.medicineId,
                previousQuantity: item.availableQuantity,
                dispensedQuantity: remainingQuantity
            })
        }

        if (request) {
            const { data, error } = await supabase
                .from('medicine_requests')
                .update({ status: 'completed', fulfilled_at: now })
                .eq('request_id', medicineRequestId)
                .in('status', ['approved', 'ready_to_dispense'])
                .select('request_id')
                .maybeSingle()

            if (error) throw error
            if (!data) throw new Error('The request is no longer available for dispensing.')
        }

        return transactionId
    } catch (error) {
        const cleanupErrors = []

        for (const stock of updatedStock.reverse()) {
            const { data, error: rollbackError } = await supabase
                .from('medicines')
                .update({ quantity: stock.previousQuantity })
                .eq('id', stock.medicineId)
                .eq('quantity', stock.dispensedQuantity)
                .select('id')
                .maybeSingle()

            if (rollbackError) {
                cleanupErrors.push(`Could not restore medicine stock: ${rollbackError.message}`)
            } else if (!data) {
                cleanupErrors.push('Could not restore medicine stock because it changed again.')
            }
        }

        if (transactionId !== null) {
            const { data, error: cleanupError } = await supabase
                .from('distribution_transactions')
                .delete()
                .eq('distribution_transaction_id', transactionId)
                .select('distribution_transaction_id')
                .maybeSingle()

            if (cleanupError) {
                cleanupErrors.push(`Could not remove the incomplete dispensing record: ${cleanupError.message}`)
            } else if (!data) {
                cleanupErrors.push('Could not remove the incomplete dispensing record.')
            }
        }

        const message = error?.message || 'Unable to dispense these medicines.'
        if (cleanupErrors.length) {
            throw new Error(`${message}\n\nCleanup warning: ${cleanupErrors.join(' ')}`)
        }
        throw new Error(message)
    }
}
