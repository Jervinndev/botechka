import { computed, ref, watch } from 'vue'

export function usePickupInstructions({ medicines, pickupDate, pickupTime }) {
    const instructions = ref('')
    const isManual = ref(false)

    function formatPickupDate(date) {
        if (!date) return 'the scheduled date'
        const [year, month, day] = date.split('-').map(Number)
        const parsed = new Date(year, month - 1, day)
        if (Number.isNaN(parsed.getTime())) return date
        return new Intl.DateTimeFormat('en-PH', {
            weekday: 'long',
            month: 'long',
            day: 'numeric',
            year: 'numeric'
        }).format(parsed)
    }

    function formatPickupTime(time) {
        if (!time) return 'the scheduled time'
        const [hourText, minuteText] = time.split(':')
        const hour = Number(hourText)
        const minute = Number(minuteText || 0)
        const period = hour >= 12 ? 'PM' : 'AM'
        const displayHour = hour % 12 || 12
        return `${displayHour}:${String(minute).padStart(2, '0')} ${period}`
    }

    function generate() {
        const finalItems = medicines.value.filter((item) => item.status !== 'removed')
        const removedItems = medicines.value.filter((item) => item.status === 'removed')
        const lines = [
            'WHEN:',
            `${formatPickupDate(pickupDate.value)} at ${formatPickupTime(pickupTime.value)}.`,
            '',
            'WHERE:',
            'Botika ng Bayan – Binangonan.',
            'Proceed to the pickup counter and present all required documents.',
            '',
            'WHAT:',
            ...finalItems.map((item) => {
                const name = `${item.medicine_name}${item.medicine_dosage ? ` ${item.medicine_dosage}` : ''}`
                let label = `${name}: ${item.approved_quantity} ${item.medicine_unit || 'pcs'}`
                if (item.original_medicine_id && item.status === 'replaced') {
                    label = `Replaced: ${item.original_medicine_name || 'Previous medicine'} → ${name}`
                } else if (item.status === 'added') {
                    label = `Added: ${label}`
                } else if (item.status === 'quantity_adjusted') {
                    label += ` (requested: ${item.requested_quantity})`
                } else if (item.requested_quantity != null
                    && Number(item.approved_quantity) !== Number(item.requested_quantity)) {
                    label += ` (requested: ${item.requested_quantity})`
                }
                return `- ${label}`
            }),
            ...removedItems.map((item) =>
                `- Removed: ${item.original_medicine_name || item.medicine_name}${item.medicine_dosage ? ` ${item.medicine_dosage}` : ''}`
            ),
            '',
            'WHAT TO BRING:',
            '- Doctor’s Prescription',
            '- Proof of ID in Binangonan',
            '- Certificate of Indigency'
        ]
        return lines.join('\n')
    }

    const generatedInstructions = computed(generate)

    watch(generatedInstructions, (value) => {
        if (!isManual.value) instructions.value = value
    }, { immediate: true })

    function edit(value) {
        isManual.value = true
        instructions.value = value
    }

    function regenerate() {
        isManual.value = false
        instructions.value = generatedInstructions.value
    }

    return { instructions, isManual, generatedInstructions, edit, regenerate }
}
