TOOL.Category = "Test"
TOOL.Name = "Test NPC BSMod"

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

function TOOL:LeftClick(tr)
    local clickEnt = tr.Entity
    if not IsValid(clickEnt) or not clickEnt:IsNPC() then
        return false
    end

    injectPlayerStubs(clickEnt)
    KMCheck(clickEnt)

    return true
end

