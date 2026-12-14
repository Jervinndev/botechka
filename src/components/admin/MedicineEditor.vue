<script setup>
import { ref, computed } from 'vue'

const props = defineProps({
    modelValue: { type: Array, default: () => [] },
    availableMedicines: { type: Array, default: () => [] }
})
const emit = defineEmits(['update:modelValue'])
const search = ref({})

const filteredMedicines = computed(() => (row) => {
    const query = (search.value[row.key] || '').trim().toLowerCase()
    return props.availableMedicines.filter((medicine) => {
        const text = `${medicine.medicine_name} ${medicine.dosage || ''}`.toLowerCase()
        return !query || text.includes(query)
    })
})

function setRow(index, patch) {
    const rows = props.modelValue.map((row) => ({ ...row }))
    rows[index] = { ...rows[index], ...patch }
    emit('update:modelValue', rows)
}

function changeQuantity(index, value) {
    const row = props.modelValue[index]
    const quantity = Math.max(1, Number(value || 1))
    setRow(index, {
        approved_quantity: quantity,
        status: row.status === 'replaced' ? 'replaced'
            : row.status === 'added' ? 'added'
                : row.status === 'removed' ? 'removed'
                    : quantity === Number(row.requested_quantity) ? 'unchanged' : 'quantity_adjusted'
    })
}

function replaceMedicine(index, medicineId) {
    const medicine = props.availableMedicines.find((item) => String(item.id) === String(medicineId))
    if (!medicine) return
    const row = props.modelValue[index]
    setRow(index, {
        medicine_id: medicine.id,
        medicine_name: medicine.medicine_name,
        medicine_dosage: medicine.dosage,
        medicine_unit: medicine.unit,
        status: 'replaced',
        original_medicine_id: row.original_medicine_id || row.medicine_id,
        original_medicine_name: row.original_medicine_name || row.medicine_name
    })
}

function removeMedicine(index) {
    const row = props.modelValue[index]
    setRow(index, {
        status: 'removed',
        status_before_removal: row.status
    })
}

function restoreMedicine(index) {
    const row = props.modelValue[index]
    setRow(index, {
        status: row.status_before_removal || (Number(row.requested_quantity) === Number(row.approved_quantity)
            ? 'unchanged' : 'quantity_adjusted')
    })
}

function addMedicine() {
    const medicine = props.availableMedicines[0]
    const row = {
        key: `added-${Date.now()}`,
        medicine_id: medicine?.id || null,
        medicine_name: medicine?.medicine_name || '',
        medicine_dosage: medicine?.dosage || '',
        medicine_unit: medicine?.unit || 'pcs',
        requested_quantity: null,
        approved_quantity: 1,
        original_medicine_id: null,
        original_medicine_name: null,
        status: 'added'
    }
    emit('update:modelValue', [...props.modelValue, row])
}

function statusClass(status) {
    return {
        unchanged: 'bg-slate-100 text-slate-600',
        quantity_adjusted: 'bg-amber-100 text-amber-700',
        replaced: 'bg-blue-100 text-blue-700',
        added: 'bg-emerald-100 text-emerald-700',
        removed: 'bg-red-100 text-red-700'
    }[status] || 'bg-slate-100 text-slate-600'
}

function statusLabel(status) {
    return {
        unchanged: 'Unchanged',
        quantity_adjusted: 'Quantity adjusted',
        replaced: 'Replaced',
        added: 'Added',
        removed: 'Removed'
    }[status] || status
}
</script>

<template>
    <div class="space-y-3">
        <div v-for="(row, index) in modelValue" :key="row.key"
            :class="row.status === 'removed' ? 'opacity-60' : ''"
            class="rounded-xl border border-slate-200 p-3">
            <div class="mb-2 flex flex-wrap items-center justify-between gap-2">
                <span :class="statusClass(row.status)" class="rounded-full px-2.5 py-1 text-xs font-semibold">
                    {{ statusLabel(row.status) }}
                </span>
                <button v-if="row.status === 'removed'" type="button" @click="restoreMedicine(index)"
                    class="text-xs font-semibold text-blue-700">Restore</button>
                <button v-else type="button" @click="removeMedicine(index)"
                    class="text-xs font-semibold text-red-600">Remove</button>
            </div>

            <div class="grid gap-3 lg:grid-cols-[1fr_150px]">
                <div>
                    <label class="block text-xs font-medium text-slate-500">Replace / search inventory</label>
                    <input v-model="search[row.key]" type="search" placeholder="Search medicine..."
                        class="mt-1 w-full rounded-lg border border-slate-200 px-3 py-2 text-sm">
                    <select :value="row.medicine_id || ''" :disabled="row.status === 'removed'"
                        class="mt-2 w-full rounded-lg border border-slate-200 px-3 py-2 text-sm"
                        @change="replaceMedicine(index, $event.target.value)">
                        <option value="" disabled>Choose medicine</option>
                        <option v-for="medicine in filteredMedicines(row)" :key="medicine.id" :value="medicine.id">
                            {{ medicine.medicine_name }} {{ medicine.dosage || '' }} — {{ medicine.quantity }} available
                        </option>
                    </select>
                </div>
                <label class="text-xs font-medium text-slate-500">
                    Approved quantity
                    <input :value="row.approved_quantity" type="number" min="1" :disabled="row.status === 'removed'"
                        class="mt-1 w-full rounded-lg border border-slate-200 px-3 py-2 text-sm"
                        @input="changeQuantity(index, $event.target.value)">
                    <span v-if="row.requested_quantity != null" class="mt-1 block text-xs text-slate-400">
                        Requested: {{ row.requested_quantity }}
                    </span>
                </label>
            </div>
        </div>

        <button type="button" @click="addMedicine"
            class="rounded-lg border border-dashed border-blue-300 px-4 py-2 text-sm font-semibold text-blue-700 hover:bg-blue-50">
            + Add medicine
        </button>
    </div>
</template>
