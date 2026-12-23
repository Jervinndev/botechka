<script setup>
import { computed, onMounted, ref } from 'vue'
import {
    Activity,
    ArrowRight,
    CalendarClock,
    CircleUser,
    FileText,
    Mail,
    MapPin,
    MessageSquare,
    NotebookPen,
    Pill,
    ShieldCheck,
    ShoppingBag,
    Stethoscope,
    TrendingUp,
    Van
} from '@lucide/vue'
import homeIllustration from '../assets/Botikangbayan-BlXzJ0En.jpg'
import pharmacyPhoto from '../assets/Botikangbayan-BlXzJ0En.jpg'
import botikaLogo from '../assets/BotikaBLUE-CcOSGtx9.png'
import phil from '../assets/Screenshot 2026-08-04 113304(2)-DLZsrifL.png'
import municipalSeal from '../assets/514063935_748733631005529_1252534846408288334_n(1).jpg'
import { getBeneficiaryCount } from '../services/Beneficiaries'

const total = ref(0)
const beneficiaryCountLabel = computed(() => total.value.toLocaleString('en-PH'))

onMounted(async () => {
    const { count } = await getBeneficiaryCount()
    total.value = count ?? 0
})

const audiences = [
    {
        title: 'Residents and beneficiaries',
        description: 'Clearer access to medicine information and organized beneficiary records.',
        icon: CircleUser
    },
    {
        title: 'Botika ng Bayan staff',
        description: 'Practical tools for receiving, monitoring, and dispensing medicine stocks.',
        icon: Stethoscope
    },
    {
        title: 'Local health program',
        description: 'Reliable records that support public service and responsible planning.',
        icon: ShieldCheck
    }
]

const features = [
    {
        id: 'service-medicine-inventory',
        title: 'Medicine inventory',
        description: 'Keep medicine quantities, batches, and stock movement organized in one place.',
        icon: ShoppingBag
    },
    {
        id: 'service-expiry-monitoring',
        title: 'Expiry monitoring',
        description: 'Review medicine expiration dates and identify items that need attention.',
        icon: CalendarClock
    },
    {
        id: 'service-dispensing-records',
        title: 'Dispensing records',
        description: 'Maintain clear records of medicine releases to qualified beneficiaries.',
        icon: Pill
    },
    {
        id: 'service-inventory-analytics',
        title: 'Inventory analytics',
        description: 'See useful summaries of stock levels, medicine usage, and dispensing activity.',
        icon: TrendingUp
    },
    {
        id: 'service-alerts-and-reports',
        title: 'Alerts and reports',
        description: 'Bring low-stock and near-expiry information into staff workflows.',
        icon: MessageSquare
    },
    {
        id: 'service-restock-coordination',
        title: 'Restock coordination',
        description: 'Use inventory information to help prepare timely replenishment requests.',
        icon: Van
    }
]

const managementSteps = [
    {
        title: 'Receive and record',
        description: 'Log incoming medicines with the details staff need to identify each stock batch.'
    },
    {
        title: 'Monitor availability',
        description: 'Review quantities and expiry information to understand what is ready for dispensing.'
    },
    {
        title: 'Dispense responsibly',
        description: 'Record releases to beneficiaries and keep stock movement visible.'
    },
    {
        title: 'Review and replenish',
        description: 'Use reports and low-stock information to support planning for future supply.'
    }
]

const visitGuidelines = [
    {
        title: 'Bring your prescription',
        description: 'Bring your prescription or health record for review by Botika ng Bayan staff.',
        icon: NotebookPen
    },
    {
        title: 'Confirm eligibility',
        description: 'Ask staff whether you qualify as a beneficiary and if any documents are needed.',
        icon: CircleUser
    },
    {
        title: 'Check medicine availability',
        description: 'Staff will confirm the requested medicine and available stock before dispensing.',
        icon: Pill
    },
    {
        title: 'Keep dispensing records',
        description: 'Staff records medicine releases to help maintain accurate inventory information.',
        icon: ShieldCheck
    }
]

const beneficiarySteps = [
    {
        num: '01',
        title: 'Consult',
        desc: 'Present your prescription or health record to the Botika ng Bayan staff.'
    },
    {
        num: '02',
        title: 'Receive',
        desc: 'Staff will confirm availability and guide you through the dispensing process.'
    },
    {
        num: '03',
        title: 'Keep your records updated',
        desc: 'Your medicine dispensing and beneficiary records are documented in the system.'
    }
]

const staffSteps = [
    {
        num: '01',
        title: 'Sign in securely',
        desc: 'Use your authorized account to open the management dashboard.'
    },
    {
        num: '02',
        title: 'Review medicine stocks',
        desc: 'Check quantities, batch details, expiry dates, and inventory alerts.'
    },
    {
        num: '03',
        title: 'Record dispensing',
        desc: 'Document medicine releases so the inventory remains accurate.'
    },
    {
        num: '04',
        title: 'Plan replenishment',
        desc: 'Review reports and prepare restock requests for medicines that need replenishing.'
    }
]

const faqs = ref([
    {
        question: 'Do I need a prescription to receive medicine?',
        answer: "A valid prescription may be required depending on the medicine requested and the health center's guidelines.",
        open: false
    },
    {
        question: 'Who may qualify to receive medicine?',
        answer: 'Eligibility depends on Botika ng Bayan guidelines. Please consult the staff to confirm your requirements.',
        open: false
    },
    {
        question: 'How can I check if a medicine is available?',
        answer: 'Medicine availability may change as stocks are received and dispensed. Please contact or visit the Botika ng Bayan for the latest information.',
        open: false
    },
    {
        question: 'Where is the Botika ng Bayan located?',
        answer: 'The Botika ng Bayan featured on this site serves the community in Barangay Calumpang, Binangonan, Rizal.',
        open: false
    }
])
</script>

<template>
    <main class="home-page overflow-hidden bg-white antialiased">
        <section class="relative isolate 2xl:min-h-[953px] min-h-[700px] overflow-hidden bg-[#2032FF]">
            <img :src="pharmacyPhoto" alt="" aria-hidden="true"
                class="absolute inset-0 h-full w-full object-cover object-[68%_center]" />
            <div
                class="absolute inset-0 bg-gradient-to-b from-[#003d8d] via-[#003d8d] to-[#2032FF]/45 lg:bg-gradient-to-r lg:from-[#003d8d] lg:via-[#003d8d]/95 lg:via-55% lg:to-[#003d8d]/20">
            </div>
            <div class="absolute inset-0 bg-gradient-to-t from-[#101d68]/35 via-transparent to-[#2032FF]/20"></div>

            <div
                class="relative mx-auto grid min-h-[680px] max-w-7xl items-center px-5 2xl:px-0 pb-14 pt-28 md:pb-20 lg:grid-cols-2 lg:pt-64">
                <div class="max-w-2xl text-white">
                    <p
                        class="inline-flex items-center gap-2 rounded-full text-xs font-normal tracking-wide text-white backdrop-blur-md sm:text-sm">
                        <span class="h-2 w-2 rounded-full bg-white"></span>
                        Botika ng bayan · Binangonan, rizal
                    </p>
                    <h1
                        class="mt-6 max-w-xl text-4xl font-bold leading-[1.08] tracking-tight text-white sm:text-5xl lg:text-6xl">
                        Medicine management,
                        <span class="text-blue-100">with care and clarity.</span>
                    </h1>
                    <p class="mt-5 max-w-xl text-base leading-7 text-blue-50 sm:text-lg sm:leading-8">
                        BOTECHKA helps Botika ng Bayan organize medicine inventory, monitor
                        expiry dates,
                        and keep dispensing
                        records clear—supporting dependable service for the Binangonan community.
                    </p>
                    <div class="mt-8 flex flex-col gap-3 2xl:flex-row">
                        <RouterLink to="/login"
                            class="inline-flex min-h-12 items-center justify-center gap-2 rounded-lg bg-white px-6 py-3 text-sm font-semibold text-black transition hover:bg-emerald-500 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-white">
                            Sign in to BOTECHKA
                            <ArrowRight :size="17" />
                        </RouterLink>
                        <RouterLink to="/#services"
                            class="inline-flex min-h-12 items-center justify-center rounded-lg border border-white/20 bg-white/10 px-6 py-3 text-sm font-semibold text-white transition hover:bg-white/20 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-white">
                            Explore the system
                        </RouterLink>
                    </div>
                    <div
                        class="mt-8 flex flex-wrap items-center gap-x-6 gap-y-3 border-t border-white/10 pt-5 text-sm text-blue-50">
                        <span class="inline-flex items-center gap-2">
                            <ShieldCheck :size="17" class="text-white" />
                            Built for community medicine services
                        </span>
                        <span v-if="total > 0" class="inline-flex items-center gap-2">
                            <CircleUser :size="17" class="text-white" />
                            {{ beneficiaryCountLabel }} beneficiary records
                        </span>
                    </div>
                </div>
                <div class="hidden lg:block"></div>
            </div>
        </section>

        <section class="border-y border-slate-100 bg-white px-4">
            <div
                class="mx-auto flex max-w-7xl flex-col items-center justify-between gap-5 py-6 sm:px-8 md:flex-row lg:px-0">
                <div class="flex items-center gap-4">
                    <div>
                        <p class="text-sm font-semibold text-slate-800">Serving the Binangonan community</p>
                        <p class="mt-1 text-xs text-slate-500 sm:text-sm">A medicine management platform for Botika ng
                            Bayan in Barangay Calumpang.</p>
                    </div>
                </div>
                <div class="community-logos w-full md:w-[340px] md:shrink-0 lg:w-[460px] xl:w-[520px]"
                    aria-label="Community logos">
                    <div class="community-logo-track">
                        <div class="community-logo-group">
                            <img :src="municipalSeal" alt="Municipality of Binangonan"
                                class="h-12 w-auto shrink-0 object-contain" />
                            <img :src="botikaLogo" alt="BOTECHKA Botika ng Bayan"
                                class="h-12 w-auto shrink-0 object-contain" />
                            <img :src="phil" alt="" class="h-12 w-auto shrink-0 object-contain" />
                        </div>
                        <div class="community-logo-group" aria-hidden="true">
                            <img :src="municipalSeal" alt="" class="h-12 w-auto shrink-0 object-contain" />
                            <img :src="botikaLogo" alt="" class="h-12 w-auto shrink-0 object-contain" />
                            <img :src="phil" alt="" class="h-12 w-auto shrink-0 object-contain" />
                        </div>
                    </div>
                </div>
            </div>
        </section>

        <section id="about" class="scroll-mt-24 px-5 py-16 sm:px-8 md:py-20 lg:px-10">
            <div class="mx-auto grid max-w-7xl items-center gap-10 lg:grid-cols-2 lg:gap-16">
                <div class="flex min-h-[300px] items-center overflow-hidden rounded-2xl">
                    <img :src="homeIllustration" alt="BOTECHKA medicine inventory dashboard shown on a laptop"
                        class="w-full object-contain" />
                </div>
                <div>
                    <p class="text-xs font-bold uppercase tracking-[0.18em] text-[#2032FF]">About BOTECHKA</p>
                    <h2 class="mt-3 text-3xl font-bold leading-tight tracking-tight text-slate-950 sm:text-4xl">
                        Better visibility for essential community medicines.
                    </h2>
                    <p class="mt-5 text-base leading-7 text-slate-600">
                        BOTECHKA is a medicine management system designed around the daily work of Botika ng Bayan. It
                        brings inventory information, expiry monitoring, dispensing history, and operational reports
                        into one organized workspace.
                    </p>
                    <p class="mt-4 text-base leading-7 text-slate-600">
                        With clearer records, staff can focus on responsible stock handling and serving qualified
                        residents with care.
                    </p>
                    <div class="mt-7 grid gap-3 sm:grid-cols-2">
                        <div class="rounded-xl border border-slate-200 bg-white p-4">
                            <div class="flex items-center gap-2 text-sm font-semibold text-slate-800">
                                <NotebookPen :size="18" class="text-[#2032FF]" />
                                Organized records
                            </div>
                            <p class="mt-2 text-sm leading-6 text-slate-500">Keep medicine and dispensing details easy
                                to review.</p>
                        </div>
                        <div class="rounded-xl border border-slate-200 bg-white p-4">
                            <div class="flex items-center gap-2 text-sm font-semibold text-slate-800">
                                <Activity :size="18" class="text-[#2032FF]" />
                                Actionable visibility
                            </div>
                            <p class="mt-2 text-sm leading-6 text-slate-500">Use stock activity and alerts to support
                                daily decisions.</p>
                        </div>
                    </div>
                </div>
            </div>
        </section>

        <section id="services" class="scroll-mt-24 bg-gray-50 px-5 py-16 sm:px-8 md:py-20 lg:px-10">
            <div class="mx-auto max-w-7xl">
                <div class="mx-auto max-w-2xl text-center">
                    <p class="text-xs font-bold uppercase tracking-[0.18em] text-[#2032FF]">Key features</p>
                    <h2 class="mt-3 text-3xl font-bold tracking-tight text-slate-950 sm:text-4xl">Tools for safer, more
                        organized medicine management</h2>
                    <p class="mt-4 text-base leading-7 text-slate-600">Support the work from stock receiving to
                        dispensing, reporting, and replenishment planning.</p>
                </div>
                <div class="mt-10 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
                    <article v-for="feature in features" :key="feature.title" :id="feature.id"
                        class="scroll-mt-24 rounded-xl border border-slate-200 bg-white p-5 transition hover:border-blue-200 hover:shadow-sm sm:p-6">
                        <div class="flex h-11 w-11 items-center justify-center rounded-lg bg-blue-50 text-[#2032FF]">
                            <component :is="feature.icon" :size="21" />
                        </div>
                        <h3 class="mt-4 text-base font-semibold text-slate-900">{{ feature.title }}</h3>
                        <p class="mt-2 text-sm leading-6 text-slate-600">{{ feature.description }}</p>
                    </article>
                </div>
            </div>
        </section>

        <section class="px-5 py-12 sm:px-8 lg:px-10 bg-[#003d8d]">
            <div class="mx-auto max-w-7xl">
                <div class="relative isolate overflow-hidden rounded-2xl px-6 py-8 text-white">
                    <span aria-hidden="true"
                        class="pointer-events-none absolute -right-3 -top-14 font-serif text-[190px] leading-none text-white/10 sm:right-4 sm:-top-20 sm:text-[260px]">“</span>
                    <div class="relative flex flex-col items-start gap-4 sm:flex-row sm:items-center sm:gap-8">
                        <div
                            class="flex h-[4.5rem] w-[4.5rem] shrink-0 items-center justify-center overflow-hidden rounded-full border-4 border-white/30 bg-white p-2 sm:h-24 sm:w-24">
                            <img :src="municipalSeal" alt="Municipality of Binangonan seal"
                                class="h-full w-full object-contain" />
                        </div>
                        <div class="relative max-w-3xl min-w-0">
                            <p class="text-xs font-semibold uppercase tracking-[0.16em] text-blue-100">Our approach</p>
                            <h2 class="mt-1 text-lg font-bold tracking-tight sm:text-2xl lg:text-3xl">
                                Care, backed by clear records.
                            </h2>
                            <blockquote
                                class="mt-2 max-w-2xl text-sm leading-5 text-blue-50 sm:mt-3 sm:text-base sm:leading-7">
                                BOTECHKA helps staff keep medicine details organized
                                from receiving through dispensing,
                                ready for review.
                            </blockquote>
                        </div>
                    </div>
                </div>
            </div>
        </section>

        <section class="px-5 py-16 sm:px-8 md:py-20 lg:px-10">
            <div class="mx-auto max-w-7xl">
                <div class="grid gap-10 lg:grid-cols-[0.85fr_1.15fr] lg:items-start lg:gap-16">
                    <div class="lg:sticky lg:top-28">
                        <p class="text-xs font-bold uppercase tracking-[0.18em] text-[#2032FF]">Medicine management
                            overview</p>
                        <h2 class="mt-3 text-3xl font-bold leading-tight tracking-tight text-slate-950 sm:text-4xl">From
                            delivery to dispensing, every record matters.</h2>
                        <p class="mt-4 text-base leading-7 text-slate-600">
                            A consistent view of stock helps staff keep medicines accounted for, spot items that need
                            attention, and plan next steps with confidence.
                        </p>
                        <RouterLink to="/login"
                            class="mt-6 inline-flex items-center gap-2 text-sm font-semibold text-[#2032FF] hover:text-[#1728db]">
                            Sign in to manage inventory
                            <ArrowRight :size="16" />
                        </RouterLink>
                    </div>
                    <div class="divide-y divide-slate-200 rounded-2xl border border-slate-200 bg-white px-5 sm:px-7">
                        <article v-for="(step, index) in managementSteps" :key="step.title"
                            class="flex gap-4 py-5 sm:gap-5 sm:py-6">
                            <span
                                class="flex h-10 w-10 shrink-0 items-center justify-center rounded-lg bg-blue-50 text-sm font-bold text-[#2032FF]">
                                0{{ index + 1 }}
                            </span>
                            <div>
                                <h3 class="text-base font-semibold text-slate-900">{{ step.title }}</h3>
                                <p class="mt-1.5 text-sm leading-6 text-slate-600">{{ step.description }}</p>
                            </div>
                        </article>
                    </div>
                </div>
            </div>
        </section>

        <section id="guidelines" class="scroll-mt-24 bg-gray-50 px-5 py-16 sm:px-8 md:py-20 lg:px-10">
            <div class="mx-auto max-w-7xl">
                <div class="max-w-2xl">
                    <p class="text-xs font-bold uppercase tracking-[0.18em] text-[#2032FF]">Before your visit</p>
                    <h2 class="mt-3 text-3xl font-bold tracking-tight text-slate-950 sm:text-4xl">A few steps for a
                        smoother medicine visit</h2>
                    <p class="mt-4 text-base leading-7 text-slate-600">Botika ng Bayan staff can guide you through
                        eligibility, availability, and dispensing.</p>
                </div>
                <div class="mt-8 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
                    <article v-for="guideline in visitGuidelines" :key="guideline.title"
                        class="rounded-lg border border-slate-200/80 bg-white p-5 transition hover:border-slate-300">
                        <component :is="guideline.icon" :size="20" class="text-[#2032FF]" />
                        <h3 class="mt-4 text-sm font-semibold text-slate-900">{{ guideline.title }}</h3>
                        <p class="mt-2 text-sm leading-6 text-slate-600">{{ guideline.description }}</p>
                    </article>
                </div>
            </div>
        </section>

        <section id="community" class="scroll-mt-24 bg-gray-50 px-5 py-16 sm:px-8 md:py-20 lg:px-10">
            <div class="mx-auto grid max-w-7xl gap-10 lg:grid-cols-2 lg:items-start lg:gap-16">
                <div>
                    <p class="text-xs font-bold uppercase tracking-[0.18em] text-[#2032FF]">Why choose BOTECHKA</p>
                    <h2 class="mt-3 text-3xl font-bold leading-tight tracking-tight text-slate-950 sm:text-4xl">Designed
                        around public service and community health.</h2>
                    <p class="mt-4 text-base leading-7 text-slate-600">
                        BOTECHKA supports a dependable medicine program with practical tools for staff and transparent,
                        well-maintained operational records.
                    </p>
                    <ul class="mt-7 space-y-4">
                        <li v-for="value in [
                            'One workspace for medicine stock and dispensing records',
                            'Expiry and low-stock visibility to support timely action',
                            'Clearer information for accountable distribution',
                            'Built for the needs of Botika ng Bayan in Binangonan'
                        ]" :key="value" class="flex items-start gap-3 text-sm leading-6 text-slate-700">
                            <ShieldCheck :size="18" class="mt-0.5 shrink-0 text-[#2032FF]" />
                            {{ value }}
                        </li>
                    </ul>
                    <div class="mt-9 grid gap-3 sm:grid-cols-2 2xl:grid-cols-3">
                        <article v-for="audience in audiences" :key="audience.title"
                            class="rounded-xl border border-slate-200 bg-white p-4">
                            <component :is="audience.icon" :size="20" class="text-[#2032FF]" />
                            <h3 class="mt-3 text-sm font-semibold text-slate-900">{{ audience.title }}</h3>
                            <p class="mt-2 text-xs leading-5 text-slate-600">{{ audience.description }}</p>
                        </article>
                    </div>
                </div>
                <div class="rounded-2xl border border-slate-200 bg-white p-5 sm:p-7">
                    <p class="text-xs font-bold uppercase tracking-[0.18em] text-[#2032FF]">Helpful information</p>
                    <h2 class="mt-2 text-2xl font-bold tracking-tight text-slate-950">Frequently asked questions</h2>
                    <div class="mt-5 divide-y divide-slate-200">
                        <article v-for="faq in faqs" :key="faq.question" class="py-4">
                            <button type="button" class="flex w-full items-center justify-between gap-4 text-left"
                                :aria-expanded="faq.open" @click="faq.open = !faq.open">
                                <span class="text-sm font-semibold text-slate-800">{{ faq.question }}</span>
                                <span
                                    class="flex h-7 w-7 shrink-0 items-center justify-center rounded-full bg-blue-50 text-[#2032FF] transition"
                                    :class="{ 'rotate-45': faq.open }">+</span>
                            </button>
                            <p v-if="faq.open" class="mt-3 pr-10 text-sm leading-6 text-slate-600">{{ faq.answer }}</p>
                        </article>
                    </div>
                </div>
            </div>
        </section>

        <section id="how-it-works" class="scroll-mt-24 bg-gray-50 py-16 md:py-20 px-4">
            <div class="mx-auto max-w-7xl">
                <div class="mx-auto max-w-2xl text-center">
                    <p class="text-xs font-bold uppercase tracking-[0.18em] text-[#2032FF]">How it works</p>
                    <h2 class="mt-3 text-3xl font-bold tracking-tight text-slate-950 sm:text-4xl">
                        Clear steps. Better medicine service.
                    </h2>
                    <p class="mt-4 text-base leading-7 text-slate-600">
                        Simple, organized workflows for residents and the Botika ng Bayan team.
                    </p>
                </div>
                <div class="mx-auto mt-10 grid max-w-7xl gap-5 lg:grid-cols-2">
                    <article
                        class="relative isolate overflow-hidden rounded-2xl border border-white/20 bg-[#003d8d] p-5 text-white shadow-sm sm:p-7">
                        <span aria-hidden="true"
                            class="pointer-events-none absolute -right-2 -top-5 text-[110px] font-bold leading-none text-white/10 sm:text-[140px]">01</span>
                        <div class="relative">
                            <div class="flex items-start justify-between gap-3">
                                <div class="flex min-w-0 items-center gap-3">
                                    <CircleUser :size="21" class="shrink-0 text-white" />
                                    <div class="min-w-0">
                                        <p class="text-xs font-semibold uppercase tracking-wide text-blue-100">Para sa
                                            benepisyaryo</p>
                                        <h3 class="mt-1 text-lg font-bold text-white">Getting your medicine</h3>
                                    </div>
                                </div>
                                <span
                                    class="shrink-0 rounded-full bg-white/15 px-3 py-1.5 text-xs font-semibold text-white">
                                    {{ beneficiarySteps.length }} steps
                                </span>
                            </div>
                            <ol class="mt-7 grid gap-3">
                                <li v-for="step in beneficiarySteps" :key="step.num"
                                    class="rounded-xl border border-white/10 bg-white/10 p-4">
                                    <span
                                        class="flex h-8 w-8 items-center justify-center rounded-md border border-white/20 bg-white/10 text-xs font-bold text-white">
                                        {{ step.num }}
                                    </span>
                                    <div class="mt-3 min-w-0">
                                        <h4 class="text-sm font-semibold text-white">{{ step.title }}</h4>
                                        <p class="mt-1 text-sm leading-6 text-blue-100">{{ step.desc }}</p>
                                    </div>
                                </li>
                            </ol>
                        </div>
                    </article>

                    <article
                        class="relative isolate overflow-hidden rounded-2xl border border-slate-200 bg-white p-5 text-slate-900 shadow-sm sm:p-7">
                        <span aria-hidden="true"
                            class="pointer-events-none absolute -right-2 -top-5 text-[110px] font-bold leading-none text-[#2032FF]/10 sm:text-[140px]">02</span>
                        <div class="relative">
                            <div class="flex items-start justify-between gap-3">
                                <div class="flex min-w-0 items-center gap-3">
                                    <Stethoscope :size="21" class="shrink-0 text-[#2032FF]" />
                                    <div class="min-w-0">
                                        <p class="text-xs font-semibold uppercase tracking-wide text-[#2032FF]">Para sa
                                            staff</p>
                                        <h3 class="mt-1 text-lg font-bold text-slate-900">Managing medicine supply</h3>
                                    </div>
                                </div>
                                <span
                                    class="shrink-0 rounded-full bg-white px-3 py-1.5 text-xs font-semibold text-[#2032FF]">
                                    {{ staffSteps.length }} steps
                                </span>
                            </div>
                            <ol class="mt-7 grid gap-3">
                                <li v-for="step in staffSteps" :key="step.num"
                                    class="rounded-xl border border-slate-200 bg-slate-50 p-4">
                                    <span
                                        class="flex h-8 w-8 items-center justify-center rounded-md border border-blue-100 bg-white text-xs font-bold text-[#2032FF]">
                                        {{ step.num }}
                                    </span>
                                    <div class="mt-3 min-w-0">
                                        <h4 class="text-sm font-semibold text-slate-900">{{ step.title }}</h4>
                                        <p class="mt-1 text-sm leading-6 text-slate-600">{{ step.desc }}</p>
                                    </div>
                                </li>
                            </ol>
                        </div>
                    </article>
                </div>
            </div>
        </section>

        <section id="contact" class="scroll-mt-24 bg-white px-5 py-14 sm:px-8 md:py-20 lg:px-10">
            <div class="mx-auto grid max-w-7xl items-center gap-8 lg:grid-cols-[1fr_0.9fr] lg:gap-14">
                <div class="max-w-2xl">
                    <p class="text-xs font-bold uppercase tracking-[0.18em] text-[#2032FF]">Botika ng Bayan ·
                        Binangonan, Rizal</p>
                    <h2 class="mt-3 text-2xl font-bold leading-tight tracking-tight text-slate-950 sm:text-3xl">
                        Questions about medicine services or using BOTECHKA?
                    </h2>
                    <p class="mt-3 text-sm leading-6 text-slate-600 sm:text-base">
                        Contact the Botika ng Bayan team for information about eligibility, medicine availability,
                        or program guidelines.
                    </p>
                    <a href="mailto:support@botechka.local"
                        class="mt-6 inline-flex min-h-12 items-center justify-center gap-2 rounded-lg bg-[#003d8d] px-5 py-3 text-sm font-semibold text-white transition hover:bg-blue-800 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[#2032FF]">
                        <Mail :size="17" />
                        Contact the team
                        <ArrowRight :size="16" />
                    </a>
                </div>

                <aside class="relative isolate min-h-[280px] overflow-hidden rounded-2xl bg-[#2032FF] sm:min-h-[320px]">
                    <img :src="pharmacyPhoto" alt="" aria-hidden="true"
                        class="absolute inset-0 h-full w-full object-cover object-center" />
                    <div class="absolute inset-0 bg-gradient-to-t from-[#101d68]/95 via-[#2032FF]/45 to-[#2032FF]/10">
                    </div>
                    <div
                        class="relative flex min-h-[280px] flex-col items-start justify-end p-5 text-white sm:min-h-[320px] sm:p-7">
                        <span
                            class="mb-4 flex h-11 w-11 items-center justify-center rounded-full border border-white/30 bg-white/15">
                            <MapPin :size="20" />
                        </span>
                        <p class="text-xs font-semibold uppercase tracking-[0.16em] text-blue-100">Our location</p>
                        <h3 class="mt-1 text-xl font-bold sm:text-2xl">Botika ng Bayan</h3>
                        <p class="mt-2 text-sm leading-6 text-blue-50">Barangay Calumpang,<br />Binangonan, Rizal</p>
                        <a href="https://www.google.com/maps/search/?api=1&amp;query=Barangay+Calumpang%2C+Binangonan%2C+Rizal"
                            target="_blank" rel="noopener noreferrer"
                            class="mt-4 inline-flex items-center gap-2 text-sm font-semibold text-white underline decoration-white/50 underline-offset-4 transition hover:decoration-white">
                            View on map
                            <ArrowRight :size="15" />
                        </a>
                    </div>
                </aside>
            </div>
        </section>
    </main>
</template>

<style scoped>
.home-page {
    --page-ink: #1d2c44;
    --page-body: #56677c;
    --page-muted: #66778d;
    --page-accent: #3349c3;
    --page-accent-hover: #293ba5;
    --page-inverse: #f8faff;
    --page-inverse-soft: #e2eaff;
    --page-highlight: #f5fff7;
    color: var(--page-body);
}

.home-page .text-slate-950,
.home-page .text-slate-900,
.home-page .text-slate-800 {
    color: var(--page-ink);
}

.home-page .text-slate-700,
.home-page .text-slate-600 {
    color: var(--page-body);
}

.home-page .text-slate-500 {
    color: var(--page-muted);
}

.home-page .text-white {
    color: var(--page-inverse);
}

.home-page .text-slate-50 {
    color: var(--page-highlight);
}

.home-page .text-blue-50,
.home-page .text-blue-100 {
    color: var(--page-inverse-soft);
}

.home-page [class~="text-[#2032FF]"] {
    color: var(--page-accent);
}

.home-page [class~="text-[#1728db]"],
.home-page .text-blue-800 {
    color: var(--page-accent-hover);
}

.community-logos {
    overflow: hidden;
    -webkit-mask-image: linear-gradient(to right, transparent, #000 12%, #000 88%, transparent);
    mask-image: linear-gradient(to right, transparent, #000 12%, #000 88%, transparent);
}

.community-logo-track,
.community-logo-group {
    display: flex;
    align-items: center;
}

.community-logo-track {
    width: max-content;
    animation: community-logo-scroll 24s linear infinite;
}

.community-logo-group {
    flex-shrink: 0;
    gap: 2rem;
    padding-right: 2rem;
}

@keyframes community-logo-scroll {
    to {
        transform: translateX(-50%);
    }
}

@media (prefers-reduced-motion: reduce) {
    .community-logo-track {
        animation: none;
    }
}
</style>
