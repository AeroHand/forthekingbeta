local protection = "modifier_never_dead"

function Ability_holylight_Created(keys)
    local left = keys.caster:GetTeamNumber() == DOTA_TEAM_GOODGUYS
    keys.caster:SetModifierStackCount(protection, keys.ability, left and GameRules.LeftLife or GameRules.RightLife)
end

local function playRevival(king, left)
    if left then
        EmitGlobalSound("chen_chen_ability_handgod_01")
        EmitGlobalSound("Hero_Chen.HandOfGodHealHero")
        local effect = ParticleManager:CreateParticle("particles/units/heroes/hero_chen/chen_holy_persuasion.vpcf",
            PATTACH_CUSTOMORIGIN_FOLLOW, king)
        local origin = king:GetOrigin()
        ParticleManager:SetParticleControl(effect, 0, origin)
        ParticleManager:SetParticleControl(effect, 1, origin)
        ParticleManager:SetParticleControl(effect, 2, Vector(0.2, 0, 0))
        ParticleManager:ReleaseParticleIndex(effect)
    else
        EmitGlobalSound("abaddon_abad_deathcoil_10")
        EmitGlobalSound("Hero_Abaddon.BorrowedTime")
        local effect = ParticleManager:CreateParticle("particles/units/heroes/hero_abaddon/abaddon_borrowed_time.vpcf",
            PATTACH_CUSTOMORIGIN_FOLLOW, king)
        GameRules:GetGameModeEntity():SetContextThink(DoUniqueString("Ability_holylight"), function()
            ParticleManager:DestroyParticle(effect, false)
            ParticleManager:ReleaseParticleIndex(effect)
        end, 1)
    end
end

local function finishKing(king, index)
    king:RemoveModifierByName(protection)
    king:ForceKill(false)
    -- DataDriven 的 OnTakeDamage 内 ForceKill 有时不会发布 entity_killed。
    -- 下一帧确认死亡。定时器属于 GameMode，国王实体被回收也能执行。
    GameRules:GetGameModeEntity():SetContextThink("confirm_king_" .. index, function()
        if not IsValidEntity(king) or not king:IsAlive() then
            GameRules.btf:OnKingKilled(king)
        end
    end, 0)
end

function Ability_holylight(keys)
    local king = keys.caster
    local life = king:GetModifierStackCount(protection, keys.ability)
    if king:GetHealth() >= life + 2 then return end
    local left = king:GetTeamNumber() == DOTA_TEAM_GOODGUYS
    local index = king:entindex()
    if life > 0 then
        life = life - 1
        king:SetHealth(king:GetHealth() + 10000)
        playRevival(king, left)
        king:SetModifierStackCount(protection, keys.ability, life)
    else
        life = 0
        finishKing(king, index)
    end
    if left then GameRules.LeftLife = life else GameRules.RightLife = life end
    CustomGameEventManager:Send_ServerToAllClients("SetBossLifeCount", {boss = index, lifecount = life})
end
