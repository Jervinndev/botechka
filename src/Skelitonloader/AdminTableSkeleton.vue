<template>
    <section class="w-full animate-pulse font-inter" aria-label="Loading table">
        <div data-page-header class="flex items-start justify-between gap-4">
            <div>
                <div class="mb-2 h-5 w-36 rounded-md bg-gray-200"></div>
                <div class="h-3 w-52 max-w-full rounded-md bg-gray-100"></div>
            </div>
            <div class="h-9 w-9 rounded-full bg-gray-200"></div>
        </div>
        <div data-page-section class="mt-4 rounded-xl bg-white p-2">
            <div class="h-10 rounded-md bg-gray-100"></div>
        </div>
        <div data-page-section class="mt-4 overflow-hidden rounded-xl border border-gray-100 bg-white">
            <div class="grid grid-cols-6 gap-4 bg-blue-700 p-4">
                <div v-for="column in 6" :key="column" class="h-3 rounded-md bg-blue-500/60"></div>
            </div>
            <div v-for="row in 7" :key="row" data-page-row
                class="grid grid-cols-6 gap-4 border-b border-gray-100 p-4 last:border-b-0">
                <div v-for="column in 6" :key="column" class="h-4 rounded-md bg-gray-100"></div>
            </div>
        </div>
    </section>
</template>
