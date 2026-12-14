<script setup>
import { computed, ref, watch } from 'vue'
import { X } from '@lucide/vue'
import MedicineEditor from './MedicineEditor.vue'
import PickupScheduleFields from './PickupScheduleFields.vue'
import { usePickupInstructions } from '../../composable/usePickupInstructions.js'

const props = defineProps({
    request: { type: Object, default: null },
    prescriptionUrl: { type: String, default: '' },
    prescriptionLoading: { type: Boolean, default: false },
    availableMedicines: { type: Array, default: () => [] },
    saving: { type: Boolean, default: false },
    errorMessage: { type: String, default: '' }
})
const emit = defineEmits(['close', 'approve'])

function nextBusinessDay() {
    const date = new Date()
    date.setDate(date.getDate() + 1)
    while ([0, 6].includes(date.getDay())) date.setDate(date.getDate() + 1)
    const year = date.getFullYear()
    const month = String(date.getMonth() + 1).padStart(2, '0')
    const day = String(date.getDate()).padStart(2, '0')
    return `${year}-${month}-${day}`
}

function initialRows(request) {
    const items = request?.items?.length ? request.items : [{
        medicine_id: request?.medicine_id,
        medicine_name: request?.medicine_name,
        medicine_dosage: request?.medicine_dosage,
        medicine_unit: request?.medicine_unit,
        quantity: request?.quantity
    }]
    return items.map((item, index) => ({
        key: `${item.request_item_id || item.medicine_id || index}-${index}`,
        medicine_id: item.medicine_id || null,
        medicine_name: item.medicine_name,
        medicine_dosage: item.medicine_dosage,
        medicine_unit: item.medicine_unit,
        requested_quantity: Number(item.requested_quantity ?? item.quantity ?? 0),
        approved_quantity: Number(item.approved_quantity ?? item.requested_quantity ?? item.quantity ?? 0),
        original_medicine_id: item.original_medicine_id || item.medicine_id || null,
        original_medicine_name: item.original_medicine_name || item.medicine_name,
        status: item.change_status || 'unchanged',
        status_before_removal: item.change_status || 'unchanged'
    }))
}

const medicines = ref([])
const pickupDate = ref(nextBusinessDay())
const pickupTime = ref('09:00')
const isImage = computed(() => /\.(jpe?g|png|webp)$/i.test(props.request?.prescription_path || ''))
const { instructions, isManual, edit, regenerate } = usePickupInstructions({
    medicines,
    pickupDate,
    pickupTime
})

watch(() => props.request?.request_id, () => {
    if (!props.request) return
    medicines.value = initialRows(props.request)
    pickupDate.value = props.request.pickup_date || nextBusinessDay()
    pickupTime.value = props.request.pickup_time?.slice(0, 5) || '09:00'
}, { immediate: true })

function submit() {
    emit('approve', {
        items: medicines.value,
        pickupDate: pickupDate.value,
        pickupTime: pickupTime.value,
        pickupInstructions: instructions.value
    })
}
</script>

<template>
    <div v-if="request" class="fixed inset-0 z-[75] flex items-center justify-center bg-black/40 p-4"
        @click.self="emit('close')">
        <form class="flex max-h-[92vh] w-full max-w-6xl flex-col rounded-xl bg-white shadow-xl"
            @submit.prevent="submit">
            <header class="flex items-start justify-between border-b border-slate-100 px-5 py-4">
                <div>
                    <h2 class="text-lg font-bold text-slate-900">Approve medicine request</h2>
                    <p class="mt-1 text-sm text-slate-500">REQ-{{ String(request.request_id).padStart(4, '0') }} · {{ request.beneficiary_name }}</p>
                </div>
                <button type="button" aria-label="Close approval modal" @click="emit('close')" class="rounded-lg p-2 text-slate-500 hover:bg-slate-100">
                    <X :size="18" />
                </button>
            </header>

            <div class="grid min-h-0 flex-1 gap-5 overflow-y-auto p-5 lg:grid-cols-[minmax(320px,0.8fr)_minmax(430px,1.2fr)]">
                <section class="min-w-0">
                    <h3 class="mb-2 text-sm font-semibold text-slate-800">Prescription</h3>
                    <p v-if="prescriptionLoading" class="rounded-lg bg-slate-50 p-8 text-center text-sm text-slate-500">Loading prescription...</p>
                    <img v-else-if="prescriptionUrl && isImage" :src="prescriptionUrl" alt="Beneficiary prescription"
                        class="max-h-[520px] w-full rounded-lg border border-slate-200 object-contain">
                    <iframe v-else-if="prescriptionUrl" :src="prescriptionUrl" title="Beneficiary prescription"
                        class="h-[520px] w-full rounded-lg border border-slate-200"></iframe>
                    <p v-else class="rounded-lg bg-slate-50 p-8 text-center text-sm text-slate-500">No prescription available.</p>
                </section>

                <section class="space-y-5">
                    <div>
                        <h3 class="mb-2 text-sm font-semibold text-slate-800">Approved medicines</h3>
                        <MedicineEditor v-model="medicines" :available-medicines="availableMedicines" />
                    </div>
                    <div>
                        <h3 class="mb-2 text-sm font-semibold text-slate-800">Pickup schedule</h3>
                        <PickupScheduleFields v-model:date="pickupDate" v-model:time="pickupTime" />
                    </div>
                    <div>
                        <div class="mb-2 flex items-center justify-between">
                            <h3 class="text-sm font-semibold text-slate-800">Pickup Instructions</h3>
                            <button type="button" @click="regenerate" class="text-xs font-semibold text-blue-700">
                                Regenerate
                            </button>
                        </div>
                        <textarea :value="instructions" rows="12"
                            class="w-full rounded-lg border border-slate-200 p-3 text-sm leading-6"
                            @input="edit($event.target.value)"></textarea>
                        <p v-if="isManual" class="mt-1 text-xs text-amber-600">Manual edits are protected from auto-overwrite.</p>
                    </div>
                </section>
            </div>

            <footer class="flex items-center justify-between border-t border-slate-100 px-5 py-4">
                <p v-if="errorMessage" role="alert" class="mr-4 text-sm text-red-600">{{ errorMessage }}</p>
                <div class="ml-auto flex gap-2">
                    <button type="button" @click="emit('close')" class="rounded-lg border border-slate-200 px-4 py-2 text-sm text-slate-600">Cancel</button>
                    <button type="submit" :disabled="saving"
                        class="rounded-lg bg-green-700 px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">
                        {{ saving ? 'Approving...' : 'Approve Request' }}
                    </button>
                </div>
            </footer>
        </form>
    </div>
</template>
