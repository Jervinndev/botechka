<template>
    <section class="w-full animate-pulse font-inter" aria-label="Loading cards">
        <div data-page-header class="flex items-start justify-between gap-4">
            <div>
                <div class="mb-2 h-5 w-36 rounded-md bg-gray-200"></div>
                <div class="h-3 w-52 max-w-full rounded-md bg-gray-100"></div>
            </div>
            <div class="h-9 w-9 rounded-full bg-gray-200"></div>
        </div>
        <div data-page-section class="mt-4 grid grid-cols-1 gap-4 md:grid-cols-2 lg:grid-cols-4">
            <div v-for="card in 4" :key="card" data-page-card
                class="h-28 rounded-xl border border-gray-100 bg-white p-4">
                <div class="h-9 w-9 rounded-lg bg-gray-200"></div>
                <div class="mt-4 h-4 w-24 rounded-md bg-gray-200"></div>
                <div class="mt-2 h-6 w-16 rounded-md bg-gray-100"></div>
            </div>
        </div>
        <div data-page-section class="mt-4 h-72 rounded-xl border border-gray-100 bg-white p-5">
            <div class="h-4 w-40 rounded-md bg-gray-200"></div>
            <div class="mt-5 h-56 rounded-lg bg-gray-100"></div>
        </div>
    </section>
</template>
