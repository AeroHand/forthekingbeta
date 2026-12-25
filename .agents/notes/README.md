# Agent Notes

Durable design, gameplay, architecture, and tooling decisions live under `.agents/notes/`.

## Layout

```text
.agents/notes/{proposed,implemented,rejected,archived}/{class}/yyyy-mm-dd-topic.md
```

- Create lifecycle and `{class}` directories on demand when adding the first note in that bucket.
- Suggested classes for this repository: `architecture`, `gameplay`, `ui`, `tooling`.

## Note format

Every note uses:

1. Title: `# Agent Note: <title>`
2. Status line immediately below the title: `Status: proposed | implemented | rejected`
3. First section: `## Problem`
4. Following sections:
   - `## Decision` (or `## Proposal` while `proposed`)
   - `## Alternatives considered`
   - `## Consequences`

Keep prose paragraphs on one physical line and use relative Markdown links.

## Lifecycle and archiving

The `archive-agent-notes` skill owns classification and archiving:

- **Implemented**: keep active while its rationale, invariants, or negative guarantees still guide future changes; archive when complete and unlikely to guide future work.
- **Archiving**: make no body edits; insert `Archived: YYYY-MM-DD` immediately below `Status: implemented` and move the note from `implemented/{class}/` to `archived/{class}/`.
- **Frozen archive**: never edit, reformat, or update outbound links in archived notes; redirect or remove inbound links from active docs as needed.
- **Rejected**: keep only as a guardrail against a tempting mistake; otherwise delete and clean up inbound links.
