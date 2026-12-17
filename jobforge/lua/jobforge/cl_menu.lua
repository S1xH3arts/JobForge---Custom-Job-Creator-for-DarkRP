local JF = JobForge
local UI = JF.UI
local S = UI.S

JF.Pages = {}

local statusInfo = {
    active   = {"Active", UI.Good},
    pending  = {"Waiting for approval", UI.Warn},
    rejected = {"Turned down", UI.Bad},
    disabled = {"Disabled", UI.Bad},
    expired  = {"Run out", UI.Bad},
    off      = {"Turned off", UI.Muted},
    issues   = {"Needs changes", UI.Warn},
    sale     = {"For sale", UI.Ember},
    overdue  = {"Blocked until changed", UI.Bad},
}

function JF.StatusInfo(job)
    local state = job.status
    if state == "active" then state = job.expired and "expired" or job.sale and "sale" or job.overdue and "overdue" or job.off and "off" or job.issues and "issues" or "active" end
    return statusInfo[state] or statusInfo.disabled
end

function JF.DaysLeft(job)
    if not JF.Get("rent_on") or not job.expires or job.permanent or job.expired then return nil end
    return math.max(0, math.ceil((job.expires - os.time()) / 86400))
end

local function mySid() return LocalPlayer():SteamID64() end

function JF.RefundText(job)
    local back = job.paid
    if job.approved then
        if JF.Get("rent_on") and job.expires and not job.permanent then
            back = math.min(job.paid, (job.lastPaid or job.paid) * math.max(0, job.expires - os.time()) / (JF.Get("rent_days") * 86400))
        end
        back = math.floor(back * JF.Get("refund") / 100)
    end
    return (back > 0 and (JF.Format(back, job.currency) .. " will be refunded to the owner.") or "There is no refund.") .. " This can't be undone."
end

function JF.ConfirmDelete(job)
    UI.Confirm("Delete \"" .. job.spec.name .. "\"?", JF.RefundText(job), "Delete", "danger", function()
        JF.Request("delete", {id = job.id})
    end)
end

local function balanceText()
    local _, id = JF.GetCurrency()
    if not JF.IsCurrencyAvailable(id) then return "" end
    local balance = JF.GetBalance(LocalPlayer(), id)
    return balance and JF.Format(balance, id) or "Loading..."
end

local function playerBottom(side)
    local balance = vgui.Create("DPanel", side)
    balance:SetTall(S(64))
    balance:Dock(BOTTOM)
    function balance:Paint(w, h)
        draw.RoundedBox(S(8), 0, 0, w, h, UI.Panel)
        UI.Text("You have", "JobForge.14", S(14), S(20), UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        UI.Text(UI.Fit(balanceText(), "JobForge.B20", w - S(28)), "JobForge.B20", S(14), S(42), UI.Ember, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local language = UI.Button(side, JF.Languages[JF.CurrentLanguage()].name, nil, function(self)
        local order, now = JF.LanguageOrder, 1
        for i, code in ipairs(order) do if code == JF.CurrentLanguage() then now = i end end
        local code = order[now % #order + 1]
        JF.SetLanguage(code)
        self.Text = JF.Languages[code].name
        timer.Simple(0, function()
            if IsValid(JF.Window) and JF.Window.Page ~= "wizard" then JF.Window:Go(JF.Window.Page) end
        end)
    end)
    language:Dock(BOTTOM)
    language:DockMargin(0, 0, 0, S(8))

    if JF.IsAdmin(LocalPlayer()) then
        local admin = UI.Button(side, "Admin panel", nil, function() JF.OpenUI("admin") end)
        admin:Dock(BOTTOM)
        admin:DockMargin(0, 0, 0, S(8))
    end
end

function JF.OpenUI(kind)
    if kind == "admin" and JF.IsAdmin(LocalPlayer()) then return JF.OpenAdmin() end
    local tabs = {{"mine", "My jobs"}, {"shared", "Shared with me", function() return #JF.OpenInvites() end}}
    if JF.Get("market_on") then table.insert(tabs, {"market", "Marketplace"}) end
    UI.Window("player", "Custom jobs", tabs, playerBottom)
end

hook.Add("JobForgeChanged", "JobForge.Window", function()
    local window = JF.Window
    if IsValid(window) and window.Update then return window.Update() end
    if IsValid(window) and window.Refreshes then window:Go(window.Page, unpack(window.Args)) end
end)

local function jobCard(grid, job)
    local spec, mine = job.spec, job.owner == mySid()
    local status, left = JF.StatusInfo(job), JF.DaysLeft(job)
    local color, nameColor = Color(spec.color[1], spec.color[2], spec.color[3]), UI.Readable(spec.color)

    local card = vgui.Create("DPanel", grid)
    local rows = 1
    card:SetTall(S(mine and JF.Get("market_on") and 444 or 410))
    card:DockPadding(S(12), S(12), S(12), S(12))

    local facts = {}
    table.insert(facts, (spec.fields.health or 100) .. " HP")
    if (spec.fields.armor or 0) > 0 then table.insert(facts, spec.fields.armor .. " armor") end
    if #spec.weapons > 0 then table.insert(facts, #spec.weapons .. (#spec.weapons == 1 and " weapon" or " weapons")) end
    if #spec.members > 0 then table.insert(facts, "shared with " .. #spec.members) end
    local line = JF.Format(spec.fields.salary or 0, "darkrp") .. "  |  " .. table.concat(facts, "  |  ")
    local note = job.sale and ("For sale for " .. JF.Format(job.sale.price, job.sale.currency)) or mine and job.issues and job.issues[1] or job.reason and ("Reason: " .. job.reason) or not mine and ("By " .. job.ownerName) or string.gsub(spec.description, "\n", " ")

    function card:Paint(w, h)
        draw.RoundedBox(S(10), 0, 0, w, h, UI.Panel)
        draw.RoundedBoxEx(S(10), 0, 0, w, S(220), UI.Mix(UI.Side, color, 0.18), true, true, false, false)
        draw.RoundedBox(0, 0, S(220), w, S(3), color)
        UI.Pill(status[1], status[2], S(12), S(12))
        if left then UI.Pill(left .. " days left", UI.Cream, w - S(12), S(12), true) end
        draw.SimpleText(UI.Fit(spec.name, "JobForge.B24", w - S(28)), "JobForge.B24", S(14), S(246), nameColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(UI.Fit(line, "JobForge.14", w - S(28)), "JobForge.14", S(14), S(271), UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(UI.Fit(note, "JobForge.14", w - S(28)), "JobForge.14", S(14), S(291), mine and job.issues and UI.Warn or UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local view = UI.Model(card)
    view:SetTall(S(206))
    view:Dock(TOP)
    view:Show(spec.models[1])

    local second = vgui.Create("DPanel", card)
    second:SetTall(S(38))
    second:Dock(BOTTOM)
    second:SetPaintBackground(false)
    local function small(text, kind, click)
        UI.Button(second, text, kind, click).Font = "JobForge.B14"
    end
    function second:PerformLayout(w)
        local buttons, gap = self:GetChildren(), S(6)
        local perRow = #buttons > 4 and 3 or math.max(1, #buttons)
        local each = (w - gap * (perRow - 1)) / perRow
        for i, b in ipairs(buttons) do
            b:SetPos(((i - 1) % perRow) * (each + gap), math.floor((i - 1) / perRow) * S(38))
            b:SetSize(each, rows > 1 and S(33) or S(38))
        end
    end

    local slot = JF.Slots[job.slot or 0]
    local playing = slot and LocalPlayer():Team() == slot.team
    local function renew()
        UI.Confirm("Renew \"" .. spec.name .. "\"?", JF.Format(JF.RenewPrice(job, LocalPlayer()), job.currency) .. " for " .. JF.Get("rent_days") .. " more days.", "Renew", "main", function()
            JF.Request("renew", {id = job.id})
        end)
    end

    local main
    if job.expired and mine then
        main = UI.Button(card, "Renew", "main", renew)
    elseif job.sale and mine then
        main = UI.Button(card, "Take off the market", nil, function() JF.Request("unsell", {id = job.id}) end)
    elseif job.overdue and mine then
        main = UI.Button(card, "Fix it", "main", function() JF.Window:Go("wizard", job) end)
    elseif job.off and mine and job.status == "active" then
        main = UI.Button(card, "Turn on", "main", function() JF.Request("toggle", {id = job.id, off = false}) end)
    elseif playing then
        main = UI.Button(card, "You're in this job", nil, function() end)
        main:SetEnabled(false)
    else
        main = UI.Button(card, "Become", "main", function()
            JF.Request("become", {id = job.id})
            JF.Window:Remove()
        end)
        main:SetEnabled(JF.CanUse(LocalPlayer(), job))
    end
    main:Dock(BOTTOM)
    main:DockMargin(0, 0, 0, S(6))

    if mine and not job.sale then
        if job.status ~= "disabled" then small("Edit", nil, function() JF.Window:Go("wizard", job) end) end
        if left then small("Renew", nil, renew) end
        if job.status == "active" and not job.off and not job.expired then
            small("Turn off", nil, function()
                UI.Confirm("Turn off \"" .. spec.name .. "\"?", "Everyone in this job goes back to the server's default job. You can turn it on again any time.", "Turn off", "main", function()
                    JF.Request("toggle", {id = job.id, off = true})
                end)
            end)
        end
        if JF.Get("market_on") and job.status == "active" and not job.expired then
            small("Sell", nil, function() JF.SellDialog(job) end)
        end
        small("Delete", "danger", function() JF.ConfirmDelete(job) end)
        if #second:GetChildren() > 4 then
            rows = 2
            second:SetTall(S(72))
        end
    end
end

local function listPage(title, help, filter, empty, canCreate, extra)
    return {refresh = true, build = function(body)
        local function create() JF.Window:Go("wizard") end
        UI.PageTop(body, title, help(), canCreate and "New job", create)

        if not JF.Synced then
            UI.Label(body, "Jobs are still loading...", "18", UI.Muted)
            return
        end

        if extra then extra(body) end

        local jobs = {}
        for _, job in pairs(JF.Jobs) do if filter(job) then table.insert(jobs, job) end end
        table.sort(jobs, function(a, b) return a.id < b.id end)

        if #jobs == 0 then
            UI.Empty(body, empty)
            return
        end

        local scroll = UI.Scroll(body)
        local grid = UI.Grid(scroll, 280, 14)
        grid:DockMargin(0, 0, S(8), 0)
        for _, job in ipairs(jobs) do jobCard(grid, job) end
    end}
end

JF.Pages.mine = listPage("My jobs", function()
    local n = 0
    for _, job in pairs(JF.Jobs) do if job.owner == mySid() then n = n + 1 end end
    return n .. " of " .. JF.Limit(LocalPlayer(), "max_jobs") .. " used"
end, function(job) return job.owner == mySid() end, "You don't have a job yet. Press New job to design one.", true)

JF.Pages.shared = listPage("Shared with me", function() return "Jobs friends have added you to" end, function(job)
    return job.owner ~= mySid() and JF.IsMember(job, mySid())
end, "Nobody has shared a job with you yet.", false, function(body) JF.InviteRows(body) end)
