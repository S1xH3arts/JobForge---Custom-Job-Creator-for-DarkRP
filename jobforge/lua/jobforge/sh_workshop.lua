local JF = JobForge

JF.WorkshopInfo = JF.WorkshopInfo or {}
local state = {}
local queue, busy = {}, false

function JF.WorkshopID(text)
    if not isstring(text) then return nil end
    text = string.Trim(text)
    local id = string.match(text, "^%d+$") or string.match(text, "[%?&]id=(%d+)")
    if id and #id >= 5 and #id <= 20 then return id end
end

function JF.IsAddonBanned(id)
    return table.HasValue(JF.GetList("ws_banned"), id)
end

function JF.WorkshopPrice(info)
    return JF.Get("ws_price") + math.ceil(info.size / 1048576) * JF.Get("ws_price_mb")
end

function JF.IsModelPath(path)
    return isstring(path) and #path <= 200 and not string.find(path, "..", 1, true)
        and string.match(path, "^models/[%w_%-%./ %(%)%+]+%.mdl$") ~= nil
end

function JF.AddonsOf(spec)
    local out, seen = {}, {}
    for _, m in ipairs(spec.models) do
        if m.ws and not seen[m.ws.id] then
            seen[m.ws.id] = true
            table.insert(out, m.ws)
        end
    end
    return out
end

function JF.AddonInUse(id)
    for _, job in pairs(JF.Jobs) do
        for _, ws in ipairs(JF.AddonsOf(job.spec)) do
            if ws.id == id then return true end
        end
    end
    return false
end

function JF.IsMounted(id) return state[id] ~= nil and state[id].ok == true end
function JF.IsModelMounted(path)
    for _, s in pairs(state) do
        for _, f in ipairs(s.files or {}) do if string.lower(f) == path then return true end end
    end
    return false
end
function JF.MountedFiles(id) return state[id] and state[id].files or {} end

local function canDownload()
    if CLIENT then return true end
    if steamworks and steamworks.DownloadUGC then return true end
    if util.IsBinaryModuleInstalled and util.IsBinaryModuleInstalled("workshop") then
        require("workshop")
        return steamworks ~= nil and steamworks.DownloadUGC ~= nil
    end
    return false
end

local nextDownload
function nextDownload()
    if busy then return end
    local id = table.remove(queue, 1)
    if not id then
        if CLIENT then notification.Kill("JobForge") end
        return
    end
    if #state[id].waiting == 0 and not JF.AddonInUse(id) then
        state[id] = nil
        return nextDownload()
    end
    busy = true
    if CLIENT then notification.AddProgress("JobForge", "Downloading custom job models (" .. (#queue + 1) .. " left)") end

    local finished = false
    local function finish(ok, files)
        if finished then return end
        finished, busy = true, false
        local s = state[id]
        s.done, s.ok, s.files = true, ok, files
        local waiting = s.waiting
        s.waiting = {}
        if not ok then state[id] = nil end
        if CLIENT and ok then
            net.Start("JobForge.ToServer")
                net.WriteString("mounted")
            net.SendToServer()
        end
        for _, callback in ipairs(waiting) do callback(ok) end
        nextDownload()
    end

    timer.Simple(180, function() finish(false) end)
    steamworks.DownloadUGC(id, function(path)
        if finished then return end
        if not path then return finish(false) end
        local ok, files = game.MountGMA(path)
        finish(ok == true, files or {})
    end)
end

function JF.Mount(id, callback)
    local s = state[id]
    if s and s.done then
        if callback then callback(s.ok) end
        return
    end
    if s then
        if callback then table.insert(s.waiting, callback) end
        return
    end
    if not canDownload() then
        if callback then callback(false) end
        return
    end
    state[id] = {waiting = {callback}}
    table.insert(queue, id)
    nextDownload()
end

function JF.MountJob(job)
    if job.status ~= "active" then return end
    if CLIENT and not JF.AllowDownloads:GetBool() then return end
    for _, ws in ipairs(JF.AddonsOf(job.spec)) do JF.Mount(ws.id) end
end

if SERVER then return end

JF.AllowDownloads = CreateClientConVar("jobforge_downloads", "1", true, false, "Download Workshop models used by custom jobs")

hook.Add("Think", "JobForge.ImportedModels", function()
    for _, ply in ipairs(player.GetAll()) do
        local index = ply:GetNWInt("JobForgeModel", 0)
        local job = index > 0 and JF.JobOf(ply)
        local m = job and job.spec.models[index]

        if m and m.ws and JF.IsMounted(m.ws.id) then
            if string.lower(ply:GetModel() or "") ~= m.path then
                ply:SetModel(m.path)
                ply.JobForgeDrawn = true
            end
            if ply.JobForgeDrawn then
                if ply:GetSkin() ~= m.skin then ply:SetSkin(m.skin) end
                for i = 0, ply:GetNumBodyGroups() - 1 do
                    local want = 0
                    for _, g in ipairs(m.groups) do if g[1] == i then want = g[2] end end
                    if ply:GetBodygroup(i) ~= want then ply:SetBodygroup(i, want) end
                end
            end
        elseif ply.JobForgeDrawn then
            ply.JobForgeDrawn = nil
            local base = ply:GetNWString("JobForgeBase", "")
            if base ~= "" then ply:SetModel(base) end
        end
    end
end)

local function registeredModels(files)
    local out = {}
    for _, path in ipairs(files) do
        path = string.lower(path)
        if string.match(path, "^lua/.+%.lua$") then
            local code = file.Read(path, "GAME") or file.Read(path, "WORKSHOP") or file.Read(string.sub(path, 5), "LUA") or ""
            for name, model in string.gmatch(code, "AddValidModel%s*%(%s*[\"']([^\"']*)[\"']%s*,%s*[\"']([^\"']+)[\"']") do
                model = string.gsub(string.lower(model), "[\\/]+", "/")
                out[model] = string.Trim(name)
            end
        end
    end
    return out
end

function JF.ModelName(path)
    return JF.TidyName(string.match(path, "([^/]+)%.mdl$") or path)
end

function JF.FindPlayerModels(id)
    local files = JF.MountedFiles(id)
    local registered = registeredModels(files)
    local listed, others, npcs = {}, {}, {}

    for _, path in ipairs(files) do
        path = string.lower(path)
        if JF.IsModelPath(path) and not string.find(path, "arms", 1, true) and #listed + #others + #npcs < 60 then
            local ent = ClientsideModel(path)
            if IsValid(ent) then
                local sequence = ent:LookupSequence("walk_all")
                if sequence and sequence > 0 then
                    local name = registered[path]
                    local item = {path = path, name = name and name ~= "" and name or JF.ModelName(path)}
                    local isNPC = string.find("/" .. path, "[/_%-]npcs?[/_%-%.%d]") ~= nil
                    table.insert(name and listed or isNPC and npcs or others, item)
                end
                ent:Remove()
            end
        end
    end

    local out = #listed > 0 and listed or #others > 0 and others or npcs
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end
