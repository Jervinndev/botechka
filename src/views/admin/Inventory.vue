<script setup>
import { ref, onMounted, onUnmounted, computed, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { Pencil, Eye, Archive, RotateCcw, X, FileSpreadsheet, Trash2 } from '@lucide/vue'
import { getCategories, getMedicineInventoryBatches } from '../../services/Fetches'
import AddMedicineModal from '../../components/modals/Addmedicine.vue'
import Addnewstocks from '../../components/modals/Addnewstocks.vue'
import InventorySkeleton from '../../Skelitonloader/inventoryskeliton.vue'
import { setRecordArchived } from '../../services/Archive'
import { disposeExpiredMedicineBatch } from '../../services/Medicines'
import AdminTopActions from '../../components/admin/AdminTopActions.vue'
import { isWithinDateRange } from '../../utils/dateRange.js'
import { addDaysToDate, formatDisplayDate, getLocalDateString } from '../../utils/dates.js'
import { DEFAULT_EXPIRATION_ALERT_DAYS, getMedicineExpirationAlertDays } from '../../utils/expiryAlerts.js'
import readXlsxFile from 'read-excel-file/browser'
import TableActionMenu from '../../components/admin/TableActionMenu.vue'
import AdminFullPageSkeleton from '../../Skelitonloader/AdminFullPageSkeleton.vue'
import { usePageEntrance } from '../../composable/usePageEntrance.js'

const medicines = ref([])
const categories = ref([])
const dateRange = ref(null)
const selectedInventoryFilter = ref('all')
const route = useRoute()
const router = useRouter()
const isLoading = ref(false)
const { pageRoot } = usePageEntrance(isLoading)
const isAddModalOpen = ref(false)
const IsAddstockOpen = ref(false)
const isEditModalOpen = ref(false)
const selectedMedicine = ref(null)
const batchForDisposal = ref(null)
const disposalReason = ref('')
const disposalError = ref('')
const isDisposing = ref(false)
const searchQuery = ref('')
const currentPage = ref(1)
const pageSize = 10
const actionError = ref('')
const fetchError = ref('')
const categoryError = ref('')
const isImporting = ref(false)
const importInput = ref(null)
const expiryAlertDays = ref(DEFAULT_EXPIRATION_ALERT_DAYS)

function normalizeHeader(value) {
    return String(value || '').trim().toLowerCase().replace(/[^a-z0-9]/g, '')
}

function formatImportDate(value, label) {
    if (value instanceof Date && !Number.isNaN(value.getTime())) {
        const year = value.getFullYear()
        const month = String(value.getMonth() + 1).padStart(2, '0')
        const day = String(value.getDate()).padStart(2, '0')
        return `${year}-${month}-${day}`
    }

    const date = String(value || '').trim()
    if (/^\d{4}-\d{2}-\d{2}$/.test(date) && !Number.isNaN(Date.parse(`${date}T00:00:00`))) {
        return date
    }

    throw new Error(`${label} must be an Excel date cell or use YYYY-MM-DD format.`)
}

async function importMedicines(event) {
    const file = event.target.files?.[0]
    event.target.value = ''
    if (!file) return

    actionError.value = ''
    isImporting.value = true
    try {
        if (file.size > 10 * 1024 * 1024) throw new Error('Choose a workbook smaller than 10 MB.')
        const [headerRow, ...dataRows] = await readXlsxFile(file)
        if (!headerRow?.length) throw new Error('The workbook does not contain a header row.')

        const headerAliases = {
            medicinename: 'medicine_name',
            brandname: 'brand_name',
            medicineid: 'medicine_id',
            category: 'category',
            quantity: 'quantity',
            price: 'price',
            priceperunit: 'price',
            restocklevel: 'restock_level',
            dosage: 'dosage',
            unit: 'unit',
            batchnumber: 'batch_number',
            supplier: 'supplier',
            manufacturingdate: 'manufacturing_date',
            expirationdate: 'expiration_date'
        }
        const headers = headerRow.map((header) => headerAliases[normalizeHeader(header)])
        const rows = dataRows
            .filter((row) => row.some((value) => value !== null && value !== ''))
            .map((row) => Object.fromEntries(row
                .map((value, index) => [headers[index], value])
                .filter(([key]) => key)))
        if (!rows.length) throw new Error('The first worksheet has no medicine rows.')

        let savedCount = 0
        for (const [index, row] of rows.entries()) {
            const required = ['medicine_name', 'category', 'quantity', 'dosage', 'unit', 'batch_number',
                'supplier', 'manufacturing_date', 'expiration_date']
            const missing = required.filter((key) => row[key] === '' || row[key] === null || row[key] === undefined)
            if (missing.length) {
                throw new Error(`Row ${index + 2} is missing: ${missing.join(', ')}. ${savedCount} earlier row(s) were saved.`)
            }

            const payload = {
                medicine_name: String(row.medicine_name).trim(),
                brand_name: String(row.brand_name || '').trim() || null,
                medicine_id: String(row.medicine_id || `MED-${crypto.randomUUID().slice(0, 8).toUpperCase()}`).trim(),
                category: String(row.category).trim(),
                quantity: Number(row.quantity),
                price: Number(row.price || 0),
                restock_level: Number(row.restock_level || 10),
                dosage: String(row.dosage).trim(),
                unit: String(row.unit).trim(),
                batch_number: String(row.batch_number).trim(),
                supplier: String(row.supplier).trim(),
                manufacturing_date: formatImportDate(row.manufacturing_date, 'Manufacturing date'),
                expiration_date: formatImportDate(row.expiration_date, 'Expiration date')
            }
            if (!Number.isInteger(payload.quantity) || payload.quantity < 0
                || !Number.isFinite(payload.price) || payload.price < 0
                || !Number.isInteger(payload.restock_level) || payload.restock_level < 0) {
                throw new Error(`Row ${index + 2} has an invalid quantity, price, or restock level. ${savedCount} earlier row(s) were saved.`)
            }

            const result = await AddMedicine(payload)
            if (result.error) {
                throw new Error(`Row ${index + 2} (${payload.medicine_name}) failed: ${result.error.message}. ${savedCount} earlier row(s) were saved.`)
            }
            savedCount += 1
        }

        actionError.value = ''
        window.alert(`${savedCount} medicine(s) imported successfully.`)
        await fetchInventory()
    } catch (error) {
        console.error('Unable to import medicine workbook:', error)
        actionError.value = error.message || 'Unable to import this workbook.'
        await fetchInventory()
    } finally {
        isImporting.value = false
    }
}

async function fetchInventory() {
    isLoading.value = true
    fetchError.value = ''
    try {
        const data = await getMedicineInventoryBatches()
        medicines.value = data
    } catch (error) {
        console.error('Error fetching inventory:', error)
        fetchError.value = error.message || 'Unable to load medicines. Please try again.'
        medicines.value = []
    } finally {
        isLoading.value = false
    }
}

function viewMedicine(medicine) {
    selectedMedicine.value = medicine
}

function openEditMedicine(medicine) {
    selectedMedicine.value = {
        ...medicine,
        quantity: medicine.medicine_quantity ?? medicine.quantity
    }
    isEditModalOpen.value = true
}

function closeEditMedicine() {
    isEditModalOpen.value = false
    selectedMedicine.value = null
}

async function archiveMedicine(medicine) {
    if (!window.confirm(`Archive ${medicine.medicine_name}?`)) return
    actionError.value = ''
    try {
        await setRecordArchived('Medicines', medicine.id, true)
        await fetchInventory()
    } catch (error) {
        console.error('Unable to archive medicine:', error)
        actionError.value = error.message || 'Unable to archive this medicine.'
    }
}

function handleMedicineSaved() {
    isAddModalOpen.value = false
    fetchInventory()
}

function handleStockSaved() {
    IsAddstockOpen.value = false
    fetchInventory()
}

async function fetchInventoryCategories() {
    categoryError.value = ''
    try {
        categories.value = await getCategories()
    } catch (error) {
        console.error('Error fetching inventory categories:', error)
        categories.value = []
        categoryError.value = error.message || 'Unable to load medicine categories.'
    }
}

const selectedCategory = computed({
    get() {
        const category = route.query.category
        return Array.isArray(category) ? category[0] || '' : category || ''
    },
    set(category) {
        router.replace({
            query: {
                ...route.query,
                category: category || undefined
            }
        })
    }
})

const availableCategories = computed(() => {
    const categoryNames = new Map()
    const names = [
        ...categories.value.map(category => category.category_name),
        ...medicines.value.map(medicine => medicine.category)
    ]

    for (const name of names) {
        const categoryName = String(name || '').trim()
        const normalizedName = categoryName.toLowerCase()
        if (categoryName && !categoryNames.has(normalizedName)) {
            categoryNames.set(normalizedName, categoryName)
        }
    }

    return [...categoryNames.values()].sort((first, second) => first.localeCompare(second))
})

const matchingMedicines = computed(() => {
    const categoryQuery = selectedCategory.value.trim().toLowerCase()
    const query = searchQuery.value.trim().toLowerCase()

    return medicines.value.filter(med => {
        const matchesCategory = !categoryQuery ||
            String(med.category || '').trim().toLowerCase() === categoryQuery
        const matchesSearch = !query ||
            String(med.category || '').toLowerCase().includes(query) ||
            med.medicine_name?.toLowerCase().includes(query) ||
            med.brand_name?.toLowerCase().includes(query) ||
            med.medicine_id?.toLowerCase().includes(query) ||
            med.batch_number?.toLowerCase().includes(query) ||
            med.supplier?.toLowerCase().includes(query)
        const matchesDate = isWithinDateRange(med.created_at, dateRange.value)
        return matchesCategory && matchesSearch && matchesDate
    })
})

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

function isExpiringSoon(medicine) {
    const expirationDate = medicine.expiration_date
    const alertDays = getMedicineExpirationAlertDays(medicine, expiryAlertDays.value)
    const expiryCutoff = addDaysToDate(getLocalDateString(), alertDays)
    return quantityOf(medicine) > 0 &&
        /^\d{4}-\d{2}-\d{2}$/.test(expirationDate || '') &&
        expirationDate >= getLocalDateString() &&
        expirationDate <= expiryCutoff
}

function isExpired(medicine) {
    return quantityOf(medicine) > 0 &&
        !isDisposed(medicine) &&
        /^\d{4}-\d{2}-\d{2}$/.test(medicine.expiration_date || '') &&
        medicine.expiration_date < getLocalDateString()
}

function isDisposed(medicine) {
    return String(medicine.status || '').toLowerCase() === 'disposed'
}

function displayedBatchQuantity(medicine) {
    return isDisposed(medicine)
        ? Number(medicine.disposed_quantity) || 0
        : quantityOf(medicine)
}

function openDisposeBatch(medicine) {
    if (!isExpired(medicine) || !medicine.batch_id) return
    batchForDisposal.value = medicine
    disposalReason.value = ''
    disposalError.value = ''
}

function closeDisposeBatch() {
    if (isDisposing.value) return
    batchForDisposal.value = null
    disposalReason.value = ''
    disposalError.value = ''
}

async function confirmDisposeBatch() {
    const reason = disposalReason.value.trim()
    if (!reason) {
        disposalError.value = 'Enter a disposal reason or remarks before confirming.'
        return
    }
    if (!batchForDisposal.value) return

    isDisposing.value = true
    disposalError.value = ''
    actionError.value = ''
    try {
        await disposeExpiredMedicineBatch(batchForDisposal.value.batch_id, reason)
        batchForDisposal.value = null
        disposalReason.value = ''
        await fetchInventory()
    } catch (error) {
        console.error('Unable to dispose expired medicine batch:', error)
        disposalError.value = error.message || 'Unable to dispose this batch.'
    } finally {
        isDisposing.value = false
    }
}

function inventoryFilterCount(filter) {
    if (filter === 'expiring') return matchingMedicines.value.filter(isExpiringSoon).length
    if (filter === 'expired') return matchingMedicines.value.filter(isExpired).length
    if (filter === 'low') return matchingMedicines.value.filter(isLowStock).length
    if (filter === 'out') return matchingMedicines.value.filter(isOutOfStock).length
    return matchingMedicines.value.length
}

const inventoryFilters = [
    { id: 'all', label: 'All Medicines' },
    { id: 'expiring', label: 'Expiring Soon' },
    { id: 'expired', label: 'Expired' },
    { id: 'low', label: 'Low Stock' },
    { id: 'out', label: 'Out of Stock' }
]

watch(() => route.query.filter, filter => {
    const requestedFilter = Array.isArray(filter) ? filter[0] : filter
    selectedInventoryFilter.value = inventoryFilters.some(option => option.id === requestedFilter)
        ? requestedFilter
        : 'all'
}, { immediate: true })

const searchfilter = computed(() => matchingMedicines.value.filter(medicine => {
    if (selectedInventoryFilter.value === 'expiring') return isExpiringSoon(medicine)
    if (selectedInventoryFilter.value === 'expired') return isExpired(medicine)
    if (selectedInventoryFilter.value === 'low') return isLowStock(medicine)
    if (selectedInventoryFilter.value === 'out') return isOutOfStock(medicine)
    return true
}))

const totalPages = computed(() => Math.ceil(searchfilter.value.length / pageSize))
const paginatedMedicines = computed(() => {
    const start = (currentPage.value - 1) * pageSize
    return searchfilter.value.slice(start, start + pageSize)
})
const pageNumbers = computed(() => {
    const visiblePageCount = 5
    let start = Math.max(1, currentPage.value - 2)
    let end = Math.min(totalPages.value, start + visiblePageCount - 1)
    start = Math.max(1, end - visiblePageCount + 1)

    return Array.from({ length: end - start + 1 }, (_, index) => start + index)
})

function loadExpiryThreshold() {
    try {
        const savedConfiguration = JSON.parse(localStorage.getItem('botechka_configuration') || '{}')
        const configuredDays = Number(savedConfiguration.expiryAlertDays)
        expiryAlertDays.value = Number.isFinite(configuredDays)
            ? Math.max(0, configuredDays)
            : DEFAULT_EXPIRATION_ALERT_DAYS
    } catch (error) {
        console.error('Unable to load inventory expiry configuration:', error)
        expiryAlertDays.value = DEFAULT_EXPIRATION_ALERT_DAYS
    }
}

watch([searchQuery, dateRange, selectedInventoryFilter, () => route.query.category], () => {
    currentPage.value = 1
})
watch(totalPages, pages => {
    if (currentPage.value > pages) currentPage.value = pages || 1
})

onMounted(() => {
    loadExpiryThreshold()
    window.addEventListener('botechka:configuration-updated', loadExpiryThreshold)
    fetchInventory()
    fetchInventoryCategories()
})

onUnmounted(() => {
    window.removeEventListener('botechka:configuration-updated', loadExpiryThreshold)
})
</script>

<template>
    <AdminFullPageSkeleton v-if="isLoading" variant="table" />
    <section v-else ref="pageRoot">
        <div data-page-header class="flex items-center justify-between">
            <div>
                <h1 class="font-inter font-bold text-[#404040] text-lg">Inventory</h1>
                <p class="text-sm text-[#808080]">Manage your medicine resources</p>
            </div>
            <AdminTopActions />
        </div>

        <div data-page-section class="mt-4">
            <div class="bg-white p-2 rounded-md flex-row 2xl:flex w-full gap-2 items-center justify-between">
                <input type="text" placeholder="Search medicines...." class="p-2 bg-gray-100 w-full rounded-md"
                    v-model="searchQuery">
                <div class="flex items-end justify-end gap-2 2xl:mt-0 mt-2 font-inter w-full">
                    <button @click="isAddModalOpen = true"
                        class="flex items-center justify-center 2xl:w-auto w-full bg-blue-700 text-white p-2 px-4 gap-2 rounded-md hover:bg-blue-800 transition">
                        <span class="2xl:text-md text-sm">Add Medicines</span>
                    </button>
                    <button type="button" @click="importInput?.click()" :disabled="isImporting"
                        class="flex items-center justify-center 2xl:w-auto w-full bg-emerald-700 text-white p-2 px-4 gap-2 rounded-md hover:bg-emerald-800 transition disabled:opacity-50">
                        <FileSpreadsheet :size="16" />
                        <span class="2xl:text-md text-sm">{{ isImporting ? 'Importing...' : 'Batch Upload' }}</span>
                    </button>
                    <input ref="importInput" type="file" accept=".xlsx" class="hidden" @change="importMedicines">
                    <button @click="IsAddstockOpen = true"
                        class="flex items-center justify-center 2xl:w-auto w-full bg-green-700 text-white p-2 px-4 gap-2 rounded-md">
                        <span class="2xl:text-md text-sm">Add stock</span>
                    </button>
                </div>
            </div>
        </div>

        <div class="flex-row 2xl:flex items-center justify-between">
            <div class="flex items-center gap-4 mt-4 p-2 rounded-md bg-white w-fit font-inter">
                <div>
                    <h1 class="text-sm">Filter by category</h1>
                </div>
                <div class="flex">
                    <select v-model="selectedCategory" aria-label="Filter inventory by category"
                        class="rounded-md border border-gray-200 bg-white px-3 py-2 text-sm text-gray-600 outline-none focus:border-blue-500">
                        <option value="">All Categories</option>
                        <option v-for="category in availableCategories" :key="category" :value="category">
                            {{ category }}
                        </option>
                    </select>
                </div>
                <VueDatePicker v-model="dateRange" range :partial-range="false" :enable-time-picker="true"
                    placeholder="From - To" auto-apply class="min-w-[350px]" />
            </div>
            <p v-if="categoryError" role="alert" class="mt-2 text-sm text-red-600">{{ categoryError }}</p>
            <div
                class="flex items-center justify-between gap-4 mt-4 p-2 rounded-md bg-white 2xl:w-fit w-full font-inter text-sm">
                <span>{{ searchfilter.length }} Batches found</span>
                <button type="button" @click="fetchInventory" :disabled="isLoading" aria-label="Reload medicines"
                    title="Reload medicines"
                    class="flex h-9 w-9 items-center justify-center rounded-full border border-gray-200 bg-white text-gray-500 transition hover:bg-gray-100 disabled:opacity-50">
                    <RotateCcw :size="16" :class="{ 'animate-spin': isLoading }" />
                </button>
            </div>
        </div>

        <div data-page-section class="mt-4 overflow-x-auto rounded-md bg-white p-2" role="tablist" aria-label="Filter inventory by stock status">
            <div class="flex min-w-max gap-2 font-inter">
                <button v-for="filter in inventoryFilters" :key="filter.id" type="button" role="tab"
                    :aria-selected="selectedInventoryFilter === filter.id"
                    @click="selectedInventoryFilter = filter.id"
                    :class="selectedInventoryFilter === filter.id
                        ? 'bg-blue-700 text-white'
                        : 'bg-gray-100 text-gray-600 hover:bg-gray-200'"
                    class="flex items-center gap-2 rounded-md px-3 py-2 text-sm transition">
                    {{ filter.label }}
                    <span :class="selectedInventoryFilter === filter.id ? 'bg-white/20' : 'bg-white'"
                        class="rounded-full px-2 py-0.5 text-xs">{{ inventoryFilterCount(filter.id) }}</span>
                </button>
            </div>
        </div>

        <p v-if="actionError" role="alert" class="mt-4 rounded-lg bg-red-50 p-3 text-sm text-red-700">{{ actionError
            }}</p>
        <div
            class="hidden 2xl:block w-full h-162 rounded-xl overflow-x-auto overflow-y-auto mt-4">            <!-- Table para sa Dynamic Data galing Supabase -->
            <table class="w-full min-w-[2300px] bg-white border border-gray-100 rounded-xl border-collapse">                <thead class="bg-blue-700 text-white">
                    <tr class="grid grid-cols-12 text-left">
                        <th class="p-3 font-semibold text-gray-50">Medicine Name</th>
                        <th class="p-3 font-semibold text-gray-50">Brand Name</th>
                        <th class="p-3 font-semibold text-gray-50">Medicine ID</th>
                        <th class="p-3 font-semibold text-gray-50">Category</th>
                        <th class="p-3 font-semibold text-gray-50">Quantity</th>
                        <th class="p-3 font-semibold text-gray-50">Price</th>
                        <th class="p-3 font-semibold text-gray-50">Status</th>
                        <th class="p-3 font-semibold text-gray-50">Dosage</th>
                        <th class="p-3 font-semibold text-gray-50">Unit</th>
                        <th class="p-3 font-semibold text-gray-50">Supplier Name</th>
                        <th class="p-3 font-semibold text-gray-50">Expiration Date</th>
                        <th class="p-3 font-semibold text-gray-50">Action</th>
                    </tr>
                </thead>

                <InventorySkeleton v-if="isLoading" />
                <tbody v-else-if="fetchError">
                    <tr>
                        <td colspan="12" class="text-center p-6 text-red-600 text-sm">{{ fetchError }}</td>
                    </tr>
                </tbody>
                <tbody v-else-if="searchfilter.length === 0">
                    <tr>
                        <td colspan="12" class="text-center p-6 text-gray-500 text-sm">
                            Walang nakitang gamot na tumutugma sa iyong hinahanap.
                        </td>
                    </tr>
                </tbody>
                <tbody v-else class="divide-y divide-gray-100 w-full">
                    <tr v-for="med in paginatedMedicines" :key="med.batch_id" data-page-row
    class="grid grid-cols-12 items-center hover:bg-gray-50 w-full">
                        <td class="flex item-center justify-start text-center gap-3 p-3 text-gray-700">
                            <img v-if="med.image_url" :src="med.image_url" :alt="`${med.medicine_name} image`"
                                class="h-10 w-10 rounded-lg object-cover">
                            <span v-else class="text-xs text-gray-400">No image</span>
                            <div class="flex items-center">{{ med.medicine_name }}</div>
                        </td>
                        <td class="p-3 text-gray-600">{{ med.brand_name || '—' }}</td>
                        <td class="p-3 text-gray-500">{{ med.medicine_id || 'N/A' }}</td>
                        <td class="p-3 text-gray-600">{{ med.category }}</td>
                        <td class="p-3 text-gray-700 font-medium">{{ displayedBatchQuantity(med) }}</td>
                        <td class="p-3 text-gray-700">₱{{ Number(med.price || 0).toFixed(2) }}</td>
                        <td class="p-3">
                            <span :class="{
                                'bg-gray-100 text-gray-700': isDisposed(med),
                                'bg-green-100 text-green-700': !isDisposed(med) && !isLowStock(med) && !isOutOfStock(med),
                                'bg-yellow-100 text-yellow-700': isLowStock(med),
                                'bg-red-100 text-red-700': !isDisposed(med) && isOutOfStock(med)
                            }" class="px-2 py-1 text-xs rounded-full font-medium">
                                {{ isDisposed(med) ? 'Disposed' : (isOutOfStock(med) ? 'Out of Stock' : (isLowStock(med) ? 'Low Stock' : 'Available')) }}
                            </span>
                        </td>
                        <td class="p-3 text-gray-700">{{ med.dosage }}</td>
                        <td class="p-3 text-gray-700">{{ med.unit }}</td>
                        <td class="p-3 text-gray-700">{{ med.supplier || '—' }}</td>
                        <td class="p-3 text-gray-700">
                        <div class="flex flex-col items-start gap-1">
                            <span>{{ formatDisplayDate(med.expiration_date) }}</span>

                            <span v-if="isExpiringSoon(med)"
                                class="rounded-full bg-amber-100 px-2 py-1 text-xs font-medium text-amber-700">
                                Expiring Soon
                            </span>

                            <span v-else-if="isDisposed(med)"
                                class="rounded-full bg-gray-100 px-2 py-1 text-xs font-medium text-gray-700">
                                Disposed
                            </span>
                            <span v-else-if="isExpired(med)"
                                class="rounded-full bg-red-100 px-2 py-1 text-xs font-medium text-red-700">
                                Expired
                            </span>
                        </div>
                    </td>
                        <td class="p-3 flex items-center gap-2">
                            <button title="View" @click="viewMedicine(med)"
                                class="p-1.5 text-gray-500 border border-gray-300 hover:bg-blue-50 rounded-lg transition">
                                <Eye size="22" />
                            </button>
                            <button title="Edit" @click="openEditMedicine(med)"
                                class="p-1.5 text-gray-500 border border-gray-300 hover:bg-amber-50 rounded-lg transition">
                                <Pencil size="22" />
                            </button>
                            <TableActionMenu>
                                <template #default="{ close }">
                                    <button type="button" role="menuitem" @click="close(); archiveMedicine(med)"
                                        class="flex w-full items-center gap-2 rounded-md px-3 py-2 text-left text-sm text-gray-700 hover:bg-gray-100">
                                        <Archive :size="16" />
                                        Archive
                                    </button>
                                    <button v-if="isExpired(med)" type="button" role="menuitem"
                                        @click="close(); openDisposeBatch(med)"
                                        class="flex w-full items-center gap-2 rounded-md px-3 py-2 text-left text-sm text-red-600 hover:bg-red-50">
                                        <Trash2 :size="16" />
                                        Dispose expired batch
                                    </button>
                                </template>
                            </TableActionMenu>
                        </td>
                    </tr>
                </tbody>
            </table>
        </div>

        <div class="mt-4 max-h-162 space-y-3 overflow-y-auto 2xl:hidden">
            <template v-if="isLoading">
                <div v-for="row in 4" :key="row"
                    class="animate-pulse rounded-xl border border-gray-100 bg-white p-4">
                    <div class="h-4 w-2/3 rounded bg-gray-200"></div>
                    <div class="mt-4 grid grid-cols-2 gap-3">
                        <div v-for="column in 4" :key="column" class="h-10 rounded bg-gray-100"></div>
                    </div>
                </div>
            </template>
            <div v-else-if="fetchError" role="alert"
                class="rounded-xl border border-red-100 bg-white p-5 text-center text-sm text-red-600">
                {{ fetchError }}
            </div>
            <div v-else-if="searchfilter.length === 0"
                class="rounded-xl border border-gray-100 bg-white p-6 text-center text-sm text-gray-500">
                Walang nakitang gamot na tumutugma sa iyong hinahanap.
            </div>
            <template v-else>
                <article v-for="med in paginatedMedicines" :key="med.batch_id"
                    class="rounded-xl border border-gray-100 bg-white p-4">
                    <div class="flex items-start gap-3">
                        <img v-if="med.image_url" :src="med.image_url" :alt="`${med.medicine_name} image`"
                            class="h-12 w-12 shrink-0 rounded-lg object-cover">
                        <div v-else
                            class="flex h-12 w-12 shrink-0 items-center justify-center rounded-lg bg-blue-50 text-lg font-semibold text-blue-700">
                            {{ med.medicine_name?.charAt(0) || '?' }}
                        </div>
                        <div class="min-w-0 flex-1">
                            <h2 class="break-words font-semibold text-gray-800">{{ med.medicine_name }}</h2>
                            <p class="mt-0.5 break-all text-xs text-gray-500">Brand: {{ med.brand_name || '—' }}</p>
                            <p class="mt-0.5 break-all text-xs text-gray-500">{{ med.medicine_id || 'N/A' }}</p>
                        </div>
                        <span :class="{
                            'bg-gray-100 text-gray-700': isDisposed(med),
                            'bg-green-100 text-green-700': !isDisposed(med) && !isLowStock(med) && !isOutOfStock(med),
                            'bg-yellow-100 text-yellow-700': isLowStock(med),
                            'bg-red-100 text-red-700': !isDisposed(med) && isOutOfStock(med)
                        }" class="shrink-0 rounded-full px-2 py-1 text-[11px] font-medium">
                            {{ isDisposed(med) ? 'Disposed' : (isOutOfStock(med) ? 'Out of Stock' : (isLowStock(med) ? 'Low Stock' : 'Available')) }}
                        </span>
                    </div>

                    <dl class="mt-4 grid grid-cols-2 gap-x-4 gap-y-3 border-t border-gray-100 pt-4 text-sm">
                        <div class="min-w-0">
                            <dt class="text-xs text-gray-500">Category</dt>
                            <dd class="mt-0.5 break-words font-medium text-gray-700">{{ med.category || '—' }}</dd>
                        </div>
                        <div>
                            <dt class="text-xs text-gray-500">Quantity</dt>
                            <dd class="mt-0.5 font-medium text-gray-700">{{ displayedBatchQuantity(med) }} {{ med.unit }}</dd>
                        </div>
                        <div>
                            <dt class="text-xs text-gray-500">Price</dt>
                            <dd class="mt-0.5 font-medium text-gray-700">₱{{ Number(med.price || 0).toFixed(2) }}</dd>
                        </div>
                        <div class="min-w-0">
                            <dt class="text-xs text-gray-500">Dosage</dt>
                            <dd class="mt-0.5 break-words font-medium text-gray-700">{{ med.dosage || '—' }}</dd>
                        </div>
                        <div class="min-w-0">
                            <dt class="text-xs text-gray-500">Supplier Name</dt>
                            <dd class="mt-0.5 break-words font-medium text-gray-700">{{ med.supplier || '—' }}</dd>
                        </div>
                        <div class="min-w-0">
                            <dt class="text-xs text-gray-500">Expiration Date</dt>
                            <dd class="mt-0.5 flex flex-wrap items-center gap-1 font-medium text-gray-700">
                                {{ formatDisplayDate(med.expiration_date) }}
                                <span v-if="isExpiringSoon(med)"
                                    class="rounded-full bg-amber-100 px-2 py-0.5 text-[11px] text-amber-700">Expiring soon</span>
                                <span v-else-if="isExpired(med)"
                                    class="rounded-full bg-red-100 px-2 py-0.5 text-[11px] text-red-700">Expired</span>
                            </dd>
                        </div>
                        <div class="min-w-0">
                            <dt class="text-xs text-gray-500">Batch number</dt>
                            <dd class="mt-0.5 break-words font-medium text-gray-700">{{ med.batch_number || '—' }}</dd>
                        </div>
                        <div v-if="isDisposed(med)" class="col-span-2 rounded-lg bg-gray-50 p-3">
                            <dt class="text-xs font-medium text-gray-500">Disposal record</dt>
                            <dd class="mt-1 text-gray-700">
                                {{ displayedBatchQuantity(med) }} disposed on {{ formatDisplayDate(med.disposed_at) }}
                            </dd>
                            <dd class="mt-1 break-words text-xs text-gray-500">
                                {{ med.disposal_reason || 'No remarks recorded' }}
                                <span v-if="med.disposed_by_name"> · Processed by {{ med.disposed_by_name }}</span>
                            </dd>
                        </div>
                    </dl>

                    <div class="mt-4 grid grid-cols-4 gap-2 border-t border-gray-100 pt-3">
                        <button type="button" title="View" @click="viewMedicine(med)"
                            class="flex min-h-11 items-center justify-center gap-1.5 rounded-lg border border-gray-200 text-sm text-gray-600 transition hover:bg-blue-50">
                            <Eye :size="16" />
                            <span>View</span>
                        </button>
                        <button type="button" title="Edit" @click="openEditMedicine(med)"
                            class="flex min-h-11 items-center justify-center gap-1.5 rounded-lg border border-gray-200 text-sm text-gray-600 transition hover:bg-amber-50">
                            <Pencil :size="16" />
                            <span>Edit</span>
                        </button>
                        <TableActionMenu>
                            <template #default="{ close }">
                                <button type="button" role="menuitem" @click="close(); archiveMedicine(med)"
                                    class="flex w-full items-center gap-2 rounded-md px-3 py-2 text-left text-sm text-gray-700 hover:bg-gray-100">
                                    <Archive :size="16" />
                                    Archive
                                </button>
                                <button v-if="isExpired(med)" type="button" role="menuitem"
                                    @click="close(); openDisposeBatch(med)"
                                    class="flex w-full items-center gap-2 rounded-md px-3 py-2 text-left text-sm text-red-600 hover:bg-red-50">
                                    <Trash2 :size="16" />
                                    Dispose expired batch
                                </button>
                            </template>
                        </TableActionMenu>
                    </div>
                </article>
            </template>
        </div>

        <div v-if="searchfilter.length > pageSize"
            class="mt-4 flex flex-col gap-3 text-sm text-gray-600 sm:flex-row sm:items-center sm:justify-between">
            <p>
                Showing {{ (currentPage - 1) * pageSize + 1 }}–{{ Math.min(currentPage * pageSize, searchfilter.length)
                }}
                of {{ searchfilter.length }} medicines
            </p>
            <nav class="flex flex-wrap items-center gap-1" aria-label="Inventory pagination">
                <button type="button" @click="currentPage--" :disabled="currentPage === 1"
                    class="rounded-md border border-gray-200 bg-white px-3 py-2 transition hover:bg-gray-50 disabled:cursor-not-allowed disabled:opacity-50">
                    Previous
                </button>
                <button v-for="page in pageNumbers" :key="page" type="button" @click="currentPage = page"
                    :aria-current="page === currentPage ? 'page' : undefined" :class="page === currentPage
                        ? 'border-blue-700 bg-blue-700 text-white'
                        : 'border-gray-200 bg-white text-gray-700 hover:bg-gray-50'"
                    class="min-w-10 rounded-md border px-3 py-2 transition">
                    {{ page }}
                </button>
                <button type="button" @click="currentPage++" :disabled="currentPage === totalPages"
                    class="rounded-md border border-gray-200 bg-white px-3 py-2 transition hover:bg-gray-50 disabled:cursor-not-allowed disabled:opacity-50">
                    Next
                </button>
            </nav>
        </div>

        <!-- Modal Component Integration -->
        <AddMedicineModal :IsOpen="isAddModalOpen" @close="isAddModalOpen = false" @saved="handleMedicineSaved" />
        <AddMedicineModal :IsOpen="isEditModalOpen" :medicine="selectedMedicine" @close="closeEditMedicine"
            @saved="handleMedicineSaved" />
        <Addnewstocks :IsOpen="IsAddstockOpen" @close="IsAddstockOpen = false" @saved="handleStockSaved" />
        <div v-if="batchForDisposal"
            class="fixed inset-0 z-[70] flex items-center justify-center bg-black/50 p-4"
            @click.self="closeDisposeBatch">
            <section role="dialog" aria-modal="true" aria-labelledby="dispose-batch-title"
                class="w-full max-w-lg rounded-xl bg-white p-6 font-inter shadow-xl">
                <div class="flex items-start justify-between gap-4">
                    <div>
                        <h2 id="dispose-batch-title" class="text-lg font-semibold text-gray-800">
                            Confirm expired batch disposal
                        </h2>
                        <p class="mt-1 text-sm text-gray-500">
                            This batch will be removed from available stock. The audit record will be retained.
                        </p>
                    </div>
                    <button type="button" aria-label="Close disposal confirmation" @click="closeDisposeBatch"
                        :disabled="isDisposing" class="rounded-lg p-2 text-gray-500 hover:bg-gray-100 disabled:opacity-50">
                        <X :size="18" />
                    </button>
                </div>

                <dl class="mt-4 grid grid-cols-2 gap-3 rounded-lg border border-gray-100 bg-gray-50 p-4 text-sm">
                    <div class="col-span-2">
                        <dt class="text-xs text-gray-500">Medicine</dt>
                        <dd class="mt-0.5 font-medium text-gray-800">{{ batchForDisposal.medicine_name }}</dd>
                    </div>
                    <div>
                        <dt class="text-xs text-gray-500">Brand name</dt>
                        <dd class="mt-0.5 font-medium text-gray-800">{{ batchForDisposal.brand_name || '—' }}</dd>
                    </div>
                    <div>
                        <dt class="text-xs text-gray-500">Batch number</dt>
                        <dd class="mt-0.5 font-medium text-gray-800">{{ batchForDisposal.batch_number || '—' }}</dd>
                    </div>
                    <div>
                        <dt class="text-xs text-gray-500">Expired quantity</dt>
                        <dd class="mt-0.5 font-medium text-gray-800">
                            {{ quantityOf(batchForDisposal) }} {{ batchForDisposal.unit }}
                        </dd>
                    </div>
                    <div>
                        <dt class="text-xs text-gray-500">Expiration date</dt>
                        <dd class="mt-0.5 font-medium text-gray-800">
                            {{ formatDisplayDate(batchForDisposal.expiration_date) }}
                        </dd>
                    </div>
                </dl>

                <label for="disposal-reason" class="mt-4 block text-sm font-medium text-gray-700">
                    Disposal reason / remarks <span class="text-red-600">*</span>
                </label>
                <textarea id="disposal-reason" v-model="disposalReason" rows="3" required maxlength="1000"
                    placeholder="Describe why this batch is being disposed."
                    class="mt-1 w-full resize-y rounded-lg border border-gray-200 p-3 text-sm outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-100 disabled:bg-gray-50"
                    :disabled="isDisposing"></textarea>
                <p v-if="disposalError" role="alert" class="mt-2 text-sm text-red-600">{{ disposalError }}</p>

                <div class="mt-5 flex justify-end gap-2">
                    <button type="button" @click="closeDisposeBatch" :disabled="isDisposing"
                        class="rounded-lg bg-gray-100 px-4 py-2 text-sm font-medium text-gray-700 transition hover:bg-gray-200 disabled:opacity-50">
                        Cancel
                    </button>
                    <button type="button" @click="confirmDisposeBatch" :disabled="isDisposing"
                        class="rounded-lg bg-red-600 px-4 py-2 text-sm font-medium text-white transition hover:bg-red-700 disabled:cursor-not-allowed disabled:opacity-50">
                        {{ isDisposing ? 'Disposing...' : 'Confirm disposal' }}
                    </button>
                </div>
            </section>
        </div>
        <div v-if="selectedMedicine && !isEditModalOpen"
            class="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4"
            @click.self="selectedMedicine = null">
            <section role="dialog" aria-modal="true" aria-labelledby="medicine-details-title"
                class="w-full max-w-xl rounded-xl bg-white p-6 shadow-xl">
                <div class="flex items-start justify-between gap-4">
                    <div class="flex min-w-0 flex-1 items-center gap-3">
                        <img v-if="selectedMedicine.image_url" :src="selectedMedicine.image_url"
                            :alt="`${selectedMedicine.medicine_name} image`"
                            class="h-10 w-10 shrink-0 rounded-lg object-cover">
                        <div v-else
                            class="flex h-10 w-10 shrink-0 items-center justify-center rounded-lg bg-gray-100 text-xs text-gray-400">
                            No image
                        </div>
                        <div class="flex min-w-0 flex-wrap items-center gap-x-3 gap-y-1">
                            <div class="min-w-0">
                                <h2 id="medicine-details-title" class="break-words text-xl font-bold text-gray-800">
                                    {{ selectedMedicine.medicine_name }}
                                </h2>
                                <p class="mt-1 text-sm text-gray-500">Brand: {{ selectedMedicine.brand_name || '—' }}</p>
                                <p class="mt-1 text-sm text-gray-500">{{ selectedMedicine.medicine_id }}</p>
                            </div>
                            <span :class="{
                                'bg-green-100 text-green-700': !isLowStock(selectedMedicine) && !isOutOfStock(selectedMedicine),
                                'bg-yellow-100 text-yellow-700': isLowStock(selectedMedicine),
                                'bg-red-100 text-red-700': isOutOfStock(selectedMedicine)
                            }" class="inline-flex shrink-0 rounded-full px-3 py-1 text-xs font-medium">
                                {{ isOutOfStock(selectedMedicine)
                                    ? 'Out of Stock'
                                    : isLowStock(selectedMedicine)
                                        ? 'Low Stock'
                                        : 'Available'
                                }}
                            </span>
                        </div>
                    </div>
                    <button type="button" aria-label="Close" @click="selectedMedicine = null"
                        class="rounded-lg p-2 text-gray-500 hover:bg-gray-100">
                        <X :size="18" />
                    </button>
                </div>
                <dl class="mt-5 grid gap-x-6 gap-y-4 text-sm sm:grid-cols-2">
                    <div>
                        <dt class="text-xs text-gray-500">Category</dt>
                        <dd class="mt-1 font-medium">{{ selectedMedicine.category || '—' }}</dd>
                    </div>
                    <div>
                        <dt class="text-xs text-gray-500">Dosage / Unit</dt>
                        <dd class="mt-1 font-medium">
                            {{ selectedMedicine.dosage || '—' }} / {{ selectedMedicine.unit || '—' }}
                        </dd>
                    </div>
                    <div>
                        <dt class="text-xs text-gray-500">Quantity</dt>
                        <dd class="mt-1 font-medium">{{ displayedBatchQuantity(selectedMedicine) }}</dd>
                    </div>
                    <div>
                        <dt class="text-xs text-gray-500">Restock level</dt>
                        <dd class="mt-1 font-medium">{{ selectedMedicine.restock_level ?? 10 }}</dd>
                    </div>
                    <div>
                        <dt class="text-xs text-gray-500">Price per unit</dt>
                        <dd class="mt-1 font-medium">₱{{ Number(selectedMedicine.price || 0).toFixed(2) }}</dd>
                    </div>
                    <div>
                        <dt class="text-xs text-gray-500">Supplier</dt>
                        <dd class="mt-1 font-medium">{{ selectedMedicine.supplier || '—' }}</dd>
                    </div>
                    <div class="sm:col-span-1">
                        <dt class="text-xs text-gray-500">Batch number</dt>
                        <dd class="mt-1 font-medium">{{ selectedMedicine.batch_number || '—' }}</dd>
                    </div>
                    <div>
                        <dt class="text-xs text-gray-500 sm:row-span-2">Manufacturing Date</dt>
                        <dd class="mt-1 font-medium">
                            {{ formatDisplayDate(selectedMedicine.manufacturing_date) }}
                        </dd>
                    </div>
                    <div class="sm:col-span-1">
                        <dt class="text-xs text-gray-500">Expiration date</dt>
                        <dd class="mt-1 font-medium">{{ formatDisplayDate(selectedMedicine.expiration_date) }}</dd>
                    </div>
                    <div v-if="isDisposed(selectedMedicine)" class="sm:col-span-2 rounded-lg bg-gray-50 p-3">
                        <dt class="text-xs text-gray-500">Disposal record</dt>
                        <dd class="mt-1 font-medium">
                            {{ displayedBatchQuantity(selectedMedicine) }} disposed on
                            {{ formatDisplayDate(selectedMedicine.disposed_at) }}
                        </dd>
                        <dd class="mt-1 text-gray-600">{{ selectedMedicine.disposal_reason || 'No remarks recorded' }}</dd>
                        <dd v-if="selectedMedicine.disposed_by_name" class="mt-1 text-xs text-gray-500">
                            Processed by {{ selectedMedicine.disposed_by_name }}
                            <span v-if="selectedMedicine.disposed_by_role">
                                ({{ selectedMedicine.disposed_by_role.replace(/_/g, ' ') }})
                            </span>
                        </dd>
                    </div>
                </dl>
            </section>
        </div>
    </section>
</template>