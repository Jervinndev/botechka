export const DEFAULT_EXPIRATION_ALERT_DAYS = 90

export function getMedicineExpirationAlertDays(medicine, defaultDays = DEFAULT_EXPIRATION_ALERT_DAYS) {
    const medicineDays = medicine?.expiration_alert_days ?? medicine?.expiry_alert_days
    if (medicineDays === undefined || medicineDays === null || medicineDays === '') return defaultDays

    const days = Number(medicineDays)
    return Number.isInteger(days) && days >= 0 ? days : defaultDays
}
