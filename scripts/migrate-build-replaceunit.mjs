#!/usr/bin/env node
// Safely migrate statue build/upgrade DataDriven ReplaceUnit blocks to BuildSwap_Replace via RunScript.
// Dry-run by default; pass --apply to write changes. Optional --file <path> targets a split KV file
// (e.g. game/dota_addons/wangzhetest/scripts/npc/kv/abilities/build_abilities.kv).

import { existsSync, readFileSync, writeFileSync } from 'node:fs'
import { isAbsolute, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const REPO_ROOT = resolve(fileURLToPath(new URL('..', import.meta.url)))
const DEFAULT_FILE = 'game/dota_addons/wangzhetest/scripts/npc/npc_abilities_custom.txt'
const BUILD_ABILITY_RE = /^[QWEDFGRX]\d+_\d+[a-z]?$/
const BUILD_SWAP_SCRIPT = 'scripts/vscripts/systems/build_swap.lua'
const BUILD_SWAP_FUNCTION = 'BuildSwap_Replace'
const EXPECTED_BUILDING_SCRIPT = 'scripts/vscripts/building.lua'

function parseArgs(argv) {
  let apply = false
  let file = DEFAULT_FILE
  let help = false

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i]
    if (arg === '--apply') {
      apply = true
    } else if (arg === '--help' || arg === '-h') {
      help = true
    } else if (arg === '--file') {
      const next = argv[++i]
      if (!next) throw new Error('Missing value for --file')
      file = next
    } else if (arg.startsWith('--file=')) {
      file = arg.slice('--file='.length)
      if (!file) throw new Error('Missing value for --file=')
    } else {
      throw new Error(`Unknown argument: ${arg}`)
    }
  }

  return { apply, file, help }
}

function printUsage() {
  console.log(
    [
      'Usage: node scripts/migrate-build-replaceunit.mjs [--file <path>] [--apply]',
      '',
      'Options:',
      `  --file <path>  Target KV file (default: ${DEFAULT_FILE})`,
      '  --apply        Write converted output back to the file (default: dry-run)',
      '  -h, --help     Show this help message',
    ].join('\n'),
  )
}

function stripComment(line) {
  let inQuote = false
  for (let i = 0; i < line.length; i++) {
    const ch = line[i]
    if (ch === '"' && line[i - 1] !== '\\') {
      inQuote = !inQuote
    } else if (!inQuote && ch === '/' && line[i + 1] === '/') {
      return { code: line.slice(0, i), comment: line.slice(i) }
    }
  }
  return { code: line, comment: '' }
}

function tokenizeKvLine(line) {
  const { code, comment } = stripComment(line)
  const tokens = []
  let i = 0
  while (i < code.length) {
    const ch = code[i]
    if (/\s/.test(ch)) {
      i++
      continue
    }
    if (ch === '{' || ch === '}') {
      tokens.push({ type: ch, value: ch })
      i++
      continue
    }
    if (ch === '"') {
      let j = i + 1
      let val = ''
      while (j < code.length) {
        if (code[j] === '\\' && j + 1 < code.length) {
          val += code[j] + code[j + 1]
          j += 2
          continue
        }
        if (code[j] === '"') break
        val += code[j]
        j++
      }
      if (j >= code.length) {
        throw new Error(`Unterminated quoted string in line: ${line}`)
      }
      tokens.push({ type: 'string', value: val })
      i = j + 1
      continue
    }
    let j = i
    while (j < code.length && !/[\s"{}]/.test(code[j])) j++
    tokens.push({ type: 'atom', value: code.slice(i, j) })
    i = j
  }
  return { tokens, comment }
}

function extractAbilities(lines) {
  const abilities = []
  const stack = []
  let pendingKey = null
  let currentAbility = null

  for (let i = 0; i < lines.length; i++) {
    const { tokens } = tokenizeKvLine(lines[i])
    for (let t = 0; t < tokens.length; t++) {
      const tok = tokens[t]
      if (tok.type === 'string' || tok.type === 'atom') {
        const next = tokens[t + 1]
        if (next && (next.type === 'string' || next.type === 'atom')) {
          if (stack.length === 2 && currentAbility && tok.value === 'BaseClass') {
            currentAbility.baseClass = next.value
          }
          t++
          continue
        }
        pendingKey = tok.value
      } else if (tok.type === '{') {
        const key = pendingKey
        pendingKey = null
        stack.push({ key, startLine: i })
        if (stack.length === 2 && key && key !== 'Version') {
          currentAbility = {
            name: key,
            startLine: i,
            endLine: -1,
            baseClass: null,
          }
        }
      } else if (tok.type === '}') {
        if (stack.length === 0) {
          throw new Error(`Unexpected closing brace at line ${i + 1}`)
        }
        const popped = stack.pop()
        if (stack.length === 1 && currentAbility) {
          currentAbility.endLine = i
          abilities.push(currentAbility)
          currentAbility = null
        }
        void popped
      }
    }
  }

  if (stack.length !== 0) {
    throw new Error(`Unbalanced braces at EOF (remaining depth: ${stack.length})`)
  }
  return abilities
}

function parseKvBlockNode(lines, startLine, endLine) {
  // Parse a single named block starting at startLine (whose key line precedes or shares '{').
  const entries = []
  const comments = new Map()
  const stack = []
  let pendingKey = null

  for (let i = startLine; i <= endLine; i++) {
    const { tokens, comment } = tokenizeKvLine(lines[i])
    for (let t = 0; t < tokens.length; t++) {
      const tok = tokens[t]
      if (tok.type === 'string' || tok.type === 'atom') {
        const next = tokens[t + 1]
        if (next && (next.type === 'string' || next.type === 'atom')) {
          const parent = stack[stack.length - 1]
          if (parent) {
            parent.children.push({ type: 'kv', key: tok.value, value: next.value, line: i, comment })
            if (comment) comments.set(`${parent.path}/${tok.value}`, comment)
          }
          t++
          continue
        }
        pendingKey = tok.value
      } else if (tok.type === '{') {
        const key = pendingKey
        pendingKey = null
        const parent = stack[stack.length - 1]
        const path = parent ? `${parent.path}/${key}` : String(key)
        const node = { type: 'block', key, path, line: i, children: [] }
        if (parent) parent.children.push(node)
        stack.push(node)
      } else if (tok.type === '}') {
        const finished = stack.pop()
        if (stack.length === 0) return { root: finished, comments }
      }
    }
  }
  throw new Error(`Unterminated block starting at line ${startLine + 1}`)
}

function findReplaceUnitBlocks(lines) {
  const blocks = []
  const stack = []
  let pendingKey = null
  let pendingKeyLine = -1
  let existingBuildSwapCount = 0

  for (let i = 0; i < lines.length; i++) {
    const { tokens } = tokenizeKvLine(lines[i])
    for (let t = 0; t < tokens.length; t++) {
      const tok = tokens[t]
      if (tok.type === 'string' || tok.type === 'atom') {
        const next = tokens[t + 1]
        if (next && (next.type === 'string' || next.type === 'atom')) {
          if (tok.value === 'Function' && next.value === BUILD_SWAP_FUNCTION) {
            existingBuildSwapCount++
          }
          t++
          continue
        }
        pendingKey = tok.value
        pendingKeyLine = i
      } else if (tok.type === '{') {
        const key = pendingKey
        const keyLine = pendingKeyLine
        pendingKey = null
        pendingKeyLine = -1
        const entry = { key, keyLine, openLine: i }
        stack.push(entry)
        if (key === 'ReplaceUnit') {
          const abilityEntry = stack[1]
          const eventEntry = stack[2]
          entry.isReplaceUnit = true
          entry.abilityName = abilityEntry?.key ?? '<unknown>'
          entry.eventName = eventEntry?.key ?? '<unknown>'
        }
      } else if (tok.type === '}') {
        const entry = stack.pop()
        if (entry?.isReplaceUnit) {
          blocks.push({
            abilityName: entry.abilityName,
            eventName: entry.eventName,
            startLine: entry.keyLine,
            openLine: entry.openLine,
            endLine: i,
          })
        }
      }
    }
  }

  return { blocks, existingBuildSwapCount }
}

function validateAndPlanBlock(lines, block) {
  const { abilityName, eventName, startLine, endLine } = block
  if (abilityName.startsWith('jn_')) {
    return { error: `Refusing to touch combat ability "${abilityName}" at line ${startLine + 1}` }
  }
  if (!BUILD_ABILITY_RE.test(abilityName)) {
    return { error: `Ability "${abilityName}" at line ${startLine + 1} does not match statue build pattern` }
  }
  if (eventName !== 'OnChannelSucceeded') {
    return { error: `ReplaceUnit in "${abilityName}" at line ${startLine + 1} is inside "${eventName}", expected "OnChannelSucceeded"` }
  }

  const { root } = parseKvBlockNode(lines, startLine, endLine)
  if (!root || root.key !== 'ReplaceUnit') {
    return { error: `Failed to parse ReplaceUnit block for "${abilityName}" at line ${startLine + 1}` }
  }

  let unitName = null
  let unitNameComment = ''
  let target = null
  let onSpawnNode = null

  for (const child of root.children) {
    if (child.type === 'kv' && child.key === 'UnitName') {
      unitName = child.value
      unitNameComment = child.comment
    } else if (child.type === 'kv' && child.key === 'Target') {
      target = child.value
    } else if (child.type === 'block' && child.key === 'OnSpawn') {
      if (onSpawnNode) {
        return { error: `Duplicate OnSpawn block in "${abilityName}" at line ${startLine + 1}` }
      }
      onSpawnNode = child
    } else {
      return { error: `Unexpected entry "${child.key}" inside ReplaceUnit of "${abilityName}" at line ${child.line + 1}` }
    }
  }

  if (!unitName || !/^npc_unit_/.test(unitName)) {
    return { error: `Invalid or missing UnitName "${unitName}" in "${abilityName}" at line ${startLine + 1}` }
  }
  if (target !== 'CASTER') {
    return { error: `Unexpected Target "${target}" in "${abilityName}" at line ${startLine + 1}` }
  }
  if (!onSpawnNode || onSpawnNode.children.length === 0) {
    return { error: `Missing or empty OnSpawn block in "${abilityName}" at line ${startLine + 1}` }
  }

  let hasBuildBuilding = false
  let hasRemoveX = false
  let hexValue = null

  for (const spawnChild of onSpawnNode.children) {
    if (spawnChild.type !== 'block' || spawnChild.key !== 'RunScript') {
      return { error: `Unsupported OnSpawn action "${spawnChild.key}" in "${abilityName}" at line ${spawnChild.line + 1}` }
    }
    let scriptFile = null
    let fn = null
    let hex = null
    for (const arg of spawnChild.children) {
      if (arg.type !== 'kv') {
        return { error: `Unexpected nested block "${arg.key}" in RunScript of "${abilityName}" at line ${arg.line + 1}` }
      }
      if (arg.key === 'ScriptFile') scriptFile = arg.value
      else if (arg.key === 'Function') fn = arg.value
      else if (arg.key === 'hex') hex = arg.value
      else {
        return { error: `Unexpected RunScript key "${arg.key}" in "${abilityName}" at line ${arg.line + 1}` }
      }
    }
    if (!scriptFile || scriptFile.toLowerCase() !== EXPECTED_BUILDING_SCRIPT) {
      return { error: `Unexpected ScriptFile "${scriptFile}" in "${abilityName}" at line ${spawnChild.line + 1}` }
    }
    if (fn === 'buildbuilding') {
      if (hex !== null) {
        return { error: `Unexpected "hex" parameter on buildbuilding in "${abilityName}" at line ${spawnChild.line + 1}` }
      }
      hasBuildBuilding = true
    } else if (fn === 'RemoveX') {
      if (hex !== null) {
        return { error: `Unexpected "hex" parameter on RemoveX in "${abilityName}" at line ${spawnChild.line + 1}` }
      }
      hasRemoveX = true
    } else if (fn === 'hex_build') {
      if (!hex) {
        return { error: `Missing "hex" parameter on hex_build in "${abilityName}" at line ${spawnChild.line + 1}` }
      }
      hexValue = hex
    } else {
      return { error: `Unsupported OnSpawn Function "${fn}" in "${abilityName}" at line ${spawnChild.line + 1}` }
    }
  }

  let kind = null
  if (hexValue !== null && !hasBuildBuilding && !hasRemoveX) {
    kind = 'hex'
  } else if (hasBuildBuilding && hasRemoveX && hexValue === null) {
    kind = 'x'
  } else if (hasBuildBuilding && !hasRemoveX && hexValue === null) {
    kind = 'standard'
  } else {
    return { error: `Unsupported OnSpawn function combination in "${abilityName}" at line ${startLine + 1}` }
  }

  const indent = lines[startLine].match(/^(\s*)/)?.[1] ?? ''
  const innerIndent = `${indent}\t`
  const unitSuffix = unitNameComment ? unitNameComment : ''
  const replacementLines = [
    `${indent}"RunScript"`,
    `${indent}{`,
    `${innerIndent}"ScriptFile"\t\t"${BUILD_SWAP_SCRIPT}"`,
    `${innerIndent}"Function"\t\t\t"${BUILD_SWAP_FUNCTION}"`,
    `${innerIndent}"UnitName"\t\t\t"${unitName}"${unitSuffix}`,
  ]
  if (kind === 'x') {
    replacementLines.push(`${innerIndent}"RemoveX"\t\t\t"1"`)
  } else if (kind === 'hex') {
    replacementLines.push(`${innerIndent}"Mode"\t\t\t\t"hex"`)
    replacementLines.push(`${innerIndent}"hex"\t\t\t\t"${hexValue}"`)
  }
  replacementLines.push(`${indent}}`)

  return {
    plan: {
      ...block,
      kind,
      unitName,
      hexValue,
      replacementLines,
    },
  }
}

function sliceAbilityTexts(lines, eol, abilities) {
  const map = new Map()
  for (const ab of abilities) {
    const key = ab.name
    const text = lines.slice(ab.startLine, ab.endLine + 1).join(eol)
    // Preserve duplicates deterministically by occurrence index.
    const existing = map.get(key)
    if (existing) existing.push(text)
    else map.set(key, [text])
  }
  return map
}

function main() {
  const { apply, file, help } = parseArgs(process.argv.slice(2))
  if (help) {
    printUsage()
    process.exit(0)
  }

  const absPath = isAbsolute(file) ? file : resolve(REPO_ROOT, file)
  if (!existsSync(absPath)) {
    throw new Error(`Target KV file not found: ${absPath}`)
  }

  const rawText = readFileSync(absPath, 'utf8')
  const eol = rawText.includes('\r\n') ? '\r\n' : '\n'
  const lines = rawText.split(/\r?\n/)

  const beforeAbilities = extractAbilities(lines)
  const beforeTexts = sliceAbilityTexts(lines, eol, beforeAbilities)
  const dataDrivenBefore = beforeAbilities.filter((ab) => ab.baseClass === 'ability_datadriven').length
  const jnAbilitiesBefore = beforeAbilities.filter((ab) => ab.name.startsWith('jn_'))

  const { blocks, existingBuildSwapCount } = findReplaceUnitBlocks(lines)
  const plans = []
  const errors = []

  for (const block of blocks) {
    const result = validateAndPlanBlock(lines, block)
    if (result.error) errors.push(result.error)
    else plans.push(result.plan)
  }

  if (errors.length > 0) {
    console.error(`Validation failed with ${errors.length} error(s):`)
    for (const err of errors) console.error(`  - ${err}`)
    process.exit(1)
  }

  // Apply replacements from bottom to top so line indices remain stable.
  const nextLines = lines.slice()
  const sortedPlans = plans.slice().sort((a, b) => b.startLine - a.startLine)
  for (const plan of sortedPlans) {
    const deleteCount = plan.endLine - plan.startLine + 1
    nextLines.splice(plan.startLine, deleteCount, ...plan.replacementLines)
  }

  const nextText = nextLines.join(eol)

  // Post-transform safety assertions before printing/writing.
  const afterAbilities = extractAbilities(nextLines)
  const afterTexts = sliceAbilityTexts(nextLines, eol, afterAbilities)
  const { blocks: remainingReplaceUnits, existingBuildSwapCount: afterBuildSwapCount } =
    findReplaceUnitBlocks(nextLines)

  if (remainingReplaceUnits.length !== 0) {
    throw new Error(`Safety check failed: ${remainingReplaceUnits.length} ReplaceUnit block(s) remain`)
  }
  if (afterAbilities.length !== beforeAbilities.length) {
    throw new Error(`Safety check failed: ability count changed (${beforeAbilities.length} -> ${afterAbilities.length})`)
  }

  const modifiedAbilityNames = new Set(plans.map((p) => p.abilityName))
  let unchangedNonBuildCount = 0
  let unchangedJnCount = 0
  for (const [name, beforeList] of beforeTexts.entries()) {
    const afterList = afterTexts.get(name)
    if (!afterList || afterList.length !== beforeList.length) {
      throw new Error(`Safety check failed: occurrence count changed for ability "${name}"`)
    }
    const equal = beforeList.every((text, idx) => text === afterList[idx])
    if (name.startsWith('jn_')) {
      if (!equal) {
        throw new Error(`Safety check failed: combat ability "${name}" was modified`)
      }
      unchangedJnCount += beforeList.length
    }
    if (!modifiedAbilityNames.has(name)) {
      if (!equal) {
        throw new Error(`Safety check failed: non-target ability "${name}" was modified`)
      }
      unchangedNonBuildCount += beforeList.length
    }
  }

  if (afterBuildSwapCount !== existingBuildSwapCount + plans.length) {
    throw new Error(
      `Safety check failed: BuildSwap_Replace count mismatch (${existingBuildSwapCount} + ${plans.length} != ${afterBuildSwapCount})`,
    )
  }

  const standardCount = plans.filter((p) => p.kind === 'standard').length
  const xCount = plans.filter((p) => p.kind === 'x').length
  const hexCount = plans.filter((p) => p.kind === 'hex').length

  if (apply && plans.length > 0) {
    writeFileSync(absPath, nextText, 'utf8')
  }

  console.log(`migrate-build-replaceunit (${apply ? 'APPLY' : 'DRY-RUN'})`)
  console.log(`  Target file:               ${file}`)
  console.log(`  Line endings preserved:    ${eol === '\r\n' ? 'CRLF' : 'LF'}`)
  console.log(`  Total abilities parsed:    ${beforeAbilities.length}`)
  console.log(`  ability_datadriven count:  ${dataDrivenBefore}`)
  console.log(`  jn_* combat abilities:     ${jnAbilitiesBefore.length} (untouched: ${unchangedJnCount})`)
  console.log(`  ReplaceUnit blocks found:  ${blocks.length}`)
  console.log(`  Planned/applied swaps:     ${plans.length}`)
  console.log(`    - standard (build):      ${standardCount}`)
  console.log(`    - X build (+RemoveX):    ${xCount}`)
  console.log(`    - hex build (hex_Q3):    ${hexCount}`)
  console.log(`  Existing BuildSwap calls:  ${existingBuildSwapCount}`)
  console.log(`  Final BuildSwap calls:     ${afterBuildSwapCount}`)
  console.log(`  Remaining ReplaceUnit:     ${remainingReplaceUnits.length}`)
  console.log(`  Non-target unchanged:      ${unchangedNonBuildCount}/${beforeAbilities.length - modifiedAbilityNames.size}`)
  console.log(`  Brace balance check:       PASS (depth 0)`)
  console.log(`  Result:                    ${apply ? (plans.length > 0 ? 'WROTE FILE' : 'NO CHANGES NEEDED') : 'DRY-RUN ONLY (no file modified)'}`)
}

main()
