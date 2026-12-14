<script setup>
import { getLocalDateString } from '../../utils/dates.js'

defineProps({
    date: { type: String, default: '' },
    time: { type: String, default: '' }
})

const emit = defineEmits(['update:date', 'update:time'])

const timeSlots = [
    '08:00', '09:00', '10:00', '11:00',
    '13:00', '14:00', '15:00', '16:00'
]
</script>

<template>
    <div class="grid gap-3 sm:grid-cols-2">
        <label class="text-sm font-medium text-slate-700">
            Pickup Date
            <input
                :value="date"
                type="date"
                :min="getLocalDateString()"
                required
                class="mt-1 w-full rounded-lg border border-slate-200 px-3 py-2.5 text-sm"
                @input="emit('update:date', $event.target.value)"
            >
        </label>
        <label class="text-sm font-medium text-slate-700">
            Pickup Time
            <select
                :value="time"
                required
                class="mt-1 w-full rounded-lg border border-slate-200 px-3 py-2.5 text-sm"
                @change="emit('update:time', $event.target.value)"
            >
                <option v-for="slot in timeSlots" :key="slot" :value="slot">{{ slot }}</option>
            </select>
        </label>
    </div>
</template>
