<script setup>
import { ref, onMounted } from 'vue'
import { Eye, MapPin, Mail, Clock2, ChevronLeft, ChevronRight } from '@lucide/vue'
import pharmacyPhoto from '../assets/Botikangbayan-BlXzJ0En.jpg'
import homeIllustration from '../assets/857372821_122145522165141338_7900095138390263418_n.jpg'
import municipalSeal from '../assets/514063935_748733631005529_1252534846408288334_n(1).jpg'


const visionMissionItems = [
    {
        title: 'VISION',
        description: 'Isang Botika ng Bayan na walang naaantalang suplay ng gamot — suportado ng teknolohiyang nagbibigay-daan sa mas episyenteng paglilingkod sa komunidad ng Calumpang.',
        icon: Eye
    },
    {
        title: 'MISSION',
        description: 'Magbigay ng real-time na kakayahan sa pagsubaybay ng imbentaryo, pagtataya ng suplay, at pamamahagi ng gamot upang walang residente ang mabale-wala dahil sa kakulangan sa stock.',
        icon: MapPin
    }
]

const objectivesItems = [
    {
        title: 'OBJECTIVES',
        description: 'Masubaybayan nang maayos ang mga batch numbers, manufacturing dates, at expiration dates ng bawat gamot.',
        icon: Mail
    },
    {
        title: 'CORE VALUES',
        description: 'Dedikasyon sa serbisyong pampublikong kalusugan, katumpakan sa datos, at mabilis na pagtugon sa pangangailangan.',
        icon: Clock2
    }
]

const purposeCards = [...visionMissionItems, ...objectivesItems]
const purposeCardsRail = ref(null)

function scrollPurposeCards(direction) {
    const rail = purposeCardsRail.value
    if (!rail) return

    rail.scrollBy({ left: direction * rail.clientWidth * 0.8, behavior: 'smooth' })
}

onMounted(() => {
    const rail = purposeCardsRail.value
    const featuredCard = rail?.children[1]
    if (!rail || !featuredCard) return

    rail.scrollLeft = featuredCard.offsetLeft - (rail.clientWidth - featuredCard.clientWidth) / 2
})

const faq = [
    {
        question: 'Ano ang BoTechka?',
        answer: 'Ang BoTechka ay isang inventory management system na ginawa para sa Botika ng Bayan sa Barangay Calumpang, Binangonan, Rizal. Tinutulungan nito ang staff na subaybayan ang stock levels, batch numbers, expiration dates, at demand forecasting ng mga gamot.'
    },
    {
        question: 'Sino ang maaaring gumamit ng sistema?',
        answer: 'Ang BoTechka ay para sa mga admin at staff ng Botika ng Bayan na namamahala ng inventory, dispensing, at reports. Kailangan ng isang authorized account para makapag-log in sa dashboard.'
    },
    {
        question: 'Paano gumagana ang inventory forecasting?',
        answer: 'Sinusuri ng sistema ang kasaysayan ng dispensing para tantiyahin kung aling mga gamot ang mabilis o mabagal maubos, para makapaghanda nang maaga ang Botika ng Bayan staff sa mga restock request.'
    },
    {
        question: 'May bayad ba ang paggamit ng BoTechka?',
        answer: 'Hindi. Ang BoTechka ay isang internal na sistema para sa Botika ng Bayan, walang bayad ang paggamit nito para sa Botika ng Bayan staff.'
    },
    {
        question: 'Paano ako makakakuha ng account?',
        answer: 'Mag-click sa "Get Started" o "Register" button sa itaas, punan ang iyong impormasyon, at piliin ang iyong role. Kakailanganin ng approval mula sa Botika ng Bayan admin bago maka-access sa buong dashboard.'
    }
]


</script>

<template>
    <main class="bg-white antialiased">
        <section class="px-5 pb-14 pt-28 sm:px-8 sm:pb-20 sm:pt-32 lg:px-10 lg:pt-56">
            <div class="mx-auto grid max-w-7xl items-center gap-10 lg:grid-cols-[1fr_1.05fr] lg:gap-16">
                <div class="grid min-w-0 grid-cols-2 gap-3 sm:gap-4">
                    <figure
                        class="relative col-span-2 min-h-[220px] overflow-hidden rounded-2xl bg-slate-100 sm:min-h-[300px]">
                        <img :src="pharmacyPhoto" alt="Botika ng Bayan in Barangay Calumpang"
                            class="absolute inset-0 h-full w-full object-cover object-center" />
                        <div
                            class="absolute inset-0 bg-gradient-to-t from-slate-950/70 via-slate-950/10 to-transparent">
                        </div>
                        <figcaption class="absolute bottom-0 left-0 p-4 text-white sm:p-6">
                            <p class="text-xs font-semibold uppercase tracking-[0.16em] text-blue-100">Botika ng Bayan
                            </p>
                            <p class="mt-1 text-lg font-bold sm:text-xl">Serbisyong pangkalusugan para sa komunidad</p>
                        </figcaption>
                    </figure>
                    <div
                        class="flex min-h-[132px] items-center justify-between gap-2 rounded-2xl bg-blue-700 p-4 sm:min-h-[160px] sm:p-5">
                        <div class="min-w-0">
                            <p class="text-xs font-semibold uppercase tracking-wide text-slate-50">Serving</p>
                            <p class="mt-2 text-base font-bold leading-tight text-slate-200 sm:text-lg">
                                Calumpang,<br />Binangonan</p>
                        </div>
                        <img :src="municipalSeal" alt="Municipality of Binangonan seal"
                            class="h-11 w-11 shrink-0 object-cover sm:h-14 sm:w-14" />
                    </div>
                    <div
                        class="flex min-h-[132px] items-center justify-center overflow-hidden rounded-2xl bg-[#F0F4FF] sm:min-h-[160px] ">
                        <img :src="homeIllustration" alt="BOTECHKA medicine inventory dashboard"
                            class="h-full max-h-40 w-full object-cover" />
                    </div>
                </div>

                <div class="min-w-0">
                    <p class="text-xs font-bold uppercase tracking-[0.18em] text-[#2032FF]">Tungkol sa BOTECHKA</p>
                    <h1
                        class="mt-4 text-3xl font-bold leading-tight tracking-tight text-slate-950 sm:text-4xl lg:text-5xl">
                        Mas malinaw na pamamahala ng gamot para sa komunidad.
                    </h1>
                    <p class="mt-5 max-w-2xl text-base leading-7 text-slate-600 sm:text-lg sm:leading-8">
                        Ang BoTechka ay isang sistema para sa inventory management, pagsubaybay ng dispensing,
                        at pagpaplano ng suplay. Tinutulungan nito ang Botika ng Bayan sa Binangonan, Rizal na
                        mapanatili ang organisado at maaasahang talaan ng mga gamot.
                    </p>
                    <div class="mt-6 flex items-center gap-3 border-t border-slate-200 pt-5">
                        <img :src="municipalSeal" alt="" aria-hidden="true" class="h-11 w-11 shrink-0 object-contain" />
                        <div>
                            <p class="text-sm font-semibold text-slate-900">Botika ng Bayan</p>
                            <p class="mt-0.5 text-sm text-slate-500">Barangay Calumpang · Binangonan, Rizal</p>
                        </div>
                    </div>
                    <div class="mt-6 flex flex-wrap gap-2">
                        <span
                            class="rounded-full bg-blue-50 px-3 py-1.5 text-xs font-semibold text-[#2032FF]">Inventory</span>
                        <span class="rounded-full bg-blue-50 px-3 py-1.5 text-xs font-semibold text-[#2032FF]">Expiry
                            monitoring</span>
                        <span
                            class="rounded-full bg-blue-50 px-3 py-1.5 text-xs font-semibold text-[#2032FF]">Dispensing
                            records</span>
                    </div>
                    <div class="mt-7 flex flex-col gap-3 sm:flex-row">
                        <router-link to="/#services"
                            class="inline-flex min-h-12 items-center justify-center rounded-lg bg-[#2032FF] px-5 py-3 text-sm font-semibold text-white transition hover:bg-blue-800">
                            Tingnan ang serbisyo
                        </router-link>
                        <router-link to="/#contact"
                            class="inline-flex min-h-12 items-center justify-center rounded-lg border border-slate-200 bg-white px-5 py-3 text-sm font-semibold text-slate-700 transition hover:border-blue-200 hover:text-[#2032FF]">
                            Makipag-ugnayan
                        </router-link>
                    </div>
                </div>
            </div>
        </section>

        <section class="overflow-hidden bg-white px-0 py-12 sm:py-16">
            <div class="mx-auto max-w-6xl">
                <div class="px-5 text-center sm:px-8">
                    <p class="text-xs font-bold uppercase tracking-[0.18em] text-[#2032FF]">Ang gabay ng BOTECHKA</p>
                    <h2 class="mt-3 text-2xl font-bold tracking-tight text-slate-950 sm:text-3xl">
                        Mga prinsipyong nagpapatibay sa aming serbisyo
                    </h2>
                    <p class="mx-auto mt-3 max-w-2xl text-sm leading-6 text-slate-600 sm:text-base sm:leading-7">
                        Nakabatay ang aming trabaho sa maaasahang suplay, responsableng pamamahala, at serbisyong inuuna
                        ang komunidad.
                    </p>
                </div>

                <div ref="purposeCardsRail" aria-label="Mga prinsipyo ng BoTechka"
                    class="purpose-cards-rail mt-8 flex snap-x snap-mandatory gap-4 overflow-x-auto px-[calc((100%-min(100%,72rem))/2+1.25rem)] pb-4 sm:mt-10 sm:px-8 lg:px-10">
                    <article v-for="(item, index) in purposeCards" :key="item.title"
                        class="flex min-h-64 w-[min(78vw,320px)] shrink-0 snap-center flex-col rounded-2xl p-6 sm:min-h-72 sm:p-7"
                        :class="index === 1 ? 'bg-[#2032FF] text-white' : 'border border-blue-100 bg-[#F0F4FF] text-slate-900'">
                        <div class="flex h-11 w-11 items-center justify-center rounded-full"
                            :class="index === 1 ? 'bg-white/15 text-white' : 'bg-white text-[#2032FF]'">
                            <component :is="item.icon" class="h-5 w-5" />
                        </div>
                        <h3 class="mt-5 text-base font-bold tracking-wide"
                            :class="index === 1 ? 'text-white' : 'text-slate-900'">
                            {{ item.title }}
                        </h3>
                        <p class="mt-3 text-sm leading-6" :class="index === 1 ? 'text-blue-50' : 'text-slate-600'">
                            {{ item.description }}
                        </p>
                    </article>
                </div>

                <div class="mt-1 flex justify-center gap-2">
                    <button type="button" aria-label="I-scroll pakaliwa ang mga prinsipyo"
                        class="flex h-10 w-10 items-center justify-center rounded-full border border-slate-200 text-slate-600 transition hover:border-[#2032FF] hover:text-[#2032FF] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[#2032FF]"
                        @click="scrollPurposeCards(-1)">
                        <ChevronLeft :size="18" />
                    </button>
                    <button type="button" aria-label="I-scroll pakanan ang mga prinsipyo"
                        class="flex h-10 w-10 items-center justify-center rounded-full border border-slate-200 text-slate-600 transition hover:border-[#2032FF] hover:text-[#2032FF] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[#2032FF]"
                        @click="scrollPurposeCards(1)">
                        <ChevronRight :size="18" />
                    </button>
                </div>
            </div>
        </section>

        <section class="bg-[#F7F9FF] px-5 py-14 sm:px-8 sm:py-16 lg:px-10">
            <div class="mx-auto max-w-3xl text-center">
                <span
                    class="inline-flex items-center gap-2 text-xs font-bold uppercase tracking-[0.18em] text-[#2032FF]">
                    <svg xmlns="http://www.w3.org/2000/svg" class="h-4 w-4" viewBox="0 0 24 24" fill="none"
                        stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
                        <circle cx="12" cy="12" r="10" />
                        <path d="M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3" />
                        <path d="M12 17h.01" />
                    </svg>
                    FAQ
                </span>
                <h2 class="mt-3 text-3xl font-bold tracking-tight text-slate-950">Frequently Asked Questions</h2>
                <p class="mt-2 text-base leading-7 text-slate-600">Everything you need to know about BoTechka.</p>
                <div
                    class="mt-8 overflow-hidden rounded-2xl border border-slate-200 bg-white text-left divide-y divide-slate-200">
                    <details v-for="(faq, index) in faq" :key="index" class="group px-5 sm:px-7">
                        <summary class="flex list-none cursor-pointer items-center justify-between gap-4 py-5">
                            <span class="text-base font-semibold text-slate-800">{{ faq.question }}</span>
                            <span
                                class="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-blue-50 text-[#2032FF] transition-transform duration-300 group-open:rotate-45">
                                <svg xmlns="http://www.w3.org/2000/svg" class="h-4 w-4" viewBox="0 0 24 24" fill="none"
                                    stroke="currentColor" stroke-width="2" stroke-linecap="round"
                                    stroke-linejoin="round">
                                    <path d="M5 12h14" />
                                    <path d="M12 5v14" />
                                </svg>
                            </span>
                        </summary>
                        <p class="pb-5 text-sm leading-6 text-slate-600">
                            {{ faq.answer }}
                        </p>
                    </details>
                </div>
            </div>
        </section>
    </main>
</template>

<style scoped>
.purpose-cards-rail {
    scrollbar-width: none;
}

.purpose-cards-rail::-webkit-scrollbar {
    display: none;
}
</style>