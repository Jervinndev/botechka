<script setup>
defineProps({
    variant: {
        type: String,
        default: 'staff'
    }
})
</script>

<template>
    <section class="w-full animate-pulse font-inter" aria-label="Loading profile">
        <div class="flex items-start justify-between gap-4">
            <div>
                <div class="mb-2 h-5 w-44 rounded-md bg-gray-200"></div>
                <div class="h-3 w-64 max-w-[70vw] rounded-md bg-gray-100"></div>
            </div>
            <div class="h-11 w-11 rounded-xl bg-gray-200"></div>
        </div>

        <template v-if="variant === 'beneficiary'">
            <div class="mx-auto mt-6 max-w-3xl rounded-xl border border-slate-200 bg-white p-5 sm:p-6">
                <div class="flex items-start justify-between">
                    <div>
                        <div class="h-5 w-40 rounded-md bg-gray-200"></div>
                        <div class="mt-3 h-3 w-64 max-w-[60vw] rounded-md bg-gray-100"></div>
                    </div>
                    <div class="h-7 w-24 rounded-full bg-gray-100"></div>
                </div>
                <div class="mt-5 grid gap-4 sm:grid-cols-2">
                    <div v-for="field in 12" :key="field" class="space-y-2">
                        <div class="h-3 w-24 rounded-md bg-gray-100"></div>
                        <div class="h-10 rounded-lg bg-gray-100"></div>
                    </div>
                </div>
            </div>
        </template>

        <template v-else>
            <div class="mt-6 grid items-start gap-4 xl:grid-cols-[minmax(245px,0.78fr)_minmax(0,2fr)]">
                <div class="space-y-4">
                    <div class="h-56 rounded-2xl border border-slate-200 bg-white p-5">
                        <div class="mx-auto h-20 w-20 rounded-full bg-gray-200"></div>
                        <div class="mx-auto mt-4 h-4 w-32 rounded-md bg-gray-200"></div>
                        <div class="mx-auto mt-3 h-6 w-24 rounded-full bg-gray-100"></div>
                        <div class="mt-6 grid grid-cols-3 gap-3 border-t border-gray-100 pt-5">
                            <div v-for="stat in 3" :key="stat" class="h-12 rounded-md bg-gray-100"></div>
                        </div>
                    </div>
                    <div class="rounded-2xl border border-slate-200 bg-white p-5">
                        <div class="h-4 w-36 rounded-md bg-gray-200"></div>
                        <div v-for="row in 5" :key="row" class="mt-5 flex items-center gap-3">
                            <div class="h-9 w-9 rounded-lg bg-gray-100"></div>
                            <div class="flex-1 space-y-2">
                                <div class="h-3 w-24 rounded-md bg-gray-100"></div>
                                <div class="h-4 w-3/4 rounded-md bg-gray-200"></div>
                            </div>
                        </div>
                    </div>
                </div>
                <div class="rounded-2xl border border-slate-200 bg-white p-5">
                    <div class="h-5 w-44 rounded-md bg-gray-200"></div>
                    <div class="mt-3 h-3 w-64 rounded-md bg-gray-100"></div>
                    <div class="mt-5 flex items-center gap-4 rounded-xl bg-gray-50 p-4">
                        <div class="h-14 w-14 rounded-full bg-gray-200"></div>
                        <div class="flex-1 space-y-3">
                            <div class="h-4 w-32 rounded-md bg-gray-200"></div>
                            <div class="h-3 w-48 max-w-full rounded-md bg-gray-100"></div>
                        </div>
                    </div>
                    <div class="mt-5 grid gap-4 sm:grid-cols-2">
                        <div v-for="field in 8" :key="field" class="space-y-2">
                            <div class="h-3 w-24 rounded-md bg-gray-100"></div>
                            <div class="h-10 rounded-lg bg-gray-100"></div>
                        </div>
                    </div>
                </div>
            </div>
        </template>
    </section>
</template>
