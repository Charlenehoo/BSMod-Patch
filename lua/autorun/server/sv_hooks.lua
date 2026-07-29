local function injectPlayerStubs(npc)
    -- 基础状态属性
    npc.inKillMove = false
    npc.prevTargetBSMod = nil
    npc.prevWeaponBSMod = nil
    npc.prevGodModeBSMod = nil
    npc.prevMaterialBSMod = nil
    npc.bsmod_km_original_pos = nil
    npc.bsmod_was_crouching = nil
    npc.bsmod_wep_hidden = nil

    -- ========================
    -- Player 独有方法 stub
    -- ========================
    npc.GetAimVector = function(self)
        return self:GetForward()
    end
    npc.Crouching = function(self)
        return false
    end
    npc.ConCommand = function(self, cmd)
    end
    npc.Lock = function(self)
    end
    npc.UnLock = function(self)
    end
    npc.HasGodMode = function(self)
        return false
    end
    npc.GodEnable = function(self, enabled)
    end
    npc.SetEyeAngles = function(self, ang)
    end
    npc.SetFOV = function(self, fov, time)
        -- https://wiki.facepunch.com/gmod/NPC:SetFOV
        -- https://wiki.facepunch.com/gmod/Player:SetFOV
    end
    npc.DrawWorldModel = function(self, b)
    end
    npc.GetActiveWeapon = function(self)
        return nil
    end
    npc.GetViewModel = function(self)
        return nil
    end
    npc.SetViewEntity = function(self, ent)
    end
    npc.RemoveAllDecals = function(self)
    end
    npc.StripWeapons = function(self)
    end

    -- ================================
    -- 借用 Player 元表的扩展方法
    -- ================================
    local plymeta = FindMetaTable("Player")
    if plymeta then
        npc.HideWeaponForKillMove = plymeta.HideWeaponForKillMove
        npc.ShowWeaponAfterKillMove = plymeta.ShowWeaponAfterKillMove
        npc.DoKMEffects = plymeta.DoKMEffects
        npc.KillMove = plymeta.KillMove
        npc.PlayKillMoveAnimations = plymeta.PlayKillMoveAnimations
    end
end

hook.Add("Think", "NPC_KillMove_EveryFrame", function()
    for _, ply in ipairs(player.GetAll()) do
        if not ply:Alive() then continue end

        local npcs = ents.FindInSphere(ply:GetPos(), 100)
        for _, npc in ipairs(npcs) do
            if not npc:IsNPC() and not npc:IsNextBot() then continue end
            if npc.inKillMove then continue end
            if npc.bsmod_injected then
                -- 已注入，直接调用
                KMCheck(npc)
            else
                injectPlayerStubs(npc)
                npc.bsmod_injected = true
                KMCheck(npc)
            end
        end
    end
end)