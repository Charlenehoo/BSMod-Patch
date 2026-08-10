# ./.luarc.json
```json
{
  "$schema": "https://raw.githubusercontent.com/LuaLS/vscode-lua/master/setting/schema.json",
  "runtime.version": "LuaJIT",
  "runtime.special": {
    "IncludeCS": "dofile",
    "include": "dofile"
  },
  "runtime.nonstandardSymbol": [
    "!",
    "!=",
    "&&",
    "||",
    "//",
    "/**/",
    "continue"
  ],
  "workspace.library": [
    "C:/Users/CharleneHoo/Dev/Gmod/2026-05-29_06-23-16.lua/"
  ],
  "workspace.checkThirdParty": false
}

```

# ./lua/autorun/add_bone_matching_hooks.lua
```lua
local function liftKMAnimAboveGround(kmAnim, filterEntities)
    -- 找到 kmAnim 所有骨骼的最低 Z 坐标
    local minZ = math.huge
    for i = 0, kmAnim:GetBoneCount() - 1 do
        local pos = kmAnim:GetBonePosition(i)
        if pos and pos.z < minZ then
            minZ = pos.z
        end
    end
    if minZ == math.huge then return end

    -- 从最低点上方略高处向下射线，找地面
    local testOrigin = Vector(kmAnim:GetPos().x, kmAnim:GetPos().y, minZ)
    local tr = util.TraceLine({
        start  = testOrigin + Vector(0, 0, 20),
        endpos = testOrigin - Vector(0, 0, 50),
        filter = { kmAnim, unpack(filterEntities) },
        mask   = MASK_PLAYERSOLID_BRUSHONLY
    })

    -- 如果地面高于最低点（说明有陷地），抬高 kmAnim
    if tr.Hit and tr.HitPos.z > minZ then
        local lift = tr.HitPos.z - minZ + 2 -- 留 2 单位缓冲
        kmAnim:SetPos(kmAnim:GetPos() + Vector(0, 0, lift))
    end
end

if SERVER then
    hook.Add("CreateEntityRagdoll", "BSModCreateEntityRagdoll-Patched", function(entity, ragdoll)
        -- Check if this entity has killmove animation data
        if not IsValid(entity) or not IsValid(entity.kmAnim) or not IsValid(ragdoll) then return end

        -- Disable collision so player doesn't get stuck inside ragdoll
        ragdoll:SetCollisionGroup(COLLISION_GROUP_WEAPON)

        liftKMAnimAboveGround(entity.kmAnim, { entity, ragdoll })

        -- Position all bones from the ANIMATION model (kmAnim has the correct death pose)
        for ragdollPhysObjID = 0, ragdoll:GetPhysicsObjectCount() - 1 do
            local ragdollPhysObj = ragdoll:GetPhysicsObjectNum(ragdollPhysObjID)
            if IsValid(ragdollPhysObj) then
                local ragdollBoneID = ragdoll:TranslatePhysBoneToBone(ragdollPhysObjID)
                local boneName = ragdoll:GetBoneName(ragdollBoneID)

                local kmAnimBoneID = entity.kmAnim:LookupBone(boneName)
                if not kmAnimBoneID then continue end

                local kmAnimBonePos, kmAnimBoneAng = entity.kmAnim:GetBonePosition(kmAnimBoneID)
                if kmAnimBonePos then
                    ragdollPhysObj:SetPos(kmAnimBonePos, true)
                end
                if kmAnimBoneAng then
                    ragdollPhysObj:SetAngles(kmAnimBoneAng)
                end

                ragdollPhysObj:EnableMotion(false)
                timer.Simple(0.05, function()
                    if not IsValid(ragdollPhysObj) then return end
                    ragdollPhysObj:EnableMotion(true)
                    ragdollPhysObj:SetVelocity(vector_origin)
                    ragdollPhysObj:SetAngleVelocity(vector_origin)
                end)
            end
        end
    end)
else -- CLIENT
    -- hook.Add("CreateClientsideRagdoll", "BSModCreateClientsideRagdoll-Patched", function(entity, ragdoll)
    --     if not IsValid(entity) or not IsValid(entity.kmviewentity) or not IsValid(ragdoll) then return end
    --     if entity:LookupBone("MiniStrider.body_joint") then return end

    --     ragdoll:SetMaterial("null")
    --     ragdoll:RemoveAllDecals()

    --     timer.Simple(0.001, function()
    --         if not IsValid(entity) or not IsValid(entity.kmviewentity) or not IsValid(ragdoll) then return end
    --         if entity:LookupBone("MiniStrider.body_joint") then return end

    --         ragdoll:SetMaterial(entity:GetMaterial())

    --         for ragdollPhysObjID = 1, ragdoll:GetPhysicsObjectCount() - 1 do
    --             local ragdollPhysObj = ragdoll:GetPhysicsObjectNum(ragdollPhysObjID)
    --             if IsValid(ragdollPhysObj) then
    --                 local ragdollBoneID = ragdoll:TranslatePhysBoneToBone(ragdollPhysObjID)
    --                 local boneName = ragdoll:GetBoneName(ragdollBoneID)

    --                 local viewEntityBoneID = entity.kmviewentity:LookupBone(boneName)
    --                 if not viewEntityBoneID then continue end

    --                 local viewEntityBonePos, viewEntityBoneAng = entity.kmviewentity:GetBonePosition(
    --                     viewEntityBoneID)

    --                 if viewEntityBonePos then
    --                     ragdollPhysObj:SetPos(viewEntityBonePos, true)
    --                 end
    --                 if viewEntityBoneAng then
    --                     ragdollPhysObj:SetAngles(viewEntityBoneAng)
    --                 end

    --                 ragdollPhysObj:EnableMotion(false)
    --                 timer.Simple(0.05, function()
    --                     if not IsValid(ragdollPhysObj) then return end
    --                     ragdollPhysObj:EnableMotion(true)
    --                 end)
    --             end
    --         end
    --     end)
    -- end)
end

```

# ./lua/autorun/remove_bone_mismatch_hooks.lua
```lua
local originalHookAdd = hook.Add
local blackList = {
    ["BSModCreateEntityRagdoll"] = true,
    ["BSModCreateClientsideRagdoll"] = true,
    ["BSModKMRagdoll"] = true,
}

hook.Add = function(eventName, identifier, func)
    if blackList[identifier] then
        return
    end
    originalHookAdd(eventName, identifier, func)
end

-- local function ensureRemoveHook(eventName, identifier, maxAttempts)
--     maxAttempts = maxAttempts or 10
--     local attempt = 0
--     local timerName = "bsmod_fix_remove_" .. eventName .. "_" .. identifier

--     if timer.Exists(timerName) then return end

--     timer.Create(timerName, 1.5, maxAttempts, function()
--         if hook.Remove(eventName, identifier) then
--             timer.Remove(timerName)
--         end
--         attempt = attempt + 1
--         if attempt >= maxAttempts then
--             timer.Remove(timerName)
--         end
--     end)
-- end

-- if SERVER then
--     ensureRemoveHook("CreateEntityRagdoll", "BSModCreateEntityRagdoll")
--     ensureRemoveHook("KMRagdoll", "BSModKMRagdoll")
-- else -- CLIENT
--     ensureRemoveHook("CreateClientsideRagdoll", "BSModCreateClientsideRagdoll")
--     ensureRemoveHook("KMRagdoll", "BSModKMRagdoll")
-- end

```

# ./lua/autorun/server/npc_killmove_ai.lua
```lua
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
    npc.inKillMove            = false
    npc.prevTargetBSMod       = nil
    npc.prevWeaponBSMod       = nil
    npc.prevGodModeBSMod      = nil
    npc.prevMaterialBSMod     = nil
    npc.bsmod_km_original_pos = nil
    npc.bsmod_was_crouching   = nil
    npc.bsmod_wep_hidden      = nil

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

    npc.Crouching             = function(self)
        return self:IsCrouching()
    end

    npc.PrintMessage          = function(_, message)
        print(message)
    end

    npc.ConCommand            = function() end
    npc.HasGodMode            = function() return false end
    npc.GodEnable             = function() end
    npc.SetEyeAngles          = function() end
    npc.DrawWorldModel        = function() end
    npc.GetViewModel          = function() return nil end
    npc.SetViewEntity         = function() end
    npc.StripWeapons          = function() end

    local plymeta             = FindMetaTable("Player")
    if plymeta then
        npc.HideWeaponForKillMove   = plymeta.HideWeaponForKillMove
        npc.ShowWeaponAfterKillMove = plymeta.ShowWeaponAfterKillMove
        npc.DoKMEffects             = plymeta.DoKMEffects
        npc.KillMove                = plymeta.KillMove
        npc.PlayKillMoveAnimations  = plymeta.PlayKillMoveAnimations
    end
end

hook.Add("EntityRemoved", "NPC_ReplaceCleanup", function(ent)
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

            if not npc._stubs_injected then
                injectPlayerStubs(npc)
                npc._stubs_injected = true
            end

            if isInViewCone(ply, npc) or not backClearPlayers[ply] then
                continue
            end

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
            npc:Release()
            if npc:GetCurrentSchedule() == SCHED_FORCED_GO_RUN then
                -- npc:ClearSchedule()
                npc:SetSchedule(SCHED_FAIL)
            end
            continue
        end

        local distSqr = npc:GetPos():DistToSqr(ply:GetPos())

        if not ply:Alive() or distSqr > STALKER_THRESHOLD_SQR then
            npc:Release()
            if npc:GetCurrentSchedule() == SCHED_FORCED_GO_RUN then
                -- npc:ClearSchedule()
                npc:SetSchedule(SCHED_FAIL)
            end
            continue
        end

        if distSqr < KM_THRESHOLD_SQR and not npc.inKillMove then
            table.insert(kmCandidates, npc)
        end

        if isInViewCone(ply, npc) or not backClearPlayers[ply] then
            npc:Release()
            if npc:GetCurrentSchedule() == SCHED_FORCED_GO_RUN then
                -- npc:ClearSchedule()
                npc:SetSchedule(SCHED_FAIL)
            end
            continue
        end

        npc:SetLastPosition(ply:GetPos() - ply:GetForward() * 50)
        -- if npc:GetCurrentSchedule() ~= SCHED_FORCED_GO_RUN then
        -- npc:SetSchedule(SCHED_FORCED_GO, MY_FUCKING_UNIQUE_PASSWORD)
        npc:SetSchedule(SCHED_FORCED_GO_RUN, MY_FUCKING_UNIQUE_PASSWORD)
        -- end

        local mul = 1.25
        local lastMoveTime = npc:GetInternalVariable("m_flTimeLastMovement") or 1
        npc:SetSaveValue("m_flTimeLastMovement", lastMoveTime * mul)

        activeStalkers[npc] = ply
    end

    for _, npc in ipairs(kmCandidates) do
        local ok = KMCheck(npc)
        if ok then
            npc:Release()
            activeStalkers[npc] = nil
        end
    end

    stalkers = activeStalkers
end)

```

# ./lua/weapons/gmod_tool/stools/test_npc.lua
```lua
function TOOL:LeftClick(tr)
    local clickEnt = tr.Entity
    if not IsValid(clickEnt) then return false end
    if not clickEnt:IsNPC() then return false end
    print("CurrentSchedule" .. tostring(clickEnt:GetCurrentSchedule()))
    print("MoveType: " .. tostring(clickEnt:GetMoveType()))
    print("_is_locked: " .. tostring(clickEnt._is_locked))

    clickEnt:SetMoveType(MOVETYPE_STEP)
    return true
end

```
