import Darwin
import Foundation

// A local, append-only record of what each provider read, what the app showed and what it did,
// so a wrong or stale figure can be traced to its cause. Every field is typed: string values come
// from closed enums, window keys, error type names, numbers or the app's own account tokens.
// There is no slot for user text, emails, display names, tokens or raw provider output.

/// What one account's card showed: the values, their age and how far they are trusted.
public struct ShownAccount: Codable, Equatable, Sendable {
    public enum Source: String, Codable, Sendable {
        /// This Mac's own reading.
        case local
        /// Another Mac's reading, shown through sync.
        case remote
    }

    public enum Age: String, Codable, Sendable {
        case never
        case current
        case stale
        case failed
    }

    public struct Window: Codable, Equatable, Sendable {
        public enum State: String, Codable, Sendable {
            case current
            case stale
            case unreported
            case awaitingRefill
        }

        /// `QuotaWindowKind.key`.
        public var kind: String
        public var remaining: Double?
        public var resetsAt: Date?
        public var state: State

        public init(kind: String, remaining: Double?, resetsAt: Date?, state: State) {
            self.kind = kind
            self.remaining = remaining
            self.resetsAt = resetsAt
            self.state = state
        }
    }

    public var provider: QuotaProvider
    public var account: String
    public var source: Source
    public var age: Age
    public var lastSuccessAt: Date?
    /// The window key of the big figure.
    public var headline: String?
    public var windows: [Window]
    public var inventoryCount: Int?
    public var confirmed: Bool

    public init(
        provider: QuotaProvider,
        account: String,
        source: Source,
        age: Age,
        lastSuccessAt: Date?,
        headline: String?,
        windows: [Window],
        inventoryCount: Int?,
        confirmed: Bool
    ) {
        self.provider = provider
        self.account = account
        self.source = source
        self.age = age
        self.lastSuccessAt = lastSuccessAt
        self.headline = headline
        self.windows = windows
        self.inventoryCount = inventoryCount
        self.confirmed = confirmed
    }
}

/// One line of the usage log. `ts`, `session` and `seq` are stamped by `UsageLog`.
public struct UsageLogEvent: Codable, Equatable, Sendable {
    public enum Name: String, Codable, Sendable, CaseIterable {
        case appLaunched = "app.launched"
        case appLaunchFailed = "app.launchFailed"
        case appTerminating = "app.terminating"
        case appWoke = "app.woke"
        case providerStarted = "provider.started"
        case providerFailed = "provider.failed"
        case quotaRead = "quota.read"
        case quotaShown = "quota.shown"
        case menubarChanged = "menubar.changed"
        case popoverOpened = "popover.opened"
        case userAction = "user.action"
        case alertDelivered = "alert.delivered"
        case alertFailed = "alert.failed"
        case resetActivity = "reset.activity"
    }

    public enum Outcome: String, Codable, Sendable {
        case ok
        case failed
        case discarded
        case stopped
    }

    /// The command a reading came from.
    public enum Source: String, Codable, Sendable {
        case codexRateLimits = "codex app-server account/rateLimits/read"
        case claudeUsage = "claude /usage"
        case agyUsage = "agy usage"
    }

    /// `QuotaFailureReason`, by case name.
    public enum Reason: String, Codable, Sendable {
        case signInRequired
        case wrongAccount
        case noPlanLimits
        case unreadable
        case unavailable
        case monitoringStopped

        public init(_ reason: QuotaFailureReason) {
            self = switch reason {
            case .signInRequired: .signInRequired
            case .wrongAccount: .wrongAccount
            case .noPlanLimits: .noPlanLimits
            case .unreadable: .unreadable
            case .unavailable: .unavailable
            case .monitoringStopped: .monitoringStopped
            }
        }
    }

    public enum Mode: String, Codable, Sendable {
        case production
        case doctor
    }

    public enum Action: String, Codable, Sendable {
        case checkNow
        case retry
        case add
        case remove
        case rename
    }

    /// `AlertNotice`, by case name.
    public enum Notice: String, Codable, Sendable {
        case lowQuota
        case remoteLowQuota
        case limitRefilled
        case savedResetExpiring
        case resetApplied
        case needsAttention
        case test
    }

    public struct LoggedWindow: Codable, Equatable, Sendable {
        /// `QuotaWindowKind.key`.
        public var kind: String
        public var usedPercent: Double
        public var resetsAt: Date?

        public init(_ window: QuotaWindow) {
            kind = window.kind.key
            usedPercent = window.usedPercent
            resetsAt = window.resetsAt
        }
    }

    /// Claude Code's sign-in answer, as booleans only.
    public struct Auth: Codable, Equatable, Sendable {
        public var loggedIn: Bool?
        public var subscription: Bool?
        public var identityMatched: Bool?

        public init(loggedIn: Bool? = nil, subscription: Bool? = nil, identityMatched: Bool? = nil) {
            self.loggedIn = loggedIn
            self.subscription = subscription
            self.identityMatched = identityMatched
        }
    }

    public var ts: Date?
    public var session: String?
    public var seq: Int?
    public var event: Name
    public var provider: QuotaProvider?
    /// The app's own `provider:lowercased-uuid` token.
    public var account: String?
    public var source: Source?
    public var durationMs: Int?
    public var outcome: Outcome?
    public var reason: Reason?
    public var errorType: String?
    public var windows: [LoggedWindow]?
    /// Window keys the provider did not report.
    public var unreported: [String]?
    public var inventoryCount: Int?
    public var access: IncludedUsageAccess?
    /// The Codex weekly classifier: `canonical` or `rejected:<case>`.
    public var verdict: String?
    public var auth: Auth?
    public var shown: ShownAccount?
    public var accounts: [ShownAccount]?
    public var title: String?
    public var confident: Bool?
    public var attention: Bool?
    public var action: Action?
    public var notice: Notice?
    /// The alert's window key.
    public var window: String?
    public var scheduled: Bool?
    public var kind: RedactedEventRecord.Kind?
    public var mode: Mode?
    public var version: String?
    public var build: String?
    public var count: Int?

    public init(
        _ event: Name,
        provider: QuotaProvider? = nil,
        account: String? = nil,
        errorType: String? = nil,
        shown: ShownAccount? = nil,
        accounts: [ShownAccount]? = nil,
        title: String? = nil,
        confident: Bool? = nil,
        attention: Bool? = nil,
        action: Action? = nil,
        notice: Notice? = nil,
        window: String? = nil,
        scheduled: Bool? = nil,
        kind: RedactedEventRecord.Kind? = nil,
        mode: Mode? = nil,
        version: String? = nil,
        build: String? = nil,
        count: Int? = nil
    ) {
        self.event = event
        self.provider = provider
        self.account = account
        self.errorType = errorType
        self.shown = shown
        self.accounts = accounts
        self.title = title
        self.confident = confident
        self.attention = attention
        self.action = action
        self.notice = notice
        self.window = window
        self.scheduled = scheduled
        self.kind = kind
        self.mode = mode
        self.version = version
        self.build = build
        self.count = count
    }

    // MARK: Quota reads

    /// One read attempt. Each monitor sets exactly one outcome before recording it.
    public static func quotaRead(_ provider: QuotaProvider, account: String, source: Source) -> UsageLogEvent {
        var event = UsageLogEvent(.quotaRead, provider: provider, account: account)
        event.source = source
        return event
    }

    public mutating func succeeded(_ observation: QuotaObservation) {
        outcome = .ok
        capture(observation)
    }

    /// `monitoringStopped` is recorded as `stopped`.
    public mutating func failed(_ failure: QuotaFailureReason, error: (any Error)? = nil) {
        outcome = failure == .monitoringStopped ? .stopped : .failed
        reason = Reason(failure)
        errorType = error.map(Self.errorType)
    }

    /// The read finished after a newer sign-in or reconnect; nothing was recorded from it.
    public mutating func discarded(_ observation: QuotaObservation? = nil, error: (any Error)? = nil) {
        outcome = .discarded
        if let observation { capture(observation) }
        errorType = error.map(Self.errorType)
    }

    public mutating func classified(_ classification: WeeklyRateLimitClassification) {
        verdict = switch classification {
        case .canonical: "canonical"
        case let .rejected(failure): "rejected:\(Self.caseName(failure))"
        }
    }

    public mutating func measure(since start: ContinuousClock.Instant, now end: ContinuousClock.Instant = .now) {
        let elapsed = (end - start).components
        durationMs = Int(elapsed.seconds) * 1_000 + Int(elapsed.attoseconds / 1_000_000_000_000_000)
    }

    private mutating func capture(_ observation: QuotaObservation) {
        windows = observation.windows.map(LoggedWindow.init)
        unreported = observation.unreportedWindows.map(\.key)
        if case let .reported(snapshot) = observation.inventory {
            inventoryCount = snapshot.availableCount
        }
        access = observation.includedUsageAccess
    }

    // MARK: Error names

    /// The error's type, plus its case name when it is an enum. Never its message or payload.
    public static func errorType(_ error: any Error) -> String {
        let errorType = type(of: error)
        let typeName = String(describing: errorType)
        let mirror = Mirror(reflecting: error)
        guard mirror.displayStyle == .enum else { return identifier(typeName) ?? "Error" }
        let label: String? = if let payloadCase = mirror.children.first?.label {
            payloadCase
        } else if errorType is CustomStringConvertible.Type || errorType is CustomDebugStringConvertible.Type
                    || errorType is TextOutputStreamable.Type {
            nil
        } else {
            String(describing: error)
        }
        guard let typeName = identifier(typeName) else { return "Error" }
        guard let caseName = label.flatMap(identifier) else { return typeName }
        return "\(typeName).\(caseName)"
    }

    private static func caseName(_ failure: RateLimitClassificationFailure) -> String {
        switch failure {
        case .nonCanonicalLimitID: "nonCanonicalLimitID"
        case .nonCanonicalLimitName: "nonCanonicalLimitName"
        case .weeklyWindowMissing: "weeklyWindowMissing"
        case .ambiguousWeeklyWindows: "ambiguousWeeklyWindows"
        case .invalidWeeklyUsage: "invalidWeeklyUsage"
        case .missingWeeklyReset: "missingWeeklyReset"
        case .expiredWeeklyReset: "expiredWeeklyReset"
        }
    }

    /// The text when it is a plain ASCII Swift identifier; nil otherwise.
    private static func identifier(_ text: String) -> String? {
        guard let first = text.unicodeScalars.first, first == "_" || CharacterSet.letters.contains(first),
              text.unicodeScalars.count <= 80,
              text.unicodeScalars.allSatisfy({ $0.isASCII && ($0 == "_" || CharacterSet.alphanumerics.contains($0)) })
        else { return nil }
        return text
    }
}

/// Appends `UsageLogEvent` lines to `<directory>/usage-YYYY-MM-DD.jsonl` (UTC day). Calls are
/// synchronous and serialized, so line order is call order. Failures are swallowed: logging must
/// never change what the app does.
public final class UsageLog: @unchecked Sendable {
    public let directory: URL
    /// Eight hex characters naming this launch.
    public let session: String
    public let retentionDays: Int
    public let maximumTotalBytes: Int

    private let now: @Sendable () -> Date
    private let lock = NSLock()
    private let encoder: JSONEncoder
    private var sequence = 0
    private var currentDay: String?

    public init(
        directory: URL,
        session: String = String(UUID().uuidString.prefix(8)).lowercased(),
        retentionDays: Int = 14,
        maximumTotalBytes: Int = 20 * 1_024 * 1_024,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.directory = directory.standardizedFileURL
        self.session = session
        self.retentionDays = retentionDays
        self.maximumTotalBytes = maximumTotalBytes
        self.now = now
        encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Self.timestampStyle.format(date))
        }
        encoder.nonConformingFloatEncodingStrategy = .convertToString(
            positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan"
        )
        lock.withLock { startDay(at: now()) }
    }

    public func record(_ event: UsageLogEvent) {
        lock.withLock {
            let timestamp = now()
            sequence += 1
            var line = event
            line.ts = timestamp
            line.session = session
            line.seq = sequence
            let day = Self.day(of: timestamp)
            if day != currentDay { startDay(at: timestamp) }
            guard var data = try? encoder.encode(line) else { return }
            data.append(0x0A)
            append(data, to: fileURL(for: day))
        }
    }

    public func fileURL(for day: String) -> URL {
        directory.appendingPathComponent("usage-\(day).jsonl", isDirectory: false)
    }

    // MARK: Shared instance

    private static let sharedLock = NSLock()
    nonisolated(unsafe) private static var sharedLog: UsageLog?

    /// Set once at startup, only for the installed app and `--doctor`.
    public static var shared: UsageLog? {
        get { sharedLock.withLock { sharedLog } }
        set { sharedLock.withLock { sharedLog = newValue } }
    }

    public static var isEnabled: Bool { shared != nil }

    /// A no-op, without building the event, while no log is configured.
    public static func record(_ event: @autoclosure () -> UsageLogEvent) {
        guard let log = shared else { return }
        log.record(event())
    }

    // MARK: Files

    public static let timestampStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .gmt)

    /// `YYYY-MM-DD` in UTC.
    public static func day(of date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private func startDay(at date: Date) {
        currentDay = Self.day(of: date)
        try? PrivateFileIO.ensurePrivateDirectory(directory)
        prune(at: date)
    }

    /// Deletes days older than `retentionDays`, then the oldest days until the folder fits.
    private func prune(at date: Date) {
        let cutoff = Self.day(of: date.addingTimeInterval(-Double(retentionDays) * 86_400))
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        var files = names.compactMap { name -> (day: String, url: URL, size: Int)? in
            guard let day = Self.logDay(name) else { return nil }
            let url = directory.appendingPathComponent(name, isDirectory: false)
            var status = stat()
            guard lstat(url.path, &status) == 0, status.st_mode & S_IFMT == S_IFREG else { return nil }
            return (day, url, Int(status.st_size))
        }
        .sorted { $0.day < $1.day }

        files.removeAll { file in
            guard file.day < cutoff else { return false }
            unlink(file.url.path)
            return true
        }
        var total = files.reduce(0) { $0 + $1.size }
        for file in files where total > maximumTotalBytes {
            unlink(file.url.path)
            total -= file.size
        }
    }

    /// The day of a `usage-YYYY-MM-DD.jsonl` name.
    static func logDay(_ name: String) -> String? {
        guard name.hasPrefix("usage-"), name.hasSuffix(".jsonl") else { return nil }
        let day = String(name.dropFirst("usage-".count).dropLast(".jsonl".count))
        let digits = day.split(separator: "-", omittingEmptySubsequences: false)
        guard digits.map(\.count) == [4, 2, 2],
              digits.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) })
        else { return nil }
        return day
    }

    private func append(_ data: Data, to fileURL: URL) {
        var descriptor = openForAppend(fileURL)
        if descriptor < 0, errno == ENOENT {
            try? PrivateFileIO.ensurePrivateDirectory(directory)
            descriptor = openForAppend(fileURL)
        }
        guard descriptor >= 0 else { return }
        defer { close(descriptor) }

        var status = stat()
        guard fstat(descriptor, &status) == 0, status.st_mode & S_IFMT == S_IFREG else { return }
        if status.st_mode & 0o777 != 0o600 {
            guard fchmod(descriptor, mode_t(0o600)) == 0 else { return }
        }
        data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            var offset = 0
            while offset < bytes.count {
                let written = Darwin.write(descriptor, base.advanced(by: offset), bytes.count - offset)
                if written < 0 {
                    if errno == EINTR { continue }
                    return
                }
                offset += written
            }
        }
    }

    private func openForAppend(_ fileURL: URL) -> Int32 {
        open(fileURL.path, O_WRONLY | O_CREAT | O_APPEND | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600))
    }
}
