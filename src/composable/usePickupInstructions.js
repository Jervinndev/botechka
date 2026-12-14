import { computed, ref } from 'vue'

// Convert A-Z, a-z, 0-9 to Unicode bold so headers look bold in plain text
function bold(text) {
    return [...text].map((ch) => {
        const c = ch.codePointAt(0)
        if (c >= 65 && c <= 90) return String.fromCodePoint(0x1d400 + (c - 65))   // A-Z
        if (c >= 97 && c <= 122) return String.fromCodePoint(0x1d41a + (c - 97))  // a-z
        if (c >= 48 && c <= 57) return String.fromCodePoint(0x1d7ce + (c - 48))   // 0-9
        return ch
    }).join('')
}

function formatDate(value) {
    if (!value) return 'To be announced'
    const [y, m, d] = value.split('-').map(Number)
    return new Date(y, m - 1, d).toLocaleDateString('en-US', {
        weekday: 'long',
        year: 'numeric',
        month: 'long',
        day: 'numeric'
    })
}

function formatTime(value) {
    if (!value) return ''
    const [h, m] = value.split(':').map(Number)
    const period = h >= 12 ? 'PM' : 'AM'
    const hour = h % 12 || 12
    return `${hour}:${String(m).padStart(2, '0')} ${period}`
}

function medicineLine(item) {
    const details = [item.medicine_unit, item.medicine_dosage]
        .filter((v) => v && String(v).trim())
        .join(', ')
    const name = details ? `${item.medicine_name} (${details})` : item.medicine_name
    return `- ${name}: ${Number(item.approved_quantity)} pcs`
}

export function usePickupInstructions({ medicines, pickupDate, pickupTime }) {
    const manualText = ref(null) // null = auto mode

    const generated = computed(() => {
        const active = medicines.value.filter(
            (m) => m.status !== 'removed' && Number(m.approved_quantity) > 0
        )
        const list = active.length
            ? active.map(medicineLine).join('\n')
            : '- (No approved medicines)'

        const time = formatTime(pickupTime.value)
        const schedule = `${formatDate(pickupDate.value)}${time ? ` at ${time}` : ''}.`

        return [
            bold('Pickup Instructions (Botika ng Bayan – Binangonan)'),
            '',
            'Please proceed to Botika ng Bayan – Binangonan for your approved medicine pickup.',
            '',
            bold('Final approved medicines:'),
            list,
            '',
            `${bold('Pickup schedule:')} ${schedule}`,
            '',
            bold('Requirements to bring upon pickup:'),
            "1. Doctor's Prescription",
            '2. Proof of ID in Binangonan',
            '3. Certificate of Indigency'
        ].join('\n')
    })

    const isManual = computed(() => manualText.value !== null)
    const instructions = computed(() => manualText.value ?? generated.value)

    function edit(text) {
        manualText.value = text
    }

    function regenerate() {
        manualText.value = null
    }

    return { instructions, isManual, edit, regenerate }
}