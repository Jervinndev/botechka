import { nextTick, onBeforeUnmount, ref, watch } from 'vue'
import gsap from 'gsap'

export function usePageEntrance(loadingRef) {
    const pageRoot = ref(null)
    let context

    async function animatePage() {
        await nextTick()
        if (!pageRoot.value) return

        context?.revert()
        context = gsap.context(() => {
            gsap.from(pageRoot.value.querySelectorAll('[data-page-header]'), {
                y: -10,
                opacity: 0,
                duration: 0.5,
                ease: 'power2.out'
            })

            gsap.from(pageRoot.value.querySelectorAll('[data-page-card]'), {
                y: 16,
                opacity: 0,
                duration: 0.58,
                stagger: 0.07,
                delay: 0.05,
                ease: 'power2.out'
            })

            gsap.from(pageRoot.value.querySelectorAll('[data-page-section]'), {
                y: 18,
                opacity: 0,
                duration: 0.62,
                stagger: 0.08,
                delay: 0.12,
                ease: 'power2.out'
            })

            gsap.from(pageRoot.value.querySelectorAll('[data-page-row]'), {
                y: 8,
                opacity: 0,
                duration: 0.38,
                stagger: 0.035,
                delay: 0.15,
                ease: 'power2.out'
            })
        }, pageRoot.value)
    }

    if (loadingRef) {
        watch(loadingRef, (isLoading) => {
            if (!isLoading) animatePage()
        })
    }

    onBeforeUnmount(() => context?.revert())

    return { pageRoot, animatePage }
}
