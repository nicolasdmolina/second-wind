import Darwin
import Foundation
import Testing
@testable import SecondWind
@testable import SecondWindCore

private let start = Date(timeIntervalSince1970: 1_796_212_800) // 2026-12-02T12:00:00Z
private let accountID = UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!

@Test func usageLogWritesOneSortedLinePerEventInCallOrder() throws {
    let directory = try temporaryDirectory()
    let log = UsageLog(directory: directory, session: "abcd1234", now: { start })

    log.record(UsageLogEvent(.appLaunched, mode: .production, version: "1.0", build: "7"))
    log.record(UsageLogEvent(.userAction, provider: .codex, account: "codex:x", action: .checkNow))
    log.record(UsageLogEvent(.appWoke))

    let lines = try logLines(log.fileURL(for: "2026-12-02"))
    #expect(lines.count == 3)
    #expect(lines[0] == #"{"build":"7","event":"app.launched","mode":"production","seq":1,"session":"abcd1234","ts":"2026-12-02T12:00:00.000Z","version":"1.0"}"#)
    let events = try lines.map(decode)
    #expect(events.map(\.seq) == [1, 2, 3])
    #expect(events.map(\.event) == [.appLaunched, .userAction, .appWoke])
    #expect(events[1].action == .checkNow)
    #expect(events.allSatisfy { $0.session == "abcd1234" && $0.ts == start })
}

@Test func usageLogOmitsFieldsThatAreNotSet() throws {
    let directory = try temporaryDirectory()
    let log = UsageLog(directory: directory, session: "00000000", now: { start })

    log.record(UsageLogEvent(.appTerminating))

    let line = try #require(try logLines(log.fileURL(for: "2026-12-02")).first)
    let object = try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
    #expect(Set(object.keys) == ["event", "seq", "session", "ts"])
}

@Test func usageLogStartsANewFileEachUTCDay() throws {
    let directory = try temporaryDirectory()
    let clock = TestClock(start.addingTimeInterval(11 * 3_600 + 59 * 60)) // 23:59Z
    let log = UsageLog(directory: directory, session: "00000000", now: { clock.now })

    log.record(UsageLogEvent(.appWoke))
    clock.advance(by: 120)
    log.record(UsageLogEvent(.appWoke))

    let first = try logLines(log.fileURL(for: "2026-12-02"))
    let second = try logLines(log.fileURL(for: "2026-12-03"))
    #expect(first.count == 1)
    #expect(second.count == 1)
    #expect(try decode(second[0]).seq == 2)
}

@Test func usageLogDeletesOldDaysThenOldestUntilUnderTheCap() throws {
    let directory = try temporaryDirectory()
    func write(_ day: String, bytes: Int) throws {
        let url = directory.appendingPathComponent("usage-\(day).jsonl")
        try Data(repeating: 0x41, count: bytes).write(to: url)
    }
    try write("2026-11-01", bytes: 10) // 31 days old
    try write("2026-11-17", bytes: 10) // 15 days old
    try write("2026-11-18", bytes: 10) // 14 days old: kept
    try write("2026-11-29", bytes: 10)
    try write("2026-12-01", bytes: 10)
    try Data("keep".utf8).write(to: directory.appendingPathComponent("notes.txt"))
    try Data("keep".utf8).write(to: directory.appendingPathComponent("usage-latest.jsonl"))

    _ = UsageLog(directory: directory, maximumTotalBytes: 1_000, now: { start })
    #expect(try files(in: directory) == [
        "notes.txt", "usage-2026-11-18.jsonl", "usage-2026-11-29.jsonl", "usage-2026-12-01.jsonl", "usage-latest.jsonl"
    ])

    _ = UsageLog(directory: directory, maximumTotalBytes: 25, now: { start })
    #expect(try files(in: directory) == [
        "notes.txt", "usage-2026-11-29.jsonl", "usage-2026-12-01.jsonl", "usage-latest.jsonl"
    ])

    _ = UsageLog(directory: directory, maximumTotalBytes: 15, now: { start })
    #expect(try files(in: directory) == ["notes.txt", "usage-2026-12-01.jsonl", "usage-latest.jsonl"])
}

@Test func usageLogKeepsItsFolderAndFilesPrivate() throws {
    let directory = try temporaryDirectory().appendingPathComponent("logs", isDirectory: true)
    let log = UsageLog(directory: directory, now: { start })
    log.record(UsageLogEvent(.appWoke))

    #expect(try permissions(of: directory) == 0o700)
    #expect(try permissions(of: log.fileURL(for: "2026-12-02")) == 0o600)

    #expect(chmod(log.fileURL(for: "2026-12-02").path, mode_t(0o644)) == 0)
    log.record(UsageLogEvent(.appWoke))
    #expect(try permissions(of: log.fileURL(for: "2026-12-02")) == 0o600)
}

@Test func usageLogSwallowsWriteFailures() throws {
    let blocker = try temporaryDirectory().appendingPathComponent("file", isDirectory: false)
    try Data().write(to: blocker)
    let log = UsageLog(directory: blocker.appendingPathComponent("logs", isDirectory: true), now: { start })
    log.record(UsageLogEvent(.appWoke))
}

@Test func errorTypesNameTheTypeAndCaseButNeverThePayloadOrMessage() {
    #expect(UsageLogEvent.errorType(LeakyError.payload("jane@example.com")) == "LeakyError.payload")
    #expect(UsageLogEvent.errorType(LeakyError.plain) == "LeakyError.plain")
    #expect(UsageLogEvent.errorType(DescribedError.one) == "DescribedError")
    #expect(UsageLogEvent.errorType(MessageError(message: "jane@example.com")) == "MessageError")
    #expect(UsageLogEvent.errorType(GuardRuntimeError.rejectedWeeklyLimit("x")) == "GuardRuntimeError.rejectedWeeklyLimit")
    #expect(UsageLogEvent.errorType(AntigravityUsageError.unverifiedCommand) == "AntigravityUsageError.unverifiedCommand")
}

@Test func quotaReadRecordsTheParsedReadingAndVerdict() throws {
    var read = UsageLogEvent.quotaRead(.codex, account: "codex:a", source: .codexRateLimits)
    let reset = start.addingTimeInterval(3_600)
    read.succeeded(QuotaObservation(
        observedAt: start,
        windows: [QuotaWindow(kind: .weekly, usedPercent: 42.5, resetsAt: reset)],
        unreportedWindows: [.session],
        inventory: .reported(ResetInventorySnapshot(availableCount: 2, expiries: .unlisted, fetchedAt: start)),
        includedUsageAccess: .allowed
    ))
    read.classified(.rejected(.nonCanonicalLimitID("someone@example.com")))

    #expect(read.outcome == .ok)
    #expect(read.windows?.first?.kind == "weekly")
    #expect(read.windows?.first?.usedPercent == 42.5)
    #expect(read.windows?.first?.resetsAt == reset)
    #expect(read.unreported == ["session"])
    #expect(read.inventoryCount == 2)
    #expect(read.access == .allowed)
    #expect(read.verdict == "rejected:nonCanonicalLimitID")
    #expect(UsageLogEvent.Source.codexRateLimits.rawValue.hasSuffix(AppServerMethod.accountRateLimitsRead.rawValue))

    var stopped = UsageLogEvent.quotaRead(.claude, account: "claude:a", source: .claudeUsage)
    stopped.failed(.monitoringStopped, error: ClaudeUsageParseError.notLocalCommand)
    #expect(stopped.outcome == .stopped)
    #expect(stopped.reason == .monitoringStopped)
    #expect(stopped.errorType == "ClaudeUsageParseError.notLocalCommand")
}

@Test @MainActor func usageLogNeverHoldsNamesEmailsOrErrorText() throws {
    let email = "jane.doe@example.com"
    let claude = ClaudeProfilePresentation(
        id: accountID.uuidString.lowercased(), displayName: email, accountHint: "j•••@example.com", planName: "Max",
        windows: [], status: .healthy, detail: "Signed in as \(email)", signInURL: URL(string: "https://claude.ai/login?token=secret"),
        quota: QuotaAccountRecord(
            provider: .claude,
            accountID: accountID,
            lastSuccess: QuotaObservation(
                observedAt: start.addingTimeInterval(-30),
                windows: [QuotaWindow(kind: .weekly, usedPercent: 50, resetsAt: start.addingTimeInterval(86_400))],
                inventory: .notTracked
            )
        ),
        email: email
    )
    let model = GuardAppModel(claudeProfiles: [claude], referenceDate: start)
    let directory = try temporaryDirectory()
    let log = UsageLog(directory: directory, now: { start })

    var read = UsageLogEvent.quotaRead(.claude, account: AccountRef(provider: .claude, id: accountID).token, source: .claudeUsage)
    read.auth = UsageLogEvent.Auth(loggedIn: true, subscription: true, identityMatched: false)
    read.failed(.wrongAccount, error: LeakyError.payload(email))
    log.record(read)
    var failed = UsageLogEvent.quotaRead(.claude, account: "claude:x", source: .claudeUsage)
    failed.failed(.unavailable, error: MessageError(message: "Could not reach \(email)"))
    log.record(failed)
    let shown = ShownAccount.all(model: model, now: start)
    for account in shown {
        log.record(UsageLogEvent(.quotaShown, provider: account.provider, account: account.account, shown: account))
    }
    log.record(UsageLogEvent(.popoverOpened, accounts: shown))

    let text = try String(contentsOf: log.fileURL(for: "2026-12-02"), encoding: .utf8)
    #expect(shown.count == 1)
    #expect(shown.first?.account == "claude:\(accountID.uuidString.lowercased())")
    #expect(shown.first?.age == .current)
    #expect(shown.first?.headline == "weekly")
    #expect(text.contains(#""remaining":50"#))
    for secret in ["jane", "example.com", "@", "Could not reach", "Max", "secret", "Signed in"] {
        #expect(!text.contains(secret), "log contains \(secret)")
    }
}

// MARK: - Helpers

private enum LeakyError: Error, LocalizedError {
    case plain
    case payload(String)

    var errorDescription: String? { "Signed in as jane@example.com" }
}

private enum DescribedError: Error, CustomStringConvertible {
    case one
    var description: String { "jane@example.com" }
}

private struct MessageError: Error, LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ date: Date) { current = date }

    var now: Date { lock.withLock { current } }
    func advance(by interval: TimeInterval) { lock.withLock { current += interval } }
}

private func decode(_ line: String) throws -> UsageLogEvent {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
        try UsageLog.timestampStyle.parse(decoder.singleValueContainer().decode(String.self))
    }
    return try decoder.decode(UsageLogEvent.self, from: Data(line.utf8))
}

private func logLines(_ url: URL) throws -> [String] {
    try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
}

private func files(in directory: URL) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
}

private func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("usage-log-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func permissions(of url: URL) throws -> UInt16 {
    var status = stat()
    guard lstat(url.path, &status) == 0 else { throw POSIXError(.ENOENT) }
    return UInt16(status.st_mode & 0o777)
}
