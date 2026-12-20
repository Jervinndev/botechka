<script setup>
import { ShieldCheck, ChevronsRight, AlignVerticalSpaceAround, TriangleAlert, BookPlus } from '@lucide/vue'
import { computed, ref, onMounted, onBeforeUnmount, nextTick } from 'vue'
import { useRouter } from 'vue-router'
import gsap from 'gsap'
import {
    Chart as ChartJS,
    Title,
    Tooltip,
    Legend,
    BarElement,
    LineElement,
    PointElement,
    CategoryScale,
    LinearScale,
    ArcElement
} from 'chart.js'
import { Bar, Line } from 'vue-chartjs'
import Dashboardskeliton from '../../Skelitonloader/Dashboardskeliton.vue'
import { getMedicines } from '../../services/Fetches'
import { getDistributionTransactions } from '../../services/Distribution'
import { formatDisplayDate, getLocalDateString } from '../../utils/dates.js'
import AdminTopActions from '../../components/admin/AdminTopActions.vue'
import { useDark } from '../../composable/useDark.js'
import { supabase } from '../../supabase/supabase.js'

ChartJS.register(Title, Tooltip, Legend, BarElement, LineElement, PointElement, CategoryScale, LinearScale, ArcElement)

const router = useRouter()
const { isDark } = useDark()
const loading = ref(true)
const dashboardRoot = ref(null)
let gsapContext
const medicines = ref([])
const distributionTransactions = ref([])
const totalDistributionCount = ref(0)
const distributionPeriod = ref('daily')
const distributionPeriods = [
    { id: 'daily', label: 'Daily' },
    { id: 'weekly', label: 'Weekly' },
    { id: 'monthly', label: 'Monthly' }
]
const distributionError = ref('')
const purposeEntries = ref([])
const purposePage = ref(0)
const purposePageSize = 5
const purposePageCount = computed(() => Math.ceil(purposeEntries.value.length / purposePageSize))

const barChartData = ref({
    labels: [],
    datasets: []
})

const chartTextColor = computed(() => isDark.value ? '#94a3b8' : '#666')
const chartGridColor = computed(() => isDark.value ? '#334155' : 'rgba(0, 0, 0, 0.1)')
const chartTooltip = computed(() => isDark.value ? {
    backgroundColor: '#222d3d',
    titleColor: '#e2e8f0',
    bodyColor: '#e2e8f0',
    borderColor: '#334155',
    borderWidth: 1
} : {})

const barChartOptions = computed(() => ({
    responsive: true,
    maintainAspectRatio: false,
    color: chartTextColor.value,
    plugins: {
        legend: { display: false },
        tooltip: chartTooltip.value
    },
    scales: {
        x: {
            ticks: { color: chartTextColor.value },
            grid: { color: chartGridColor.value }
        },
        y: {
            beginAtZero: true,
            max: 200,
            ticks: {
                color: chartTextColor.value,
                precision: 0,
                stepSize: 20,
                callback: (value) => Number(value).toLocaleString()
            },
            grid: { color: chartGridColor.value }
        }
    }
}))

const lineChartData = ref({
    labels: [],
    datasets: []
})

const lineChartOptions = computed(() => ({
    responsive: true,
    maintainAspectRatio: false,
    color: chartTextColor.value,
    plugins: {
        legend: { display: false },
        tooltip: chartTooltip.value
    },
    scales: {
        x: {
            ticks: { color: chartTextColor.value },
            grid: { color: chartGridColor.value }
        },
        y: {
            ticks: { color: chartTextColor.value },
            grid: { color: chartGridColor.value }
        }
    }
}))

async function fetchDashboardData() {
    try {
        distributionError.value = ''
        distributionTransactions.value = await getDistributionTransactions()
        totalDistributionCount.value = distributionTransactions.value.length
        updateDistributionCharts()
    } catch (error) {
        console.error('Error fetching dashboard data:', error)
        distributionTransactions.value = []
        totalDistributionCount.value = 0
        distributionError.value = 'Unable to load dispensing statistics.'
        updateDistributionCharts()
    }
}

function getLocalDateKey(date) {
    const year = date.getFullYear()
    const month = String(date.getMonth() + 1).padStart(2, '0')
    const day = String(date.getDate()).padStart(2, '0')
    return `${year}-${month}-${day}`
}

function updateDistributionCharts() {
    const purposeCounts = new Map()
    for (const transaction of distributionTransactions.value) {
        const purpose = transaction.purpose?.trim() || 'Unspecified'
        const quantity = (transaction.distribution_items || []).reduce(
            (total, item) => total + Math.max(0, Number(item.quantity) || 0),
            0
        )
        purposeCounts.set(purpose, (purposeCounts.get(purpose) || 0) + quantity)
    }

    purposeEntries.value = [...purposeCounts.entries()]
        .sort((first, second) => second[1] - first[1] || first[0].localeCompare(second[0]))
    purposePage.value = Math.min(purposePage.value, Math.max(purposePageCount.value - 1, 0))
    updatePurposeChart()

    const now = new Date()
    const periods = []

    if (distributionPeriod.value === 'monthly') {
        for (let offset = 5; offset >= 0; offset -= 1) {
            const date = new Date(now.getFullYear(), now.getMonth() - offset, 1)
            periods.push({
                key: `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}`,
                label: formatDisplayDate(date)
            })
        }
    } else if (distributionPeriod.value === 'weekly') {
        for (let offset = 5; offset >= 0; offset -= 1) {
            const date = new Date(now.getFullYear(), now.getMonth(), now.getDate())
            const daysSinceMonday = (date.getDay() + 6) % 7
            date.setDate(date.getDate() - daysSinceMonday - offset * 7)
            periods.push({
                key: getLocalDateKey(date),
                label: formatDisplayDate(date)
            })
        }
    } else {
        for (let offset = 6; offset >= 0; offset -= 1) {
            const date = new Date(now.getFullYear(), now.getMonth(), now.getDate() - offset)
            periods.push({
                key: getLocalDateKey(date),
                label: formatDisplayDate(date)
            })
        }
    }

    const periodCounts = new Map(periods.map((period) => [period.key, 0]))
    for (const transaction of distributionTransactions.value) {
        const date = new Date(transaction.distribution_date)
        if (Number.isNaN(date.getTime())) continue

        let periodKey
        if (distributionPeriod.value === 'monthly') {
            periodKey = `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}`
        } else if (distributionPeriod.value === 'weekly') {
            const daysSinceMonday = (date.getDay() + 6) % 7
            date.setDate(date.getDate() - daysSinceMonday)
            periodKey = getLocalDateKey(date)
        } else {
            periodKey = getLocalDateKey(date)
        }

        if (periodCounts.has(periodKey)) {
            periodCounts.set(periodKey, periodCounts.get(periodKey) + 1)
        }
    }

    lineChartData.value = {
        labels: periods.map(({ label }) => label),
        datasets: [{
            label: 'Total Dispensing Records',
            backgroundColor: '#2563eb',
            borderColor: '#2563eb',
            borderWidth: 2,
            tension: 0.3,
            data: periods.map(({ key }) => periodCounts.get(key))
        }]
    }
}

function updatePurposeChart() {
    const start = purposePage.value * purposePageSize
    const pageEntries = purposeEntries.value.slice(start, start + purposePageSize)
    barChartData.value = {
        labels: pageEntries.map(([purpose]) => purpose),
        datasets: [{
            label: 'Medicine units dispensed',
            backgroundColor: '#2563eb',
            borderColor: '#2563eb',
            borderWidth: 1,
            borderRadius: 6,
            data: pageEntries.map(([, count]) => count)
        }]
    }
}

function changePurposePage(direction) {
    purposePage.value = Math.max(0, Math.min(purposePage.value + direction, purposePageCount.value - 1))
    updatePurposeChart()
}

const stockAlerts = ref([])
const expiringItems = ref([])
const totalMedicineStock = ref(0)
const medicineShortageCount = ref(0)
const expiringMedicineCount = ref(0)
let medicinesChannel

function quantityOf(medicine) {
    return Number(medicine.quantity) || 0
}

function isOutOfStock(medicine) {
    return quantityOf(medicine) <= 0
}

function isLowStock(medicine) {
    const quantity = quantityOf(medicine)
    const restockLevel = Number(medicine.restock_level ?? 10)
    return quantity > 0 && quantity <= restockLevel
}

async function fetchAlertsAndExpirations() {
    try {
        const data = await getMedicines()
        medicines.value = data

        totalMedicineStock.value = data.reduce(
            (total, medicine) => total + Math.max(Number(medicine.quantity) || 0, 0),
            0
        )

        const lowStockCount = data.filter(isLowStock).length
        const outOfStockCount = data.filter(isOutOfStock).length
        const shortageMedicines = data
            .filter(medicine => isLowStock(medicine) || isOutOfStock(medicine))
            .sort((first, second) => quantityOf(first) - quantityOf(second))

        medicineShortageCount.value = lowStockCount + outOfStockCount
        stockAlerts.value = shortageMedicines.slice(0, 5).map(medicine => ({
            id: medicine.id,
            name: medicine.medicine_name,
            stock: `${quantityOf(medicine)} ${medicine.unit || 'units'}`,
            daysLeft: 'N/A',
            status: isOutOfStock(medicine) ? 'Out of Stock' : 'Low Stock',
            action: 'Restock',
            actionColor: isOutOfStock(medicine) ? 'text-red-500' : 'text-amber-500'
        }))

        const today = getLocalDateString()
        const endOfWindow = new Date()
        endOfWindow.setDate(endOfWindow.getDate() + 30)
        const lastDate = getLocalDateString(endOfWindow)
        const expiringMedicines = data
            .filter(medicine =>
                medicine.expiration_date &&
                medicine.expiration_date >= today &&
                medicine.expiration_date <= lastDate
            )
            .sort((first, second) => first.expiration_date.localeCompare(second.expiration_date))

        expiringMedicineCount.value = expiringMedicines.length
        expiringItems.value = expiringMedicines
            .slice(0, 5)
            .map(medicine => {
                const daysLeft = Math.ceil(
                    (Date.parse(`${medicine.expiration_date}T00:00:00`) - Date.parse(`${today}T00:00:00`)) /
                    (1000 * 60 * 60 * 24)
                )

                return {
                    id: medicine.id,
                    name: medicine.medicine_name,
                    expiryText: `${formatDisplayDate(medicine.expiration_date)} (${daysLeft} days left)`,
                    units: `${Number(medicine.quantity) || 0} ${medicine.unit || 'units'}`,
                    badgeBg: daysLeft <= 7 ? 'bg-red-100 text-red-600' : 'bg-amber-100 text-amber-600'
                }
            })
    } catch (error) {
        console.error('Error fetching dashboard medicines:', error)
        medicines.value = []
        stockAlerts.value = []
        expiringItems.value = []
        totalMedicineStock.value = 0
        medicineShortageCount.value = 0
        expiringMedicineCount.value = 0
    }
}

onMounted(async () => {
    loading.value = true
    medicinesChannel = supabase
        .channel('dashboard-medicines')
        .on('postgres_changes', { event: '*', schema: 'public', table: 'medicines' }, () => {
            fetchAlertsAndExpirations()
        })
        .subscribe()
    await Promise.all([
        fetchAlertsAndExpirations(),
        fetchDashboardData()
    ])
    loading.value = false
    await nextTick()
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
})

onBeforeUnmount(() => {
    gsapContext?.revert()
    if (medicinesChannel) supabase.removeChannel(medicinesChannel)
})
</script>

<template>
    <Dashboardskeliton v-if="loading" />
    <section v-else ref="dashboardRoot" class="w-full">
        <div data-dashboard-header class="relative z-50 flex justify-between items-center ">
            <div>
                <h1 class="font-inter font-bold text-[#404040] text-lg">Dashboard</h1>
                <p class="text-sm text-[#808080]">Manage your medicine resources</p>
            </div>
            <AdminTopActions />
        </div>
        <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-4 mt-4">
            <div data-dashboard-card class="bg-blue-700 p-4 text-white rounded-xl">
                <div class="flex items-center gap-2">
                    <ShieldCheck size="35" />
                    <p class="text-sm font-medium">Inventory Status</p>
                </div>
                <h1 class="text-2xl font-black mt-2">
                    {{ medicines.length === 0 ? 'No Medicines' : medicineShortageCount > 0 ? 'Needs Restock' : 'Goods'
                    }}
                </h1>
                <div class="flex items-center justify-between gap-2 mt-6">
                    <p class="text-sm">View detailed report</p>
                    <router-link :to="{ name: 'inventory', query: { filter: 'low' } }"
                        class="p-2 bg-white text-blue-700 rounded-full">
                        <ChevronsRight />
                    </router-link>
                </div>
            </div>
            <div data-dashboard-card class="bg-white p-4 text-black rounded-xl">
                <div class="flex items-center gap-2">
                    <div class="p-2 bg-blue-100/70 rounded-lg">
                        <BookPlus size="22" class="text-blue-700" />
                    </div>
                    <p class="text-sm font-medium">Medicines Available</p>
                </div>
                <h1 class="text-2xl font-black text-gray-700 mt-2">{{ totalMedicineStock.toLocaleString() }}</h1>
                <div class="flex items-center justify-between gap-2 mt-6">
                    <p class="text-sm">View detailed report</p>
                    <router-link to="/categories" class="p-2 bg-blue-700 text-white rounded-full">
                        <ChevronsRight />
                    </router-link>
                </div>
            </div>
            <div data-dashboard-card class="bg-white p-4 text-black rounded-xl">
                <div class="flex items-center gap-2">
                    <div class="p-2 bg-blue-100/70 rounded-lg">
                        <AlignVerticalSpaceAround size="22" class="text-blue-700" />
                    </div>
                    <p class="text-sm font-medium">Total Dispensing Records</p>
                </div>
                <h1 class="text-2xl font-black text-gray-700 mt-2">{{ totalDistributionCount.toLocaleString() }}</h1>
                <div class="flex items-center justify-between gap-2 mt-6">
                    <p class="text-sm">View detailed report</p>
                    <router-link to="/distribution" class="p-2 bg-blue-700 text-white rounded-full">
                        <ChevronsRight />
                    </router-link>
                </div>
            </div>
            <div data-dashboard-card class="bg-white p-4 text-black rounded-xl">
                <div class="flex items-center gap-2">
                    <div class="p-2 bg-blue-100/70 rounded-lg">
                        <TriangleAlert size="22" class="text-blue-700" />
                    </div>
                    <p class="text-sm font-medium">Medicine Shortage</p>
                </div>
                <h1 class="text-2xl font-black text-gray-700 mt-2">{{ medicineShortageCount }}</h1>
                <div class="flex items-center justify-between gap-2 mt-6">
                    <p class="text-sm">View detailed report</p>
                    <router-link :to="{ name: 'inventory', query: { filter: 'out' } }"
                        class="p-2 bg-blue-700 text-white rounded-full">
                        <ChevronsRight />
                    </router-link>
                </div>
            </div>
        </div>

        <!-- CHARTS BABY -->
        <div data-dashboard-section class="font-poppins mt-4">
            <div class="grid grid-cols-1 lg:grid-cols-2 gap-4">
                <!-- Total Distribution (Line Chart) -->

                <!-- Most Purpose of Dispensing (Bar Chart) -->
                <div class="bg-white p-6 rounded-2xl border border-gray-100 flex flex-col justify-between">
                    <div class="flex items-center justify-between gap-3 mb-4">
                        <h2 class="text-base font-bold font-inter text-gray-800 tracking-wider">
                            Most purpose of dispensing
                        </h2>
                        <div v-if="purposeEntries.length > purposePageSize" class="flex items-center gap-2 shrink-0">
                            
                            <button type="button" aria-label="Previous purposes"
                                :disabled="purposePage === 0" @click="changePurposePage(-1)"
                                class="rounded-md border border-gray-200 px-2 py-1 text-xs text-gray-600 transition hover:bg-gray-100 disabled:cursor-not-allowed disabled:opacity-40">
                                Previous
                            </button>
                            <button type="button" aria-label="Next purposes"
                                :disabled="purposePage >= purposePageCount - 1" @click="changePurposePage(1)"
                                class="rounded-md border border-gray-200 px-2 py-1 text-xs text-gray-600 transition hover:bg-gray-100 disabled:cursor-not-allowed disabled:opacity-40">
                                Next
                            </button>
                        </div>
                    </div>
                    <div class="h-64 relative flex items-center justify-center">
                        <p v-if="distributionError" class="text-sm text-red-600">{{ distributionError }}</p>
                        <p v-else-if="barChartData.labels.length === 0" class="text-sm text-gray-500">
                            No dispensing purposes recorded yet.
                        </p>
                        <Bar v-else :data="barChartData" :options="barChartOptions" />
                    </div>
                </div>

                <div class="bg-white p-6 rounded-2xl border border-gray-100 flex flex-col justify-between">
                    <div class="mb-4 flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
                        <h2 class="text-base font-inter font-bold text-gray-800">Total Dispensing Records</h2>
                        <div class="flex w-full gap-1 rounded-lg bg-gray-100 p-1 sm:w-auto" role="tablist"
                            aria-label="Dispensing record period">
                            <button v-for="period in distributionPeriods" :key="period.id" type="button" role="tab"
                                :aria-selected="distributionPeriod === period.id"
                                aria-controls="dispensing-record-chart"
                                @click="distributionPeriod = period.id; updateDistributionCharts()"
                                :class="distributionPeriod === period.id
                                    ? 'bg-blue-700 text-white shadow-sm'
                                    : 'text-gray-600 hover:bg-gray-200 hover:text-gray-800'"
                                class="flex-1 rounded-md px-3 py-1.5 text-xs font-medium transition sm:flex-none">
                                {{ period.label }}
                            </button>
                        </div>
                    </div>
                    <div id="dispensing-record-chart" role="tabpanel" class="h-64 relative flex items-center justify-center">
                        <p v-if="distributionError" class="text-sm text-red-600">{{ distributionError }}</p>
                        <Line v-else :data="lineChartData" :options="lineChartOptions" />
                    </div>
                </div>
            </div>
        </div>

        <!-- TABLE -->
        <div data-dashboard-section class="mt-4 font-poppins">

            <div class="grid grid-cols-1 lg:grid-cols-2 gap-4">
                <div class="bg-white p-6 rounded-2xl border border-gray-100 flex flex-col justify-between">
                    <div>
                        <div class="flex justify-between items-center mb-6">
                            <div class="flex items-center gap-2.5">
                                <div class="p-2 bg-blue-50 text-blue-600 rounded-lg">
                                    <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                                        <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2"
                                            d="M13 7h8m0 0v8m0-8l-8 8-4-4-6 6" />
                                    </svg>
                                </div>
                                <h2 class="font-bold font-inter text-gray-800 text-base">Stock Alert</h2>
                            </div>
                        </div>
                        <div class="overflow-x-auto">
                            <table class="w-full text-left text-sm">
                                <thead>
                                    <tr class="text-gray-800 font-medium border-b border-gray-100">
                                        <th class="pb-3 font-medium">Medicine name</th>
                                        <th class="pb-3 font-medium">Current Stock</th>
                                        <th class="pb-3 font-medium">Days Left</th>
                                        <th class="pb-3 font-medium">Status</th>
                                        <th class="pb-3 font-medium text-right">Action</th>
                                    </tr>
                                </thead>
                                <tbody class="divide-y divide-gray-50">
                                    <tr v-for="item in stockAlerts" :key="item.id" class="text-gray-700">
                                        <td class="py-3.5 font-medium text-gray-800">{{ item.name }}</td>
                                        <td class="py-3.5 text-gray-500">{{ item.stock }}</td>
                                        <td class="py-3.5 text-gray-500">{{ item.daysLeft }}</td>
                                        <td class="py-3.5 text-gray-500">{{ item.status }}</td>
                                        <td class="py-3.5 text-right" :class="item.actionColor">
                                            {{ item.action }}
                                        </td>
                                    </tr>
                                    <tr v-if="stockAlerts.length === 0">
                                        <td colspan="5" class="py-4 text-center text-gray-500">
                                            No low-stock medicines.
                                        </td>
                                    </tr>
                                </tbody>
                            </table>
                        </div>
                    </div>
                </div>
                <div class="bg-white p-6 rounded-2xl border border-gray-100 flex flex-col justify-between">
                    <div>
                        <div class="flex items-center gap-2.5 mb-1">
                            <div class="p-2 bg-blue-50 text-blue-600 rounded-lg">
                                <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                                    <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2"
                                        d="M8 7V3m8 4V3m-9 8h10M5 21h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z" />
                                </svg>
                            </div>
                            <div>
                                <h2 class="font-bold font-inter text-gray-800 text-base">Upcoming Expiration</h2>
                                <p class="text-xs text-gray-400">
                                    {{ expiringMedicineCount }} medicines expiring within 30 days
                                </p>
                            </div>
                        </div>
                        <div class="space-y-4 mb-6">
                            <div v-for="exp in expiringItems" :key="exp.id"
                                class="flex items-center justify-between py-2 border-b border-gray-50 last:border-none">
                                <div>
                                    <h4 class="font-semibold text-gray-800 text-sm">{{ exp.name }}</h4>
                                    <p class="text-xs text-amber-600 mt-0.5">{{ exp.expiryText }}</p>
                                </div>
                                <span :class="['px-3 py-1 rounded-lg text-xs font-semibold', exp.badgeBg]">
                                    {{ exp.units }}
                                </span>
                            </div>
                            <p v-if="expiringItems.length === 0" class="py-3 text-center text-sm text-gray-500">
                                No medicines expiring within 30 days.
                            </p>
                        </div>
                    </div>
                    <button type="button" @click="router.push({ name: 'inventory', query: { filter: 'expiring' } })"
                        class="w-full bg-blue-700 hover:bg-blue-800 text-white font-semibold py-2.5 rounded-xl transition text-sm shadow-sm">
                        View Expiring Items
                    </button>
                </div>

            </div>

        </div>
    </section>
</template>