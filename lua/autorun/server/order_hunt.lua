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

-- 主循环（实际使用定时器更佳）
hook.Add("Tick", "NPC_KillMove_Replace", function()
    for _, ply in ipairs(player.GetAll()) do
        if not ply:Alive() then continue end

        local npcs = ents.FindInSphere(ply:GetPos(), 1000)
        for _, npc in ipairs(npcs) do
            if not npc:IsNPC() and not npc:IsNextBot() then continue end

            -- local meleeWeapon = npc:Give("arc9_eft_melee_taran")
            -- npc:SelectWeapon(meleeWeapon)
            -- npc:CapabilitiesRemove(CAP_INNATE_RANGE_ATTACK1 + CAP_INNATE_RANGE_ATTACK2 + CAP_WEAPON_RANGE_ATTACK1 +
            -- CAP_WEAPON_RANGE_ATTACK2)


            npc:SetSaveValue("m_vecLastPosition", ply:GetPos() - ply:GetForward() * 80)
            -- npc:SetSchedule(SCHED_FORCED_GO)
            npc:SetSchedule(SCHED_FORCED_GO_RUN)
            -- npc:SetCondition(COND.TOO_FAR_TO_ATTACK)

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
