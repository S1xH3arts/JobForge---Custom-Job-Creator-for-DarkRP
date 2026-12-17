local JF = JobForge

util.AddNetworkString("JobForge.ToClient")
util.AddNetworkString("JobForge.ToServer")

local MAX_COMPRESSED = 16 * 1024
local MAX_UNPACKED = 64 * 1024
local NO_PERMISSION = "You don't have permission to do that."

function JF.Send(target, action, payload)
    local data = util.Compress(util.TableToJSON(payload or {}))
    net.Start("JobForge.ToClient")
        net.WriteString(action)
        net.WriteUInt(#data, 16)
        net.WriteData(data, #data)
    if target then net.Send(target) else net.Broadcast() end
end

function JF.Notify(ply, good, text)
    JF.Send(ply, "notify", {ok = good == true, text = text})
end

function JF.SendBalances(ply)
    local out = {}
    for id in pairs(JF.Currencies) do
        if JF.IsCurrencyAvailable(id) then out[id] = JF.GetBalance(ply, id) or false end
    end
    JF.Send(ply, "balances", out)
end

function JF.SendSettings(target)
    JF.Send(target, "settings", JF.ExportSettings(true))
end

local function visible(ply, job)
    if job.slot or JF.IsMember(job, ply:SteamID64()) then return true end
    if job.sale and ply.JobForgeSeesMarket then return true end
    return JF.Can(ply, "jobs") and (job.status == "pending" or ply.JobForgeSeesAll == true)
end

local function sendJob(ply, job)
    if not ply.JobForgeKnown then return end
    if visible(ply, job) then
        ply.JobForgeKnown[job.id] = true
        JF.Send(ply, "job", job)
    elseif ply.JobForgeKnown[job.id] then
        ply.JobForgeKnown[job.id] = nil
        JF.Send(ply, "remove", {id = job.id})
    end
end

function JF.BroadcastJob(job)
    for _, ply in ipairs(player.GetAll()) do sendJob(ply, job) end
end

function JF.BroadcastRemoval(id)
    for _, ply in ipairs(player.GetAll()) do
        if ply.JobForgeKnown and ply.JobForgeKnown[id] then
            ply.JobForgeKnown[id] = nil
            JF.Send(ply, "remove", {id = id})
        end
    end
end

function JF.SendEverything(ply)
    if not JF.DataReady then return end
    ply.JobForgeKnown = {}
    JF.SendSettings(ply)
    JF.Send(ply, "reset")
    for _, job in pairs(JF.Jobs) do sendJob(ply, job) end
    JF.Send(ply, "ready")
    JF.SendBalances(ply)
end

local function nearNPC(ply)
    if JF.Get("open_anywhere") or JF.IsAdmin(ply) then return true end
    for _, npc in ipairs(ents.FindByClass("jobforge_npc")) do
        if npc:GetPos():DistToSqr(ply:GetPos()) < 300 * 300 then return true end
    end
    return false
end
local FAR = "Go back to the job NPC first."

local actions = {}

local function recheck(ply)
    local total, changed = JF.RecheckLimits()
    if changed > 0 and total > 0 then
        JF.Notify(ply, false, total .. (total == 1 and " job is" or " jobs are") .. " outside the limits now. See Jobs > Outside limits.")
    end
end

function actions.create(ply, data)
    if not nearNPC(ply) then return false, FAR end
    return JF.CreateJob(ply, data.spec, data.giveTo)
end

function actions.edit(ply, data)
    if not nearNPC(ply) then return false, FAR end
    return JF.EditJob(ply, data.id, data.spec, data.staff)
end

function actions.delete(ply, data)
    if not nearNPC(ply) then return false, FAR end
    return JF.DeleteJob(ply, data.id)
end

function actions.renew(ply, data)
    if not nearNPC(ply) then return false, FAR end
    return JF.RenewJob(ply, data.id)
end

function actions.toggle(ply, data) return JF.ToggleJob(ply, data.id, data.off) end
function actions.become(ply, data) return JF.BecomeJob(ply, data.id) end
function actions.status(ply, data) return JF.SetStatus(ply, data.id, data.status, data.reason) end
function actions.transfer(ply, data) return JF.TransferJob(ply, data.id, data.sid) end
function actions.renttime(ply, data) return JF.SetRentTime(ply, data.id, data.days) end
function actions.exempt(ply, data) return JF.SetExempt(ply, data.id, data.exempt) end
function actions.ban(ply, data) return JF.BanAddons(ply, data.id) end

function actions.sell(ply, data)
    if not nearNPC(ply) then return false, FAR end
    return JF.SellJob(ply, data.id, data.price)
end
function actions.buy(ply, data)
    if not nearNPC(ply) then return false, FAR end
    return JF.BuyJob(ply, data.id, data.price)
end
function actions.unsell(ply, data) return JF.UnsellJob(ply, data.id) end
function actions.invite(ply, data) return JF.InviteFriend(ply, data.id, data.sid) end
function actions.answer(ply, data) return JF.AnswerInvite(ply, data.id, data.accept) end

function actions.market(ply)
    if not ply.JobForgeSeesMarket then
        ply.JobForgeSeesMarket = true
        for _, job in pairs(JF.Jobs) do
            if job.sale and not (ply.JobForgeKnown or {})[job.id] then sendJob(ply, job) end
        end
    end
    return "later"
end

function actions.alljobs(ply)
    if not JF.Can(ply, "jobs") then return false, NO_PERMISSION end
    if not ply.JobForgeSeesAll then
        ply.JobForgeSeesAll = true
        for _, job in pairs(JF.Jobs) do
            if not (ply.JobForgeKnown or {})[job.id] then sendJob(ply, job) end
        end
    end
    return "later"
end

function actions.npc(ply, data)
    if data.what == "add" then return JF.AddNPC(ply) end
    return JF.RemoveNPC(ply)
end

function actions.settings(ply, data)
    if not JF.Can(ply, "settings") then return false, NO_PERMISSION end
    if not istable(data.values) then return false, "Nothing to save." end

    local skipped, changed = nil, {}
    for key, value in pairs(data.values) do
        local def = JF.SettingDefs[key]
        local clean = JF.CleanSetting(key, value)
        if def and def.super and not ply:IsSuperAdmin() then clean = nil end
        if clean ~= nil then
            JF.SettingValues[key] = clean
            table.insert(changed, def.label)
        elseif def then
            skipped = def.label
        end
    end
    JF.SettingsChanged()
    JF.SaveSettings()
    JF.SendSettings()
    if data.values.npc_model then JF.RespawnNPCs() end
    JF.CheckSales()
    JF.UpdatePayouts()
    JF.CheckRentals()
    recheck(ply)
    JF.RefreshLoaded()
    for _, other in ipairs(player.GetAll()) do JF.SendBalances(other) end
    if #changed > 0 then JF.Log("staff", ply, "changed settings: " .. table.concat(changed, ", ")) end
    if skipped then return false, "Saved, except for \"" .. skipped .. "\"." end
    return true, "Settings saved."
end

function actions.reset(ply)
    if not ply:IsSuperAdmin() then return false, NO_PERMISSION end
    JF.ResetSettings()
    JF.SettingValues.setup_done = true
    JF.CheckSales()
    JF.UpdatePayouts()
    JF.SaveSettings()
    JF.SendSettings()
    JF.RespawnNPCs()
    JF.CheckRentals()
    recheck(ply)
    JF.RefreshLoaded()
    JF.Log("staff", ply, "reset every setting")
    return true, "Everything is back to the defaults."
end

function actions.rank(ply, data)
    if not ply:IsSuperAdmin() then return false, "Only superadmins can change ranks." end
    local name = JF.CleanRankName(data.name)
    if not name then return false, "That isn't a valid rank name." end
    if table.Count(JF.Ranks) >= 100 and not JF.Ranks[name] then return false, "There are too many ranks." end

    JF.Ranks[name] = data.rank and JF.CleanRank(data.rank) or nil
    JF.SaveSettings()
    JF.SendSettings()
    recheck(ply)
    JF.Log("staff", ply, (data.rank and "changed the rank " or "removed the rank ") .. name)
    return true, "Ranks saved."
end

function actions.catalog(ply, data)
    if not JF.Can(ply, "catalog") then return false, NO_PERMISSION end
    local kind = data.kind
    local overrides = isstring(kind) and JF.Catalog[kind]
    if not overrides or not istable(data.items) or #data.items > 300 then return false, "That couldn't be saved." end

    local exists = {}
    if kind == "weapons" then
        for _, w in ipairs(JF.GetAllWeapons()) do exists[w.class] = true end
    elseif kind == "categories" then
        for _, c in ipairs(JF.GetWeaponCategories()) do exists[c.name] = true end
    else
        for _, m in ipairs(JF.GetAllModels()) do exists[m.path] = true end
    end

    local count = 0
    for _, item in ipairs(data.items) do
        local clean = JF.CleanCatalogItem(kind, item)
        if clean and isstring(item.id) and exists[item.id] then
            overrides[item.id] = clean
            count = count + 1
        end
    end
    JF.ClearCatalogs()
    JF.SaveSettings()
    JF.SendSettings()
    recheck(ply)
    if count > 0 then JF.Log("staff", ply, "changed " .. count .. " " .. (kind == "categories" and "weapon category rules" or kind)) end
    return true, kind == "models" and "Models saved." or "Weapons saved."
end

function actions.workshop(ply, data)
    local id = JF.WorkshopID(data.id)
    if not id then return false, "Paste a Workshop link or ID." end
    if (ply.JobForgeNextLookup or 0) > CurTime() then return false, "Wait a few seconds before checking another addon." end
    ply.JobForgeNextLookup = CurTime() + 3

    JF.CheckAddon(ply, id, function(info, problem)
        if info then
            JF.Send(ply, "workshop", {id = info.id, title = info.title, size = info.size, updated = info.updated})
        else
            JF.Send(ply, "reply", {action = "workshop", ok = false, text = problem})
        end
    end)
    return "later"
end

function actions.logs(ply, data)
    if not JF.Can(ply, "logs") then return false, NO_PERMISSION end
    local search = isstring(data.search) and utf8.len(data.search) and string.Trim(string.sub(data.search, 1, 60)) or ""
    local page = tonumber(data.page) or 0
    if page ~= page then page = 0 end
    page = math.Clamp(math.floor(page), 0, 100000)
    JF.FetchLogs(search, page, function(rows)
        if not IsValid(ply) then return end
        local more = #rows > 40
        if more then table.remove(rows) end
        JF.Send(ply, "logs", {rows = rows, page = page, more = more})
    end)
    return "later"
end

function actions.discord(ply)
    if not JF.Can(ply, "settings") then return false, NO_PERMISSION end
    if JF.Get("webhook") == "" then return false, "Save a webhook link first." end
    JF.Discord("test", ply:Nick(), "", "sent a test message. It works!", function(ok, problem)
        if IsValid(ply) then JF.Send(ply, "reply", {action = "discord", ok = ok, text = ok and "Sent. Check your Discord channel." or problem}) end
    end)
    return "later"
end

function actions.credits(ply, data)
    if not JF.Can(ply, "credits") then return false, NO_PERMISSION end
    return JF.GiveCredits(data.sid, data.amount, ply)
end

function JF.GiveCredits(sid, amount, by)
    if isstring(sid) and string.StartWith(sid, "STEAM_") then sid = util.SteamIDTo64(sid) end
    amount = tonumber(amount)
    if not JF.IsSteamID64(sid) then return false, "That isn't a valid SteamID." end
    if not amount or amount ~= amount or math.abs(amount) > 1000000000 or math.floor(amount) == 0 then
        return false, "Enter an amount."
    end
    if not JF.DataReady then return false, "The database isn't ready yet." end

    amount = math.floor(amount)
    JF.AddCredits(sid, amount)
    local ply = player.GetBySteamID64(sid)
    JF.Log("staff", by, "gave " .. string.Comma(amount) .. " credits to " .. (IsValid(ply) and ply:Nick() or sid))
    if IsValid(ply) then JF.Notify(ply, true, "JobForge credits: " .. (amount > 0 and "+" or "") .. string.Comma(amount)) end
    return true, "Credits updated."
end

local HEAVY = {create = 2, edit = 2, delete = 2, toggle = 3, sell = 3, unsell = 3, buy = 1, become = 1, invite = 2, renew = 1}

net.Receive("JobForge.ToServer", function(_, ply)
    local now = CurTime()
    if (ply.JobForgeWindow or 0) < now then ply.JobForgeWindow, ply.JobForgeCount = now + 5, 0 end
    ply.JobForgeCount = ply.JobForgeCount + 1
    if ply.JobForgeCount > 40 then return end

    local action = net.ReadString()

    if action == "sync" then
        if (ply.JobForgeNextSync or 0) > CurTime() then return end
        ply.JobForgeNextSync = CurTime() + 20
        JF.SendEverything(ply)
        if JF.DataReady then
            JF.WarnRentals(ply)
            JF.RecheckOwner(ply)
            JF.RemindOwner(ply)
            JF.CollectPayouts(ply)
            JF.UpdatePayouts(ply)
            if ply:IsSuperAdmin() and not JF.Get("setup_done") then
                JF.Notify(ply, true, "JobForge isn't set up yet. Type " .. JF.Get("admin_command") .. " to start.")
            end
        end
        return
    end

    if action == "mounted" then
        if game.IsDedicated() or (ply.JobForgeNextMounted or 0) > CurTime() then return end
        ply.JobForgeNextMounted = CurTime() + 1
        for _, other in ipairs(player.GetAll()) do
            if JF.JobOf(other) then JF.ApplyLook(other) end
        end
        return
    end

    local handler = actions[action]
    if not handler then return end

    local function reply(ok, text) JF.Send(ply, "reply", {action = action, ok = ok == true, text = text}) end

    if (ply.JobForgeNextAction or 0) > CurTime() then return reply(false, "Slow down a little.") end
    ply.JobForgeNextAction = CurTime() + 0.3
    if HEAVY[action] then
        if (ply.JobForgeNextHeavy or 0) > CurTime() then return reply(false, "Slow down a little.") end
        ply.JobForgeNextHeavy = CurTime() + HEAVY[action]
    end
    if not JF.DataReady then return reply(false, "Jobs are still loading. Try again in a moment.") end

    local size = net.ReadUInt(16)
    if size == 0 or size > MAX_COMPRESSED then return reply(false, "That was too much data.") end
    local text = util.Decompress(net.ReadData(size), MAX_UNPACKED)
    local data = text and util.JSONToTable(text, false, true)
    if not istable(data) then return reply(false, "That couldn't be read.") end

    local ok, message = handler(ply, data)
    if ok ~= "later" then
        reply(ok, message)
        JF.SendBalances(ply)
    end
end)

function JF.OpenMenu(ply, admin)
    if admin then
        if not JF.IsAdmin(ply) then return JF.Notify(ply, false, NO_PERMISSION) end
        JF.SendBalances(ply)
        return JF.Send(ply, "open", {admin = true})
    end
    if not JF.Get("enabled") and not JF.IsAdmin(ply) then
        return JF.Notify(ply, false, "Custom jobs are closed right now.")
    end
    JF.SendBalances(ply)
    if JF.DataReady then JF.RecheckOwner(ply) end
    JF.Send(ply, "open")
end

hook.Add("PlayerSay", "JobForge.Open", function(ply, text)
    text = string.lower(string.Trim(text))
    if text == string.lower(JF.Get("admin_command")) then
        JF.OpenMenu(ply, true)
        return ""
    end
    if text ~= string.lower(JF.Get("chat_command")) then return end
    if JF.Get("open_anywhere") or JF.IsAdmin(ply) or JF.HasInvite(ply) then
        JF.OpenMenu(ply)
    else
        JF.Notify(ply, false, "Find the job NPC to design your own job.")
    end
    return ""
end)

concommand.Add("jobforge_givecredits", function(ply, _, args)
    if IsValid(ply) then return end
    local _, message = JF.GiveCredits(args[1], args[2], nil)
    print("[JobForge] " .. message)
end)
