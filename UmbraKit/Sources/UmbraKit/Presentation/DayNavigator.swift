import Foundation

/// The "‹ TODAY ›" control at the top of the dashboard.
public struct DayNavigator: Equatable, Sendable {
    public private(set) var today: DayKey
    public private(set) var selected: DayKey

    public init(today: DayKey, selected: DayKey? = nil) {
        self.today = today
        self.selected = min(selected ?? today, today)
    }

    public var isShowingToday: Bool { selected == today }
    public var canGoForward: Bool { selected < today }

    public mutating func goBack(calendar: Calendar) {
        selected = selected.adding(days: -1, calendar: calendar)
    }

    public mutating func goForward(calendar: Calendar) {
        guard canGoForward else { return }
        selected = selected.adding(days: 1, calendar: calendar)
    }

    /// Picks a day from the calendar. Future days are not allowed.
    public mutating func select(_ day: DayKey) {
        selected = min(day, today)
    }

    /// Call when the clock passes midnight. If you were looking at "today", you follow it.
    public mutating func updateToday(_ newToday: DayKey) {
        let wasOnToday = isShowingToday
        today = newToday
        if wasOnToday || selected > newToday {
            selected = newToday
        }
    }

    /// "TODAY", "YESTERDAY" or e.g. "FRI, DEC 11".
    public func title(calendar: Calendar, locale: Locale) -> String {
        if selected == today { return "TODAY" }
        if selected == today.adding(days: -1, calendar: calendar) { return "YESTERDAY" }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        formatter.dateFormat = selected.year == today.year ? "EEE, MMM d" : "MMM d, yyyy"
        return formatter.string(from: selected.startDate(in: calendar)).uppercased(with: locale)
    }
}

/// The month grid inside the calendar sheet.
public enum MonthGrid {
    /// Weeks of the month; `nil` cells are blanks before the 1st and after the last day.
    public static func weeks(for month: DayKey, calendar: Calendar) -> [[DayKey?]] {
        let first = month.firstOfMonth
        let firstDate = first.startDate(in: calendar)
        let weekday = calendar.component(.weekday, from: firstDate)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        let dayCount = calendar.range(of: .day, in: .month, for: firstDate)?.count ?? 30

        var cells: [DayKey?] = Array(repeating: nil, count: leading)
        for day in 1...dayCount {
            cells.append(DayKey(year: first.year, month: first.month, day: day))
        }
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    /// One-letter weekday names, starting at the calendar's first weekday.
    public static func weekdaySymbols(calendar: Calendar) -> [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }

    /// "DECEMBER 2026"
    public static func title(for month: DayKey, calendar: Calendar, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: month.firstOfMonth.startDate(in: calendar)).uppercased(with: locale)
    }
}
