local pendingReplace = {}
local stalkers = {}
local STALKER_THRESHOLD = 700
local STALKER_THRESHOLD_SQR = STALKER_THRESHOLD * STALKER_THRESHOLD
local KM_THRESHOLD_SQR = 100 * 100
local MY_FUCKING_UNIQUE_PASSWORD = "DJFLIDSAJFILASDGFJHOIASDHGOIDS"

local function injectPlayerStubs(npc)
    npc.inKillMove            = false
    npc.prevTargetBSMod       = nil
    npc.prevWeaponBSMod       = nil
    npc.prevGodModeBSMod      = nil
    npc.prevMaterialBSMod     = nil
    npc.bsmod_km_original_pos = nil
    npc.bsmod_was_crouching   = nil
    npc.bsmod_wep_hidden      = nil

    local origSetFOV          = npc.SetFOV
    npc.SetFOV                = function(self, fov)
        origSetFOV(self, fov)
    end

    -- 核心修复：SetMoveType 覆盖（恢复时自动播放 idle）
    -- local origSetMoveType     = npc.SetMoveType
    -- npc.SetMoveType           = function(self, movetype)
    --     origSetMoveType(self, movetype)
    --     if movetype == MOVETYPE_WALK then
    --         local seq = self:LookupSequence("idle")
    --         if not seq or seq < 0 then
    --             seq = self:SelectWeightedSequence(ACT_IDLE)
    --         end
    --         if seq and seq >= 0 then
    --             self:ResetSequence(seq)
    --             self:ResetSequenceInfo()
    --             self:SetCycle(0)
    --         end
    --         if self.IsNPC and self:IsNPC() then
    --             self:SetNPCState(NPC_STATE_IDLE)
    --         end
    --     end
    -- end

    local origSetSchedule     = npc.SetSchedule
    npc.SetSchedule           = function(self, schedule, password)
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
    npc.Lock                  = function(self)
        origSetSchedule(self, SCHED_NPC_FREEZE)
        self._is_locked = true
    end
    npc.UnLock                = function(self)
        self._is_locked = nil
        self:SetCondition(COND.NPC_UNFREEZE)
    end
    npc.Control               = function(self)
        self._is_controlled = true
    end
    npc.Release               = function(self)
        self._is_controlled = nil
    end

    npc.PrintMessage          = function(_, message)
        print(message)
    end

    -- Player 专有方法（NPC 没有的提供空实现）
    npc.Crouching             = function(self) return self:IsCrouching() end
    npc.ConCommand            = function() end

    npc.HasGodMode            = function() return false end
    npc.GodEnable             = function() end
    npc.SetEyeAngles          = function() end
    npc.DrawWorldModel        = function() end
    npc.GetViewModel          = function() return nil end
    npc.SetViewEntity         = function() end
    npc.StripWeapons          = function() end



    -- 借用 Player 元表扩展
    local plymeta = FindMetaTable("Player")
    if plymeta then
        npc.HideWeaponForKillMove   = plymeta.HideWeaponForKillMove
        npc.ShowWeaponAfterKillMove = plymeta.ShowWeaponAfterKillMove
        npc.DoKMEffects             = plymeta.DoKMEffects
        npc.KillMove                = plymeta.KillMove
        npc.PlayKillMoveAnimations  = plymeta.PlayKillMoveAnimations
    end
end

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

hook.Add("BSMod_KillMoveEnded", "NPC_ReplaceAfterKillmove", function(actor, target, posType)
    if IsValid(actor) and actor:IsNPC() and actor:Health() > 0 then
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

hook.Add("EntityRemoved", "NPC_ReplaceCleanup", function(ent)
    pendingReplace[ent] = nil
    stalkers[ent] = nil
end)

-- 检测一个目标是否在玩家视角的视野锥内
-- @param ply Player 玩家实体
-- @param target Vector 或 Entity 要检测的目标（坐标或实体）
-- @return boolean 目标是否在玩家的视野锥内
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

local function isBackClear(ply, Range)
    local tr = util.TraceLine({
        start = ply:GetPos(),
        endpos = ply:GetPos() - ply:GetForward() * Range,
        filter = ply,
        mask = MASK_NPCSOLID_BRUSHONLY
    })

    return not tr.Hit
end

hook.Add("Tick", "NPC_KillMove_Replace", function()
    local backClearPlayers = {}

    for _, ply in ipairs(player.GetAll()) do
        if not ply:Alive() then continue end
        backClearPlayers[ply] = isBackClear(ply, 50)

        local npcs = ents.FindInSphere(ply:GetPos(), STALKER_THRESHOLD)
        for _, npc in ipairs(npcs) do
            if not npc:IsNPC() then continue end

            if isInViewCone(ply, npc) or not backClearPlayers[ply] then
                continue
            end

            if not stalkers[npc] then
                stalkers[npc] = ply
                if not npc._stubs_injected then
                    injectPlayerStubs(npc)
                    npc._stubs_injected = true
                end
                npc:Control()
            end
        end
    end

    local newStalker = {}
    for npc, ply in pairs(stalkers) do
        if not IsValid(npc) then
            continue
        end
        if not IsValid(ply) then
            npc:Release()
            if npc:GetCurrentSchedule() == SCHED_FORCED_GO_RUN then
                npc:ClearSchedule()
            end
            continue
        end

        local distSqr = npc:GetPos():DistToSqr(ply:GetPos())

        if not ply:Alive() or distSqr > STALKER_THRESHOLD_SQR then
            npc:Release()
            if npc:GetCurrentSchedule() == SCHED_FORCED_GO_RUN then
                npc:ClearSchedule()
            end
            continue
        end

        if isInViewCone(ply, npc) or not backClearPlayers[ply] then
            npc:Release()
            if npc:GetCurrentSchedule() == SCHED_FORCED_GO_RUN then
                npc:ClearSchedule()
            end
            continue
        end

        if not npc._next_force_go_time then
            npc._next_force_go_time = CurTime()
        end

        if npc._next_force_go_time > CurTime() then
            npc._next_force_go_time = npc._next_force_go_time + 6

            npc:SetSaveValue("m_vecLastPosition", ply:GetPos() - ply:GetForward() * 50)
            if npc:GetCurrentSchedule() ~= SCHED_FORCED_GO_RUN then
                -- npc:SetSchedule(SCHED_FORCED_GO, MY_FUCKING_UNIQUE_PASSWORD)
                npc:SetSchedule(SCHED_FORCED_GO_RUN, MY_FUCKING_UNIQUE_PASSWORD)
            end
        end

        -- local mul = 1.25
        -- local lastMoveTime = npc:GetInternalVariable("m_flTimeLastMovement") or 1
        -- npc:SetSaveValue("m_flTimeLastMovement", lastMoveTime * mul)

        newStalker[npc] = ply

        if distSqr >= KM_THRESHOLD_SQR or npc.inKillMove or pendingReplace[npc] then
            continue
        end

        local ok = KMCheck(npc)
        if ok then
            npc:Release()
            pendingReplace[npc] = true
        end
    end
    stalkers = newStalker
end)
