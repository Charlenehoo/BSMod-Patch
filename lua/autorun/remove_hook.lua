-- ========================================
-- BSMod Ragdoll 穿透修复补丁（纯净版）
-- 存放于 lua/autorun/bsmod_ragdoll_fix.lua
-- ========================================

-- ========== 辅助函数 ==========

-- 反复尝试移除指定钩子，直到成功或达到最大次数
local function ensureRemoveHook(eventName, identifier, maxAttempts)
    maxAttempts = maxAttempts or 10
    local attempt = 0
    local timerName = "bsmod_fix_remove_" .. eventName .. "_" .. identifier

    if timer.Exists(timerName) then return end

    timer.Create(timerName, 0.5, maxAttempts, function()
        if hook.Remove(eventName, identifier) then
            timer.Remove(timerName)
        end
        attempt = attempt + 1
        if attempt >= maxAttempts then
            timer.Remove(timerName)
        end
    end)
end

-- 修正 Ragdoll 的地面穿透：向上抬升整个 Ragdoll，使其底部刚好接触地面
-- @param ragdoll  Ragdoll 实体
-- @param sourceEnt  提供骨骼姿势的动画模型（kmAnim 或 kmviewentity）
-- @return 返回应用的 Z 轴偏移量（用于后续骨骼位置调整）
local function FixRagdollGroundPenetration(ragdoll, sourceEnt)
    if not IsValid(ragdoll) or not IsValid(sourceEnt) then return 0 end

    local mins, maxs = ragdoll:GetCollisionBounds()
    local basePos = sourceEnt:GetPos()
    local groundOffset = 0

    -- 向下 TraceHull，探测 Ragdoll 底部是否与地面重叠
    local tr = util.TraceHull({
        start  = basePos + Vector(0, 0, 10),
        endpos = basePos - Vector(0, 0, 200),
        filter = { ragdoll, sourceEnt },
        mins   = mins,
        maxs   = maxs,
        mask   = MASK_SOLID_BRUSHONLY
    })

    if tr.Hit then
        -- 计算 Ragdoll 底部当前位置
        local ragdollBottom = basePos.z + mins.z
        -- 目标：让底部刚好在 HitPos 上方 2 单位
        groundOffset = (tr.HitPos.z + 2) - ragdollBottom
    end

    return groundOffset
end

-- ========== 服务端处理 ==========
if SERVER then
    -- 移除原 mod 的钩子（包括 CreateEntityRagdoll 和 KMRagdoll，后者用于冲量，我们不再需要）
    ensureRemoveHook("CreateEntityRagdoll", "BSModCreateEntityRagdoll")
    ensureRemoveHook("KMRagdoll", "BSModKMRagdoll")

    hook.Add("CreateEntityRagdoll", "BSModCreateEntityRagdoll-Patched", function(entity, ragdoll)
        -- Check if this entity has killmove animation data
        if ! IsValid(entity.kmAnim) or ! IsValid(entity) or ! IsValid(ragdoll) then return end

        -- Disable collision so player doesn't get stuck inside ragdoll
        ragdoll:SetCollisionGroup(COLLISION_GROUP_WEAPON)

        -- Position all bones from the ANIMATION model (kmAnim has the correct death pose)
        for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
            local bone = ragdoll:GetPhysicsObjectNum(i)
            if bone and bone:IsValid() then
                local ragdollBoneID = ragdoll:TranslatePhysBoneToBone(i)
                local bonepos, boneang = entity.kmAnim:GetBonePosition(ragdollBoneID)

                if bonepos and boneang then
                    bone:SetPos(bonepos, true)
                    bone:SetAngles(boneang)
                    bone:SetVelocity(vector_origin)
                    bone:SetAngleVelocity(vector_origin)
                end
            end
        end

        -- Apply physics impulse based on animation
        local animName = entity.kmAnim:GetSequenceName(entity.kmAnim:GetSequence())
        -- hook.Run("KMRagdoll", entity, ragdoll, animName)
    end)

    -- ========== 客户端处理 ==========
else
    -- 移除原 mod 的客户端钩子
    ensureRemoveHook("CreateClientsideRagdoll", "BSModCreateClientsideRagdoll")
    ensureRemoveHook("KMRagdoll", "BSModKMRagdoll") -- 客户端可能也有，一并移除

    hook.Add("CreateClientsideRagdoll", "BSModCreateClientsideRagdoll-Patched", function(entity, ragdoll)
        if entity:LookupBone("MiniStrider.body_joint") or ! IsValid(entity.kmviewentity) or ! IsValid(entity) or ! IsValid(ragdoll) then return end

        ragdoll:SetMaterial("null")
        ragdoll:RemoveAllDecals()

        timer.Simple(0.001, function()
            if entity:LookupBone("MiniStrider.body_joint") or ! IsValid(entity.kmviewentity) or ! IsValid(entity) or ! IsValid(ragdoll) then return end

            local ent = ragdoll
            ragdoll:SetMaterial(entity:GetMaterial())
            for i = 1, ent:GetPhysicsObjectCount() do
                local bone = ent:GetPhysicsObjectNum(i)

                local targetEnt = entity.kmviewentity

                if ! IsValid(targetEnt) then return end

                if bone and bone:IsValid() then
                    local bonename = ent:GetBoneName(i)

                    if ! IsValid(targetEnt) then return end

                    local plybone = targetEnt:LookupBone(bonename)

                    if plybone then
                        local bonepos, boneang = targetEnt:GetBonePosition(ent:TranslatePhysBoneToBone(plybone))

                        bone:SetPos(bonepos, true)
                        bone:SetAngles(boneang)
                        bone:SetVelocity(vector_origin)

                        bone:EnableMotion(false)

                        timer.Simple(0.05, function()
                            if ! IsValid(bone) then return end

                            bone:EnableMotion(true)

                            bone:SetPos(bonepos, true)
                            bone:SetAngles(boneang)
                            bone:SetVelocity(vector_origin)
                        end)
                    end
                end
            end
            timer.Simple(0.075, function()
                if ! IsValid(entity.kmviewanim) then return end

                -- hook.Run("KMRagdoll", entity, ragdoll, entity.kmviewanim:GetSequenceName(entity.kmviewanim:GetSequence()))
            end)
        end)
    end)
end
