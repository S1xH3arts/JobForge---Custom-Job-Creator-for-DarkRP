local JF = JobForge

local NO_JOB = "That job doesn't exist any more."
local NO_PERMISSION = "You don't have permission to do that."
local DAY = 86400

local function quoted(job) return "\"" .. job.spec.name .. "\"" end

local function playersIn(job)
    local slot = JF.Slots[job.slot]
    return slot and team.GetPlayers(slot.team) or {}
end

local function evict(job)
    for _, ply in ipairs(playersIn(job)) do
        if not JF.CanUse(ply, job) then
            ply:changeTeam(GAMEMODE.DefaultTeam, true)
            JF.Notify(ply, false, quoted(job) .. " isn't available to you any more.")
        end
    end
end

local keepUntil = {}
local lastUsed = {}

local function memberOnline(job)
    for _, ply in ipairs(player.GetAll()) do
        if not ply.JobForgeLeaving and JF.IsMember(job, ply:SteamID64()) then return true end
    end
    return false
end

local function shouldLoad(job)
    if job.status ~= "active" or job.expired or job.off or job.overdue or job.sale then return false end
    return not JF.Get("online_only") or memberOnline(job) or (keepUntil[job.id] or 0) > CurTime()
end

local function load(job)
    job.slot = JF.FreeSlot()
    if not job.slot then return false end
    JF.FillSlot(job)
    JF.BroadcastJob(job)
    return true
end

local function unload(job)
    evict(job)
    JF.EmptySlot(job.slot)
    job.slot = nil
    JF.BroadcastJob(job)
end

local function closeGaps()
    while true do
        local gap, last = JF.FreeSlot(), nil
        for i, slot in ipairs(JF.Slots) do
            if slot.job then last = i end
        end
        if not gap or not last or gap > last then return end

        local job = JF.Slots[last].job
        if #playersIn(job) > 0 then return end
        JF.EmptySlot(last)
        job.slot = gap
        JF.FillSlot(job)
        JF.BroadcastJob(job)
    end
end

function JF.RefreshLoaded()
    if not JF.DataReady then return end
    local waiting = {}
    for _, job in pairs(JF.Jobs) do
        local want = shouldLoad(job)
        if job.slot and not want then unload(job) end
        if want and not job.slot then table.insert(waiting, job) end
    end
    table.sort(waiting, function(a, b) return a.id < b.id end)
    for _, job in ipairs(waiting) do
        if not load(job) then break end
    end
    closeGaps()
end

local function ensureLoaded(job)
    if job.slot or load(job) then return true end
    local idle
    for _, slot in ipairs(JF.Slots) do
        local other = slot.job
        if other and #playersIn(other) == 0 and (not idle or (lastUsed[other.id] or 0) < (lastUsed[idle.id] or 0)) then idle = other end
    end
    if not idle then return false end
    unload(idle)
    return load(job)
end

hook.Add("OnPlayerChangedTeam", "JobForge.Loading", function(_, before, after)
    local slot = JF.TeamToSlot[after]
    if slot and slot.job then lastUsed[slot.job.id] = CurTime() end
    if JF.TeamToSlot[before] then timer.Simple(0, closeGaps) end
end)

hook.Add("PlayerInitialSpawn", "JobForge.Loading", function()
    timer.Simple(0, JF.RefreshLoaded)
end)

hook.Add("PlayerDisconnected", "JobForge.Loading", function(ply)
    ply.JobForgeLeaving = true
    local sid, wait = ply:SteamID64(), JF.Get("unload_minutes") * 60
    for _, job in pairs(JF.Jobs) do
        if job.slot and JF.IsMember(job, sid) then keepUntil[job.id] = CurTime() + wait end
    end
    timer.Simple(wait + 1, JF.RefreshLoaded)
end)

local function publish(job)
    JF.CheckSale(job)
    if shouldLoad(job) then
        if job.slot then
            JF.FillSlot(job)
            JF.BroadcastJob(job)
        elseif not load(job) then
            JF.BroadcastJob(job)
        end
        evict(job)
    elseif job.slot then
        unload(job)
    else
        JF.BroadcastJob(job)
    end
    JF.SaveJob(job)
    closeGaps()

    for _, ply in ipairs(playersIn(job)) do
        ply:setDarkRPVar("job", job.spec.name)
        ply:setSelfDarkRPVar("salary", job.spec.fields.salary)
        JF.ApplyLook(ply)
    end
    JF.ForgetAddons()
end
JF.PublishJob = publish

function JF.BecomeJob(ply, id)
    local job = JF.Jobs[id]
    if not job then return false, NO_JOB end
    if not JF.CanUse(ply, job) then return false, "That custom job isn't yours, or isn't available right now." end
    if not ensureLoaded(job) then return false, "Every custom job place is being played right now. Try again later." end
    ply:changeTeam(JF.Slots[job.slot].team)
    return true
end

local function charge(ply, amount, id)
    if amount <= 0 then return true end
    if not JF.IsCurrencyAvailable(id) then return false, "The server's job currency isn't set up. Tell an admin." end
    local balance = JF.GetBalance(ply, id)
    if not balance then return false, "Your balance is still loading. Try again in a moment." end
    if balance < amount then
        return false, "You need " .. JF.Format(amount, id) .. " but have " .. JF.Format(balance, id) .. "."
    end
    if not JF.Pay(ply, id, -amount) then return false, "The payment didn't go through." end
    return true
end

JF.Charge = charge

local function refund(job, amount)
    if amount <= 0 then return true end
    local _, id = JF.GetCurrency(job.currency)
    if id == "credits" then
        JF.AddCredits(job.owner, amount)
        return true
    end
    local ply = player.GetBySteamID64(job.owner)
    if not IsValid(ply) then return false, "The owner has to be online to get their refund." end
    if not JF.IsCurrencyAvailable(id) then return false, "That job was bought with a currency that isn't installed any more." end
    if not JF.Pay(ply, id, amount) then return false, "The refund didn't go through." end
    return true
end

function JF.RefundFor(job)
    if not job.approved then return job.paid end
    local base = job.paid
    if JF.Get("rent_on") and job.expires and not job.permanent then
        local left = math.max(0, job.expires - os.time()) / (JF.Get("rent_days") * DAY)
        base = math.min(job.paid, (job.lastPaid or job.paid) * left)
    end
    return math.floor(base * JF.Get("refund") / 100)
end

local function nameTaken(name, ownID)
    name = string.lower(name)
    for _, job in pairs(JF.Jobs) do
        if job.id ~= ownID and string.lower(job.spec.name) == name then return true end
    end
    for index, rp in pairs(RPExtraTeams) do
        if not JF.TeamToSlot[index] and string.lower(rp.name) == name then return true end
    end
    return false
end

local function countOwned(sid)
    local n = 0
    for _, job in pairs(JF.Jobs) do
        if job.owner == sid then n = n + 1 end
    end
    return n
end

JF.CountOwned = countOwned

local function needsApproval(ply, spec)
    if JF.Can(ply, "jobs") then return false end
    return JF.Get("approval") or (JF.Get("ws_approval") and #JF.AddonsOf(spec) > 0)
end

local function nameOf(sid)
    local ply = player.GetBySteamID64(sid)
    return IsValid(ply) and ply:Nick() or sid
end

function JF.CreateJob(ply, raw, giveTo)
    local free = giveTo ~= nil
    if free and not JF.Can(ply, "jobs") then return false, NO_PERMISSION end
    if free and not JF.IsSteamID64(giveTo) then return false, "That isn't a valid SteamID." end
    if not JF.CanBuy(ply) then return false, "You can't buy custom jobs on this server right now." end

    local owner = giveTo or ply:SteamID64()
    local spec, problem = JF.CleanSpec(raw, owner, ply)
    if not spec then return false, problem end
    if nameTaken(spec.name) then return false, "There's already a job called \"" .. spec.name .. "\"." end
    if not free and countOwned(owner) >= JF.Limit(ply, "max_jobs") then
        return false, "You already own the maximum of " .. JF.Limit(ply, "max_jobs") .. " jobs."
    end
    if table.Count(JF.Jobs) >= JF.Get("max_total") then return false, "The server has no room for more custom jobs." end

    local _, currencyID = JF.GetCurrency()
    local worth = (JF.Price(spec))
    local price = free and 0 or JF.Discounted(worth, ply)
    local paid, why = charge(ply, price, currencyID)
    if not paid then return false, why end

    local pending = needsApproval(ply, spec)
    local job = {
        id = JF.NextID(), owner = owner, ownerName = nameOf(owner),
        spec = spec, paid = price, lastPaid = price, worth = worth, currency = currencyID,
        status = pending and "pending" or "active",
        approved = not pending, created = os.time(),
    }
    if JF.Get("rent_on") then job.expires = os.time() + JF.Get("rent_days") * DAY end
    JF.Jobs[job.id] = job
    if not free then
        job.ownerRank, job.ownerSuper = string.lower(ply:GetUserGroup()), ply:IsSuperAdmin() or nil
    elseif IsValid(player.GetBySteamID64(owner)) and JF.UpdateIssues(job) then
        job.exempt = true
        JF.UpdateIssues(job)
    end
    publish(job)

    if free then
        JF.Log("staff", ply, "made the job " .. quoted(job) .. " for " .. job.ownerName .. " (" .. owner .. ")")
    else
        JF.Log("created", ply, "bought the job " .. quoted(job) .. " for " .. JF.Format(price, currencyID))
    end
    if pending then
        JF.Log("waiting", ply, "is waiting for approval of " .. quoted(job))
        JF.NotifyAdmins(quoted(job) .. " by " .. job.ownerName .. " is waiting for approval.")
    end
    return true, pending and "Sent to the admins for approval." or (quoted(job) .. " is ready. Find it in the F4 menu.")
end

function JF.EditJob(ply, id, raw, fromPanel)
    local job = JF.Jobs[id]
    if not job then return false, NO_JOB end
    local staff = fromPanel == true and JF.Can(ply, "jobs")
    local owns = job.owner == ply:SteamID64()
    if not staff and not owns then return false, "That isn't your job." end
    if not staff and job.status == "disabled" then return false, "An admin has disabled this job." end
    if not staff and job.sale then return false, "Take it off the marketplace first." end
    if not JF.CanBuy(ply) then return false, "You can't change custom jobs on this server right now." end

    local spec, problem = JF.CleanSpec(raw, job.owner, ply)
    if not spec then return false, problem end
    if nameTaken(spec.name, job.id) then return false, "There's already a job called \"" .. spec.name .. "\"." end

    for _, m in ipairs(spec.members) do
        for _, old in ipairs(job.spec.members) do if old.sid == m.sid then m.share, m.paid = old.share, old.paid end end
    end
    if JF.SameSpec(spec, job.spec) and job.status ~= "rejected" then return false, "Nothing has changed." end

    local extra = 0
    if not staff then
        extra = JF.EditCost(job, spec, ply)
        local paid, why = charge(ply, extra, job.currency)
        if not paid then return false, why end
        job.paid = job.paid + extra
        job.lastPaid = (job.lastPaid or 0) + extra
        if job.boughtFor and (job.boughtIn or job.currency) == job.currency then job.boughtFor = job.boughtFor + extra end
    end

    for _, class in ipairs(job.spec.weapons) do
        if not table.HasValue(spec.weapons, class) then
            for _, other in ipairs(playersIn(job)) do other:StripWeapon(class) end
        end
    end

    local oldName = quoted(job)
    job.worth = math.max(JF.Covered(job, spec), (JF.Price(spec, job.freeFriends)))
    local removed = {}
    for _, old in ipairs(job.spec.members) do
        if not JF.IsMember({owner = job.owner, spec = spec}, old.sid) then table.insert(removed, old) end
    end
    JF.RefundFriends(job, removed)
    for _, old in ipairs(removed) do
        local friend = player.GetBySteamID64(old.sid)
        if IsValid(friend) then JF.Notify(friend, false, quoted(job) .. " isn't shared with you any more.") end
    end
    job.spec = spec
    JF.UpdateIssues(job)
    if staff and job.issues then
        job.exempt = true
        JF.UpdateIssues(job)
    end
    if not staff and (needsApproval(ply, spec) or job.status == "rejected") then
        job.status = "pending"
        job.reason = nil
        JF.Log("waiting", ply, "is waiting for approval of changes to " .. quoted(job))
        JF.NotifyAdmins(quoted(job) .. " by " .. job.ownerName .. " was edited and needs approval.")
    end
    publish(job)
    JF.Log(staff and "staff" or "edited", ply, "edited the job " .. oldName
        .. (oldName ~= quoted(job) and (", now " .. quoted(job)) or "") .. (extra > 0 and (", paid " .. JF.Format(extra, job.currency)) or ""))

    return true, job.status == "pending" and "Sent to the admins for approval."
        or "Changes saved. A new look shows straight away, the rest when you next spawn."
end

function JF.ToggleJob(ply, id, off)
    local job = JF.Jobs[id]
    if not job then return false, NO_JOB end
    if job.owner ~= ply:SteamID64() then return false, "That isn't your job." end
    if job.status ~= "active" then return false, "That job isn't active." end
    if job.sale then return false, "Take it off the marketplace first." end

    job.off = off == true or nil
    publish(job)
    JF.Log("edited", ply, (job.off and "turned off " or "turned on ") .. quoted(job))
    return true, quoted(job) .. (job.off and " is turned off." or " is turned on.")
end

function JF.DeleteJob(ply, id)
    local job = JF.Jobs[id]
    if not job then return false, NO_JOB end
    local owns = job.owner == ply:SteamID64()
    if not owns and not JF.Can(ply, "jobs") then return false, "That isn't your job." end

    if owns and job.sale then return false, "Take it off the marketplace first." end
    local amount = JF.RefundFor(job)
    local ok, why = refund(job, amount)
    if not ok then return false, why end

    JF.RefundFriends(job, job.spec.members)
    JF.CancelInvites(id)
    job.status = "deleted"
    evict(job)
    JF.Jobs[id] = nil
    JF.EmptySlot(job.slot)
    JF.DeleteJobRow(id)
    JF.BroadcastRemoval(id)
    closeGaps()
    JF.ForgetAddons()
    JF.Log(owns and "deleted" or "staff", ply, "deleted the job " .. quoted(job) .. (owns and "" or (" owned by " .. job.ownerName))
        .. (amount > 0 and (", " .. JF.Format(amount, job.currency) .. " refunded") or ""))

    return true, amount > 0 and ("Job deleted. " .. JF.Format(amount, job.currency) .. " refunded.") or "Job deleted."
end

function JF.RenewJob(ply, id)
    local job = JF.Jobs[id]
    if not job then return false, NO_JOB end
    if job.owner ~= ply:SteamID64() then return false, "That isn't your job." end
    if not JF.Get("rent_on") or job.permanent then return false, "That job doesn't need renewing." end

    local period, now = JF.Get("rent_days") * DAY, os.time()
    local from = math.max(now, job.expires or now)
    if from - now > period * 3 then return false, "You've already paid a long way ahead." end

    local price = JF.RenewPrice(job, ply)
    local paid, why = charge(ply, price, job.currency)
    if not paid then return false, why end

    job.paid, job.lastPaid = job.paid + price, price
    job.expires, job.expired, job.warned = from + period, nil, nil
    publish(job)
    JF.Log("rent", ply, "renewed the job " .. quoted(job) .. " for " .. JF.Format(price, job.currency))
    return true, quoted(job) .. " renewed."
end

function JF.SetRentTime(ply, id, days)
    if not JF.Can(ply, "jobs") then return false, NO_PERMISSION end
    local job = JF.Jobs[id]
    if not job then return false, NO_JOB end
    days = tonumber(days)
    if not days or days ~= days or days < 0 or days > 36500 then return false, "Enter a number of days." end

    job.permanent = days == 0 or nil
    job.expires = days > 0 and os.time() + math.floor(days * DAY) or nil
    job.expired, job.warned = nil, nil
    publish(job)
    JF.Log("staff", ply, "set " .. quoted(job) .. (days == 0 and " to never run out" or (" to run out in " .. days .. " days")))
    return true, quoted(job) .. " updated."
end

function JF.CheckRentals()
    local on, now = JF.Get("rent_on"), os.time()
    for _, job in pairs(JF.Jobs) do
        if not on or job.permanent then
            if job.expired then
                job.expired = nil
                publish(job)
            end
        elseif not job.expires then
            job.expires = now + JF.Get("rent_days") * DAY
            publish(job)
        elseif job.expires <= now and not job.expired then
            job.expired = true
            publish(job)
            JF.Log("rent", nil, "ended the rental of " .. quoted(job) .. " owned by " .. job.ownerName)
            local owner = player.GetBySteamID64(job.owner)
            if IsValid(owner) then JF.Notify(owner, false, quoted(job) .. " has run out. Renew it to keep using it.") end
        elseif job.expires > now and job.expired then
            job.expired = nil
            publish(job)
        end
    end
end

function JF.WarnRentals(ply)
    if not JF.Get("rent_on") then return end
    for _, job in pairs(JF.Jobs) do
        if job.owner == ply:SteamID64() and not job.permanent and job.expires then
            local days = math.ceil((job.expires - os.time()) / DAY)
            if job.expired then
                JF.Notify(ply, false, quoted(job) .. " has run out. Renew it to keep using it.")
            elseif days <= JF.Get("rent_warn") then
                JF.Notify(ply, false, quoted(job) .. " runs out in " .. days .. " days.")
            end
        end
    end
end

timer.Create("JobForge.Rentals", 60, 0, function()
    if JF.DataReady then JF.CheckRentals() end
end)

local statusText = {
    active = "is now available.",
    rejected = "was turned down. You can edit it and send it again.",
    disabled = "was disabled by an admin.",
}
local statusLog = {active = "approved ", rejected = "turned down ", disabled = "disabled "}

function JF.SetStatus(ply, id, status, reason)
    if not JF.Can(ply, "jobs") then return false, NO_PERMISSION end
    local job = JF.Jobs[id]
    if not job then return false, NO_JOB end
    if not statusText[status] then return false, "Unknown status." end

    reason = isstring(reason) and #reason <= 200 and string.Trim(reason) or ""
    job.status = status
    job.reason = status ~= "active" and reason ~= "" and reason or nil
    if status == "active" then
        job.approved = true
        for _, m in ipairs(job.spec.models) do
            local info = m.ws and JF.WorkshopInfo[m.ws.id]
            if info then m.ws.updated = info.updated end
        end
    end
    publish(job)
    JF.Log("staff", ply, statusLog[status] .. quoted(job) .. " owned by " .. job.ownerName .. (job.reason and (": " .. job.reason) or ""))

    local owner = player.GetBySteamID64(job.owner)
    if IsValid(owner) then
        JF.Notify(owner, status == "active", quoted(job) .. " " .. statusText[status])
        if job.reason then JF.Notify(owner, false, "Reason: " .. job.reason) end
    end
    return true, quoted(job) .. " updated."
end

function JF.TransferJob(ply, id, sid)
    if not JF.Can(ply, "jobs") then return false, NO_PERMISSION end
    local job = JF.Jobs[id]
    if not job then return false, NO_JOB end
    if not JF.IsSteamID64(sid) then return false, "That isn't a valid SteamID." end

    local before = job.ownerName
    job.owner, job.ownerName = sid, nameOf(sid)
    job.ownerRank, job.ownerSuper = nil, nil
    local new = player.GetBySteamID64(sid)
    if IsValid(new) then job.ownerRank, job.ownerSuper = string.lower(new:GetUserGroup()), new:IsSuperAdmin() or nil end
    for i = #job.spec.members, 1, -1 do
        if job.spec.members[i].sid == sid then table.remove(job.spec.members, i) end
    end
    JF.UpdateIssues(job)
    publish(job)
    JF.Log("staff", ply, "moved " .. quoted(job) .. " from " .. before .. " to " .. job.ownerName)
    return true, quoted(job) .. " updated."
end

function JF.PauseJob(job, reason)
    job.status, job.reason = "pending", reason
    publish(job)
    JF.Log("waiting", nil, "paused " .. quoted(job) .. ". " .. reason)
    JF.NotifyAdmins(quoted(job) .. " was paused. " .. reason)
end

function JF.NotifyAdmins(text)
    for _, ply in ipairs(player.GetAll()) do
        if JF.Can(ply, "jobs") then JF.Notify(ply, true, text) end
    end
end

hook.Add("PlayerInitialSpawn", "JobForge.Names", function(ply)
    for _, job in pairs(JF.Jobs) do
        if job.owner == ply:SteamID64() then job.ownerName = ply:Nick() end
    end
end)

hook.Add("GetFallDamage", "JobForge.NoFall", function(ply)
    local job = JF.JobOf(ply)
    if job and job.spec.fields.nofall and JF.FieldOn(JF.Fields.nofall) then return 0 end
end)

function JF.ApplySpawn(ply, job, again)
    for _, id in ipairs(JF.FieldOrder) do
        local def = JF.Fields[id]
        if def.onSpawn and not (again and def.once) then def.onSpawn(ply, job.spec.fields[id], job) end
    end
end

function JF.CheckWeapons(ply, job)
    for _, class in ipairs(job.spec.weapons) do
        if not JF.CanHaveWeapon(ply, class) then
            ply:StripWeapon(class)
        else
            local weapon = ply:GetWeapon(class)
            if IsValid(weapon) then weapon.JobForgeWeapon = true end
        end
    end
end

hook.Add("canDropWeapon", "JobForge.JobWeapons", function(_, weapon)
    if IsValid(weapon) and weapon.JobForgeWeapon and not GAMEMODE.Config.dropspawnedweapons then return false end
end)

local function chooseModel(ply, job)
    local models = job.spec.models
    local preferred = string.lower(ply:getPreferredModel(ply:Team()) or "")
    local current = string.lower(ply:GetModel() or "")
    local imported, worn
    for i, m in ipairs(models) do
        if m.path == preferred then return i end
        if m.ws and not imported then imported = i end
        if m.path == current then worn = i end
    end
    return imported or worn or 1
end

local function serverHas(path)
    if not file.Exists(path, "GAME") then return false end
    util.PrecacheModel(path)
    return util.IsValidModel(path)
end

function JF.ApplyLook(ply)
    if not IsValid(ply) then return end
    local job = JF.JobOf(ply)
    if not job then
        if ply:GetNWInt("JobForgeModel", 0) ~= 0 then
            ply:SetNWString("JobForgeBase", ply:GetModel())
            ply:SetNWInt("JobForgeModel", 0)
        end
        return
    end

    local index = chooseModel(ply, job)
    local m = job.spec.models[index]
    local real = not m.ws or serverHas(m.path)
    local path = real and m.path or JF.StandIn

    if string.lower(ply:GetModel() or "") ~= path then
        ply:SetModel(path)
        ply:SetupHands()
    end
    for i = 0, ply:GetNumBodyGroups() - 1 do ply:SetBodygroup(i, 0) end
    ply:SetSkin(real and m.skin or 0)
    if real then
        for _, g in ipairs(m.groups) do ply:SetBodygroup(g[1], g[2]) end
    end

    ply:SetNWString("JobForgeBase", path)
    ply:SetNWInt("JobForgeModel", m.ws and index or 0)
end

hook.Add("PlayerSetModel", "JobForge.Look", function(ply)
    timer.Simple(0, function() JF.ApplyLook(ply) end)
end)

hook.Add("PlayerSpawn", "JobForge.Perks", function(ply)
    ply.JobForgePerksUsed = JF.JobOf(ply) ~= nil
end)

hook.Add("OnPlayerChangedTeam", "JobForge.Perks", function(ply, before, after)
    if not GAMEMODE.Config.norespawn or not ply:Alive() then return end
    if not JF.TeamToSlot[before] and not JF.TeamToSlot[after] then return end
    local unhurt = ply:Health() >= ply:GetMaxHealth()

    timer.Simple(0, function()
        if not IsValid(ply) or not ply:Alive() or ply:Team() ~= after then return end
        local health, armor, job = ply:Health(), ply:Armor(), JF.JobOf(ply)

        if not job then
            ply:SetMaxHealth(100)
            ply:SetHealth(math.min(health, 100))
            return
        end

        JF.ApplySpawn(ply, job, ply.JobForgePerksUsed)
        if ply.JobForgePerksUsed or not unhurt then
            ply:SetHealth(math.min(health, job.spec.fields.health))
        end
        if ply.JobForgePerksUsed then ply:SetArmor(armor) else ply:SetArmor(math.max(armor, job.spec.fields.armor)) end
        ply.JobForgePerksUsed = true
    end)
end)
