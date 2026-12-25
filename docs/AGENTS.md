# Documentation Standard

Repository rules for engineering documentation and code comments. The `doc-standards` skill owns the workflow that applies this standard; frozen archived Agent Notes under `.agents/notes/archived/` are excluded from editorial maintenance and gates.

## Hierarchy and detail

- Keep full detail about a document's own subject.
- Summarize direct children by purpose, responsibility, and high-level behavior; move deeper detail to the owning descendant and link to it.
- Keep one authoritative home per fact (architecture, rationale, data format, or rule). Repeat only the minimal local contract needed at the point of use, and link to the owning home.

## Forms: tutorial vs. reference

Classify every human-facing document by intended use, not path or title:

- **Tutorial**: leads a reader through ordered steps to an observable outcome; introduce concepts in prerequisite order and defer advanced detail to later tutorials or references.
- **Reference**: supports non-sequential lookup within an explicit scope.
- Split substantial mixed forms; keep a small secondary form in a clearly labeled section.

## Document budgets

Always-loaded docs have positive integer ceilings in `scripts/doc-budgets.manifest.json`, enforced by `node scripts/verify-doc-budgets.mjs` (use `--list` to inspect current totals).

**Budget units (distinct from model tokens):** After NFC normalization, split at whitespace. Each Han, Hiragana, Katakana, or Hangul letter (Unicode `Script_Extensions`) counts as one unit. In a chunk containing these letters, count each remaining run once unless it consists only of punctuation or combining marks. Every other chunk counts once, including standalone punctuation. Example: `API中文 v2` costs 4 units.

**When the budget gate fails**, apply this order:

1. **Relocate** — move detail to its owning descendant and leave a concise pointer.
2. **Condense** — cut repetition, narration, and filler while preserving every required proposition.
3. **Raise** — increase the ceiling in `scripts/doc-budgets.manifest.json` only with explicit justification in the change/PR.

## Slop checklist

- **Reasoning-transcript leakage**: narrated session history, dead draft citations, review choreography, or line-by-line control-flow narration.
- **Duplication**: copied explanations across docs instead of linking to one home.
- **Hand-written inventories**: manual file, symbol, or status catalogs that drift from the actual codebase.
- **Stale spec prose in `implemented/` notes**: remove migration plans, acceptance checklists, and future-tense spec language once shipped; keep concise verification contracts and named coverage gaps.
- **Unverified operational claims**: verify commands, defaults, and behavior against current code or execution; name any unverified claim and its verification owner.

## Language

Engineering docs are authored in Simplified Chinese or English as fits the audience. This repository does not use bilingual `.zh.md` / `.i18n.yaml` Markdown pairing (in-game localization lives in Dota 2 KV files under `game/` and `content/`).
