<script setup>
import { computed, ref, watch } from 'vue'
import { Image as ImageIcon, X } from '@lucide/vue'
import { getCategories, getDosages, getUnits } from '../../services/Fetches'
import { AddMedicine, updateMedicine } from '../../services/Medicines'
import { getSuppliers } from '../../services/Suppliers'
import { addDaysToDate, getEarlierDate, getLaterDate, getLocalDateString } from '../../utils/dates'

const props = defineProps({
    IsOpen: Boolean,
    medicine: {
        type: Object,
        default: null
    }
})
const emit = defineEmits(['close', 'saved'])

const Isloading = ref(false)
const isLoadingOptions = ref(false)
const errorMessage = ref('')
const categories = ref([])
const suppliers = ref([])
const dosages = ref([])
const units = ref([])
const selectedImage = ref(null)
const imagePreviewUrl = ref('')

const createDefaultForm = () => ({
    medicine_name: '',
    brand_name: '',
    medicine_id: `MED-${crypto.randomUUID().slice(0, 8).toUpperCase()}`,
    category: '',
    quantity: 0,
    price: 0,
    restock_level: 10,
    dosage: '',
    unit: '',
    batch_number: '',
    supplier: '',
    manufacturing_date: '',
    expiration_date: ''
})

const formData = ref(createDefaultForm())
const originalTrackedValues = ref({ price: 0, quantity: 0 })
const isUpdateConfirmationOpen = ref(false)

function hasNumericValueChanged(value, originalValue) {
    const enteredValue = String(value ?? '').trim()
    return enteredValue === '' || Number(enteredValue) !== originalValue
}

function formatPrice(value) {
    const enteredValue = String(value ?? '').trim()
    if (!enteredValue) return '—'
    const price = Number(enteredValue)
    return Number.isFinite(price) ? `₱${price.toFixed(2)}` : enteredValue
}

const isPriceModified = computed(() =>
    Boolean(props.medicine) &&
    hasNumericValueChanged(formData.value.price, originalTrackedValues.value.price)
)
const isQuantityModified = computed(() =>
    Boolean(props.medicine) &&
    hasNumericValueChanged(formData.value.quantity, originalTrackedValues.value.quantity)
)
const hasTrackedChanges = computed(() => isPriceModified.value || isQuantityModified.value)
const trackedChanges = computed(() => {
    const changes = []
    if (isPriceModified.value) {
        changes.push({
            field: 'Price per unit',
            original: formatPrice(originalTrackedValues.value.price),
            updated: formatPrice(formData.value.price)
        })
    }
    if (isQuantityModified.value) {
        changes.push({
            field: 'Quantity',
            original: String(originalTrackedValues.value.quantity),
            updated: String(formData.value.quantity ?? '').trim() || '—'
        })
    }
    return changes
})

const today = getLocalDateString()
const manufacturingDateMax = computed(() =>
    getEarlierDate(today, addDaysToDate(formData.value.expiration_date, -1))
)
const expirationDateMin = computed(() =>
    getLaterDate(addDaysToDate(today, 1), addDaysToDate(formData.value.manufacturing_date, 1))
)

async function fetchFormOptions() {
    isLoadingOptions.value = true
    const errors = []

    const [categoriesRes, dosagesRes, unitsRes, suppliersRes] = await Promise.allSettled([
        getCategories(),
        getDosages(),
        getUnits(),
        getSuppliers()
    ])

    if (categoriesRes.status === 'fulfilled') {
        categories.value = categoriesRes.value ?? []
    } else {
        console.error('Failed to load medicine categories:', categoriesRes.reason)
        categories.value = []
        errors.push('categories')
    }

    if (dosagesRes.status === 'fulfilled') {
        dosages.value = dosagesRes.value ?? []
    } else {
        console.error('Failed to load dosages:', dosagesRes.reason)
        dosages.value = []
        errors.push('dosages')
    }

    if (unitsRes.status === 'fulfilled') {
        units.value = unitsRes.value ?? []
    } else {
        console.error('Failed to load units:', unitsRes.reason)
        units.value = []
        errors.push('units')
    }

    if (suppliersRes.status === 'fulfilled') {
        suppliers.value = suppliersRes.value ?? []
    } else {
        console.error('Failed to load suppliers:', suppliersRes.reason)
        suppliers.value = []
        errors.push('suppliers')
    }

    if (errors.length > 0) {
        errorMessage.value = `Failed to load ${errors.join(', ')}.`
    }

    isLoadingOptions.value = false
}

function resetForm() {
    formData.value = createDefaultForm()
    originalTrackedValues.value = { price: 0, quantity: 0 }
    isUpdateConfirmationOpen.value = false
    selectedImage.value = null
    if (imagePreviewUrl.value) URL.revokeObjectURL(imagePreviewUrl.value)
    imagePreviewUrl.value = ''
    errorMessage.value = ''
}

function handleImageSelected(event) {
    const file = event.target.files?.[0]
    if (!file) return

    const supportedTypes = ['image/jpeg', 'image/png', 'image/webp']
    if (!supportedTypes.includes(file.type)) {
        errorMessage.value = 'Choose a JPG, PNG, or WebP image.'
        event.target.value = ''
        return
    }
    if (file.size > 2 * 1024 * 1024) {
        errorMessage.value = 'Image must be 2 MB or smaller.'
        event.target.value = ''
        return
    }

    if (imagePreviewUrl.value) URL.revokeObjectURL(imagePreviewUrl.value)
    selectedImage.value = file
    imagePreviewUrl.value = URL.createObjectURL(file)
    errorMessage.value = ''
}

watch(() => [props.IsOpen, props.medicine], ([isOpen, medicine]) => {
    if (!isOpen) return
    if (imagePreviewUrl.value) URL.revokeObjectURL(imagePreviewUrl.value)
    imagePreviewUrl.value = ''
    selectedImage.value = null

    if (medicine) {
        originalTrackedValues.value = {
            price: Number(medicine.price) || 0,
            quantity: Number(medicine.quantity) || 0
        }
        isUpdateConfirmationOpen.value = false
        formData.value = {
            ...createDefaultForm(),
            ...medicine,
            quantity: Number(medicine.quantity) || 0,
            price: Number(medicine.price) || 0,
            restock_level: Number(medicine.restock_level) || 0
        }
        errorMessage.value = ''
    } else {
        originalTrackedValues.value = { price: 0, quantity: 0 }
        resetForm()
    }

    fetchFormOptions()
})

function closeModal() {
    resetForm()
    emit('close')
}

async function saveMedicine(confirmedChanges = false) {
    errorMessage.value = ''

    try {
        const payload = {
            medicine_name: formData.value.medicine_name.trim(),
            brand_name: formData.value.brand_name.trim() || null,
            medicine_id: formData.value.medicine_id,
            category: formData.value.category,
            quantity: Number(formData.value.quantity),
            price: Number(formData.value.price),
            restock_level: Number(formData.value.restock_level),
            dosage: String(formData.value.dosage || '').trim(),
            unit: String(formData.value.unit || '').trim(),
            batch_number: formData.value.batch_number.trim(),
            supplier: formData.value.supplier.trim(),
            manufacturing_date: formData.value.manufacturing_date,
            expiration_date: formData.value.expiration_date
        }

        if (
            !payload.medicine_name ||
            !payload.category ||
            !payload.dosage ||
            !payload.unit ||
            !payload.batch_number ||
            !payload.supplier ||
            !payload.manufacturing_date ||
            !payload.expiration_date
        ) {
            throw new Error('Please fill in all required fields.')
        }

        if (Number(payload.quantity) < 0) {
            throw new Error('Quantity cannot be negative.')
        }

        if (payload.manufacturing_date > today) {
            throw new Error('Manufacturing date cannot be in the future.')
        }

        if (!props.medicine && payload.expiration_date <= today) {
            throw new Error('Expiration date must be in the future.')
        }

        if (payload.expiration_date <= payload.manufacturing_date) {
            throw new Error('Expiration date must be after the manufacturing date.')
        }

        if (props.medicine && hasTrackedChanges.value && !confirmedChanges) {
            isUpdateConfirmationOpen.value = true
            return
        }

        isUpdateConfirmationOpen.value = false
        Isloading.value = true
        const response = props.medicine
            ? await updateMedicine(props.medicine.id, payload, selectedImage.value)
            : await AddMedicine(payload, selectedImage.value)

        if (response.error) {
            throw response.error
        }

        const savedMedicine = response.data?.[0] ?? payload
        console.log('Medicine successfully saved:', savedMedicine)

        emit('saved', savedMedicine)
        resetForm()
        emit('close')
    } catch (error) {
        console.error('Failed to save medicine:', error)
        errorMessage.value = error instanceof Error ? error.message : 'Failed to save medicine.'
    } finally {
        Isloading.value = false
    }
}
</script>

<template>
    <Transition enter-active-class="transition duration-200 ease-out" enter-from-class="opacity-0 -translate-y-2"
        enter-to-class="opacity-100 translate-y-0" leave-active-class="transition duration-150 ease-in"
        leave-from-class="opacity-100 translate-y-0" leave-to-class="opacity-0 -translate-y-2">
        <section v-if="IsOpen"
            class="fixed inset-0 z-50 flex h-full w-full items-center justify-center overflow-y-auto bg-black/40 p-4">
            <div
                class="max-h-[calc(100vh-2rem)] w-full max-w-2xl overflow-y-auto rounded-xl bg-white p-6 font-inter shadow-xl">
                <form @submit.prevent="saveMedicine">
                    <div class="flex justify-between items-start">
                        <div>
                            <div class="flex flex-wrap items-center gap-2">
                                <h1 class="mt-2 font-inter text-2xl font-bold text-[#404040]">
                                    {{ props.medicine ? 'Edit Medicine' : 'Add New Medicine' }}
                                </h1>
                            </div>
                            <p class="font-inter text-sm font-medium text-[#808080]">
                                {{ props.medicine ? 'Update medicine information.' : 'Add a new medicine to your inventory.' }}
                            </p>
                        </div>
                        <X class="cursor-pointer text-gray-400 hover:text-[#404040]" @click="closeModal" />
                    </div>

                    <div v-if="errorMessage" class="mt-4 rounded-lg bg-red-50 p-2 text-sm text-red-600">
                        {{ errorMessage }}
                    </div>

                    <div class="mt-6 grid grid-cols-1 gap-6">
                        <div class="flex items-center gap-3">
                            <img v-if="imagePreviewUrl || props.medicine?.image_url"
                                :src="imagePreviewUrl || props.medicine.image_url" alt="Medicine image preview"
                                class="h-20 w-20 rounded-lg object-cover">
                            <div v-else
                                class="flex h-20 w-20 items-center justify-center rounded-lg bg-gray-100 text-gray-400">
                                <ImageIcon :size="28" />
                            </div>
                            <div>
                                <label for="imageInput"
                                    class="cursor-pointer rounded-xl bg-blue-700 px-4 py-2 text-white hover:bg-blue-800">
                                    {{ selectedImage || props.medicine?.image_url ? 'Change Image' : 'Upload Image' }}
                                </label>
                                <input type="file" class="hidden" id="imageInput"
                                    accept="image/jpeg,image/png,image/webp" @change="handleImageSelected">
                                <p class="mt-2 text-xs text-gray-500">JPG, PNG, or WebP · max 2 MB</p>
                            </div>
                        </div>

                        <div class="grid gap-2">
                            <h1 class="font-inter text-lg font-semibold text-[#404040]">Identity</h1>
                            <div class="mt-2 grid grid-cols-1 gap-3 sm:grid-cols-2">
                                <div class="grid gap-1">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Medicine name <span
                                            class="text-red-500">*</span></label>
                                    <input type="text" v-model="formData.medicine_name"
                                        class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 placeholder:opacity-50 focus:outline-none focus:ring-2 focus:ring-blue-700"
                                        placeholder="e.g. Biogesic" required>
                                </div>
                                <div class="grid gap-1">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Brand name</label>
                                    <input type="text" v-model="formData.brand_name"
                                        class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 placeholder:opacity-50 focus:outline-none focus:ring-2 focus:ring-blue-700"
                                        placeholder="e.g. Biogesic">
                                </div>
                                <div class="grid gap-1">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Medicine ID (Auto)</label>
                                    <input type="text" v-model="formData.medicine_id" readonly
                                        class="w-full cursor-not-allowed rounded-lg border border-gray-200 bg-gray-100 p-2 text-slate-600">
                                </div>
                                <div class="grid gap-1 sm:col-span-2">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Category <span
                                            class="text-red-500">*</span></label>
                                    <select v-model="formData.category"
                                        class="w-full cursor-pointer rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                                        required>
                                        <option value="">-- Select Category --</option>
                                        <option v-for="category in categories" :key="category.category_id"
                                            :value="category.category_name">
                                            {{ category.category_name }}
                                        </option>
                                    </select>
                                    <p v-if="!isLoadingOptions && categories.length === 0" class="text-xs text-gray-500">
                                        No categories found. Add a category first.
                                    </p>
                                </div>
                            </div>
                        </div>

                        <div class="grid gap-2">
                            <h1 class="font-inter text-lg font-semibold text-[#404040]">Stock</h1>
                            <div class="mt-2 grid grid-cols-1 gap-3 sm:grid-cols-3">
                                <div class="grid gap-1">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Quantity <span
                                            class="text-red-500">*</span>
                                        <span v-if="isQuantityModified"
                                            class="ml-1 inline-flex rounded-full bg-amber-50 px-2 py-0.5 text-[10px] font-medium text-amber-700">
                                            Modified
                                        </span>
                                    </label>
                                    <input type="number" v-model="formData.quantity"
                                        class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 placeholder:opacity-50 focus:outline-none focus:ring-2 focus:ring-blue-700"
                                        placeholder="e.g. 100" min="0" required>
                                </div>
                                <div class="grid gap-1">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Price per unit (₱) <span
                                            class="text-red-500">*</span>
                                        <span v-if="isPriceModified"
                                            class="ml-1 inline-flex rounded-full bg-amber-50 px-2 py-0.5 text-[10px] font-medium text-amber-700">
                                            Modified
                                        </span>
                                    </label>
                                    <input type="number" v-model.number="formData.price" min="0" step="0.01"
                                        class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                                        required>
                                </div>
                                <div class="grid gap-1">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Restock level <span
                                            class="text-red-500">*</span></label>
                                    <input type="number" v-model.number="formData.restock_level" min="0" step="1"
                                        class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                                        required>
                                </div>
                                <div class="grid gap-1">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Dosage <span
                                            class="text-red-500">*</span></label>
                                    <select v-model="formData.dosage"
                                        class="w-full cursor-pointer rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                                        :disabled="isLoadingOptions" required>
                                        <option value="">
                                            {{ isLoadingOptions ? 'Loading dosages...' : '-- Select Dosage --' }}
                                        </option>
                                        <option v-if="formData.dosage && !dosages.some(d => d.name === formData.dosage)"
                                            :value="formData.dosage">
                                            {{ formData.dosage }} (current)
                                        </option>
                                        <option v-for="dosage in dosages" :key="dosage.id" :value="dosage.name">
                                            {{ dosage.name }}
                                        </option>
                                    </select>
                                    <p v-if="!isLoadingOptions && dosages.length === 0" class="text-xs text-gray-500">
                                        No dosages found.
                                    </p>
                                </div>
                                <div class="grid gap-1">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Unit <span
                                            class="text-red-500">*</span></label>
                                    <select v-model="formData.unit"
                                        class="w-full cursor-pointer rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                                        :disabled="isLoadingOptions" required>
                                        <option value="">
                                            {{ isLoadingOptions ? 'Loading units...' : '-- Select Unit --' }}
                                        </option>
                                        <option v-if="formData.unit && !units.some(u => u.name === formData.unit)"
                                            :value="formData.unit">
                                            {{ formData.unit }} (current)
                                        </option>
                                        <option v-for="unit in units" :key="unit.id" :value="unit.name">
                                            {{ unit.name }}
                                        </option>
                                    </select>
                                    <p v-if="!isLoadingOptions && units.length === 0" class="text-xs text-gray-500">
                                        No units found.
                                    </p>
                                </div>
                            </div>
                        </div>

                        <div class="grid gap-2">
                            <h1 class="font-inter text-lg font-semibold text-[#404040]">Batch and Supplier</h1>
                            <div class="mt-2 grid grid-cols-1 gap-3 sm:grid-cols-2">
                                <div class="grid gap-1">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Batch number <span
                                            class="text-red-500">*</span></label>
                                    <input type="text" v-model="formData.batch_number"
                                        class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 uppercase placeholder:opacity-50 focus:outline-none focus:ring-2 focus:ring-blue-700"
                                        placeholder="e.g. BATCH-A1" required>
                                </div>
                                <div class="grid gap-1">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Supplier <span
                                            class="text-red-500">*</span></label>
                                    <select v-model="formData.supplier"
                                        class="w-full cursor-pointer rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                                        required>
                                        <option value="">-- Select Supplier --</option>
                                        <option v-if="formData.supplier && !suppliers.some(supplier => supplier.company_name === formData.supplier)"
                                            :value="formData.supplier">
                                            {{ formData.supplier }} (current supplier)
                                        </option>
                                        <option v-for="supplier in suppliers" :key="supplier.id"
                                            :value="supplier.company_name">
                                            {{ supplier.company_name }}
                                        </option>
                                    </select>
                                    <p v-if="!isLoadingOptions && suppliers.length === 0 && !formData.supplier"
                                        class="text-xs text-gray-500">
                                        No active suppliers found. Add a supplier first.
                                    </p>
                                </div>
                            </div>
                        </div>

                        <div class="grid gap-2">
                            <h1 class="font-inter text-lg font-semibold text-[#404040]">Dates</h1>
                            <div class="mt-2 grid grid-cols-1 gap-3 sm:grid-cols-2">
                                <div class="grid gap-1">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Manufacturing Date
                                        <span class="text-red-500">*</span></label>
                                    <input type="date" v-model="formData.manufacturing_date" :max="manufacturingDateMax"
                                        class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                                        required>
                                </div>
                                <div class="grid gap-1">
                                    <label class="font-inter text-sm font-medium text-[#404040]">Expiration date <span
                                            class="text-red-500">*</span></label>
                                    <input type="date" v-model="formData.expiration_date" :min="expirationDateMin"
                                        class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                                        required>
                                </div>
                            </div>
                        </div>
                    </div>

                    <div class="mt-6 flex items-center justify-end gap-2">
                        <button type="button" @click="closeModal"
                            class="cursor-pointer rounded-xl bg-gray-100 p-2 px-4 text-[#404040] transition hover:bg-gray-200">Cancel</button>
                        <button type="submit"
                            class="cursor-pointer rounded-xl bg-blue-700 p-2 px-5 text-white transition hover:bg-blue-800 disabled:cursor-not-allowed disabled:opacity-60"
                            :disabled="Isloading">
                            <span v-if="Isloading">Saving...</span>
                            <span v-else>{{ props.medicine ? 'Save Changes' : 'Save Medicine' }}</span>
                        </button>
                    </div>
                </form>
            </div>
        </section>
    </Transition>

    <Transition enter-active-class="transition duration-150 ease-out" enter-from-class="opacity-0"
        enter-to-class="opacity-100" leave-active-class="transition duration-100 ease-in" leave-to-class="opacity-0">
        <section v-if="isUpdateConfirmationOpen" role="dialog" aria-modal="true"
            aria-labelledby="confirm-medicine-update-title"
            class="fixed inset-0 z-[60] flex items-center justify-center bg-black/50 p-4">
            <div class="w-full max-w-md rounded-xl bg-white p-6 font-inter shadow-xl">
                <h2 id="confirm-medicine-update-title" class="text-lg font-semibold text-gray-800">
                    Confirm medicine update
                </h2>
                <p class="mt-1 text-sm text-gray-500">Review the changed values before saving.</p>

                <div class="mt-4 rounded-lg border border-gray-100 bg-gray-50 p-3">
                    <p class="text-xs font-medium text-gray-500">Medicine</p>
                    <p class="mt-1 font-medium text-gray-800">{{ formData.medicine_name }}</p>
                </div>

                <div class="mt-3 divide-y divide-gray-100 rounded-lg border border-gray-100">
                    <div v-for="change in trackedChanges" :key="change.field" class="p-3">
                        <p class="text-sm font-medium text-gray-800">{{ change.field }}</p>
                        <div class="mt-2 grid grid-cols-2 gap-3 text-sm">
                            <div>
                                <p class="text-xs text-gray-500">Original</p>
                                <p class="mt-0.5 font-medium text-gray-700">{{ change.original }}</p>
                            </div>
                            <div>
                                <p class="text-xs text-gray-500">Updated</p>
                                <p class="mt-0.5 font-medium text-gray-700">{{ change.updated }}</p>
                            </div>
                        </div>
                    </div>
                </div>

                <div class="mt-5 flex justify-end gap-2">
                    <button type="button" @click="isUpdateConfirmationOpen = false"
                        class="rounded-lg bg-gray-100 px-4 py-2 text-sm font-medium text-gray-700 transition hover:bg-gray-200">
                        Cancel
                    </button>
                    <button type="button" @click="saveMedicine(true)" :disabled="Isloading"
                        class="rounded-lg bg-blue-700 px-4 py-2 text-sm font-medium text-white transition hover:bg-blue-800 disabled:cursor-not-allowed disabled:opacity-50">
                        Confirm Update
                    </button>
                </div>
            </div>
        </section>
    </Transition>
</template>