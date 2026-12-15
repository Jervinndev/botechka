<script setup>
import { onMounted, onUnmounted, ref, watch } from 'vue'
import { Pencil, Eye, Archive, RotateCcw, X } from '@lucide/vue'
import Addnewbeneficiary from '../../components/modals/AddNewBeneficiary.vue'
import {
    getBeneficiaries,
    resetBeneficiaryPassword,
    setBeneficiaryEligibility,
    setBeneficiaryVerification
} from '../../services/Beneficiaries'
import { setRecordArchived } from '../../services/Archive'
import { supabase } from '../../supabase/supabase'
import AdminTopActions from '../../components/admin/AdminTopActions.vue'
import TablePagination from '../../components/TablePagination.vue'
import ViewSkeliton from '../../Skelitonloader/ViewSkeliton.vue'
import { calculateAge, formatDisplayDate } from '../../utils/dates.js'
import { getMyProfile } from '../../services/Authservices.js'

/* ---------------------------------------------------------------- state */
const isModalOpen = ref(false)
const isEditModalOpen = ref(false)
const selectedBeneficiary = ref(null)
const beneficiaries = ref([])
const searchQuery = ref('')
const selectedType = ref('All')
const isLoading = ref(true)
const errorMessage = ref('')
const successMessage = ref('')
const beneficiaryPage = ref(1)
const beneficiaryCount = ref(0)
const beneficiaryPageSize = 10
const credentialModal = ref(null)
const currentRole = ref('')
const verifyingId = ref(null)

/* ---------------------------------------------------------- permissions */
const roleName = () => String(currentRole.value || '').toLowerCase()
const canManageVerification = () => ['super_admin', 'admin', 'personnel'].includes(roleName())
const canResetPassword = () => ['super_admin', 'admin'].includes(roleName())

/* ----------------------------------------------------------------- data */
async function fetchBeneficiaries({ silent = false } = {}) {
    if (!silent) isLoading.value = true
    errorMessage.value = ''

    try {
        const result = await getBeneficiaries({
            search: searchQuery.value,
            type: selectedType.value,
            page: beneficiaryPage.value,
            pageSize: beneficiaryPageSize
        })
        if (result.error) throw result.error
        beneficiaries.value = result.data || []
        beneficiaryCount.value = result.count || 0

        // Keep the open details modal in sync with the freshest row.
        if (selectedBeneficiary.value) {
            const fresh = beneficiaries.value.find(
                (row) => row.beneficiary_id === selectedBeneficiary.value.beneficiary_id
            )
            if (fresh) {
                selectedBeneficiary.value = {
                    ...selectedBeneficiary.value,
                    ...fresh,
                    verified_by_name: fresh.verification_status === 'verified'
                        ? selectedBeneficiary.value.verified_by_name
                        : null
                }
            }
        }
    } catch (error) {
        console.error('Unable to load beneficiaries:', error)
        errorMessage.value = error.message || 'Hindi ma-load ang beneficiaries. Subukan ulit.'
    } finally {
        isLoading.value = false
    }
}

async function handleBeneficiarySaved(savedBeneficiary) {
    await fetchBeneficiaries({ silent: true })
    if (savedBeneficiary?.temporaryPassword) {
        credentialModal.value = {
            email: savedBeneficiary.account_email || savedBeneficiary.accountEmail || '—',
            password: savedBeneficiary.temporaryPassword
        }
    }
    if (savedBeneficiary?.beneficiary_code) {
        successMessage.value = `Beneficiary saved. Code: ${savedBeneficiary.beneficiary_code}`
    }
}

async function archiveBeneficiary(beneficiary) {
    if (!window.confirm(`Archive ${getFullName(beneficiary)}?`)) return

    errorMessage.value = ''
    try {
        await setRecordArchived('Beneficiaries', beneficiary.beneficiary_id, true)
        await fetchBeneficiaries({ silent: true })
    } catch (error) {
        console.error('Unable to archive beneficiary:', error)
        errorMessage.value = error.message || 'Unable to archive this beneficiary.'
    }
}

/* ---------------------------------------------------------- eligibility */
async function updateEligibility(beneficiary, eligibility) {
    errorMessage.value = ''
    try {
        const result = await setBeneficiaryEligibility(beneficiary.beneficiary_id, eligibility)
        if (result.error) throw result.error
        await fetchBeneficiaries({ silent: true })
    } catch (error) {
        console.error(`Unable to ${eligibility.toLowerCase()} beneficiary:`, error)
        errorMessage.value = error.message || 'Unable to update beneficiary eligibility.'
    }
}

/* --------------------------------------------- verification (separate) */
async function updateVerification(beneficiary, verificationStatus) {
    if (!canManageVerification()) {
        errorMessage.value = 'Only administrators and personnel can change verification status.'
        return
    }
    if (verifyingId.value === beneficiary.beneficiary_id) return

    const confirmation = verificationStatus === 'verified'
        ? 'Verify this beneficiary?'
        : 'Remove verification?'
    if (!window.confirm(confirmation)) return

    errorMessage.value = ''
    verifyingId.value = beneficiary.beneficiary_id
    try {
        const result = await setBeneficiaryVerification(
            beneficiary.beneficiary_id,
            verificationStatus
        )
        if (result.error) throw result.error
        const changed = result.data

        let verifiedByName = null
        if (verificationStatus === 'verified' && changed?.verified_by) {
            const { data: verifier } = await supabase
                .from('profiles')
                .select('fname, mname, lname')
                .eq('id', changed.verified_by)
                .maybeSingle()
            if (verifier) {
                verifiedByName = [verifier.fname, verifier.mname, verifier.lname]
                    .filter(Boolean)
                    .join(' ')
            }
        }

        const patch = {
            verification_status: verificationStatus,
            verified_at: verificationStatus === 'verified'
                ? (changed?.verified_at || new Date().toISOString())
                : null,
            verified_by: verificationStatus === 'verified'
                ? (changed?.verified_by || null)
                : null,
            verified_by_name: verificationStatus === 'verified' ? verifiedByName : null
        }

        beneficiaries.value = beneficiaries.value.map((row) =>
            row.beneficiary_id === beneficiary.beneficiary_id ? { ...row, ...patch } : row
        )
        if (selectedBeneficiary.value?.beneficiary_id === beneficiary.beneficiary_id) {
            selectedBeneficiary.value = { ...selectedBeneficiary.value, ...patch }
        }
    } catch (error) {
        console.error('Unable to update beneficiary verification:', error)
        errorMessage.value = error.message || 'Unable to update verification status.'
    } finally {
        verifyingId.value = null
    }
}

/* ------------------------------------------------------------- password */
async function resetPassword(beneficiary) {
    if (!canResetPassword()) {
        errorMessage.value = 'Only administrators can reset beneficiary passwords.'
        return
    }
    if (!beneficiary.account_user_id && !beneficiary.user_id) {
        errorMessage.value = 'This beneficiary does not have a linked account yet.'
        return
    }
    if (!window.confirm(`Reset the login password for ${getFullName(beneficiary)}?`)) return

    errorMessage.value = ''
    const result = await resetBeneficiaryPassword(beneficiary.beneficiary_id)
    if (result.error) {
        errorMessage.value = result.error.message || 'Unable to reset the password.'
        return
    }
    credentialModal.value = {
        email: beneficiary.account_email || '—',
        password: result.temporaryPassword
    }
}

async function copyTemporaryPassword() {
    if (!credentialModal.value?.password) return
    try {
        await navigator.clipboard.writeText(credentialModal.value.password)
        successMessage.value = 'Temporary password copied.'
    } catch {
        errorMessage.value = 'Unable to copy. Select the password and copy it manually.'
    }
}

/* ---------------------------------------------------------------- modals */
function openEdit(beneficiary) {
    selectedBeneficiary.value = beneficiary
    isEditModalOpen.value = true
}

function closeEdit() {
    isEditModalOpen.value = false
    selectedBeneficiary.value = null
}

/* --------------------------------------------------------------- helpers */
function toSentenceCase(value) {
    if (!value) return '—'

    return String(value)
        .toLowerCase()
        .replace(/\b\w/g, char => char.toUpperCase())
}

function getFullName(beneficiary) {
    return [
        beneficiary.first_name,
        beneficiary.middle_name,
        beneficiary.last_name,
        beneficiary.suffix
    ]
        .filter(Boolean)
        .map(name => toSentenceCase(name))
        .join(' ')
}

function getAge(birthDate) {
    return calculateAge(birthDate) ?? '—'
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

/* -------------------------------------------------- realtime and watchers */
let beneficiariesChannel
let beneficiarySearchTimer

function handleBeneficiaryChange() {
    fetchBeneficiaries({ silent: true })
}

watch([searchQuery, selectedType], () => {
    beneficiaryPage.value = 1
    window.clearTimeout(beneficiarySearchTimer)
    beneficiarySearchTimer = window.setTimeout(() => fetchBeneficiaries(), 250)
})

watch(beneficiaryPage, () => fetchBeneficiaries())

onMounted(async () => {
    try {
        const profileResult = await getMyProfile()
        if (profileResult.success) currentRole.value = profileResult.data.role || ''
    } catch (error) {
        console.error('Unable to load the current account role:', error)
    }
    fetchBeneficiaries()
    beneficiariesChannel = supabase
        .channel('beneficiaries-management')
        .on('postgres_changes', { event: '*', schema: 'public', table: 'beneficiaries' }, handleBeneficiaryChange)
        .subscribe()
})

onUnmounted(() => {
    window.clearTimeout(beneficiarySearchTimer)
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
        <p v-if="successMessage" role="status"
            class="mt-3 rounded-lg border border-green-200 bg-green-50 px-4 py-2 text-sm text-green-700">
            {{ successMessage }}
        </p>
        <p v-if="errorMessage && beneficiaries.length" role="alert"
            class="mt-3 rounded-lg border border-red-200 bg-red-50 px-4 py-2 text-sm text-red-700">
            {{ errorMessage }}
        </p>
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
                    <button v-for="type in ['All', 'Regular', 'Minor', 'Senior', 'PWD']" :key="type" type="button"
                        @click="selectedType = type" :class="selectedType === type
                            ? 'border-[#2638ff] bg-blue-700 text-white'
                            : 'border-gray-200 bg-white text-gray-500 hover:bg-gray-100'"
                        class="rounded-full border px-4 py-1.5 text-sm transition">
                        {{ type }}
                    </button>
                </div>
                <div
                    class="flex items-center justify-between gap-4 p-2 rounded-md bg-white 2xl:w-fit w-full font-inter text-sm">
                    <span class="text-sm text-gray-500">{{ beneficiaryCount }} Beneficiaries</span>
                    <button type="button" @click="fetchBeneficiaries()" :disabled="isLoading"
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
                            <th class="p-3 font-semibold text-gray-50">Beneficiary Code</th>
                            <th class="p-3 font-semibold text-gray-50">Barangay</th>
                            <th class="p-3 font-semibold text-gray-50">Beneficiary Type</th>
                            <th class="p-3 font-semibold text-gray-50">Age</th>
                            <th class="p-3 font-semibold text-gray-50">Registered</th>
                            <th class="p-3 font-semibold text-gray-50">Eligibility</th>
                            <th class="p-3 font-semibold text-gray-50 text-right">Remaining Budget</th>
                            <th class="p-3 font-semibold text-gray-50 text-right">Action</th>
                        </tr>
                    </thead>

                    <tbody class="divide-y divide-gray-100">
                        <tr v-if="isLoading">
                            <td colspan="9" class="p-6 text-center text-sm text-gray-500">Loading beneficiaries...</td>
                        </tr>
                        <tr v-else-if="errorMessage && !beneficiaries.length">
                            <td colspan="9" class="p-6 text-center text-sm text-red-600">{{ errorMessage }}</td>
                        </tr>
                        <tr v-else-if="beneficiaries.length === 0">
                            <td colspan="9" class="p-6 text-center text-sm text-gray-500">
                                {{ searchQuery ? 'No matching beneficiaries found.' : 'No beneficiaries yet.' }}
                            </td>
                        </tr>
                        <tr v-for="beneficiary in beneficiaries" :key="beneficiary.beneficiary_id"
                            class="transition-colors odd:bg-white even:bg-gray-50 hover:bg-blue-50">
                            <td class="p-3 text-sm font-medium text-gray-700">{{ getFullName(beneficiary) }}</td>
                            <td class="p-3 text-sm text-gray-500">{{ beneficiary.beneficiary_code }}</td>
                            <td class="p-3 text-sm text-gray-600">{{ beneficiary.barangay || '—' }}</td>
                            <td class="p-3 text-sm text-gray-600">{{ beneficiary.beneficiary_type || '—' }}</td>
                            <td class="p-3 text-sm text-gray-600">{{ getAge(beneficiary.birth_date) }}</td>
                            <td class="whitespace-nowrap p-3 text-sm text-gray-500">{{
                                formatDate(beneficiary.registration_date) }}</td>
                            <td class="p-3">
                                <div class="flex flex-col items-start">
                                    <span
                                        class="inline-flex whitespace-nowrap rounded-full px-2 py-1 text-xs font-medium"
                                        :title="beneficiary.is_eligible ? '' : beneficiary.ineligible_reason" :class="beneficiary.is_eligible
                                            ? 'bg-green-100 text-green-700'
                                            : 'bg-red-100 text-red-700'">
                                        {{ beneficiary.is_eligible ? 'Eligible' : 'Not Eligible' }}
                                    </span>
                                    <span v-if="!beneficiary.is_eligible && beneficiary.ineligible_reason"
                                        class="mt-1 text-[11px] text-red-600">
                                        {{ beneficiary.ineligible_reason }}
                                    </span>
                                </div>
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
                                    <button
                                        v-if="canManageVerification()"
                                        type="button"
                                        :disabled="verifyingId === beneficiary.beneficiary_id"
                                        :title="beneficiary.verification_status === 'verified'
                                            ? 'Verified - click to remove verification'
                                            : 'Not Verified - click to verify'"
                                        @click="updateVerification(
                                            beneficiary,
                                            beneficiary.verification_status === 'verified' ? 'not_verified' : 'verified'
                                        )"
                                        :class="beneficiary.verification_status === 'verified'
                                            ? 'border-gray-300 text-gray-600 hover:bg-gray-100'
                                            : 'border-green-300 text-green-700 hover:bg-green-50'"
                                        class="whitespace-nowrap rounded-lg border px-3 py-1.5 text-xs font-semibold transition disabled:cursor-wait disabled:opacity-50">
                                        {{ beneficiary.verification_status === 'verified' ? 'Not Verify' : 'Verify' }}
                                    </button>
                                </div>
                            </td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </div>

        <TablePagination v-model="beneficiaryPage" :total-items="beneficiaryCount" :page-size="beneficiaryPageSize"
            item-label="beneficiaries" aria-label="Beneficiaries pagination" class="rounded-lg bg-white px-3 py-3" />
    </section>

    <Addnewbeneficiary :IsOpen="isModalOpen" @close="isModalOpen = false" @saved="handleBeneficiarySaved" />
    <Addnewbeneficiary :IsOpen="isEditModalOpen" :beneficiary="selectedBeneficiary" @close="closeEdit"
        @saved="handleBeneficiarySaved" />

    <!-- View beneficiary -->
    <div v-if="selectedBeneficiary && !isEditModalOpen"
        class="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4"
        @click.self="selectedBeneficiary = null">
        <section role="dialog" aria-modal="true" aria-labelledby="beneficiary-details-title"
            class="max-h-[90vh] w-full max-w-xl overflow-y-auto rounded-xl bg-white p-6 shadow-xl">
            <div class="flex items-start justify-between">
                <div>
                    <h2 id="beneficiary-details-title" class="text-xl font-bold text-gray-800">Beneficiary Details</h2>
                    <p class="mt-1 text-sm text-gray-500">
                        {{ selectedBeneficiary.beneficiary_code || '—' }}
                    </p>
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
                    <dd class="mt-1 text-sm font-medium">{{ formatCurrency(selectedBeneficiary.annual_budget_amount) }}
                    </dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Total Amount Used</dt>
                    <dd class="mt-1 text-sm font-medium">{{ formatCurrency(selectedBeneficiary.budget_used_amount) }}
                    </dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Remaining Budget</dt>
                    <dd class="mt-1 text-sm font-medium">{{ formatCurrency(selectedBeneficiary.budget_remaining_amount)
                        }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Outstanding Balance</dt>
                    <dd class="mt-1 text-sm font-medium">{{
                        formatCurrency(selectedBeneficiary.budget_outstanding_amount) }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Approval Status</dt>
                    <dd class="mt-1 text-sm font-medium">{{ selectedBeneficiary.eligibility || 'Pending' }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Verification Status</dt>
                    <dd class="mt-1">
                        <span class="inline-flex rounded-full px-2 py-1 text-xs font-medium"
                            :class="selectedBeneficiary.verification_status === 'verified'
                                ? 'bg-green-100 text-green-700'
                                : 'bg-red-100 text-red-700'">
                            {{ selectedBeneficiary.verification_status === 'verified' ? 'Verified' : 'Not Verified' }}
                        </span>
                        <span
                            v-if="selectedBeneficiary.verification_status === 'verified' && selectedBeneficiary.verified_at"
                            class="mt-1 block text-xs text-gray-500">
                            Verified on {{ formatDate(selectedBeneficiary.verified_at) }}
                            <template v-if="selectedBeneficiary.verified_by_name">
                                by {{ selectedBeneficiary.verified_by_name }}
                            </template>
                        </span>
                    </dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Account Email</dt>
                    <dd class="mt-1 break-all text-sm font-medium">{{ selectedBeneficiary.account_email || '—' }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Dispensing Eligibility</dt>
                    <dd class="mt-1">
                        <span class="inline-flex rounded-full px-2 py-1 text-xs font-medium" :class="selectedBeneficiary.is_eligible
                            ? 'bg-green-100 text-green-700'
                            : 'bg-red-100 text-red-700'">
                            {{ selectedBeneficiary.is_eligible ? 'Eligible' : 'Not Eligible' }} 
                        </span> <br>
                        <span v-if="selectedBeneficiary.ineligible_reason" class="ml-2 text-xs text-red-600">
                            {{ selectedBeneficiary.ineligible_reason }}
                        </span>
                    </dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Birth date</dt>
                    <dd class="mt-1 text-sm font-medium">{{ formatDate(selectedBeneficiary.birth_date) }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Age</dt>
                    <dd class="mt-1 text-sm font-medium">{{ getAge(selectedBeneficiary.birth_date) }}</dd>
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
                <button v-if="canManageVerification()" type="button"
                    :disabled="verifyingId === selectedBeneficiary.beneficiary_id"
                    @click="updateVerification(
                        selectedBeneficiary,
                        selectedBeneficiary.verification_status === 'verified' ? 'not_verified' : 'verified'
                    )"
                    :class="selectedBeneficiary.verification_status === 'verified'
                        ? 'border-gray-300 text-gray-600 hover:bg-gray-50'
                        : 'border-green-300 text-green-700 hover:bg-green-50'"
                    class="rounded-lg border px-4 py-2 text-sm font-semibold disabled:cursor-wait disabled:opacity-50">
                    {{ selectedBeneficiary.verification_status === 'verified' ? 'Mark Not Verified' : 'Mark Verified' }}
                </button>
                <button v-if="canResetPassword()" type="button"
                    :disabled="!selectedBeneficiary.account_user_id && !selectedBeneficiary.user_id"
                    @click="resetPassword(selectedBeneficiary)"
                    class="rounded-lg border border-blue-300 px-4 py-2 text-sm font-semibold text-blue-700 hover:bg-blue-50 disabled:cursor-not-allowed disabled:opacity-50">
                    Reset Password
                </button>
            </div>
        </section>
    </div>

    <!-- One-time credentials -->
    <div v-if="credentialModal"
        class="fixed inset-0 z-[60] flex items-center justify-center bg-black/40 p-4"
        @click.self="credentialModal = null">
        <section role="dialog" aria-modal="true" class="w-full max-w-md rounded-xl bg-white p-6 shadow-xl">
            <h2 class="text-xl font-bold text-gray-800">Beneficiary Login Credentials</h2>
            <p class="mt-2 text-sm text-red-600">
                This is only shown now. Save it or give it to the beneficiary.
            </p>
            <dl class="mt-4 space-y-3">
                <div>
                    <dt class="text-xs text-gray-500">Email</dt>
                    <dd class="mt-1 break-all font-medium text-gray-800">{{ credentialModal.email }}</dd>
                </div>
                <div>
                    <dt class="text-xs text-gray-500">Temporary password</dt>
                    <dd class="mt-1 flex items-center gap-2">
                        <input :value="credentialModal.password" readonly
                            class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 font-mono text-sm">
                        <button type="button" @click="copyTemporaryPassword"
                            class="whitespace-nowrap rounded-lg border border-blue-200 px-3 py-2 text-sm font-semibold text-blue-700">
                            Copy
                        </button>
                    </dd>
                </div>
            </dl>
            <div class="mt-6 flex justify-end">
                <button type="button" @click="credentialModal = null"
                    class="rounded-lg bg-blue-700 px-4 py-2 text-sm font-semibold text-white">
                    Close
                </button>
            </div>
        </section>
    </div>
</template>