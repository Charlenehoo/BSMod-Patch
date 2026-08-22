local STALKER_THRESHOLD = 800
local STALKER_THRESHOLD_SQR = STALKER_THRESHOLD * STALKER_THRESHOLD
local KM_THRESHOLD_SQR = 100 * 100
local COOLDOWN_DURATION = 3
local STALKING_FAILURE_TOLERANCE = 0.3

local MY_FUCKING_UNIQUE_PASSWORD = "MY_FUCKING_UNIQUE_PASSWORD"

local entityMeta = FindMetaTable("Entity")
if not entityMeta then return end

local origSetMoveType = entityMeta.SetMoveType
if not origSetMoveType then return end

local npcMeta = FindMetaTable("NPC")
if not npcMeta then return end

npcMeta.SetMoveType = function(self, moveType)
    if moveType == MOVETYPE_WALK then
        moveType = MOVETYPE_STEP
    end
    return origSetMoveType(self, moveType)
end

local function injectPlayerStubs(npc)
    -- BSMod 字段
    npc.inKillMove            = false
    npc.prevTargetBSMod       = nil
    npc.prevWeaponBSMod       = nil
    npc.prevGodModeBSMod      = nil
    npc.prevMaterialBSMod     = nil
    npc.bsmod_km_original_pos = nil
    npc.bsmod_was_crouching   = nil
    npc.bsmod_wep_hidden      = nil

    -- BSMod 方法
    local plymeta             = FindMetaTable("Player")
    if plymeta then
        npc.HideWeaponForKillMove   = plymeta.HideWeaponForKillMove
        npc.ShowWeaponAfterKillMove = plymeta.ShowWeaponAfterKillMove
        npc.DoKMEffects             = plymeta.DoKMEffects
        npc.KillMove                = plymeta.KillMove
        npc.PlayKillMoveAnimations  = plymeta.PlayKillMoveAnimations
    end

    -- 假玩家方法
    local origSetSchedule = npc.SetSchedule
    npc.SetSchedule       = function(self, schedule, password)
        if self._is_locked then
            return
        end
        if self._is_controlled then
            if password ~= MY_FUCKING_UNIQUE_PASSWORD then
                return
            end
        end

        origSetSchedule(self, schedule)
    end

    npc.Lock              = function(self)
        origSetSchedule(self, SCHED_NPC_FREEZE)
        self._is_locked = true
    end

    npc.UnLock            = function(self)
        self._is_locked = nil
        self:SetCondition(COND.NPC_UNFREEZE)
    end

    npc.Control           = function(self)
        self._is_controlled = true
    end

    npc.Release           = function(self)
        self._is_controlled = nil
    end

    npc.Crouching         = function(self)
        return self:IsCrouching()
    end

    npc.PrintMessage      = function(_, message)
        print(message)
    end

    npc.ConCommand        = function() end
    npc.HasGodMode        = function() return false end
    npc.GodEnable         = function() end
    npc.SetEyeAngles      = function() end
    npc.DrawWorldModel    = function() end
    npc.GetViewModel      = function() return nil end
    npc.SetViewEntity     = function() end
    npc.StripWeapons      = function() end
end

local stalkers = {} -- [npc] = ply

hook.Add("EntityRemoved", "NPC_ReplaceCleanup", function(ent)
    stalkers[ent] = nil
end)

-- local function isInViewCone(ply, target)
--     if not IsValid(ply) then
--         return false
--     end

--     local targetPos
--     if IsValid(target) then
--         targetPos = target:WorldSpaceCenter()
--     elseif type(target) == "Vector" then
--         targetPos = target
--     else
--         return false
--     end

--     local eyePos = ply:EyePos()
--     local aimVector = ply:GetAimVector()
--     local fov = ply:GetFOV()

--     local toTarget = (targetPos - eyePos):GetNormalized()
--     local angle = math.deg(math.acos(aimVector:Dot(toTarget)))

--     return angle <= fov * 0.7
-- end

local function shouldStalk(npc, ply, distSqr)
    if not ply:Alive() then return false end
    if not npc:Visible(ply) then return false end

    if not npc:HasCondition(COND.BEHIND_ENEMY) then
        return false
    end
    if npc:HasCondition(COND.ENEMY_FACING_ME) then
        return false
    end

    if distSqr then
        if distSqr > STALKER_THRESHOLD_SQR then return false end
    end

    return true
end

local function clearNPC(npc)
    if not IsValid(npc) then return end

    npc:Release()
    if npc:GetCurrentSchedule() == SCHED_FORCED_GO_RUN then
        npc:SetSchedule(SCHED_FAIL)
    end

    npc._stalking_fail_start = nil
    npc._km_fail_count = nil
    npc._cooldown = CurTime() + COOLDOWN_DURATION
end

-- ======================
-- 阶段1：扫描新目标
-- ======================
local function ScanForStalkers()
    for _, ply in ipairs(player.GetAll()) do
        if not IsValid(ply) or not ply:Alive() then continue end
        local npcs = ents.FindInSphere(ply:GetPos(), STALKER_THRESHOLD)
        for _, npc in ipairs(npcs) do
            if not IsValid(npc) or not npc:IsNPC() then continue end

            if stalkers[npc] then continue end

            if npc._cooldown then
                if CurTime() < npc._cooldown then
                    continue            -- 还在冷却
                else
                    npc._cooldown = nil -- 冷却过期
                end
            end

            if not shouldStalk(npc, ply, nil) then continue end

            if not npc._stubs_injected then
                npc._stubs_injected = true
                injectPlayerStubs(npc)
            end

            npc:Control()

            stalkers[npc] = ply
        end
    end
end

-- ======================
-- 阶段2：维护现有跟踪者
-- ======================
local function MaintainStalkers()
    local activeStalkers = {}
    local kmCandidates   = {} -- [npc] = ply

    for npc, ply in pairs(stalkers) do
        if not IsValid(npc) or not IsValid(ply) then
            clearNPC(npc)
            continue
        end

        local distSqr = npc:GetPos():DistToSqr(ply:GetPos())

        local ok = shouldStalk(npc, ply, distSqr)
        if not ok then
            if not npc._stalking_fail_start then
                npc._stalking_fail_start = CurTime()
            end

            if CurTime() - npc._stalking_fail_start > STALKING_FAILURE_TOLERANCE then
                clearNPC(npc)
                continue
            end
        else
            npc._stalking_fail_start = nil
        end

        npc:SetLastPosition(ply:GetPos() - ply:GetForward() * 50)
        npc:SetSchedule(SCHED_FORCED_GO_RUN, MY_FUCKING_UNIQUE_PASSWORD)

        if distSqr < KM_THRESHOLD_SQR and not npc.inKillMove then
            kmCandidates[npc] = ply
        end
        activeStalkers[npc] = ply
    end

    return activeStalkers, kmCandidates
end

-- ======================
-- 阶段3：处理处决候选
-- ======================
local function FinalizeStalkers(activeStalkers, kmCandidates)
    for npc, ply in pairs(kmCandidates) do
        local ok = KMCheck(npc)
        if ok then
            clearNPC(npc)
            activeStalkers[npc] = nil
        else
            npc._km_fail_count = (npc._km_fail_count or 0) + 1
            if npc._km_fail_count >= 20 then
                clearNPC(npc)
                activeStalkers[npc] = nil
            end
        end
    end

    stalkers = activeStalkers
end

-- ======================
-- 主循环
-- ======================
hook.Add("Tick", "NPC_KillMove_Replace", function()
    ScanForStalkers()
    local activeStalkers, kmCandidates = MaintainStalkers()
    FinalizeStalkers(activeStalkers, kmCandidates)
end)
