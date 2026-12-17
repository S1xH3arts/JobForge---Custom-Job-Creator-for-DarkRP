local JF = JobForge
local UI = JF.UI
local S = UI.S

JF.Invites = {}

function JF.OpenInvites()
    local out = {}
    for id, invite in pairs(JF.Invites) do
        if invite.ends > CurTime() then table.insert(out, invite) else JF.Invites[id] = nil end
    end
    return out
end

hook.Add("JobForgeInvite", "JobForge.Invites", function(invite)
    invite.ends = CurTime() + invite.time
    JF.Invites[invite.id] = invite
    hook.Run("JobForgeChanged")
end)

function JF.InviteRows(body)
    for _, invite in ipairs(JF.OpenInvites()) do
        local row = vgui.Create("DPanel", body)
        row:SetTall(S(64))
        row:Dock(TOP)
        row:DockMargin(0, 0, S(8), S(8))
        row:DockPadding(0, S(12), S(12), S(12))
        local price = JF.Format(invite.price, invite.currency)
        function row:Paint(w, h)
            draw.RoundedBox(S(8), 0, 0, w, h, UI.Panel)
            draw.RoundedBoxEx(S(8), 0, 0, S(5), h, UI.Ember, true, false, true, false)
            draw.SimpleText(UI.Fit(invite.name, "JobForge.B18", w - S(330)), "JobForge.B18", S(20), S(22), UI.Readable(invite.color), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            UI.Text(UI.Fit(invite.owner .. " invited you. It costs you " .. price .. ".", "JobForge.16", w - S(330)), "JobForge.16", S(20), S(44), UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        local function answer(accept)
            JF.Invites[invite.id] = nil
            JF.Request("answer", {id = invite.id, accept = accept})
            row:Remove()
        end
        UI.Button(row, "Accept", "main", function()
            UI.Confirm("Join \"" .. invite.name .. "\"?", "You pay " .. price .. ". " .. invite.owner .. " owns the job and can remove you or sell it later. " .. (JF.Get("friend_refund") > 0 and ("You'd get " .. JF.Format(math.floor(invite.price * JF.Get("friend_refund") / 100), invite.currency) .. " back.") or "There's no refund."), "Pay and join", "main", function() answer(true) end)
        end):Dock(RIGHT)
        local no = UI.Button(row, "No thanks", nil, function() answer(false) end)
        no:Dock(RIGHT)
        no:DockMargin(0, 0, S(8), 0)
    end
end

function JF.SellDialog(job)
    local fixed, low, high, currency = JF.SalePrice(job)
    local warning = "While it's for sale nobody can use it, you included. When it sells, the friends on it are removed. "
    if fixed then
        UI.Confirm("Sell \"" .. job.spec.name .. "\" for " .. JF.Format(fixed, currency) .. "?", warning, "Put up for sale", "main", function()
            JF.Request("sell", {id = job.id})
        end)
    else
        UI.Confirm("Sell \"" .. job.spec.name .. "\"?", warning .. "Price: " .. JF.Format(low, currency) .. " to " .. JF.Format(high, currency) .. ".", "Put up for sale", "main", function(text)
            JF.Request("sell", {id = job.id, price = tonumber(text)})
        end, "Your price")
    end
end

local function contents(job)
    local spec, out, names = job.spec, {}, {}
    for _, class in ipairs(spec.weapons) do
        local weapon = JF.GetWeapon(class)
        table.insert(names, weapon and language.GetPhrase(weapon.name) or class)
    end
    table.insert(out, {"Weapons", #names > 0 and table.concat(names, ", ") or "None"})
    for _, id in ipairs(JF.FieldOrder) do
        local def, value = JF.Fields[id], spec.fields[id]
        if id == "salary" then
            table.insert(out, {def.label, JF.Format(value, "darkrp")})
        elseif value ~= def.default then
            table.insert(out, {def.label, def.type == "bool" and "Yes" or tostring(value)})
        end
    end
    names = {}
    for _, m in ipairs(spec.models) do table.insert(names, m.ws and m.ws.title or JF.ModelName(m.path)) end
    table.insert(out, {"Player models", table.concat(names, ", ")})
    local left = JF.DaysLeft(job)
    if left then table.insert(out, {"Time left", left .. " days"}) end
    return out
end

local function buyDialog(job)
    local price = JF.Format(job.sale.price, job.sale.currency)
    local lines = contents(job)
    local box, close = UI.Dialog("Buy \"" .. job.spec.name .. "\" for " .. price .. "?", "From " .. job.ownerName .. ". You become the owner and can change anything about it.", S(520), S(190 + #lines * 30))
    for _, line in ipairs(lines) do
        local row = vgui.Create("DPanel", box)
        row:SetTall(S(30))
        row:Dock(TOP)
        function row:Paint(w, h)
            UI.Text(line[1], "JobForge.16", 0, h / 2, UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            UI.Text(UI.Fit(line[2], "JobForge.16", w - S(180)), "JobForge.16", S(180), h / 2, UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
    end
    UI.DialogButtons(box, close, "Buy for " .. price, "main", function()
        close()
        JF.Request("buy", {id = job.id, price = job.sale.price})
    end)
end

local function saleCard(grid, job)
    local spec, mine = job.spec, job.owner == LocalPlayer():SteamID64()
    local color, nameColor = Color(spec.color[1], spec.color[2], spec.color[3]), UI.Readable(spec.color)
    local price, left = JF.Format(job.sale.price, job.sale.currency), JF.DaysLeft(job)
    local facts = (spec.fields.health or 100) .. " HP  |  " .. #spec.weapons .. (#spec.weapons == 1 and " weapon" or " weapons")
        .. (#JF.AddonsOf(spec) > 0 and "  |  Workshop model" or "")

    local card = vgui.Create("DPanel", grid)
    card:SetTall(S(390))
    card:DockPadding(S(12), S(12), S(12), S(12))
    function card:Paint(w, h)
        draw.RoundedBox(S(10), 0, 0, w, h, UI.Panel)
        draw.RoundedBoxEx(S(10), 0, 0, w, S(220), UI.Mix(UI.Side, color, 0.18), true, true, false, false)
        draw.RoundedBox(0, 0, S(220), w, S(3), color)
        if left then UI.Pill(left .. " days left", UI.Cream, w - S(12), S(12), true) end
        draw.SimpleText(UI.Fit(spec.name, "JobForge.B24", w - S(28)), "JobForge.B24", S(14), S(246), nameColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        UI.Text(UI.Fit("By " .. job.ownerName .. "  |  " .. facts, "JobForge.14", w - S(28)), "JobForge.14", S(14), S(271), UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(price, "JobForge.B24", S(14), S(306), UI.Ember, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
    local view = UI.Model(card)
    view:SetTall(S(206))
    view:Dock(TOP)
    view:Show(spec.models[1], true)

    local button
    if mine then
        button = UI.Button(card, "Take off the market", nil, function() JF.Request("unsell", {id = job.id}) end)
    else
        button = UI.Button(card, "Look and buy", "main", function() buyDialog(job) end)
    end
    button:Dock(BOTTOM)
end

JF.Pages.market = {refresh = true, build = function(body)
    UI.PageTop(body, "Marketplace", "Custom jobs other players are selling")
    if not JF.SeesMarket then
        JF.SeesMarket = true
        JF.Request("market", {})
    end

    local jobs = {}
    for _, job in pairs(JF.Jobs) do if job.sale then table.insert(jobs, job) end end
    table.sort(jobs, function(a, b) return (a.sale.since or 0) > (b.sale.since or 0) end)
    if #jobs == 0 then return UI.Empty(body, "Nothing is for sale right now.") end

    local scroll = UI.Scroll(body)
    local grid = UI.Grid(scroll, 280, 14)
    grid:DockMargin(0, 0, S(8), 0)
    for i = 1, math.min(60, #jobs) do saleCard(grid, jobs[i]) end
end}
