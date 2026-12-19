    <script setup>
    import { BookPlus, ShieldPlus, ChevronsRight, TriangleAlert, Plus } from '@lucide/vue'
    import { computed, onMounted, onBeforeUnmount, onUnmounted, nextTick, ref } from 'vue'
    import gsap from 'gsap'
    import BeneficiaryTopActions from '../../components/beneficiary/BeneficiaryTopActions.vue'
    import Requestbeneficiarymodal from '../../components/modals/Requestbeneficiarymodal.vue'
    import { getMyBeneficiaryDashboardData } from '../../services/BeneficiaryDashboard.js'
    import { getMyMedicineRequests } from '../../services/MedicineRequests.js'
    import { getBeneficiaryDispensingEligibility } from '../../services/Beneficiaries.js'
    import { getMyProfile } from '../../services/Authservices.js'
    import ViewSkeliton from '../../Skelitonloader/ViewSkeliton.vue'
    import { formatDisplayDate, formatDisplayDateTime } from '../../utils/dates.js'
    import { supabase } from '../../supabase/supabase.js'
    import PickupInstructionsModal from '../../components/beneficiary/PickupInstructionsModal.vue'
    import { useApprovedInstructions } from '../../composable/useApprovedInstructions.js'

    const requests = ref([])
    const beneficiary = ref(null)
    const history = ref([])
    const isLoading = ref(true)
    const isNameLoading = ref(true)
    const profileName = ref('')
    const isStatusLoading = ref(true)
    const statusError = ref('')
    const dispensingEligibility = ref(null)
    const greeting = ref('')
    const fetchError = ref('')
    const requestSuccess = ref('')
    const requestNotice = ref({ message: '', date: '' })
    const isRequestModalOpen = ref(false)
    const searchQuery = ref('')
    const dashboardRoot = ref(null)
    let gsapContext
    let distributionChannel = null
    let subscribedBeneficiaryId = null
    let greetingInterval = null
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
    const beneficiaryName = computed(() => {
        if (isNameLoading.value) return '...'
        const firstName = String(profileName.value || '').trim()
        if (!firstName) return 'User'
        return firstName.toLowerCase().replace(/\b\w/g, (letter) => letter.toUpperCase())
    })
    const statusLabel = computed(() => {
        if (isStatusLoading.value) return '...'
        if (statusError.value || !dispensingEligibility.value) return ''
        return dispensingEligibility.value.is_eligible ? 'Eligible' : 'Not Eligible'
    })
    const statusColorClass = computed(() => {
        if (statusError.value || isStatusLoading.value || !dispensingEligibility.value) {
            return 'text-gray-900'
        }
        return dispensingEligibility.value.is_eligible ? 'text-green-700' : 'text-red-700'
    })
    const nextDispensingDate = computed(() => {
        if (!dispensingEligibility.value || dispensingEligibility.value.is_eligible) return ''
        const date = dispensingEligibility.value.next_dispensing_date
            || beneficiary.value?.next_dispensing_date
        return formatDisplayDate(date, '')
    })



    function updateGreeting() {
        const hour = Number(new Intl.DateTimeFormat('en-US', {
            timeZone: 'Asia/Manila',
            hour: '2-digit',
            hourCycle: 'h23'
        }).format(new Date()))

        if (hour >= 5 && hour < 12) greeting.value = 'Good Morning'
        else if (hour >= 12 && hour < 18) greeting.value = 'Good Afternoon'
        else greeting.value = 'Good Evening'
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
            const [myRequests, dashboardData, profileResult] = await Promise.all([
                getMyMedicineRequests(),
                getMyBeneficiaryDashboardData(),
                getMyProfile()
            ])
            requests.value = myRequests || []
            beneficiary.value = dashboardData.beneficiary
            history.value = dashboardData.history
            profileName.value = profileResult?.success
                ? profileResult.data?.fname || ''
                : ''
            isNameLoading.value = false
            subscribeToDispensingUpdates(dashboardData.beneficiary?.beneficiary_id)
            if (dashboardData.beneficiary?.beneficiary_id) {
                await loadDispensingEligibility(dashboardData.beneficiary.beneficiary_id)
            } else {
                isStatusLoading.value = false
                statusError.value = ''
                dispensingEligibility.value = null
            }
        } catch (error) {
            console.error('Error fetching beneficiary dashboard data:', error)
            fetchError.value = error.message || 'Unable to load your dashboard data.'
            requests.value = []
            beneficiary.value = null
            history.value = []
            profileName.value = ''
            isNameLoading.value = false
            isStatusLoading.value = false
            statusError.value = 'Unable to load status'
            dispensingEligibility.value = null
        } finally {
            isLoading.value = false
            await nextTick()
            animateDashboard()
        }
    }

    async function loadDispensingEligibility(beneficiaryId) {
        isStatusLoading.value = true
        statusError.value = ''
        dispensingEligibility.value = null

        try {
            const eligibility = await getBeneficiaryDispensingEligibility(beneficiaryId)
            if (!eligibility) throw new Error('No dispensing eligibility result returned.')
            dispensingEligibility.value = eligibility
        } catch (error) {
            console.error('Unable to load beneficiary dispensing eligibility:', error)
            statusError.value = 'Unable to load status'
        } finally {
            isStatusLoading.value = false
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
        requestSuccess.value = ''
        requestNotice.value = { message: '', date: '' }

        const beneficiaryId = beneficiary.value?.beneficiary_id
        if (!beneficiaryId) {
            requestNotice.value = { message: 'Unable to check eligibility.', date: '' }
            return
        }

        try {
            const eligibility = await getBeneficiaryDispensingEligibility(beneficiaryId)
            if (eligibility?.is_eligible) {
                isRequestModalOpen.value = true
                return
            }
            requestNotice.value = getEligibilityNotice(
                eligibility,
                beneficiary.value?.next_dispensing_date
            )
        } catch (error) {
            console.error('Unable to check beneficiary eligibility:', error)
            requestNotice.value = { message: 'Unable to check eligibility.', date: '' }
        }
    }

    onMounted(() => {
        loadDashboard()
        updateGreeting()
        greetingInterval = setInterval(updateGreeting, 60000)
        window.addEventListener('focus', refreshDashboardOnFocus)
    })

    onUnmounted(() => {
        if (greetingInterval) clearInterval(greetingInterval)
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
                    class="relative flex h-full flex-col overflow-hidden rounded-xl bg-blue-700 p-4 text-white">
                    <div class="flex items-start gap-3">
                        <ShieldPlus size="30" class="shrink-0 text-white" />
                        <p class="text-sm font-medium text-white">{{ greeting }}</p>
                    </div>
                    <h1 class="mt-4 truncate text-xl font-bold text-white sm:text-2xl">{{ beneficiaryName }}</h1>
                    <router-link :to="{ name: 'user-profile' }" aria-label="View My Profile"
                        class="mt-auto flex items-end justify-between gap-3 pt-4">
                        <span class="text-xs font-medium text-white">View Details</span>
                        <span class="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-white text-blue-700">
                            <ChevronsRight size="20" />
                        </span>
                    </router-link>
                </div>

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
                        <TriangleAlert size="22" class="text-blue-700" />
                    </div>
                    <div class="relative flex min-w-0 flex-col">
                        <p class="text-xs font-medium text-gray-500 sm:text-sm">Your Status</p>
                        <p v-if="statusError" class="text-xs text-red-600">{{ statusError }}</p>
                        <h1 v-else class="text-lg font-bold sm:text-2xl" :class="statusColorClass">{{ statusLabel }}</h1>
                        <p v-if="nextDispensingDate" class="text-xs text-gray-500">
                            Next Dispensing Date:
                            <span class="font-semibold">{{ nextDispensingDate }}</span>
                        </p>
                    </div>
                </div>

            </div>


            <p v-if="fetchError" role="alert" class="mt-3 rounded-lg bg-red-50 p-3 text-sm text-red-700">
                {{ fetchError }}
            </p>
            <p v-else-if="!isLoading && !beneficiary" class="mt-3 rounded-lg bg-amber-50 p-3 text-sm text-amber-800">
                Walang beneficiary record na naka-link sa account na ito. Ipa-link ito sa admin para makita ang iyong status
                at
                history.
            </p>
            <p v-if="requestSuccess" role="status" class="mt-3 rounded-lg bg-green-50 p-3 text-sm text-green-700">
                {{ requestSuccess }}
            </p>

            <!-- Table -->
            <div data-dashboard-section class="mt-6 font-inter text-gray-800 bg-white p-4 rounded-lg">
                <div class="flex items-center gap-3 mb-4">
                    <div>
                        <h1 class="2xl:text-xl text-md font-bold text-black/80 tracking-tight">Medicine Dispensing History
                        </h1>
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

                <p v-if="requestNotice.message" role="alert"
                    class="mt-3 rounded-lg bg-red-50 p-3 text-sm text-red-700">
                    {{ requestNotice.message }}
                    <strong v-if="requestNotice.date" class="font-bold">{{ requestNotice.date }}</strong>
                </p>

                <!-- Table Container -->
                <!-- MOBILE: cards -->
                <div class="space-y-3 md:hidden">
                    <p v-if="isLoading" class="rounded-xl bg-white p-6 text-center text-sm text-gray-500">Loading release
                        history...</p>
                    <p v-else-if="!filteredHistory.length"
                        class="rounded-xl bg-white p-6 text-center text-sm text-gray-500">
                        No release history found.
                    </p>
                    <div v-for="transaction in filteredHistory" :key="transaction.distribution_transaction_id"
                        class="rounded-xl border border-gray-100 bg-white p-4 shadow-sm">
                        <div class="flex items-start justify-between gap-3">
                            <div>
                                <p class="text-sm font-semibold text-gray-900">
                                    {{ `DIST-${String(transaction.distribution_transaction_id).padStart(4, '0')}` }}
                                </p>
                                <p class="mt-0.5 whitespace-pre-line text-xs leading-4 text-gray-500">{{
                                    formatDistributionDate(transaction.distribution_date)
                                    }}</p>
                            </div>
                            <span class="shrink-0 rounded-full bg-blue-50 px-2.5 py-1 text-xs font-semibold text-blue-700">
                                {{ getTransactionQuantity(transaction) }} total
                            </span>
                        </div>

                        <div class="mt-3 border-t border-gray-100 pt-3">
                            <p v-for="(item, index) in transaction.distribution_items"
                                :key="`${item.medicine_name}-${index}`" class="text-sm font-bold text-gray-900">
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
                                        {{transaction.distribution_items.map((item) => item.quantity).join(', ')}}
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
        <PickupInstructionsModal v-if="isInstructionsOpen" :request="instructionRequest" :queue-index="instructionIndex"
            :queue-length="instructionQueue.length" :allow-acknowledge="true" @close="closeInstructions"
            @remind-later="remindInstructionsLater" @got-it="handleGotIt" />
        <Requestbeneficiarymodal :IsOpen="isRequestModalOpen" @close="isRequestModalOpen = false"
            @saved="handleRequestSaved" />
    </template>