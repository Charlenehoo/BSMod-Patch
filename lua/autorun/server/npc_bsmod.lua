-- 增强版 injectPlayerStubs：不再需要调用源感知，直接全覆盖
local function injectPlayerStubs(npc)
    npc.inKillMove            = false
    npc.prevTargetBSMod       = nil
    npc.prevWeaponBSMod       = nil
    npc.prevGodModeBSMod      = nil
    npc.prevMaterialBSMod     = nil
    npc.bsmod_km_original_pos = nil
    npc.bsmod_was_crouching   = nil
    npc.bsmod_wep_hidden      = nil

    -- Player 专有方法（NPC 没有的提供空实现）
    npc.Crouching             = function(self) return self:IsCrouching() end
    npc.ConCommand            = function() end
    npc.Lock                  = function() end
    npc.UnLock                = function() end
    npc.HasGodMode            = function() return false end
    npc.GodEnable             = function() end
    npc.SetEyeAngles          = function() end
    npc.SetFOV                = function(self, fov) self:SetFOV(fov) end
    npc.DrawWorldModel        = function() end
    npc.GetViewModel          = function() return nil end
    npc.SetViewEntity         = function() end
    npc.StripWeapons          = function() end

    -- 核心修复：SetMoveType 覆盖（恢复时自动播放 idle）
    local origSetMoveType     = npc.SetMoveType
    npc.SetMoveType           = function(self, movetype)
        origSetMoveType(self, movetype)
        if movetype == MOVETYPE_WALK then
            local seq = self:LookupSequence("idle")
            if not seq or seq < 0 then
                seq = self:SelectWeightedSequence(ACT_IDLE)
            end
            if seq and seq >= 0 then
                self:ResetSequence(seq)
                self:ResetSequenceInfo()
                self:SetCycle(0)
            end
            if self.IsNPC and self:IsNPC() then
                self:SetNPCState(NPC_STATE_IDLE)
            end
        end
    end

    npc.PrintMessage          = function(_, message)
        print(message)
    end

    -- 借用 Player 元表扩展
    local plymeta             = FindMetaTable("Player")
    if plymeta then
        npc.HideWeaponForKillMove   = plymeta.HideWeaponForKillMove
        npc.ShowWeaponAfterKillMove = plymeta.ShowWeaponAfterKillMove
        npc.DoKMEffects             = plymeta.DoKMEffects
        npc.KillMove                = plymeta.KillMove
        npc.PlayKillMoveAnimations  = plymeta.PlayKillMoveAnimations
    end
end

-- 记录等待替换的原始 NPC
local pendingReplace = {}

-- 克隆 NPC（复制关键状态）
local function CloneNPCFrom(original)
    local clone = ents.Create(original:GetClass())
    if not IsValid(clone) then return nil end

    clone:SetPos(original:GetPos() + Vector(0, 0, 50))
    clone:SetAngles(original:GetAngles())
    clone:SetModel(original:GetModel())
    -- clone:SetSkin(original:GetSkin())
    -- clone:SetColor(original:GetColor())
    -- clone:SetMaterial(original:GetMaterial())
    -- clone:SetRenderMode(original:GetRenderMode())
    clone:SetHealth(original:Health())
    clone:SetMaxHealth(original:GetMaxHealth())

    for _, bg in ipairs(original:GetBodyGroups()) do
        clone:SetBodygroup(bg.id, original:GetBodygroup(bg.id))
    end

    clone:Spawn()
    clone:Activate()

    -- 复制武器
    if IsValid(original:GetActiveWeapon()) then
        clone:Give(original:GetActiveWeapon():GetClass())
    end

    return clone
end

-- 核心：killmove 结束后用克隆体替换原始 NPC
-- 使用定时器延迟替换，避免干扰 BSMod 清理
hook.Add("BSMod_KillMoveEnded", "NPC_ReplaceAfterKillmove", function(actor, target, posType)
    if IsValid(actor) and (actor:IsNPC() or actor:IsNextBot()) and actor:Health() > 0 then
        if pendingReplace[actor] then
            local orig = actor
            pendingReplace[actor] = nil -- 清除标记，防止重复

            timer.Simple(6, function()
                if not IsValid(orig) then return end

                local clone = CloneNPCFrom(orig)
                if IsValid(clone) then
                    orig:Remove()
                    -- 克隆体现在替代了原始 NPC，干净且无污染
                end
            end)
        end
    end
end)

-- 清理：原始 NPC 被意外删除时取消替换
hook.Add("EntityRemoved", "NPC_ReplaceCleanup", function(ent)
    pendingReplace[ent] = nil
end)

-- 主循环（实际使用定时器更佳）
hook.Add("Tick", "NPC_KillMove_Replace", function()
    for _, ply in ipairs(player.GetAll()) do
        if not ply:Alive() then continue end

        local npcs = ents.FindInSphere(ply:GetPos(), 100)
        for _, npc in ipairs(npcs) do
            if not npc:IsNPC() and not npc:IsNextBot() then continue end
            if npc.inKillMove or pendingReplace[npc] then continue end

            if not npc.bsmod_injected then
                injectPlayerStubs(npc)
                npc.bsmod_injected = true
            end

            local ok = KMCheck(npc)
            if ok then
                pendingReplace[npc] = true
            end
        end
    end
end)
