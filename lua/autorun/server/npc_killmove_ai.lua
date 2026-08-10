local stalkers = {}
local STALKER_THRESHOLD = 800
local STALKER_THRESHOLD_SQR = STALKER_THRESHOLD * STALKER_THRESHOLD
local KM_THRESHOLD_SQR = 100 * 100
local MY_FUCKING_UNIQUE_PASSWORD = "123"

local entityMeta = FindMetaTable("Entity")
if entityMeta then
    local origSetMoveType = entityMeta.SetMoveType
    local npcMeta         = FindMetaTable("NPC")

    if origSetMoveType and npcMeta then
        npcMeta.SetMoveType = function(self, moveType)
            if moveType == MOVETYPE_WALK then
                moveType = MOVETYPE_STEP
            end
            return origSetMoveType(self, moveType)
        end
    end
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

hook.Add("EntityRemoved", "NPC_ReplaceCleanup", function(ent)
    stalkers[ent] = nil
end)

local function isInViewCone(ply, target)
    if not IsValid(ply) then
        return false
    end

    -- 1. 获取目标位置：如果传入的是实体，则使用实体的位置；否则假定传入的是Vector
    local targetPos
    if IsValid(target) then
        targetPos = target:WorldSpaceCenter()
    elseif type(target) == "Vector" then
        targetPos = target
    else
        return false
    end

    -- 2. 获取玩家的眼睛位置和朝向
    local eyePos = ply:EyePos()
    local aimVector = ply:GetAimVector() -- 获取玩家瞄准方向的单位向量[reference:1]
    local fov = ply:GetFOV()             -- 获取玩家的视野角度（FOV）[reference:2]

    -- 3. 计算从玩家眼睛到目标的方向向量
    local toTarget = (targetPos - eyePos):GetNormalized()

    -- 4. 计算瞄准方向与到目标方向的夹角（以度为单位）
    local angle = math.deg(math.acos(aimVector:Dot(toTarget)))

    -- 5. 判断该夹角是否小于等于视野角度的一半
    -- 注意：FOV通常指整个视野的角度范围（如90度），因此视野锥的半角为 FOV/2
    return angle <= fov * 0.7
end

local function clearNPC(npc)
    npc.bsmod_vision_lost_start = nil
    npc:Release()
    if npc:GetCurrentSchedule() == SCHED_FORCED_GO_RUN then
        -- npc:ClearSchedule()
        npc:SetSchedule(SCHED_FAIL)
    end
end

hook.Add("Tick", "NPC_KillMove_Replace", function()
    for _, ply in ipairs(player.GetAll()) do
        if not ply:Alive() then continue end

        local npcs = ents.FindInSphere(ply:GetPos(), STALKER_THRESHOLD)
        for _, npc in ipairs(npcs) do
            if not npc:IsNPC() then continue end

            if not npc._stubs_injected then
                injectPlayerStubs(npc)
                npc._stubs_injected = true
            end

            if isInViewCone(ply, npc) then continue end
            if not npc:Visible(ply) then continue end

            if not stalkers[npc] then
                stalkers[npc] = ply
                npc:Control()
            end
        end
    end

    local activeStalkers = {}
    local kmCandidates   = {}

    for npc, ply in pairs(stalkers) do
        if not IsValid(npc) then
            continue
        end
        if not IsValid(ply) then
            clearNPC(npc)
            continue
        end

        local distSqr = npc:GetPos():DistToSqr(ply:GetPos())

        if not ply:Alive() or distSqr > STALKER_THRESHOLD_SQR then
            clearNPC(npc)
            continue
        end

        local condition_ok = (not isInViewCone(ply, npc)) and npc:Visible(ply)
        if not condition_ok then
            if not npc.bsmod_vision_lost_start then
                npc.bsmod_vision_lost_start = CurTime() -- 开始计时
            end

            if CurTime() - npc.bsmod_vision_lost_start > 0.3 then -- 超时，真的放弃
                clearNPC(npc)
                continue
            end
        else
            npc.bsmod_vision_lost_start = nil -- 条件恢复，清零计时
        end

        npc:SetLastPosition(ply:GetPos() - ply:GetForward() * 50)
        npc:SetSchedule(SCHED_FORCED_GO_RUN, MY_FUCKING_UNIQUE_PASSWORD)

        -- local mul = 1.25
        -- local lastMoveTime = npc:GetInternalVariable("m_flTimeLastMovement") or 1
        -- npc:SetSaveValue("m_flTimeLastMovement", lastMoveTime * mul)

        if distSqr < KM_THRESHOLD_SQR and not npc.inKillMove then
            table.insert(kmCandidates, npc)
        end
        activeStalkers[npc] = ply
    end

    for _, npc in ipairs(kmCandidates) do
        local ok = KMCheck(npc)
        if ok then
            clearNPC(npc)
            activeStalkers[npc] = nil
        end
    end

    stalkers = activeStalkers
end)
