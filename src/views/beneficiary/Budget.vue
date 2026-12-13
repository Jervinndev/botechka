<script setup>
import { computed, onMounted, onBeforeUnmount, ref } from 'vue'
import { RotateCcw, WalletCards } from '@lucide/vue'
import BeneficiaryTopActions from '../../components/beneficiary/BeneficiaryTopActions.vue'
import { getMyAnnualAllowance } from '../../services/MedicineRequests.js'
import { supabase } from '../../supabase/supabase.js'

const budget = ref(null)
const isLoading = ref(true)
const errorMessage = ref('')

const annualBudget = computed(() => Number(budget.value?.limit) || 20000)
const totalUsed = computed(() => Math.max(0, Number(budget.value?.used) || 0))
const remainingBudget = computed(() => Math.max(0, annualBudget.value - totalUsed.value))
const outstandingBalance = computed(() => Math.max(0, totalUsed.value - annualBudget.value))
const budgetThreshold = computed(() => Number(budget.value?.threshold) >= 0
    ? Number(budget.value.threshold)
    : 300)
const budgetUtilization = computed(() => annualBudget.value > 0
    ? Math.min(100, (totalUsed.value / annualBudget.value) * 100)
    : 0)
const budgetStatus = computed(() => {
    const status = budget.value?.status
    return ['Normal', 'Low Budget', 'Not Eligible'].includes(status)
        ? status
        : 'Normal'
})
const isLowBudget = computed(() => budgetStatus.value === 'Low Budget')
const isNotEligible = computed(() => budgetStatus.value === 'Not Eligible')

function formatCurrency(value) {
    return `₱${Number(value || 0).toLocaleString('en-PH', {
        minimumFractionDigits: 2,
        maximumFractionDigits: 2
    })}`
}

async function loadBudget() {
    isLoading.value = true
    errorMessage.value = ''

    try {
        budget.value = await getMyAnnualAllowance()
    } catch (error) {
        console.error('Unable to load beneficiary budget:', error)
        errorMessage.value = error.message || 'Unable to load your medicine budget.'
        budget.value = null
    } finally {
        isLoading.value = false
    }
}

let budgetChannel = null

onMounted(() => {
    loadBudget()
    budgetChannel = supabase
        .channel('beneficiary-budget-page')
        .on('postgres_changes', { event: '*', schema: 'public', table: 'distribution_transactions' }, loadBudget)
        .on('postgres_changes', { event: '*', schema: 'public', table: 'distribution_returns' }, loadBudget)
        .on('postgres_changes', { event: '*', schema: 'public', table: 'system_beneficiary_budget_settings' }, loadBudget)
        .subscribe()
    window.addEventListener('focus', loadBudget)
})

onBeforeUnmount(() => {
    window.removeEventListener('focus', loadBudget)
    if (budgetChannel) void supabase.removeChannel(budgetChannel)
})
</script>

<template>
    <section class="font-inter text-slate-800">
        <header class="mb-5 flex items-start justify-between gap-4">
            <div>
                <h1 class="text-lg font-bold text-[#404040]">Medicine Budget</h1>
                <p class="text-sm text-[#808080]">Your annual medicine allocation and current balance.</p>
            </div>
            <BeneficiaryTopActions />
        </header>

        <p v-if="errorMessage" role="alert" class="mb-4 rounded-lg bg-red-50 p-3 text-sm text-red-700">
            {{ errorMessage }}
        </p>

        <div v-if="isLoading" class="rounded-2xl border border-gray-100 bg-white p-8 text-sm text-gray-500">
            Loading your budget...
        </div>
        <div v-else-if="budget" class="space-y-4">
            <div v-if="isLowBudget && !isNotEligible" role="status"
                class="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-900">
                Your remaining medicine budget is almost depleted.
                {{ formatCurrency(remainingBudget) }} remains.
            </div>
            <div v-if="isNotEligible" role="alert"
                class="rounded-xl border border-red-200 bg-red-50 p-4 text-sm text-red-800">
                Your annual budget and allowable outstanding balance have been used. You are currently not eligible
                for additional medicine dispensing.
            </div>

            <section class="rounded-2xl border border-gray-100 bg-white p-5 shadow-sm">
                <div class="flex flex-wrap items-start justify-between gap-4">
                    <div class="flex items-center gap-3">
                        <span class="flex h-12 w-12 items-center justify-center rounded-xl bg-blue-50 text-blue-700">
                            <WalletCards :size="24" />
                        </span>
                        <div>
                            <p class="text-sm font-semibold text-gray-500">Budget Status · {{ budget.year }}</p>
                            <h2 class="mt-1 text-xl font-bold text-gray-900">{{ budgetStatus }}</h2>
                        </div>
                    </div>
                    <span class="rounded-full px-3 py-1 text-xs font-semibold"
                        :class="isNotEligible ? 'bg-red-100 text-red-700' : isLowBudget ? 'bg-amber-100 text-amber-800' : 'bg-emerald-100 text-emerald-700'">
                        {{ budgetStatus }}
                    </span>
                </div>

                <dl class="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
                    <div class="rounded-xl bg-gray-50 p-4">
                        <dt class="text-xs font-medium text-gray-500">Annual Budget</dt>
                        <dd class="mt-2 text-lg font-bold text-gray-900">{{ formatCurrency(annualBudget) }}</dd>
                    </div>
                    <div class="rounded-xl bg-gray-50 p-4">
                        <dt class="text-xs font-medium text-gray-500">Total Amount Used</dt>
                        <dd class="mt-2 text-lg font-bold text-gray-900">{{ formatCurrency(totalUsed) }}</dd>
                    </div>
                    <div class="rounded-xl bg-blue-50 p-4">
                        <dt class="text-xs font-medium text-blue-700">Remaining Budget</dt>
                        <dd class="mt-2 text-lg font-bold text-blue-900">{{ formatCurrency(remainingBudget) }}</dd>
                    </div>
                    <div class="rounded-xl bg-gray-50 p-4">
                        <dt class="text-xs font-medium text-gray-500">Outstanding Balance</dt>
                        <dd class="mt-2 text-lg font-bold text-gray-900">
                            {{ outstandingBalance > 0 ? formatCurrency(outstandingBalance) : formatCurrency(0) }}
                        </dd>
                    </div>
                </dl>

                <p v-if="Number(budget.carryover || 0) > 0"
                    class="mt-4 rounded-lg bg-orange-50 p-3 text-sm text-orange-800">
                    Outstanding balance carried forward:
                    <strong>{{ formatCurrency(budget.carryover) }}</strong>
                </p>
                <div class="mt-4">
                    <div class="mb-2 flex items-center justify-between text-xs font-medium text-gray-500">
                        <span>Budget Utilization</span>
                        <span>{{ budgetUtilization.toFixed(1) }}%</span>
                    </div>
                    <div class="h-2 overflow-hidden rounded-full bg-gray-100">
                        <div class="h-full rounded-full bg-blue-600"
                            :style="{ width: `${budgetUtilization}%` }"></div>
                    </div>
                </div>
                <p class="mt-4 text-xs leading-relaxed text-gray-500">
                    The cost of medicines is deducted after dispensing. Up to {{ formatCurrency(budgetThreshold) }}
                    may be used beyond the annual allocation; any excess is carried forward to the next year.
                </p>
            </section>
        </div>
    </section>
</template>
