import Foundation

public enum Formatting {
    private static let formatterLock = NSLock()
    private static let zhLocale = Locale(identifier: "zh_CN")

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = zhLocale
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = zhLocale
        f.dateFormat = "HH:mm"
        return f
    }()
    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = zhLocale
        f.dateFormat = "EEEE HH:mm"
        return f
    }()
    private static let monthDayTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = zhLocale
        f.dateFormat = "M月d日 HH:mm"
        return f
    }()
    private static let fullDateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = zhLocale
        f.dateFormat = "yyyy年M月d日 HH:mm"
        return f
    }()

    private static func format(_ formatter: DateFormatter, _ date: Date) -> String {
        formatterLock.lock()
        defer { formatterLock.unlock() }
        return formatter.string(from: date)
    }

    public static func count(_ value: Int) -> String {
        if value >= 100_000_000 { return String(format: "%.1f亿", Double(value) / 100_000_000) }
        if value >= 10_000 { return String(format: "%.1f万", Double(value) / 10_000) }
        if value >= 1_000 { return String(format: "%.1fk", Double(value) / 1_000) }
        return String(value)
    }

    public static func relativeTime(_ date: Date?, fallback: String = "") -> String {
        guard let date else { return fallback }
        let interval = Date().timeIntervalSince(date)
        if interval < 60 { return "刚刚" }
        if interval < 3_600 { return "\(Int(interval / 60))分钟前" }
        if interval < 86_400 { return "\(Int(interval / 3_600))小时前" }
        if interval < 86_400 * 7 { return "\(Int(interval / 86_400))天前" }
        return format(dateFormatter, date)
    }

    public static func chatTimestamp(_ date: Date?) -> String {
        guard let date else { return "" }
        let now = Date()
        let calendar = Calendar.current
        let timeText = format(timeFormatter, date)

        if calendar.isDateInToday(date) {
            return "今天 \(timeText)"
        }
        if calendar.isDateInYesterday(date) {
            return "昨天 \(timeText)"
        }
        if let weekAgo = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)),
           date >= weekAgo {
            return format(weekdayFormatter, date)
        }
        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            return format(monthDayTimeFormatter, date)
        }
        return format(fullDateTimeFormatter, date)
    }

    public static func byteSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
