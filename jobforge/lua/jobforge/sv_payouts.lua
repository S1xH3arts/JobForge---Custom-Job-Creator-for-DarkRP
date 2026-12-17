local JF = JobForge

local function running() return JF.Get("pay_on") and JF.Get("currency") == "credits" and JF.Get("pay_amount") > 0 end

local function tell(ply)
    JF.Send(ply, "payout", {left = ply.JobForgePayAt and math.max(0, ply.JobForgePayAt - CurTime()) or nil})
end

function JF.UpdatePayouts(ply)
    local on, wait = running(), JF.Get("pay_minutes") * 60
    for _, other in ipairs(ply and {ply} or player.GetAll()) do
        local before = other.JobForgePayAt
        if not on then
            other.JobForgePayAt = nil
        else
            other.JobForgePayAt = math.min(before or math.huge, CurTime() + wait)
        end
        if ply or before ~= other.JobForgePayAt then tell(other) end
    end
end

function JF.PayoutFor(ply)
    local rank = JF.Ranks[string.lower(ply:GetUserGroup())]
    return math.floor(JF.Get("pay_amount") * (100 + (rank and rank.payout or 0)) / 100)
end

local function active(ply) ply.JobForgeActive = CurTime() end
hook.Add("KeyPress", "JobForge.Payouts", active)
hook.Add("PlayerSay", "JobForge.Payouts", function(ply) active(ply) end)

timer.Create("JobForge.Payouts", 1, 0, function()
    if not JF.DataReady or not running() then return end
    for _, ply in ipairs(player.GetAll()) do
        if ply.JobForgePayAt and ply.JobForgePayAt <= CurTime() then
            local idle = JF.Get("pay_afk") * 60
            ply.JobForgePayAt = CurTime() + JF.Get("pay_minutes") * 60
            if idle > 0 and CurTime() - (ply.JobForgeActive or 0) > idle then
                JF.Notify(ply, false, "No credits this time, because you were away.")
            elseif ply:SteamID64() and not (ply.IsBot and ply:IsBot()) then
                local amount = JF.PayoutFor(ply)
                JF.AddCredits(ply:SteamID64(), amount)
                JF.Notify(ply, true, "You got " .. JF.Format(amount, "credits") .. " for playing.")
            end
            tell(ply)
        end
    end
end)
