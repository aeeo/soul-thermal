import Foundation

public enum AppVersion {
    public static let value = "0.1.0"
    public static let reportVersion = 1
}

public enum Clock {
    public static let iso: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    public static func now() -> String { iso.string(from: Date()) }
}
