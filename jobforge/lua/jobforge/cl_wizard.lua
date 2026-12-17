local JF = JobForge
local UI = JF.UI
local S = UI.S

local steps = {}

local function find(list, key, value)
    for i, item in ipairs(list) do
        if item == value or (key and item[key] == value) then return i end
    end
end

steps[1] = {"Basics", function(page, w)
    local scroll = UI.Scroll(page)
    scroll:GetCanvas():DockPadding(0, 0, S(8), 0)
    local spec = w.spec

    if w.job and w.job.issues then
        local box = vgui.Create("DPanel", scroll)
        box:Dock(TOP)
        box:DockMargin(0, 0, 0, S(6))
        box:SetTall(S(40 + #w.job.issues * 24))
        function box:Paint(pw, h)
            draw.RoundedBox(S(8), 0, 0, pw, h, UI.Panel)
            draw.RoundedBoxEx(S(8), 0, 0, S(5), h, UI.Warn, true, false, true, false)
            UI.Text("The server's limits changed. To save this job:", "JobForge.B16", S(16), S(19), UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            for i, issue in ipairs(w.job.issues) do
                draw.SimpleText(UI.Fit(issue, "JobForge.16", pw - S(40)), "JobForge.16", S(16), S(19 + i * 24), UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
        end
    end

    UI.Heading(scroll, "Name")
    UI.Entry(scroll, spec.name, "3 to 24 characters", function(t) spec.name = t end):Dock(TOP)

    UI.Heading(scroll, "Description")
    UI.Entry(scroll, spec.description, "What does this job do?", function(t) spec.description = t end, 4):Dock(TOP)

    UI.Heading(scroll, "Colour")
    local mixer = vgui.Create("DColorMixer", scroll)
    mixer:SetTall(S(150))
    mixer:Dock(TOP)
    mixer:SetPalette(false)
    mixer:SetAlphaBar(false)
    mixer:SetWangs(true)
    mixer:SetColor(Color(spec.color[1], spec.color[2], spec.color[3]))
    function mixer:ValueChanged(c) spec.color = {math.floor(c.r), math.floor(c.g), math.floor(c.b)} end

    UI.Heading(scroll, "Perks")
    for _, id in ipairs(JF.FieldOrder) do
        local def = JF.Fields[id]
        if not JF.FieldOn(def) then
            spec.fields[id] = def.default
        elseif def.type == "number" then
            UI.Slider(scroll, def.label, spec.fields[id], def.min, JF.FieldMax(def, LocalPlayer()), function(v) spec.fields[id] = v end, function()
                local price = JF.FieldPrice(def, spec.fields[id])
                return price > 0 and JF.Format(price, w.currency) or "Free"
            end)
        else
            local price = JF.FieldPrice(def, true)
            UI.Toggle(scroll, def.label .. (price > 0 and "  (" .. JF.Format(price, w.currency) .. ")" or ""), spec.fields[id], function(on) spec.fields[id] = on end)
        end
    end
end}

steps[2] = {"Weapons", function(page, w)
    local picked = w.spec.weapons
    UI.Heading(page, "Weapons", "Pick up to " .. JF.Limit(LocalPlayer(), "max_weapons") .. ". Your job spawns with these.")

    local available = {}
    for _, weapon in ipairs((JF.GetWeapons())) do
        if JF.CanHaveWeapon(LocalPlayer(), weapon.class) then
            local name = language.GetPhrase(weapon.name)
            table.insert(available, {
                class = weapon.class, name = name, model = weapon.model,
                price = weapon.price > 0 and JF.Format(weapon.price, w.currency) or "Free",
                search = string.lower(name .. " " .. weapon.class .. " " .. language.GetPhrase(weapon.category)),
            })
        end
    end
    if #available == 0 then UI.Label(page, "There aren't any weapons you can pick on this server.", "18", UI.Muted) return end

    UI.Picker(page, available, "Search weapons", function(grid, item)
        UI.Tile(grid, item, function() return find(picked, nil, item.class) end, function()
            local i = find(picked, nil, item.class)
            if i then
                table.remove(picked, i)
            elseif #picked >= JF.Limit(LocalPlayer(), "max_weapons") then
                UI.Note("You can pick up to " .. JF.Limit(LocalPlayer(), "max_weapons") .. " weapons.", NOTIFY_ERROR, 4)
            else
                table.insert(picked, item.class)
            end
        end)
    end)
end}

steps[3] = {"Look", function(page, w)
    local picked = w.spec.models
    UI.Heading(page, "Player models", JF.Limit(LocalPlayer(), "max_models") == 1
        and "Picking a different model replaces this one."
        or ("Pick up to " .. JF.Limit(LocalPlayer(), "max_models") .. ". With more than one, you choose in the F4 menu."))

    local options = vgui.Create("DPanel", page)
    options:Dock(BOTTOM)
    options:SetTall(S(190))
    options:DockMargin(0, S(8), 0, 0)
    options:SetPaintBackground(false)

    local showOptions, modelTile

    if JF.Get("ws_on") then
        local line = vgui.Create("DPanel", page)
        line:SetTall(S(40))
        line:Dock(TOP)
        line:DockMargin(0, 0, S(8), S(8))
        line:SetPaintBackground(false)
        local link = UI.Entry(line, "", "Paste a Workshop link to import a model")
        local import = UI.Button(line, "Import", "main", function(self)
            local id = JF.WorkshopID(link:GetText())
            if not id then
                UI.Note("Paste a Workshop link or ID.", NOTIFY_ERROR, 4)
                return
            end
            w.importing = id
            self:SetEnabled(false)
            self.Text = "Checking"
            JF.Request("workshop", {id = id})
        end)
        import:Dock(RIGHT)
        import:DockMargin(S(8), 0, 0, 0)
        import:SetWide(S(140))
        link:Dock(FILL)

        function w:ImportDone()
            self.importing = nil
            if not IsValid(import) then return end
            import:SetEnabled(true)
            import.Text = "Import"
        end
        function w:ImportReady(info)
            if self.importing ~= info.id then return end
            if IsValid(import) then import.Text = "Downloading" end
            JF.Mount(info.id, function(ok)
                if not IsValid(import) then return end
                self:ImportDone()
                local found = ok and JF.FindPlayerModels(info.id) or {}
                if #found == 0 then
                    UI.Note(ok and "There are no player models in that addon." or "The addon couldn't be downloaded.", NOTIFY_ERROR, 5)
                    return
                end
                for _, m in ipairs(found) do self.names[m.path] = m.name end
                if #found == 1 and JF.Limit(LocalPlayer(), "max_models") == 1 then
                    self.placeholder = nil
                    table.Empty(picked)
                    table.insert(picked, {path = found[1].path, skin = 0, groups = {}, ws = info})
                    self:ShowModel(picked[1])
                    UI.Note("Imported " .. found[1].name .. ".", NOTIFY_GENERIC, 4)
                    if self.step == 3 then self:Go(3) end
                    return
                end
                self:ChooseImported(info, found)
            end)
        end
        function w:ChooseImported(info, found)
            local box, close = UI.Dialog(info.title, math.ceil(info.size / 1048576) .. " MB, " .. JF.Format(JF.WorkshopPrice(info), self.currency) .. " for the whole addon. Pick a model to add.", S(560), S(480))
            local done = UI.Button(box, "Done", nil, function()
                close()
                if self.step == 3 then self:Go(3) end
            end)
            done:Dock(BOTTOM)
            local grid = UI.Grid(UI.Scroll(box), 132, 8)
            for _, m in ipairs(found) do
                modelTile(grid, {path = m.path, model = m.path, name = m.name, price = "Included", ws = info})
            end
        end
    end

    function showOptions()
        options:Clear()
        local model = w.shown
        local ent = w.preview.Entity
        if not model or not IsValid(ent) then return end

        UI.Heading(options, "Customise")
        local list = UI.Scroll(options)
        list:GetCanvas():DockPadding(0, 0, S(8), 0)
        local any = false

        if ent:SkinCount() > 1 then
            any = true
            UI.Slider(list, "Skin", model.skin, 0, ent:SkinCount() - 1, function(v)
                model.skin = v
                w.preview:Show(model)
            end)
        end
        for _, group in ipairs(ent:GetBodyGroups()) do
            if group.num > 1 then
                any = true
                local index = find(model.groups, 1, group.id)
                UI.Slider(list, group.name ~= "" and string.upper(string.sub(group.name, 1, 1)) .. string.sub(group.name, 2) or ("Part " .. group.id),
                    index and model.groups[index][2] or 0, 0, group.num - 1, function(v)
                        local i = find(model.groups, 1, group.id)
                        if i then table.remove(model.groups, i) end
                        if v > 0 then table.insert(model.groups, {group.id, v}) end
                        w.preview:Show(model)
                    end)
            end
        end
        if not any then UI.Label(list, "This model has nothing to customise.", "16", UI.Muted) end
    end

    function modelTile(grid, item)
        local path, ws = item.path, item.ws
        return UI.Tile(grid, item, function() return find(picked, "path", path) end, function()
            local i = find(picked, "path", path)
            if w.placeholder then
                local old = find(picked, nil, w.placeholder)
                w.placeholder = nil
                if old and old ~= i then
                    table.remove(picked, old)
                    i = find(picked, "path", path)
                elseif old then
                    w:ShowModel(picked[i])
                    return showOptions()
                end
            end
            if i and w.shown == picked[i] then
                table.remove(picked, i)
                w:ShowModel(picked[1])
            elseif i then
                w:ShowModel(picked[i])
            else
                if #picked >= JF.Limit(LocalPlayer(), "max_models") then
                    if JF.Limit(LocalPlayer(), "max_models") > 1 then
                        UI.Note("You can pick up to " .. JF.Limit(LocalPlayer(), "max_models") .. " player models.", NOTIFY_ERROR, 4)
                        return
                    end
                    table.remove(picked)
                end
                table.insert(picked, {path = path, skin = 0, groups = {}, ws = ws})
                w:ShowModel(picked[#picked])
            end
            showOptions()
        end)
    end

    local items = {}
    for _, m in ipairs(picked) do
        if m.ws then
            local name = w.names[m.path] or JF.ModelName(m.path)
            table.insert(items, {
                path = m.path, name = name, ws = m.ws, model = JF.IsMounted(m.ws.id) and m.path or nil,
                price = JF.Format(JF.WorkshopPrice(m.ws), w.currency), search = string.lower(name .. " " .. m.ws.title),
            })
        end
    end
    for _, m in ipairs((JF.GetModels())) do
        table.insert(items, {
            path = m.path, model = m.path, name = m.name,
            price = m.price > 0 and JF.Format(m.price, w.currency) or "Free", search = string.lower(m.name .. " " .. m.path),
        })
    end
    UI.Picker(page, items, "Search models", modelTile)
    showOptions()
end}

steps[4] = {"Crew", function(page, w)
    local members = w.spec.members
    local limit = JF.Limit(LocalPlayer(), "max_members")
    UI.Heading(page, "Share with friends", limit > 0
        and ("Up to " .. limit .. " friends can use this job too. Each one adds " .. JF.Get("member_percent") .. "% to the price.")
        or "Sharing jobs is turned off on this server.")
    if limit == 0 then return end

    local canInvite = JF.Get("friend_pays") and not w.staff
    if w.job and w.job.freeFriends then
        UI.Label(page, "You bought this job, so your first friend is free.", "16", UI.Good):DockMargin(0, 0, 0, S(8))
    elseif canInvite then
        UI.Label(page, w.job and "Add: you pay. They pay: they get an invite and pay the same price themselves." or "Friends can also pay for themselves. Buy the job first, then invite them from here.", "16", UI.Muted):DockMargin(0, 0, 0, S(8))
    end

    local scroll
    local function rebuild()
        scroll:Clear()
        for i, m in ipairs(members) do
            local row = vgui.Create("DPanel", scroll)
            row:SetTall(S(48))
            row:Dock(TOP)
            row:DockMargin(0, 0, S(8), S(6))
            row:DockPadding(0, S(4), S(4), S(4))
            function row:Paint(pw, h)
                draw.RoundedBox(S(6), 0, 0, pw, h, UI.Raised)
                UI.Text(UI.Fit(m.name, "JobForge.18", pw - S(150)), "JobForge.18", S(14), h / 2, UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
            UI.Button(row, "Remove", "danger", function()
                table.remove(members, i)
                rebuild()
            end):Dock(RIGHT)
        end

        UI.Heading(scroll, "Online now")
        local any = false
        for _, ply in ipairs(player.GetHumans()) do
            local sid = ply:SteamID64()
            if sid ~= w.owner and not find(members, "sid", sid) then
                any = true
                local nick = ply:Nick()
                local row = vgui.Create("DPanel", scroll)
                row:SetTall(S(48))
                row:Dock(TOP)
                row:DockMargin(0, 0, S(8), S(6))
                row:DockPadding(0, S(4), S(4), S(4))
                function row:Paint(pw, h)
                    draw.RoundedBox(S(6), 0, 0, pw, h, UI.Panel)
                    UI.Text(UI.Fit(nick, "JobForge.18", pw - S(120)), "JobForge.18", S(14), h / 2, UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                end
                UI.Button(row, "Add", nil, function() w:AddMember(sid, nick, rebuild) end):Dock(RIGHT)
                if canInvite and w.job and w.job.status == "active" then
                    local invite
                    invite = UI.Button(row, w.invited[sid] and "Invited" or "They pay", nil, function()
                        local spec = table.Copy(w.job.spec)
                        table.insert(spec.members, {sid = sid, name = nick})
                        local price = JF.Format(JF.EditCost(w.job, spec, LocalPlayer()), w.currency)
                        UI.Confirm("Invite " .. nick .. "?", "They pay " .. price .. " to the server and can use the job straight away. They have 10 minutes to answer.", "Send invite", "main", function()
                            w.invited[sid] = true
                            invite.Text = "Invited"
                            JF.Request("invite", {id = w.job.id, sid = sid})
                        end)
                    end)
                    invite:Dock(RIGHT)
                    invite:DockMargin(0, 0, S(6), 0)
                end
            end
        end
        if not any then UI.Label(scroll, "Nobody else to add right now.", "16", UI.Muted) end
    end

    local line = vgui.Create("DPanel", page)
    line:SetTall(S(40))
    line:Dock(TOP)
    line:DockMargin(0, 0, S(8), S(10))
    line:SetPaintBackground(false)
    local entry = UI.Entry(line, "", "Or add someone by SteamID")
    local add = UI.Button(line, "Add", nil, function()
        local sid = string.Trim(entry:GetText())
        if string.StartWith(sid, "STEAM_") then sid = util.SteamIDTo64(sid) end
        if not JF.IsSteamID64(sid) then
            UI.Note("That isn't a valid SteamID.", NOTIFY_ERROR, 4)
            return
        end
        entry:SetText("")
        w:AddMember(sid, sid, rebuild)
    end)
    add:Dock(RIGHT)
    add:DockMargin(S(8), 0, 0, 0)
    entry:Dock(FILL)

    scroll = UI.Scroll(page)
    rebuild()
    w.RebuildCrew = function() if IsValid(scroll) then rebuild() end end
end}

steps[5] = {"Review", function(page, w)
    UI.Heading(page, w.job and "Save your changes" or "Ready to forge?", "Check everything over. You can still go back to any step.")

    if w.giveMode then
        UI.Heading(page, "Who is it for?", "The job will be free and won't count towards their limit.")
        local entry = UI.Entry(page, w.giveTo or "", "SteamID of the new owner", function(t) w.giveTo = string.Trim(t) end)
        entry:Dock(TOP)
        entry:DockMargin(0, 0, S(8), S(10))
    end

    local problem, step = w:Problem()
    if problem then
        local warn = vgui.Create("DPanel", page)
        warn:SetTall(S(52))
        warn:Dock(TOP)
        warn:DockMargin(0, 0, S(8), S(10))
        warn:DockPadding(0, S(6), S(6), S(6))
        function warn:Paint(pw, h)
            draw.RoundedBox(S(6), 0, 0, pw, h, UI.Panel)
            draw.RoundedBoxEx(S(6), 0, 0, S(5), h, UI.Bad, true, false, true, false)
            UI.Text(UI.Fit(problem, "JobForge.18", pw - S(140)), "JobForge.18", S(16), h / 2, UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        UI.Button(warn, "Fix it", nil, function() w:Go(step) end):Dock(RIGHT)
    end

    local scroll = UI.Scroll(page)
    local total, lines = JF.Price(w.spec, w.job and w.job.freeFriends)

    local function line(text, amount, strong)
        local row = vgui.Create("DPanel", scroll)
        row:SetTall(S(34))
        row:Dock(TOP)
        row:DockMargin(0, 0, S(8), 0)
        function row:Paint(pw, h)
            surface.SetDrawColor(UI.Line)
            surface.DrawRect(0, h - 1, pw, 1)
            UI.Text(UI.Fit(text, "JobForge.18", pw - S(180)), strong and "JobForge.B18" or "JobForge.18", S(4), h / 2, strong and UI.Cream or UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            UI.Text(amount, strong and "JobForge.B18" or "JobForge.18", pw - S(4), h / 2, strong and UI.Ember or UI.Cream, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        end
    end

    for _, l in ipairs(lines) do line(language.GetPhrase(l[1]), JF.Format(l[2], w.currency)) end
    line("Job value", JF.Format(total, w.currency), true)
    if w.job and not w.staff and JF.EditFee(w.job, w.spec) > 0 then line("Edit fee", JF.Format(JF.EditFee(w.job, w.spec), w.currency)) end
    if not w.job and not w.giveMode and w:Cost() < total then line("Rank discount", "-" .. JF.Format(total - w:Cost(), w.currency)) end
    if w:Cost() ~= total then line("You pay", w:CostText(), true) end
    if JF.Get("rent_on") and not (w.job and w.job.permanent) then
        local renew = JF.Discounted(math.floor(total * JF.Get("rent_cost") / 100), LocalPlayer())
        UI.Label(scroll, "Lasts " .. JF.Get("rent_days") .. " days, then " .. JF.Format(renew, w.currency) .. " to renew.", "16", UI.Muted):DockMargin(S(4), S(10), 0, 0)
    end
end}

JF.Pages.wizard = {refresh = false, build = function(body, job, giveMode)
    local staff = JF.Window.Kind == "admin"
    local w = {job = job, staff = staff, giveMode = giveMode and not job, names = {}, invited = {}}
    w.spec = job and table.Copy(job.spec) or JF.DefaultSpec("")
    w.currency = job and job.currency or nil
    w.owner = job and job.owner or (not w.giveMode and LocalPlayer():SteamID64()) or nil

    local _, weaponByClass = JF.GetWeapons()
    local _, modelByPath = JF.GetModels()
    for i = #w.spec.weapons, 1, -1 do
        if not weaponByClass[w.spec.weapons[i]] or not JF.CanHaveWeapon(LocalPlayer(), w.spec.weapons[i]) then table.remove(w.spec.weapons, i) end
    end
    for i = #w.spec.models, 1, -1 do
        local m = w.spec.models[i]
        local ok = modelByPath[m.path] ~= nil
        if m.ws then ok = JF.Get("ws_on") and not JF.IsAddonBanned(m.ws.id) end
        if not ok then table.remove(w.spec.models, i) end
    end
    for _, id in ipairs(JF.FieldOrder) do
        local def = JF.Fields[id]
        if def.type == "number" then w.spec.fields[id] = math.Clamp(w.spec.fields[id], def.min, JF.FieldMax(def, LocalPlayer())) end
    end
    while #w.spec.models > JF.Limit(LocalPlayer(), "max_models") do
        local drop = #w.spec.models
        for i, m in ipairs(w.spec.models) do if not m.ws then drop = i break end end
        table.remove(w.spec.models, drop)
    end
    if not job then
        local first = JF.GetModels()[1]
        if first then
            w.placeholder = {path = first.path, skin = 0, groups = {}}
            table.insert(w.spec.models, w.placeholder)
        end
    end

    function w:Cost()
        if self.staff then return 0 end
        if self.job then return JF.EditCost(self.job, self.spec, LocalPlayer()) end
        return JF.Discounted((JF.Price(self.spec)), LocalPlayer())
    end
    function w:CostText()
        if self.job and not self.staff and JF.SameSpec(self.job.spec, self.spec) then return "No changes" end
        local cost = self:Cost()
        return cost > 0 and JF.Format(cost, self.currency) or "Free"
    end
    function w:Problem()
        local _, problem = JF.CleanSpec(self.spec, self.owner, LocalPlayer())
        if not problem then return end
        if string.find(problem, "weapon", 1, true) then return problem, 2 end
        if string.find(problem, "model", 1, true) then return problem, 3 end
        if string.find(problem, "friend", 1, true) then return problem, 4 end
        return problem, 1
    end
    function w:Short()
        local _, id = JF.GetCurrency(self.currency)
        local balance = JF.GetBalance(LocalPlayer(), id)
        local cost = self:Cost()
        if balance and cost > balance then return cost - balance end
    end
    function w:ShowModel(m)
        self.shown = m
        self.preview:Show(m)
    end
    function w:AddMember(sid, name, done)
        if sid == self.owner or find(self.spec.members, "sid", sid) then return end
        if #self.spec.members >= JF.Limit(LocalPlayer(), "max_members") then
            UI.Note("You can share a job with up to " .. JF.Limit(LocalPlayer(), "max_members") .. " friends.", NOTIFY_ERROR, 4)
            return
        end
        table.insert(self.spec.members, {sid = sid, name = name})
        done()
    end

    local right = vgui.Create("DPanel", body)
    right:SetWide(S(300))
    right:Dock(RIGHT)
    right:DockMargin(S(20), 0, 0, 0)
    right:DockPadding(S(16), S(62), S(16), S(16))
    function right:Paint(pw, h)
        draw.RoundedBox(S(8), 0, 0, pw, h, UI.Side)
        local c = w.spec.color
        draw.RoundedBoxEx(S(8), 0, 0, pw, S(6), Color(c[1], c[2], c[3]), true, true, false, false)
        local name = w.spec.name ~= "" and w.spec.name or "Unnamed job"
        UI.Text(UI.Fit(name, "JobForge.B24", pw - S(32)), "JobForge.B24", pw / 2, S(36), UI.Readable(c), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    local nextButton = UI.Button(right, "Next", "main", function() w:Forward() end)
    nextButton:Dock(BOTTOM)
    nextButton:DockMargin(0, S(8), 0, 0)
    w.nextButton = nextButton
    local back = UI.Button(right, "Cancel", nil, function()
        if w.step > 1 then w:Go(w.step - 1) else JF.Window:Go(staff and (job and "job" or "jobs") or "mine", staff and job and job.id or nil) end
    end)
    back:Dock(BOTTOM)

    local price = vgui.Create("DPanel", right)
    price:SetTall(S(84))
    price:Dock(BOTTOM)
    function price:Paint(pw)
        UI.Text(w.staff and "Admin panel" or w.job and "Cost of changes" or "Total price", "JobForge.16", pw / 2, S(14), UI.Muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        UI.Text(w:CostText(), "JobForge.B24", pw / 2, S(38), UI.Ember, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        local short = w:Short()
        if short then
            UI.Text("You need " .. JF.Format(short, w.currency) .. " more", "JobForge.16", pw / 2, S(64), UI.Bad, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end

    w.preview = UI.Model(right)
    w.preview:Dock(FILL)
    w:ShowModel(w.spec.models[1])

    local bar = vgui.Create("DPanel", body)
    bar:SetTall(S(44))
    bar:Dock(TOP)
    bar:DockMargin(0, 0, 0, S(12))
    bar:SetPaintBackground(false)
    for i, step in ipairs(steps) do
        local tab = vgui.Create("DButton", bar)
        tab:SetText("")
        tab:SetWide(S(116))
        tab:Dock(LEFT)
        function tab:Paint(pw, h)
            local on = w.step == i
            UI.Text(i .. "  " .. step[1], on and "JobForge.B18" or "JobForge.18", S(2), h / 2, (on or self:IsHovered()) and UI.Cream or UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.RoundedBox(S(2), 0, h - S(4), pw - S(8), S(4), i <= w.step and UI.Ember or UI.Line)
        end
        function tab:DoClick() w:Go(i) end
    end

    local page = vgui.Create("DPanel", body)
    page:Dock(FILL)
    page:SetPaintBackground(false)

    function w:Go(i)
        self.step = i
        page:Clear()
        steps[i][2](page, self)
        nextButton.Text = i < #steps and "Next" or (self.job and "Save changes" or (self.giveMode and "Create job" or "Buy job"))
        back.Text = i > 1 and "Back" or "Cancel"
    end

    function w:Forward()
        if self.step < #steps then return self:Go(self.step + 1) end

        local giveTo = self.giveMode and (self.giveTo or "") or nil
        if giveTo and string.StartWith(giveTo, "STEAM_") then giveTo = util.SteamIDTo64(giveTo) end

        local spec, problem = JF.CleanSpec(self.spec, giveTo or self.owner, LocalPlayer())
        if giveTo and not JF.IsSteamID64(giveTo) then problem = "Enter the SteamID of the new owner." end
        if problem then
            UI.Note(problem, NOTIFY_ERROR, 5)
            surface.PlaySound("buttons/button10.wav")
            return
        end

        nextButton:SetEnabled(false)
        if self.job then
            JF.Request("edit", {id = self.job.id, spec = spec, staff = self.staff})
        else
            JF.Request("create", {spec = spec, giveTo = giveTo})
        end
    end

    JF.Window.Tab = staff and "jobs" or "mine"
    JF.Wizard = w
    w:Go(1)
end}

hook.Add("JobForgeChanged", "JobForge.WizardCrew", function()
    local w = JF.Wizard
    if not w or not w.job or not IsValid(w.nextButton) then return end
    local now = JF.Jobs[w.job.id]
    if not now or now == w.job then return end
    for _, m in ipairs(now.spec.members) do
        if not find(w.job.spec.members, "sid", m.sid) and not find(w.spec.members, "sid", m.sid) then
            table.insert(w.spec.members, table.Copy(m))
        end
    end
    w.job = now
    if w.step == 4 and w.RebuildCrew then w.RebuildCrew() end
end)

hook.Add("JobForgeWorkshop", "JobForge.Wizard", function(info)
    local w = JF.Wizard
    if w and w.ImportReady then w:ImportReady(info) end
end)

hook.Add("JobForgeReply", "JobForge.Wizard", function(action, ok)
    if action == "workshop" and JF.Wizard and JF.Wizard.ImportDone then JF.Wizard:ImportDone() end
    if action ~= "create" and action ~= "edit" then return end
    local w = JF.Wizard
    if not w or not IsValid(w.nextButton) then return end
    if ok then
        JF.Window:Go(w.staff and (w.job and "job" or "jobs") or "mine", w.staff and w.job and w.job.id or nil)
    else
        w.nextButton:SetEnabled(true)
    end
end)
