export function formatMedicineSpec(form, strength) {
    return [form, strength].filter((value) => String(value || '').trim()).join(' · ')
}
