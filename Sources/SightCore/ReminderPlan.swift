import Foundation

/// One scheduled alert on a device that can't watch screen use (the iPhone).
public struct PlannedReminder: Equatable, Sendable {
    public enum Kind: String, Sendable { case lookAway, breakOver }
    public var kind: Kind
    public var date: Date
    /// Stable per cycle, so a cycle's two alerts can be found together.
    public var cycleStart: Date

    public init(kind: Kind, date: Date, cycleStart: Date) {
        self.kind = kind
        self.date = date
        self.cycleStart = cycleStart
    }
}

/// What the Mac shares through iCloud: when you last took a break, and when
/// you were last active at the Mac.
public struct SharedBreakState: Codable, Equatable, Sendable {
    /// When any device last saw a break end.
    public var lastBreak: Date?
    /// The last time the Mac reported you active at it.
    public var macActiveAt: Date?

    public init(lastBreak: Date? = nil, macActiveAt: Date? = nil) {
        self.lastBreak = lastBreak
        self.macActiveAt = macActiveAt
    }

    /// While the Mac reported activity this recently, the Mac does the reminding.
    public static let macActiveWindow: TimeInterval = 3 * 60

    public func macIsActive(at now: Date) -> Bool {
        guard let t = macActiveAt else { return false }
        return now.timeIntervalSince(t) < Self.macActiveWindow && now >= t
    }

    /// Until when the iPhone and Watch stay quiet because you were at the Mac:
    /// the Mac reminds you, so they wait one full interval after your last Mac
    /// activity. Nil if that's already past.
    public func quietUntil(interval: Int, now: Date) -> Date? {
        guard let t = macActiveAt else { return nil }
        let until = t.addingTimeInterval(TimeInterval(interval))
        return until > now ? until : nil
    }

    /// Keep the newer of each value.
    public func merged(with other: SharedBreakState) -> SharedBreakState {
        SharedBreakState(lastBreak: [lastBreak, other.lastBreak].compactMap { $0 }.max(),
                         macActiveAt: [macActiveAt, other.macActiveAt].compactMap { $0 }.max())
    }
}

/// Plans fixed-clock reminders ahead of time, for local notifications that
/// fire with the app closed.
public enum ReminderPlanner {
    /// iOS keeps at most 64 pending notifications per app; leave a little room.
    public static let maxPending = 60

    /// Whether a repeating alert (first at `repeatStart` + `cycle`, then every `cycle`) already
    /// comes when it should after a break that ended at `anchor`. Then it's left alone:
    /// adding it again would restart its wait from now and make the next alert late.
    public static func repeatingAlertIsOnTime(repeatStart: Date, cycle: TimeInterval, interval: TimeInterval,
                                              anchor: Date, tolerance: TimeInterval = 30) -> Bool {
        let due = anchor.addingTimeInterval(interval).timeIntervalSince(repeatStart)
        let cycles = (due / cycle).rounded()
        return cycles >= 1 && abs(due - cycles * cycle) <= tolerance
    }

    /// - Parameters:
    ///   - anchor: when the current 20-minute cycle started (Start pressed, or the last break).
    ///   - now: reminders before this are left out.
    ///   - horizon: how far ahead to plan.
    ///   - quietUntil: no cycle starts its alert before this (e.g. while the Mac is active).
    public static func plan(
        settings: SightSettings,
        anchor: Date,
        now: Date,
        horizon: TimeInterval = 10 * 60 * 60,
        quietUntil: Date? = nil,
        calendar: Calendar = .current
    ) -> [PlannedReminder] {
        let s = settings.sanitized
        let interval = TimeInterval(s.intervalSeconds)
        let breakLength = TimeInterval(s.breakSeconds)
        let end = now.addingTimeInterval(horizon)

        var result: [PlannedReminder] = []
        var cycleStart = anchor
        if let quietUntil, quietUntil > cycleStart.addingTimeInterval(interval) {
            cycleStart = quietUntil.addingTimeInterval(-interval)
        }

        while result.count + 2 <= maxPending {
            var lookAway = cycleStart.addingTimeInterval(interval)
            // Outside work hours: start a fresh cycle when work hours begin.
            if !s.workHours.contains(lookAway, calendar: calendar) {
                guard let next = s.workHours.nextStart(atOrAfter: lookAway, calendar: calendar) else { break }
                cycleStart = next
                lookAway = cycleStart.addingTimeInterval(interval)
                if !s.workHours.contains(lookAway, calendar: calendar) {
                    // Work hours shorter than one interval: nothing fits that day.
                    cycleStart = next.addingTimeInterval(24 * 60 * 60)
                    if cycleStart > end { break }
                    continue
                }
            }
            if lookAway > end { break }
            let breakOver = lookAway.addingTimeInterval(breakLength)
            if breakOver > now {
                if lookAway > now {
                    result.append(PlannedReminder(kind: .lookAway, date: lookAway, cycleStart: cycleStart))
                }
                result.append(PlannedReminder(kind: .breakOver, date: breakOver, cycleStart: cycleStart))
            }
            cycleStart = breakOver
        }
        return result
    }
}
