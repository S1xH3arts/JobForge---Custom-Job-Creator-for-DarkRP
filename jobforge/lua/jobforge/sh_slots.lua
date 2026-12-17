local JF = JobForge

JF.Jobs = JF.Jobs or {}
JF.Slots = JF.Slots or {}
JF.TeamToSlot = JF.TeamToSlot or {}

local EMPTY_MODEL = "models/player/group01/male_01.mdl"
JF.StandIn = EMPTY_MODEL

local function category()
    return JF.CategoryRef and JF.CategoryRef.name or JF.Config.Category
end

function JF.ApplyCategory()
    local ref = JF.CategoryRef
    if not ref then return end
    local accent = JF.Get("accent")
    ref.color = Color(accent[1], accent[2], accent[3])

    local name = JF.Get("category_name")
    for _, other in pairs(DarkRP.getCategories().jobs) do
        if other ~= ref and other.name == name then return end
    end
    ref.name = name
    for _, slot in ipairs(JF.Slots) do slot.rp.category = name end
end

hook.Add("postLoadCustomDarkRPItems", "JobForge.Slots", function()
    if #JF.Slots > 0 then return end

    JF.CategoryRef = {
        name = category(),
        categorises = "jobs",
        startExpanded = true,
        color = JF.Config.CategoryColor,
        canSee = function() return true end,
        sortOrder = 90,
    }
    DarkRP.createCategory(JF.CategoryRef)

    local count = math.Clamp(250 - table.Count(RPExtraTeams), 0, JF.Config.SlotCount)
    for i = 1, count do
        local slot = {}

        slot.team = DarkRP.createJob("Custom job " .. i, {
            color = Color(120, 120, 120),
            model = {EMPTY_MODEL},
            description = "",
            weapons = {},
            command = "jobforge" .. i,
            max = 1,
            salary = 0,
            admin = 0,
            vote = false,
            hasLicense = false,
            candemote = true,
            category = category(),
            customCheck = function(ply) return JF.CanUse(ply, slot.job) end,
            CustomCheckFailMsg = "That custom job isn't yours, or isn't available right now.",
            PlayerLoadout = function(ply)
                if slot.job then JF.CheckWeapons(ply, slot.job) end
            end,
            PlayerSpawn = function(ply)
                if slot.job then JF.ApplySpawn(ply, slot.job) end
            end,
        })

        if slot.team then
            JF.Slots[i] = slot
            JF.TeamToSlot[slot.team] = slot
            slot.rp = RPExtraTeams[slot.team]
            DarkRP.removeFromCategory(RPExtraTeams[slot.team], "jobs")
        end
    end

    local teams = {}
    for _, slot in ipairs(JF.Slots) do table.insert(teams, slot.team) end
    if #teams > 0 then DarkRP.createDemoteGroup("JobForge", teams) end
end)

function JF.HideUnused()
    if SERVER or not JF.Synced or #JF.Slots == 0 then return end

    local everyones, me = JF.Get("show_others"), LocalPlayer():SteamID64()
    local lastTeam, lastUsed = JF.Slots[#JF.Slots].team, 0
    for i, slot in ipairs(JF.Slots) do
        if slot.job then lastUsed = i end
    end
    for index in pairs(RPExtraTeams) do
        if index > lastTeam then lastUsed = #JF.Slots end
    end

    local hidden = {}
    for i, slot in ipairs(JF.Slots) do
        local show
        if everyones then show = i <= lastUsed else show = slot.job ~= nil and JF.IsMember(slot.job, me) end
        RPExtraTeams[slot.team] = show and slot.rp or nil
        if not show then hidden[slot.team] = slot.rp end
    end
    setmetatable(RPExtraTeams, {__index = hidden})
end

local function refreshF4()
    if not CLIENT then return end
    JF.HideUnused()
    if not DarkRP.getF4MenuPanel then return end
    local panel = DarkRP.getF4MenuPanel()
    if IsValid(panel) then panel:Remove() end
end

function JF.FillSlot(job)
    local slot = JF.Slots[job.slot]
    if not slot then return end
    local rp, spec = slot.rp, job.spec

    DarkRP.removeFromCategory(rp, "jobs")

    slot.job = job
    rp.name = spec.name
    rp.color = Color(spec.color[1], spec.color[2], spec.color[3])
    rp.description = spec.description ~= "" and spec.description or ("A custom job by " .. job.ownerName .. ".")
    rp.salary = spec.fields.salary or 0
    rp.hasLicense = spec.fields.license == true
    rp.modelScale = spec.fields.size and spec.fields.size ~= 100 and spec.fields.size / 100 or nil
    rp.weapons = table.Copy(spec.weapons)
    rp.max = 1 + #spec.members
    rp.model = {}
    for i, m in ipairs(spec.models) do
        rp.model[i] = (SERVER and m.ws) and EMPTY_MODEL or m.path
        if not m.ws then util.PrecacheModel(m.path) end
    end

    team.SetUp(slot.team, spec.name, rp.color)
    JF.MountJob(job)

    local command = DarkRP.getChatCommand and DarkRP.getChatCommand(rp.command)
    if command then command.description = "Become " .. spec.name .. "." end

    DarkRP.addToCategory(rp, "jobs", category())
    refreshF4()
end

function JF.EmptySlot(index)
    local slot = index and JF.Slots[index]
    if not slot or not slot.job then return end
    local rp = slot.rp

    DarkRP.removeFromCategory(rp, "jobs")
    slot.job = nil
    rp.name = "Custom job " .. index
    rp.description = ""
    rp.weapons = {}
    rp.model = {EMPTY_MODEL}
    rp.salary = 0
    rp.max = 1
    rp.hasLicense = false
    rp.modelScale = nil
    team.SetUp(slot.team, rp.name, Color(120, 120, 120))
    refreshF4()
end

function JF.JobOf(ply)
    local slot = JF.TeamToSlot[ply:Team()]
    return slot and slot.job
end
