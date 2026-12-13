import { supabase } from '../supabase/supabase'

export async function getSuppliers({ includeArchived = false } = {}) {
    let query = supabase.from('suppliers')
        .select('id, supplier_code, company_name, contact_person, contact_number, email, location, supplier_type, archived_at, created_at, updated_at')
        .order('created_at', { ascending: false })
    query = includeArchived ? query.not('archived_at', 'is', null) : query.is('archived_at', null)
    const { data, error } = await query
    if (error) throw new Error(`Unable to retrieve supplier records: ${error.message}`)
    return data || []
}

export async function saveSupplier(supplier) {
    const optionalText = (value) => String(value ?? '').trim() || null
    const payload = {
        company_name: String(supplier.company_name || '').trim(),
        contact_person: optionalText(supplier.contact_person),
        contact_number: optionalText(supplier.contact_number),
        email: optionalText(supplier.email),
        location: optionalText(supplier.location),
        supplier_type: supplier.supplier_type || 'Private',
        updated_at: new Date().toISOString()
    }

    let query = supabase.from('suppliers')
    if (supplier.id) query = query.update(payload).eq('id', supplier.id)
    else query = query.insert(payload)

    const { data, error } = await query.select().single()
    if (error) throw new Error(error.message)
    return data
}

export async function archiveSupplier(supplierId) {
    const { error } = await supabase.from('suppliers')
        .update({ archived_at: new Date().toISOString(), updated_at: new Date().toISOString() })
        .eq('id', supplierId)
    if (error) throw new Error(error.message)
}

export async function restoreSupplier(supplierId) {
    const { error } = await supabase.from('suppliers')
        .update({ archived_at: null, updated_at: new Date().toISOString() })
        .eq('id', supplierId)
    if (error) throw new Error(error.message)
}

export async function deleteSupplier(supplierId) {
    const { error } = await supabase.from('suppliers').delete().eq('id', supplierId)
    if (error) throw new Error(error.message)
}
