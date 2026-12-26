--建立带有默认值的表
function table_new(n)
    local mt = {}
    function mt.__index()
        return n
    end
    function mt.__call(t, nt)
        mt.__call = nil
        --print(nt)
        return setmetatable(nt, mt)
    end
    return setmetatable({}, mt)
end
--[[
攻防相克表
攻击类型   混乱 L 普通攻击 B 魔法攻击 M 穿刺攻击 P  攻城攻击 S 英雄 H
护甲类型   重甲 Z  中甲 S   轻甲 W  坚甲城甲 C   无甲 B   英雄 H

技能名字AL 混乱  AB普通  AM魔法 AP穿刺 AS攻城 AH英雄
		DZ 重甲  DS中甲  DW轻甲 DC城甲 DB无甲 DH英雄

]]
local defaults = require("config/armor_multipliers")

function runTable()
    local matrix = table_new(1) {}
    for pair, multiplier in pairs(defaults) do
        matrix[pair] = multiplier
    end
    rawset(_G, "AandD_table", matrix)
end
