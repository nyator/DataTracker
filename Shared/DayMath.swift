import Foundation

/// Calendar-day helpers. Days are local-time days that start at local midnight.
enum DayMath {
    /// `"yyyy-MM-dd"` in the calendar's time zone. Keys sort chronologically as strings.
    static func key(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(forKey key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// Splits usage measured between two readings across the days it spans.
    ///
    /// Counters only tell us how much was used *between* readings, not when.
    /// If the readings straddle midnight (say 22:00 and 07:00), the bytes are
    /// shared in proportion to the time on each side: 2 h before midnight and
    /// 7 h after puts 2/9 on yesterday and 7/9 on today. That's an estimate, but
    /// a fairer one than giving it all to either day.
    ///
    /// Returns `(dayKey, bytes)` pairs, oldest first, summing exactly to `bytes`.
    static func split(bytes: Int64, from start: Date, to end: Date,
                      calendar: Calendar = .current) -> [(key: String, bytes: Int64)] {
        segments(bytes: bytes, from: start, to: end, midnightHours: nil, calendar: calendar)
            .map { (key: $0.key, bytes: $0.bytes) }
    }

    /// The day key of the current or next midnight window: today's if the clock
    /// is before today's window has ended, otherwise tomorrow's. A midnight
    /// bundle bought at 21:00 Wednesday is for Thursday 00:00–05:00.
    static func upcomingNightKey(now: Date, hours: Range<Int>, calendar: Calendar = .current) -> String {
        let today = calendar.startOfDay(for: now)
        let windowEnd = calendar.date(byAdding: .hour, value: hours.upperBound, to: today) ?? today
        let night = now < windowEnd ? today : (calendar.date(byAdding: .day, value: 1, to: today) ?? today)
        return key(for: night, calendar: calendar)
    }

    /// A share of the usage between two readings: which day it belongs to, and
    /// whether it fell inside the midnight window.
    struct Segment: Equatable {
        let key: String
        let isMidnight: Bool
        let bytes: Int64
    }

    /// Like `split`, but also cuts at the start and end of the midnight window
    /// (e.g. 00:00–05:00) each day, so usage inside the window can be counted
    /// apart from the bundle. Bytes are shared in proportion to time, as in `split`.
    ///
    /// Returns segments oldest first, summing exactly to `bytes`.
    static func segments(bytes: Int64, from start: Date, to end: Date, midnightHours: Range<Int>?,
                         calendar: Calendar = .current) -> [Segment] {
        guard bytes > 0 else { return [] }
        func inWindow(_ date: Date) -> Bool {
            guard let hours = midnightHours else { return false }
            return hours.contains(calendar.component(.hour, from: date))
        }
        // Clock went backwards: give it all to the later reading.
        guard start < end else {
            return [Segment(key: key(for: end, calendar: calendar), isMidnight: inWindow(end), bytes: bytes)]
        }

        let total = end.timeIntervalSince(start)
        var result: [Segment] = []
        var assigned: Int64 = 0
        var segmentStart = start
        while segmentStart < end {
            let dayStart = calendar.startOfDay(for: segmentStart)
            var boundaries = [calendar.date(byAdding: .day, value: 1, to: dayStart)!]
            if let hours = midnightHours {
                for hour in [hours.lowerBound, hours.upperBound] {
                    if let b = calendar.date(byAdding: .hour, value: hour, to: dayStart), b > segmentStart {
                        boundaries.append(b)
                    }
                }
            }
            let segmentEnd = min(boundaries.min()!, end)
            let share: Int64
            if segmentEnd >= end {
                // Last segment takes the remainder so rounding never loses a byte.
                share = bytes - assigned
            } else {
                share = Int64((Double(bytes) * segmentEnd.timeIntervalSince(segmentStart) / total).rounded(.down))
            }
            result.append(Segment(key: key(for: segmentStart, calendar: calendar),
                                  isMidnight: inWindow(segmentStart), bytes: share))
            assigned += share
            segmentStart = segmentEnd
        }
        return result.filter { $0.bytes > 0 }
    }
}
