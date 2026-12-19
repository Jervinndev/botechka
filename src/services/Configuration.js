import { supabase } from '../supabase/supabase.js'

function buildPayload(row, fields, nullableFields = []) {
    return fields.reduce((payload, field) => {
        const value = String(row[field] ?? '').trim()
        payload[field] = nullableFields.includes(field) && !value ? null : value
        return payload
    }, {})
}

async function getRows(table, columns, orderColumn) {
    const { data, error } = await supabase
        .from(table)
        .select(columns)
        .order(orderColumn, { ascending: true })

    if (error) throw new Error(error.message)

    return data || []
}

export async function getDosageForms() {
    return getRows('medicine_dosages', 'id, name', 'name')
}

export async function getUnits() {
    return getRows('medicine_units', 'id, name', 'name')
}

export async function getDistributionPurposes() {
    return getRows(
        'distribution_purposes',
        'purpose_id, purpose_name, description',
        'purpose_name'
    )
}

export async function saveConfigurationRows({
    table,
    keyColumn,
    fields,
    nullableFields = [],
    inserts = [],
    updates = [],
    deletes = []
}) {
    if (inserts.length) {
        const { error } = await supabase
            .from(table)
            .insert(inserts.map((row) => buildPayload(row, fields, nullableFields)))

        if (error) throw new Error(error.message)
    }

    for (const row of updates) {
        const { error } = await supabase
            .from(table)
            .update(buildPayload(row, fields, nullableFields))
            .eq(keyColumn, row[keyColumn])

        if (error) throw new Error(error.message)
    }

    for (const row of deletes) {
        const { error } = await supabase
            .from(table)
            .delete()
            .eq(keyColumn, row[keyColumn])

        if (error) throw new Error(error.message)
    }
}

export async function isConfigurationItemInUse(kind, name) {
    const references = {
        dosages: {
            table: 'medicines',
            column: 'dosage',
            keyColumn: 'id'
        },
        units: {
            table: 'medicines',
            column: 'unit',
            keyColumn: 'id'
        },
        purposes: {
            table: 'distribution_transactions',
            column: 'purpose',
            keyColumn: 'distribution_transaction_id'
        }
    }

    const reference = references[kind]
    if (!reference) throw new Error('Unknown configuration item type.')

    const { data, error } = await supabase
        .from(reference.table)
        .select(reference.keyColumn)
        .ilike(reference.column, name)
        .limit(1)

    if (error) throw new Error(error.message)

    return Boolean(data?.length)
}
