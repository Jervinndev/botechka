<script setup>
import { computed, nextTick, onBeforeUnmount, reactive, ref, watch } from 'vue'
import { onBeforeRouteLeave } from 'vue-router'
import { AlertCircle, LoaderCircle, Plus, RotateCcw, Trash2, X } from '@lucide/vue'
import {
    isConfigurationItemInUse,
    saveConfigurationRows
} from '../../services/Configuration'

const props = defineProps({
    open: Boolean,
    section: {
        type: Object,
        required: true
    }
})

const emit = defineEmits(['close', 'saved'])

const rows = ref([])
const searchQuery = ref('')
const loading = ref(false)
const saving = ref(false)
const deletingKey = ref(null)
const errors = reactive({})
const errorMessage = ref('')
const inputRefs = new Map()

const nameField = computed(() =>
    props.section.key === 'purposes' ? 'purpose_name' : 'name'
)

const filteredRows = computed(() => {
    const query = searchQuery.value.trim().toLowerCase()
    if (!query) return rows.value

    return rows.value.filter((row) => {
        const name = String(row[nameField.value] ?? '').toLowerCase()
        const description = String(row.description ?? '').toLowerCase()
        return name.includes(query) || description.includes(query)
    })
})

const hasUnsavedChanges = computed(() =>
    rows.value.some((row) => {
        if (row._isNew || row._toDelete) return true
        return props.section.fields.some((field) => row[field] !== row._original[field])
    })
)

function createRow(source = null) {
    const row = {
        _key: source ? String(source[props.section.keyColumn]) : crypto.randomUUID(),
        _isNew: !source,
        _toDelete: false,
        _original: {}
    }

    for (const field of props.section.fields) {
        const value = source ? String(source[field] ?? '') : ''
        row[field] = value
        row._original[field] = value
    }

    if (source) row[props.section.keyColumn] = source[props.section.keyColumn]

    return row
}

function setInputRef(element, row) {
    if (element) inputRefs.set(row._key, element)
    else inputRefs.delete(row._key)
}

async function loadRows() {
    loading.value = true
    errorMessage.value = ''
    try {
        const data = await props.section.loader()
        rows.value = (data || []).map((row) => createRow(row))
        searchQuery.value = ''
        Object.keys(errors).forEach((key) => delete errors[key])
    } catch (error) {
        console.error(`Unable to load ${props.section.title}:`, error)
        errorMessage.value = error.message || `Unable to load ${props.section.title}.`
    } finally {
        loading.value = false
    }
}

function clearFieldError(row, field) {
    if (!errors[row._key]) return
    delete errors[row._key][field]
    if (!Object.keys(errors[row._key]).length) delete errors[row._key]
}

function validate() {
    Object.keys(errors).forEach((key) => delete errors[key])
    const seen = new Map()

    for (const row of rows.value) {
        if (row._toDelete) continue

        const name = String(row[nameField.value] ?? '').trim()
        const normalizedName = name.toLowerCase()

        if (!name) {
            errors[row._key] = {
                ...errors[row._key],
                [nameField.value]: 'Name is required.'
            }
        } else if (seen.has(normalizedName)) {
            const firstKey = seen.get(normalizedName)
            errors[firstKey] = {
                ...errors[firstKey],
                [nameField.value]: 'Duplicate name.'
            }
            errors[row._key] = {
                ...errors[row._key],
                [nameField.value]: 'Duplicate name.'
            }
        } else {
            seen.set(normalizedName, row._key)
        }
    }

    return !Object.keys(errors).length
}

function isRowDirty(row) {
    if (row._isNew || row._toDelete) return true
    return props.section.fields.some((field) => row[field] !== row._original[field])
}

async function addRow() {
    const row = createRow()
    rows.value.push(row)
    await nextTick()
    inputRefs.get(row._key)?.focus()
}

async function deleteRow(row) {
    if (row._toDelete) {
        row._toDelete = false
        return
    }

    if (!window.confirm('Are you sure you want to delete this?')) return

    deletingKey.value = row._key
    errorMessage.value = ''
    try {
        if (!row._isNew) {
            const inUse = await isConfigurationItemInUse(props.section.key, row[nameField.value])
            if (inUse) {
                errorMessage.value = 'Cannot delete, this is still used in existing records.'
                return
            }
        }

        row._toDelete = true
        delete errors[row._key]
    } catch (error) {
        console.error(`Unable to check ${props.section.title} usage:`, error)
        errorMessage.value = error.message || 'Unable to check whether this item is in use.'
    } finally {
        deletingKey.value = null
    }
}

async function save() {
    if (saving.value || loading.value || !hasUnsavedChanges.value) return
    if (!validate()) {
        errorMessage.value = 'Please fix the highlighted fields.'
        return
    }

    saving.value = true
    errorMessage.value = ''
    try {
        await saveConfigurationRows({
            table: props.section.table,
            keyColumn: props.section.keyColumn,
            fields: props.section.fields,
            nullableFields: props.section.nullableFields,
            inserts: rows.value.filter((row) => row._isNew && !row._toDelete),
            updates: rows.value.filter((row) =>
                !row._isNew && !row._toDelete && isRowDirty(row)
            ),
            deletes: rows.value.filter((row) => !row._isNew && row._toDelete)
        })

        emit('saved', props.section)
        emit('close')
    } catch (error) {
        console.error(`Unable to save ${props.section.title}:`, error)
        errorMessage.value = error.message || `Unable to save ${props.section.title}.`
    } finally {
        saving.value = false
    }
}

function requestClose() {
    if (saving.value) return
    if (hasUnsavedChanges.value && !window.confirm('Discard unsaved changes?')) return
    emit('close')
}

function confirmLeave() {
    if (!props.open || !hasUnsavedChanges.value) return true
    return window.confirm('Discard unsaved changes?')
}

function handleBeforeUnload(event) {
    if (!props.open || !hasUnsavedChanges.value) return
    event.preventDefault()
    event.returnValue = ''
}

watch(() => props.open, (open) => {
    if (open) loadRows()
})

onBeforeRouteLeave(() => confirmLeave())

onBeforeUnmount(() => {
    window.removeEventListener('beforeunload', handleBeforeUnload)
})

watch(() => props.open, (open) => {
    if (open) window.addEventListener('beforeunload', handleBeforeUnload)
    else window.removeEventListener('beforeunload', handleBeforeUnload)
}, { immediate: true })
</script>

<template>
    <Transition enter-active-class="transition duration-200 ease-out" enter-from-class="opacity-0"
        enter-to-class="opacity-100" leave-active-class="transition duration-150 ease-in"
        leave-from-class="opacity-100" leave-to-class="opacity-0">
        <section v-if="open" role="dialog" aria-modal="true"
            :aria-labelledby="`edit-${section.key}-title`"
            class="fixed inset-0 z-[70] flex items-center justify-center bg-slate-900/40 p-3 sm:p-6"
            @click.self="requestClose">
            <div class="w-full max-w-2xl rounded-xl bg-white shadow-xl">
                <header class="flex items-start justify-between gap-4 border-b border-slate-100 p-5 sm:p-6">
                    <div>
                        <h2 :id="`edit-${section.key}-title`" class="text-xl font-semibold text-[#404040]">
                            Edit {{ section.title }}
                        </h2>
                        <p class="mt-1 text-sm text-slate-500">Changes are saved only when you click Save.</p>
                    </div>
                    <button type="button" @click="requestClose" aria-label="Close dialog"
                        class="rounded-lg p-1.5 text-slate-400 transition hover:bg-slate-100 hover:text-slate-700">
                        <X :size="20" />
                    </button>
                </header>

                <div class="p-5 sm:p-6">
                    <p v-if="errorMessage" role="alert"
                        class="mb-4 rounded-lg bg-red-50 p-3 text-sm text-red-700">
                        {{ errorMessage }}
                    </p>

                    <label class="block text-sm font-medium text-slate-700">
                        Search
                        <input v-model="searchQuery" type="search" placeholder="Search items"
                            class="mt-1 w-full rounded-lg border border-slate-200 px-3 py-2.5 text-sm text-slate-700 outline-none focus:border-blue-500">
                    </label>

                    <div v-if="loading" class="flex h-48 items-center justify-center">
                        <LoaderCircle :size="24" class="animate-spin text-blue-700" />
                        <span class="ml-2 text-sm text-slate-500">Loading...</span>
                    </div>

                    <div v-else class="mt-4 max-h-[55vh] overflow-y-auto pr-1">
                        <p v-if="rows.length === 0"
                            class="rounded-lg border border-dashed border-slate-200 p-8 text-center text-sm text-slate-500">
                            No items found. Add one to get started.
                        </p>
                        <p v-else-if="filteredRows.length === 0"
                            class="rounded-lg border border-dashed border-slate-200 p-8 text-center text-sm text-slate-500">
                            No items match your search.
                        </p>

                        <div v-for="row in filteredRows" :key="row._key"
                            class="mb-3 rounded-lg border border-slate-200 p-3"
                            :class="{ 'border-red-200 bg-red-50/40': row._toDelete }">
                            <div class="flex items-start gap-2">
                                <div class="min-w-0 flex-1">
                                    <label class="block text-xs font-medium text-slate-500">
                                        {{ section.key === 'purposes' ? 'Purpose name' : 'Name' }}
                                    </label>
                                    <input
                                        :ref="(element) => setInputRef(element, row)"
                                        :value="row[nameField]"
                                        type="text"
                                        :disabled="row._toDelete"
                                        :class="errors[row._key]?.[nameField]
                                            ? 'border-red-400'
                                            : 'border-slate-200'"
                                        class="mt-1 w-full rounded-lg border bg-white px-3 py-2 text-sm text-slate-700 outline-none focus:border-blue-500 disabled:bg-slate-100"
                                        @input="(event) => {
                                            row[nameField] = event.target.value
                                            clearFieldError(row, nameField)
                                        }">
                                    <p v-if="errors[row._key]?.[nameField]"
                                        class="mt-1 flex items-center gap-1 text-xs text-red-600">
                                        <AlertCircle :size="13" />
                                        {{ errors[row._key][nameField] }}
                                    </p>
                                </div>

                                <button v-if="row._toDelete" type="button" @click="deleteRow(row)"
                                    class="mt-5 rounded-lg p-2 text-slate-500 transition hover:bg-slate-100 hover:text-slate-700"
                                    aria-label="Undo deletion">
                                    <RotateCcw :size="17" />
                                </button>
                                <button v-else type="button" @click="deleteRow(row)"
                                    :disabled="deletingKey === row._key"
                                    class="mt-5 rounded-lg p-2 text-red-500 transition hover:bg-red-50 hover:text-red-700 disabled:opacity-50"
                                    aria-label="Delete item">
                                    <Trash2 :size="17" />
                                </button>
                            </div>

                            <div v-if="section.key === 'purposes'" class="mt-3">
                                <label class="block text-xs font-medium text-slate-500">
                                    Description (optional)
                                </label>
                                <textarea v-model="row.description" rows="2" :disabled="row._toDelete"
                                    class="mt-1 w-full rounded-lg border border-slate-200 bg-white px-3 py-2 text-sm text-slate-700 outline-none focus:border-blue-500 disabled:bg-slate-100"></textarea>
                            </div>

                            <p v-if="row._toDelete" class="mt-2 text-xs font-medium text-red-600">
                                Marked for deletion
                            </p>
                        </div>

                        <button type="button" @click="addRow"
                            class="mt-1 flex items-center gap-1 rounded-lg border border-dashed border-blue-300 px-3 py-2 text-sm font-medium text-blue-700 transition hover:bg-blue-50">
                            <Plus :size="16" /> Add
                        </button>
                    </div>
                </div>

                <footer class="flex justify-end gap-2 border-t border-slate-100 p-5 sm:p-6">
                    <button type="button" @click="requestClose" :disabled="saving"
                        class="rounded-lg border border-slate-200 px-4 py-2.5 text-sm font-medium text-slate-600 transition hover:bg-slate-50 disabled:opacity-50">
                        Cancel
                    </button>
                    <button type="button" @click="save"
                        :disabled="saving || loading || !hasUnsavedChanges"
                        class="flex items-center gap-2 rounded-lg bg-blue-700 px-4 py-2.5 text-sm font-medium text-white transition hover:bg-blue-800 disabled:cursor-not-allowed disabled:opacity-60">
                        <LoaderCircle v-if="saving" :size="16" class="animate-spin" />
                        {{ saving ? 'Saving...' : 'Save' }}
                    </button>
                </footer>
            </div>
        </section>
    </Transition>
</template>
