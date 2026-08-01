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
