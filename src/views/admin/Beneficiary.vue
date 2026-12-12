<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { Pencil, Eye, Archive, RotateCcw, X, Check, Trash2 } from '@lucide/vue'
import Addnewbeneficiary from '../../components/modals/AddNewBeneficiary.vue'
import { deleteBeneficiary, getBeneficiaries, setBeneficiaryEligibility } from '../../services/Beneficiaries'
import { setRecordArchived } from '../../services/Archive'
import { supabase } from '../../supabase/supabase'
import AdminTopActions from '../../components/admin/AdminTopActions.vue'
import TablePagination from '../../components/TablePagination.vue'
import { usePagination } from '../../composable/usePagination.js'
import ViewSkeliton from '../../Skelitonloader/ViewSkeliton.vue'
import { formatDisplayDate } from '../../utils/dates.js'

const isModalOpen = ref(false)
const isEditModalOpen = ref(false)
const selectedBeneficiary = ref(null)
const beneficiaries = ref([])
const searchQuery = ref('')
const selectedType = ref('All')
const isLoading = ref(true)
const errorMessage = ref('')

const filteredBeneficiaries = computed(() => {
    const query = searchQuery.value.trim().toLowerCase()

    return beneficiaries.value.filter((beneficiary) => {
        const matchesSearch = !query || [
            beneficiary.beneficiary_code,
            beneficiary.first_name,
            beneficiary.middle_name,
            beneficiary.last_name,
            beneficiary.suffix,
            beneficiary.barangay,
            beneficiary.eligibility,
            beneficiary.beneficiary_type
        ].some((value) => String(value ?? '').toLowerCase().includes(query))
        const matchesType = selectedType.value === 'All'
            || beneficiary.beneficiary_type?.toLowerCase() === selectedType.value.toLowerCase()

        return matchesSearch && matchesType
    })
})
const { currentPage: beneficiaryPage, paginatedItems: paginatedBeneficiaries } = usePagination(filteredBeneficiaries)

async function fetchBeneficiaries() {
    isLoading.value = true
    errorMessage.value = ''

    try {
        const result = await getBeneficiaries()
        if (result.error) throw result.error
        beneficiaries.value = result.data || []
    } catch (error) {
        console.error('Unable to load beneficiaries:', error)
        errorMessage.value = error.message || 'Hindi ma-load ang beneficiaries. Subukan ulit.'
    } finally {
        isLoading.value = false
    }
}

async function archiveBeneficiary(beneficiary) {
    if (!window.confirm(`Archive ${getFullName(beneficiary)}?`)) return

    errorMessage.value = ''
    try {
        await setRecordArchived('Beneficiaries', beneficiary.beneficiary_id, true)
        await fetchBeneficiaries()
    } catch (error) {
        console.error('Unable to archive beneficiary:', error)
        errorMessage.value = error.message || 'Unable to archive this beneficiary.'
    }
}

async function updateEligibility(beneficiary, eligibility) {
    errorMessage.value = ''
    try {
        const result = await setBeneficiaryEligibility(beneficiary.beneficiary_id, eligibility)
        if (result.error) throw result.error
        const updatedBeneficiary = { ...beneficiary, ...result.data }
        beneficiaries.value = beneficiaries.value.map((item) =>
            item.beneficiary_id === beneficiary.beneficiary_id ? updatedBeneficiary : item
        )
        if (selectedBeneficiary.value?.beneficiary_id === beneficiary.beneficiary_id) {
            selectedBeneficiary.value = updatedBeneficiary
        }
    } catch (error) {
        console.error(`Unable to ${eligibility.toLowerCase()} beneficiary:`, error)
        errorMessage.value = error.message || 'Unable to update beneficiary eligibility.'
    }
}

async function removeBeneficiary(beneficiary) {
    if (!window.confirm(`Permanently delete ${getFullName(beneficiary)}? This cannot be undone.`)) return

    errorMessage.value = ''
    try {
        const result = await deleteBeneficiary(beneficiary.beneficiary_id)
        if (result.error) throw result.error
        if (selectedBeneficiary.value?.beneficiary_id === beneficiary.beneficiary_id) {
            selectedBeneficiary.value = null
        }
        await fetchBeneficiaries()
    } catch (error) {
        console.error('Unable to delete beneficiary:', error)
        errorMessage.value = error.message || 'Unable to delete this beneficiary.'
    }
}

function openEdit(beneficiary) {
    selectedBeneficiary.value = beneficiary
    isEditModalOpen.value = true
}

function closeEdit() {
    isEditModalOpen.value = false
    selectedBeneficiary.value = null
}

function getFullName(beneficiary) {
    return [
        beneficiary.first_name,
        beneficiary.middle_name,
        beneficiary.last_name,
        beneficiary.suffix
    ].filter(Boolean).join(' ')
}

function getAge(birthDate) {
    if (!birthDate) return '—'
    const today = new Date()
    const [year, month, day] = birthDate.slice(0, 10).split('-').map(Number)
    const birth = new Date(year, month - 1, day)
    if (Number.isNaN(birth.getTime()) || birth > today) return '—'
    let age = today.getFullYear() - birth.getFullYear()
    const hasHadBirthday = today.getMonth() > birth.getMonth()
        || (today.getMonth() === birth.getMonth() && today.getDate() >= birth.getDate())
    if (!hasHadBirthday) age -= 1
    return age >= 0 ? age : '—'
}

function formatDate(date) {
    return formatDisplayDate(date)
}

function formatCurrency(value) {
    return `₱${Number(value || 0).toLocaleString('en-PH', {
        minimumFractionDigits: 2,
        maximumFractionDigits: 2
    })}`
}

function handleBeneficiaryChange(payload) {
    if (payload.eventType === 'UPDATE') {
        const updatedBeneficiary = payload.new
        beneficiaries.value = beneficiaries.value
            .filter((beneficiary) => !(
                beneficiary.beneficiary_id === updatedBeneficiary.beneficiary_id
                && updatedBeneficiary.archived_at
            ))
            .map((beneficiary) => beneficiary.beneficiary_id === updatedBeneficiary.beneficiary_id
                ? { ...beneficiary, ...updatedBeneficiary }
                : beneficiary)

        if (selectedBeneficiary.value?.beneficiary_id === updatedBeneficiary.beneficiary_id) {
            selectedBeneficiary.value = updatedBeneficiary.archived_at
                ? null
                : { ...selectedBeneficiary.value, ...updatedBeneficiary }
        }
        return
    }

    fetchBeneficiaries()
}

let beneficiariesChannel

onMounted(() => {
    fetchBeneficiaries()
    beneficiariesChannel = supabase
        .channel('beneficiaries-management')
        .on('postgres_changes', { event: '*', schema: 'public', table: 'beneficiaries' }, handleBeneficiaryChange)
        .subscribe()
})

onUnmounted(() => {
    if (beneficiariesChannel) supabase.removeChannel(beneficiariesChannel)
})
</script>

<template>
    <ViewSkeliton v-if="isLoading" variant="table" />
    <section v-else class="w-full">
        <div class="flex items-start justify-between gap-4">
            <div>
                <h1 class="font-inter font-bold text-[#404040] text-lg">Beneficiaries</h1>
                <p class="text-sm text-[#808080]">Manage your beneficiary information</p>
            </div>
            <AdminTopActions />
        </div>
        <div class="mt-4">
            <div class="bg-white p-2 rounded-md flex-row 2xl:flex  w-full gap-2 items-center justify-between">
                <input v-model="searchQuery" type="search" placeholder="Search beneficiaries..."
                    class="p-2 bg-gray-100 2xl:max-w-5xl max-w-full w-full rounded-md">
                <div class="flex items-end justify-end gap-2 font-inter 2xl:mt-0 mt-2">
                    <button @click="isModalOpen = true"
                        class="flex items-center justify-center bg-blue-700 text-white p-2 px-4 gap-2 rounded-md hover:bg-blue-800 transition">
                        <span class="2xl:text-md text-sm">Add New Beneficiary</span>
                    </button>
                </div>
            </div>
        </div>
        <div class="w-full rounded-xl mt-4">
            <div class="mb-3 flex flex-wrap items-center justify-between gap-2">
                <div class="flex items-center justify-center gap-2 font-inter">
                    <button v-for="type in ['All', 'PWD', 'Regular', 'Senior']" :key="type" type="button"
                        @click="selectedType = type" :class="selectedType === type
                            ? 'border-[#2638ff] bg-blue-700 text-white'
                            : 'border-gray-200 bg-white text-gray-500 hover:bg-gray-100'"
                        class="rounded-full border px-4 py-1.5 text-sm transition">
                        {{ type }}
                    </button>
                </div>
                <div
                    class="flex items-center justify-between gap-4 p-2 rounded-md bg-white 2xl:w-fit w-full font-inter text-sm">
                    <span class="text-sm text-gray-500">{{ filteredBeneficiaries.length }} Beneficiaries</span>
                    <button type="button" @click="fetchBeneficiaries" :disabled="isLoading"
                        aria-label="Reload beneficiaries" title="Reload beneficiaries"
                        class="flex h-9 w-9 items-center justify-center rounded-full border border-gray-200 bg-white text-gray-500 transition hover:bg-gray-100 disabled:opacity-50">
                        <RotateCcw :size="16" :class="{ 'animate-spin': isLoading }" />
                    </button>
                </div>
            </div>
            <div class="w-full overflow-x-auto rounded-xl border border-gray-100 bg-white">
                <table class="w-full min-w-[1000px] border-collapse text-left">
                    <thead class="bg-blue-700 text-white">
                        <tr>
                            <th class="p-3 font-semibold text-gray-50">Beneficiary Name</th>
                            <th class="p-3 font-semibold text-gray-50">ID</th>
                            <th class="p-3 font-semibold text-gray-50">Barangay</th>
                            <th class="p-3 font-semibold text-gray-50">Beneficiary Type</th>
                            <th class="p-3 font-semibold text-gray-50">Age</th>
                            <th class="p-3 font-semibold text-gray-50">Registered</th>
                            <th class="p-3 font-semibold text-gray-50">Budget Status</th>
                            <th class="p-3 font-semibold text-gray-50 text-right">Remaining Budget</th>
                            <th class="p-3 font-semibold text-gray-50 text-right">Action</th>
                        </tr>
                    </thead>

                    <tbody class="divide-y divide-gray-100">
                        <tr v-if="isLoading">
                            <td colspan="9" class="p-6 text-center text-sm text-gray-500">Loading beneficiaries...</td>
                        </tr>
                        <tr v-else-if="errorMessage">
                            <td colspan="9" class="p-6 text-center text-sm text-red-600">{{ errorMessage }}</td>
                        </tr>
                        <tr v-else-if="filteredBeneficiaries.length === 0">
                            <td colspan="9" class="p-6 text-center text-sm text-gray-500">
                                {{ searchQuery ? 'No matching beneficiaries found.' : 'No beneficiaries yet.' }}
                            </td>
                        </tr>
                        <tr v-for="beneficiary in paginatedBeneficiaries" :key="beneficiary.beneficiary_id"
                            class="transition-colors odd:bg-white even:bg-gray-50 hover:bg-blue-50">
                            <td class="p-3 text-sm font-medium text-gray-700">{{ getFullName(beneficiary) }}</td>
                            <td class="p-3 text-sm text-gray-500">{{ beneficiary.beneficiary_code }}</td>
                            <td class="p-3 text-sm text-gray-600">{{ beneficiary.barangay || '—' }}</td>
                            <td class="p-3 text-sm text-gray-600">{{ beneficiary.beneficiary_type || '—' }}</td>
                            <td class="p-3 text-sm text-gray-600">{{ getAge(beneficiary.birth_date) }}</td>
                            <td class="whitespace-nowrap p-3 text-sm text-gray-500">{{
                                formatDate(beneficiary.registration_date) }}</td>
                            <td class="p-3">
    <span class="inline-flex whitespace-nowrap rounded-full px-2 py-1 text-xs font-medium"
        :class="{
            'bg-green-100 text-green-700': beneficiary.eligibility?.toLowerCase() === 'approved',
            'bg-red-100 text-red-700': beneficiary.eligibility?.toLowerCase() === 'rejected',
            'bg-amber-100 text-amber-700': !['approved', 'rejected'].includes(beneficiary.eligibility?.toLowerCase())
        }">
        {{ beneficiary.eligibility || '—' }}
    </span>
</td>
                            <td class="whitespace-nowrap p-3 text-right text-sm font-medium text-gray-700">
                                {{ formatCurrency(beneficiary.budget_remaining_amount) }}
                            </td>
                            <td class="p-3 text-right">
                                <div class="flex items-center justify-end gap-2">
                                    <button title="View" @click="selectedBeneficiary = beneficiary"
                                        class="rounded-lg border border-gray-300 p-1.5 text-gray-500 transition hover:bg-blue-50">
                                        <Eye size="18" />
                                    </button>
                                    <button title="Edit" @click="openEdit(beneficiary)"
                                        class="rounded-lg border border-gray-300 p-1.5 text-gray-500 transition hover:bg-amber-50">
                                        <Pencil size="18" />
                                    </button>
                                    <button title="Archive" @click="archiveBeneficiary(beneficiary)"
                                        class="rounded-lg border border-gray-300 p-1.5 text-gray-500 transition hover:bg-gray-100">
                                        <Archive size="18" />
                                    </button>
                                    <button v-if="beneficiary.eligibility?.toLowerCase() !== 'approved'"
                                        title="Approve" @click="updateEligibility(beneficiary, 'Approved')"
                                        class="rounded-lg border border-green-200 p-1.5 text-green-700 transition hover:bg-green-50">
                                        <Check size="18" />
                                    </button>
                                    <button v-if="beneficiary.eligibility?.toLowerCase() !== 'rejected'"
                                        title="Reject" @click="updateEligibility(beneficiary, 'Rejected')"
                                        class="rounded-lg border border-red-200 p-1.5 text-red-700 transition hover:bg-red-50">
                                        <X size="18" />
                                    </button>
                                    <button title="Delete" @click="removeBeneficiary(beneficiary)"
                                        class="rounded-lg border border-red-200 p-1.5 text-red-700 transition hover:bg-red-50">
                                        <Trash2 size="18" />
                                    </button>
                                </div>
                            </td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </div>

        <TablePagination v-model="beneficiaryPage" :total-items="filteredBeneficiaries.length"
            item-label="beneficiaries" aria-label="Beneficiaries pagination" class="rounded-lg bg-white px-3 py-3" />
    </section>

    <Addnewbeneficiary :IsOpen="isModalOpen" @close="isModalOpen = false" @saved="fetchBeneficiaries" />
    <Addnewbeneficiary :IsOpen="isEditModalOpen" :beneficiary="selectedBeneficiary" @close="closeEdit"
        @saved="fetchBeneficiaries" />
    <div v-if="selectedBeneficiary && !isEditModalOpen"
        class="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4"
        @click.self="selectedBeneficiary = null">
        <section role="dialog" aria-modal="true" aria-labelledby="beneficiary-details-title"
            class="w-full max-w-xl rounded-xl bg-white p-6 shadow-xl">
            <div class="flex items-start justify-between">
                <div>
                    <h2 id="beneficiary-details-title" class="text-xl font-bold text-gray-800">Beneficiary Details</h2>
                    <p class="mt-1 text-sm text-gray-500">{{ selectedBeneficiary.beneficiary_code }}</p>
                </div>
                <button type="button" aria-label="Close" @click="selectedBeneficiary = null"
                    class="rounded-lg p-2 text-gray-500 hover:bg-gray-100">
                    <X :size="18" />
                </button>
            </div>
            <dl class="mt-5 grid gap-4 sm:grid-cols-2">
                <div>
                    <dt class="text-xs text-gray-500">Name</dt>
                    <dd class="mt-1 text-sm font-medium">{{ getFullName(selectedBeneficiary) }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Type</dt>
                    <dd class="mt-1 text-sm font-medium">{{ selectedBeneficiary.beneficiary_type || '—' }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Annual Budget</dt>
                    <dd class="mt-1 text-sm font-medium">{{ formatCurrency(selectedBeneficiary.annual_budget_amount) }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Total Amount Used</dt>
                    <dd class="mt-1 text-sm font-medium">{{ formatCurrency(selectedBeneficiary.budget_used_amount) }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Remaining Budget</dt>
                    <dd class="mt-1 text-sm font-medium">{{ formatCurrency(selectedBeneficiary.budget_remaining_amount) }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Outstanding Balance</dt>
                    <dd class="mt-1 text-sm font-medium">{{ formatCurrency(selectedBeneficiary.budget_outstanding_amount) }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Eligibility</dt>
                    <dd class="mt-1 text-sm font-medium">{{ selectedBeneficiary.eligibility || 'Pending' }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Birth date</dt>
                    <dd class="mt-1 text-sm font-medium">{{ formatDate(selectedBeneficiary.birth_date) }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Sex</dt>
                    <dd class="mt-1 text-sm font-medium">{{ selectedBeneficiary.sex || '—' }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Contact</dt>
                    <dd class="mt-1 text-sm font-medium">{{ selectedBeneficiary.contact_number || '—' }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Barangay</dt>
                    <dd class="mt-1 text-sm font-medium">{{ selectedBeneficiary.barangay || '—' }}</dd>
                </div>
                <div class="sm:col-span-2">
                    <dt class="text-xs text-gray-500">Address</dt>
                    <dd class="mt-1 text-sm font-medium">{{ selectedBeneficiary.address || '—' }}</dd>
                </div>
            </dl>
            <div class="mt-6 flex flex-wrap justify-end gap-2">
                <button v-if="selectedBeneficiary.eligibility?.toLowerCase() !== 'approved'" type="button"
                    @click="updateEligibility(selectedBeneficiary, 'Approved')"
                    class="rounded-lg bg-green-700 px-4 py-2 text-sm font-semibold text-white hover:bg-green-800">
                    Approve
                </button>
                <button v-if="selectedBeneficiary.eligibility?.toLowerCase() !== 'rejected'" type="button"
                    @click="updateEligibility(selectedBeneficiary, 'Rejected')"
                    class="rounded-lg bg-red-700 px-4 py-2 text-sm font-semibold text-white hover:bg-red-800">
                    Reject
                </button>
            </div>
        </section>
    </div>
</template>