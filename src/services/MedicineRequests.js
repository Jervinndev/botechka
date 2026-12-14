import { supabase } from '../supabase/supabase.js'
import { getMedicines } from './Fetches.js'
import { getMyBeneficiaryBudgetSummary } from './Beneficiaries.js'

const requestFields = `
    request_id,
    requester_id,
    beneficiary_name,
    beneficiary_type,
    medicine_id,
    medicine_name,
    medicine_dosage,
    medicine_unit,
    quantity,
    purpose,
    pickup_instructions,
    pickup_date,
    pickup_time,
    approved_at,
    instructions_seen_at,
    prescription_path,
    status,
    created_at,
    reviewed_at,
    rejection_reason,
    rejection_reason_code,
    rejection_reason_other,
    medicine_request_items (
        request_item_id,
        medicine_id,
        medicine_name,
        medicine_dosage,
        medicine_unit,
        quantity,
        requested_quantity,
        approved_quantity,
        change_status,
        original_medicine_id,
        original_medicine_name,
        unit_price
    )
`

function withRequestItems(request) {
    return {
        ...request,
        items: request.medicine_request_items?.length
            ? request.medicine_request_items.map((item) => ({
                ...item,
                quantity: item.approved_quantity ?? item.quantity,
                requested_quantity: item.requested_quantity ?? item.quantity,
                approved_quantity: item.approved_quantity ?? item.quantity
            }))
            : [{
                medicine_id: request.medicine_id,
                medicine_name: request.medicine_name,
                medicine_dosage: request.medicine_dosage,
                medicine_unit: request.medicine_unit,
                quantity: request.quantity,
                unit_price: 0
            }]
    }
}

export async function getAvailableRequestMedicines() {
    const medicines = await getMedicines()
    return medicines
        .filter((medicine) => Number(medicine.quantity) > 0)
        .map((medicine) => ({
            id: medicine.id,
            medicine_name: medicine.medicine_name,
            category: medicine.category,
            dosage: medicine.dosage,
            unit: medicine.unit,
            quantity: medicine.quantity,
            price: medicine.price
        }))
}

export async function getMyAnnualAllowance() {
    return getMyBeneficiaryBudgetSummary()
}

export async function getMyMedicineRequests() {
    const { data: { user }, error: authError } = await supabase.auth.getUser()

    if (authError) throw new Error(authError.message)
    if (!user) throw new Error('You must be signed in to view your requests.')

    const { data, error } = await supabase
        .from('medicine_requests')
        .select(requestFields)
        .eq('requester_id', user.id)
        .order('created_at', { ascending: false })

    if (error) throw new Error(error.message)

    const requests = data || []
    if (!requests.length) return []

    const { data: distributions, error: distributionError } = await supabase
        .from('distribution_transactions')
        .select('medicine_request_id, dispensed_by_name, total_value')
        .in('medicine_request_id', requests.map((request) => request.request_id))

    if (distributionError) throw new Error(distributionError.message)

    const distributionByRequest = new Map((distributions || []).map((distribution) => [
        String(distribution.medicine_request_id),
        distribution
    ]))

    return requests.map((request) => {
        const distribution = distributionByRequest.get(String(request.request_id))
        return {
            ...withRequestItems(request),
            dispensed_by_name: distribution?.dispensed_by_name || null,
            total_value: distribution?.total_value ?? null
        }
    })
}

export async function getAllMedicineRequests() {
    const { data, error } = await supabase
        .from('medicine_requests')
        .select(requestFields)
        .order('created_at', { ascending: false })

    if (error) throw new Error(error.message)

    return (data || []).map(withRequestItems)
}

export async function getActiveMedicineRequestsForBeneficiary(beneficiaryId) {
    if (!beneficiaryId) throw new Error('Choose a beneficiary to check existing requests.')

    const { data: beneficiary, error: beneficiaryError } = await supabase
        .from('beneficiaries')
        .select('profile_id')
        .eq('beneficiary_id', beneficiaryId)
        .maybeSingle()

    if (beneficiaryError) throw new Error(beneficiaryError.message)
    if (!beneficiary?.profile_id) {
        throw new Error('This beneficiary has no linked account, so existing requests cannot be checked.')
    }

    const { data, error } = await supabase
        .from('medicine_requests')
        .select(requestFields)
        .eq('requester_id', beneficiary.profile_id)
        .in('status', ['pending', 'approved', 'ready_to_dispense'])
        .order('created_at', { ascending: false })

    if (error) throw new Error(error.message)

    return (data || []).map(withRequestItems)
}

export async function submitMedicineRequest({ items, purpose, beneficiaryType, prescriptionFile }) {
    const { data: { user }, error: authError } = await supabase.auth.getUser()

    if (authError) throw new Error(authError.message)
    if (!user) throw new Error('You must be signed in to submit a request.')

    const extensionByType = {
        'application/pdf': 'pdf',
        'image/jpeg': 'jpg',
        'image/png': 'png',
        'image/webp': 'webp'
    }
    const extension = extensionByType[prescriptionFile?.type]

    if (!prescriptionFile || !extension) {
        throw new Error('Upload your prescription as a PDF, JPG, PNG, or WebP file.')
    }
    if (prescriptionFile.size > 5 * 1024 * 1024) {
        throw new Error('The prescription file must be 5 MB or smaller.')
    }

    const prescriptionPath = `${user.id}/${crypto.randomUUID()}.${extension}`
    const { error: uploadError } = await supabase.storage
        .from('medicine-prescriptions')
        .upload(prescriptionPath, prescriptionFile, { contentType: prescriptionFile.type, upsert: false })

    if (uploadError) throw new Error(uploadError.message)

    const { data, error } = await supabase.rpc('submit_medicine_request_multi', {
        p_medicines: items.map(({ medicineId, quantity }) => ({
            medicine_id: medicineId,
            quantity: Number(quantity)
        })),
        p_purpose: purpose.trim() || null,
        p_beneficiary_type: beneficiaryType,
        p_prescription_path: prescriptionPath
    })

    if (error) {
        const { error: cleanupError } = await supabase.storage
            .from('medicine-prescriptions')
            .remove([prescriptionPath])
        if (cleanupError) console.error('Failed to remove an unlinked prescription upload:', cleanupError.message)
        throw new Error(error.message)
    }

    return data
}

export async function cancelMedicineRequest(requestId) {
    const { error } = await supabase.rpc('cancel_medicine_request', {
        p_request_id: requestId
    })

    if (error) throw new Error(error.message)
}

export async function updateMedicineRequestStatus(requestId, {
    status,
    rejectionReasonCode = null,
    rejectionReasonOther = null,
    pickupInstructions = null,
    pickupDate = null,
    pickupTime = null,
    items = null
}) {
    if (!['approved', 'rejected'].includes(status)) {
        throw new Error('Choose a valid request status.')
    }

    const { error } = await supabase.rpc('review_medicine_request', {
        p_request_id: requestId,
        p_status: status,
        p_rejection_reason_code: rejectionReasonCode,
        p_rejection_reason_other: rejectionReasonOther,
        p_pickup_instructions: pickupInstructions,
        p_pickup_date: pickupDate,
        p_pickup_time: pickupTime,
        p_items: items
    })
    if (error) throw new Error(error.message)
}

export async function markMedicineRequestReady(requestId) {
    const { error } = await supabase.rpc('mark_medicine_request_ready', {
        p_request_id: requestId
    })
    if (error) throw new Error(error.message)
}

export async function getDispensableMedicineRequests() {
    const { data, error } = await supabase
        .from('medicine_requests')
        .select(requestFields)
        .in('status', ['approved', 'ready_to_dispense'])
        .order('created_at', { ascending: false })

    if (error) throw new Error(error.message)

    return (data || []).map(withRequestItems)
}

export async function getPrescriptionUrl(path) {
    const { data, error } = await supabase.storage
        .from('medicine-prescriptions')
        .createSignedUrl(path, 60)

    if (error) throw new Error(error.message)

    return data.signedUrl
}
