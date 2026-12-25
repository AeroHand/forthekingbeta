#!/usr/bin/env node
// Enforce mixed-script budget units from scripts/doc-budgets.manifest.json.

import { existsSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(fileURLToPath(new URL('..', import.meta.url)))
const MANIFEST_PATH = resolve(root, 'scripts/doc-budgets.manifest.json')

const cjkLetter = /(?=\p{L})[\p{scx=Han}\p{scx=Hiragana}\p{scx=Katakana}\p{scx=Hangul}]/u

function countUnits(text) {
  let units = 0
  for (const chunk of text.normalize('NFC').match(/\S+/g) ?? []) {
    const parts = chunk.split(cjkLetter)
    // Keep whitespace counting for chunks without CJK letters, including standalone punctuation.
    if (parts.length === 1) units++
    else {
      units += parts.length - 1
      for (const part of parts) if (/[^\p{P}\p{M}]/u.test(part)) units++
    }
  }
  return units
}

const manifest = JSON.parse(readFileSync(MANIFEST_PATH, 'utf8'))
const listOnly = process.argv.includes('--list')
const failures = []
const rows = []

for (const [path, ceiling] of Object.entries(manifest)) {
  if (!Number.isInteger(ceiling) || ceiling <= 0) {
    rows.push(`BAD   ${'—'.padStart(6)} / ${String(ceiling).padEnd(6)} ${path}`)
    failures.push(`${path}: ceiling must be a positive integer, got ${ceiling}`)
    continue
  }
  const abs = resolve(root, path)
  if (!existsSync(abs)) {
    rows.push(`MISS  ${'—'.padStart(6)} / ${String(ceiling).padEnd(6)} ${path}`)
    failures.push(`${path}: budgeted file does not exist (renamed or deleted? update scripts/doc-budgets.manifest.json in the same change)`)
    continue
  }
  const units = countUnits(readFileSync(abs, 'utf8'))
  rows.push(`${units <= ceiling ? 'ok  ' : 'OVER'}  ${String(units).padStart(6)} / ${String(ceiling).padEnd(6)} ${path}`)
  if (units > ceiling) {
    failures.push(`${path}: ${units} budget units exceed the ceiling of ${ceiling} — relocate or condense per docs/AGENTS.md (raising the ceiling requires justification in the PR)`)
  }
}

if (listOnly) {
  console.log(rows.join('\n'))
  process.exit(0)
}

if (failures.length > 0) {
  console.error('verify-doc-budgets failed:\n')
  for (const failure of failures) console.error(`  ${failure}`)
  console.error('\nSee docs/AGENTS.md for the documentation standard and the relocation-first rule.')
  process.exit(1)
}

console.log(`verify-doc-budgets: ${Object.keys(manifest).length} budgeted docs within ceiling.`)
