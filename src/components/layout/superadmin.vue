<script setup>
import Sidebar from '../admin/sidebar.vue'
</script>

<template>
    <section class="flex min-h-dvh flex-col overflow-hidden bg-gray-100 md:h-dvh md:flex-row">
        <Sidebar />
        <div class="h-16 shrink-0 md:hidden" aria-hidden="true"></div>
        <main class="min-w-0 flex-1 p-4 pt-0 md:overflow-auto md:pt-4">
            <router-view />
        </main>
    </section>
</template>