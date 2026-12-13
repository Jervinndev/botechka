<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { Search, X } from '@lucide/vue'
import { getMyProfile } from '../../services/Authservices'
import {
    getAvailableRequestMedicines,
    getMyAnnualAllowance,
    submitMedicineRequest
} from '../../services/MedicineRequests'

const props = defineProps({
    IsOpen: Boolean,
    initialMedicineId: {
        type: String,
        default: ''
    }
})
const emit = defineEmits(['close', 'saved'])

const profile = ref(null)
const medicines = ref([])
const loading = ref(false)
const submitting = ref(false)
const errorMessage = ref('')
const selectedMedicineIds = ref([])
const quantities = ref({})
const medicineSearchQuery = ref('')
const allowance = ref({ limit: 20000, used: 0, remaining: 20000 })
const beneficiaryType = ref('Senior Citizen')
const pickupDate = ref('')
const pickupTime = ref('')
const purpose = ref('')
const prescriptionFile = ref(null)
const prescriptionPreview = ref(null)
const purposes = [
    'Fever',
    'Cough and colds',
    'Pain relief',
    'Hypertension',
    'Diabetes',
    'Vitamin supplementation',
    'Other'
]

const todayDateString = computed(() => {
    const now = new Date()
    const year = now.getFullYear()
    const month = String(now.getMonth() + 1).padStart(2, '0')
    const day = String(now.getDate()).padStart(2, '0')
    return `${year}-${month}-${day}`
})

const selectedMedicines = computed(() => medicines.value
    .filter((medicine) => selectedMedicineIds.value.includes(medicine.id))
    .map((medicine) => ({
        ...medicine,
        requestedQuantity: Number(quantities.value[medicine.id]) || 1
    })))
const requestTotal = computed(() => selectedMedicines.value.reduce(
    (total, medicine) => total + Number(medicine.price || 0) * medicine.requestedQuantity,
    0
))
const filteredMedicines = computed(() => {
    const query = medicineSearchQuery.value.trim().toLowerCase()
    if (!query) return medicines.value

    return medicines.value.filter((medicine) => [
        medicine.medicine_name,
        medicine.generic_name,
        medicine.dosage,
        medicine.category,
        medicine.medicine_category
    ].some((value) => String(value ?? '').toLowerCase().includes(query)))
})
const dispensableBudget = computed(() => Number(allowance.value.dispensable ?? allowance.value.remaining ?? 0))

watch(() => props.IsOpen, async (isOpen) => {
    if (!isOpen) return

    loading.value = true
    errorMessage.value = ''
    medicineSearchQuery.value = ''
    pickupDate.value = ''
    pickupTime.value = ''

    try {
        const [profileResult, medicineData, allowanceData] = await Promise.all([
            getMyProfile(),
            getAvailableRequestMedicines(),
            getMyAnnualAllowance()
        ])
        if (!profileResult.success) throw new Error(profileResult.error)
        profile.value = profileResult.data
        medicines.value = medicineData
        allowance.value = allowanceData
        selectedMedicineIds.value = medicineData.some((medicine) => medicine.id === props.initialMedicineId)
            ? [props.initialMedicineId]
            : []
        quantities.value = Object.fromEntries(medicineData.map((medicine) => [medicine.id, 1]))
    } catch (error) {
        console.error('Failed to load medicine request form:', error)
        errorMessage.value = error.message || 'Unable to load the request form.'
    } finally {
        loading.value = false
    }
}, { immediate: true })

function handleFileUpload(event) {
    const file = event.target.files?.[0]
    if (file) {
        if (prescriptionPreview.value) URL.revokeObjectURL(prescriptionPreview.value)
        if (file.size > 5 * 1024 * 1024) {
            prescriptionFile.value = null
            prescriptionPreview.value = null
            errorMessage.value = 'The prescription file must be 5 MB or smaller.'
            event.target.value = ''
            return
        }

        const supportedTypes = ['application/pdf', 'image/jpeg', 'image/png', 'image/webp']
        if (!supportedTypes.includes(file.type)) {
            prescriptionFile.value = null
            prescriptionPreview.value = null
            errorMessage.value = 'Upload your prescription as a PDF, JPG, PNG, or WebP file.'
            event.target.value = ''
            return
        }

        errorMessage.value = ''
        prescriptionFile.value = file
        if (file.type.startsWith('image/')) {
            prescriptionPreview.value = URL.createObjectURL(file)
        } else {
            prescriptionPreview.value = null
        }
    }
}

function removeFile() {
    if (prescriptionPreview.value) URL.revokeObjectURL(prescriptionPreview.value)
    prescriptionFile.value = null
    prescriptionPreview.value = null
}

onBeforeUnmount(() => {
    if (prescriptionPreview.value) URL.revokeObjectURL(prescriptionPreview.value)
})

function closeModal() {
    if (submitting.value) return
    emit('close')
}

async function submitRequest() {
    errorMessage.value = ''

    if (!selectedMedicineIds.value.length) {
        errorMessage.value = 'Choose at least one available medicine.'
        return
    }
    if (selectedMedicines.value.some((medicine) => !Number.isInteger(medicine.requestedQuantity)
        || medicine.requestedQuantity < 1 || medicine.requestedQuantity > Number(medicine.quantity))) {
        errorMessage.value = 'Enter a valid quantity within the available stock for each selected medicine.'
        return
    }
    if (allowance.value.status === 'Not Eligible') {
        errorMessage.value = 'Your annual budget and outstanding balance limit have been reached.'
        return
    }
    if (requestTotal.value > dispensableBudget.value) {
        errorMessage.value = 'This request exceeds your remaining budget and allowable outstanding balance.'
        return
    }
    if (!pickupDate.value || !pickupTime.value) {
        errorMessage.value = 'Choose both your preferred pickup date and time.'
        return
    }
    if (pickupDate.value < todayDateString.value) {
        errorMessage.value = 'Pickup date cannot be in the past.'
        return
    }
    if (!prescriptionFile.value) {
        errorMessage.value = 'Upload your prescription before submitting.'
        return
    }

    submitting.value = true
    try {
        await submitMedicineRequest({
            items: selectedMedicines.value.map((medicine) => ({
                medicineId: medicine.id,
                quantity: medicine.requestedQuantity
            })),
            purpose: purpose.value,
            beneficiaryType: beneficiaryType.value,
            pickupDate: pickupDate.value,
            pickupTime: pickupTime.value,
            prescriptionFile: prescriptionFile.value
        })

        removeFile()
        selectedMedicineIds.value = []
        quantities.value = {}
        pickupDate.value = ''
        pickupTime.value = ''
        purpose.value = ''
        emit('saved')
    } catch (error) {
        console.error('Failed to submit medicine request:', error)
        errorMessage.value = error.message || 'Unable to submit your request.'
    } finally {
        submitting.value = false
    }
}
</script>

<template>
    <div v-if="IsOpen" class="fixed inset-0 z-[200] flex items-center justify-center bg-black/40 p-4 font-inter">
        <form @submit.prevent="submitRequest"
            class="bg-white rounded-2xl max-w-lg w-full p-6 shadow-xl relative overflow-hidden flex flex-col max-h-[90vh]">

            <!-- Modal Header -->
            <div class="flex justify-between items-start pb-3 border-b border-gray-100">
                <div>
                    <h2 class="text-xl font-bold text-gray-900 tracking-tight">Request Medicine</h2>
                    <p class="text-xs text-gray-400 mt-0.5">Fill out the details for your medicine request</p>
                </div>
                <button type="button" @click="closeModal"
                    class="text-gray-400 hover:text-gray-600 p-1.5 rounded-full hover:bg-gray-100 transition-colors">
                    &times;
                </button>
            </div>

            <!-- Form Body -->
            <div class="py-3 px-1 space-y-4 overflow-y-auto flex-1">
                <p v-if="errorMessage" class="rounded-lg bg-red-50 px-3 py-2 text-xs text-red-700" role="alert">
                    {{ errorMessage }}
                </p>

                <!-- Beneficiary Name -->
                <div class="space-y-1.5">
                    <label class="text-xs font-semibold text-gray-700">Full Name <span
                            class="text-red-500">*</span></label>
                    <input :value="[profile?.fname, profile?.mname, profile?.lname].filter(Boolean).join(' ')"
                        type="text" readonly tabindex="-1" placeholder="Loading your profile..."
                        class="w-full bg-slate-100 text-xs font-medium text-slate-700 placeholder-gray-400 px-4 py-3 rounded-xl border border-slate-200 cursor-default select-none focus:outline-none" />
                </div>

                <!-- Beneficiary Type -->
                <div class="grid grid-cols-2 gap-3">
                    <div class="space-y-1.5">
                        <label class="text-xs font-semibold text-gray-700">Beneficiary Type</label>
                        <input :value="beneficiaryType || '—'"
                            type="text" readonly tabindex="-1"
                            class="w-full bg-slate-100 text-xs font-medium text-slate-700 px-3 py-3 rounded-xl border border-slate-200 cursor-default select-none focus:outline-none" />
                    </div>
                </div>

                <!-- Medicine Name Selection -->
                <div class="space-y-1.5">
                    <label class="text-xs font-semibold text-gray-700">Select Medicines <span
                            class="text-red-500">*</span></label>
                    <div class="relative">
                        <Search :size="15" class="absolute left-3 top-1/2 -translate-y-1/2 text-gray-400" />
                        <input v-model="medicineSearchQuery" type="search"
                            placeholder="Search by name, generic name, dosage, or category"
                            aria-label="Search available medicines"
                            class="w-full rounded-xl border border-gray-200 bg-white py-2.5 pl-9 pr-16 text-xs text-gray-800 placeholder:text-gray-400 focus:outline-none focus:ring-1 focus:ring-blue-500">
                        <button v-if="medicineSearchQuery.trim()" type="button"
                            @click="medicineSearchQuery = ''"
                            class="absolute right-3 top-1/2 -translate-y-1/2 flex items-center gap-1 text-[11px] font-semibold text-blue-700 hover:text-blue-900">
                            <X :size="13" /> Clear
                        </button>
                    </div>
                    <div class="max-h-48 space-y-2 overflow-y-auto rounded-xl border border-gray-200 bg-gray-50 p-3">
                        <label v-for="medicine in filteredMedicines" :key="medicine.id"
                            class="flex items-center gap-3 rounded-lg bg-white p-2.5 text-xs">
                            <input v-model="selectedMedicineIds" type="checkbox" :value="medicine.id"
                                :disabled="loading || medicine.quantity <= 0" class="h-4 w-4 accent-blue-700">
                            <span class="min-w-0 flex-1">
                                <span class="block font-semibold text-gray-800">{{ medicine.medicine_name }} ({{
                                    medicine.dosage }} {{ medicine.unit }})</span>
                                <span class="text-gray-500">{{ medicine.quantity }} in stock · ₱{{ Number(medicine.price
                                    || 0).toFixed(2) }} per unit</span>
                            </span>
                            <input v-if="selectedMedicineIds.includes(medicine.id)"
                                v-model.number="quantities[medicine.id]" type="number" min="1" :max="medicine.quantity"
                                :aria-label="`Quantity for ${medicine.medicine_name}`"
                                class="w-20 rounded-lg border border-gray-200 px-2 py-1.5 text-center">
                        </label>
                        <p v-if="medicines.length && !filteredMedicines.length"
                            class="py-4 text-center text-xs text-gray-500">
                            No medicines match your search.
                        </p>
                    </div>
                    <div class="flex justify-between text-xs text-gray-600">
                        <span>Remaining budget: ₱{{ Number(allowance.remaining).toFixed(2) }}</span>
                        <span>Request total: ₱{{ requestTotal.toFixed(2) }}</span>
                    </div>
                    <p v-if="!loading && !medicines.length" class="text-[11px] text-gray-500">No medicines are currently
                        available.</p>
                </div>

                <!-- Preferred Pickup Date and Time -->
                <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
                    <div class="space-y-1.5">
                        <label for="pickupDateInput" class="text-xs font-semibold text-gray-700">
                            Pickup Date <span class="text-red-500">*</span>
                        </label>
                        <input id="pickupDateInput" v-model="pickupDate" type="date" :min="todayDateString" required
                            class="w-full bg-gray-50 text-xs text-gray-800 px-3 py-3 rounded-xl border border-gray-200 focus:outline-none focus:ring-1 focus:ring-blue-500" />
                    </div>
                    <div class="space-y-1.5">
                        <label for="pickupTimeInput" class="text-xs font-semibold text-gray-700">
                            Pickup Time <span class="text-red-500">*</span>
                        </label>
                        <input id="pickupTimeInput" v-model="pickupTime" type="time" required
                            class="w-full bg-gray-50 text-xs text-gray-800 px-3 py-3 rounded-xl border border-gray-200 focus:outline-none focus:ring-1 focus:ring-blue-500" />
                    </div>
                </div>

                <!-- Prescription Upload Section -->
                <div class="space-y-1.5">
                    <label class="text-xs font-semibold text-gray-700">
                        Upload Prescription (Reseta) <span class="text-red-500">*</span>
                    </label>

                    <!-- Kapag WALANG pang uploaded -->
                    <div v-if="!prescriptionFile">
                        <label for="prescriptionInput"
                            class="flex flex-col items-center justify-center p-4 border-2 border-dashed border-gray-200 rounded-xl cursor-pointer bg-gray-50 hover:bg-gray-100/80 transition-colors">
                            <div class="flex flex-col items-center justify-center pt-1 pb-1">
                                <svg xmlns="http://www.w3.org/2000/svg" class="w-7 h-7 text-blue-600 mb-1" fill="none"
                                    viewBox="0 0 24 24" stroke="currentColor">
                                    <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2"
                                        d="M4 16v1a3 3 0 003 3h10a3 3 0 003-3v-1m-4-8l-4-4m0 0L8 8m4-4v12" />
                                </svg>
                                <p class="text-xs font-semibold text-gray-700">Click to upload doctor's prescription</p>
                                <p class="text-[10px] text-gray-400 mt-0.5">PNG, JPG, WebP, or PDF (Max 5MB)</p>
                            </div>
                            <input id="prescriptionInput" type="file" class="hidden"
                                accept="image/jpeg,image/png,image/webp,application/pdf" @change="handleFileUpload" />
                        </label>
                    </div>

                    <!-- Kapag MAY uploaded file na -->
                    <div v-else
                        class="flex items-center justify-between p-3 bg-blue-50/60 border border-blue-200 rounded-xl">
                        <div class="flex items-center gap-3">
                            <!-- Image preview (kung picture) -->
                            <div v-if="prescriptionPreview"
                                class="w-10 h-10 rounded-lg bg-gray-200 overflow-hidden border shrink-0">
                                <img :src="prescriptionPreview" alt="Prescription" class="w-full h-full object-cover" />
                            </div>
                            <!-- PDF File Icon (kung document) -->
                            <div v-else
                                class="w-10 h-10 rounded-lg bg-blue-100 flex items-center justify-center shrink-0 text-blue-700 font-bold text-xs">
                                PDF
                            </div>

                            <div class="overflow-hidden">
                                <p class="text-xs font-bold text-gray-800 truncate max-w-[200px]">{{
                                    prescriptionFile.name }}</p>
                                <p class="text-[10px] text-gray-500">{{ (prescriptionFile.size / 1024 / 1024).toFixed(2)
                                    }} MB</p>
                            </div>
                        </div>

                        <button type="button" @click="removeFile"
                            class="text-xs text-red-500 hover:text-red-700 font-semibold px-2 py-1">
                            Remove
                        </button>
                    </div>
                </div>

                <!-- Purpose / Ailment -->
                <div class="space-y-1.5">
                    <label class="text-xs font-semibold text-gray-700">Purpose / Ailment  <span
                            class="text-red-500">* </span></label>
                    <select v-model="purpose" required
                        class="w-full bg-gray-50 text-xs text-gray-800 px-3 py-3 rounded-xl border border-gray-200 focus:outline-none focus:ring-1 focus:ring-blue-500">
                        <option value="" disabled>-- Select Purpose --</option>
                        <option v-for="item in purposes" :key="item" :value="item">{{ item }}</option>
                    </select>
                </div>

            </div>

            <!-- Modal Footer Actions -->
            <div class="flex items-center gap-3 pt-4 border-t border-gray-100">
                <button type="button" @click="closeModal"
                    class="flex-1 bg-gray-100 hover:bg-gray-200 text-gray-700 text-xs font-semibold py-3 rounded-xl transition-colors">
                    Cancel
                </button>
                <button type="submit" :disabled="submitting || loading"
                    class="flex-1 bg-blue-700 hover:bg-blue-800 text-white text-xs font-semibold py-3 rounded-xl transition-colors shadow-sm shadow-blue-200">
                    {{ submitting ? 'Submitting...' : 'Submit Request' }}
                </button>
            </div>

        </form>
    </div>
</template>