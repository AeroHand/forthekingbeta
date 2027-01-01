-- 模拟 DataDriven 最后一击未收到 entity_killed、正常事件和重复通知。
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
local function noop() end
local function scenario(side, life, dispatch)
    local loser, winner = side == "left" and 2 or 3, side == "left" and 3 or 2
    local ends, windows, messages, cameras = 0, 0, 0, 0
    local queue = {}
    local king = {hp = 1, lives = life}
    local env = setmetatable({
        DOTA_TEAM_GOODGUYS = 2, DOTA_TEAM_BADGUYS = 3, DOTA_GAMERULES_STATE_POST_GAME = 11,
        GameRules = {LeftLife = life, RightLife = life, State_Get = function() return 10 end},
        PlayerCalc = {GetPlayerIDByPosition = function() return 0 end},
        PlayerResource = {SetCameraTarget = function(_, id, k)
            assert(id == 0 and k == king and not k.removed)
            cameras = cameras + 1
        end},
        AllPlayers = {1}, CustomUI = {DynamicHud_Create = function(_, id, name)
            assert(id == -1 and name == "end_screen")
            windows = windows + 1
        end},
        IsValidEntity = function(obj) return obj and not obj.removed end,
        EntIndexToHScript = function(id) if id == 47 and not king.removed then return king end end,
        DoUniqueString = function(key) return key end,
        EmitGlobalSound = noop, Vector = noop, ParticleManager = {
            CreateParticle = function() return 18 end, DestroyParticle = noop,
            ReleaseParticleIndex = noop, SetParticleControl = noop,
        },
        CustomGameEventManager = {},
        require = function() return {} end,
    }, {__index = _G})
    env._G = env
    env["king_" .. side] = king
    local mode = assert(loadfile(root .. "mode/entities.lua", "t", env))()
    assert(env.IsNoDeathAnimation(nil) == false)
    assert(env.IsNoDeathAnimation(false) == false)
    assert(env.IsNoDeathAnimation({ GetUnitName = function() return "npc_unit_G4_00_BZ" end }) == true)
    assert(env.IsNoDeathAnimation({ GetUnitName = function() return "npc_king_left_LC" end }) == false)
    assert(loadfile(root .. "mode/settlement.lua", "t", env))()
    assert(loadfile(root .. "systems/king_revival.lua", "t", env))()
    env.GameRules.btf = mode
    env.ComputeAndSendPlayerStates = function() messages = messages + 1 end
    function env.GameRules:SetGameWinner(team)
        assert(team == winner)
        ends = ends + 1
    end
    function env.GameRules:GetGameModeEntity() return self end
    function env.GameRules:SetContextThink(_, cb) table.insert(queue, cb) end
    function king:entindex() return 47 end
    function king:GetTeamNumber() return loser end
    function king:GetUnitName() return "npc_king_" .. side .. "_LC" end
    function king:GetHealth() return self.hp end
    function king:SetHealth(hp) self.hp = hp end
    function king:IsAlive() return self.hp > 0 end
    function king:GetModifierStackCount() return self.lives end
    function king:SetModifierStackCount(_, _, value) self.lives = value end
    function king:RemoveModifierByName(name) assert(name == "modifier_never_dead") end
    king.GetOrigin, king.SetContextThink = noop, noop
    local function event() mode:OnEntityKilled({entindex_killed = 47}) end
    function king:ForceKill(reincarnate)
        assert(not reincarnate and self.lives == 0)
        if dispatch == "survived" then return end
        self.hp = 0
        if dispatch == "inline" then event() end
        if dispatch == "removed" then self.removed = true end
    end
    local keys = {caster = king, ability = {}}
    env.Ability_holylight_Created(keys)
    for i = 1, life do
        king.hp = 1
        env.Ability_holylight(keys)
        assert(king.hp == 10001 and king.lives == life - i)
        assert(ends == 0 and (side == "left" and env.GameRules.LeftLife or env.GameRules.RightLife) == life - i)
    end
    king.hp = 1
    env.Ability_holylight(keys)
    for _, run in ipairs(queue) do run() end
    if dispatch == "survived" then assert(ends == 0) return end
    assert(ends == 1 and windows == 1 and messages == 1, side .. " " .. dispatch .. " did not settle once")
    assert(cameras == (king.removed and 0 or 1))
    event()
    assert(ends == 1 and windows == 1 and messages == 1, "late notification settled twice")
    assert((side == "left" and env.GameRules.LeftLife or env.GameRules.RightLife) == 0)
end

for _, side in ipairs({"left", "right"}) do
    for life = 1, 3 do
        for _, dispatch in ipairs({"missing", "inline", "removed", "survived"}) do
            scenario(side, life, dispatch)
        end
    end
end
print("PASS 24 king finals: spare lives, missing/inline/late death, removed entity, failed kill, one settlement")
