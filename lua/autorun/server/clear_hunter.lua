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
