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
        const animationTarget = pageContainer.value?.querySelector('.settings-content') ?? pageContainer.value
        if (!animationTarget) return

        routeAnimation = gsap.fromTo(
            animationTarget,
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
    <section class="flex min-h-dvh flex-col bg-gray-100 md:h-dvh md:min-h-0 md:flex-row md:overflow-hidden">
        <!-- Sidebar -->
        <Sidebar class="md:h-full md:min-h-0 md:shrink-0 md:self-stretch" />
        <div class="h-16 shrink-0 md:hidden mt-3" aria-hidden="true"></div>
        <!-- Main content -->
        <main ref="pageContainer"
            class="min-w-0 flex-1 p-4 pt-0 md:h-full md:min-h-0 md:overflow-x-hidden md:overflow-y-auto md:pt-4">
            <router-view />
        </main>
    </section>
</template>
