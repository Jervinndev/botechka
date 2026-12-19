import { supabase } from '../supabase/supabase.js'
import { getLocalDateString } from '../utils/dates.js'

function toTitleCase(value) {
    if (!value) return value

    return String(value)
        .toLowerCase()
        .replace(/\b[a-z]/g, char => char.toUpperCase())
}


export async function getMedicines() {
    const { data, error } = await supabase
        .from('medicines')
        .select('*')
        .is('archived_at', null)
        .order('created_at', { ascending: false })

    if (error) throw new Error(error.message)

    if (!data.length) return data

    const { data: batches, error: batchesError } = await supabase
        .from('medicine_batches')
        .select('medicine_id, quantity, expiration_date, status')
        .in('medicine_id', data.map((medicine) => medicine.id))

    if (batchesError) throw new Error(batchesError.message)

    const today = getLocalDateString()
    const availableByMedicine = new Map()
    for (const batch of batches) {
        if (Number(batch.quantity) <= 0 ||
            ['disposed', 'archived'].includes(String(batch.status || '').toLowerCase()) ||
            !batch.expiration_date ||
            batch.expiration_date < today) continue

        availableByMedicine.set(
            batch.medicine_id,
            (availableByMedicine.get(batch.medicine_id) || 0) + Number(batch.quantity)
        )
    }

    return data.map((medicine) => ({
        ...medicine,
        quantity: Math.min(
            Math.max(0, Number(medicine.quantity) || 0),
            availableByMedicine.get(medicine.id) || 0
        )
    }))
}


export async function getMedicineInventoryBatches() {
    const { data: medicines, error: medicineError } = await supabase
        .from('medicines')
        .select('*')
        .is('archived_at', null)
        .order('created_at', { ascending: false })

    if (medicineError) throw new Error(medicineError.message)
    if (!medicines?.length) return []

    const medicineById = new Map(
        medicines.map((medicine) => [medicine.id, medicine])
    )

    const { data: batches, error: batchError } = await supabase
        .from('medicine_batches')
        .select('*')
        .in('medicine_id', medicines.map((medicine) => medicine.id))
        .order('expiration_date', { ascending: true })

    if (batchError) throw new Error(batchError.message)

    return (batches || [])
        .filter((batch) => medicineById.has(batch.medicine_id))
        .map((batch) => {
            const medicine = medicineById.get(batch.medicine_id)


            return {
                ...medicine,
                ...batch,

                id: medicine.id,
                medicine_id: medicine.medicine_id,
                batch_id: batch.id,

                image_url: medicine.image_url,

                medicine_name: toTitleCase(medicine.medicine_name),
                brand_name: toTitleCase(medicine.brand_name),
                category: toTitleCase(medicine.category),

                medicine_quantity: Number(medicine.quantity) || 0,
                quantity: Number(batch.quantity) || 0
            }

        })
}


export async function getCategories() {
    const { data, error } = await supabase
        .from('medicine_categories')
        .select('*')
        .is('archived_at', null)
        .order('created_at', { ascending: false })

    if (error) throw new Error(error.message)

    return data
}

export async function getDosages() {
    const { data, error } = await supabase
        .from('medicine_dosages')
        .select('id, name')
        .order('name', { ascending: true })

    if (error) throw new Error(error.message)

    return data
}

export async function getUnits() {
    const { data, error } = await supabase
        .from('medicine_units')
        .select('id, name')
        .order('name', { ascending: true })

    if (error) throw new Error(error.message)

    return data
}

export async function getMedicinesByCategory(categoryName) {
    const { data, error } = await supabase
        .from('medicines')
        .select('*')
        .eq('category', categoryName)
        .is('archived_at', null)
        .order('medicine_name', { ascending: true })

    if (error) throw new Error(error.message)

    return data
}