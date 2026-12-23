<script setup>
import { computed, onMounted, reactive, ref, nextTick, watch, onBeforeUnmount } from 'vue'
import gsap from 'gsap'
import { Moon, Palette, Sun, LaptopMinimal } from '@lucide/vue'
import { getMyBeneficiary, getMyProfile, saveMyBeneficiaryProfile } from '../../services/Authservices'
import { useDark } from '../../composable/useDark'
import { calculateAge } from '../../utils/dates.js'
import AdminProfileSkeleton from '../../Skelitonloader/AdminProfileSkeleton.vue'

const profile = ref(null)
const beneficiary = ref(null)
const isLoading = ref(true)
const isSaving = ref(false)
const errorMessage = ref('')
const successMessage = ref('')
const form = reactive({
    first_name: '',
    middle_name: '',
    last_name: '',
    suffix: '',
    beneficiary_type: 'Regular',
    sex: '',
    birth_date: '',
    contact_number: '',
    address: '',
    barangay: ''
})
const { theme, setTheme } = useDark()
const settingsRoot = ref(null)
let settingsAnimation

const themeOptions = [
    { value: 'light', label: 'Light', description: 'Use a bright appearance.', Icon: Sun },
    { value: 'dark', label: 'Dark', description: 'Use a dark appearance.', Icon: Moon },
    { value: 'system', label: 'System', description: 'Follow your device preference.', Icon: LaptopMinimal }
]

const fullName = computed(() => {
    return [form.first_name, form.middle_name, form.last_name, form.suffix]
        .filter((part) => part?.trim())
        .join(' ') || '—'
})
const age = computed(() => calculateAge(form.birth_date))

async function loadProfile() {
    isLoading.value = true
    errorMessage.value = ''
    try {
        const [profileResult, beneficiaryResult] = await Promise.all([
            getMyProfile(),
            getMyBeneficiary()
        ])
        if (!profileResult.success) throw new Error(profileResult.error)
        if (!beneficiaryResult.success) throw new Error(beneficiaryResult.error)
        if (!beneficiaryResult.data) {
            throw new Error('Your beneficiary record is not linked yet. Please contact the administrator.')
        }

        profile.value = profileResult.data
        beneficiary.value = beneficiaryResult.data
        Object.assign(form, {
            first_name: beneficiary.value.first_name || profile.value.fname || '',
            middle_name: beneficiary.value.middle_name || profile.value.mname || '',
            last_name: beneficiary.value.last_name || profile.value.lname || '',
            suffix: beneficiary.value.suffix || '',
            beneficiary_type: beneficiary.value.beneficiary_type || 'Regular',
            sex: beneficiary.value.sex || '',
            birth_date: beneficiary.value.birth_date || '',
            contact_number: beneficiary.value.contact_number || profile.value.contactnumber || '',
            address: beneficiary.value.address || '',
            barangay: beneficiary.value.barangay || profile.value.barangay || ''
        })
    } catch (error) {
        console.error('Beneficiary load/create error:', error)
        errorMessage.value = error?.message || error?.details || 'Unable to load beneficiary details.'
    } finally {
        isLoading.value = false
    }
}

async function saveProfile() {
    errorMessage.value = ''
    successMessage.value = ''
    const requiredFields = [
        ['first_name', 'First name'],
        ['last_name', 'Last name'],
        ['beneficiary_type', 'Beneficiary type'],
        ['sex', 'Sex'],
        ['birth_date', 'Birth date'],
        ['contact_number', 'Contact number'],
        ['barangay', 'Barangay'],
    ]
    const missingFields = requiredFields
        .filter(([key]) => !String(form[key] || '').trim())
        .map(([, label]) => label)
    if (missingFields.length) {
        errorMessage.value = `Please complete the required field${missingFields.length > 1 ? 's' : ''}: ${missingFields.join(', ')}.`
        return
    }
    if (age.value === null) {
        errorMessage.value = 'Enter a valid birth date that is not in the future.'
        return
    }

    isSaving.value = true
    try {
        const result = await saveMyBeneficiaryProfile({
            first_name: form.first_name.trim(),
            middle_name: form.middle_name.trim(),
            last_name: form.last_name.trim(),
            suffix: form.suffix.trim(),
            beneficiary_type: form.beneficiary_type,
            sex: form.sex,
            birth_date: form.birth_date,
            contact_number: form.contact_number.trim(),
            address: form.address.trim(),
            barangay: form.barangay.trim()
        })
        if (!result.success) throw new Error(result.error)

        beneficiary.value = result.data
        profile.value = {
            ...profile.value,
            fname: result.data.first_name,
            mname: result.data.middle_name,
            lname: result.data.last_name,
            contactnumber: result.data.contact_number,
            barangay: result.data.barangay
        }
        successMessage.value = 'Your beneficiary details have been saved.'
    } catch (error) {
        console.error('Unable to save beneficiary profile:', error)
        errorMessage.value = error.message || 'Unable to save your beneficiary details.'
    } finally {
        isSaving.value = false
    }
}

onMounted(loadProfile)

watch(isLoading, async (loading) => {
    if (loading) return
    await nextTick()
    settingsAnimation?.revert()
    settingsAnimation = gsap.context(() => {
        gsap.fromTo(
            settingsRoot.value?.querySelectorAll('[data-profile-header], [data-profile-card], [data-profile-field]') || [],
            { y: 14, opacity: 0 },
            {
                y: 0,
                opacity: 1,
                duration: 0.5,
                stagger: 0.065,
                ease: 'power2.out',
                clearProps: 'transform,opacity'
            }
        )
    }, settingsRoot.value)
})

onBeforeUnmount(() => settingsAnimation?.revert())
</script>

<template>
    <AdminProfileSkeleton v-if="isLoading" variant="beneficiary" />
    <section v-else ref="settingsRoot" class="mx-auto max-w-3xl font-inter text-slate-900">
        <header data-profile-header class="mb-6">
            <h1 class="flex items-center gap-2 text-xl font-bold text-slate-800">
                <Palette :size="22" /> My Settings
            </h1>
            <p class="mt-1 text-sm text-slate-500">Manage your profile details and dashboard appearance.</p>
        </header>

        <section data-profile-card class="rounded-xl border border-slate-200 bg-white p-5 sm:p-6">
            <div class="flex flex-wrap items-start justify-between gap-3">
                <div>
                    <h2 class="text-base font-semibold text-slate-800">Beneficiary profile</h2>
                    <p class="mt-1 text-sm text-slate-500">{{ profile?.email || '—' }} · {{ fullName }}</p>
                </div>
                <span v-if="beneficiary"
                    class="rounded-full px-3 py-1 text-xs font-medium"
                    :class="{
                        'bg-green-100 text-green-700': beneficiary.eligibility?.toLowerCase() === 'approved',
                        'bg-red-100 text-red-700': beneficiary.eligibility?.toLowerCase() === 'rejected',
                        'bg-amber-100 text-amber-700': !['approved', 'rejected'].includes(beneficiary.eligibility?.toLowerCase())
                    }">
                    {{ beneficiary.eligibility || 'Pending' }} review
                </span>
            </div>
            <p v-if="!isLoading" class="mt-3 text-sm text-slate-500">
                Complete or update your details for verification. Changes to key details return your profile to Pending.
            </p>
            <p v-if="errorMessage" role="alert" class="mt-4 rounded-lg bg-red-50 p-3 text-sm text-red-700">
                {{ errorMessage }}
            </p>
            <p v-if="successMessage" role="status" class="mt-4 rounded-lg bg-green-50 p-3 text-sm text-green-700">
                {{ successMessage }}
            </p>
            <form v-if="!isLoading && beneficiary" novalidate @submit.prevent="saveProfile" class="mt-5 grid gap-4 sm:grid-cols-2">
                <label data-profile-field class="grid gap-1 text-sm text-slate-600">
                    <span>First name <span aria-hidden="true" class="text-red-500">*</span></span>
                    <input v-model="form.first_name" required
                        class="rounded-lg border border-slate-200 bg-slate-50 p-2 text-slate-900">
                </label> 
                <label class="grid gap-1 text-sm text-slate-600">
                    <span>Middle name</span>
                    <input v-model="form.middle_name"
                        class="rounded-lg border border-slate-200 bg-slate-50 p-2 text-slate-900">
                </label>
                <label class="grid gap-1 text-sm text-slate-600">
                    <span>Last name <span aria-hidden="true" class="text-red-500">*</span></span>
                    <input v-model="form.last_name" required
                        class="rounded-lg border border-slate-200 bg-slate-50 p-2 text-slate-900">
                </label>
                <label class="grid gap-1 text-sm text-slate-600">
                    <span>Suffix</span>
                    <select v-model="form.suffix"
                        class="rounded-lg border border-slate-200 bg-slate-50 p-2 text-slate-900">
                        <option value="">None</option>
                        <option>Jr.</option>
                        <option>Sr.</option>
                        <option>III</option>
                    </select>
                </label>
                <label class="grid gap-1 text-sm text-slate-600">
                    <span>Beneficiary type <span aria-hidden="true" class="text-red-500">*</span></span>
                    <select v-model="form.beneficiary_type" required
                        class="rounded-lg border border-slate-200 bg-slate-50 p-2 text-slate-900">
                        <option>Regular</option>
                        <option>Minor</option>
                        <option>Senior</option>
                        <option>PWD</option>
                    </select>
                </label>
                <label class="grid gap-1 text-sm text-slate-600">
                    <span>Sex <span aria-hidden="true" class="text-red-500">*</span></span>
                    <select v-model="form.sex" required
                        class="rounded-lg border border-slate-200 bg-slate-50 p-2 text-slate-900">
                        <option value="">Select sex</option>
                        <option>Male</option>
                        <option>Female</option>
                    </select>
                </label>
                <label class="grid gap-1 text-sm text-slate-600">
                    <span>Birth date <span aria-hidden="true" class="text-red-500">*</span></span>
                    <input v-model="form.birth_date" type="date" required
                        class="rounded-lg border border-slate-200 bg-slate-50 p-2 text-slate-900">
                </label>
                <label class="grid gap-1 text-sm text-slate-600">
                    <span>Age</span>
                    <input :value="age ?? ''" type="number" readonly placeholder="—"
                        class="rounded-lg border border-slate-200 bg-slate-100 p-2 text-slate-600">
                </label>
                <label class="grid gap-1 text-sm text-slate-600">
                    <span>Contact number <span aria-hidden="true" class="text-red-500">*</span></span>
                    <input v-model="form.contact_number" type="tel" required
                        class="rounded-lg border border-slate-200 bg-slate-50 p-2 text-slate-900">
                </label>
                <label class="grid gap-1 text-sm text-slate-600">
                    <span>Barangay <span aria-hidden="true" class="text-red-500">*</span></span>
                    <input v-model="form.barangay" required
                        class="rounded-lg border border-slate-200 bg-slate-50 p-2 text-slate-900">
                </label>
                <label class="grid gap-1 text-sm text-slate-600 sm:col-span-2">
                    <span>Address </span>
                    <textarea v-model="form.address" rows="2" required
                        class="rounded-lg border border-slate-200 bg-slate-50 p-2 text-slate-900"></textarea>
                </label>
                <label class="grid gap-1 text-sm text-slate-600">
                    <span>Beneficiary code</span>
                    <input :value="beneficiary.beneficiary_code" readonly
                        class="rounded-lg border border-slate-200 bg-slate-100 p-2 text-slate-700 cursor-not-allowed">
                </label>
                <label class="grid gap-1 text-sm text-slate-600">
                    <span>Registration date</span>
                    <input :value="beneficiary.registration_date || ''" readonly
                        class="rounded-lg border border-slate-200 bg-slate-100 p-2 text-slate-700 cursor-not-allowed">
                </label>
                <div class="flex justify-end sm:col-span-2">
                    <button type="submit" :disabled="isSaving"
                        class="rounded-lg bg-blue-700 px-5 py-2.5 text-sm font-semibold text-white hover:bg-blue-800 disabled:opacity-60">
                        {{ isSaving ? 'Saving...' : 'Save beneficiary details' }}
                    </button>
                </div>
            </form>
        </section>

        <section class="mt-5 rounded-xl border border-slate-200 bg-white p-5 sm:p-6">
            <h2 class="text-base font-semibold text-slate-800">Appearance</h2>
            <p class="mt-1 text-sm text-slate-500">Choose light mode, dark mode, or follow your device setting.</p>
            <div class="mt-4 grid gap-3 sm:grid-cols-3">
                <label v-for="option in themeOptions" :key="option.value" class="cursor-pointer">
                    <input v-model="theme" @change="setTheme($event.target.value)" type="radio" name="beneficiary-theme"
                        :value="option.value" class="peer sr-only">
                    <span
                        class="flex h-full flex-col rounded-xl border border-slate-200 p-4 transition hover:border-blue-300 peer-checked:border-blue-600 peer-checked:bg-blue-50">
                        <component :is="option.Icon" :size="20" class="text-blue-700" />
                        <span class="mt-3 text-sm font-semibold text-slate-800">{{ option.label }}</span>
                        <span class="mt-1 text-xs text-slate-500">{{ option.description }}</span>
                    </span>
                </label>
            </div>
        </section>
    </section>
</template>