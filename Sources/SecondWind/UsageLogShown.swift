import Foundation
import SecondWindCore

extension ShownAccount {
    init(_ display: AccountQuotaDisplay, account: AccountRef, source: Source) {
        let inventoryCount: Int? = if case let .known(count, _, _, _, _)? = display.inventory { count } else { nil }
        let age: Age = switch display.age {
        case .never: .never
        case .current: .current
        case .stale: .stale
        case .failed: .failed
        }
        self.init(
            provider: account.provider,
            account: account.token,
            source: source,
            age: age,
            lastSuccessAt: display.age.lastSuccess,
            headline: display.headline?.id,
            windows: display.windows.map { window in
                let state: Window.State = switch window.state {
                case .current: .current
                case .stale: .stale
                case .unreported: .unreported
                case .awaitingRefill: .awaitingRefill
                }
                return Window(kind: window.id, remaining: window.remaining, resetsAt: window.resetsAt, state: state)
            },
            inventoryCount: inventoryCount,
            confirmed: display.isConfirmed
        )
    }

    /// Every account card the popover draws, in its order, built by the card's own display.
    @MainActor
    static func all(model: GuardAppModel, now: Date) -> [ShownAccount] {
        let remote = model.remoteOnlyAccounts(now: now)
        func remoteCards(_ provider: QuotaProvider) -> [ShownAccount] {
            remote.filter { $0.host.account.provider == provider }.map { synced in
                ShownAccount(
                    QuotaDisplayBuilder.remote(synced.reading.account, now: now),
                    account: AccountRef(provider: provider, id: synced.host.account.profileID),
                    source: .remote
                )
            }
        }
        let codex = model.profiles.compactMap { profile -> ShownAccount? in
            guard let ref = AccountRef(provider: .codex, rawID: profile.id) else { return nil }
            let borrowed = model.borrowedReading(provider: .codex, email: profile.email, record: profile.quota, now: now)
            return ShownAccount(QuotaDisplayBuilder.codex(profile, model: model, now: now),
                                account: ref, source: borrowed == nil ? .local : .remote)
        }
        let claude = model.claudeProfiles.compactMap { profile -> ShownAccount? in
            guard let ref = AccountRef(provider: .claude, rawID: profile.id) else { return nil }
            let borrowed = model.borrowedReading(provider: .claude, email: profile.email, record: profile.quota, now: now)
            return ShownAccount(QuotaDisplayBuilder.claude(profile, model: model, now: now),
                                account: ref, source: borrowed == nil ? .local : .remote)
        }
        let antigravity = model.antigravity.map { [ShownAccount($0.display(at: now), account: $0.ref, source: .local)] } ?? []
        return codex + remoteCards(.codex) + claude + remoteCards(.claude) + antigravity
    }
}

/// Logs `quota.shown` for each account whose displayed values changed since it was last logged.
/// A new read that shows the same values is already in its `quota.read` line, so the read time
/// alone does not count as a change.
@MainActor
final class ShownQuotaLog {
    private var lastLogged: [String: ShownAccount] = [:]

    func update(model: GuardAppModel, now: Date) {
        guard UsageLog.isEnabled else { return }
        var current: [String: ShownAccount] = [:]
        for shown in ShownAccount.all(model: model, now: now) where current[shown.account] == nil {
            var compared = shown
            compared.lastSuccessAt = nil
            current[shown.account] = compared
            if lastLogged[shown.account] != compared {
                UsageLog.record(UsageLogEvent(.quotaShown, provider: shown.provider, account: shown.account, shown: shown))
            }
        }
        lastLogged = current
    }
}
