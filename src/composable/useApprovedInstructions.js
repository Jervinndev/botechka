import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { supabase } from '../supabase/supabase.js'

const shownInSession = new Set()

export function useApprovedInstructions() {
    const queue = ref([])
    const currentIndex = ref(0)
    const isOpen = ref(false)
    let realtimeChannel = null

    const currentRequest = computed(() => queue.value[currentIndex.value] || null)

    function pickupHasPassed(request) {
        if (!request.pickup_date) return false
        const dateText = String(request.pickup_date).slice(0, 10)
        const timeText = String(request.pickup_time || '23:59').slice(0, 5)
        return new Date(`${dateText}T${timeText}:00`) < new Date()
    }

    async function fetchUnseen() {
        const { data: authData, error: authError } = await supabase.auth.getUser()
        if (authError) throw authError
        const user = authData?.user
        if (!user) return

        const { data, error } = await supabase
            .from('medicine_requests')
            .select(`
                request_id,
                requester_id,
                status,
                pickup_date,
                pickup_time,
                pickup_instructions,
                approved_at,
                reviewed_at,
                created_at,
                instructions_seen_at,
                medicine_request_items (
                    request_item_id,
                    medicine_id,
                    medicine_name,
                    medicine_dosage,
                    medicine_unit,
                    quantity,
                    requested_quantity,
                    approved_quantity,
                    change_status
                )
            `)
            .eq('requester_id', user.id)
            .eq('status', 'approved')
            .not('pickup_instructions', 'is', null)
            .is('instructions_seen_at', null)
            .order('approved_at', { ascending: false, nullsFirst: false })

        if (error) throw error

        const unseen = (data || [])
            .filter((request) => !pickupHasPassed(request))
            .filter((request) => !shownInSession.has(request.request_id))
            .sort((first, second) => {
                const firstDate = new Date(first.approved_at || first.reviewed_at || first.created_at).getTime()
                const secondDate = new Date(second.approved_at || second.reviewed_at || second.created_at).getTime()
                return secondDate - firstDate
            })
            .map((request) => ({
                ...request,
                items: (request.medicine_request_items || []).map((item) => ({
                    ...item,
                    quantity: item.approved_quantity ?? item.quantity,
                    requested_quantity: item.requested_quantity ?? item.quantity,
                    approved_quantity: item.approved_quantity ?? item.quantity
                }))
            }))

        queue.value = unseen
        currentIndex.value = 0
        if (unseen.length) {
            shownInSession.add(unseen[0].request_id)
            isOpen.value = true
        } else {
            isOpen.value = false
        }
    }

    async function acknowledge() {
        const request = currentRequest.value
        if (!request) return
        const { error } = await supabase.rpc('mark_instructions_seen', {
            p_request_id: request.request_id
        })
        if (error) throw error

        queue.value = queue.value.filter((item) => item.request_id !== request.request_id)
        currentIndex.value = 0
        if (!queue.value.length) isOpen.value = false
        else shownInSession.add(queue.value[0].request_id)
    }

    function remindLater() {
        if (currentRequest.value) shownInSession.add(currentRequest.value.request_id)
        isOpen.value = false
    }

    function close() {
        if (currentRequest.value) shownInSession.add(currentRequest.value.request_id)
        isOpen.value = false
    }

    function subscribe() {
        if (realtimeChannel) return
        realtimeChannel = supabase
            .channel('beneficiary-approved-instructions')
            .on('postgres_changes', {
                event: '*',
                schema: 'public',
                table: 'medicine_requests'
            }, () => {
                fetchUnseen().catch((error) => console.error('Unable to refresh pickup instructions:', error))
            })
            .subscribe()
    }

    onMounted(async () => {
        subscribe()
        try {
            await fetchUnseen()
        } catch (error) {
            console.error('Unable to load pickup instructions:', error)
        }
    })

    onBeforeUnmount(() => {
        if (realtimeChannel) {
            void supabase.removeChannel(realtimeChannel)
            realtimeChannel = null
        }
    })

    return { queue, currentIndex, currentRequest, isOpen, fetchUnseen, acknowledge, remindLater, close }
}
