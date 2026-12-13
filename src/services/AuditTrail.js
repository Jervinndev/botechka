import { supabase } from '../supabase/supabase.js'

const auditFields = `
    audit_log_id,
    user_id,
    user_name,
    user_email,
    user_role,
    action,
    entity_type,
    entity_id,
    details,
    created_at
`

export async function getMyActivityLog() {
    const { data: { user }, error: authError } = await supabase.auth.getUser()
    if (authError) throw new Error(authError.message)
    if (!user) throw new Error('You must be signed in to view your activity.')

    const { data, error } = await supabase
        .from('audit_logs')
        .select(auditFields)
        .eq('user_id', user.id)
        .order('created_at', { ascending: false })
        .limit(100)

    if (error) throw new Error(error.message)
    return data || []
}

export async function getAuditTrail() {
    const { data, error } = await supabase
        .from('audit_logs')
        .select(auditFields)
        .order('created_at', { ascending: false })
        .limit(500)

    if (error) throw new Error(error.message)
    return data || []
}

export async function logAuditActivity({
    action,
    entityType = null,
    entityId = null,
    details = {}
}) {
    if (!action) throw new Error('An audit action is required.')

    const { error } = await supabase.rpc('log_audit_activity', {
        p_action: action,
        p_entity_type: entityType,
        p_entity_id: entityId == null ? null : String(entityId),
        p_details: details
    })
    if (error) throw new Error(error.message)
}

export async function safeLogAuditActivity(payload) {
    try {
        await logAuditActivity(payload)
    } catch (error) {
        console.error('Unable to record audit activity:', error)
    }
}
