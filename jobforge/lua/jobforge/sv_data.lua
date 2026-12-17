local JF = JobForge

JF.Credits = JF.Credits or {}
JF.DataReady = JF.DataReady or false

local serverID = CreateConVar("jobforge_server_id", "main", FCVAR_ARCHIVE, "Unique ID for this server when several share a database")
function JF.ServerID()
    local id = string.sub(string.Trim(serverID:GetString()), 1, 32)
    return id ~= "" and id or "main"
end

local function q(value) return MySQLite.SQLStr(tostring(value)) end

local function query(text, callback)
    MySQLite.query(text, callback, function(err)
        ErrorNoHalt("[JobForge] Database error: " .. tostring(err) .. "\n")
        return true
    end)
end

local function toJSON(tbl) return util.TableToJSON(tbl) end
local function fromJSON(text) return util.JSONToTable(text, false, true) end

local lastID = 0

function JF.NextID()
    lastID = lastID + 1
    return lastID
end

function JF.SaveJob(job)
    query(string.format("REPLACE INTO jobforge_jobs(server_id, id, owner, data) VALUES(%s, %d, %s, %s)",
        q(JF.ServerID()), job.id, q(job.owner), q(toJSON(job))))
end

function JF.DeleteJobRow(id)
    query(string.format("DELETE FROM jobforge_jobs WHERE server_id = %s AND id = %d", q(JF.ServerID()), id))
end

function JF.FreeSlot()
    for i in ipairs(JF.Slots) do
        if not JF.Slots[i].job then return i end
    end
end

local function loadJobs(rows)
    for _, row in ipairs(rows or {}) do
        local id = tonumber(row.id)
        local job = fromJSON(row.data)
        lastID = math.max(lastID, id)

        if not istable(job) or not istable(job.spec) then
            ErrorNoHalt("[JobForge] Job " .. id .. " couldn't be read and was skipped.\n")
        else
            job.id, job.slot = id, nil
            for _, fid in ipairs(JF.FieldOrder) do
                if job.spec.fields[fid] == nil then job.spec.fields[fid] = JF.Fields[fid].default end
            end
            for _, ws in ipairs(JF.AddonsOf(job.spec)) do
                JF.WorkshopInfo[ws.id] = JF.WorkshopInfo[ws.id] or table.Copy(ws)
            end
            JF.Jobs[id] = job
        end
    end
end

function JF.SaveSettings()
    query(string.format("REPLACE INTO jobforge_settings(server_id, data) VALUES(%s, %s)",
        q(JF.ServerID()), q(toJSON(JF.ExportSettings()))))
end

local function loadSettings(rows)
    local saved = rows and rows[1] and fromJSON(rows[1].data)
    if istable(saved) then JF.ApplySettings(saved) end
end

function JF.LoadCredits(sid)
    query("SELECT amount FROM jobforge_credits WHERE sid = " .. q(sid), function(rows)
        local ply = player.GetBySteamID64(sid)
        if not IsValid(ply) then return end
        JF.Credits[sid] = rows and rows[1] and tonumber(rows[1].amount) or 0
        JF.SendBalances(ply)
    end)
end

function JF.AddCredits(sid, amount)
    amount = math.floor(amount)
    local ignore = MySQLite.isMySQL() and "INSERT IGNORE" or "INSERT OR IGNORE"
    query(string.format("%s INTO jobforge_credits(sid, amount) VALUES(%s, 0)", ignore, q(sid)))
    query(string.format("UPDATE jobforge_credits SET amount = amount + (%d) WHERE sid = %s", amount, q(sid)))

    local ply = player.GetBySteamID64(sid)
    if not IsValid(ply) then return end
    if JF.Credits[sid] then
        JF.Credits[sid] = JF.Credits[sid] + amount
        JF.SendBalances(ply)
    else
        JF.LoadCredits(sid)
    end
end

hook.Add("PlayerDisconnected", "JobForge.Credits", function(ply)
    JF.Credits[ply:SteamID64() or ""] = nil
end)

hook.Add("PlayerInitialSpawn", "JobForge.Credits", function(ply)
    if JF.DataReady and ply:SteamID64() then JF.LoadCredits(ply:SteamID64()) end
end)

hook.Add("DarkRPDBInitialized", "JobForge.Load", function()
    if JF.DataReady then return end

    query([[CREATE TABLE IF NOT EXISTS jobforge_jobs(
        server_id VARCHAR(32) NOT NULL, id INTEGER NOT NULL, owner VARCHAR(20) NOT NULL,
        data MEDIUMTEXT NOT NULL, PRIMARY KEY(server_id, id))]])
    query([[CREATE TABLE IF NOT EXISTS jobforge_settings(
        server_id VARCHAR(32) NOT NULL PRIMARY KEY, data MEDIUMTEXT NOT NULL)]])
    query([[CREATE TABLE IF NOT EXISTS jobforge_credits(
        sid VARCHAR(20) NOT NULL PRIMARY KEY, amount BIGINT NOT NULL)]])
    query("CREATE TABLE IF NOT EXISTS jobforge_logs(id INTEGER PRIMARY KEY " .. (MySQLite.isMySQL() and "AUTO_INCREMENT" or "AUTOINCREMENT")
        .. ", server_id VARCHAR(32) NOT NULL, time BIGINT NOT NULL, sid VARCHAR(20) NOT NULL, name VARCHAR(64) NOT NULL, action VARCHAR(20) NOT NULL, text TEXT NOT NULL)")
    query("CREATE TABLE IF NOT EXISTS jobforge_payouts(id INTEGER PRIMARY KEY " .. (MySQLite.isMySQL() and "AUTO_INCREMENT" or "AUTOINCREMENT")
        .. ", server_id VARCHAR(32) NOT NULL, sid VARCHAR(20) NOT NULL, amount BIGINT NOT NULL, currency VARCHAR(40) NOT NULL, text TEXT NOT NULL)")
    query([[CREATE TABLE IF NOT EXISTS jobforge_npcs(
        server_id VARCHAR(32) NOT NULL, map VARCHAR(100) NOT NULL, data MEDIUMTEXT NOT NULL,
        PRIMARY KEY(server_id, map))]])

    local server = q(JF.ServerID())
    query("SELECT data FROM jobforge_settings WHERE server_id = " .. server, function(settings)
        loadSettings(settings)
        query("SELECT id, data FROM jobforge_jobs WHERE server_id = " .. server .. " ORDER BY id", function(jobs)
            loadJobs(jobs)
            if table.Count(JF.Jobs) > 0 and JF.SettingValues.setup_done == nil then JF.SettingValues.setup_done = true end
            JF.DataReady = true
            JF.CheckRentals()
            JF.RefreshLoaded()
            JF.PruneLogs()
            timer.Simple(10, JF.RecheckLimits)

            for _, ply in ipairs(player.GetAll()) do
                if ply:SteamID64() then JF.LoadCredits(ply:SteamID64()) end
                JF.SendEverything(ply)
            end
            JF.LoadNPCs()
            JF.CheckForUpdates()
            print("[JobForge] Loaded " .. table.Count(JF.Jobs) .. " custom jobs.")
        end)
    end)
end)

function JF.SaveNPCs(map, npcs)
    query(string.format("REPLACE INTO jobforge_npcs(server_id, map, data) VALUES(%s, %s, %s)",
        q(JF.ServerID()), q(map), q(toJSON(npcs))))
end

function JF.FetchNPCs(map, callback)
    query(string.format("SELECT data FROM jobforge_npcs WHERE server_id = %s AND map = %s",
        q(JF.ServerID()), q(map)), function(rows)
        callback(rows and rows[1] and fromJSON(rows[1].data) or {})
    end)
end

function JF.SaveLog(sid, name, action, text)
    query(string.format("INSERT INTO jobforge_logs(server_id, time, sid, name, action, text) VALUES(%s, %d, %s, %s, %s, %s)",
        q(JF.ServerID()), os.time(), q(sid), q(string.sub(name, 1, 60)), q(action), q(text)))
end

function JF.PruneLogs()
    query(string.format("DELETE FROM jobforge_logs WHERE server_id = %s AND time < %d", q(JF.ServerID()), os.time() - JF.Get("log_days") * 86400))
end

function JF.FetchLogs(search, page, callback)
    local where = "server_id = " .. q(JF.ServerID())
    if search ~= "" then
        local like = q("%" .. search .. "%")
        where = where .. " AND (name LIKE " .. like .. " OR sid LIKE " .. like .. " OR text LIKE " .. like .. ")"
    end
    query(string.format("SELECT time, sid, name, action, text FROM jobforge_logs WHERE %s ORDER BY id DESC LIMIT 41 OFFSET %d", where, page * 40), function(rows)
        callback(rows or {})
    end)
end

function JF.SavePayout(sid, amount, currency, text)
    query(string.format("INSERT INTO jobforge_payouts(server_id, sid, amount, currency, text) VALUES(%s, %s, %d, %s, %s)",
        q(JF.ServerID()), q(sid), amount, q(currency), q(text)))
end

function JF.TakePayouts(sid, callback)
    local where = "server_id = " .. q(JF.ServerID()) .. " AND sid = " .. q(sid)
    query("SELECT id, sid, amount, currency, text FROM jobforge_payouts WHERE " .. where, function(rows)
        if not rows or #rows == 0 then return callback({}) end
        local ids = {}
        for _, row in ipairs(rows) do table.insert(ids, tostring(tonumber(row.id))) end
        query("DELETE FROM jobforge_payouts WHERE " .. where .. " AND id IN (" .. table.concat(ids, ",") .. ")", function() callback(rows) end)
    end)
end
