local JF = JobForge

function JF.Request(action, payload)
    local data = util.Compress(util.TableToJSON(payload))
    net.Start("JobForge.ToServer")
        net.WriteString(action)
        net.WriteUInt(#data, 16)
        net.WriteData(data, #data)
    net.SendToServer()
end

local function changed() hook.Run("JobForgeChanged") end

local handlers = {}

function handlers.open(data) JF.OpenUI(data.admin and "admin" or "player") end
function handlers.balances(data)
    JF.Balances = data
    JF.RefreshHUD()
end
function handlers.payout(data) JF.SetPayout(tonumber(data.left)) end
function handlers.notify(data)
    notification.AddLegacy(JF.L(data.text), data.ok and NOTIFY_GENERIC or NOTIFY_ERROR, 8)
    surface.PlaySound(data.ok and "buttons/button14.wav" or "buttons/button10.wav")
end
function handlers.invite(data) hook.Run("JobForgeInvite", data) end
function handlers.uninvite(data)
    JF.Invites[data.id] = nil
    hook.Run("JobForgeChanged")
end
function handlers.logs(data) hook.Run("JobForgeLogs", data) end

function handlers.settings(data)
    JF.ApplySettings(data)
    changed()
end

function handlers.reset()
    for id, job in pairs(JF.Jobs) do
        JF.EmptySlot(job.slot)
        JF.Jobs[id] = nil
    end
end

function handlers.workshop(info)
    JF.WorkshopInfo[info.id] = info
    hook.Run("JobForgeWorkshop", info)
end

function handlers.job(job)
    for _, ws in ipairs(JF.AddonsOf(job.spec)) do JF.WorkshopInfo[ws.id] = JF.WorkshopInfo[ws.id] or ws end
    local old = JF.Jobs[job.id]
    if old and old.slot ~= job.slot then JF.EmptySlot(old.slot) end
    JF.Jobs[job.id] = job
    if job.slot then JF.FillSlot(job) end
    if JF.Synced then changed() end
end

function handlers.remove(data)
    local job = JF.Jobs[data.id]
    if not job then return end
    JF.EmptySlot(job.slot)
    JF.Jobs[data.id] = nil
    changed()
end

local function restorePreferredModels()
    if not DarkRP.setPreferredJobModel or not sql.TableExists("darkrp_playermodels") then return end
    for _, job in pairs(JF.Jobs) do
        local slot = JF.Slots[job.slot]
        if slot and #job.spec.models > 1 and JF.IsMember(job, LocalPlayer():SteamID64()) then
            local model = sql.QueryValue("SELECT model FROM darkrp_playermodels WHERE server = " .. sql.SQLStr(game.GetIPAddress())
                .. " AND jobcmd = " .. sql.SQLStr(RPExtraTeams[slot.team].command))
            if model and table.HasValue(RPExtraTeams[slot.team].model, model) then
                DarkRP.setPreferredJobModel(slot.team, model)
            end
        end
    end
end

function handlers.ready()
    JF.Synced = true
    JF.HideUnused()
    JF.RefreshHUD()
    restorePreferredModels()
    changed()
end

function handlers.reply(data)
    if data.text then notification.AddLegacy(JF.L(data.text), data.ok and NOTIFY_GENERIC or NOTIFY_ERROR, 6) end
    surface.PlaySound(data.ok and "buttons/button14.wav" or "buttons/button10.wav")
    hook.Run("JobForgeReply", data.action, data.ok)
end

net.Receive("JobForge.ToClient", function()
    local action = net.ReadString()
    local size = net.ReadUInt(16)
    local data = util.JSONToTable(util.Decompress(net.ReadData(size)), false, true) or {}
    if handlers[action] then handlers[action](data) end
end)

hook.Add("InitPostEntity", "JobForge.Sync", function()
    net.Start("JobForge.ToServer")
        net.WriteString("sync")
    net.SendToServer()
end)
