local originalHookAdd = hook.Add
local blackList = {
    ["BSModCreateEntityRagdoll"] = true,
    ["BSModCreateClientsideRagdoll"] = true,
    -- ["BSModKMRagdoll"] = true,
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
