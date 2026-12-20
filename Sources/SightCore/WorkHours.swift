import Foundation

/// The days and times Sight is allowed to remind you.
public struct WorkHours: Codable, Equatable, Sendable {
    /// When false, Sight reminds you at any time.
    public var enabled: Bool
    /// Weekdays as `Calendar` numbers: 1 = Sunday … 7 = Saturday.
    public var days: Set<Int>
    /// Minutes after midnight, e.g. 9 * 60 for 09:00.
    public var startMinute: Int
    /// Minutes after midnight, exclusive. May be earlier than `startMinute`
    /// for hours that cross midnight (e.g. 22:00–02:00); the day is the start day.
    public var endMinute: Int

    public init(enabled: Bool, days: Set<Int>, startMinute: Int, endMinute: Int) {
        self.enabled = enabled
        self.days = days
        self.startMinute = startMinute
        self.endMinute = endMinute
    }

    /// Sunday to Thursday, 09:00–18:00.
    public static let `default` = WorkHours(
        enabled: true,
        days: [1, 2, 3, 4, 5],
        startMinute: 9 * 60,
        endMinute: 18 * 60
    )

    /// The same hours, switched off until the user turns them on.
    public static let defaultOff: WorkHours = {
        var w = WorkHours.default
        w.enabled = false
        return w
    }()

    /// `date` itself if it's inside work hours, otherwise the next time work hours begin
    /// (within the next 8 days), or nil if no day is selected.
    public func nextStart(atOrAfter date: Date, calendar: Calendar = .current) -> Date? {
        if contains(date, calendar: calendar) { return date }
        guard !days.isEmpty else { return nil }
        let today = calendar.startOfDay(for: date)
        for offset in 0...8 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let start = calendar.date(bySettingHour: startMinute / 60, minute: startMinute % 60, second: 0, of: day)
            else { continue }
            if start > date && contains(start, calendar: calendar) { return start }
        }
        return nil
    }

    public func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard enabled else { return true }
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let weekday = parts.weekday, let hour = parts.hour, let minute = parts.minute else {
            return true
        }
        let now = hour * 60 + minute

        if startMinute == endMinute { return days.contains(weekday) }   // whole day
        if startMinute < endMinute {
            return days.contains(weekday) && now >= startMinute && now < endMinute
        }
        // Crosses midnight: late part belongs to today, early part to yesterday.
        if now >= startMinute { return days.contains(weekday) }
        if now < endMinute {
            let yesterday = weekday == 1 ? 7 : weekday - 1
            return days.contains(yesterday)
        }
        return false
    }
}
