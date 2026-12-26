## Agent skills

### Issue tracker

Issues and specs are tracked in GitHub Issues (`AeroHand/forthekingbeta`) via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Uses the five default triage labels (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context layout (`GLOSSARY.md` and `docs/adr/` at the repo root). See `docs/agents/domain.md`.

## Repository Map

- **Terms**: `GLOSSARY.md` (domain names & legacy wire aliases)
- **VScript**: `game/dota_addons/wangzhetest/scripts/vscripts/` (`addon_game_mode.lua` entry; boundaries in `.agents/notes/implemented/architecture/2026-12-26-vscript-boundaries.md`)
- **KV data**: `game/dota_addons/wangzhetest/scripts/npc/kv/` (`node scripts/verify-kv-split.mjs`)
- **Panorama**: `content/dota_addons/wangzhetest/panorama/` (source) & `game/dota_addons/wangzhetest/panorama/` (compiled/loc; `docs/panorama.md`)
- **Checks**: `node scripts/verify-all.mjs --compiled`; engine/live guides in `docs/engine-compatibility.md` and `docs/workshop-validation.md`

## Documentation and decisions

Agent Notes follow `.agents/notes/README.md`, documentation follows `docs/AGENTS.md`, and session discipline is defined below (this repository does not use bilingual Markdown pairing).

## Session discipline

Act only on an explicit execution signal and confirmed scope; otherwise ask one clarifying question.
Failed checks block commits: fix or explain them this turn and name each failed check in the final report.
Inspect files before editing or describing them; report only verified reading and completed work.
Destructive or irreversible actions (deletions, history rewrites, force-push) require an explicit, named confirmation.
Own small tasks; reuse valid context; delegate substantial independent work. Default: 2–3 active subagents, descendants included; ask before exceeding three. Prioritize fixes and observable real-entry acceptance.

## Git & Review

- **Local checkpoint commits**: After scoped edits and relevant checks pass, create a local checkpoint commit with ordinary Git; leave pushing to an explicit user request. Mark incomplete commits `WIP` (a WIP commit is not a completed checkpoint).
- **Workspace & runtime coordination**: Keep unrelated worktree edits intact and confirm merge direction if a user edit overlaps current work. Avoid overlapping edits to shared files, concurrent `resourcecompiler` runs, or concurrent live Dota 2 Tools / MCP tests.
- **Temporary branches/worktrees**: Declare path, purpose, and cleanup trigger on creation; delete once commits reach a recoverable remote ref, preserving unverified branches as recovery points.
- **High-risk review**: Changes to server/client authority, custom events/NetTables, round or game-state lifecycle, economy/item IDs, or core combat rules follow `implement -> verify -> local commit -> code-review (baseline..HEAD)` before push. Rank findings by `P1/P2/P3`, apply fixes with authorization, re-verify, and commit fixes separately.
- **Confirmed actions**: Require explicit user confirmation before `push`, `amend`, `rebase`, `squash`, or history rewrites.
