-- 引擎按约定路径直接加载这两个文件。两份补充配置均不引入玩法或语音规则。
local function overlay(name)
    local file = assert(io.open("game/dota_addons/wangzhetest/scripts/" .. name, "r"))
    local text = file:read("*a")
    file:close()
    return (text:gsub("//[^\n]*", ""))
end

assert(overlay("npc/npc_neutral_items_custom.txt"):match('^%s*"neutral_items"%s*{%s*}%s*$'),
    "expected an empty neutral_items overlay")
assert(overlay("talker/response_rules_custom.txt"):match("^%s*$"),
    "expected no custom speech rules")
print("PASS Engine overlays: no additional neutral tiers or speech rules")
