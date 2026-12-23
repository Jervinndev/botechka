<script setup>
import botikaBlueLogo from '../../assets/BotikaBLUE-CcOSGtx9.png'
import botikaWhiteLogo from '../../assets/BotikaWHITE-B0wYbg7D.png'
import { LaptopMinimal, Menu, X, Globe, ChevronDown, Home, Info, Wrench, FileText, HelpCircle, Mail, LogIn, LayoutGrid, Camera, MapPin } from '@lucide/vue'
import { computed, ref, onMounted, onUnmounted } from 'vue'
import { signOutUser, getSessionUser } from '../../services/Authservices'
import { useRoute, useRouter } from 'vue-router'
import LoadingModal from '../../components/modals/loading.vue'

const route = useRoute()
const router = useRouter()
const isLoggedIn = ref(false)
const userRole = ref('')
const Isloading = ref(false)
const Iscollapsed = ref(true)
const IsScrolled = ref(false)
const isTransparentHeader = computed(() => route.path === '/' && !IsScrolled.value && Iscollapsed.value)
const showTopInfo = computed(() => ['/', '/about'].includes(route.path) && !IsScrolled.value)

const handleScroll = () => {
    if (window.scrollY > 20) {
        IsScrolled.value = true
    } else {
        IsScrolled.value = false
    }
}

const navLinks = [
    { label: 'Home', to: { path: '/' }, icon: Home },
    { label: 'About', to: { path: '/about' }, icon: Info },
    { label: 'Services', to: { path: '/', hash: '#services' }, icon: Wrench },
    { label: 'Guidelines', to: { path: '/', hash: '#guidelines' }, icon: FileText },
    { label: 'How it works', to: { path: '/', hash: '#how-it-works' }, icon: HelpCircle },
    { label: 'Contact', to: { path: '/', hash: '#contact' }, icon: Mail },
]

const serviceMenuLinks = [
    { label: 'Medicine inventory', hash: '#service-medicine-inventory' },
    { label: 'Expiry monitoring', hash: '#service-expiry-monitoring' },
    { label: 'Dispensing records', hash: '#service-dispensing-records' },
    { label: 'Inventory analytics', hash: '#service-inventory-analytics' },
    { label: 'Alerts and reports', hash: '#service-alerts-and-reports' },
    { label: 'Restock coordination', hash: '#service-restock-coordination' },
]

function isActive(link) {
    if (link.label === 'Services' && route.path === '/' && route.hash.startsWith('#service-')) {
        return true
    }

    if (link.to.hash) {
        return route.path === link.to.path && route.hash === link.to.hash
    }
    if (link.to.path === '/') {
        return route.path === '/' && !route.hash
    }
    return route.path === link.to.path
}

function handleGetStarted() {
    if (!isLoggedIn.value) {
        router.push('/register')
        return
    }

    router.push(userRole.value === 'beneficiary' ? '/beneficiary-dashboard' : '/dashboard')
}

function toggle() {
    Iscollapsed.value = !Iscollapsed.value
}

async function handleAuthAction() {
    if (isLoggedIn.value) {
        Isloading.value = true

        try {
            const result = await signOutUser()
            if (!result.success) throw new Error(result.error)
            isLoggedIn.value = false
            userRole.value = ''
        } catch (error) {
            console.error(error)
        } finally {
            Isloading.value = false
        }
    } else {
        router.push('/login')
    }
}

onMounted(async () => {
    try {
        const sessionResult = await getSessionUser()
        if (!sessionResult.success) throw new Error(sessionResult.error)

        const session = sessionResult.data
        isLoggedIn.value = !!session
        if (!session) return

        const isGoogleUser = session.user?.app_metadata?.providers?.includes('google')
        if (isGoogleUser) {
            userRole.value = 'beneficiary'
            return
        }

        const metadataRole = session.user?.user_metadata?.role?.toLowerCase()
        if (metadataRole) {
            userRole.value = metadataRole
            return
        }
    } catch (error) {
        console.error('Error resolving signed-in user role:', error)
    }
})


onMounted(() => {
    window.addEventListener('scroll', handleScroll)
})


onUnmounted(() => {
    window.removeEventListener('scroll', handleScroll)
})

</script>

<template>
    <LoadingModal v-if="Isloading" />
    <header class="fixed top-0 z-50 w-full font-sans antialiased backdrop-blur-2xl transition-colors duration-200"
        :class="[
            isTransparentHeader ? 'bg-transparent' : 'border-b border-slate-200',
            !Iscollapsed ? 'bg-white' : !isTransparentHeader ? 'bg-white/95' : ''
        ]">
        <div v-if="showTopInfo" class="hidden border-b border-slate-100 bg-white px-4 py-4 text-slate-700 xl:block">

            <div class="mx-auto max-w-7xl flex w-full justify-between items-center gap-2">
                <router-link to="/" class="flex items-center gap-2">
                    <img :src="botikaBlueLogo" alt="RHUBoTechka logo" class="w-30 h-12 object-contain">
                </router-link>
                <p class="flex items-center justify-center gap-1.5 text-center text-xs sm:text-sm">
                    <MapPin :size="14" class="shrink-0 text-[#E88832]" />
                    Barangay Calumpang, Binangonan, Rizal
                </p>
                <div>
                    <div class="flex items-end justify-end gap-2.5" aria-hidden="true">
                        <span class="flex h-9 w-9 items-center justify-center rounded-full bg-[#003d8d] text-white">
                            <span class="text-lg font-bold leading-none">f</span>
                        </span>
                        <span class="flex h-9 w-9 items-center justify-center rounded-full bg-[#003d8d] text-white">
                            <MapPin :size="17" />
                        </span>
                        <span class="flex h-9 w-9 items-center justify-center rounded-full bg-[#003d8d] text-white">
                            <Camera :size="17" />
                        </span>
                        <span class="flex h-9 w-9 items-center justify-center rounded-full bg-[#003d8d] text-white">
                            <span class="text-xs font-bold leading-none">in</span>
                        </span>
                    </div>
                </div>
            </div>
        </div>
        <div
            class="mx-auto flex w-full max-w-7xl items-center justify-between px-5 py-2.5 sm:px-8 xl:justify-between 2xl:px-0">
            <router-link to="/" class="xl:hidden flex items-center">
                <img :src="isTransparentHeader ? botikaWhiteLogo : botikaBlueLogo" alt="RHUBoTechka logo"
                    class="h-10 w-28 object-contain">
            </router-link>
            <nav class="xl:flex hidden items-center justify-center gap-8 py-3 font-outfit text-sm transition-colors"
                :class="isTransparentHeader ? 'text-white' : 'text-slate-600'">
                <div v-for="link in navLinks" :key="link.label" class="group relative">
                    <router-link :to="link.to" class="relative inline-flex items-center gap-1 pb-1 transition-colors"
                        :class="isActive(link)
                            ? (isTransparentHeader ? 'font-semibold text-white' : 'font-semibold text-[#003d8d]')
                            : (isTransparentHeader ? 'hover:text-blue-100' : 'hover:text-[#003d8d]')"
                        :aria-haspopup="link.label === 'Services' ? 'true' : undefined"
                        :aria-controls="link.label === 'Services' ? 'services-menu' : undefined">
                        {{ link.label }}
                        <ChevronDown v-if="link.label === 'Services'" :size="14" aria-hidden="true"
                            class="transition-transform duration-200 group-hover:rotate-180 group-focus-within:rotate-180" />
                        <span
                            class="absolute bottom-0 left-0 h-0.5 w-full origin-center rounded-full transition-transform duration-300"
                            :class="isActive(link) ? 'scale-x-100 bg-[#19ff15]' : 'scale-x-0 bg-[#19ff15] group-hover:scale-x-100 group-focus-within:scale-x-100'"></span>
                    </router-link>

                    <div v-if="link.label === 'Services'" id="services-menu"
                        class="invisible absolute left-1/2 top-full z-[60] w-64 -translate-x-1/2 pt-2 opacity-0 transition-all duration-150 group-hover:visible group-hover:opacity-100 group-focus-within:visible group-focus-within:opacity-100">
                        <div class="rounded-xl border border-slate-200 bg-white p-2 text-slate-700 shadow-xl">
                            <router-link v-for="service in serviceMenuLinks" :key="service.hash"
                                :to="{ path: '/', hash: service.hash }"
                                class="block rounded-lg px-3 py-2.5 text-sm transition-colors font-semibold hover:bg-blue-50 hover:text-[#003d8d] focus-visible:bg-blue-50 focus-visible:text-[#2032FF] focus-visible:outline-none">
                                {{ service.label }}
                            </router-link>
                        </div>
                    </div>
                </div>
            </nav>

            <div class="xl:flex hidden items-center gap-3 font-outfit">
                <button @click="handleAuthAction" :disabled="Isloading"
                    class="rounded-lg px-4 py-2 text-sm font-semibold transition-all" :class="isTransparentHeader
                        ? 'text-white'
                        : ' bg-slate-100 text-slate-700 '">
                    {{ Isloading ? 'Logging out...' : (isLoggedIn ? 'Logout' : 'Sign in') }}
                </button>
                <button @click="handleGetStarted" class="rounded-lg px-4 py-2 text-sm font-semibold transition-all"
                    :class="isTransparentHeader ? 'text-white' : 'bg-slate-100 text-slate-700 hover:bg-slate-200'">
                    {{ isLoggedIn ? 'Dashboard' : 'Get started' }}
                </button>
            </div>

            <div class="xl:hidden flex rounded-lg p-2.5">
                <Menu v-if="Iscollapsed" @click="toggle"
                    :class="isTransparentHeader ? 'text-white' : 'text-[#003d8d]'" />
                <X v-else @click="toggle" :class="isTransparentHeader ? 'text-white' : 'text-[#003d8d]'" />
            </div>
        </div>

        <!-- MOBILE MENU -->
        <Transition enter-active-class="transition duration-200 ease-out" enter-from-class="opacity-0 -translate-y-2"
            enter-to-class="opacity-100 translate-y-0" leave-active-class="transition duration-150 ease-in"
            leave-from-class="opacity-100 translate-y-0" leave-to-class="opacity-0 -translate-y-2">
            <div v-if="!Iscollapsed"
                class="xl:hidden w-full h-screen bg-white border-b border-gray-200 overflow-hidden">
                <nav class="flex flex-col p-3">
                    <router-link v-for="(link, index) in navLinks" :key="link.label" :to="link.to" @click="toggle"
                        :style="{ animationDelay: `${index * 25}ms` }"
                        class="mobile-menu-entry flex items-center gap-3 px-4 py-3 rounded-xl text-sm font-outfit transition-colors"
                        :class="isActive(link) ? 'bg-blue-50 text-blue-700 font-semibold' : 'text-gray-500 hover:bg-gray-50'">
                        <span>{{ link.label }}</span>
                    </router-link>
                </nav>

                <div class="border-t border-gray-100 p-3 flex flex-col gap-2">
                    <button @click="handleAuthAction(); toggle()" :disabled="Isloading"
                        style="animation-delay: 150ms"
                        class="mobile-menu-entry flex items-center justify-center gap-2 bg-gray-100 text-gray-600 font-regular px-5 py-2.5 rounded-xl text-sm transition-all">
                        {{ Isloading ? 'Logging out...' : (isLoggedIn ? 'Logout' : 'Sign in') }}
                    </button>
                    <button @click="handleGetStarted(); toggle()"
                        style="animation-delay: 175ms"
                        class="mobile-menu-entry flex items-center justify-center gap-2 bg-blue-700 hover:bg-blue-900 text-white font-regular px-5 py-2.5 rounded-xl text-sm transition-all">
                        {{ isLoggedIn ? 'Dashboard' : 'Get started' }}
                    </button>
                </div>
            </div>
        </Transition>
    </header>
</template>

<style scoped>
.box-bg {
    background-color: #f8fafc;

    /* Box / grid pattern */
    background-image:
        linear-gradient(to right, #cbd5e1 1px, transparent 1px),
        linear-gradient(to bottom, #cbd5e1 1px, transparent 1px);

    background-size: 40px 40px;
}

.mobile-menu-entry {
    animation: mobile-menu-enter 160ms ease-out both;
}

@keyframes mobile-menu-enter {
    from {
        opacity: 0;
        transform: translateY(-8px);
    }

    to {
        opacity: 1;
        transform: translateY(0);
    }
}

@media (prefers-reduced-motion: reduce) {
    .mobile-menu-entry {
        animation: none;
    }
}
</style>