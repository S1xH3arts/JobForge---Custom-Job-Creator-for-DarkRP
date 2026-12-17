local JF = JobForge
local URL = "https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/"
local fetched = {}

local function lookup(ids, callback)
    local params = {itemcount = tostring(#ids)}
    for i, id in ipairs(ids) do params["publishedfileids[" .. (i - 1) .. "]"] = id end

    http.Post(URL, params, function(body)
        local data = util.JSONToTable(body or "", false, true)
        local list = istable(data) and istable(data.response) and data.response.publishedfiledetails
        if not istable(list) then return callback(nil) end
        local out = {}
        for _, d in ipairs(list) do
            if istable(d) and d.publishedfileid then out[tostring(d.publishedfileid)] = d end
        end
        callback(out)
    end, function() callback(nil) end)
end

local function usable(d) return d and tonumber(d.result) == 1 and d.banned ~= true and tonumber(d.banned) ~= 1 end

function JF.CheckAddon(ply, id, callback)
    if not JF.Get("ws_on") then return callback(nil, "Workshop models are turned off on this server.") end
    if JF.IsAddonBanned(id) then return callback(nil, "That addon is banned on this server.") end

    local function judge(info)
        if info.size > JF.Get("ws_max_mb") * 1048576 then
            return callback(nil, "That addon is " .. math.ceil(info.size / 1048576) .. " MB. The limit is " .. JF.Get("ws_max_mb") .. " MB.")
        end
        if not JF.Get("ws_own") and info.creator == ply:SteamID64() and not JF.Can(ply, "jobs") then
            return callback(nil, "You can't import an addon you uploaded yourself on this server.")
        end
        callback(info)
    end

    local known = JF.WorkshopInfo[id]
    if known and known.creator and (fetched[id] or -1e9) > CurTime() - 600 then return judge(known) end

    lookup({id}, function(found)
        if not IsValid(ply) then return end
        if not found then return callback(nil, "Steam couldn't be reached. Try again in a minute.") end
        local d = found[id]
        if not usable(d) then return callback(nil, "That addon doesn't exist, or it's private.") end
        if tonumber(d.consumer_app_id) ~= 4000 then return callback(nil, "That isn't a Garry's Mod addon.") end
        local size = tonumber(d.file_size) or 0
        if size <= 0 then return callback(nil, "That isn't an addon that can be imported.") end

        local title = isstring(d.title) and utf8.len(d.title) and string.gsub(d.title, "[%z\1-\31\127]", "") or id
        JF.WorkshopInfo[id] = {id = id, title = #title <= 120 and title or id, size = size,
            updated = tonumber(d.time_updated) or 0, creator = tostring(d.creator)}
        fetched[id] = CurTime()
        judge(JF.WorkshopInfo[id])
    end)
end

function JF.ForgetAddons()
    for id in pairs(JF.WorkshopInfo) do
        if not JF.AddonInUse(id) and (fetched[id] or -1e9) < CurTime() - 600 then
            JF.WorkshopInfo[id], fetched[id] = nil, nil
        end
    end
end

function JF.CheckForUpdates()
    local ids, seen = {}, {}
    for _, job in pairs(JF.Jobs) do
        if job.status == "active" then
            for _, ws in ipairs(JF.AddonsOf(job.spec)) do
                if not seen[ws.id] then
                    seen[ws.id] = true
                    table.insert(ids, ws.id)
                end
            end
        end
    end
    JF.ForgetAddons()
    if #ids == 0 then return end

    while #ids > 50 do
        local batch = {}
        for _ = 1, 50 do table.insert(batch, table.remove(ids)) end
        JF.CheckAddonBatch(batch)
    end
    JF.CheckAddonBatch(ids)
end

function JF.CheckAddonBatch(ids)
    lookup(ids, function(found)
        if not found then return end
        for _, job in pairs(JF.Jobs) do
            if job.status == "active" then
                for _, ws in ipairs(JF.AddonsOf(job.spec)) do
                    local d = found[ws.id]
                    if d and not usable(d) then
                        JF.PauseJob(job, "Its Workshop addon was removed.")
                        break
                    elseif d and (tonumber(d.time_updated) or 0) > ws.updated then
                        local info = JF.WorkshopInfo[ws.id]
                        if info then
                            info.updated = tonumber(d.time_updated)
                            info.size = tonumber(d.file_size) or info.size
                        end
                        JF.PauseJob(job, "Its Workshop addon was updated, so an admin needs to check it.")
                        break
                    end
                end
            end
        end
    end)
end
timer.Create("JobForge.WorkshopUpdates", 600, 0, function()
    if JF.DataReady then JF.CheckForUpdates() end
end)

function JF.BanAddons(ply, id)
    if not JF.Can(ply, "jobs") then return false, "You don't have permission to do that." end
    local job = JF.Jobs[id]
    local addons = job and JF.AddonsOf(job.spec) or {}
    if #addons == 0 then return false, "That job doesn't use a Workshop addon." end

    local banned, hit = JF.GetList("ws_banned"), {}
    for _, ws in ipairs(addons) do
        hit[ws.id] = true
        if not table.HasValue(banned, ws.id) then table.insert(banned, ws.id) end
    end
    local clean = JF.CleanSetting("ws_banned", table.concat(banned, ", "))
    if not clean then return false, "The ban list is full." end
    JF.SettingValues.ws_banned = clean
    JF.SaveSettings()
    JF.SendSettings()

    for _, other in pairs(JF.Jobs) do
        for _, ws in ipairs(JF.AddonsOf(other.spec)) do
            if hit[ws.id] and other.status ~= "disabled" then
                JF.SetStatus(ply, other.id, "disabled", "Its Workshop addon is banned.")
                break
            end
        end
    end
    return true, "Addon banned."
end
