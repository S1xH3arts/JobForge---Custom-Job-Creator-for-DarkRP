local JF = JobForge
local UI = JF.UI
local S = UI.S

local function countJobs(filter)
    local n = 0
    for _, job in pairs(JF.Jobs) do if filter(job) then n = n + 1 end end
    return n
end
local function isWaiting(job) return job.status == "pending" end

function JF.OpenAdmin()
    local me, tabs = LocalPlayer(), {{"overview", "Overview"}}
    if me:IsSuperAdmin() and not JF.Get("setup_done") then table.insert(tabs, 1, {"setup", "First-time setup"}) end
    if JF.Can(me, "jobs") then table.insert(tabs, {"jobs", "Jobs", function() return countJobs(isWaiting) end}) end
    if JF.Can(me, "catalog") then
        table.insert(tabs, {"weapons", "Weapons"})
        table.insert(tabs, {"models", "Models"})
    end
    if me:IsSuperAdmin() then table.insert(tabs, {"ranks", "Ranks"}) end
    if JF.Can(me, "credits") then table.insert(tabs, {"credits", "Credits"}) end
    if JF.Can(me, "logs") then table.insert(tabs, {"logs", "Logs"}) end
    if JF.Can(me, "settings") then table.insert(tabs, {"settings", "Settings"}) end

    UI.Window("admin", "Admin panel", tabs, function(side)
        UI.Button(side, "Player menu", nil, function() JF.OpenUI("player") end):Dock(BOTTOM)
    end)
    if JF.Can(me, "jobs") and not JF.SeesAll then
        JF.SeesAll = true
        JF.Request("alljobs", {})
    end
end

concommand.Add("jobforge_admin", function()
    if JF.IsAdmin(LocalPlayer()) then
        JF.OpenAdmin()
    else
        UI.Note("You don't have permission to do that.", NOTIFY_ERROR, 4)
    end
end)

local function jobRow(parent, job)
    local spec, status, left = job.spec, JF.StatusInfo(job), JF.DaysLeft(job)
    local color, nameColor = Color(spec.color[1], spec.color[2], spec.color[3]), UI.Readable(spec.color)
    local detail = (job.issues and (#job.issues .. (#job.issues == 1 and " change" or " changes") .. " needed  |  ") or "") .. job.ownerName .. "  |  " .. JF.Format((JF.Price(spec)), job.currency) .. (left and ("  |  " .. left .. " days left") or "")
        .. (#JF.AddonsOf(spec) > 0 and "  |  Workshop model" or "")

    local row = vgui.Create("DButton", parent)
    row:SetText("")
    row:SetTall(S(58))
    row:Dock(TOP)
    row:DockMargin(0, 0, S(8), S(6))
    row:DockPadding(0, S(9), S(150), S(9))
    function row:Paint(w, h)
        draw.RoundedBox(S(8), 0, 0, w, h, UI.Mix(UI.Panel, UI.Raised, UI.Hover(self)))
        draw.RoundedBoxEx(S(8), 0, 0, S(5), h, color, true, false, true, false)
        draw.SimpleText(UI.Fit(spec.name, "JobForge.B18", w - S(420)), "JobForge.B18", S(20), S(20), nameColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(UI.Fit(detail, "JobForge.14", w - S(420)), "JobForge.14", S(20), S(40), UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        UI.Pill(status[1], status[2], w - S(14), S(8), true)
        UI.Text(job.slot and "In use" or "Not in use", "JobForge.14", w - S(14), S(43), UI.Muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
    function row:DoClick() JF.Window:Go("job", job.id) end

    if job.status == "pending" then
        UI.Button(row, "Approve", "main", function() JF.Request("status", {id = job.id, status = "active"}) end):Dock(RIGHT)
    end
    return row
end

local filters = {
    {"All", function() return true end},
    {"Waiting", isWaiting},
    {"Active", function(job) return job.status == "active" and not job.expired and not job.off end},
    {"Outside limits", function(job) return job.issues ~= nil end},
    {"For sale", function(job) return job.sale ~= nil end},
    {"Turned down", function(job) return job.status == "rejected" end},
    {"Disabled", function(job) return job.status == "disabled" end},
    {"Turned off", function(job) return job.status == "active" and job.off end},
    {"Run out", function(job) return job.status == "active" and job.expired end},
}
local MAX_ROWS = 100
local jobSearch, jobFilter = "", 1

JF.Pages.overview = {refresh = true, build = function(body)
    UI.PageTop(body, "Overview", JF.Get("enabled") and "JobForge is open for players" or "JobForge is closed for players")

    local loaded, owners, seen = 0, 0, {}
    for _, slot in ipairs(JF.Slots) do if slot.job then loaded = loaded + 1 end end
    for _, job in pairs(JF.Jobs) do
        if not seen[job.owner] then seen[job.owner], owners = true, owners + 1 end
    end
    local staff = JF.Can(LocalPlayer(), "jobs")

    local stats = {{"Jobs in use", tostring(loaded), UI.Cream, "max " .. #JF.Slots .. " at once"}}
    if staff then
        table.insert(stats, 1, {"Custom jobs", tostring(table.Count(JF.Jobs)), UI.Cream})
        table.insert(stats, {"Job owners", tostring(owners), UI.Cream})
        table.insert(stats, {"Outside the limits", tostring(countJobs(function(job) return job.issues ~= nil end)), UI.Warn})
        table.insert(stats, {"Waiting for approval", tostring(countJobs(isWaiting)), UI.Warn})
    end
    local grid = UI.Grid(body, 165, 12)
    for _, stat in ipairs(stats) do
        local tile = vgui.Create("DPanel", grid)
        tile:SetTall(S(100))
        function tile:Paint(w, h)
            draw.RoundedBox(S(10), 0, 0, w, h, UI.Panel)
            draw.SimpleText(stat[2], "JobForge.B32", S(16), S(36), stat[3], TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            UI.Text(stat[1], "JobForge.14", S(16), S(64), UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            if stat[4] then UI.Text(stat[4], "JobForge.14", S(16), S(82), UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
        end
    end
    if not staff then return end

    UI.Label(body, "Waiting for you", "B20"):DockMargin(0, S(22), 0, S(8))
    local waiting = {}
    for _, job in pairs(JF.Jobs) do if isWaiting(job) then table.insert(waiting, job) end end
    table.sort(waiting, function(a, b) return a.id < b.id end)
    if #waiting == 0 then UI.Label(body, "Nothing to approve right now.", "18", UI.Muted) return end
    local scroll = UI.Scroll(body)
    for i, job in ipairs(waiting) do if i <= MAX_ROWS then jobRow(scroll, job) end end
end}

JF.Pages.jobs = {refresh = false, build = function(body)
    UI.PageTop(body, "Jobs", "Click a job to manage it", "Create for a player", function() JF.Window:Go("wizard", nil, true) end)

    local scroll
    local function fill()
        scroll:Clear()
        local jobs, words = {}, string.lower(jobSearch)
        for _, job in pairs(JF.Jobs) do
            if filters[jobFilter][2](job) and (words == "" or string.find(string.lower(job.spec.name .. " " .. job.ownerName .. " " .. job.owner), words, 1, true)) then
                table.insert(jobs, job)
            end
        end
        table.sort(jobs, function(a, b)
            if isWaiting(a) ~= isWaiting(b) then return isWaiting(a) end
            return a.id > b.id
        end)
        for i = 1, math.min(#jobs, MAX_ROWS) do jobRow(scroll, jobs[i]) end
        if #jobs == 0 then UI.Label(scroll, "Nothing found.", "18", UI.Muted) end
        if #jobs > MAX_ROWS then UI.Label(scroll, (#jobs - MAX_ROWS) .. " more. Search to find them.", "16", UI.Muted) end
    end

    local search = UI.Entry(body, jobSearch, "Search by job, owner or SteamID", function(text)
        jobSearch = text
        fill()
    end)
    search:Dock(TOP)
    search:DockMargin(0, 0, S(8), S(8))

    local bar = vgui.Create("DPanel", body)
    bar:SetTall(S(32))
    bar:Dock(TOP)
    bar:DockMargin(0, 0, 0, S(12))
    bar:SetPaintBackground(false)
    for i, filter in ipairs(filters) do
        local chip = vgui.Create("DButton", bar)
        chip:SetText("")
        surface.SetFont("JobForge.16")
        chip:SetWide((surface.GetTextSize(JF.L(filter[1]))) + S(26))
        chip:Dock(LEFT)
        chip:DockMargin(0, 0, S(6), 0)
        function chip:Paint(w, h)
            local on = jobFilter == i
            draw.RoundedBox(S(8), 0, 0, w, h, on and UI.Ember or UI.Mix(UI.Panel, UI.Raised, UI.Hover(self)))
            UI.Text(filter[1], "JobForge.16", w / 2, h / 2, on and UI.Ink or UI.Muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        function chip:DoClick()
            jobFilter = i
            fill()
        end
    end

    scroll = UI.Scroll(body)
    fill()
    JF.Window.Update = fill
end}

JF.Pages.job = {refresh = true, tab = "jobs", build = function(body, id)
    local job = JF.Jobs[id]
    if not job then return JF.Window:Go("jobs") end
    local spec, status = job.spec, JF.StatusInfo(job)
    UI.PageTop(body, spec.name, job.ownerName .. "  (" .. job.owner .. ")", "Edit for free", function() JF.Window:Go("wizard", job) end)

    local right = vgui.Create("DPanel", body)
    right:SetWide(S(290))
    right:Dock(RIGHT)
    right:DockMargin(S(20), 0, 0, 0)
    right:DockPadding(S(10), S(14), S(10), S(14))
    local color = Color(spec.color[1], spec.color[2], spec.color[3])
    function right:Paint(w, h)
        draw.RoundedBox(S(10), 0, 0, w, h, UI.Mix(UI.Side, color, 0.18))
        draw.RoundedBoxEx(S(10), 0, 0, w, S(6), color, true, true, false, false)
    end
    local view = UI.Model(right)
    view:Dock(FILL)
    view:Show(spec.models[1])

    local function actionRow(buttons)
        local line = vgui.Create("DPanel", body)
        line:SetTall(S(40))
        line:Dock(BOTTOM)
        line:DockMargin(0, S(8), 0, 0)
        line:SetPaintBackground(false)
        for _, b in ipairs(buttons) do
            local button = UI.Button(line, b[1], b[2], b[3])
            button:Dock(LEFT)
            button:DockMargin(0, 0, S(8), 0)
        end
    end
    local function setStatus(new, question, help, yes)
        return function()
            UI.Confirm(question, help, yes, "danger", function(reason)
                JF.Request("status", {id = id, status = new, reason = reason})
            end, "Reason (optional)")
        end
    end

    local first, second = {}, {}
    if job.status ~= "active" then
        table.insert(first, {job.status == "pending" and "Approve" or "Enable", "main", function() JF.Request("status", {id = id, status = "active"}) end})
    end
    if job.status == "pending" then
        table.insert(first, {"Turn down", nil, setStatus("rejected", "Turn down \"" .. spec.name .. "\"?", "The owner keeps it and can edit it or delete it.", "Turn down")})
    elseif job.status == "active" then
        table.insert(first, {"Disable", nil, setStatus("disabled", "Disable \"" .. spec.name .. "\"?", "Anyone in this job gets moved out of it.", "Disable")})
    end
    table.insert(first, {"Change owner", nil, function()
        UI.Confirm("Move \"" .. spec.name .. "\" to someone else?", "Enter the new owner's SteamID.", "Move", "main", function(text)
            text = string.Trim(text)
            if string.StartWith(text, "STEAM_") then text = util.SteamIDTo64(text) end
            JF.Request("transfer", {id = id, sid = text})
        end, "SteamID")
    end})
    if JF.Get("rent_on") then
        table.insert(first, {"Set time left", nil, function()
            UI.Confirm("How long should \"" .. spec.name .. "\" last?", "Days from now. 0 means it never runs out.", "Set", "main", function(text)
                JF.Request("renttime", {id = id, days = tonumber(text)})
            end, "Days")
        end})
    end
    if job.issues or job.exempt then
        table.insert(second, {job.exempt and "Apply limits" or "Ignore limits", nil, function()
            JF.Request("exempt", {id = id, exempt = not job.exempt})
        end})
    end
    if #JF.AddonsOf(spec) > 0 then
        table.insert(second, {"Workshop page", nil, function()
            for _, ws in ipairs(JF.AddonsOf(spec)) do steamworks.ViewFile(ws.id) end
        end})
        table.insert(second, {"Ban addon", "danger", function()
            UI.Confirm("Ban this Workshop addon?", "Every job using it gets disabled, and nobody can import it again.", "Ban", "danger", function()
                JF.Request("ban", {id = id})
            end)
        end})
    end
    table.insert(second, {"Delete", "danger", function() JF.ConfirmDelete(job) end})
    actionRow(second)
    actionRow(first)

    local scroll = UI.Scroll(body)
    local function fact(label, value, valueColor)
        local row = vgui.Create("DPanel", scroll)
        row:SetTall(S(36))
        row:Dock(TOP)
        row:DockMargin(0, 0, S(8), 0)
        function row:Paint(w, h)
            surface.SetDrawColor(UI.Panel)
            surface.DrawRect(0, h - 1, w, 1)
            UI.Text(label, "JobForge.16", 0, h / 2, UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(UI.Fit(value, "JobForge.16", w - S(200)), "JobForge.16", S(190), h / 2, valueColor or UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
    end
    fact("Status", status[1] .. (job.reason and (": " .. job.reason) or ""), status[2])
    for i, issue in ipairs(job.issues or {}) do fact(i == 1 and "Outside the limits" or "", issue, UI.Warn) end
    if job.exempt then fact("Limits", "Don't apply to this job") end
    fact("Description", spec.description ~= "" and string.gsub(spec.description, "\n", " ") or "None")
    if job.sale then fact("For sale for", JF.Format(job.sale.price, job.sale.currency), UI.Ember) end
    if job.boughtFor then fact("Bought from a player for", JF.Format(job.boughtFor, job.currency)) end
    fact("Worth", JF.Format((JF.Price(spec)), job.currency))
    fact("Paid so far", JF.Format(job.paid, job.currency))
    if JF.Get("rent_on") then
        local left = JF.DaysLeft(job)
        fact("Time left", job.permanent and "Never runs out" or left and (left .. " days") or "Run out")
    end
    for _, fid in ipairs(JF.FieldOrder) do
        local def, value = JF.Fields[fid], spec.fields[fid]
        if value ~= def.default then fact(def.label, def.type == "bool" and "Yes" or tostring(value)) end
    end
    local names = {}
    for _, class in ipairs(spec.weapons) do
        local weapon = JF.GetWeapon(class)
        table.insert(names, weapon and language.GetPhrase(weapon.name) or class)
    end
    fact("Weapons", #names > 0 and table.concat(names, ", ") or "None")
    for _, ws in ipairs(JF.AddonsOf(spec)) do fact("Workshop addon", ws.title .. "  (" .. math.ceil(ws.size / 1048576) .. " MB)") end
    names = {}
    for _, m in ipairs(spec.members) do table.insert(names, m.name) end
    fact("Shared with", #names > 0 and table.concat(names, ", ") or "Nobody")
    fact("Bought", os.date("%d %b %Y", job.created or 0))
end}

local groupButtons = {
    ["HUD and payouts"] = function(page, changes)
        local function get(key) if changes[key] ~= nil then return changes[key] end return JF.Get(key) end
        UI.Label(page, "Only shown while jobs are bought with JobForge credits. The timer shows while holding C, and needs payouts switched on below. Players can hide the box with jobforge_hud 0.", "16", UI.Muted):DockMargin(0, 0, 0, S(8))
        local preview = vgui.Create("DPanel", page)
        preview:SetTall(S(200))
        preview:Dock(TOP)
        function preview:Paint(w, h)
            local sw, sh = h * ScrW() / ScrH(), h
            local scale = sh / 1080
            draw.RoundedBox(S(4), 0, 0, sw, sh, UI.Line)
            draw.RoundedBox(0, S(2), S(2), sw - S(4), sh - S(4), Color(96, 112, 120))
            UI.Text("Preview", "JobForge.14", sw / 2, sh / 2, UI.Cream, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            if not get("hud_on") then return end
            local size = math.Clamp(get("hud_size"), 60, 160) / 100
            local bw, bh = 170 * size * scale, 40 * size * scale
            local x, y = JF.HUDPosition(get("hud_place"), get("hud_x") * scale, get("hud_y") * scale, bw, bh, sw, sh)
            draw.RoundedBox(0, x, y, bw, bh, UI.Ember)
        end
    end,
    NPC = function(page)
        UI.Button(page, "Place an NPC where I'm looking", nil, function() JF.Request("npc", {what = "add"}) end):Dock(TOP)
        local remove = UI.Button(page, "Remove the NPC I'm looking at", "danger", function() JF.Request("npc", {what = "remove"}) end)
        remove:Dock(TOP)
        remove:DockMargin(0, S(8), 0, 0)
    end,
    Discord = function(page)
        UI.Label(page, "In Discord: channel settings, Integrations, Webhooks, Copy Webhook URL. Save it here, then send a test.", "16", UI.Muted):DockMargin(0, 0, 0, S(8))
        UI.Button(page, "Send a test message", nil, function() JF.Request("discord", {}) end):Dock(TOP)
        if JF.Secrets and JF.Secrets.webhook and LocalPlayer():IsSuperAdmin() then
            local remove = UI.Button(page, "Remove the webhook", "danger", function() JF.Request("settings", {values = {webhook = ""}}) end)
            remove:Dock(TOP)
            remove:DockMargin(0, S(8), 0, 0)
        end
    end,
    General = function(page)
        if not LocalPlayer():IsSuperAdmin() then return end
        local again = UI.Button(page, "Run the first-time setup again", nil, function() JF.Window:Go("setup") end)
        again:Dock(TOP)
        again:DockMargin(0, 0, 0, S(8))
        UI.Button(page, "Reset everything to the defaults", "danger", function()
            UI.Confirm("Reset every setting?", "Prices, weapons, models, ranks and Discord go back to the defaults. Jobs and credits stay.", "Reset", "danger", function()
                JF.Request("reset", {})
            end)
        end):Dock(TOP)
    end,
}

local function settingRow(parent, key, changes)
    local def = JF.SettingDefs[key]
    local value = changes[key]
    if value == nil then value = JF.Get(key) end

    if def.type == "bool" then
        UI.Toggle(parent, def.label, value, function(on) changes[key] = on end)
        return
    end

    local locked = def.super and not LocalPlayer():IsSuperAdmin()
    local row = vgui.Create("DPanel", parent)
    row:SetTall(S(48))
    row:Dock(TOP)
    row:DockMargin(0, 0, 0, S(8))
    row:DockPadding(0, S(4), S(4), S(4))
    local wide = def.type == "text" and 330 or def.type == "choice" and 300 or 140
    function row:Paint(w, h)
        draw.RoundedBox(S(6), 0, 0, w, h, UI.Panel)
        UI.Text(UI.Fit(def.label, "JobForge.18", w - S(wide + 30)), "JobForge.18", S(12), h / 2, UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        if locked then UI.Text("Superadmins only", "JobForge.16", w - S(14), h / 2, UI.Muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER) end
    end
    if locked then return end

    if def.type == "text" then
        local hint = def.secret and (JF.Secrets and JF.Secrets[key] and "Saved. Paste a new one to replace it" or "Not set") or ""
        local entry = UI.Entry(row, def.secret and (changes[key] or "") or value, hint, function(text) changes[key] = string.Trim(text) end)
        entry:SetWide(S(wide))
        entry:Dock(RIGHT)
    elseif def.type == "number" then
        local entry = UI.Entry(row, tostring(value), "", function(text) changes[key] = tonumber(text) end)
        entry:SetNumeric(true)
        entry:SetWide(S(wide))
        entry:Dock(RIGHT)
    elseif def.type == "color" then
        local color = value
        local button = vgui.Create("DButton", row)
        button:SetText("")
        button:SetWide(S(wide))
        button:Dock(RIGHT)
        function button:Paint(w, h) draw.RoundedBox(S(6), 0, 0, w, h, Color(color[1], color[2], color[3])) end
        function button:DoClick()
            local box, close = UI.Dialog(def.label, nil, S(460), S(340))
            local picked = color
            local mixer = vgui.Create("DColorMixer", box)
            mixer:SetTall(S(200))
            mixer:Dock(TOP)
            mixer:SetPalette(false)
            mixer:SetAlphaBar(false)
            mixer:SetWangs(true)
            mixer:SetColor(Color(color[1], color[2], color[3]))
            function mixer:ValueChanged(c) picked = {math.floor(c.r), math.floor(c.g), math.floor(c.b)} end
            UI.DialogButtons(box, close, "Set", "main", function()
                color, changes[key] = picked, picked
                close()
            end)
        end
    else
        local box = vgui.Create("DComboBox", row)
        box:SetWide(S(wide))
        box:Dock(RIGHT)
        box:SetFont("JobForge.18")
        box:SetTextColor(UI.Cream)
        box:SetSortItems(true)
        function box:Paint(w, h) draw.RoundedBox(S(6), 0, 0, w, h, UI.Raised) end
        for id, option in pairs(def.options()) do
            box:AddChoice(option.name .. ((key ~= "currency" or JF.IsCurrencyAvailable(id)) and "" or " (not installed)"), id, value == id)
        end
        function box:OnSelect(_, _, id) changes[key] = id end
    end
end

JF.Pages.settings = {refresh = false, build = function(body)
    local changes = {}
    UI.PageTop(body, "Settings", "Changes apply when you press Save settings")

    local save = UI.Button(body, "Save settings", "main", function()
        if next(changes) == nil then
            UI.Note("Nothing has changed.", NOTIFY_HINT, 3)
            return
        end
        JF.Request("settings", {values = changes})
    end)
    save:Dock(BOTTOM)
    save:DockMargin(0, S(12), 0, 0)

    local groups, byName = {}, {}
    for _, key in ipairs(JF.SettingOrder) do
        local name = JF.SettingDefs[key].group
        if not byName[name] then
            byName[name] = {name = name, keys = {}}
            table.insert(groups, byName[name])
        end
        if not JF.SettingDefs[key].hidden then table.insert(byName[name].keys, key) end
    end

    local menu = vgui.Create("DPanel", body)
    menu:SetWide(S(170))
    menu:Dock(LEFT)
    menu:DockMargin(0, 0, S(16), 0)
    menu:SetPaintBackground(false)
    local list = UI.Scroll(menu)
    local scroll = UI.Scroll(body)
    scroll:GetCanvas():DockPadding(0, 0, S(8), 0)

    local current
    local function show(group)
        current = group
        JF.LastSettingsGroup = group.name
        scroll:Clear()
        UI.Heading(scroll, group.name)
        local function extras()
            if not groupButtons[group.name] then return end
            local extra = vgui.Create("DPanel", scroll)
            extra:SetTall(S(group.name == "HUD and payouts" and 260 or 120))
            extra:Dock(TOP)
            extra:SetPaintBackground(false)
            groupButtons[group.name](extra, changes)
        end
        if group.name == "HUD and payouts" then extras() end
        for _, key in ipairs(group.keys) do settingRow(scroll, key, changes) end
        if group.name ~= "HUD and payouts" then extras() end
    end

    for _, group in ipairs(groups) do
        local tab = vgui.Create("DButton", list)
        tab:SetText("")
        tab:SetTall(S(36))
        tab:Dock(TOP)
        tab:DockMargin(0, 0, S(6), S(2))
        function tab:Paint(w, h)
            local on = current == group
            if on or self:IsHovered() then draw.RoundedBox(S(6), 0, 0, w, h, on and UI.Raised or UI.Panel) end
            UI.Text(group.name, "JobForge.18", S(10), h / 2, on and UI.Cream or UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        function tab:DoClick() show(group) end
    end
    show(byName[JF.LastSettingsGroup or ""] or groups[1])
end}

local setupSteps = {
    {"Money", "How do players pay for jobs? You can change all of this later in Settings.", {"currency", "base_price", "edit_price", "max_jobs", "pay_on"}},
    {"Rules", "What are players allowed to do?", {"approval", "ws_on", "ws_approval", "ws_max_mb", "market_on", "rent_on"}},
    {"Look", "Make the menu match your server.", {"menu_title", "theme", "accent", "blur"}},
    {"NPC", "Players talk to an NPC to open the menu. Look at the floor where you want it, open this panel again, and press the button.", {"open_anywhere"}},
}

JF.Pages.setup = {refresh = false, build = function(body)
    local changes, step = {}, 1
    UI.PageTop(body, "First-time setup", "Four quick steps and JobForge is ready for your players")

    local bar = vgui.Create("DPanel", body)
    bar:SetTall(S(44))
    bar:Dock(TOP)
    bar:DockMargin(0, 0, 0, S(12))
    function bar:Paint(w, h)
        local each = w / #setupSteps
        for i, s in ipairs(setupSteps) do
            UI.Text(i .. "  " .. s[1], i == step and "JobForge.B18" or "JobForge.18", (i - 1) * each + S(2), h / 2 - S(4), i == step and UI.Cream or UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.RoundedBox(S(2), (i - 1) * each, h - S(4), each - S(8), S(4), i <= step and UI.Ember or UI.Line)
        end
    end

    local buttons = vgui.Create("DPanel", body)
    buttons:SetTall(S(40))
    buttons:Dock(BOTTOM)
    buttons:DockMargin(0, S(12), 0, 0)
    buttons:SetPaintBackground(false)

    local page = UI.Scroll(body)
    page:GetCanvas():DockPadding(0, 0, S(8), 0)

    local function finish()
        changes.setup_done = true
        JF.SettingUp = true
        JF.Request("settings", {values = changes})
    end

    local back, forward
    local function show(i)
        step = i
        page:Clear()
        UI.Heading(page, setupSteps[i][1], setupSteps[i][2])
        if setupSteps[i][1] == "NPC" then
            local place = UI.Button(page, "Place an NPC where I'm looking", "main", function() JF.Request("npc", {what = "add"}) end)
            place:Dock(TOP)
            place:DockMargin(0, 0, 0, S(12))
        end
        for _, key in ipairs(setupSteps[i][3]) do settingRow(page, key, changes) end
        back:SetEnabled(i > 1)
        forward.Text = i < #setupSteps and "Next" or "Finish"
    end

    forward = UI.Button(buttons, "Finish", "main", function()
        if step < #setupSteps then show(step + 1) else finish() end
    end)
    forward:Dock(RIGHT)
    back = UI.Button(buttons, "Back", nil, function() show(step - 1) end)
    back:Dock(RIGHT)
    back:DockMargin(0, 0, S(8), 0)
    UI.Button(buttons, "Skip setup", nil, function()
        changes = {}
        finish()
    end):Dock(LEFT)
    show(1)
end}

hook.Add("JobForgeReply", "JobForge.Setup", function(action, ok)
    if action ~= "settings" or not JF.SettingUp then return end
    JF.SettingUp = nil
    if ok and IsValid(JF.Window) and JF.Window.Kind == "admin" then JF.OpenAdmin() end
end)

local function rankSummary(rank)
    local parts, perms = {}, {}
    for _, perk in ipairs(JF.Perks) do
        if rank[perk[1]] then table.insert(parts, perk[2] .. ": " .. rank[perk[1]]) end
    end
    for _, perm in ipairs(JF.Perms) do
        if rank.perms[perm[1]] then table.insert(perms, perm[2]) end
    end
    if #perms > 0 then table.insert(parts, 1, "Staff: " .. table.concat(perms, ", ")) end
    return #parts > 0 and table.concat(parts, "  |  ") or "Nothing set"
end

JF.Pages.ranks = {refresh = true, build = function(body)
    UI.PageTop(body, "Ranks", "Give ranks perks and higher limits, or let them help run JobForge. Superadmins can do everything.")

    local line = vgui.Create("DPanel", body)
    line:SetTall(S(40))
    line:Dock(TOP)
    line:DockMargin(0, 0, S(8), S(10))
    line:SetPaintBackground(false)
    local entry = UI.Entry(line, "", "Rank name, like vip")
    local add = UI.Button(line, "Add rank", "main", function()
        local name = JF.CleanRankName(entry:GetText())
        if not name then
            UI.Note("That isn't a valid rank name.", NOTIFY_ERROR, 4)
            return
        end
        JF.Window:Go("rank", name)
    end)
    add:Dock(RIGHT)
    add:DockMargin(S(8), 0, 0, 0)
    entry:Dock(FILL)

    local names = {}
    for name in pairs(JF.Ranks) do table.insert(names, name) end
    table.sort(names)
    local scroll = UI.Scroll(body)
    for _, name in ipairs(names) do
        local summary = rankSummary(JF.Ranks[name])
        local row = vgui.Create("DPanel", scroll)
        row:SetTall(S(60))
        row:Dock(TOP)
        row:DockMargin(0, 0, S(8), S(6))
        row:DockPadding(0, S(10), S(10), S(10))
        function row:Paint(w, h)
            draw.RoundedBox(S(6), 0, 0, w, h, UI.Panel)
            draw.SimpleText(name, "JobForge.B18", S(14), h * 0.33, UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            UI.Text(UI.Fit(summary, "JobForge.16", w - S(130)), "JobForge.16", S(14), h * 0.7, UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        UI.Button(row, "Edit", nil, function() JF.Window:Go("rank", name) end):Dock(RIGHT)
    end
end}

JF.Pages.rank = {refresh = false, tab = "ranks", build = function(body, name)
    local rank = table.Copy(JF.Ranks[name] or {perms = {}})
    UI.PageTop(body, name, "Leave a box empty to use the normal setting.")

    local buttons = vgui.Create("DPanel", body)
    buttons:SetTall(S(40))
    buttons:Dock(BOTTOM)
    buttons:DockMargin(0, S(12), 0, 0)
    buttons:SetPaintBackground(false)
    UI.Button(buttons, "Save rank", "main", function()
        JF.Request("rank", {name = name, rank = rank})
        JF.Window:Go("ranks")
    end):Dock(LEFT)
    local back = UI.Button(buttons, "Back", nil, function() JF.Window:Go("ranks") end)
    back:Dock(LEFT)
    back:DockMargin(S(8), 0, 0, 0)
    if JF.Ranks[name] then
        UI.Button(buttons, "Remove rank", "danger", function()
            JF.Request("rank", {name = name, rank = false})
            JF.Window:Go("ranks")
        end):Dock(RIGHT)
    end

    local scroll = UI.Scroll(body)
    scroll:GetCanvas():DockPadding(0, 0, S(8), 0)
    UI.Heading(scroll, "Perks")
    for _, perk in ipairs(JF.Perks) do
        local row = vgui.Create("DPanel", scroll)
        row:SetTall(S(48))
        row:Dock(TOP)
        row:DockMargin(0, 0, 0, S(8))
        row:DockPadding(0, S(4), S(4), S(4))
        function row:Paint(w, h)
            draw.RoundedBox(S(6), 0, 0, w, h, UI.Panel)
            UI.Text(perk[2], "JobForge.18", S(12), h / 2, UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        local entry = UI.Entry(row, rank[perk[1]] and tostring(rank[perk[1]]) or "", "Normal", function(text) rank[perk[1]] = tonumber(text) end)
        entry:SetNumeric(true)
        entry:SetWide(S(140))
        entry:Dock(RIGHT)
    end
    UI.Heading(scroll, "Staff permissions", "Job staff also skip approval and weapon rules.")
    for _, perm in ipairs(JF.Perms) do
        UI.Toggle(scroll, perm[2], rank.perms[perm[1]], function(on) rank.perms[perm[1]] = on or nil end)
    end
end}

local kindColors = {created = UI.Good, rent = UI.Good, deleted = UI.Bad, waiting = UI.Warn, edited = UI.Cream, staff = UI.Muted}
local logView

JF.Pages.logs = {refresh = false, build = function(body)
    local view = {page = 0, search = ""}
    logView = view
    UI.PageTop(body, "Logs", "Click a line to copy it")

    local function load() JF.Request("logs", {search = view.search, page = view.page}) end

    local line = vgui.Create("DPanel", body)
    line:SetTall(S(40))
    line:Dock(TOP)
    line:DockMargin(0, 0, S(8), S(8))
    line:SetPaintBackground(false)
    local entry = UI.Entry(line, "", "Player, SteamID or job name")
    local search = UI.Button(line, "Search", "main", function()
        view.search, view.page = entry:GetText(), 0
        load()
    end)
    search:Dock(RIGHT)
    search:DockMargin(S(8), 0, 0, 0)
    entry:Dock(FILL)

    local buttons = vgui.Create("DPanel", body)
    buttons:SetTall(S(40))
    buttons:Dock(BOTTOM)
    buttons:DockMargin(0, S(8), 0, 0)
    buttons:SetPaintBackground(false)
    view.newer = UI.Button(buttons, "Newer", nil, function() view.page = view.page - 1 load() end)
    view.newer:Dock(LEFT)
    view.older = UI.Button(buttons, "Older", nil, function() view.page = view.page + 1 load() end)
    view.older:Dock(LEFT)
    view.older:DockMargin(S(8), 0, 0, 0)
    view.newer:SetEnabled(false)
    view.older:SetEnabled(false)

    view.scroll = UI.Scroll(body)
    load()
end}

hook.Add("JobForgeLogs", "JobForge.Logs", function(data)
    local view = logView
    if not view or not IsValid(view.scroll) then return end
    view.page = data.page
    view.newer:SetEnabled(data.page > 0)
    view.older:SetEnabled(data.more == true)
    view.scroll:Clear()
    if #data.rows == 0 then UI.Label(view.scroll, "Nothing found.", "18", UI.Muted) end

    for _, log in ipairs(data.rows) do
        local when = os.date("%d %b %H:%M", tonumber(log.time) or 0)
        local row = vgui.Create("DButton", view.scroll)
        row:SetText("")
        row:SetTall(S(34))
        row:Dock(TOP)
        row:DockMargin(0, 0, S(8), S(3))
        function row:Paint(w, h)
            draw.RoundedBox(S(4), 0, 0, w, h, self:IsHovered() and UI.Raised or UI.Panel)
            draw.RoundedBox(S(2), 0, 0, S(4), h, kindColors[log.action] or UI.Muted)
            draw.SimpleText(when, "JobForge.16", S(14), h / 2, UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(UI.Fit(log.name .. " " .. log.text, "JobForge.16", w - S(150)), "JobForge.16", S(126), h / 2, UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        function row:DoClick()
            SetClipboardText(when .. "  " .. log.name .. " (" .. log.sid .. ") " .. log.text)
            UI.Note("Copied.", NOTIFY_GENERIC, 2)
        end
    end
end)

local modeNames = {
    {"everyone", "Everyone"},
    {"only", "Only these ranks and players (whitelist)"},
    {"except", "Everyone except these (blacklist)"},
    {"nobody", "Nobody"},
}

local function ruleText(rule, isWeapon)
    local mode = rule and rule.mode
    if not mode then return isWeapon and "Uses category" or "Everyone" end
    if mode == "only" then return "Whitelist" end
    if mode == "except" then return "Blacklist" end
    return mode == "nobody" and "Nobody" or "Everyone"
end

local function ruleDialog(title, rule, isWeapon, onSave)
    local mode, who = rule.mode, rule.who or ""
    if not mode and not isWeapon then mode = "everyone" end
    local box, close = UI.Dialog("Who can use " .. title .. "?", "JobForge admins can always use everything.", S(560), S(isWeapon and 470 or 420))

    local function option(id, text)
        local row = vgui.Create("DButton", box)
        row:SetText("")
        row:SetTall(S(42))
        row:Dock(TOP)
        row:DockMargin(0, 0, 0, S(6))
        function row:Paint(w, h)
            local on = mode == id
            draw.RoundedBox(S(6), 0, 0, w, h, (on or self:IsHovered()) and UI.Raised or UI.Panel)
            if on then draw.RoundedBoxEx(S(6), 0, 0, S(5), h, UI.Ember, true, false, true, false) end
            UI.Text(text, "JobForge.18", S(16), h / 2, on and UI.Cream or UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        function row:DoClick() mode = id end
    end
    if isWeapon then option(nil, "Same as its category") end
    for _, m in ipairs(modeNames) do option(m[1], m[2]) end

    UI.Label(box, "Ranks or SteamIDs, separated by commas", "16", UI.Muted):DockMargin(0, S(4), 0, S(4))
    UI.Entry(box, who, "vip, donator, STEAM_0:1:12345", function(text) who = text end):Dock(TOP)

    UI.DialogButtons(box, close, "Set", "main", function()
        if (mode == "only" or mode == "except") and string.Trim(who) == "" then
            UI.Note("Add at least one rank or SteamID.", NOTIFY_ERROR, 4)
            return
        end
        close()
        onSave(mode, who)
    end)
end

JF.Pages.categories = {refresh = false, tab = "weapons", build = function(body)
    UI.Button(body, "Back to weapons", nil, function() JF.Window:Go("weapons") end):Dock(BOTTOM)
    UI.PageTop(body, "Weapon categories", "A weapon's own rule beats its category. Changes here save straight away.")
    local holder = vgui.Create("DPanel", body)
    holder:Dock(FILL)
    holder:DockMargin(0, 0, 0, S(12))
    holder:SetPaintBackground(false)
    local scroll = UI.Scroll(holder)
    UI.Search(holder, scroll, "Search")

    for _, category in ipairs(JF.GetWeaponCategories()) do
        local rule = table.Copy(JF.Catalog.categories[category.name] or {})
        local title = language.GetPhrase(category.name)
        local row = vgui.Create("DPanel", scroll)
        row:SetTall(S(48))
        row:Dock(TOP)
        row:DockMargin(0, 0, S(8), S(6))
        row:DockPadding(0, S(4), S(4), S(4))
        row.SearchName = string.lower(title)
        function row:Paint(w, h)
            draw.RoundedBox(S(6), 0, 0, w, h, UI.Panel)
            UI.Text(UI.Fit(title .. "  (" .. category.count .. ")", "JobForge.18", w - S(200)), "JobForge.18", S(12), h / 2, UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        local access
        access = UI.Button(row, ruleText(rule), nil, function()
            ruleDialog(title, rule, false, function(mode, who)
                rule.mode, rule.who = mode, who
                access.Text = ruleText(rule)
                JF.Request("catalog", {kind = "categories", items = {{id = category.name, mode = mode, who = who}}})
            end)
        end)
        access:SetWide(S(150))
        access:Dock(RIGHT)
    end
end}

local function catalogPage(kind, title, help, source, key)
    return {refresh = false, build = function(body)
        local changes = {}

        local save = UI.Button(body, "Save", "main", function()
            local items = {}
            for id, item in pairs(changes) do table.insert(items, {id = id, on = item.on, price = item.price, mode = item.mode, who = item.who}) end
            if #items == 0 then
                UI.Note("Nothing has changed.", NOTIFY_HINT, 3)
                return
            elseif #items > 300 then
                UI.Note("Save up to 300 changes at a time.", NOTIFY_ERROR, 4)
                return
            end
            JF.Request("catalog", {kind = kind, items = items})
        end)
        save:Dock(BOTTOM)
        save:DockMargin(0, S(12), 0, 0)

        if kind == "weapons" then
            local rules = UI.Button(body, "Category rules", nil, function() JF.Window:Go("categories") end)
            rules:Dock(BOTTOM)
            rules:DockMargin(0, S(8), 0, 0)
        end
        UI.PageTop(body, title, help)
        local holder = vgui.Create("DPanel", body)
        holder:Dock(FILL)
        holder:SetPaintBackground(false)
        local scroll = UI.Scroll(holder)
        UI.Search(holder, scroll, "Search")

        for _, item in ipairs(source()) do
            local id = item[key]
            local name = language.GetPhrase(item.name)
            local state = {on = item.on, price = item.price, mode = item.mode, who = item.who}
            local detail = item.category and (language.GetPhrase(item.category) .. "  |  " .. id) or id

            local row = vgui.Create("DPanel", scroll)
            row:SetTall(S(48))
            row:Dock(TOP)
            row:DockMargin(0, 0, S(8), S(6))
            row:DockPadding(0, S(4), S(4), S(4))
            row.SearchName = string.lower(name .. " " .. detail)
            function row:Paint(w, h)
                draw.RoundedBox(S(6), 0, 0, w, h, UI.Panel)
                UI.Text(UI.Fit(name, "JobForge.18", w - S(400)), "JobForge.18", S(12), h * 0.34, state.on and UI.Cream or UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                UI.Text(UI.Fit(detail, "JobForge.16", w - S(400)), "JobForge.16", S(12), h * 0.72, UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end

            local toggle = UI.Toggle(row, "", state.on, function(on)
                state.on = on
                changes[id] = state
            end)
            toggle:SetWide(S(80))
            toggle:Dock(RIGHT)
            toggle:DockMargin(0, 0, 0, 0)

            local price = UI.Entry(row, tostring(state.price), "Price", function(text)
                if not tonumber(text) then return end
                state.price = tonumber(text)
                changes[id] = state
            end)
            price:SetNumeric(true)
            price:SetWide(S(130))
            price:Dock(RIGHT)

            if kind == "weapons" then
                local access
                access = UI.Button(row, ruleText(state, true), nil, function()
                    ruleDialog(name, state, true, function(mode, who)
                        state.mode, state.who = mode, who
                        access.Text = ruleText(state, true)
                        changes[id] = state
                    end)
                end)
                access:SetWide(S(150))
                access:Dock(RIGHT)
                access:DockMargin(0, 0, S(6), 0)
            end
        end
    end}
end

JF.Pages.weapons = catalogPage("weapons", "Weapons", "What players can add to a job. Owners of jobs with a weapon you remove are told.", JF.GetAllWeapons, "class")
JF.Pages.models = catalogPage("models", "Models", "What players can look like. Owners of jobs with a model you remove are told.", JF.GetAllModels, "path")

JF.Pages.credits = {refresh = false, build = function(body)
    UI.PageTop(body, "Credits", "For when the currency is JobForge credits. Use a minus number to take some away.")

    local sid, amount = UI.Entry(body, "", "SteamID"), UI.Entry(body, "", "Amount")
    for _, entry in ipairs({sid, amount}) do
        entry:Dock(TOP)
        entry:DockMargin(0, 0, 0, S(8))
    end
    local give = UI.Button(body, "Give credits", "main", function()
        JF.Request("credits", {sid = string.Trim(sid:GetText()), amount = tonumber(amount:GetText())})
    end)
    give:Dock(TOP)

    UI.Heading(body, "Online players", "Click one to fill in their SteamID.")
    local scroll = UI.Scroll(body)
    for _, ply in ipairs(player.GetHumans()) do
        local id = ply:SteamID64()
        local button = UI.Button(scroll, ply:Nick(), nil, function() sid:SetText(id) end)
        button:Dock(TOP)
        button:DockMargin(0, 0, S(8), S(6))
    end
end}
