<script setup>
import { onMounted, reactive, ref } from 'vue'
import { LoaderCircle, Pencil } from '@lucide/vue'
import {
    getDosageForms,
    getUnits,
    getDistributionPurposes
} from '../../services/Configuration'
import DropdownListModal from './DropdownListModal.vue'

const sections = reactive({
    dosages: createSection({
        key: 'dosages',
        title: 'Dosage Forms',
        table: 'medicine_dosages',
        keyColumn: 'id',
        fields: ['name'],
        loader: getDosageForms,
        successMessage: 'Dosage forms saved successfully'
    }),
    units: createSection({
        key: 'units',
        title: 'Units',
        table: 'medicine_units',
        keyColumn: 'id',
        fields: ['name'],
        loader: getUnits,
        successMessage: 'Units saved successfully'
    }),
    purposes: createSection({
        key: 'purposes',
        title: 'Distribution Purposes',
        table: 'distribution_purposes',
        keyColumn: 'purpose_id',
        fields: ['purpose_name', 'description'],
        nullableFields: ['description'],
        loader: getDistributionPurposes,
        successMessage: 'Distribution purposes saved successfully'
    })
})

const activeSectionKey = ref(null)
const toast = ref(null)
let toastTimer = null

function createSection(options) {
    return {
        ...options,
        rows: [],
        loading: false,
        preview: 'No items',
        toast: null
    }
}

function getName(row, section) {
    return String(row[section.key === 'purposes' ? 'purpose_name' : 'name'] ?? '').trim()
}

function buildPreview(rows, section) {
    const names = rows.map((row) => getName(row, section)).filter(Boolean)
    if (!names.length) return 'No items'

    const visible = names.slice(0, 4)
    const remaining = names.length - visible.length
    return remaining ? `${visible.join(', ')}, +${remaining} more` : visible.join(', ')
}

async function loadSection(section) {
    section.loading = true
    section.toast = null
    try {
        section.rows = await section.loader()
        section.preview = buildPreview(section.rows, section)
    } catch (error) {
        console.error(`Unable to load ${section.title}:`, error)
        section.rows = []
        section.preview = 'Unable to load'
        section.toast = {
            type: 'error',
            message: error.message || `Unable to load ${section.title}.`
        }
    } finally {
        section.loading = false
    }
}

function openModal(sectionKey) {
    activeSectionKey.value = sectionKey
}

function closeModal() {
    activeSectionKey.value = null
}

function showToast(message) {
    if (toastTimer) clearTimeout(toastTimer)
    toast.value = message
    toastTimer = setTimeout(() => {
        toast.value = null
        toastTimer = null
    }, 4000)
}

async function handleSaved(section) {
    await loadSection(section)
    showToast(section.successMessage)
    window.dispatchEvent(new CustomEvent('botechka:configuration-updated', {
        detail: { section: section.key }
    }))
}

onMounted(() => {
    Promise.all(Object.values(sections).map((section) => loadSection(section)))
})
</script>

<template>
    <section aria-labelledby="dropdown-lists-title" class="font-inter">
        <header>
            <h2 id="dropdown-lists-title" class="text-lg font-semibold text-[#404040]">
                Dropdown Lists
            </h2>
            <p class="mt-1 text-sm text-slate-500">
                Preview and edit the values available in medicine and distribution dropdowns.
            </p>
        </header>

        <p v-if="toast" role="status"
            class="mt-4 rounded-lg bg-emerald-50 p-3 text-sm text-emerald-700">
            {{ toast }}
        </p>

        <div class="mt-4 grid gap-3 sm:grid-cols-3">
            <article v-for="section in sections" :key="section.key"
                class="rounded-xl border border-slate-200 bg-white p-4">
                <div class="flex items-start justify-between gap-3">
                    <h3 class="text-sm font-semibold text-slate-700">{{ section.title }}</h3>
                    <span class="shrink-0 rounded-full bg-blue-50 px-2 py-1 text-xs font-medium text-blue-700">
                        {{ section.rows.length }} items
                    </span>
                </div>

                <div class="mt-3 flex items-center gap-2">
                    <input :value="section.preview" readonly :disabled="section.loading"
                        class="min-w-0 flex-1 cursor-pointer rounded-lg border border-slate-200 bg-slate-50 px-3 py-2 text-sm text-slate-600 outline-none focus:border-blue-500"
                        @click="openModal(section.key)">
                    <button type="button" @click="openModal(section.key)" :disabled="section.loading"
                        class="flex shrink-0 items-center gap-1.5 rounded-lg bg-blue-700 px-3 py-2 text-sm font-medium text-white transition hover:bg-blue-800 disabled:cursor-not-allowed disabled:opacity-60">
                        <Pencil :size="15" /> Edit
                    </button>
                </div>

                <p v-if="section.loading" class="mt-2 flex items-center text-xs text-slate-500">
                    <LoaderCircle :size="13" class="mr-1 animate-spin" /> Loading...
                </p>
                <p v-else-if="section.toast" role="alert" class="mt-2 text-xs text-red-600">
                    {{ section.toast.message }}
                </p>
            </article>
        </div>

        <DropdownListModal
            :open="activeSectionKey !== null"
            :section="activeSectionKey ? sections[activeSectionKey] : sections.dosages"
            @close="closeModal"
            @saved="handleSaved" />
    </section>
</template>
