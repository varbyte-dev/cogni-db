import Foundation

/// Formats values for display in the result grid. Centralized so every engine
/// renders dates and times consistently.
public enum ValueFormatter {
    /// ISO-8601-style formatter for date-times: "2026-08-25 14:30:00".
    /// Uses UTC so the displayed value matches what is stored in the database
    /// (a SQL client should show the stored value, not reinterpret it in the
    /// viewer's local zone).
    private static let dateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    /// Date-only formatter: "2026-08-25".
    /// Uses UTC because SQL `DATE` values have no time zone — Postgres returns
    /// them at UTC midnight, and converting to a local zone behind UTC would
    /// roll the calendar day backwards.
    private static let dateOnlyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    /// Format a Date as a readable date-time string.
    public static func string(from date: Date, dateOnly: Bool = false) -> String {
        dateOnly ? dateOnlyFormatter.string(from: date) : dateTimeFormatter.string(from: date)
    }
}
