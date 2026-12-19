<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { Save, Search, X } from '@lucide/vue'
import { getMedicines } from '../../services/Fetches'
import { updateMedicine } from '../../services/Medicines'
import {
    DEFAULT_BENEFICIARY_BUDGET,
    getBeneficiaryBudgetSettings,
    saveBeneficiaryBudgetSettings
} from '../../services/BeneficiaryBudget'
import DropdownConfiguration from './DropdownConfiguration.vue'

const storageKey = 'botechka_configuration'
const settings = reactive({
    organizationName: 'Botechka',
    expiryAlertDays: 90
})
const successMessage = ref('')
const errorMessage = ref('')
const medicines = ref([])
const searchQuery = ref('')
const isLoadingMedicines = ref(false)
const isRefreshingMedicine = ref(false)
const isSavingRestockLevel = ref(false)
const isRestockModalOpen = ref(false)
const selectedMedicine = ref(null)
const restockLevelDraft = ref(0)
const restockError = ref('')
const beneficiaryBudget = reactive({ ...DEFAULT_BENEFICIARY_BUDGET })
const isLoadingBeneficiaryBudget = ref(true)
const isSavingBeneficiaryBudget = ref(false)
const beneficiaryBudgetSuccess = ref('')
const beneficiaryBudgetError = ref('')

const matchingMedicines = computed(() => {
    const query = searchQuery.value.trim().toLowerCase()
    if (!query) return []

    return medicines.value.filter((medicine) => [
        medicine.medicine_name,
        medicine.unit,
        medicine.dosage,
        medicine.medicine_id
    ].some((value) => String(value || '').toLowerCase().includes(query)))
        .slice(0, 8)
})

async function loadMedicines() {
    isLoadingMedicines.value = true
    errorMessage.value = ''
    try {
        medicines.value = await getMedicines()
    } catch (error) {
        console.error('Unable to load medicines for restock settings:', error)
        errorMessage.value = error.message || 'Unable to load medicines from inventory.'
    } finally {
        isLoadingMedicines.value = false
    }
}

async function loadBeneficiaryBudget() {
    isLoadingBeneficiaryBudget.value = true
    beneficiaryBudgetError.value = ''

    try {
        Object.assign(beneficiaryBudget, await getBeneficiaryBudgetSettings())
    } catch (error) {
        console.error('Unable to load beneficiary budget settings:', error)
        beneficiaryBudgetError.value = error.message || 'Unable to load beneficiary budget settings.'
    } finally {
        isLoadingBeneficiaryBudget.value = false
    }
}

async function saveBeneficiaryBudget() {
    if (isSavingBeneficiaryBudget.value || isLoadingBeneficiaryBudget.value) return

    const annualBudget = Number(beneficiaryBudget.annual_beneficiary_budget)
    const threshold = Number(beneficiaryBudget.budget_threshold)
    if (!Number.isFinite(annualBudget) || annualBudget < 0
        || !Number.isFinite(threshold) || threshold < 0) {
        beneficiaryBudgetError.value = 'Enter valid amounts that are zero or greater.'
        beneficiaryBudgetSuccess.value = ''
        return
    }

    isSavingBeneficiaryBudget.value = true
    beneficiaryBudgetError.value = ''
    beneficiaryBudgetSuccess.value = ''
    try {
        const saved = await saveBeneficiaryBudgetSettings({
            annual_beneficiary_budget: annualBudget,
            budget_threshold: threshold
        })
        Object.assign(beneficiaryBudget, saved)
        beneficiaryBudgetSuccess.value = 'Beneficiary budget settings saved.'
    } catch (error) {
        console.error('Unable to save beneficiary budget settings:', error)
        beneficiaryBudgetError.value = error.message || 'Unable to save beneficiary budget settings.'
    } finally {
        isSavingBeneficiaryBudget.value = false
    }
}

function saveSettings() {
    if (!Number.isInteger(settings.expiryAlertDays) || settings.expiryAlertDays < 0) {
        errorMessage.value = 'Default Expiration Alert Days must be a whole number that is zero or greater.'
        successMessage.value = ''
        return
    }

    try {
        localStorage.setItem(storageKey, JSON.stringify(settings))
        window.dispatchEvent(new CustomEvent('botechka:configuration-updated'))
        errorMessage.value = ''
        successMessage.value = 'Inventory defaults saved.'
    } catch (error) {
        console.error('Unable to save inventory defaults:', error)
        errorMessage.value = 'Inventory defaults could not be saved in this browser.'
    }
}

async function openRestockModal(medicine) {
    isRefreshingMedicine.value = true
    restockError.value = ''
    errorMessage.value = ''
    try {
        const latestMedicines = await getMedicines()
        medicines.value = latestMedicines
        const latestMedicine = latestMedicines.find((item) => item.id === medicine.id)
        if (!latestMedicine) throw new Error('This medicine is no longer available in inventory.')

        selectedMedicine.value = latestMedicine
        restockLevelDraft.value = Number(latestMedicine.restock_level ?? 0)
        searchQuery.value = ''
        isRestockModalOpen.value = true
    } catch (error) {
        console.error('Unable to open restock level editor:', error)
        errorMessage.value = error.message || 'Unable to load the latest medicine details.'
    } finally {
        isRefreshingMedicine.value = false
    }
}

function closeRestockModal() {
    if (isSavingRestockLevel.value) return
    isRestockModalOpen.value = false
    selectedMedicine.value = null
    restockError.value = ''
}

async function saveRestockLevel() {
    if (!selectedMedicine.value || isSavingRestockLevel.value) return

    const value = restockLevelDraft.value
    if (value === '' || !Number.isInteger(Number(value)) || Number(value) < 0) {
        restockError.value = 'Enter a whole number that is zero or greater.'
        return
    }

    isSavingRestockLevel.value = true
    restockError.value = ''
    errorMessage.value = ''
    try {
        const response = await updateMedicine(selectedMedicine.value.id, {
            restock_level: Number(value)
        })
        if (response.error) throw response.error

        const savedMedicine = response.data
        medicines.value = medicines.value.map((medicine) =>
            medicine.id === savedMedicine.id ? savedMedicine : medicine)
        successMessage.value = `Restock level updated for ${savedMedicine.medicine_name}.`
        isRestockModalOpen.value = false
        selectedMedicine.value = null
    } catch (error) {
        console.error('Unable to update medicine restock level:', error)
        restockError.value = error.message || 'Unable to save this restock level.'
    } finally {
        isSavingRestockLevel.value = false
    }
}

onMounted(() => {
    try {
        const saved = JSON.parse(localStorage.getItem(storageKey) || '{}')
        Object.assign(settings, saved)
        if (!Number.isInteger(Number(settings.expiryAlertDays)) || Number(settings.expiryAlertDays) < 0) {
            settings.expiryAlertDays = 90
        } else {
            settings.expiryAlertDays = Number(settings.expiryAlertDays)
        }
    } catch (error) {
        console.error('Unable to load saved configuration:', error)
        errorMessage.value = 'Saved configuration could not be read.'
    }
    loadMedicines()
    loadBeneficiaryBudget()
})
</script>

<template>
    <section class="font-inter">
        <!-- Page header -->
        <h1 class="text-2xl font-bold text-[#404040]">Configuration</h1>
        <p class="mt-1 text-sm text-[#808080]">
            Manage the values available in medicine and distribution dropdowns.
        </p>

        <p v-if="successMessage" role="status" class="mt-4 rounded-lg bg-emerald-50 p-3 text-sm text-emerald-700">
            {{ successMessage }}
        </p>
        <p v-if="errorMessage" role="alert" class="mt-4 rounded-lg bg-red-50 p-3 text-sm text-red-700">
            {{ errorMessage }}
        </p>

        <!-- 1. Inventory Defaults -->
        <section class="mt-6 border-t border-slate-100 pt-6">
            <h2 class="text-lg font-semibold text-[#404040]">Inventory Defaults</h2>
            <p class="mt-1 text-sm text-slate-500">Configure Inventory Alerts</p>

            <form @submit.prevent="saveSettings" class="mt-5 grid max-w-2xl gap-5">
                <label class="text-sm font-medium text-slate-700">
                    Organization name
                    <input v-model.trim="settings.organizationName" type="text" required
                        class="mt-1 w-full rounded-lg border border-slate-200 bg-white px-3 py-2.5 outline-none focus:border-blue-500">
                </label>
                <label class="text-sm font-medium text-slate-700">
                    Default Expiration Alert Days
                    <input v-model.number="settings.expiryAlertDays" type="number" min="0" step="1" required
                        class="mt-1 w-full rounded-lg border border-slate-200 bg-white px-3 py-2.5 outline-none focus:border-blue-500">
                    <span class="mt-1 block text-xs font-normal text-slate-500">Default: 90 days; a medicine's own
                        value takes precedence.</span>
                </label>
                <button type="submit"
                    class="flex w-fit items-center gap-2 rounded-lg bg-blue-700 px-4 py-2.5 text-sm font-medium text-white transition hover:bg-blue-800">
                    <Save :size="16" /> Save configuration
                </button>
            </form>
        </section>

        <!-- 2. Dropdown Lists (header inside DropdownConfiguration must match, see note below) -->
        <section class="mt-6 border-t border-slate-100 pt-6">
            <DropdownConfiguration />
        </section>

        <!-- 3. Restock Level Configuration -->
        <section class="mt-6 border-t border-slate-100 pt-6">
            <h2 class="text-lg font-semibold text-[#404040]">Restock Level Configuration</h2>
            <p class="mt-1 text-sm text-slate-500">
                Set the minimum stock level for medicines in your inventory.
            </p>

            <div class="mt-4 max-w-2xl">
                <label for="restock-search" class="text-sm font-medium text-slate-700">Medicine Name</label>

                <div class="relative mt-1">
                    <Search :size="18"
                        class="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-slate-400" />
                    <input id="restock-search" v-model="searchQuery" type="search" autocomplete="off"
                        placeholder="Type a medicine name or unit"
                        :disabled="isLoadingMedicines || isRefreshingMedicine"
                        class="w-full rounded-lg border border-slate-200 bg-white py-2.5 pl-10 pr-3 text-sm text-slate-700 outline-none transition placeholder:text-slate-400 focus:border-blue-500 disabled:bg-slate-50">

                    <div v-if="searchQuery.trim()"
                        class="absolute z-10 mt-2 max-h-72 w-full overflow-y-auto rounded-lg border border-slate-200 bg-white shadow-lg">
                        <p v-if="isLoadingMedicines" class="px-4 py-3 text-sm text-slate-500">
                            Loading inventory...
                        </p>
                        <p v-else-if="isRefreshingMedicine" class="px-4 py-3 text-sm text-slate-500">
                            Loading latest medicine details...
                        </p>
                        <p v-else-if="!matchingMedicines.length" class="px-4 py-3 text-sm text-slate-500">
                            No medicines match your search.
                        </p>
                        <button v-for="medicine in matchingMedicines" :key="medicine.id" type="button"
                            @click="openRestockModal(medicine)"
                            class="flex w-full items-center justify-between gap-4 border-b border-slate-100 px-4 py-3 text-left last:border-0 hover:bg-slate-50">
                            <span class="min-w-0">
                                <span class="block truncate text-sm font-medium text-slate-800">{{
                                    medicine.medicine_name }}</span>
                                <span class="block text-xs text-slate-500">{{ medicine.dosage }} · {{ medicine.unit
                                    }}</span>
                            </span>
                            <span class="shrink-0 text-xs text-slate-500">
                                Stock {{ medicine.quantity ?? 0 }} · Min {{ medicine.restock_level ?? 0 }}
                            </span>
                        </button>
                    </div>
                </div>
            </div>

            <p class="mt-2 text-xs text-slate-500">
                Select a medicine to view its current stock and edit its minimum stock level.
            </p>
        </section>

        <!-- 4. Beneficiary Budget (no more box) -->
        <section class="mt-6 border-t border-slate-100 pt-6">
            <h2 class="text-lg font-semibold text-[#404040]">Beneficiary Budget</h2>
            <p class="mt-1 text-sm text-slate-500">
                Annual budget and allowable overage before an availment is blocked.
            </p>

            <p v-if="beneficiaryBudgetSuccess" role="status"
                class="mt-4 rounded-lg bg-emerald-50 p-3 text-sm text-emerald-700">
                {{ beneficiaryBudgetSuccess }}
            </p>
            <p v-if="beneficiaryBudgetError" role="alert" class="mt-4 rounded-lg bg-red-50 p-3 text-sm text-red-700">
                {{ beneficiaryBudgetError }}
            </p>

            <form @submit.prevent="saveBeneficiaryBudget" class="mt-5 grid max-w-2xl gap-5">
                <div class="grid gap-5 sm:grid-cols-2">
                    <label class="text-sm font-medium text-slate-700">
                        Annual Beneficiary Budget (₱)
                        <input v-model.number="beneficiaryBudget.annual_beneficiary_budget" type="number" min="0"
                            step="0.01" required :disabled="isLoadingBeneficiaryBudget || isSavingBeneficiaryBudget"
                            class="mt-1 w-full rounded-lg border border-slate-200 bg-white px-3 py-2.5 outline-none focus:border-blue-500 disabled:bg-slate-50">
                    </label>
                    <label class="text-sm font-medium text-slate-700">
                        Budget Threshold (₱)
                        <input v-model.number="beneficiaryBudget.budget_threshold" type="number" min="0" step="0.01"
                            required :disabled="isLoadingBeneficiaryBudget || isSavingBeneficiaryBudget"
                            class="mt-1 w-full rounded-lg border border-slate-200 bg-white px-3 py-2.5 outline-none focus:border-blue-500 disabled:bg-slate-50">
                        <span class="mt-1 block text-xs font-normal text-slate-500">
                            Can be overridden for individual beneficiaries.
                        </span>
                    </label>
                </div>
                <button type="submit" :disabled="isLoadingBeneficiaryBudget || isSavingBeneficiaryBudget"
                    class="flex w-fit items-center gap-2 rounded-lg bg-blue-700 px-4 py-2.5 text-sm font-medium text-white transition hover:bg-blue-800 disabled:cursor-not-allowed disabled:opacity-60">
                    <Save :size="16" /> {{ isSavingBeneficiaryBudget ? 'Saving...' : 'Save Beneficiary Budget' }}
                </button>
            </form>
        </section>

        <!-- Restock modal (unchanged) -->
        <div v-if="isRestockModalOpen && selectedMedicine"
            class="fixed inset-0 z-50 flex items-center justify-center bg-slate-900/40 p-4"
            @click.self="closeRestockModal">
            <section role="dialog" aria-modal="true" aria-labelledby="restock-modal-title"
                class="w-full max-w-lg rounded-xl border border-slate-100 bg-white p-5 shadow-xl sm:p-6">
                <header class="flex items-start justify-between gap-4">
                    <div>
                        <h3 id="restock-modal-title" class="text-lg font-semibold text-[#404040]">Edit restock level
                        </h3>
                        <p class="mt-1 text-sm text-slate-500">Update the minimum stock for this medicine.</p>
                    </div>
                    <button type="button" @click="closeRestockModal" aria-label="Close dialog"
                        class="rounded-lg p-1 text-slate-400 transition hover:bg-slate-100 hover:text-slate-700">
                        <X :size="20" />
                    </button>
                </header>

                <form @submit.prevent="saveRestockLevel" class="mt-5 space-y-4">
                    <label class="block text-sm font-medium text-slate-700">
                        Medicine name &amp; unit
                        <input
                            :value="`${selectedMedicine.medicine_name} · ${selectedMedicine.dosage || ''} ${selectedMedicine.unit || ''}`"
                            type="text" readonly
                            class="mt-1 w-full rounded-lg border border-slate-200 bg-slate-50 px-3 py-2.5 text-sm text-slate-600">
                    </label>

                    <label class="block text-sm font-medium text-slate-700">
                        Current stock quantity
                        <input :value="`${selectedMedicine.quantity ?? 0} ${selectedMedicine.unit || ''}`" type="text"
                            readonly
                            class="mt-1 w-full rounded-lg border border-slate-200 bg-slate-50 px-3 py-2.5 text-sm text-slate-600">
                    </label>

                    <label class="block text-sm font-medium text-slate-700">
                        Restock level / minimum stock
                        <input v-model.number="restockLevelDraft" type="number" min="0" step="1" required
                            class="mt-1 w-full rounded-lg border border-slate-200 bg-white px-3 py-2.5 text-sm text-slate-700 outline-none focus:border-blue-500">
                    </label>

                    <p v-if="restockError" role="alert" class="rounded-lg bg-red-50 p-3 text-sm text-red-700">
                        {{ restockError }}
                    </p>

                    <footer class="flex justify-end gap-2 border-t border-slate-100 pt-4">
                        <button type="button" @click="closeRestockModal" :disabled="isSavingRestockLevel"
                            class="rounded-lg border border-slate-200 px-4 py-2.5 text-sm font-medium text-slate-600 transition hover:bg-slate-50 disabled:opacity-50">
                            Cancel
                        </button>
                        <button type="submit" :disabled="isSavingRestockLevel"
                            class="flex items-center gap-2 rounded-lg bg-blue-700 px-4 py-2.5 text-sm font-medium text-white transition hover:bg-blue-800 disabled:cursor-not-allowed disabled:opacity-60">
                            <Save :size="16" /> {{ isSavingRestockLevel ? 'Saving...' : 'Save' }}
                        </button>
                    </footer>
                </form>
            </section>
        </div>
    </section>
</template>