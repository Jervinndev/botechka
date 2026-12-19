<script setup>
import { computed, reactive, ref, watch } from 'vue'
import { Eye, EyeOff, X } from '@lucide/vue'
import { addBeneficiary, updateBeneficiary } from '../../services/Beneficiaries'
import { calculateAge, getLocalDateString } from '../../utils/dates'
import { supabase } from '../../supabase/supabase'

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
const showPassword = ref(false)
const showConfirmPassword = ref(false)

const form = reactive({})
const age = computed(() => calculateAge(form.birth_date))

// Required lang ang email/password sa Add, o sa Edit ng beneficiary na wala pang account.
const needsCredentials = computed(
  () => !props.beneficiary || !props.beneficiary.account_user_id
)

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

function generatePassword() {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'
  const bytes = crypto.getRandomValues(new Uint8Array(12))
  form.password = `Bt!${Array.from(bytes, byte => alphabet[byte % alphabet.length]).join('')}`
  form.password_confirmation = form.password
  showPassword.value = true
  showConfirmPassword.value = true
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
    eligibility: 'Pending',
    email: '',
    password: '',
    password_confirmation: ''
  })

  showPassword.value = false
  showConfirmPassword.value = false
  errorMessage.value = ''
}

// Nakatingin lang sa pagbukas at sa beneficiary_id, para hindi mabura ang tina-type
// kapag may silent refresh sa listahan.
watch(
  () => [props.IsOpen, props.beneficiary?.beneficiary_id],
  ([isOpen]) => {
    if (!isOpen) return

    resetForm()

    const beneficiary = props.beneficiary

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
          beneficiary.registration_date || getLocalDateString(),
        email: beneficiary.account_email || '',
        password: '',
        password_confirmation: ''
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
  if (needsCredentials.value && !String(form.email || '').trim()) missingFields.push('Email')
  if (needsCredentials.value && !String(form.password || '')) missingFields.push('Password')

  if (missingFields.length) {
    errorMessage.value = `Please complete the required field${missingFields.length > 1 ? 's' : ''}: ${missingFields.join(', ')}.`
    return
  }

  if (form.birth_date && age.value === null) {
    errorMessage.value = 'Enter a valid birth date that is not in the future.'
    return
  }

  const email = String(form.email || '').trim().toLowerCase()
  if (email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    errorMessage.value = 'Enter a valid email address.'
    return
  }
  if (String(form.password || '').length > 0 && form.password.length < 8) {
    errorMessage.value = 'Password must be at least 8 characters.'
    return
  }
  if (form.password !== form.password_confirmation) {
    errorMessage.value = 'Passwords do not match.'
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
      barangay: (form.barangay || '').trim() || null,
      email,
      password: form.password || '',
      password_confirmation: form.password_confirmation || ''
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

    const recipientEmail = result.accountEmail || email
    const createdPassword = result.temporaryPassword || payload.password || ''

    if (needsCredentials.value && recipientEmail && createdPassword) {
      try {
        const { error: emailError } = await supabase.functions.invoke('your-function-name-here', {
          body: {
            type: 'credentials',
            email: recipientEmail,
            full_name: [firstName, form.middle_name, lastName].filter(Boolean).join(' '),
            username: recipientEmail,
            temporary_password: createdPassword
          }
        })

        if (emailError) {
          console.error('Failed to send credentials email:', emailError)
        }
      } catch (emailErr) {
        console.error('Error invoking credentials email function:', emailErr)
      }
    }

    emit('saved', {
      ...result.data,
      temporaryPassword: result.temporaryPassword || null,
      account_email: recipientEmail
    })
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
  <Transition enter-active-class="transition duration-200 ease-out" enter-from-class="opacity-0 -translate-y-2"
    enter-to-class="opacity-100 translate-y-0" leave-active-class="transition duration-150 ease-in"
    leave-from-class="opacity-100 translate-y-0" leave-to-class="opacity-0 -translate-y-2">
    <section v-if="IsOpen" class="fixed inset-0 z-50 flex h-full w-full items-center justify-center bg-black/40 p-4">
      <form novalidate @submit.prevent="saveBeneficiary"
        class="max-h-[calc(100vh-2rem)] w-full max-w-2xl overflow-y-auto rounded-xl bg-white p-6 font-inter shadow-xl">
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

          <button type="button" aria-label="Close" class="text-gray-400 transition hover:text-[#404040]"
            @click="emit('close')">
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

                <input v-model="form.first_name" type="text" placeholder="e.g. Juan" required
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Middle name
                </label>

                <input v-model="form.middle_name" type="text" placeholder="Middle name"
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Last name <span aria-hidden="true" class="text-red-500">*</span>
                </label>

                <input v-model="form.last_name" type="text" placeholder="e.g. Dela Cruz" required
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Suffix
                </label>

                <select v-model="form.suffix"
                  class="w-full cursor-pointer rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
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

                <input :value="form.beneficiary_code" type="text" readonly tabindex="-1" aria-readonly="true"
                  class="w-full rounded-lg border border-gray-200 bg-gray-100 p-2 font-mono text-slate-600">
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Beneficiary type <span aria-hidden="true" class="text-red-500">*</span>
                </label>

                <select v-model="form.beneficiary_type" required
                  class="w-full cursor-pointer rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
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

                <select v-model="form.sex"
                  class="w-full cursor-pointer rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
                  <option value="">Select sex</option>
                  <option>Male</option>
                  <option>Female</option>
                </select>
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Birth date
                </label>

                <input v-model="form.birth_date" type="date"
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Age
                </label>

                <input :value="age ?? ''" type="number" readonly placeholder="—"
                  class="w-full rounded-lg border border-gray-200 bg-gray-100 p-2 text-slate-600">
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Registration date <span aria-hidden="true" class="text-red-500">*</span>
                </label>

                <input v-model="form.registration_date" type="date" required
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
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

                <textarea v-model="form.address" rows="2" placeholder="House number, street, and subdivision"
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700"></textarea>
              </div>
            </div>

            <div class="mt-1 grid grid-cols-1 gap-3 sm:grid-cols-2">
              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Barangay
                </label>

                <input v-model="form.barangay" type="text" placeholder="Barangay"
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Contact number
                </label>

                <input v-model="form.contact_number" type="tel" placeholder="e.g. 09XXXXXXXXX"
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
              </div>
            </div>
          </section>

          <!-- Account Credentials -->
          <section class="grid gap-2 border-t border-gray-100 pt-5">
            <h2 class="font-inter text-lg font-semibold text-[#404040]">
              Account Credentials
            </h2>

            <div class="mt-2 grid grid-cols-1 gap-3 sm:grid-cols-2">
              <div class="grid gap-1 sm:col-span-2">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Email
                  <span v-if="needsCredentials" aria-hidden="true" class="text-red-500">*</span>
                </label>
                <input v-model="form.email" type="email" autocomplete="username" placeholder="beneficiary@example.com"
                  :required="needsCredentials"
                  class="w-full rounded-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Password
                  <span v-if="needsCredentials" aria-hidden="true" class="text-red-500">*</span>
                </label>
                <div class="flex">
                  <input v-model="form.password" :type="showPassword ? 'text' : 'password'" autocomplete="new-password"
                    :required="needsCredentials"
                    :placeholder="needsCredentials ? 'Minimum 8 characters' : 'Leave blank to keep current password'"
                    class="w-full rounded-l-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
                  <button type="button" :aria-label="showPassword ? 'Hide password' : 'Show password'"
                    :title="showPassword ? 'Hide password' : 'Show password'" @click="showPassword = !showPassword"
                    class="flex items-center rounded-r-lg border border-l-0 border-gray-200 px-3 text-gray-500 transition hover:bg-gray-50 hover:text-gray-700">
                    <EyeOff v-if="showPassword" :size="18" />
                    <Eye v-else :size="18" />
                  </button>
                </div>
              </div>

              <div class="grid gap-1">
                <label class="font-inter text-sm font-medium text-[#404040]">
                  Confirm password
                  <span v-if="needsCredentials" aria-hidden="true" class="text-red-500">*</span>
                </label>
                <div class="flex">
                  <input v-model="form.password_confirmation" :type="showConfirmPassword ? 'text' : 'password'"
                    autocomplete="new-password" :required="needsCredentials" placeholder="Re-enter password"
                    class="w-full rounded-l-lg border border-gray-200 bg-gray-50 p-2 focus:outline-none focus:ring-2 focus:ring-blue-700">
                  <button type="button" :aria-label="showConfirmPassword ? 'Hide password' : 'Show password'"
                    :title="showConfirmPassword ? 'Hide password' : 'Show password'"
                    @click="showConfirmPassword = !showConfirmPassword"
                    class="flex items-center rounded-r-lg border border-l-0 border-gray-200 px-3 text-gray-500 transition hover:bg-gray-50 hover:text-gray-700">
                    <EyeOff v-if="showConfirmPassword" :size="18" />
                    <Eye v-else :size="18" />
                  </button>
                </div>
              </div>
            </div>

            <button v-if="needsCredentials" type="button" @click="generatePassword"
              class="mt-1 w-fit rounded-lg border border-blue-200 px-3 py-2 text-xs font-semibold text-blue-700 hover:bg-blue-50">
              Generate password
            </button>
          </section>

        </div>

        <!-- Error Message -->
        <p v-if="errorMessage" role="alert" class="mt-4 text-sm text-red-600">
          {{ errorMessage }}
        </p>

        <!-- Footer -->
        <div class="mt-6 flex flex-col-reverse justify-end gap-3 border-t border-gray-100 pt-4 sm:flex-row">
          <button type="button" :disabled="isSaving"
            class="rounded-lg border border-gray-200 px-5 py-2.5 text-sm font-medium text-gray-600 transition hover:bg-gray-50"
            @click="emit('close')">
            Cancel
          </button>

          <button type="submit" :disabled="isSaving"
            class="rounded-lg bg-blue-700 px-5 py-2.5 text-sm font-semibold text-white transition hover:bg-blue-800 disabled:cursor-not-allowed disabled:opacity-60">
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