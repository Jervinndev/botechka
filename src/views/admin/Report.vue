<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { ChartColumn, Printer, Download, Search } from '@lucide/vue'
import { supabase } from '../../supabase/supabase'
import AdminTopActions from '../../components/admin/AdminTopActions.vue'
import ViewSkeliton from '../../Skelitonloader/ViewSkeliton.vue'
import { addDaysToDate, formatDisplayDate, formatDisplayDateTime, getLocalDateString } from '../../utils/dates.js'
import AdminFullPageSkeleton from '../../Skelitonloader/AdminFullPageSkeleton.vue'
import { usePageEntrance } from '../../composable/usePageEntrance.js'

const reportTypes = ['Category', 'Inventory', 'Dispensing', 'Beneficiary', 'Supplier', 'Audit Trail', 'Return']
const inventoryStatusFilters = ['All', 'In Stock', 'Low Stock', 'Out of Stock', 'Expiring Soon', 'Expired', 'Disposed']
const selectedReport = ref('Category')
const inventoryStatusFilter = ref('All')
const currentDate = ref(getLocalDateString())
const searchQuery = ref('')
const startDate = ref('')
const endDate = ref('')
const reportData = ref({
    medicines: [],
    medicineBatches: [],
    transactions: [],
    beneficiaries: [],
    requests: [],
    auditLogs: []
})
const isLoading = ref(false)
const { pageRoot } = usePageEntrance(isLoading)
const errorMessage = ref('')
let currentDateTimer

function printReport() {
    window.print()
}

async function fetchReportData() {
    isLoading.value = true
    errorMessage.value = ''
    try {
        const [medicinesResult, batchesResult, transactionsResult, beneficiariesResult, requestsResult, auditResult] = await Promise.all([
            supabase.from('medicines').select('*').is('archived_at', null).order('created_at', { ascending: false }),
            supabase.from('medicine_batches')
                .select('id, medicine_id, batch_number, quantity, expiration_date, status, created_at')
                .order('expiration_date', { ascending: true }),
            supabase.from('distribution_transactions').select(`
                distribution_transaction_id, distribution_date, purpose, returned_at, voided_at,
                beneficiaries(first_name, middle_name, last_name, suffix),
                distribution_items(
                    quantity, unit_price, medicine_name, unit,
                    medicine:medicines(category),
                    distribution_returns(return_id, quantity, medicine_condition, beneficiary_credit, created_at, verified_by)
                )
            `).order('distribution_date', { ascending: false }),
            supabase.from('beneficiaries').select('*').is('archived_at', null).order('created_at', { ascending: false }),
            supabase.from('medicine_requests').select('request_id, status, created_at, beneficiary_name, medicine_name, quantity')
                .order('created_at', { ascending: false }),
            supabase.from('audit_logs')
                .select('audit_log_id, user_name, user_email, user_role, action, entity_type, entity_id, details, created_at')
                .order('created_at', { ascending: false })
                .limit(500)
        ])
        const failed = [medicinesResult, batchesResult, transactionsResult, beneficiariesResult, requestsResult, auditResult]
            .find((result) => result.error)
        if (failed?.error) throw failed.error

        reportData.value = {
            medicines: medicinesResult.data || [],
            medicineBatches: batchesResult.data || [],
            transactions: transactionsResult.data || [],
            beneficiaries: beneficiariesResult.data || [],
            requests: requestsResult.data || [],
            auditLogs: auditResult.data || []
        }
    } catch (error) {
        console.error('Unable to load report data:', error)
        errorMessage.value = error.message || 'Unable to load report data.'
    } finally {
        isLoading.value = false
    }
}

function inDateRange(dateValue) {
    if (!startDate.value && !endDate.value) return true
    const date = new Date(dateValue)
    if (Number.isNaN(date.getTime())) return false
    if (startDate.value && date < new Date(`${startDate.value}T00:00:00`)) return false
    if (endDate.value && date > new Date(`${endDate.value}T23:59:59.999`)) return false
    return true
}

const inventoryRecords = computed(() => {
    const batchesByMedicine = new Map()
    for (const batch of reportData.value.medicineBatches) {
        const medicineBatches = batchesByMedicine.get(batch.medicine_id) || []
        medicineBatches.push(batch)
        batchesByMedicine.set(batch.medicine_id, medicineBatches)
    }

    return reportData.value.medicines.map((medicine) => {
        const batches = batchesByMedicine.get(medicine.id) || []
        const quantity = Math.max(0, Number(medicine.quantity) || 0)
        const activeBatches = batches.filter((batch) =>
            !['disposed', 'archived'].includes(String(batch.status || '').toLowerCase())
        )
        const hasExpiredBatch = quantity > 0 && activeBatches.some((batch) =>
            Number(batch.quantity) > 0 &&
            /^\d{4}-\d{2}-\d{2}$/.test(String(batch.expiration_date || '')) &&
            batch.expiration_date < currentDate.value
        )
        const expiringCutoff = addDaysToDate(currentDate.value, 30)
        const hasExpiringBatch = quantity > 0 && activeBatches.some((batch) =>
            Number(batch.quantity) > 0 &&
            /^\d{4}-\d{2}-\d{2}$/.test(String(batch.expiration_date || '')) &&
            batch.expiration_date >= currentDate.value &&
            batch.expiration_date <= expiringCutoff
        )
        const hasDisposedBatch = batches.some((batch) =>
    String(batch.status || '').trim().toLowerCase() === 'disposed'
)

const hasRemainingActiveStock = activeBatches.some((batch) =>
    Number(batch.quantity) > 0
)

const disposedOnly = hasDisposedBatch && !hasRemainingActiveStock

        const restockLevel = Math.max(0, Number(medicine.restock_level) || 0)
        const status = disposedOnly ? 'Disposed'
            : quantity <= 0 ? 'Out of Stock'
                : hasExpiredBatch ? 'Expired'
                    : hasExpiringBatch ? 'Expiring Soon'
                        : quantity <= restockLevel ? 'Low Stock' : 'In Stock'
        const datedBatches = batches
            .filter((batch) => Number(batch.quantity) > 0 || String(batch.status || '').toLowerCase() === 'disposed')
            .filter((batch) => /^\d{4}-\d{2}-\d{2}$/.test(String(batch.expiration_date || '')))
            .sort((first, second) => first.expiration_date.localeCompare(second.expiration_date))

        return {
            id: medicine.id,
            medicineId: medicine.medicine_id,
            name: medicine.medicine_name,
            category: medicine.category,
            stock: quantity,
            unit: medicine.unit,
            expiry: datedBatches[0]?.expiration_date || null,
            batches: [...new Set(datedBatches.map((batch) => batch.batch_number).filter(Boolean))].join(', '),
            status,
            created_at: medicine.created_at
        }
    })
})

const inventoryStatusCounts = computed(() => {
    const rows = inventoryRecords.value.filter((medicine) => inDateRange(medicine.created_at))
    return Object.fromEntries(inventoryStatusFilters.map((status) => [
        status,
        status === 'All' ? rows.length : rows.filter((medicine) => medicine.status === status).length
    ]))
})

function getTransactionGrossValue(transaction) {
    return (transaction.distribution_items || []).reduce(
        (total, item) => total + Number(item.unit_price || 0) * Number(item.quantity || 0), 0
    )
}

function getReturnValue(item, returnRecord) {
    return Number(returnRecord.beneficiary_credit
        ?? Number(item.unit_price || 0) * Number(returnRecord.quantity || 0))
}

function formatCurrency(value) {
    return `₱${Number(value || 0).toFixed(2)}`
}

const reportRows = computed(() => {
    const medicines = reportData.value.medicines
    let rows = []

    if (selectedReport.value === 'Category') {
        const grouped = new Map()
        for (const medicine of inventoryRecords.value.filter((item) => inDateRange(item.created_at))) {
            const category = medicine.category || 'Uncategorized'
            const row = grouped.get(category) || {
                id: category,
                category,
                medicineCount: 0,
                stock: 0,
                lowStock: 0,
                outOfStock: 0,
                expiringSoon: 0,
                expired: 0,
                disposed: 0
            }
            const stock = medicine.stock
            row.medicineCount += 1
            row.stock += stock
            if (medicine.status === 'Low Stock') row.lowStock += 1
            if (medicine.status === 'Out of Stock') row.outOfStock += 1
            if (medicine.status === 'Expiring Soon') row.expiringSoon += 1
            if (medicine.status === 'Expired') row.expired += 1
            if (medicine.status === 'Disposed') row.disposed += 1
            grouped.set(category, row)
        }
        rows = [...grouped.values()].map((row) => ({
            ...row,
            status: row.outOfStock || row.lowStock ? 'Low' : 'Healthy'
        }))
    } else if (selectedReport.value === 'Inventory') {
        rows = inventoryRecords.value.filter((medicine) =>
            inDateRange(medicine.created_at) &&
            (inventoryStatusFilter.value === 'All' || medicine.status === inventoryStatusFilter.value)
        )
    } else if (selectedReport.value === 'Dispensing') {
        rows = reportData.value.transactions
            .filter((transaction) => inDateRange(transaction.distribution_date))
            .map((transaction) => ({
                id: `DIST-${String(transaction.distribution_transaction_id).padStart(4, '0')}`,
                date: transaction.distribution_date,
                beneficiary: [
                    transaction.beneficiaries?.first_name,
                    transaction.beneficiaries?.middle_name,
                    transaction.beneficiaries?.last_name,
                    transaction.beneficiaries?.suffix
                ].filter(Boolean).join(' '),
                items: transaction.distribution_items?.map((item) => `${item.medicine_name} (${item.quantity} ${item.unit || 'units'})`).join(', '),
                quantity: transaction.distribution_items?.reduce((total, item) => total + Number(item.quantity || 0), 0) || 0,
                grossValue: formatCurrency(getTransactionGrossValue(transaction)),
                returnedQuantity: (transaction.distribution_items || []).reduce(
                    (total, item) => total + (item.distribution_returns || [])
                        .reduce((itemTotal, record) => itemTotal + Number(record.quantity || 0), 0), 0
                ),
                returnedValue: formatCurrency((transaction.distribution_items || []).reduce(
                    (total, item) => total + (item.distribution_returns || [])
                        .reduce((itemTotal, record) => itemTotal + getReturnValue(item, record), 0), 0
                )),
                netValue: formatCurrency(getTransactionGrossValue(transaction)
                    - (transaction.distribution_items || []).reduce(
                        (total, item) => total + (item.distribution_returns || [])
                            .reduce((itemTotal, record) => itemTotal + getReturnValue(item, record), 0), 0
                    )),
                purpose: transaction.purpose,
                status: transaction.voided_at ? 'Voided'
                    : transaction.returned_at ? 'Returned'
                        : transaction.distribution_items?.some((item) => item.distribution_returns?.length)
                            ? 'Partially returned' : 'Dispensed'
            }))
    } else if (selectedReport.value === 'Return') {
        rows = reportData.value.transactions.flatMap((transaction) =>
            (transaction.distribution_items || []).flatMap((item) =>
                (item.distribution_returns || [])
                    .filter((returnRecord) => inDateRange(returnRecord.created_at))
                    .map((returnRecord) => {
                        const returnedValue = getReturnValue(item, returnRecord)
                        const grossValue = getTransactionGrossValue(transaction)
                        const beneficiary = [
                            transaction.beneficiaries?.first_name,
                            transaction.beneficiaries?.middle_name,
                            transaction.beneficiaries?.last_name,
                            transaction.beneficiaries?.suffix
                        ].filter(Boolean).join(' ')
                        return {
                            id: `RET-${returnRecord.return_id}`,
                            transactionId: transaction.distribution_transaction_id,
                            date: returnRecord.created_at,
                            beneficiary,
                            medicine: item.medicine_name,
                            category: item.medicine?.category || 'Uncategorized',
                            quantity: Number(returnRecord.quantity || 0),
                            condition: returnRecord.medicine_condition || '—',
                            processedBy: returnRecord.verified_by || '—',
                            status: transaction.voided_at ? 'Voided'
                                : transaction.returned_at ? 'Returned' : 'Partially returned'
                        }
                    })
            )
        )
    } else if (selectedReport.value === 'Beneficiary') {
        rows = reportData.value.beneficiaries.filter((beneficiary) => inDateRange(beneficiary.registration_date || beneficiary.created_at))
            .map((beneficiary) => ({
                id: beneficiary.beneficiary_code,
                name: [beneficiary.first_name, beneficiary.middle_name, beneficiary.last_name, beneficiary.suffix].filter(Boolean).join(' '),
                type: beneficiary.beneficiary_type,
                barangay: beneficiary.barangay,
                eligibility: beneficiary.eligibility,
                status: beneficiary.status,
                registered: beneficiary.registration_date
            }))
    } else if (selectedReport.value === 'Supplier') {
        const grouped = new Map()
        for (const medicine of medicines) {
            const supplier = medicine.supplier || 'Unspecified'
            const row = grouped.get(supplier) || { id: supplier, supplier, medicineCount: 0, stock: 0 }
            row.medicineCount += 1
            row.stock += Number(medicine.quantity) || 0
            grouped.set(supplier, row)
        }
        rows = [...grouped.values()]
    } else if (selectedReport.value === 'Audit Trail') {
        rows = reportData.value.auditLogs.filter((activity) => inDateRange(activity.created_at)).map((activity) => ({
            id: activity.audit_log_id,
            date: activity.created_at,
            activity: activity.action,
            user: `${activity.user_name}${activity.user_email ? ` (${activity.user_email})` : ''}`,
            details: [activity.entity_type, activity.details?.name, activity.entity_id]
                .filter(Boolean).join(' · ')
        }))
    }

    const query = searchQuery.value.trim().toLowerCase()
    return rows.filter((row) => !query || reportColumns.value
        .map(([key]) => row[key])
        .some((value) => String(value ?? '').toLowerCase().includes(query)))
})
const returnSummary = computed(() => {
    if (selectedReport.value !== 'Return') return null

    const transactions = new Map()
    let returnedQuantity = 0
    let returnedValue = 0
    for (const row of reportRows.value) {
        transactions.set(row.transactionId, row._grossValue)
        returnedQuantity += row.quantity
        returnedValue += row._returnedValue
    }

    const grossValue = [...transactions.values()].reduce((total, value) => total + value, 0)
    return {
        returnedItems: reportRows.value.length,
        returnedQuantity,
        returnedValue,
        grossValue,
        netValue: grossValue - returnedValue
    }
})
const reportColumns = computed(() => {
    const columns = {
        Category: [['id', 'ID'], ['category', 'Category Name'], ['medicineCount', 'No. of Medicines'], ['stock', 'Total Stock'], ['lowStock', 'Low Stock'], ['outOfStock', 'Out of Stock'], ['expiringSoon', 'Expiring Soon'], ['expired', 'Expired'], ['disposed', 'Disposed'], ['status', 'Status']],
        Inventory: [['medicineId', 'Medicine ID'], ['name', 'Medicine'], ['category', 'Category'], ['batches', 'Batch(es)'], ['stock', 'Stock'], ['unit', 'Unit'], ['expiry', 'Expiration'], ['status', 'Status']],
        Dispensing: [['id', 'Transaction'], ['date', 'Date & Time'], ['beneficiary', 'Beneficiary'], ['items', 'Medicines'], ['quantity', 'Quantity'], ['purpose', 'Purpose'], ['status', 'Status']],
        Beneficiary: [['id', 'Beneficiary ID'], ['name', 'Name'], ['type', 'Type'], ['barangay', 'Barangay'], ['eligibility', 'Eligibility'], ['status', 'Status'], ['registered', 'Registered']],
        Supplier: [['supplier', 'Supplier'], ['medicineCount', 'No. of Medicines'], ['stock', 'Total Stock']],
        'Audit Trail': [['id', 'Reference'], ['date', 'Date & Time'], ['activity', 'Activity'], ['user', 'User account'], ['details', 'Details']],
        Return: [ ['id', 'Return #'], ['transactionId', 'Transaction #'], ['date', 'Return Date & Time'], ['beneficiary', 'Beneficiary'], ['medicine', 'Medicine'], ['category', 'Category'], ['quantity', 'Returned Quantity'], ['condition', 'Condition'], ['processedBy', 'Processed By'], ['status', 'Status'] ]    }
    return columns[selectedReport.value]
})

function formatValue(value) {
    if (value === null || value === undefined || value === '') return '—'
    if (typeof value === 'string' && /^\d{4}-\d{2}-\d{2}T/.test(value)) {
        return formatDisplayDateTime(value, value)
    }
    if (typeof value === 'string' && /^\d{4}-\d{2}-\d{2}(?:$|T)/.test(value)) {
        return formatDisplayDate(value, value)
    }
    return value
}

function exportCsv() {
    const header = reportColumns.value.map(([, label]) => label)
    const rows = reportRows.value.map((row) => reportColumns.value.map(([key]) =>
        row[key] === null || row[key] === undefined || row[key] === '' ? '' : formatValue(row[key])))
    const escapeCell = (value) => `"${String(value).replaceAll('"', '""')}"`
    const csv = [header, ...rows].map((row) => row.map(escapeCell).join(',')).join('\r\n')
    const url = URL.createObjectURL(new Blob([`\uFEFF${csv}`], { type: 'text/csv;charset=utf-8' }))
    const link = document.createElement('a')
    link.href = url
    link.download = `${selectedReport.value.toLowerCase().replaceAll(' ', '-')}-report.csv`
    link.click()
    URL.revokeObjectURL(url)
}

onMounted(() => {
    fetchReportData()
    currentDateTimer = window.setInterval(() => {
        currentDate.value = getLocalDateString()
    }, 60 * 1000)
})

onUnmounted(() => {
    window.clearInterval(currentDateTimer)
})
</script>

<template>
    <AdminFullPageSkeleton v-if="isLoading" variant="table" />
    <div v-else ref="pageRoot" class="font-inter text-slate-900">
        <header data-page-header class="mb-4 flex items-center justify-between">
            <div>
                <h1 class="font-inter text-lg font-bold text-[#404040]">Reports</h1>
                <p class="text-sm text-[#808080]">Overview of inventory, dispensing, and beneficiary records</p>
            </div>
            <AdminTopActions />
        </header>

        <nav class="mb-4 inline-flex flex-wrap items-center gap-1 rounded-md bg-white p-2" aria-label="Report type">
            <button v-for="report in reportTypes" :key="report" type="button" @click="selectedReport = report"
                :class="selectedReport === report ? 'bg-blue-700 text-white' : 'text-slate-700 hover:bg-slate-100'"
                class="rounded-md px-5 py-2.5 text-sm font-medium transition">
                {{ report }}
            </button>
        </nav>

        <section data-page-section class="rounded-xl border border-gray-100 bg-white p-5">
            <div class="mb-4 flex flex-wrap items-start justify-between gap-4">
                <div class="flex items-center gap-3">
                    <span class="flex h-10 w-10 items-center justify-center rounded-xl bg-blue-100 text-blue-700">
                        <ChartColumn :size="18" />
                    </span>
                    <div>
                        <h2 class="font-bold text-slate-900">{{ selectedReport }} Report</h2>
                        <p class="text-xs text-slate-500">{{ reportRows.length }} matching records</p>
                    </div>
                </div>
                <div class="flex gap-2">
                    <button type="button" @click="printReport"
                        class="flex items-center gap-2 rounded-md bg-blue-700 px-4 py-2 text-sm font-medium text-white transition hover:bg-blue-800">
                        <Printer :size="15" /> Print Report
                    </button>
                    <button type="button" @click="exportCsv"
                        class="flex items-center gap-2 rounded-md bg-blue-700 px-4 py-2 text-sm font-medium text-white transition hover:bg-blue-800">
                        <Download :size="15" /> Export Excel
                    </button>
                </div>
            </div>

            <div class="mb-4 flex flex-wrap items-center gap-3 text-sm text-slate-600">
                <label class="flex items-center gap-2 rounded-md border border-gray-200 bg-gray-50 px-3 py-2">
                    From <input v-model="startDate" type="date" class="bg-transparent outline-none">
                </label>
                <label class="flex items-center gap-2 rounded-md border border-gray-200 bg-gray-50 px-3 py-2">
                    To <input v-model="endDate" type="date" class="bg-transparent outline-none">
                </label>
                <div class="relative ml-auto w-64">
                    <Search :size="14" class="absolute left-3 top-1/2 -translate-y-1/2" />
                    <input v-model="searchQuery" type="search" placeholder="Search report..."
                        class="w-full rounded-md bg-gray-100 py-2 pl-9 pr-3 text-sm outline-none placeholder:text-gray-500 focus:ring-2 focus:ring-blue-200">
                </div>
            </div>

            <div v-if="selectedReport === 'Inventory'" class="mb-4 flex flex-wrap gap-2" aria-label="Inventory status filter">
                <button v-for="filter in inventoryStatusFilters" :key="filter" type="button"
                    :aria-pressed="inventoryStatusFilter === filter"
                    @click="inventoryStatusFilter = filter"
                    :class="inventoryStatusFilter === filter ? 'bg-blue-700 text-white' : 'border border-slate-200 bg-white text-slate-700 hover:bg-slate-100'"
                    class="rounded-md px-4 py-2 text-sm font-medium transition">
                    {{ filter }}
                    <span class="ml-1 rounded-full bg-white/20 px-2 py-0.5 text-xs"
                        :class="inventoryStatusFilter === filter ? 'text-white' : 'text-slate-500'">
                        {{ inventoryStatusCounts[filter] }}
                    </span>
                </button>
            </div>

            <p v-if="errorMessage" role="alert" class="mb-4 rounded-lg bg-red-50 p-3 text-sm text-red-700">{{ errorMessage }}</p>
            <div class="overflow-x-auto rounded-xl border border-slate-200">
                <table class="w-full min-w-[800px] text-left text-xs">
                    <thead>
                        <tr class="bg-blue-700 font-semibold text-white">
                            <th v-for="([key, label]) in reportColumns" :key="key" class="px-4 py-3.5">{{ label }}</th>
                        </tr>
                    </thead>
                    <tbody class="divide-y divide-gray-100">
                        <tr v-if="isLoading || errorMessage || !reportRows.length">
                            <td :colspan="reportColumns.length" class="px-4 py-8 text-center text-slate-500">
                                <ViewSkeliton v-if="isLoading" variant="table" />
                                <span v-else>{{ errorMessage || 'No records found.' }}</span>
                            </td>
                        </tr>
                        <tr v-for="(row, index) in reportRows" :key="row.id || index" data-page-row
                            class="transition-colors odd:bg-white even:bg-gray-50 hover:bg-blue-50">
                            <td v-for="([key]) in reportColumns" :key="key"
                                class="whitespace-pre-line px-4 py-3.5 leading-5 text-slate-700">
                                {{ formatValue(row[key]) }}
                            </td>
                        </tr>
                    </tbody>
                </table>
            </div>
            <div class="mt-4 flex items-center justify-between text-sm text-slate-500">
                <p>Showing {{ reportRows.length }} of {{ reportRows.length }} entries</p>
                <button type="button" @click="fetchReportData" :disabled="isLoading"
                    class="rounded-md border border-gray-200 px-3 py-1.5 transition hover:bg-gray-50 disabled:opacity-50">
                    {{ isLoading ? 'Refreshing...' : 'Refresh' }}
                </button>
            </div>
        </section>
    </div>
</template>
