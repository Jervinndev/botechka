<script setup>
import { computed, onMounted, onBeforeUnmount, ref } from 'vue';
import { Eye, X } from '@lucide/vue'
import Requestbeneficiarymodal from '../../components/modals/Requestbeneficiarymodal.vue';
import { cancelMedicineRequest, getMyMedicineRequests } from '../../services/MedicineRequests'
import BeneficiaryTopActions from '../../components/beneficiary/BeneficiaryTopActions.vue'
import { useRoute } from 'vue-router'
import ViewSkeliton from '../../Skelitonloader/ViewSkeliton.vue'
import { formatDisplayDate } from '../../utils/dates.js'
import { supabase } from '../../supabase/supabase.js'
import PickupInstructionsModal from '../../components/beneficiary/PickupInstructionsModal.vue'
import { getBeneficiaryDispensingEligibility } from '../../services/Beneficiaries.js'

const Ismodalopen = ref(false)
const route = useRoute()
const requests = ref([])
const loading = ref(true)
const errorMessage = ref('')
const requestNotice = ref({ message: '', date: '' })
const searchQuery = ref('')
const activeStatus = ref('all')
const cancellingRequestId = ref(null)
const selectedRequest = ref(null)
const instructionsRequest = ref(null)
let requestChannel = null

const pendingCount = computed(() => requests.value.filter(request => request.status === 'pending').length)
const approvedCount = computed(() => requests.value.filter(request => request.status === 'approved').length)
const filteredRequests = computed(() => {
    const query = searchQuery.value.trim().toLowerCase()

    return requests.value.filter(request => {
        const matchesStatus = activeStatus.value === 'all' || request.status === activeStatus.value
        const matchesQuery = !query || [
            request.medicine_name,
            request.purpose,
            request.status,
            request.request_id
        ].some(value => String(value ?? '').toLowerCase().includes(query))

        return matchesStatus && matchesQuery
    })
})
async function loadRequests() {
    loading.value = true
    errorMessage.value = ''

    try {
        requests.value = await getMyMedicineRequests()
    } catch (error) {
        console.error('Failed to load beneficiary medicine requests:', error)
        errorMessage.value = error.message || 'Unable to load your medicine requests.'
    } finally {
        loading.value = false
    }
}

async function cancelRequest(request) {
    cancellingRequestId.value = request.request_id
    errorMessage.value = ''

    try {
        await cancelMedicineRequest(request.request_id)
        await loadRequests()
    } catch (error) {
        console.error('Failed to cancel medicine request:', error)
        errorMessage.value = error.message || 'Unable to cancel this request.'
    } finally {
        cancellingRequestId.value = null
    }
}

function requestCode(requestId) {
    return `REQ-${String(requestId).padStart(4, '0')}`
}

function requestItems(request) {
    return request.items?.length ? request.items : [{
        medicine_name: request.medicine_name,
        medicine_dosage: request.medicine_dosage,
        medicine_unit: request.medicine_unit,
        quantity: request.quantity
    }]
}

function requestQuantity(request) {
    return requestItems(request).reduce((total, item) => total + Number(item.quantity || 0), 0)
}

function formatCurrency(value) {
    return `₱${Number(value || 0).toLocaleString('en-PH', {
        minimumFractionDigits: 2,
        maximumFractionDigits: 2
    })}`
}

function requestItemSubtotal(item) {
    return Number(item.unit_price || 0) * Number(item.quantity || 0)
}

function requestTotalValue(request) {
    const itemTotal = requestItems(request).reduce(
        (total, item) => total + requestItemSubtotal(item),
        0
    )
    const dispensedTotal = Number(request.total_value)
    return request.dispensed_by_name && Number.isFinite(dispensedTotal)
        ? dispensedTotal
        : itemTotal
}

function formatDate(date) {
    return formatDisplayDate(date)
}

function formatTime(date) {
    if (!date) return '—'
    const parsedDate = new Date(date)
    if (Number.isNaN(parsedDate.getTime())) return '—'
    return new Intl.DateTimeFormat('en-PH', {
        hour: 'numeric',
        minute: '2-digit'
    }).format(parsedDate)
}

function statusClass(status) {
    return {
        pending: 'bg-amber-50 text-amber-700',
        approved: 'bg-emerald-50 text-emerald-700',
        rejected: 'bg-red-50 text-red-700',
        cancelled: 'bg-gray-100 text-gray-600'
    }[status] || 'bg-gray-100 text-gray-600'
}

function getEligibilityNotice(status, nextDispensingDate) {
    const reason = String(status?.ineligible_reason || '').trim()
    const date = formatDisplayDate(
        status?.next_dispensing_date || nextDispensingDate,
        ''
    )

    if (reason) {
        if (/already received/i.test(reason)) {
            return date
                ? { message: 'Already received medicine. Next dispensing date:', date }
                : { message: 'Already received medicine.', date: '' }
        }
        return { message: reason, date: '' }
    }
    if (date) {
        return {
            message: 'Not eligible for medicine requests. Next dispensing date:',
            date
        }
    }
    if (status?.remaining_budget != null && Number(status.remaining_budget) <= 0) {
        return { message: 'No remaining budget', date: '' }
    }
    return { message: 'You are not eligible to request medicine.', date: '' }
}

async function openRequestModal() {
    errorMessage.value = ''
    requestNotice.value = { message: '', date: '' }

    try {
        const { data: { user }, error: authError } = await supabase.auth.getUser()
        if (authError) throw authError
        if (!user) throw new Error('You must be signed in to request medicine.')

        const { data: beneficiary, error: beneficiaryError } = await supabase
            .from('beneficiaries')
            .select('beneficiary_id, next_dispensing_date')
            .eq('profile_id', user.id)
            .is('archived_at', null)
            .maybeSingle()

        if (beneficiaryError) throw beneficiaryError
        if (!beneficiary) throw new Error('Unable to find your beneficiary record.')

        const eligibility = await getBeneficiaryDispensingEligibility(beneficiary.beneficiary_id)
        if (eligibility?.is_eligible) {
            Ismodalopen.value = true
            return
        }
        requestNotice.value = getEligibilityNotice(
            eligibility,
            beneficiary.next_dispensing_date
        )
    } catch (error) {
        console.error('Unable to check beneficiary eligibility:', error)
        errorMessage.value = error.message || 'Unable to check eligibility.'
    }
}

function handleRequestSaved() {
    Ismodalopen.value = false
    loadRequests()
}

onMounted(() => {
    Ismodalopen.value = Boolean(route.query.medicineId)
    loadRequests()
    requestChannel = supabase
        .channel('beneficiary-medicine-request-instructions')
        .on('postgres_changes', {
            event: '*',
            schema: 'public',
            table: 'medicine_requests'
        }, loadRequests)
        .subscribe()
})

onBeforeUnmount(() => {
    if (requestChannel) {
        void supabase.removeChannel(requestChannel)
    }
})
</script>

<template>
    <div class="font-inter text-gray-800">

        <!-- Top Header -->
        <header class="flex justify-between items-center mb-6">
            <div>
                <h1 class="text-lg font-bold text-gray-600 tracking-tight">Beneficiary Request Portal</h1>
                <p class="text-sm text-gray-500 mt-0.5">Submit and monitor your medicine requests easily</p>
            </div>
            <div>
                <BeneficiaryTopActions />
            </div>
        </header>

        <!-- Stats / Overview Cards -->
        <div class="grid grid-cols-1 md:grid-cols-3 gap-4 mb-4">
            <div class="bg-white p-5 rounded-2xl border border-gray-200 flex items-center justify-between">
                <div>
                    <p class="text-xs text-gray-400 font-medium">Total Requests</p>
                    <h2 class="text-2xl font-bold text-gray-900 mt-1">{{ requests.length }}</h2>
                </div>
                <div class="p-3 bg-blue-50 text-blue-600 rounded-xl">
                    <svg xmlns="http://www.w3.org/2000/svg" class="w-6 h-6" fill="none" viewBox="0 0 24 24"
                        stroke="currentColor">
                        <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2"
                            d="M9 5H7a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2V7a2 2 0 00-2-2h-2M9 5a2 2 0 002 2h2a2 2 0 002-2M9 5a2 2 0 012-2h2a2 2 0 012 2" />
                    </svg>
                </div>
            </div>

            <div class="bg-white p-5 rounded-2xl border border-gray-200 flex items-center justify-between">
                <div>
                    <p class="text-xs text-gray-400 font-medium">Pending Approval</p>
                    <h2 class="text-2xl font-bold text-amber-600 mt-1">{{ pendingCount }}</h2>
                </div>
                <div class="p-3 bg-amber-50 text-amber-600 rounded-xl">
                    <svg xmlns="http://www.w3.org/2000/svg" class="w-6 h-6" fill="none" viewBox="0 0 24 24"
                        stroke="currentColor">
                        <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2"
                            d="M12 8v4l3 3m6-3a9 9 0 11-18 0 9 9 0 0118 0z" />
                    </svg>
                </div>
            </div>

            <div class="bg-white p-5 rounded-2xl border border-gray-200 flex items-center justify-between">
                <div>
                    <p class="text-xs text-gray-400 font-medium">Approved / Ready</p>
                    <h2 class="text-2xl font-bold text-emerald-600 mt-1">{{ approvedCount }}</h2>
                </div>
                <div class="p-3 bg-emerald-50 text-emerald-600 rounded-xl">
                    <svg xmlns="http://www.w3.org/2000/svg" class="w-6 h-6" fill="none" viewBox="0 0 24 24"
                        stroke="currentColor">
                        <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M5 13l4 4L19 7" />
                    </svg>
                </div>
            </div>
        </div>

        <!-- Search & Filters -->
        <div class="flex flex-col md:flex-row justify-between items-stretch md:items-center gap-4 mb-4">
            <div class="relative w-full md:w-150">
                <svg xmlns="http://www.w3.org/2000/svg"
                    class="w-4 h-4 text-gray-400 absolute left-3.5 top-1/2 -translate-y-1/2" fill="none"
                    viewBox="0 0 24 24" stroke="currentColor">
                    <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2"
                        d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z" />
                </svg>
                <input v-model="searchQuery" type="text" placeholder="Search your requests..."
                    class="w-full bg-white text-xs text-gray-800 placeholder-gray-400 pl-10 pr-4 py-3 rounded-xl border border-gray-200 focus:outline-none focus:ring-1 focus:ring-blue-500" />
            </div>

            <div class="flex items-center gap-2">
                <button @click="activeStatus = 'all'"
                    :class="activeStatus === 'all' ? 'bg-blue-50 text-blue-700 border-blue-200' : 'bg-white text-gray-600 border-gray-200 hover:bg-gray-50'"
                    class="px-3.5 py-2.5 border rounded-xl text-xs font-semibold">
                    All Status
                </button>
                <button @click="activeStatus = 'pending'"
                    :class="activeStatus === 'pending' ? 'bg-blue-50 text-blue-700 border-blue-200' : 'bg-white text-gray-600 border-gray-200 hover:bg-gray-50'"
                    class="px-3.5 py-2.5 border rounded-xl text-xs font-semibold transition">
                    Pending
                </button>
                <button @click="activeStatus = 'approved'"
                    :class="activeStatus === 'approved' ? 'bg-blue-50 text-blue-700 border-blue-200' : 'bg-white text-gray-600 border-gray-200 hover:bg-gray-50'"
                    class="px-3.5 py-2.5 border rounded-xl text-xs font-semibold transition">
                    Approved
                </button>
                <button @click="openRequestModal"
                    class="px-4 py-2.5 bg-blue-700 text-white text-xs font-semibold rounded-lg hover:bg-blue-700 transition">
                    + Request Medicine
                </button>
            </div>
        </div>

        <!-- Requests History Table -->
        <p v-if="errorMessage" class="mb-4 rounded-lg bg-red-50 p-3 text-sm text-red-700" role="alert">
            {{ errorMessage }}
        </p>
        <p v-if="requestNotice.message" class="mb-4 rounded-lg bg-red-50 p-3 text-sm text-red-700" role="alert">
            {{ requestNotice.message }}
            <strong v-if="requestNotice.date" class="font-bold">{{ requestNotice.date }}</strong>
        </p>
        <div class="bg-white rounded-lg border border-gray-200 overflow-hidden">
            <div class="overflow-x-auto">
                <table class="w-full text-left border-collapse">
                    <thead>
                        <tr class="bg-blue-700 text-white text-[11px] font-semibold tracking-wider uppercase">
                            <th class="py-3.5 px-6">Request ID</th>
                            <th class="py-3.5 px-6">Date Requested</th>
                            <th class="py-3.5 px-6">Medicine Name</th>
                            <th class="py-3.5 px-6">Quantity</th>
                            <th class="py-3.5 px-6">Purpose / Ailment</th>
                            <th class="py-3.5 px-6">Status</th>
                            <th class="py-3.5 px-6 text-right">Action</th>
                        </tr>
                    </thead>
                    <tbody class="divide-y divide-gray-100 text-xs">

                        <tr v-for="request in filteredRequests" :key="request.request_id"
                            class="hover:bg-gray-50/50 transition">
                            <td class="py-4 px-6 font-semibold text-gray-900">{{ requestCode(request.request_id) }}</td>
                            <td class="py-4 px-6 text-gray-500">{{ formatDate(request.created_at) }}</td>
                            <td class="py-4 px-6">
                                <span v-for="item in requestItems(request)" :key="item.medicine_id || item.medicine_name"
                                    class="mb-1 block last:mb-0">
                                    <span class="font-bold text-gray-900">{{ item.medicine_name }}</span>
                                    <span class="text-[11px] text-gray-400"> {{ item.medicine_dosage }} {{ item.medicine_unit }}</span>
                                </span>
                            </td>
                            <td class="py-4 px-6 font-medium text-gray-700">{{ requestQuantity(request) }}</td>
                            <td class="py-4 px-6 text-gray-600">{{ request.purpose || '—' }}</td>
                            <td class="py-4 px-6">
                                <span :class="statusClass(request.status)"
                                    class="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-md text-[11px] font-semibold capitalize">
                                    <span class="w-1.5 h-1.5 rounded-full bg-current"></span>
                                    {{ request.status }}
                                </span>
                                <p v-if="request.rejection_reason" class="mt-1 max-w-xs text-[11px] text-red-600">
                                    Rejection reason: {{ request.rejection_reason }}
                                </p>
                            </td>
                            <td class="py-4 px-6 text-right">
                                <div class="flex justify-end gap-2">
                                    <button type="button" @click="selectedRequest = request"
                                        class="rounded-lg border border-gray-300 p-1.5 text-gray-500 transition hover:bg-blue-50">
                                        <Eye :size="18" />
                                    </button>
                                    <button v-if="request.status === 'approved' && request.pickup_instructions"
                                        type="button" @click="instructionsRequest = request"
                                        class="rounded-lg border border-blue-200 bg-blue-50 px-3 py-1.5 text-xs font-semibold text-blue-700 transition hover:bg-blue-100">
                                        View Instructions
                                    </button>
                                    <button v-if="request.status === 'pending'" type="button" @click="cancelRequest(request)"
                                        :disabled="cancellingRequestId === request.request_id"
                                        class="px-3 py-1.5 bg-gray-100 text-gray-600 hover:bg-gray-200 font-semibold rounded-lg transition disabled:opacity-50">
                                        {{ cancellingRequestId === request.request_id ? 'Cancelling...' : 'Cancel' }}
                                    </button>
                                </div>
                            </td>
                        </tr>
                        <tr v-if="loading">
                            <td colspan="7" class="p-0">
                                <ViewSkeliton variant="table" />
                            </td>
                        </tr>
                        <tr v-else-if="filteredRequests.length === 0">
                            <td colspan="7" class="py-10 text-center text-sm text-gray-500">No medicine requests found.</td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </div>

    </div>

    <Transition enter-active-class="transition duration-200 ease-out" enter-from-class="opacity-0"
        enter-to-class="opacity-100" leave-active-class="transition duration-150 ease-in"
        leave-from-class="opacity-100" leave-to-class="opacity-0">
        <section v-if="selectedRequest" class="fixed inset-0 z-[190] flex items-center justify-center bg-black/40 p-4"
            @click.self="selectedRequest = null">
            <div role="dialog" aria-modal="true" aria-labelledby="request-details-title"
                class="w-full max-w-xl rounded-2xl bg-white p-5 shadow-xl sm:p-6">
                <header class="flex items-start justify-between gap-4 border-b border-gray-100 pb-4">
                    <div>
                        <h2 id="request-details-title" class="text-lg font-bold text-gray-900">Request Details</h2>
                        <p class="mt-1 text-xs text-gray-500">{{ requestCode(selectedRequest.request_id) }}</p>
                    </div>
                    <div class="flex shrink-0 items-center gap-2">
                        <span :class="statusClass(selectedRequest.status)"
                            class="inline-flex items-center gap-1.5 rounded-md px-2.5 py-1 text-[11px] font-semibold capitalize">
                            <span class="h-1.5 w-1.5 rounded-full bg-current"></span>
                            {{ selectedRequest.status }}
                        </span>
                        <button type="button" aria-label="Close request details" @click="selectedRequest = null"
                            class="rounded-lg p-2 text-gray-500 transition hover:bg-gray-100 hover:text-gray-800">
                            <X :size="18" />
                        </button>
                    </div>
                </header>

                <div class="mt-5 grid gap-4 sm:grid-cols-2">
                    <div>
                        <p class="text-[11px] font-medium text-gray-500">Request ID</p>
                        <p class="mt-1 text-sm font-semibold text-gray-900">{{ requestCode(selectedRequest.request_id) }}</p>
                    </div>
                    <div>
                        <p class="text-[11px] font-medium text-gray-500">Date Requested</p>
                        <p class="mt-1 text-sm font-semibold text-gray-900">{{ formatDate(selectedRequest.created_at) }}</p>
                        <p class="mt-0.5 text-xs text-gray-500">{{ formatTime(selectedRequest.created_at) }}</p>
                    </div>
                </div>

                <section class="mt-5">
                    <h3 class="text-sm font-semibold text-gray-900">Medicine &amp; Request Details</h3>
                    <div class="mt-2 divide-y divide-gray-100 rounded-xl border border-gray-200">
                        <div v-for="(item, index) in requestItems(selectedRequest)"
                            :key="item.medicine_id || `${item.medicine_name}-${index}`"
                            class="flex flex-wrap items-start justify-between gap-3 p-3">
                            <div class="min-w-0 flex-1">
                                <p class="text-sm font-semibold text-gray-900">{{ item.medicine_name }}</p>
                                <p class="mt-0.5 text-xs text-gray-500">
                                    {{ item.medicine_dosage || '—' }} {{ item.medicine_unit || '' }}
                                </p>
                            </div>
                            <div class="text-right text-xs text-gray-600">
                                <p>Approved quantity: <span class="font-semibold">{{ item.approved_quantity ?? item.quantity }}</span></p>
                                <p v-if="item.requested_quantity != null" class="mt-0.5">
                                    Requested: <span class="font-semibold">{{ item.requested_quantity }}</span>
                                </p>
                                <p v-if="item.change_status && item.change_status !== 'unchanged'" class="mt-0.5 capitalize text-blue-700">
                                    {{ item.change_status.replaceAll('_', ' ') }}
                                </p>
                                <p class="mt-0.5">Subtotal: <span class="font-semibold">{{ formatCurrency(requestItemSubtotal(item)) }}</span></p>
                            </div>
                        </div>
                    </div>
                </section>

                <dl class="mt-4 grid gap-3 sm:grid-cols-2">
                    <div>
                        <dt class="text-[11px] font-medium text-gray-500">Purpose</dt>
                        <dd class="mt-1 text-sm text-gray-900">{{ selectedRequest.purpose || '—' }}</dd>
                    </div>
                    <div>
                        <dt class="text-[11px] font-medium text-gray-500">Dispensed By</dt>
                        <dd class="mt-1 text-sm text-gray-900">
                            {{ selectedRequest.dispensed_by_name || 'Not yet dispensed' }}
                        </dd>
                    </div>
                    <div class="rounded-xl sm:col-span-2">
                        <dt class="text-[11px] font-medium text-gray-500">Total Value</dt>
                        <dd class="mt-1 text-lg font-bold text-blue-800">{{ formatCurrency(requestTotalValue(selectedRequest)) }}</dd>
                    </div>
                </dl>
            </div>
        </section>
    </Transition>

    <PickupInstructionsModal
        :request="instructionsRequest"
        :allow-acknowledge="false"
        @close="instructionsRequest = null"
    />

    <Requestbeneficiarymodal :IsOpen="Ismodalopen" :initial-medicine-id="String(route.query.medicineId || '')"
        @close="Ismodalopen = false" @saved="handleRequestSaved" />
</template>