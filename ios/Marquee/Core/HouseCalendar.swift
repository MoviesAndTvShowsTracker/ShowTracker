import Foundation

extension Calendar {
    /// The phone's language, time zone and first weekday, with the years the server counts in.
    /// Use it in place of `Calendar.current`, which says 2569 on a phone set to the Buddhist calendar.
    static var house: Calendar { house(like: .current) }

    static func house(like phone: Calendar) -> Calendar {
        guard phone.identifier != .gregorian else { return phone }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = phone.locale
        calendar.timeZone = phone.timeZone
        calendar.firstWeekday = phone.firstWeekday
        calendar.minimumDaysInFirstWeek = phone.minimumDaysInFirstWeek
        return calendar
    }
}
