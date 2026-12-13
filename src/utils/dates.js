const displayDateFormatter = new Intl.DateTimeFormat('en-US', {
    month: 'short',
    day: '2-digit',
    year: 'numeric'
})
const displayTransactionDateFormatter = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Manila',
    month: 'short',
    day: 'numeric',
    year: 'numeric'
})
const displayTransactionTimeFormatter = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Manila',
    hour: '2-digit',
    minute: '2-digit',
    hour12: true
})

export function formatDisplayDate(value, fallback = '—') {
    if (value === null || value === undefined || value === '') return fallback

    let date
    if (value instanceof Date) {
        date = value
    } else if (typeof value === 'string') {
        const dateOnly = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value)
        if (dateOnly) {
            const year = Number(dateOnly[1])
            const month = Number(dateOnly[2])
            const day = Number(dateOnly[3])
            date = new Date(year, month - 1, day)
            if (date.getFullYear() !== year || date.getMonth() !== month - 1 || date.getDate() !== day) {
                return fallback
            }
        } else {
            date = new Date(value)
        }
    } else if (typeof value === 'number') {
        date = new Date(value)
    } else {
        return fallback
    }

    return Number.isNaN(date.getTime()) ? fallback : displayDateFormatter.format(date)
}

export function formatDisplayDateTime(value, fallback = '—') {
    if (value === null || value === undefined || value === '') return fallback

    const date = value instanceof Date ? value : new Date(value)
    if (Number.isNaN(date.getTime())) return fallback

    return `${displayTransactionDateFormatter.format(date)}\n${displayTransactionTimeFormatter.format(date)}`
}

export function getLocalDateString(date = new Date()) {
    const year = date.getFullYear()
    const month = String(date.getMonth() + 1).padStart(2, '0')
    const day = String(date.getDate()).padStart(2, '0')

    return `${year}-${month}-${day}`
}

export function calculateAge(birthDate, today = new Date()) {
    if (typeof birthDate !== 'string') return null

    const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(birthDate.slice(0, 10))
    if (!match) return null

    const year = Number(match[1])
    const month = Number(match[2])
    const day = Number(match[3])
    const birth = new Date(year, month - 1, day)
    if (
        birth.getFullYear() !== year
        || birth.getMonth() !== month - 1
        || birth.getDate() !== day
        || birth > today
    ) return null

    let age = today.getFullYear() - year
    const hasHadBirthday = today.getMonth() > month - 1
        || (today.getMonth() === month - 1 && today.getDate() >= day)
    if (!hasHadBirthday) age -= 1

    return age >= 0 ? age : null
}

export function addDaysToDate(dateString, days) {
    if (!dateString) return ''

    const [year, month, day] = dateString.split('-').map(Number)
    const date = new Date(Date.UTC(year, month - 1, day + days))

    return date.toISOString().slice(0, 10)
}

export function getEarlierDate(firstDate, secondDate) {
    if (!firstDate) return secondDate
    if (!secondDate) return firstDate
    return firstDate < secondDate ? firstDate : secondDate
}

export function getLaterDate(firstDate, secondDate) {
    if (!firstDate) return secondDate
    if (!secondDate) return firstDate
    return firstDate > secondDate ? firstDate : secondDate
}
