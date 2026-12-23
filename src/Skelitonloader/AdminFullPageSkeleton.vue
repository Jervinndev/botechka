<script setup>
defineProps({
    variant: {
        type: String,
        default: 'table'
    }
})
</script>

<template>
    <section class="w-full animate-pulse font-inter" aria-label="Loading page content">
        <div class="flex items-start justify-between gap-4">
            <div>
                <div class="mb-2 h-5 w-40 rounded-md bg-gray-200"></div>
                <div class="h-3 w-64 max-w-[70vw] rounded-md bg-gray-100"></div>
            </div>
            <div class="h-9 w-9 rounded-full bg-gray-200"></div>
        </div>

        <template v-if="variant === 'notification'">
            <div class="mt-5 flex flex-col gap-3 rounded-xl border border-gray-100 bg-white p-4 sm:flex-row">
                <div class="h-10 w-full rounded-md bg-gray-100 sm:max-w-md"></div>
                <div class="ml-auto h-10 w-28 rounded-md bg-gray-100"></div>
                <div class="h-10 w-28 rounded-md bg-gray-100"></div>
            </div>
            <div class="mt-4 overflow-hidden rounded-xl border border-gray-100 bg-white">
                <div class="flex gap-6 border-b border-gray-100 px-5 py-4">
                    <div v-for="tab in 4" :key="tab" class="h-4 w-20 rounded-md bg-gray-100"></div>
                </div>
                <div v-for="row in 7" :key="row" class="flex items-start gap-4 border-b border-gray-100 p-5 last:border-b-0">
                    <div class="h-10 w-10 shrink-0 rounded-xl bg-gray-200"></div>
                    <div class="flex-1">
                        <div class="h-4 w-2/5 rounded-md bg-gray-200"></div>
                        <div class="mt-3 h-3 w-4/5 rounded-md bg-gray-100"></div>
                        <div class="mt-3 h-7 w-24 rounded-md bg-gray-100"></div>
                    </div>
                </div>
            </div>
        </template>

        <template v-else-if="variant === 'dispensing'">
            <div class="mt-5 grid grid-cols-1 gap-4 2xl:grid-cols-2">
                <div class="rounded-xl border border-gray-100 bg-white p-5">
                    <div class="h-5 w-36 rounded-md bg-gray-200"></div>
                    <div class="mt-5 h-11 rounded-md bg-gray-100"></div>
                    <div class="mt-4 grid grid-cols-2 gap-3">
                        <div v-for="field in 6" :key="field" class="h-11 rounded-md bg-gray-100"></div>
                    </div>
                    <div class="mt-5 h-12 rounded-md bg-gray-200"></div>
                </div>
                <div class="rounded-xl border border-gray-100 bg-white p-5">
                    <div class="h-5 w-44 rounded-md bg-gray-200"></div>
                    <div class="mt-5 h-11 rounded-md bg-gray-100"></div>
                    <div v-for="row in 5" :key="row" class="mt-3 h-12 rounded-md bg-gray-100"></div>
                </div>
            </div>
            <div class="mt-4 overflow-hidden rounded-xl border border-gray-100 bg-white">
                <div class="grid grid-cols-8 gap-4 bg-blue-700 p-4">
                    <div v-for="column in 8" :key="column" class="h-3 rounded-md bg-blue-500/60"></div>
                </div>
                <div v-for="row in 6" :key="row" class="grid grid-cols-8 gap-4 border-b border-gray-100 p-4 last:border-b-0">
                    <div v-for="column in 8" :key="column" class="h-4 rounded-md bg-gray-100"></div>
                </div>
            </div>
        </template>

        <template v-else-if="variant === 'cards'">
            <div class="mt-5 grid grid-cols-1 gap-4 md:grid-cols-3">
                <div v-for="card in 3" :key="card" class="h-32 rounded-xl border border-gray-100 bg-white p-4">
                    <div class="h-9 w-9 rounded-lg bg-gray-200"></div>
                    <div class="mt-5 h-4 w-28 rounded-md bg-gray-200"></div>
                    <div class="mt-3 h-6 w-16 rounded-md bg-gray-100"></div>
                </div>
            </div>
            <div class="mt-4 h-14 rounded-xl border border-gray-100 bg-white p-3">
                <div class="h-8 w-full rounded-md bg-gray-100"></div>
            </div>
            <div class="mt-4 grid grid-cols-1 gap-4 md:grid-cols-3">
                <div v-for="card in 6" :key="card" class="h-36 rounded-xl border border-gray-100 bg-white p-5">
                    <div class="h-4 w-2/5 rounded-md bg-gray-200"></div>
                    <div class="mt-4 h-3 w-3/4 rounded-md bg-gray-100"></div>
                    <div class="mt-5 h-3 rounded-full bg-gray-100"></div>
                    <div class="mt-4 h-3 w-1/3 rounded-md bg-gray-100"></div>
                </div>
            </div>
        </template>

        <template v-else>
            <div class="mt-5 flex flex-col gap-3 rounded-xl border border-gray-100 bg-white p-3 sm:flex-row">
                <div class="h-10 w-full rounded-md bg-gray-100 sm:max-w-md"></div>
                <div class="ml-auto h-10 w-32 rounded-md bg-gray-100"></div>
                <div class="h-10 w-32 rounded-md bg-gray-100"></div>
            </div>
            <div class="mt-4 flex gap-2 overflow-hidden rounded-md bg-white p-2">
                <div v-for="tab in 5" :key="tab" class="h-9 w-24 shrink-0 rounded-md bg-gray-100"></div>
            </div>
            <div class="mt-4 overflow-hidden rounded-xl border border-gray-100 bg-white">
                <div class="grid grid-cols-6 gap-4 bg-blue-700 p-4">
                    <div v-for="column in 6" :key="column" class="h-3 rounded-md bg-blue-500/60"></div>
                </div>
                <div v-for="row in 7" :key="row" class="grid grid-cols-6 gap-4 border-b border-gray-100 p-4 last:border-b-0">
                    <div v-for="column in 6" :key="column" class="h-4 rounded-md bg-gray-100"></div>
                </div>
            </div>
        </template>
    </section>
</template>
