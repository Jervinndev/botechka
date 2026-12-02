<script setup>
import { nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import gsap from 'gsap'
import Sidebar from '../admin/sidebar.vue'

const route = useRoute()
const pageContainer = ref(null)
let routeAnimation

watch(
    () => route.fullPath,
    async () => {
        await nextTick()
        routeAnimation?.kill()
        routeAnimation = gsap.fromTo(
            pageContainer.value,
            { opacity: 0, y: 14 },
            {
                opacity: 1,
                y: 0,
                duration: 0.45,
                ease: 'power2.out',
                clearProps: 'transform,opacity'
            }
        )
    },
    { immediate: true }
)

onBeforeUnmount(() => routeAnimation?.kill())
</script>

<template>
    <section class="flex min-h-dvh flex-col bg-gray-100 md:h-dvh md:flex-row">
        <Sidebar :is-beneficiary-layout="true" />
        <div class="h-16 shrink-0 md:hidden" aria-hidden="true"></div>
        <main ref="pageContainer" class="min-w-0 flex-1 p-4 pt-0 md:pt-4 md:overflow-auto">
            <router-view />
        </main>
    </section>
</template>