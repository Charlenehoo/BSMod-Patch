TOOL.Name = "Test-KMCheck"
TOOL.Category = "Test"

local bot

if SERVER then
    function TOOL:LeftClick(tr)
        if not bot then
            bot = player.CreateNextBot("Test")
        end

        bot:SetPos(tr.HitPos)

        return true
    end

    function TOOL:RightClick(tr)
        if not bot then return end

        if KMCheck then
            local ok = KMCheck(npc)
            return ok
        else
            return false
        end
    end

    function TOOL:Holster()
        if not bot then return end

        bot:Kick()
        bot = nil
    end
end
