import Foundation

/// What the platform layer observed since the last tick.
public struct ActivitySample: Equatable, Sendable {
    /// Seconds you have gone without touching the keyboard or mouse,
    /// or without looking at the screen (locked / display asleep), whichever the app knows.
    public var restSeconds: TimeInterval
    /// Something (usually a video player) is keeping the display awake.
    /// Then lack of input doesn't mean you looked away.
    public var displayKeptAwake: Bool
    /// A call or fullscreen video is going on: a due break should wait.
    public var mustWait: Bool
    /// Inside the user's work hours.
    public var withinWorkHours: Bool
    /// Something that turns breaks off while it lasts (an audio or video editor
    /// is open, YouTube is playing): nothing is counted, and the count starts
    /// fresh when it ends.
    public var suppressed: Bool
    /// The screen is locked or asleep: nothing is counted, whatever the input timer says.
    public var isAway: Bool

    public init(restSeconds: TimeInterval, displayKeptAwake: Bool = false, mustWait: Bool = false,
                withinWorkHours: Bool = true, suppressed: Bool = false, isAway: Bool = false) {
        self.isAway = isAway
        self.restSeconds = restSeconds
        self.displayKeptAwake = displayKeptAwake
        self.mustWait = mustWait
        self.withinWorkHours = withinWorkHours
        self.suppressed = suppressed
    }
}

public enum ClockPhase: Equatable, Sendable {
    /// Adding up active screen time.
    case counting
    /// A break is due, but a call or fullscreen video is on; it'll start when that ends.
    case waiting
    /// A break is due now: the app should show it and call `startBreak`.
    case due
    /// The break overlay is showing.
    case onBreak(endsAt: Date)
    /// Paused by the user.
    case paused(until: Date)
    /// Outside work hours.
    case offHours
    /// Breaks are off while an editor is open or YouTube plays.
    case suppressed
}

public enum ClockEvent: Equatable, Sendable {
    /// Show the break now.
    case breakDue
    /// You looked away (or locked the screen) long enough: the count started over.
    case restedNaturally
    /// A due break was skipped because the user chose "Skip next break".
    case skippedByRequest
    /// A pause ran out.
    case resumed
}

/// Counts active screen time and decides when a break is due.
///
/// The platform layer calls `tick` every few seconds with what it observed,
/// and the break UI calls `startBreak` / `finishBreak` / `skipBreak`.
public struct BreakClock: Equatable, Sendable {
    public private(set) var settings: SightSettings
    /// Active seconds counted since the last break.
    public private(set) var activeSeconds: TimeInterval = 0
    /// Active seconds at which the next break is due (the interval, or a snooze).
    public private(set) var targetSeconds: TimeInterval
    /// When the last break (taken, or looking away) ended.
    public private(set) var lastBreak: Date?
    public private(set) var phase: ClockPhase = .counting
    /// The next due break will be skipped silently.
    public private(set) var skipNext = false
    /// Longest gap between ticks that still counts as active time; longer gaps
    /// (the Mac slept, the app was stalled) are not counted.
    public var maxTickGap: TimeInterval = 15
    /// Without input but with the screen still on, you're probably reading or
    /// thinking, not looking away: only this long counts as a break. (Locking
    /// the screen or letting it sleep counts after the break length.)
    public var idleRestSeconds: TimeInterval = 5 * 60

    /// The current rest stretch has already reset the count.
    private var restCredited = false

    public init(settings: SightSettings = .default) {
        let s = settings.sanitized
        self.settings = s
        self.targetSeconds = TimeInterval(s.intervalSeconds)
    }

    /// Seconds of active screen time left before the next break.
    public var remainingSeconds: TimeInterval { max(0, targetSeconds - activeSeconds) }

    public var isPaused: Bool { if case .paused = phase { return true } else { return false } }
    public var isOnBreak: Bool { if case .onBreak = phase { return true } else { return false } }

    // MARK: Ticking

    @discardableResult
    public mutating func tick(now: Date, elapsed: TimeInterval, sample: ActivitySample) -> [ClockEvent] {
        var events: [ClockEvent] = []

        if case .paused(let until) = phase {
            guard now >= until else { return events }
            phase = .counting
            resetCount(now: now)
            events.append(.resumed)
        }
        if case .onBreak = phase { return events }   // the break UI owns this phase

        if sample.suppressed {
            phase = .suppressed
            return events
        }
        if phase == .suppressed {
            // Start fresh: a long editing session shouldn't end in an instant break.
            resetCount(now: nil)
            phase = .counting
        }

        // Looking away long enough counts as a break, whatever else is going on.
        let rested = sample.isAway
            ? sample.restSeconds >= TimeInterval(settings.breakSeconds)
            : sample.restSeconds >= max(idleRestSeconds, TimeInterval(settings.breakSeconds)) && !sample.displayKeptAwake
        if rested {
            if !restCredited {
                restCredited = true
                resetCount(now: now)
                events.append(.restedNaturally)
            }
            phase = sample.withinWorkHours ? .counting : .offHours
            return events
        }
        restCredited = false

        // Locked or display asleep, but not yet long enough to count as a break: just hold.
        if sample.isAway { return events }

        guard sample.withinWorkHours else {
            phase = .offHours
            return events
        }
        if phase == .offHours { phase = .counting }

        // A due break the app hasn't started yet stays due.
        if phase == .due { return events }

        activeSeconds += min(max(elapsed, 0), maxTickGap)

        if activeSeconds >= targetSeconds {
            if sample.mustWait {
                phase = .waiting
            } else if skipNext {
                skipNext = false
                resetCount(now: nil)
                phase = .counting
                events.append(.skippedByRequest)
            } else {
                phase = .due
                events.append(.breakDue)
            }
        }
        return events
    }

    /// The app was away (Mac asleep, screen locked) for `seconds`, with no ticks.
    /// Long enough absences count as a break.
    @discardableResult
    public mutating func noteAway(seconds: TimeInterval, now: Date) -> [ClockEvent] {
        guard seconds >= TimeInterval(settings.breakSeconds), !isOnBreak else { return [] }
        if case .paused = phase { return [] }
        resetCount(now: now)
        restCredited = false
        if phase != .offHours { phase = .counting }
        return [.restedNaturally]
    }

    // MARK: Break UI

    /// Show the break now (from `.due`, or when the user asks for one).
    public mutating func startBreak(now: Date) {
        phase = .onBreak(endsAt: now.addingTimeInterval(TimeInterval(settings.breakSeconds)))
    }

    /// The countdown ran out.
    public mutating func finishBreak(now: Date) {
        resetCount(now: now)
        restCredited = true   // still idle at the end of the break shouldn't count twice
        phase = .counting
    }

    /// The user pressed Skip: the break comes back after `snoozeSeconds` of active time.
    public mutating func skipBreak() {
        targetSeconds = activeSeconds + TimeInterval(settings.snoozeSeconds)
        phase = .counting
    }

    // MARK: Menu actions

    public mutating func pause(until date: Date) {
        if isOnBreak { return }
        phase = .paused(until: date)
    }

    public mutating func resume(now: Date) {
        guard isPaused else { return }
        phase = .counting
        resetCount(now: now)
    }

    /// You already looked away on your own: count the full interval again from now.
    /// Does nothing while paused (Resume starts fresh anyway) or during a break.
    public mutating func restart(now: Date) {
        guard !isPaused, !isOnBreak else { return }
        resetCount(now: now)
        if phase == .due || phase == .waiting { phase = .counting }
    }

    public mutating func setSkipNext(_ value: Bool) { skipNext = value }

    /// A break seen elsewhere (the iPhone or Watch, through iCloud). Counts only if newer
    /// than ours. The news can arrive late, so the count restarts from the break, not from now.
    public mutating func recordBreak(at date: Date, now: Date) {
        let date = min(date, now)   // the other device's clock may run a little ahead
        if let last = lastBreak, last >= date { return }
        guard !isOnBreak, !isPaused else { return }
        lastBreak = date
        let since = now.timeIntervalSince(date)
        guard since < activeSeconds else { return }   // this count already began after that break
        activeSeconds = since
        targetSeconds = TimeInterval(settings.intervalSeconds)
        if (phase == .due || phase == .waiting) && activeSeconds < targetSeconds { phase = .counting }
    }

    public mutating func update(settings newValue: SightSettings) {
        let s = newValue.sanitized
        let oldInterval = TimeInterval(settings.intervalSeconds)
        settings = s
        // Keep a running snooze; otherwise follow the new interval.
        if targetSeconds == oldInterval { targetSeconds = TimeInterval(s.intervalSeconds) }
    }

    private mutating func resetCount(now: Date?) {
        activeSeconds = 0
        targetSeconds = TimeInterval(settings.intervalSeconds)
        if let now { lastBreak = now }
    }
}
