<script setup>
import { ref, onMounted, computed, nextTick, watch, onBeforeUnmount } from 'vue';
import gsap from 'gsap'
import { AlignVerticalSpaceAround, TriangleAlert, Pill, List, LayoutDashboard } from '@lucide/vue'
import Categorymodal from '../../components/modals/Categorymodal.vue'
import CategoryMedicinesModal from '../../components/modals/CategoryMedicinesModal.vue'
import CategorySkeliton from '../../Skelitonloader/CategorySkeliton.vue'
import { getCategories, getMedicines } from '../../services/Fetches'
import { setRecordArchived } from '../../services/Archive'
import AdminTopActions from '../../components/admin/AdminTopActions.vue'
import AdminFullPageSkeleton from '../../Skelitonloader/AdminFullPageSkeleton.vue'

const categories = ref([]);
const medicines = ref([]);
const Isflex = ref(true)
const isCategoryModalOpen = ref(false);
const selectedCategory = ref(null)
const categorySearch = ref('')
const isLoading = ref(true);
const errorMessage = ref('');
const actionMessage = ref('')
const pageRoot = ref(null)
let categoryAnimation

async function fetchCategories() {
    isLoading.value = true;
    errorMessage.value = '';

    try {
        const [categoryData, medicineData] = await Promise.all([
            getCategories(),
            getMedicines()
        ]);
        categories.value = categoryData;
        medicines.value = medicineData;
    } catch (error) {
        console.error('Failed to fetch category inventory:', error);
        errorMessage.value = 'Failed to load categories and medicine stocks.';
    } finally {
        isLoading.value = false;
    }
}

const categoriesWithStock = computed(() => {
    const query = categorySearch.value.trim().toLowerCase()

    return categories.value
        .filter(category => !category.archived_at)
        .filter(category => category.status !== 'archived')
        .filter(category => !query || category.category_name?.toLowerCase().includes(query))
        .map(category => {
            const categoryMedicines = medicines.value.filter(
                medicine => medicine.category?.trim().toLowerCase() === category.category_name?.trim().toLowerCase()
            );
            const categoryStock = categoryMedicines.reduce(
                (total, medicine) => total + Math.max(Number(medicine.quantity) || 0, 0),
                0
            );
            const stockedCount = categoryMedicines.filter(medicine => Number(medicine.quantity) > 0).length

            return {
                ...category,
                totalStock: categoryStock,
                medicineCount: categoryMedicines.length,
                stockPercentage: categoryMedicines.length
                    ? Math.round((stockedCount / categoryMedicines.length) * 100)
                    : 0
            };
        });
});

const selectedCategoryMedicines = computed(() => {
    const categoryName = selectedCategory.value?.category_name?.trim().toLowerCase()
    if (!categoryName) return []

    return medicines.value.filter(
        medicine => medicine.category?.trim().toLowerCase() === categoryName
    )
})

const totalMedicineCount = computed(() => medicines.value.length);
const outOfStockCount = computed(() =>
    medicines.value.filter(medicine => Number(medicine.quantity) <= 0).length
);
const mostStockedCategory = computed(() =>
    categoriesWithStock.value.reduce(
        (mostStocked, category) => category.totalStock > (mostStocked?.totalStock ?? 0) ? category : mostStocked,
        null
    )
);

function openCategory(category) {
    selectedCategory.value = category
}

function closeCategoryModal() {
    selectedCategory.value = null
}

async function archiveCategory() {
    if (!selectedCategory.value) return
    const category = selectedCategory.value
    if (!window.confirm(`Archive ${category.category_name}?`)) return

    errorMessage.value = ''
    try {
        await setRecordArchived('Categories', category.category_id, true)
        selectedCategory.value = null
        actionMessage.value = `${category.category_name} was archived.`
        await fetchCategories()
    } catch (error) {
        console.error('Unable to archive category:', error)
        errorMessage.value = error.message || 'Unable to archive this category.'
    }
}
onMounted(() => {
    fetchCategories()
});

watch(isLoading, async (loading) => {
    if (loading) return
    await nextTick()
    categoryAnimation?.revert()

    categoryAnimation = gsap.context(() => {
        gsap.fromTo(
            pageRoot.value?.querySelectorAll('[data-category-stat]') || [],
            { y: 14, opacity: 0 },
            { y: 0, opacity: 1, duration: 0.45, stagger: 0.08, ease: 'power2.out', clearProps: 'transform,opacity' }
        )

        gsap.fromTo(
            pageRoot.value?.querySelectorAll('[data-category-card]') || [],
            { y: 24, opacity: 0, scale: 0.98 },
            {
                y: 0,
                opacity: 1,
                scale: 1,
                duration: 0.55,
                stagger: 0.12,
                delay: 0.12,
                ease: 'power2.out',
                clearProps: 'transform,opacity'
            }
        )
    }, pageRoot.value)
})

onBeforeUnmount(() => categoryAnimation?.revert())

</script>

<template>
    <AdminFullPageSkeleton v-if="isLoading" variant="cards" />
    <section v-else ref="pageRoot">
        <div data-page-header class="flex justify-between items-center ">
            <div>
                <h1 class="font-inter font-bold text-gray-800 text-lg">Category</h1>
                <p class="text-sm text-gray-500">Manage your medicine resources</p>
            </div>
            <p v-if="actionMessage" role="status" class="mt-3 rounded-lg bg-emerald-50 p-3 text-sm text-emerald-700">
                {{ actionMessage }}
            </p>
            <AdminTopActions />
        </div>

        <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4 mt-6">
            <div data-category-stat class="bg-white p-4 text-black rounded-xl">
                <div class="flex items-center gap-2">
                    <div class="p-2 bg-blue-100/70 rounded-lg">
                        <Pill size="22" class="text-blue-700" />
                    </div>
                    <p class="text-sm font-medium">Total medicines</p>
                </div>
                <h1 class="text-2xl font-black text-gray-700 mt-2">{{ totalMedicineCount }}</h1>

            </div>
            <div data-category-stat class="bg-white p-4 text-black rounded-xl">
                <div class="flex items-center gap-2">
                    <div class="p-2 bg-blue-100/70 rounded-lg">
                        <AlignVerticalSpaceAround size="22" class="text-blue-700" />
                    </div>
                    <p class="text-sm font-medium">Most Stocked Category</p>
                </div>
                <h1 class="text-2xl font-black text-gray-700 mt-2">
                    {{ mostStockedCategory ? `${mostStockedCategory.category_name} (${mostStockedCategory.totalStock})`
                        : 'None' }}
                </h1>

            </div>
            <div data-category-stat class="bg-white p-4 text-black rounded-xl">
                <div class="flex items-center gap-2">
                    <div class="p-2 bg-blue-100/70 rounded-lg">
                        <TriangleAlert size="22" class="text-blue-700" />
                    </div>
                    <p class="text-sm font-medium">Out of Stock Items</p>
                </div>
                <h1 class="text-2xl font-black text-gray-700 mt-2">{{ outOfStockCount }}</h1>

            </div>
        </div>
        <div class="2xl:flex justify-between items-center mt-4">
            <div class="flex gap-2">
                <input v-model="categorySearch" type="text" placeholder="Search categories..."
                    class="bg-white p-2 px-3 2xl:w-2xl w-full rounded-xl">

            </div>
            <div class="flex justify-between items-center gap-3 mt-2">
                <div>
                    <button @click="isCategoryModalOpen = true"
                        class="w-full p-2 bg-blue-700 text-white rounded-xl px-4 font-inter">Add
                        category</button>
                </div>
                <div class="flex gap-3">
                    <div p-2>
                        <List @click="Isflex = false" />
                    </div>
                    <div p-2>
                        <LayoutDashboard @click="Isflex = true" />
                    </div>
                </div>
            </div>
        </div>
        <p v-if="errorMessage" class="mt-4 rounded-lg bg-red-50 p-3 text-sm text-red-700">
            {{ errorMessage }}
        </p>
        <CategorySkeliton v-if="isLoading" />
        <div v-else-if="categoriesWithStock.length === 0"
            class="mt-4 rounded-xl bg-white p-6 text-center text-sm text-gray-500">
            No categories found. Add a category to get started.
        </div>
        <div v-else data-page-section class="grid gap-4 mt-4 rounded-xl transition-all duration-100"
            :class="Isflex ? 'grid grid-cols-3' : 'flex'">
            <div v-for="cat in categoriesWithStock" :key="cat.category_id" data-category-card role="button" tabindex="0" @click="openCategory(cat)"
                @keydown.enter="openCategory(cat)" @keydown.space.prevent="openCategory(cat)"
                class="flex flex-col justify-center gap-3 font-inter p-4 bg-white rounded-xl w-full cursor-pointer hover:ring-2 hover:ring-blue-200 transition">
                <div>
                    <h1 class="font-bold">{{ cat.category_name }}</h1>
                    <p class="text-sm text-gray-500">{{ cat.description }}
                    </p>
                </div>
                <div class="bg-gray-100 rounded-full" role="progressbar"
                    :aria-valuenow="Math.round(cat.stockPercentage)" aria-valuemin="0" aria-valuemax="100"
                    :aria-label="`${cat.category_name} stock share`">
                    <div class="bg-blue-700 h-3 rounded-full transition-all duration-300"
                        :style="{ width: `${cat.stockPercentage}%` }"></div>
                </div>
                <div class="flex justify-between items-center">
                    <h1>{{ cat.medicineCount }} items · {{ cat.stockPercentage }}% stocked</h1>
                </div>
            </div>
        </div>
    </section>

    <Categorymodal :IsOpen="isCategoryModalOpen" @close="isCategoryModalOpen = false"
        @category-added="fetchCategories" />
    <CategoryMedicinesModal :IsOpen="Boolean(selectedCategory)" :category="selectedCategory"
        :medicines="selectedCategoryMedicines" @close="closeCategoryModal" @archive="archiveCategory" />
</template>