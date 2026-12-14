<script setup>
import { BookPlus, AlignVerticalSpaceAround, TriangleAlert, Plus } from '@lucide/vue'
import { computed, onMounted, onBeforeUnmount, nextTick, ref } from 'vue'
import gsap from 'gsap'
import BeneficiaryTopActions from '../../components/beneficiary/BeneficiaryTopActions.vue'
import Requestbeneficiarymodal from '../../components/modals/Requestbeneficiarymodal.vue'
import { getMyBeneficiaryDashboardData } from '../../services/BeneficiaryDashboard.js'
import { getMyMedicineRequests } from '../../services/MedicineRequests.js'
import ViewSkeliton from '../../Skelitonloader/ViewSkeliton.vue'
import { formatDisplayDate, formatDisplayDateTime } from '../../utils/dates.js'
import { supabase } from '../../supabase/supabase.js'
import PickupInstructionsModal from '../../components/beneficiary/PickupInstructionsModal.vue'
import { useApprovedInstructions } from '../../composable/useApprovedInstructions.js'

const requests = ref([])
const beneficiary = ref(null)
const history = ref([])
const isLoading = ref(true)
const fetchError = ref('')
const requestSuccess = ref('')
const isRequestModalOpen = ref(false)
const searchQuery = ref('')
const dashboardRoot = ref(null)
let gsapContext
let distributionChannel = null
let subscribedBeneficiaryId = null
const {
    queue: instructionQueue,
    currentIndex: instructionIndex,
    currentRequest: instructionRequest,
    isOpen: isInstructionsOpen,
    acknowledge: acknowledgeInstructions,
    remindLater: remindInstructionsLater,
    close: closeInstructions
} = useApprovedInstructions()

async function handleGotIt() {
    try {
        await acknowledgeInstructions()
    } catch (error) {
        console.error('Unable to acknowledge pickup instructions:', error)
    }
}

const filteredHistory = computed(() => {
    const query = searchQuery.value.trim().toLowerCase()
    if (!query) return history.value

    return history.value.filter((transaction) => [
        transaction.distribution_transaction_id,
        transaction.purpose,
        ...transaction.distribution_items.map((item) => item.medicine_name)
    ].some((value) => String(value ?? '').toLowerCase().includes(query)))
})

const requestCount = computed(() => requests.value.length)
const statusLabel = computed(() => beneficiary.value?.eligibility || 'Not linked')
const nextDispensingLabel = computed(() => {
    const date = beneficiary.value?.next_dispensing_date
    if (!date) return 'Not scheduled'

    const scheduledDate = new Date(`${String(date).slice(0, 10)}T00:00:00`)
    if (Number.isNaN(scheduledDate.getTime())) return 'Not scheduled'

    const today = new Date()
    today.setHours(0, 0, 0, 0)
    const daysLeft = Math.ceil((scheduledDate.getTime() - today.getTime()) / 86400000)
    if (daysLeft < 0) return 'Overdue'
    if (daysLeft === 0) return 'Today'
    return `${daysLeft} days left`
})

function formatDispensingDate(date) {
    return formatDisplayDate(date, 'No date set')
}

function formatDistributionDate(date) {
    return formatDisplayDateTime(date)
}

function formatCurrency(value) {
    return `₱${Number(value || 0).toLocaleString('en-PH', {
        minimumFractionDigits: 2,
        maximumFractionDigits: 2
    })}`
}

function getTransactionQuantity(transaction) {
    return transaction.distribution_items.reduce((total, item) => total + Number(item.quantity || 0), 0)
}

function getTransactionValue(transaction) {
    if (transaction.total_value != null) return Number(transaction.total_value) || 0

    return transaction.distribution_items.reduce((total, item) => {
        const returnedValue = (item.distribution_returns || [])
            .reduce((sum, itemReturn) => sum + Number(itemReturn.beneficiary_credit || 0), 0)
        return total + Math.max(Number(item.unit_price || 0) * Number(item.quantity || 0) - returnedValue, 0)
    }, 0)
}

async function loadDashboard() {
    isLoading.value = true
    fetchError.value = ''
    try {
        const [myRequests, dashboardData] = await Promise.all([
            getMyMedicineRequests(),
            getMyBeneficiaryDashboardData()
        ])
        requests.value = myRequests || []
        beneficiary.value = dashboardData.beneficiary
        history.value = dashboardData.history
        subscribeToDispensingUpdates(dashboardData.beneficiary?.beneficiary_id)
    } catch (error) {
        console.error('Error fetching beneficiary dashboard data:', error)
        fetchError.value = error.message || 'Unable to load your dashboard data.'
        requests.value = []
        beneficiary.value = null
        history.value = []
    } finally {
        isLoading.value = false
        await nextTick()
        animateDashboard()
    }
}

function subscribeToDispensingUpdates(beneficiaryId) {
    if (!beneficiaryId || String(beneficiaryId) === String(subscribedBeneficiaryId)) return

    if (distributionChannel) {
        void supabase.removeChannel(distributionChannel)
    }

    subscribedBeneficiaryId = beneficiaryId
    distributionChannel = supabase
        .channel(`beneficiary-dispensing-${beneficiaryId}`)
        .on('postgres_changes', {
            event: '*',
            schema: 'public',
            table: 'distribution_transactions',
            filter: `beneficiary_id=eq.${beneficiaryId}`
        }, loadDashboard)
        .subscribe((status, error) => {
            if (status === 'CHANNEL_ERROR' || status === 'TIMED_OUT') {
                console.error('Unable to subscribe to dispensing updates:', error || status)
            }
        })
}

function refreshDashboardOnFocus() {
    if (document.visibilityState === 'visible') loadDashboard()
}

function animateDashboard() {
    gsapContext?.revert()
    if (!dashboardRoot.value) return

    gsapContext = gsap.context(() => {
        gsap.from(dashboardRoot.value.querySelectorAll('[data-dashboard-header]'), {
            y: -12,
            opacity: 0,
            duration: 0.55,
            ease: 'power2.out'
        })
        gsap.from(dashboardRoot.value.querySelectorAll('[data-dashboard-card]'), {
            y: 18,
            opacity: 0,
            duration: 0.65,
            stagger: 0.08,
            ease: 'power2.out'
        })
        gsap.from(dashboardRoot.value.querySelectorAll('[data-dashboard-section]'), {
            y: 20,
            opacity: 0,
            duration: 0.7,
            stagger: 0.1,
            delay: 0.18,
            ease: 'power2.out'
        })
    }, dashboardRoot.value)
}

async function handleRequestSaved() {
    isRequestModalOpen.value = false
    requestSuccess.value = 'Medicine request submitted.'
    await loadDashboard()
}

function openRequestModal() {
    requestSuccess.value = ''
    isRequestModalOpen.value = true
}

onMounted(() => {
    loadDashboard()
    window.addEventListener('focus', refreshDashboardOnFocus)
})

onBeforeUnmount(() => {
    window.removeEventListener('focus', refreshDashboardOnFocus)
    gsapContext?.revert()
    if (distributionChannel) {
        void supabase.removeChannel(distributionChannel)
    }
})
</script>


<template>
    <ViewSkeliton v-if="isLoading" variant="cards" />
    <main v-else ref="dashboardRoot">
    <div>
        <div data-dashboard-header class="relative z-50 flex items-center justify-between gap-3">
            <div>
                <h1 class="font-inter font-bold text-[#404040] text-lg">My Dashboard</h1>
                <p class="text-sm text-[#808080]">Hello po! Jervin Kamusta!</p>
            </div>
            <div>
                <BeneficiaryTopActions />
            </div>
        </div>
    </div>
    <div class="mt-4 grid grid-cols-2 gap-4 lg:grid-cols-4">
        <div data-dashboard-card
            class="relative flex flex-col items-start gap-3 overflow-hidden rounded-xl border border-gray-100 bg-white p-4 ">
            <span
                class="pointer-events-none absolute -right-5 -top-5 h-20 w-20 rounded-full border-[14px] border-blue-100"></span>
            <div class="relative flex h-11 w-11 shrink-0 items-center justify-center rounded-lg bg-blue-100/70">
                <TriangleAlert size="22" class="text-blue-700" />
            </div>
            <div class="relative flex min-w-0 flex-col">
                <p class="text-xs font-medium text-gray-500 sm:text-sm">My Requests</p>
                <h1 class="text-lg font-bold text-gray-900 sm:text-2xl">{{ isLoading ? '...' : requestCount }}</h1>
            </div>
        </div>

        <div data-dashboard-card
            class="relative flex flex-col items-start gap-3 overflow-hidden rounded-xl border border-gray-100 bg-white p-4 ">
            <span
                class="pointer-events-none absolute -right-5 -top-5 h-20 w-20 rounded-full border-[14px] border-blue-100"></span>
            <div class="relative flex h-11 w-11 shrink-0 items-center justify-center rounded-lg bg-blue-100/70">
                <BookPlus size="22" class="text-blue-700" />
            </div>
            <div class="relative flex min-w-0 flex-col">
                <p class="text-xs font-medium text-gray-500 sm:text-sm">Remaining Budget</p>
                <h1 class="text-lg font-bold text-gray-900 sm:text-2xl">
                    {{ isLoading ? 'Loading...' : formatCurrency(beneficiary?.budget_remaining_amount) }}
                </h1>
            </div>
        </div>

        <div data-dashboard-card
            class="relative flex flex-col items-start gap-3 overflow-hidden rounded-xl border border-gray-100 bg-white p-4 ">
            <span
                class="pointer-events-none absolute -right-5 -top-5 h-20 w-20 rounded-full border-[14px] border-blue-100"></span>
            <div class="relative flex h-11 w-11 shrink-0 items-center justify-center rounded-lg bg-blue-100/70">
                <AlignVerticalSpaceAround size="22" class="text-blue-700" />
            </div>
            <div class="relative flex min-w-0 flex-col">
                <p class="text-xs font-medium text-gray-500 sm:text-sm">Next Eligible Date</p>
                <h1 class="text-lg font-bold text-gray-900 sm:text-2xl">{{ nextDispensingLabel }}</h1>
                <p class="text-xs text-gray-500">{{ formatDispensingDate(beneficiary?.next_dispensing_date) }}</p>
            </div>
        </div>

        <div data-dashboard-card
            class="relative flex flex-col items-start gap-3 overflow-hidden rounded-xl border border-gray-100 bg-white p-4 ">
            <span
                class="pointer-events-none absolute -right-5 -top-5 h-20 w-20 rounded-full border-[14px] border-blue-100"></span>
            <div class="relative flex h-11 w-11 shrink-0 items-center justify-center rounded-lg bg-blue-100/70">
                <TriangleAlert size="22" class="text-blue-700" />
            </div>
            <div class="relative flex min-w-0 flex-col">
                <p class="text-xs font-medium text-gray-500 sm:text-sm">Your Status</p>
                <h1 class="text-lg font-bold text-gray-900 sm:text-2xl">{{ statusLabel }}</h1>
            </div>
        </div>

    </div>


    <p v-if="fetchError" role="alert" class="mt-3 rounded-lg bg-red-50 p-3 text-sm text-red-700">
        {{ fetchError }}
    </p>
    <p v-else-if="!isLoading && !beneficiary" class="mt-3 rounded-lg bg-amber-50 p-3 text-sm text-amber-800">
        Walang beneficiary record na naka-link sa account na ito. Ipa-link ito sa admin para makita ang iyong status at
        history.
    </p>
    <p v-if="requestSuccess" role="status" class="mt-3 rounded-lg bg-green-50 p-3 text-sm text-green-700">
        {{ requestSuccess }}
    </p>

    <!-- Table -->
    <div data-dashboard-section class="mt-6 font-inter text-gray-800 bg-white p-4 rounded-lg">
        <div class="flex items-center gap-3 mb-4">
            <div>
                <h1 class="2xl:text-xl text-md font-bold text-black/80 tracking-tight">Medicine Dispensing History</h1>
                <p class="text-xs text-gray-400 mt-0.5">Records of medicines dispensed to you</p>
            </div>
        </div>

        <!-- Filters & Search Bar Row -->
        <div class="flex justify-between items-stretch md:items-center gap-4 mb-4">

            <!-- Search Input -->
            <div class="flex items-center gap-2 w-full md:w-auto">
                <div class="relative w-full md:w-[800px]">
                    <svg xmlns="http://www.w3.org/2000/svg"
                        class="w-4 h-4 text-gray-400 absolute left-3.5 top-1/2 -translate-y-1/2" fill="none"
                        viewBox="0 0 24 24" stroke="currentColor">
                        <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2"
                            d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z" />
                    </svg>
                    <input v-model="searchQuery" type="search" placeholder="Search medicines..."
                        class="w-full bg-white text-xs text-gray-700 placeholder-gray-400 pl-10 pr-4 py-3 rounded-lg border border-gray-200 focus:outline-none focus:ring-1 focus:ring-blue-500" />

                </div>
            </div>
            <button type="button" @click="openRequestModal" aria-label="Request medicine"
                class="flex shrink-0 items-center justify-center gap-2 rounded-lg bg-blue-700 px-3 py-2 text-sm text-white hover:bg-blue-800">
                <Plus />
                <span class="hidden sm:inline">Request Medicine</span>
            </button>
        </div>

        <!-- Table Container -->
        <!-- MOBILE: cards -->
        <div class="space-y-3 md:hidden">
            <p v-if="isLoading" class="rounded-xl bg-white p-6 text-center text-sm text-gray-500">Loading release
                history...</p>
            <p v-else-if="!filteredHistory.length" class="rounded-xl bg-white p-6 text-center text-sm text-gray-500">
                No release history found.
            </p>
            <div v-for="transaction in filteredHistory" :key="transaction.distribution_transaction_id"
                class="rounded-xl border border-gray-100 bg-white p-4 shadow-sm">
                <div class="flex items-start justify-between gap-3">
                    <div>
                        <p class="text-sm font-semibold text-gray-900">
                            {{ `DIST-${String(transaction.distribution_transaction_id).padStart(4, '0')}` }}
                        </p>
                        <p class="mt-0.5 whitespace-pre-line text-xs leading-4 text-gray-500">{{ formatDistributionDate(transaction.distribution_date)
                        }}</p>
                    </div>
                    <span class="shrink-0 rounded-full bg-blue-50 px-2.5 py-1 text-xs font-semibold text-blue-700">
                        {{ getTransactionQuantity(transaction) }} total
                    </span>
                </div>

                <div class="mt-3 border-t border-gray-100 pt-3">
                    <p v-for="(item, index) in transaction.distribution_items" :key="`${item.medicine_name}-${index}`"
                        class="text-sm font-bold text-gray-900">
                        {{ item.medicine_name }} <span class="text-xs font-normal text-gray-500">
                            — {{ item.quantity }}
                        </span>
                    </p>
                </div>

                <div class="mt-3 grid grid-cols-2 gap-3">
                    <div>
                        <p class="text-[10px] font-semibold uppercase tracking-wider text-gray-400">Amount</p>
                        <p class="mt-0.5 text-sm font-medium text-gray-700">
                            ₱{{ getTransactionValue(transaction).toFixed(2) }}
                        </p>
                    </div>
                    <div>
                        <p class="text-[10px] font-semibold uppercase tracking-wider text-gray-400">Purpose</p>
                        <p class="mt-0.5 text-sm text-gray-700">{{ transaction.purpose || '—' }}</p>
                    </div>
                </div>
            </div>
        </div>

        <!-- TABLET / DESKTOP: table -->
        <div class="hidden overflow-hidden rounded-lg border border-black/5 bg-white md:block">
            <div class="overflow-x-auto">
                <table class="w-full border-collapse text-left">
                    <thead>
                        <tr class="bg-blue-700 text-xs font-semibold uppercase tracking-wider text-white">
                            <th class="whitespace-nowrap px-4 py-3.5">Transaction #</th>
                            <th class="whitespace-nowrap px-4 py-3.5">Date &amp; Time</th>
                            <th class="whitespace-nowrap px-4 py-3.5">Medicines</th>
                            <th class="whitespace-nowrap px-4 py-3.5">Quantity</th>
                            <th class="whitespace-nowrap px-4 py-3.5">Amount</th>
                            <th class="whitespace-nowrap px-4 py-3.5">Purpose</th>
                            <th class="whitespace-nowrap px-4 py-3.5">Status</th>
                        </tr>
                    </thead>
                    <tbody class="divide-y divide-gray-100">
                        <tr v-if="isLoading">
                            <td colspan="7" class="px-4 py-8 text-center text-sm text-gray-500">Loading release
                                history...</td>
                        </tr>
                        <tr v-else-if="fetchError">
                            <td colspan="7" class="px-4 py-8 text-center text-sm text-red-600">{{ fetchError }}</td>
                        </tr>
                        <tr v-else-if="!filteredHistory.length">
                            <td colspan="7" class="px-4 py-8 text-center text-sm text-gray-500">No release history
                                found.</td>
                        </tr>
                        <tr v-for="transaction in filteredHistory" :key="transaction.distribution_transaction_id"
                            class="transition hover:bg-gray-50/50">
                            <td class="whitespace-nowrap px-4 py-4 text-sm font-semibold text-gray-900">
                                {{ `DIST-${String(transaction.distribution_transaction_id).padStart(4, '0')}` }}
                            </td>
                            <td class="whitespace-pre-line px-4 py-4 leading-5">
                                <p class="text-sm text-gray-700">{{
                                    formatDistributionDate(transaction.distribution_date) }}</p>
                            </td>
                            <td class="px-4 py-4">
                                <p v-for="(item, index) in transaction.distribution_items"
                                    :key="`${item.medicine_name}-${index}`" class="text-sm font-bold text-gray-900">
                                    {{ item.medicine_name }}
                                </p>
                            </td>
                            <td class="whitespace-nowrap px-4 py-4 text-sm font-medium text-gray-800">
                                {{ transaction.distribution_items.map((item) => item.quantity).join(', ') }}
                            </td>
                            <td class="whitespace-nowrap px-4 py-4 text-sm font-medium text-gray-800">
                                ₱{{ getTransactionValue(transaction).toFixed(2) }}
                            </td>
                            <td class="px-4 py-4 text-sm text-gray-700">{{ transaction.purpose || '—' }}</td>
                            <td class="px-4 py-4 text-sm text-gray-700">Dispensed</td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </div>
    </div>
    </main>
    <PickupInstructionsModal
        v-if="isInstructionsOpen"
        :request="instructionRequest"
        :queue-index="instructionIndex"
        :queue-length="instructionQueue.length"
        :allow-acknowledge="true"
        @close="closeInstructions"
        @remind-later="remindInstructionsLater"
        @got-it="handleGotIt"
    />
    <Requestbeneficiarymodal :IsOpen="isRequestModalOpen" @close="isRequestModalOpen = false"
        @saved="handleRequestSaved" />
</template>