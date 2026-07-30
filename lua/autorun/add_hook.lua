if SERVER then
    hook.Add("CreateEntityRagdoll", "BSModCreateEntityRagdoll-Patched", function(entity, ragdoll)
        -- Check if this entity has killmove animation data
        if not IsValid(entity) or not IsValid(entity.kmAnim) or not IsValid(ragdoll) then return end

        -- Disable collision so player doesn't get stuck inside ragdoll
        ragdoll:SetCollisionGroup(COLLISION_GROUP_WEAPON)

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
