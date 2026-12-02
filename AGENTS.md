# Second Wind

- Build with `swift build`; test with `swift test`.
- Keep the core target UI-independent and deterministic.
- Never read, copy, print, or persist OAuth token values. Authentication belongs to the Codex app-server inside an app-owned `CODEX_HOME`.
- Never call private ChatGPT backend endpoints. Use the stable Codex app-server JSON-RPC methods only.
- Claude: never read Claude credentials or Keychain items and never call Anthropic endpoints directly. Use the official `claude` executable inside an app-owned `CLAUDE_CONFIG_DIR` with `ANTHROPIC_*`/`CLAUDE_*` stripped.
- Claude usage polling must stay zero-cost: only `/usage` with `local_command == "usage"` and zero turns is accepted; anything else stops polling. Never run `/limit-reset`; Claude resets are redeemed by the user on claude.ai.
- Live verification may read account and rate-limit state but must not consume a real reset.
- A reset may be requested only from the canonical Codex weekly window; 5-hour and model-specific windows must fail closed.
- Persist an idempotency key before any consume request and reuse it after ambiguous failures.
- Use `apply_patch` for source edits and preserve unrelated workspace changes.
- Public release preparation is source-only unless publication is explicitly requested.
- Keep new profiles and launch at login opt-in; preserve existing saved preferences.
- Never require CodexBar or a particular number of accounts for enrollment.
- Run `./scripts/test_tooling.sh` for script changes and the native release check for UI changes.
- UI uses the tokens in `Sources/SecondWind/DesignTokens.swift`; follow `DESIGN.md`. Add new preview kinds to `scripts/native_release_check.sh`.
- Every change goes through a branch and a pull request; merge after CI passes.
- Keep private planning, runtime files, and generated QA/build output out of Git.

## Logs and improvement loop

- The installed app writes a local usage log to `~/Library/Application Support/SecondWind/logs/usage-YYYY-MM-DD.jsonl`, with one JSON object per line and one file per UTC day. `--doctor` writes there too. Previews, `--diagnostic-ui`, `--preflight` and the tests write nothing.
- Files stay on this Mac. They are kept 14 days and 20 MB in total, and the oldest are deleted first.
- Every line has `ts`, `session` (one launch), `seq` (order within a launch) and `event`. The events are:
  - `quota.read`: one provider read, with source, timing, outcome, failure reason, the parsed windows and the Codex weekly verdict.
  - `quota.shown`: an account's displayed values changed, including whether the reading was local or came from another Mac.
  - `menubar.changed`, `popover.opened`: what the user saw.
  - `user.action`, `alert.delivered` / `alert.failed`, `reset.activity`.
  - `app.*` and `provider.*`: lifecycle.
  - The schema is `UsageLogEvent` in `Sources/SecondWindCore/UsageLog.swift`.
- Privacy: the log holds app account ids, event names, numbers, timings and outcomes only. Never add emails, display names, tokens, cookies, sign-in URLs, credit ids, raw provider output or error message text. Keep every field typed. Don't add a free-text slot.
- Read the logs with `jq`:
  - Last two days: `cat ~/Library/Application\ Support/SecondWind/logs/usage-*.jsonl | jq -c 'select(.ts > "'$(date -u -v-2d +%FT%T)'")'`
  - Failed reads: `jq -c 'select(.event=="quota.read" and .outcome!="ok")'`
  - One account's timeline: `jq -c 'select(.account=="codex:<id>")'`
- Older Codex reset history is also in `events.json`, and sync passes are in `sync-events.json`, in the same folder.
- When asked how to improve this project, read the last days of logs first.
