local JF = JobForge
local DAY = 86400

local function ownerOf(job)
    local ply = player.GetBySteamID64(job.owner)
    if IsValid(ply) then return ply end
    if not job.ownerRank then return nil end
    return {
        IsValid = function() return true end,
        GetUserGroup = function() return job.ownerRank end,
        IsSuperAdmin = function() return job.ownerSuper == true end,
        SteamID64 = function() return job.owner end,
        SteamID = function() return util.SteamIDFrom64(job.owner) end,
    }
end

local function tooMany(issues, count, limit, one, many)
    if count <= limit then return end
    local extra = count - limit
    table.insert(issues, "Remove " .. extra .. " " .. (extra == 1 and one or many) .. " (has " .. count .. ", the limit is " .. limit .. ").")
end

function JF.FindIssues(job)
    local owner = ownerOf(job)
    if job.exempt or not owner then return {} end
    local spec, issues = job.spec, {}

    tooMany(issues, #spec.weapons, JF.Limit(owner, "max_weapons"), "weapon", "weapons")
    local _, offered = JF.GetWeapons()
    for _, class in ipairs(spec.weapons) do
        if not offered[class] or not JF.CanHaveWeapon(owner, class) then
            local weapon = JF.GetWeapon(class)
            table.insert(issues, "Remove the weapon " .. (weapon and weapon.name or class) .. ", it isn't allowed any more.")
        end
    end

    tooMany(issues, #spec.models, JF.Limit(owner, "max_models"), "player model", "player models")
    local _, models = JF.GetModels()
    for _, m in ipairs(spec.models) do
        if m.ws then
            if not JF.Get("ws_on") or JF.IsAddonBanned(m.ws.id) or m.ws.size > JF.Get("ws_max_mb") * 1048576 then
                table.insert(issues, "Pick another player model, the Workshop addon " .. m.ws.title .. " isn't allowed any more.")
            end
        elseif not models[m.path] then
            table.insert(issues, "Pick another player model, " .. JF.ModelName(m.path) .. " isn't allowed any more.")
        end
    end

    tooMany(issues, #spec.members, JF.Limit(owner, "max_members"), "friend", "friends")

    for _, id in ipairs(JF.FieldOrder) do
        local def, value = JF.Fields[id], spec.fields[id]
        if value ~= nil and value ~= def.default then
            if not JF.FieldOn(def) then
                table.insert(issues, def.label .. " isn't offered any more. Edit the job and save it.")
            elseif def.type == "number" and value > JF.FieldMax(def, owner) then
                table.insert(issues, "Lower " .. def.label .. " to " .. JF.FieldMax(def, owner) .. " or less (now " .. value .. ").")
            end
        end
    end
    return issues
end

function JF.UpdateIssues(job)
    local issues = JF.FindIssues(job)
    local before, after = table.concat(job.issues or {}, "\n"), table.concat(issues, "\n")
    local wasOverdue = job.overdue

    if #issues == 0 then
        job.issues, job.issueSince, job.overdue = nil, nil, nil
    else
        job.issues = issues
        job.issueSince = job.issueSince or os.time()
        local days = JF.Get("limit_days")
        job.overdue = days > 0 and os.time() >= job.issueSince + days * DAY or nil
    end
    return before ~= after or wasOverdue ~= job.overdue
end

function JF.TellIssues(ply, job)
    if not job.issues or not IsValid(ply) then return end
    local name = "\"" .. job.spec.name .. "\""
    if job.owner ~= ply:SteamID64() then
        return JF.Notify(ply, false, name .. " is outside the server's limits. Ask " .. job.ownerName .. " to change it.")
    end

    JF.Notify(ply, false, name .. " needs changing to fit the server's limits:")
    for i = 1, math.min(3, #job.issues) do JF.Notify(ply, false, job.issues[i]) end
    if #job.issues > 3 then JF.Notify(ply, false, "And " .. (#job.issues - 3) .. " more. Open Edit to see them all.") end

    if job.overdue then
        JF.Notify(ply, false, "Nobody can use it until it's changed.")
    elseif JF.Get("limit_days") > 0 then
        local left = math.max(1, math.ceil((job.issueSince + JF.Get("limit_days") * DAY - os.time()) / DAY))
        JF.Notify(ply, false, "You have " .. left .. " days to change it.")
    end
end

local function tellEveryone(job)
    if not job.issues then return end
    JF.TellIssues(player.GetBySteamID64(job.owner) or nil, job)
    for _, ply in ipairs(player.GetAll()) do
        if ply:SteamID64() ~= job.owner and JF.JobOf(ply) == job then JF.TellIssues(ply, job) end
    end
end

function JF.RecheckLimits()
    local changed, total = {}, 0
    for _, job in pairs(JF.Jobs) do
        if JF.UpdateIssues(job) then table.insert(changed, job) end
        if job.issues then total = total + 1 end
    end
    for _, job in ipairs(changed) do
        tellEveryone(job)
        JF.PublishJob(job)
    end
    return total, #changed
end

function JF.RecheckOwner(ply)
    local rank, super = string.lower(ply:GetUserGroup()), ply:IsSuperAdmin() or nil
    for _, job in pairs(JF.Jobs) do
        if job.owner == ply:SteamID64() then
            local moved = job.ownerRank ~= rank or job.ownerSuper ~= super
            job.ownerRank, job.ownerSuper = rank, super
            if JF.UpdateIssues(job) or moved then JF.PublishJob(job) end
        end
    end
end

function JF.RemindOwner(ply)
    for _, job in pairs(JF.Jobs) do
        if job.owner == ply:SteamID64() then JF.TellIssues(ply, job) end
    end
end

hook.Add("OnPlayerChangedTeam", "JobForge.Limits", function(ply, _, after)
    local slot = JF.TeamToSlot[after]
    if slot and slot.job then JF.TellIssues(ply, slot.job) end
end)

timer.Create("JobForge.Limits", 60, 0, function()
    if not JF.DataReady or JF.Get("limit_days") == 0 then return end
    for _, job in pairs(JF.Jobs) do
        if job.issues and JF.UpdateIssues(job) then
            tellEveryone(job)
            JF.PublishJob(job)
        end
    end
end)

function JF.SetExempt(ply, id, exempt)
    if not JF.Can(ply, "jobs") then return false, "You don't have permission to do that." end
    local job = JF.Jobs[id]
    if not job then return false, "That job doesn't exist any more." end
    job.exempt = exempt == true or nil
    JF.UpdateIssues(job)
    JF.PublishJob(job)
    tellEveryone(job)
    JF.Log("staff", ply, (job.exempt and "let \"" or "stopped letting \"") .. job.spec.name .. "\" go over the limits")
    return true, "\"" .. job.spec.name .. "\" updated."
end
