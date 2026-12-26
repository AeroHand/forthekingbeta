-- 从仓库根目录运行 lua scripts/tests/kv-bindings.lua。用真实模块缓存模拟第二次 RunScript。
local root = "game/dota_addons/wangzhetest/scripts/"
local vs, npc = root .. "vscripts/", root .. "npc/"
package.path = vs .. "?.lua;" .. package.path
local function read(path)
    local file = assert(io.open(path, "rb"))
    local data = file:read("*a")
    file:close()
    return data
end

local function newScope(path)
    local scope = setmetatable({building_tech = {}, Vector = function(...) return {...} end}, {__index = _G})
    scope._G = scope
    assert(loadfile(vs .. path, "t", scope))()
    return scope
end

local scopes, calls, paths = {}, 0, 0
local function check(path, name)
    if not scopes[path] then
        newScope(path)
        scopes[path] = newScope(path)
        paths = paths + 1
    end
    assert(type(rawget(scopes[path], name)) == "function", path .. " missing callback " .. name)
end

-- 完整 KV 语法由 verify-kv-split.mjs 校验。在此额外执行每个入口以发现右侧指向 nil 的绑定。
local function kv(name)
    return (read(npc .. name):gsub("//[^\n]*", ""))
end
local function visit(name)
    local text = kv(name)
    for path in text:gmatch('#base%s+"([^"]+)"') do visit(path) end
    for body in text:gmatch('"RunScript"%s*(%b{})') do
        local path = assert(body:match('"ScriptFile"%s+"scripts/vscripts/([^"]+)"'), name)
        check(path, assert(body:match('"Function"%s+"([%w_]+)"'), name))
        calls = calls + 1
    end
end
for _, file in ipairs({"npc_abilities_custom.txt", "npc_items_custom.txt", "npc_abilities_override.txt"}) do visit(file) end
assert(calls > 0 and paths > 0)

-- 旧 KV 和在途事件仍可能调用不再出现在当前 KV 里的函数。
local legacy = 0
for _, path in ipairs({"abilities.lua", "building.lua"}) do
    local startCount = legacy
    local pipe = assert(io.popen("git show eb742a4:" .. vs .. path))
    for line in pipe:lines() do
        local name = line:match("^([%w_]+)%s*=%s*[%w_]+%.[%w_]+%s*$")
        if name then
            check(path, name)
            legacy = legacy + 1
        end
    end
    assert(pipe:close() and legacy > startCount, "需要兼容改造前的本地提交 eb742a4")
end
assert(type(scopes["building.lua"].building_tech.ApplyTechSkills) == "function")
print(("PASS RunScript: %d actions, %d scopes, %d legacy bindings"):format(calls, paths, legacy))

local allowed = require("config/commander_abilities")
local heroes, count, slots = kv("npc_heroes_custom.txt"), 0, 0
for hero in kv("herolist.txt"):gmatch('"(npc_dota_hero_[%w_]+)"%s+"%-1"') do
    local block = assert(heroes:match('"' .. hero .. '"%s*(%b{})'), hero)
    local active = 0
    for skill in block:gmatch('"Ability%d+"%s+"([^"]+)"') do
        assert(allowed[skill], hero .. " would lose " .. skill .. " on spawn")
        active = active + 1
    end
    assert(active > 0, hero)
    count, slots = count + 1, slots + active
end
assert(count > 0 and not allowed.legion_commander_duel)
print(("PASS commander spawn allowlist: %d heroes, %d starting skills"):format(count, slots))
