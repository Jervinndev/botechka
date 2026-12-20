<script setup>
import { nextTick, onBeforeUnmount, onMounted, ref } from 'vue'
import { EllipsisVertical } from '@lucide/vue'

const isOpen = ref(false)
const trigger = ref(null)
const menuStyle = ref({})

async function toggleMenu() {
    if (isOpen.value) {
        isOpen.value = false
        return
    }

    isOpen.value = true
    await nextTick()

    const rect = trigger.value?.getBoundingClientRect()
    if (!rect) return

    const menuWidth = 176
    const menuHeight = 152
    const left = rect.right - menuWidth < 8
        ? 8
        : rect.right - menuWidth
    const spaceBelow = window.innerHeight - rect.bottom
    const top = spaceBelow >= menuHeight
        ? rect.bottom + 6
        : Math.max(8, rect.top - menuHeight - 6)

    menuStyle.value = { top: `${top}px`, left: `${left}px` }
}

function closeMenu() {
    isOpen.value = false
}

function handleOutsideClick(event) {
    if (!trigger.value?.contains(event.target) && !event.target.closest('.table-action-menu')) {
        closeMenu()
    }
}

function handleKeydown(event) {
    if (event.key === 'Escape') closeMenu()
}

onMounted(() => {
    document.addEventListener('pointerdown', handleOutsideClick)
    window.addEventListener('resize', closeMenu)
    window.addEventListener('scroll', closeMenu, true)
    document.addEventListener('keydown', handleKeydown)
})

onBeforeUnmount(() => {
    document.removeEventListener('pointerdown', handleOutsideClick)
    window.removeEventListener('resize', closeMenu)
    window.removeEventListener('scroll', closeMenu, true)
    document.removeEventListener('keydown', handleKeydown)
})
</script>

<template>
    <div ref="trigger" class="relative">
        <button type="button" :aria-expanded="isOpen" aria-haspopup="menu" title="More actions"
            @click.stop="toggleMenu"
            class="flex h-9 w-9 items-center justify-center rounded-md border border-gray-300 text-gray-500 transition hover:bg-gray-100 hover:text-gray-800">
            <EllipsisVertical :size="18" />
        </button>

        <Teleport to="body">
            <div v-if="isOpen" :style="menuStyle" role="menu"
                class="table-action-menu fixed z-[100] w-44 rounded-lg border border-gray-200 bg-white p-1.5 shadow-xl"
                @click.stop>
                <slot :close="closeMenu" />
            </div>
        </Teleport>
    </div>
</template>
