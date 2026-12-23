<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'
import {
    Activity,
    Bell,
    CalendarDays,
    Check,
    ChevronLeft,
    ChevronRight,
    Clock3,
    Eye,
    EyeOff,
    LockKeyhole,
    Mail,
    MapPin,
    Phone,
    ShieldCheck
} from '@lucide/vue'
import {
    changeMyPassword,
    getMyProfile,
    removeMyProfileAvatar,
    updateMyProfile,
    uploadMyProfileAvatar
} from '../../services/Authservices.js'
import { getMyActivityLog } from '../../services/AuditTrail.js'
import { formatDisplayDate } from '../../utils/dates.js'
import AdminProfileSkeleton from '../../Skelitonloader/AdminProfileSkeleton.vue'
import { nextTick, watch, onBeforeUnmount } from 'vue'
import gsap from 'gsap'

const profile = ref(null)
const activities = ref([])
const isLoading = ref(true)
const isSaving = ref(false)
const errorMessage = ref('')
const activityError = ref('')
const saveError = ref('')
const saveSuccess = ref('')
const validationError = ref('')
const avatarInput = ref(null)
const avatarPreviewUrl = ref('')
const avatarPreviewFailed = ref(false)
const profileAvatarFailed = ref(false)
const isUpdatingAvatar = ref(false)
const avatarError = ref('')
const avatarSuccess = ref('')
const isPasswordModalOpen = ref(false)
const isChangingPassword = ref(false)
const currentPassword = ref('')
const newPassword = ref('')
const confirmNewPassword = ref('')
const showCurrentPassword = ref(false)
const showNewPassword = ref(false)
const showConfirmPassword = ref(false)
const passwordError = ref('')
const passwordSuccess = ref('')
const dateFilter = ref('7')
const currentPage = ref(1)
const pageSize = 6
const profileRoot = ref(null)
let profileAnimation

const form = ref({
    fname: '',
    mname: '',
    lname: '',
    contactnumber: '',
    barangay: ''
})

const fullName = computed(() => profile.value
    ? [profile.value.fname, profile.value.mname, profile.value.lname]
        .filter((name) => name?.trim())
        .join(' ')
    : '')

const initials = computed(() => {
    const names = fullName.value.split(/\s+/).filter(Boolean)
    return names.length
        ? names.slice(0, 2).map((name) => name[0]).join('').toUpperCase()
        : 'U'
})

const displayRole = computed(() => profile.value?.role
    ?.replaceAll('_', ' ')
    .replace(/\b\w/g, (letter) => letter.toUpperCase()) || 'User')

const membershipDuration = computed(() => {
    if (!profile.value?.created_at) return '—'
    const created = new Date(profile.value.created_at)
    if (Number.isNaN(created.getTime())) return '—'

    const now = new Date()
    let months = (now.getFullYear() - created.getFullYear()) * 12
        + now.getMonth() - created.getMonth()
    if (now.getDate() < created.getDate()) months -= 1
    if (months < 1) return 'Less than a month'

    const years = Math.floor(months / 12)
    const remainingMonths = months % 12
    return [
        years ? `${years} ${years === 1 ? 'year' : 'years'}` : '',
        remainingMonths ? `${remainingMonths} ${remainingMonths === 1 ? 'month' : 'months'}` : ''
    ].filter(Boolean).join(' ')
})

const filteredActivities = computed(() => {
    if (dateFilter.value === 'all') return activities.value

    const cutoff = Date.now() - Number(dateFilter.value) * 24 * 60 * 60 * 1000
    return activities.value.filter((activity) => {
        const timestamp = new Date(activity.created_at).getTime()
        return !Number.isNaN(timestamp) && timestamp >= cutoff
    })
})

const pageCount = computed(() => Math.max(1, Math.ceil(filteredActivities.value.length / pageSize)))
const visibleActivities = computed(() => {
    const start = (currentPage.value - 1) * pageSize
    return filteredActivities.value.slice(start, start + pageSize)
})
const firstVisibleActivity = computed(() => filteredActivities.value.length
    ? (currentPage.value - 1) * pageSize + 1
    : 0)
const lastVisibleActivity = computed(() => Math.min(
    currentPage.value * pageSize,
    filteredActivities.value.length
))
const notificationRoute = computed(() => profile.value?.role === 'beneficiary'
    ? { name: 'notificationbene' }
    : { name: 'notification' })
const passwordRequirements = computed(() => [
    { label: 'At least 8 characters', met: newPassword.value.length >= 8 },
    { label: 'At least one uppercase letter', met: /[A-Z]/.test(newPassword.value) },
    { label: 'At least one lowercase letter', met: /[a-z]/.test(newPassword.value) },
    { label: 'At least one number', met: /\d/.test(newPassword.value) },
    { label: 'At least one special character', met: /[^A-Za-z0-9\s]/.test(newPassword.value) }
])

function setFormValues(data) {
    form.value = {
        fname: data.fname ?? '',
        mname: data.mname ?? '',
        lname: data.lname ?? '',
        contactnumber: data.contactnumber ?? '',
        barangay: data.barangay ?? ''
    }
}

function clearAvatarPreview() {
    if (avatarPreviewUrl.value) URL.revokeObjectURL(avatarPreviewUrl.value)
    avatarPreviewUrl.value = ''
}

function openAvatarPicker() {
    avatarInput.value?.click()
}

async function handleAvatarSelection(event) {
    const file = event.target.files?.[0]
    event.target.value = ''
    if (!file) return

    clearAvatarPreview()
    avatarPreviewFailed.value = false
    avatarError.value = ''
    avatarSuccess.value = ''
    avatarPreviewUrl.value = URL.createObjectURL(file)
    isUpdatingAvatar.value = true

    try {
        const result = await uploadMyProfileAvatar(file)
        if (!result.success) throw new Error(result.error || 'Unable to upload your profile photo.')

        profile.value = result.data
        profileAvatarFailed.value = false
        avatarSuccess.value = result.warning || 'Your profile photo has been updated.'
    } catch (error) {
        avatarError.value = error instanceof Error ? error.message : 'Unable to upload your profile photo.'
    } finally {
        clearAvatarPreview()
        isUpdatingAvatar.value = false
    }
}

async function removeProfilePhoto() {
    avatarError.value = ''
    avatarSuccess.value = ''
    isUpdatingAvatar.value = true

    try {
        const result = await removeMyProfileAvatar()
        if (!result.success) throw new Error(result.error || 'Unable to remove your profile photo.')

        profile.value = result.data
        profileAvatarFailed.value = false
        avatarPreviewFailed.value = false
        avatarSuccess.value = result.warning || 'Your profile photo has been removed.'
    } catch (error) {
        avatarError.value = error instanceof Error ? error.message : 'Unable to remove your profile photo.'
    } finally {
        isUpdatingAvatar.value = false
    }
}

function formatActivityDate(value) {
    const date = new Date(value)
    if (Number.isNaN(date.getTime())) return formatDisplayDate(value)
    return `${formatDisplayDate(value)} · ${date.toLocaleTimeString([], {
        hour: 'numeric',
        minute: '2-digit'
    })}`
}

function activityDetails(activity) {
    const details = activity.details
    if (typeof details === 'string') return details
    if (!details || typeof details !== 'object') return activity.entity_id || ''
    return details.name
        || details.item_name
        || details.medicine_name
        || details.description
        || activity.entity_id
        || ''
}

function changeDateFilter() {
    currentPage.value = 1
}

async function loadData() {
    const [profileResult, activityResult] = await Promise.allSettled([
        getMyProfile(),
        getMyActivityLog()
    ])

    if (profileResult.status === 'fulfilled' && profileResult.value.success) {
        profile.value = profileResult.value.data
        setFormValues(profile.value)
    } else {
        errorMessage.value = profileResult.status === 'rejected'
            ? profileResult.reason?.message || 'Unable to load your profile.'
            : profileResult.value.error || 'Unable to load your profile.'
    }

    if (activityResult.status === 'fulfilled') {
        activities.value = activityResult.value
    } else {
        console.error('Unable to load profile activity:', activityResult.reason)
        activityError.value = activityResult.reason?.message || 'Unable to load your activity log.'
    }

    isLoading.value = false
}

async function saveProfile() {
    saveError.value = ''
    saveSuccess.value = ''
    validationError.value = ''

    if (!form.value.fname.trim() || !form.value.lname.trim()) {
        validationError.value = 'First name and last name are required.'
        return
    }

    const phone = form.value.contactnumber.trim()
    if (phone && !/^[+]?[\d\s()-]{7,20}$/.test(phone)) {
        validationError.value = 'Enter a valid phone number.'
        return
    }

    isSaving.value = true
    try {
        const result = await updateMyProfile({
                fname: form.value.fname.trim(),
                mname: form.value.mname.trim(),
                lname: form.value.lname.trim(),
                contactnumber: phone,
                barangay: form.value.barangay.trim()
            })
        if (!result.success) throw new Error(result.error || 'Unable to update your profile.')

        profile.value = result.data
        setFormValues(result.data)
        saveSuccess.value = 'Your profile has been updated.'
    } catch (error) {
        saveError.value = error instanceof Error ? error.message : 'Unable to update your profile.'
    } finally {
        isSaving.value = false
    }
}

function cancelChanges() {
    if (profile.value) setFormValues(profile.value)
    validationError.value = ''
    saveError.value = ''
    saveSuccess.value = ''
}

function openPasswordModal() {
    passwordSuccess.value = ''
    passwordError.value = ''
    isPasswordModalOpen.value = true
}

function clearPasswordFields() {
    currentPassword.value = ''
    newPassword.value = ''
    confirmNewPassword.value = ''
    showCurrentPassword.value = false
    showNewPassword.value = false
    showConfirmPassword.value = false
}

function closePasswordModal() {
    if (isChangingPassword.value) return
    isPasswordModalOpen.value = false
    passwordError.value = ''
    clearPasswordFields()
}

async function updatePassword() {
    passwordError.value = ''

    if (!currentPassword.value || !newPassword.value || !confirmNewPassword.value) {
        passwordError.value = 'Enter your current password and complete all new password fields.'
        return
    }

    const failedRequirement = passwordRequirements.value.find((requirement) => !requirement.met)
    if (failedRequirement) {
        passwordError.value = `New password must meet this requirement: ${failedRequirement.label.toLowerCase()}.`
        return
    }

    if (newPassword.value !== confirmNewPassword.value) {
        passwordError.value = 'The new password and confirmation do not match.'
        return
    }

    if (newPassword.value === currentPassword.value) {
        passwordError.value = 'Choose a new password that is different from your current password.'
        return
    }

    isChangingPassword.value = true
    try {
        const result = await changeMyPassword({
            currentPassword: currentPassword.value,
            newPassword: newPassword.value
        })

        if (!result.success) throw new Error(result.error || 'Unable to update your password.')
        passwordSuccess.value = 'Your password has been updated successfully.'
        isPasswordModalOpen.value = false
        clearPasswordFields()
    } catch (error) {
        passwordError.value = error instanceof Error ? error.message : 'Unable to update your password.'
    } finally {
        isChangingPassword.value = false
    }
}

onMounted(loadData)
onUnmounted(clearAvatarPreview)

watch(isLoading, async (loading) => {
    if (loading) return
    await nextTick()
    profileAnimation?.revert()
    profileAnimation = gsap.context(() => {
        gsap.fromTo(
            profileRoot.value?.querySelectorAll('[data-profile-header], [data-profile-card], [data-profile-section]') || [],
            { y: 16, opacity: 0 },
            {
                y: 0,
                opacity: 1,
                duration: 0.55,
                stagger: 0.09,
                ease: 'power2.out',
                clearProps: 'transform,opacity'
            }
        )
    }, profileRoot.value)
})

onBeforeUnmount(() => profileAnimation?.revert())
</script>

<template>
    <AdminProfileSkeleton v-if="isLoading" variant="staff" />
    <div v-else ref="profileRoot" class="h-fit space-y-4 pb-4 font-sans text-slate-900">
        <header data-profile-header class="flex items-start justify-between gap-4">
            <div>
                <h1 class="text-lg font-bold text-slate-900">
                    User Profile Management
                </h1>
                <p class="text-sm text-slate-500">
                    Manage your account details, security, and recent activity.
                </p>
            </div>
            <router-link :to="notificationRoute" aria-label="Open notifications"
                class="mt-1 flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-slate-200 bg-white text-slate-500 transition hover:border-blue-200 hover:text-blue-700">
                <Bell :size="19" />
            </router-link>
        </header>

        <p v-if="errorMessage" role="alert"
            class="rounded-xl border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-700">
            {{ errorMessage }}
        </p>
        <template v-else-if="profile">
            <div class="grid items-start gap-4 xl:grid-cols-[minmax(245px,0.78fr)_minmax(0,2fr)]">
                <div class="space-y-4">
                    <section data-profile-card class="overflow-hidden rounded-2xl bg-gradient-to-br from-blue-700 via-blue-700 to-indigo-800 p-5 text-white">
                        <div class="flex flex-col items-center text-center">
                            <div class="flex h-20 w-20 items-center justify-center overflow-hidden rounded-full border-4 border-white/25 bg-white/15 text-2xl font-bold">
                                <img v-if="profile.avatar_url && !profileAvatarFailed" :src="profile.avatar_url"
                                    alt="Profile photo" class="h-full w-full object-cover"
                                    @error="profileAvatarFailed = true" />
                                <span v-else>{{ initials }}</span>
                            </div>
                            <h2 class="mt-4 text-lg font-bold">{{ fullName || 'Your profile' }}</h2>
                            <span class="mt-2 inline-flex items-center rounded-full border border-white/20 bg-white/15 px-3 py-1 text-xs font-semibold capitalize">
                                {{ displayRole }}
                            </span>
                        </div>
                        <div class="mt-6 grid grid-cols-3 divide-x divide-white/20 border-t border-white/20 pt-5 text-center">
                            <div class="px-1">
                                <p class="text-xl font-bold">{{ activities.length }}</p>
                                <p class="mt-1 text-[11px] leading-tight text-blue-100">Actions logged</p>
                            </div>
                            <div class="px-1">
                                <p class="text-sm font-bold">{{ membershipDuration }}</p>
                                <p class="mt-1 text-[11px] leading-tight text-blue-100">Membership</p>
                            </div>
                            <div class="px-1">
                                <p class="text-sm font-bold">Signed in</p>
                                <p class="mt-1 text-[11px] leading-tight text-blue-100">Session status</p>
                            </div>
                        </div>
                    </section>

                    <section data-profile-card class="rounded-2xl border border-slate-200 bg-white p-4">
                        <div class="mb-4">
                            <h2 class="font-semibold text-slate-900">Contact information</h2>
                            <p class="mt-1 text-xs text-slate-500">Details associated with your profile.</p>
                        </div>
                        <dl class="space-y-4">
                            <div class="flex items-start gap-3">
                                <span class="rounded-lg bg-blue-50 p-2 text-blue-700"><Mail :size="16" /></span>
                                <div class="min-w-0">
                                    <dt class="text-xs text-slate-500">Email address</dt>
                                    <dd class="mt-0.5 break-all text-sm font-medium text-slate-800">{{ profile.email || '—' }}</dd>
                                </div>
                            </div>
                            <div class="flex items-start gap-3">
                                <span class="rounded-lg bg-blue-50 p-2 text-blue-700"><Phone :size="16" /></span>
                                <div>
                                    <dt class="text-xs text-slate-500">Phone number</dt>
                                    <dd class="mt-0.5 text-sm font-medium text-slate-800">{{ profile.contactnumber || 'Not provided' }}</dd>
                                </div>
                            </div>
                            <div class="flex items-start gap-3">
                                <span class="rounded-lg bg-blue-50 p-2 text-blue-700"><MapPin :size="16" /></span>
                                <div>
                                    <dt class="text-xs text-slate-500">Branch location</dt>
                                    <dd class="mt-0.5 text-sm font-medium text-slate-800">{{ profile.barangay || 'Not provided' }}</dd>
                                </div>
                            </div>
                            <div class="flex items-start gap-3">
                                <span class="rounded-lg bg-blue-50 p-2 text-blue-700"><CalendarDays :size="16" /></span>
                                <div>
                                    <dt class="text-xs text-slate-500">Member since</dt>
                                    <dd class="mt-0.5 text-sm font-medium text-slate-800">{{ formatDisplayDate(profile.created_at) }}</dd>
                                </div>
                            </div>
                            <div class="flex items-start gap-3">
                                <span class="rounded-lg bg-slate-100 p-2 text-slate-500"><ShieldCheck :size="16" /></span>
                                <div>
                                    <dt class="text-xs text-slate-500">Email verification</dt>
                                    <dd class="mt-0.5 text-sm font-medium text-slate-600">Not provided by the profile API</dd>
                                </div>
                            </div>
                        </dl>
                    </section>
                </div>

                <section data-profile-section class="rounded-2xl border border-slate-200 bg-white p-4 sm:p-5">
                    <div class="border-b border-slate-100 pb-5">
                        <h2 class="text-lg font-semibold text-slate-900">Personal information</h2>
                        <p class="mt-1 text-sm text-slate-500">Update the details saved to your account profile.</p>
                    </div>
                    <div class="my-4 flex flex-wrap items-center gap-4 rounded-xl bg-slate-50 p-4">
                        <div class="flex h-14 w-14 shrink-0 items-center justify-center overflow-hidden rounded-full bg-blue-100 font-semibold text-blue-700">
                            <img v-if="(avatarPreviewUrl || profile.avatar_url) && !avatarPreviewFailed"
                                :src="avatarPreviewUrl || profile.avatar_url" alt="Profile photo preview"
                                class="h-full w-full object-cover" @error="avatarPreviewFailed = true" />
                            <span v-else>{{ initials }}</span>
                        </div>
                        <div class="min-w-0 flex-1">
                            <p class="text-sm font-semibold text-slate-800">Profile photo</p>
                            <p class="mt-1 text-xs leading-relaxed text-slate-500">
                                JPG, PNG, or WebP. Maximum file size: 5 MB.
                            </p>
                            <div class="mt-2 flex flex-wrap gap-2">
                                <button type="button" :disabled="isUpdatingAvatar || isSaving"
                                    @click="openAvatarPicker"
                                    class="rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 transition hover:border-blue-200 hover:text-blue-700 disabled:cursor-not-allowed disabled:opacity-50">
                                    {{ isUpdatingAvatar ? 'Uploading...' : profile.avatar_url ? 'Change photo' : 'Upload photo' }}
                                </button>
                                <button v-if="profile.avatar_url" type="button"
                                    :disabled="isUpdatingAvatar || isSaving" @click="removeProfilePhoto"
                                    class="rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs font-semibold text-slate-600 transition hover:border-red-200 hover:text-red-700 disabled:cursor-not-allowed disabled:opacity-50">
                                    Remove
                                </button>
                            </div>
                            <input ref="avatarInput" type="file" accept="image/*" class="hidden"
                                aria-label="Choose a profile photo" @change="handleAvatarSelection" />
                            <p v-if="avatarError" role="alert"
                                class="mt-2 text-xs font-medium text-red-700">{{ avatarError }}</p>
                            <p v-if="avatarSuccess" role="status"
                                class="mt-2 text-xs font-medium text-emerald-700">{{ avatarSuccess }}</p>
                        </div>
                    </div>

                    <form class="space-y-4" @submit.prevent="saveProfile">
                        <div class="grid gap-4 sm:grid-cols-2">
                            <label class="block">
                                <span class="mb-1.5 block text-xs font-semibold text-slate-600">First name <span class="text-red-500">*</span></span>
                                <input v-model.trim="form.fname" type="text" autocomplete="given-name" maxlength="100" required
                                    class="w-full px-3.5 py-2.5 text-sm outline-none transition focus:border-blue-500 focus:ring-4 focus:ring-blue-100" />
                            </label>
                            <label class="block">
                                <span class="mb-1.5 block text-xs font-semibold text-slate-600">Middle name</span>
                                <input v-model.trim="form.mname" type="text" autocomplete="additional-name" maxlength="100"
                                    class="w-full px-3.5 py-2.5 text-sm outline-none transition focus:border-blue-500 focus:ring-4 focus:ring-blue-100" />
                            </label>
                            <label class="block">
                                <span class="mb-1.5 block text-xs font-semibold text-slate-600">Last name <span class="text-red-500">*</span></span>
                                <input v-model.trim="form.lname" type="text" autocomplete="family-name" maxlength="100" required
                                    class="w-full px-3.5 py-2.5 text-sm outline-none transition focus:border-blue-500 focus:ring-4 focus:ring-blue-100" />
                            </label>
                            <label class="block">
                                <span class="mb-1.5 block text-xs font-semibold text-slate-600">Email address</span>
                                <input :value="profile.email || ''" type="email" readonly
                                    class="w-full cursor-not-allowed bg-slate-50 px-3.5 py-2.5 text-sm text-slate-500" />
                                <span class="mt-1 block text-[11px] text-slate-400">Email changes aren't supported in profile settings.</span>
                            </label>
                            <label class="block">
                                <span class="mb-1.5 block text-xs font-semibold text-slate-600">Phone number</span>
                                <input v-model.trim="form.contactnumber" type="tel" autocomplete="tel" maxlength="20"
                                    placeholder="e.g. 09xx xxx xxxx"
                                    class="w-full px-3.5 py-2.5 text-sm outline-none transition focus:border-blue-500 focus:ring-4 focus:ring-blue-100" />
                            </label>
                            <label class="block">
                                <span class="mb-1.5 block text-xs font-semibold text-slate-600">Role</span>
                                <input :value="displayRole" type="text" readonly
                                    class="w-full cursor-not-allowed bg-slate-50 px-3.5 py-2.5 text-sm text-slate-500" />
                            </label>
                            <label class="block sm:col-span-2">
                                <span class="mb-1.5 block text-xs font-semibold text-slate-600">Branch location</span>
                                <input v-model.trim="form.barangay" type="text" maxlength="150"
                                    class="w-full px-3.5 py-2.5 text-sm outline-none transition focus:border-blue-500 focus:ring-4 focus:ring-blue-100" />
                            </label>
                        </div>
                        <p v-if="validationError" role="alert" class="rounded-lg bg-amber-50 px-3 py-2.5 text-sm text-amber-800">
                            {{ validationError }}
                        </p>
                        <p v-if="saveError" role="alert" class="rounded-lg bg-red-50 px-3 py-2.5 text-sm text-red-700">
                            {{ saveError }}
                        </p>
                        <p v-if="saveSuccess" role="status" class="flex items-center gap-2 rounded-lg bg-emerald-50 px-3 py-2.5 text-sm text-emerald-700">
                            <Check :size="16" />
                            {{ saveSuccess }}
                        </p>
                        <div class="flex flex-wrap justify-end gap-3 border-t border-slate-100 pt-5">
                            <button type="button" :disabled="isSaving || isUpdatingAvatar" @click="cancelChanges"
                                class="rounded-lg border border-slate-200 px-4 py-2.5 text-sm font-medium text-slate-600 transition hover:bg-slate-50 disabled:opacity-50">
                                Cancel
                            </button>
                            <button type="submit" :disabled="isSaving || isUpdatingAvatar"
                                class="rounded-lg bg-blue-700 px-5 py-2.5 text-sm font-semibold text-white transition hover:bg-blue-800 disabled:cursor-not-allowed disabled:opacity-60">
                                {{ isSaving ? 'Saving...' : 'Save changes' }}
                            </button>
                        </div>
                    </form>
                </section>
            </div>

            <section class="grid gap-4 lg:grid-cols-2">
                <article class="rounded-2xl border border-slate-200 bg-white p-4 sm:p-5">
                    <div class="flex items-start gap-4">
                        <span class="rounded-xl bg-amber-50 p-3 text-amber-600"><LockKeyhole :size="20" /></span>
                        <div class="min-w-0 flex-1">
                            <h2 class="font-semibold text-slate-900">Password</h2>
                            <p class="mt-1 text-sm leading-relaxed text-slate-500">
                                Keep your account secure with a strong, unique password.
                            </p>
                            <button type="button" @click="openPasswordModal"
                                class="mt-4 rounded-lg border border-slate-200 px-4 py-2 text-sm font-semibold text-slate-700 transition hover:border-blue-200 hover:bg-blue-50 hover:text-blue-700">
                                Change Password
                            </button>
                            <p v-if="passwordSuccess" role="status"
                                class="mt-3 rounded-lg bg-emerald-50 px-3 py-2 text-sm text-emerald-700">
                                {{ passwordSuccess }}
                            </p>
                        </div>
                    </div>
                </article>
                <article class="rounded-2xl border border-slate-200 bg-white p-4 sm:p-5">
                    <div class="flex items-start gap-4">
                        <span class="rounded-xl bg-blue-50 p-3 text-blue-700"><ShieldCheck :size="20" /></span>
                        <div class="min-w-0 flex-1">
                            <h2 class="font-semibold text-slate-900">Two-factor authentication</h2>
                            <p class="mt-1 text-sm leading-relaxed text-slate-500">
                                Add another layer of protection to your account.
                            </p>
                            <p class="mt-3 text-sm font-medium text-slate-600">Not available</p>
                            <p class="mt-1 text-xs text-slate-400">Two-factor management isn't available in the current authentication setup.</p>
                            <button type="button" disabled
                                class="mt-4 cursor-not-allowed rounded-lg bg-slate-100 px-4 py-2 text-sm font-semibold text-slate-400">
                                Unavailable
                            </button>
                        </div>
                    </div>
                </article>
            </section>

            <section class="rounded-2xl border border-slate-200 bg-white">
                <header class="flex flex-col gap-4 border-b border-slate-100 p-4 sm:flex-row sm:items-center sm:justify-between sm:p-5">
                    <div class="flex items-start gap-3">
                        <span class="rounded-xl bg-blue-50 p-2.5 text-blue-700"><Activity :size="19" /></span>
                        <div>
                            <h2 class="font-semibold text-slate-900">Activity history</h2>
                            <p class="mt-1 text-xs text-slate-500">
                                {{ activities.length }} recent activity {{ activities.length === 1 ? 'record' : 'records' }} loaded
                            </p>
                        </div>
                    </div>
                    <label class="flex items-center gap-2 text-xs font-medium text-slate-500">
                        <Clock3 :size="15" />
                        <span class="sr-only">Filter activity by date</span>
                        <select v-model="dateFilter" aria-label="Filter activity by date" @change="changeDateFilter"
                            class="rounded-lg border border-slate-200 bg-white px-3 py-2 text-sm text-slate-700 outline-none focus:border-blue-500 focus:ring-4 focus:ring-blue-100">
                            <option value="7">Last 7 days</option>
                            <option value="30">Last 30 days</option>
                            <option value="90">Last 90 days</option>
                            <option value="all">All loaded activity</option>
                        </select>
                    </label>
                </header>

                <p v-if="activityError" role="alert" class="m-5 rounded-lg bg-red-50 px-4 py-3 text-sm text-red-700">
                    {{ activityError }}
                </p>
                <div v-else-if="!filteredActivities.length" class="px-5 py-14 text-center">
                    <span class="mx-auto flex h-12 w-12 items-center justify-center rounded-full bg-slate-100 text-slate-500">
                        <Activity :size="21" />
                    </span>
                    <h3 class="mt-3 text-sm font-semibold text-slate-800">
                        {{ activities.length ? 'No activity in this date range' : 'No activity available' }}
                    </h3>
                    <p class="mt-1 text-sm text-slate-500">
                        {{ activities.length ? 'Try selecting a wider date range.' : 'Your account actions will appear here.' }}
                    </p>
                </div>
                <template v-else>
                    <table class="w-full table-fixed border-collapse text-left">
                        <colgroup>
                            <col class="w-[42%]" />
                            <col class="w-[23%]" />
                            <col class="w-[35%]" />
                        </colgroup>
                        <thead class="bg-slate-50 text-xs font-semibold uppercase tracking-wide text-slate-500">
                            <tr>
                                <th scope="col" class="px-3 py-3.5 sm:px-6">Action</th>
                                <th scope="col" class="px-2 py-3.5 sm:px-4">Module</th>
                                <th scope="col" class="px-3 py-3.5 sm:px-6">Date &amp; Time</th>
                            </tr>
                        </thead>
                        <tbody class="divide-y divide-slate-100">
                            <tr v-for="activity in visibleActivities" :key="activity.audit_log_id"
                                class="transition hover:bg-slate-50/70">
                                <td class="break-words px-3 py-4 sm:px-6">
                                    <p class="text-sm font-semibold capitalize text-slate-800">{{ activity.action || 'Activity' }}</p>
                                    <p v-if="activityDetails(activity)" class="mt-1 break-words text-xs text-slate-500">
                                        {{ activityDetails(activity) }}
                                    </p>
                                </td>
                                <td class="break-words px-2 py-4 sm:px-4">
                                    <span class="inline-flex max-w-full rounded-full bg-slate-100 px-2.5 py-1 text-xs font-medium capitalize text-slate-600">
                                        {{ activity.entity_type || 'Account' }}
                                    </span>
                                </td>
                                <td class="break-words px-3 py-4 text-xs text-slate-500 sm:px-6 sm:text-sm">
                                    {{ formatActivityDate(activity.created_at) }}
                                </td>
                            </tr>
                        </tbody>
                    </table>

                    <footer class="flex flex-col gap-3 border-t border-slate-100 px-5 py-4 sm:flex-row sm:items-center sm:justify-between sm:px-6">
                        <p class="text-xs text-slate-500">
                            Showing {{ firstVisibleActivity }}–{{ lastVisibleActivity }} of {{ filteredActivities.length }} activities
                        </p>
                        <nav aria-label="Activity pages" class="flex items-center justify-end gap-1.5">
                            <button type="button" aria-label="Previous page" :disabled="currentPage === 1"
                                @click="currentPage -= 1"
                                class="flex h-9 w-9 items-center justify-center rounded-lg border border-slate-200 text-slate-600 transition hover:bg-slate-50 disabled:cursor-not-allowed disabled:opacity-40">
                                <ChevronLeft :size="17" />
                            </button>
                            <span class="min-w-9 rounded-lg bg-blue-700 px-3 py-2 text-center text-sm font-semibold text-white">
                                {{ currentPage }}
                            </span>
                            <span class="px-1 text-xs text-slate-400">of {{ pageCount }}</span>
                            <button type="button" aria-label="Next page" :disabled="currentPage >= pageCount"
                                @click="currentPage += 1"
                                class="flex h-9 w-9 items-center justify-center rounded-lg border border-slate-200 text-slate-600 transition hover:bg-slate-50 disabled:cursor-not-allowed disabled:opacity-40">
                                <ChevronRight :size="17" />
                            </button>
                        </nav>
                    </footer>
                </template>
            </section>
        </template>

        <div v-if="isPasswordModalOpen"
            class="fixed inset-0 z-[100] flex items-center justify-center bg-slate-950/50 p-4"
            @click.self="closePasswordModal" @keydown.esc="closePasswordModal">
            <section role="dialog" aria-modal="true" aria-labelledby="change-password-title"
                aria-describedby="change-password-description"
                class="w-full max-w-lg rounded-2xl bg-white p-4 sm:p-5">
                <header class="mb-5">
                    <div class="flex items-start justify-between gap-4">
                        <div>
                            <h2 id="change-password-title" class="text-xl font-bold text-slate-900">Change Password</h2>
                            <p id="change-password-description" class="mt-1 text-sm text-slate-500">
                                Update your password to keep your account secure.
                            </p>
                        </div>
                        <button type="button" aria-label="Close change password dialog"
                            :disabled="isChangingPassword" @click="closePasswordModal"
                            class="rounded-lg p-2 text-slate-400 transition hover:bg-slate-100 hover:text-slate-700 disabled:opacity-0">
                            <span aria-hidden="true" class="text-xl leading-none">&times;</span>
                        </button>
                    </div>
                </header>

                <form class="space-y-4" @submit.prevent="updatePassword">
                    <label class="block">
                        <span class="mb-1.5 block text-sm font-medium text-slate-700">Current Password</span>
                        <span class="relative block">
                            <input v-model="currentPassword" :type="showCurrentPassword ? 'text' : 'password'"
                                autocomplete="current-password" required :disabled="isChangingPassword"
                                class="w-full px-3.5 py-2.5 pr-12 text-sm outline-none transition focus:border-blue-500 " />
                            <button type="button"
                                :disabled="isChangingPassword"
                                :aria-label="showCurrentPassword ? 'Hide current password' : 'Show current password'"
                                @click="showCurrentPassword = !showCurrentPassword"
                                class="absolute inset-y-0 right-0 flex items-center px-3 text-slate-400 hover:text-slate-700">
                                <EyeOff v-if="showCurrentPassword" :size="18" />
                                <Eye v-else :size="18" />
                            </button>
                        </span>
                    </label>

                    <label class="block">
                        <span class="mb-1.5 block text-sm font-medium text-slate-700">New Password</span>
                        <span class="relative block">
                            <input v-model="newPassword" :type="showNewPassword ? 'text' : 'password'"
                                autocomplete="new-password" required :disabled="isChangingPassword"
                                class="w-full px-3.5 py-2.5 pr-12 text-sm outline-none transition focus:border-blue-500" />
                            <button type="button"
                                :disabled="isChangingPassword"
                                :aria-label="showNewPassword ? 'Hide new password' : 'Show new password'"
                                @click="showNewPassword = !showNewPassword"
                                class="absolute inset-y-0 right-0 flex items-center px-3 text-slate-400 hover:text-slate-700">
                                <EyeOff v-if="showNewPassword" :size="18" />
                                <Eye v-else :size="18" />
                            </button>
                        </span>
                    </label>

                    <ul aria-label="Password requirements"
                        class="grid gap-x-4 gap-y-1.5 rounded-xl bg-slate-50 p-3 sm:grid-cols-2">
                        <li v-for="requirement in passwordRequirements" :key="requirement.label"
                            class="flex items-center gap-2 text-xs"
                            :class="requirement.met ? 'text-emerald-700' : 'text-slate-500'">
                            <Check :size="14" :class="requirement.met ? 'text-emerald-600' : 'text-slate-300'" />
                            {{ requirement.label }}
                        </li>
                    </ul>

                    <label class="block">
                        <span class="mb-1.5 block text-sm font-medium text-slate-700">Confirm New Password</span>
                        <span class="relative block">
                            <input v-model="confirmNewPassword" :type="showConfirmPassword ? 'text' : 'password'"
                                autocomplete="new-password" required :disabled="isChangingPassword"
                                class="w-full px-3.5 py-2.5 pr-12 text-sm outline-none transition focus:border-blue-500 " />
                            <button type="button"
                                :disabled="isChangingPassword"
                                :aria-label="showConfirmPassword ? 'Hide confirmation password' : 'Show confirmation password'"
                                @click="showConfirmPassword = !showConfirmPassword"
                                class="absolute inset-y-0 right-0 flex items-center px-3 text-slate-400 hover:text-slate-700">
                                <EyeOff v-if="showConfirmPassword" :size="18" />
                                <Eye v-else :size="18" />
                            </button>
                        </span>
                    </label>

                    <p v-if="passwordError" role="alert"
                        class="rounded-lg bg-red-50 px-3 py-2.5 text-sm text-red-700">
                        {{ passwordError }}
                    </p>

                    <footer class="flex justify-end gap-3 border-t border-slate-100 pt-4">
                        <button type="button" :disabled="isChangingPassword" @click="closePasswordModal"
                            class="rounded-lg border border-slate-200 px-4 py-2.5 text-sm font-medium text-slate-600 transition hover:bg-slate-50 disabled:opacity-50">
                            Cancel
                        </button>
                        <button type="submit" :disabled="isChangingPassword"
                            class="rounded-lg bg-blue-700 px-5 py-2.5 text-sm font-semibold text-white transition hover:bg-blue-800 disabled:cursor-not-allowed disabled:opacity-60">
                            {{ isChangingPassword ? 'Updating...' : 'Update Password' }}
                        </button>
                    </footer>
                </form>
            </section>
        </div>
    </div>
</template>