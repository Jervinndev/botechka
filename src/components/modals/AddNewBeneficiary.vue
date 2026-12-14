<script setup>
import { computed, reactive, ref, watch } from 'vue'
import { X } from '@lucide/vue'
import { addBeneficiary, updateBeneficiary } from '../../services/Beneficiaries'
import { calculateAge, getLocalDateString } from '../../utils/dates'

const props = defineProps({
  IsOpen: Boolean,
  beneficiary: {
    type: Object,
    default: null
  }
})

const emit = defineEmits(['close', 'saved'])

const MAX_CODE_ATTEMPTS = 3

const isSaving = ref(false)
const errorMessage = ref('')

const form = reactive({})
const age = computed(() => calculateAge(form.birth_date))

// Gumagawa ng code na kapareho ng format ng database: BEN-XXXXXXXX
function generateBeneficiaryCode() {
  const bytes = new Uint8Array(4)
  crypto.getRandomValues(bytes)

  const hex = Array.from(bytes, (byte) => byte.toString(16).padStart(2, '0'))
    .join('')
    .toUpperCase()

  return `BEN-${hex}`
}

function isDuplicateCodeError(error) {
  return (
    error?.code === '23505' &&
    String(error?.message || '').includes('beneficiaries_code_unique')
  )
}

function resetForm() {
  Object.assign(form, {
    beneficiary_code: generateBeneficiaryCode(),
    beneficiary_type: 'Regular',
    first_name: '',
    middle_name: '',
    last_name: '',
    suffix: '',
    birth_date: '',
    sex: '',
    contact_number: '',
    address: '',
    barangay: '',
    registration_date: getLocalDateString(),
    status: 'Active',
    eligibility: 'Pending'
  })

  errorMessage.value = ''
}

watch(
  () => [props.IsOpen, props.beneficiary],
  ([isOpen, beneficiary]) => {
    if (!isOpen) return

    resetForm()

    // Edit mode: ang totoong code ng beneficiary ang ipapakita
    if (beneficiary) {
      Object.assign(form, {
        ...beneficiary,
        beneficiary_code: beneficiary.beneficiary_code || '',
        first_name: beneficiary.first_name || '',
        middle_name: beneficiary.middle_name || '',
        last_name: beneficiary.last_name || '',
        suffix: beneficiary.suffix || '',
        birth_date: beneficiary.birth_date || '',
        sex: beneficiary.sex || '',
        contact_number: beneficiary.contact_number || '',
        address: beneficiary.address || '',
        barangay: beneficiary.barangay || '',
        registration_date:
          beneficiary.registration_date || getLocalDateString()
      })
    }
  }
)

async function saveBeneficiary() {
  const firstName = (form.first_name || '').trim()
  const lastName = (form.last_name || '').trim()
  const missingFields = []

  if (!firstName) missingFields.push('First name')
  if (!lastName) missingFields.push('Last name')
  if (!form.beneficiary_type) missingFields.push('Beneficiary type')
  if (!form.registration_date) missingFields.push('Registration date')

  if (missingFields.length) {
    errorMessage.value = `Please complete the required field${missingFields.length > 1 ? 's' : ''}: ${missingFields.join(', ')}.`
    return
  }

  if (form.birth_date && age.value === null) {
    errorMessage.value = 'Enter a valid birth date that is not in the future.'
    return
  }

  isSaving.value = true
  errorMessage.value = ''

  try {
    const payload = {
      beneficiary_type: form.beneficiary_type,
      first_name: firstName,
      middle_name: (form.middle_name || '').trim(),
      last_name: lastName,
      suffix: form.suffix || null,
      birth_date: form.birth_date || null,
      sex: form.sex || null,
      registration_date: form.registration_date,
      contact_number: (form.contact_number || '').trim() || null,
      address: (form.address || '').trim() || null,
      barangay: (form.barangay || '').trim() || null
    }

    let result

    if (props.beneficiary) {
      // Edit: hindi isinasama ang beneficiary_code, hindi ito puwedeng baguhin
      result = await updateBeneficiary(
        props.beneficiary.beneficiary_id,
        payload
      )
    } else {
      // Add: ipinapadala ang code na nakikita sa form.
      // Kung may duplicate (napakabihira), gagawa ng bago at susubukan ulit.
      payload.beneficiary_code = form.beneficiary_code

      for (let attempt = 1; attempt <= MAX_CODE_ATTEMPTS; attempt++) {
        result = await addBeneficiary(payload)

        if (!isDuplicateCodeError(result.error)) break

        form.beneficiary_code = generateBeneficiaryCode()
        payload.beneficiary_code = form.beneficiary_code
      }
    }

    if (result.error) {
      throw result.error
    }

    emit('saved', result.data)
    emit('close')
  } catch (error) {
    console.error('Error saving beneficiary:', error)

    errorMessage.value =
      error.message || 'Hindi na-save ang beneficiary. Subukan ulit.'
  } finally {
    isSaving.value = false
  }
}
</script>

<template>
  <Transition
    enter-active-class="transition duration-200 ease-out"
    enter-from-class="opacity-0 -translate-y-2"
    enter-to-class="opacity-100 translate-y-0"
    leave-active-class="transition duration-150 ease-in"
    leave-from-class="opacity-100 translate-y-0"
    leave-to-class="opacity-0 -translate-y-2"
  >
    <section
      v-if="IsOpen"
      class="fixed inset-0 z-50 flex h-full w-full items-center justify-center bg-black/40 p-4"
    >
      <form
        novalidate
        @submit.prevent="saveBeneficiary"
        class="max-h-[calc(100vh-2rem)] w-full max-w-2xl overflow-y-auto rounded-xl bg-white p-6 font-inter shadow-xl"
      >
        <!-- Header -->
        <div class="flex items-start justify-between">
          <div>
            <h1 class="font-inter text-2xl font-bold text-[#404040]">
              {{ props.beneficiary ? 'Edit Beneficiary' : 'Add New Beneficiary' }}
            </h1>

            <p class="font-inter text-sm font-medium text-[#808080]">
              Register a beneficiary in your records.
            </p>
          </div>

          <button
            type="button"
            aria-label="Close"
            class="text-gray-400 transition hover:text-[#404040]"
            @click="emit('close')"
          >
            <X :size="22" />
          </button>
        </div>

        <div class="mt-6 grid grid-cols-1 gap-6">

          <!-- Identity -->
          <section class="grid gap-2">
            <h2 class="font-inter text-lg font-semibold text-[#404040]">
              Identity
            </h2>

            <div class="mt-2 grid grid-cols-1 gap-3 sm:grid-cols-2">
              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  First name <span aria-hidden="true" class="text-red-500">*</span>
                </label>

                <input
                  v-model="form.first_name"
                  type="text"
                  placeholder="e.g. Juan"
                  required
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                >
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Middle name
                </label>

                <input
                  v-model="form.middle_name"
                  type="text"
                  placeholder="Middle name"
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                >
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Last name <span aria-hidden="true" class="text-red-500">*</span>
                </label>

                <input
                  v-model="form.last_name"
                  type="text"
                  placeholder="e.g. Dela Cruz"
                  required
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                >
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Suffix
                </label>

                <select
                  v-model="form.suffix"
                  class="w-full cursor-pointer rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                >
                  <option value="">None</option>
                  <option>Jr.</option>
                  <option>Sr.</option>
                  <option>III</option>
                </select>
              </div>

              <!-- Beneficiary code: automatic at hindi puwedeng i-edit -->
              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Beneficiary code
                </label>

                <input
                  :value="form.beneficiary_code"
                  type="text"
                  readonly
                  tabindex="-1"
                  aria-readonly="true"
                  class="w-full rounded-lg border border-gray-200 bg-gray-100 p-2 font-mono text-slate-600"
                >
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Beneficiary type <span aria-hidden="true" class="text-red-500">*</span>
                </label>

                <select
                  v-model="form.beneficiary_type"
                  required
                  class="w-full cursor-pointer rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                >
                  <option>Regular</option>
                  <option>Senior</option>
                  <option>PWD</option>
                  <option>Minor</option>
                </select>
              </div>
            </div>
          </section>

          <!-- Personal Details -->
          <section class="grid gap-2 border-t border-gray-100 pt-5">
            <h2 class="font-inter text-lg font-semibold text-[#404040]">
              Personal Details
            </h2>

            <div class="mt-2 grid grid-cols-1 gap-3 sm:grid-cols-3">
              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Sex
                </label>

                <select
                  v-model="form.sex"
                  class="w-full cursor-pointer rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                >
                  <option value="">Select sex</option>
                  <option>Male</option>
                  <option>Female</option>
                </select>
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Birth date
                </label>

                <input
                  v-model="form.birth_date"
                  type="date"
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                >
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Age
                </label>

                <input
                  :value="age ?? ''"
                  type="number"
                  readonly
                  placeholder="—"
                  class="w-full rounded-lg border border-gray-200 bg-gray-100 p-2 text-slate-600"
                >
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Registration date <span aria-hidden="true" class="text-red-500">*</span>
                </label>

                <input
                  v-model="form.registration_date"
                  type="date"
                  required
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                >
              </div>
            </div>
          </section>

          <!-- Contact and Location -->
          <section class="grid gap-2 border-t border-gray-100 pt-5">
            <h2 class="font-inter text-lg font-semibold text-[#404040]">
              Contact and Location
            </h2>

            <div class="mt-2 grid grid-cols-1 gap-3">
              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Address
                </label>

                <textarea
                  v-model="form.address"
                  rows="2"
                  placeholder="House number, street, and subdivision"
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                ></textarea>
              </div>
            </div>

            <div class="mt-1 grid grid-cols-1 gap-3 sm:grid-cols-2">
              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Barangay
                </label>

                <input
                  v-model="form.barangay"
                  type="text"
                  placeholder="Barangay"
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                >
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Contact number
                </label>

                <input
                  v-model="form.contact_number"
                  type="tel"
                  placeholder="e.g. 09XXXXXXXXX"
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"
                >
              </div>
            </div>
          </section>

        </div>

        <!-- Error Message -->
        <p
          v-if="errorMessage"
          role="alert"
          class="mt-4 text-sm text-red-600"
        >
          {{ errorMessage }}
        </p>

        <!-- Footer -->
        <div
          class="mt-6 flex flex-col-reverse justify-end gap-3 border-t border-gray-100 pt-4 sm:flex-row"
        >
          <button
            type="button"
            :disabled="isSaving"
            class="rounded-lg border border-gray-200 px-5 py-2.5 text-sm font-medium text-gray-600 transition hover:bg-gray-50"
            @click="emit('close')"
          >
            Cancel
          </button>

          <button
            type="submit"
            :disabled="isSaving"
            class="rounded-lg bg-blue-700 px-5 py-2.5 text-sm font-semibold text-white transition hover:bg-blue-800 disabled:cursor-not-allowed disabled:opacity-60"
          >
            {{
              isSaving
                ? 'Saving...'
                : props.beneficiary
                  ? 'Save Changes'
                  : 'Save Beneficiary'
            }}
          </button>
        </div>
      </form>
    </section>
  </Transition>
</template>