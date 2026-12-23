<script setup>
import botikaLogo from '../../assets/BotikaWHITE-B0wYbg7D.png'
</script>

<template>
    <footer class="border-t border-white/10 bg-blue-950 font-outfit antialiased text-slate-300">
        <div class="mx-auto max-w-7xl px-5 py-12 sm:px-8 lg:px-10 lg:py-14">
            <div class="grid grid-cols-1 gap-9 md:grid-cols-2 lg:grid-cols-4 lg:gap-12">
                <!-- Brand Info -->
                <div class="space-y-4 lg:col-span-1">
                    <div class="flex items-center gap-3">
                        <router-link to="/" class="flex items-center gap-3">
                            <img :src="botikaLogo" alt="BOTECHKA · Botika ng Bayan" class="w-40">
                        </router-link>
                    </div>
                    <p class="max-w-xs text-sm leading-6 text-slate-300">
                        A medicine management system supporting Botika ng Bayan in Barangay Calumpang, Binangonan,
                        Rizal.
                    </p>
                </div>

                <!-- Quick Links -->
                <div class="space-y-4">
                    <h3 class="text-xs font-semibold uppercase tracking-[0.16em] text-white/80">
                        Quick Links
                    </h3>
                    <ul class="space-y-2.5 text-sm text-slate-300">
                        <li><router-link to="/" class="transition-colors hover:text-white">Home</router-link></li>
                        <li><router-link to="/about" class="transition-colors hover:text-white">About</router-link>
                        </li>
                        <li><router-link to="/#services"
                                class="transition-colors hover:text-white">Services</router-link></li>
                        <li><router-link to="/#guidelines"
                                class="transition-colors hover:text-white">Guidelines</router-link></li>
                        <li><router-link to="/#how-it-works" class="transition-colors hover:text-white">How it
                                works</router-link></li>
                        <li><router-link to="/#contact" class="transition-colors hover:text-white">Contact</router-link>
                        </li>
                    </ul>
                </div>

                <!-- System Features -->
                <div class="space-y-4">
                    <h3 class="text-xs font-semibold uppercase tracking-[0.16em] text-white/80">
                        System Features
                    </h3>
                    <ul class="space-y-2.5 text-sm text-slate-300">
                        <li><router-link to="/#services" class="transition-colors hover:text-white">Alerts &
                                Analytics</router-link></li>
                        <li><router-link to="/#services" class="transition-colors hover:text-white">Batch &amp;
                                Expiration Tracking</router-link></li>
                        <li><router-link to="/#services" class="transition-colors hover:text-white">Medicine
                                Dispensing Logs</router-link></li>
                        <li><router-link to="/#services" class="transition-colors hover:text-white">Beneficiary
                                Schedules</router-link></li>
                        <li><router-link to="/#services" class="transition-colors hover:text-white">Stock Demand
                                Analytics</router-link></li>
                    </ul>
                </div>

                <!-- Location & Contact -->
                <div class="space-y-4">
                    <h3 class="text-xs font-semibold uppercase tracking-[0.16em] text-white/80">
                        Botika ng Bayan
                    </h3>
                    <div class="space-y-2.5 text-sm text-slate-300">
                        <p class="">
                            <span class="font-medium">Barangay Calumpang</span><br />
                            Binangonan, Rizal
                        </p>
                        <p class="text-sm text-slate-400">
                            Municipal Health Office Managed
                        </p>
                        <a href="mailto:support@botechka.local"
                            class="inline-block pt-1 text-sm font-medium text-blue-300 transition-colors hover:text-white">
                            support@botechka.local
                        </a>
                    </div>
                </div>
            </div>

            <!-- Bottom Copyright -->
            <div
                class="mt-10 flex flex-col justify-between gap-3 border-t border-white/10 pt-5 text-xs text-slate-400 sm:flex-row sm:items-center">
                <p>&copy; 2026 BoTechKa. All rights reserved.</p>
                <p class="font-medium">
                    Developed for Brgy. Calumpang, Binangonan, Rizal Capstone Project
                </p>
            </div>
        </div>
    </footer>
</template>