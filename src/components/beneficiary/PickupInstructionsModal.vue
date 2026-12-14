<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'

const props = defineProps({
    request: { type: Object, default: null },
    queueIndex: { type: Number, default: 0 },
    queueLength: { type: Number, default: 1 },
    allowAcknowledge: { type: Boolean, default: true }
})
const emit = defineEmits(['close', 'got-it', 'remind-later'])

const dialog = ref(null)
const copyStatus = ref('')
let previousActive = null

const scheduleDate = computed(() => {
    if (!props.request?.pickup_date) return 'Pickup date not set'
    const [year, month, day] = props.request.pickup_date.slice(0, 10).split('-').map(Number)
    return new Intl.DateTimeFormat('en-PH', {
        weekday: 'long',
        month: 'long',
        day: 'numeric',
        year: 'numeric'
    }).format(new Date(year, month - 1, day))
})

const scheduleTime = computed(() => {
    if (!props.request?.pickup_time) return ''
    const [hourText, minuteText = '00'] = String(props.request.pickup_time).slice(0, 5).split(':')
    const hour = Number(hourText)
    return `${hour % 12 || 12}:${minuteText} ${hour >= 12 ? 'PM' : 'AM'}`
})

const approvalDate = computed(() => {
    const value = props.request?.approved_at || props.request?.reviewed_at || props.request?.created_at
    if (!value) return 'Approval date unavailable'
    const date = new Date(value)
    return Number.isNaN(date.getTime())
        ? 'Approval date unavailable'
        : new Intl.DateTimeFormat('en-PH', { month: 'short', day: 'numeric', year: 'numeric' }).format(date)
})

function onKeydown(event) {
    if (event.key === 'Escape') {
        emit('close')
        return
    }
    if (event.key !== 'Tab' || !dialog.value) return
    const focusable = [...dialog.value.querySelectorAll('button, [href], input, select, textarea, [tabindex]:not([tabindex="-1"])')]
        .filter((element) => !element.disabled)
    if (!focusable.length) return
    const first = focusable[0]
    const last = focusable[focusable.length - 1]
    if (event.shiftKey && document.activeElement === first) {
        event.preventDefault()
        last.focus()
    } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault()
        first.focus()
    }
}

async function copyInstructions() {
    try {
        await navigator.clipboard.writeText(props.request?.pickup_instructions || '')
        copyStatus.value = 'Copied'
    } catch {
        copyStatus.value = 'Unable to copy'
    }
}

watch(() => props.request?.request_id, async () => {
    copyStatus.value = ''
    await nextTick()
    dialog.value?.querySelector('[data-modal-close]')?.focus()
})

onMounted(async () => {
    previousActive = document.activeElement
    document.addEventListener('keydown', onKeydown)
    await nextTick()
    dialog.value?.querySelector('[data-modal-close]')?.focus()
})

onBeforeUnmount(() => {
    document.removeEventListener('keydown', onKeydown)
    previousActive?.focus?.()
})
</script>

<template>
    <div v-if="request" class="fixed inset-0 z-[200] flex items-center justify-center bg-black/50 p-3 sm:p-4"
        @click.self="emit('close')">
        <section ref="dialog" role="dialog" aria-modal="true" aria-labelledby="pickup-instructions-title"
            class="max-h-[92vh] w-full max-w-2xl overflow-y-auto rounded-2xl bg-white shadow-2xl">
            <header class="flex items-start justify-between border-b border-slate-100 px-5 py-4">
                <div>
                    <p class="text-xs font-semibold uppercase tracking-wide text-blue-700">
                        REQ-{{ String(request.request_id).padStart(4, '0') }}
                        <span v-if="queueLength > 1" class="ml-2 text-slate-500">
                            {{ queueIndex + 1 }} of {{ queueLength }}
                        </span>
                    </p>
                    <h2 id="pickup-instructions-title" class="mt-1 text-lg font-bold text-slate-900">Pickup Instructions</h2>
                    <p class="mt-1 text-xs text-slate-500">Approved {{ approvalDate }}</p>
                </div>
                <button data-modal-close type="button" aria-label="Close pickup instructions"
                    class="rounded-lg p-2 text-slate-500 hover:bg-slate-100" @click="emit('close')">×</button>
            </header>

            <div class="space-y-5 p-5">
                <div class="rounded-xl border border-blue-100 bg-blue-50 px-4 py-3">
                    <p class="text-xs font-semibold uppercase tracking-wide text-blue-700">Pickup Schedule</p>
                    <p class="mt-1 text-base font-bold text-blue-900">{{ scheduleDate }}<span v-if="scheduleTime"> at {{ scheduleTime }}</span></p>
                </div>

                <section>
                    <h3 class="text-sm font-bold text-slate-800">Approved Medicines</h3>
                    <div class="mt-2 divide-y divide-slate-100 rounded-xl border border-slate-200">
                        <div v-for="(item, index) in request.items || []" :key="`${item.medicine_id || item.medicine_name}-${index}`"
                            class="flex items-start justify-between gap-3 p-3">
                            <div>
                                <p class="text-sm font-semibold text-slate-900">
                                    {{ item.medicine_name }} {{ item.medicine_dosage || '' }}
                                </p>
                                <p v-if="item.change_status" class="mt-0.5 text-xs capitalize text-slate-500">
                                    {{ item.change_status.replaceAll('_', ' ') }}
                                </p>
                            </div>
                            <div class="text-right text-sm text-slate-700">
                                <p class="font-bold">{{ item.approved_quantity ?? item.quantity }} {{ item.medicine_unit || '' }}</p>
                                <p v-if="item.requested_quantity != null && Number(item.requested_quantity) !== Number(item.approved_quantity ?? item.quantity)"
                                    class="text-xs text-slate-500">Requested: {{ item.requested_quantity }}</p>
                            </div>
                        </div>
                    </div>
                </section>

                <section>
                    <div class="mb-2 flex items-center justify-between gap-3">
                        <h3 class="text-sm font-bold text-slate-800">Instructions</h3>
                        <button type="button" class="rounded-lg border border-slate-200 px-3 py-1.5 text-xs font-semibold text-slate-700 hover:bg-slate-50"
                            @click="copyInstructions">
                            {{ copyStatus || 'Copy instructions' }}
                        </button>
                    </div>
                    <pre class="whitespace-pre-line rounded-xl bg-slate-50 p-4 text-sm leading-6 text-slate-700 font-sans">{{ request.pickup_instructions }}</pre>
                </section>
            </div>

            <footer v-if="allowAcknowledge" class="flex flex-col-reverse gap-2 border-t border-slate-100 px-5 py-4 sm:flex-row sm:justify-end">
                <button type="button" class="rounded-lg border border-slate-200 px-4 py-2 text-sm font-semibold text-slate-700"
                    @click="emit('remind-later')">Remind me later</button>
                <button type="button" class="rounded-lg bg-blue-700 px-4 py-2 text-sm font-semibold text-white"
                    @click="emit('got-it')">Got it</button>
            </footer>
        </section>
    </div>
</template>
