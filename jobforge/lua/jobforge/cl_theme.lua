local JF = JobForge
JF.UI = JF.UI or {}
local UI = JF.UI

UI.Back    = Color(24, 22, 21)
UI.Side    = Color(31, 28, 27)
UI.Panel   = Color(40, 37, 35)
UI.Raised  = Color(56, 51, 47)
UI.Line    = Color(66, 60, 55)
UI.Cream   = Color(243, 234, 222)
UI.Muted   = Color(170, 158, 146)
UI.Ember   = Color(240, 122, 48)
UI.Ink     = Color(30, 18, 10)
UI.Good    = Color(126, 192, 110)
UI.Bad     = Color(226, 88, 76)
UI.Warn    = Color(245, 170, 60)

function UI.SetAccent(c)
    UI.Ember.r, UI.Ember.g, UI.Ember.b = c[1], c[2], c[3]
    local dark = c[1] * 0.3 + c[2] * 0.59 + c[3] * 0.11 < 110
    UI.Ink.r, UI.Ink.g, UI.Ink.b = dark and 243 or 30, dark and 234 or 18, dark and 222 or 10
end

function UI.S(n)
    return math.max(1, math.Round(n * math.Clamp(ScrH() / 1080, 0.7, 2) * (UI.Size or 1)))
end
local S = UI.S

local function makeFonts()
    for _, size in ipairs({14, 16, 18, 20, 24, 32}) do
        surface.CreateFont("JobForge." .. size, {font = "Roboto", size = S(size), weight = 500, extended = true})
        surface.CreateFont("JobForge.B" .. size, {font = "Roboto", size = S(size), weight = 800, extended = true})
    end
    surface.CreateFont("JobForge.World", {font = "Roboto", size = 90, weight = 800, extended = true})
    surface.CreateFont("JobForge.WorldSmall", {font = "Roboto", size = 46, weight = 700, extended = true})
end
makeFonts()
hook.Add("OnScreenSizeChanged", "JobForge.Fonts", makeFonts)

function UI.ApplyLook()
    local theme = JF.Themes[JF.Get("theme")] or JF.Themes.charcoal
    for i, name in ipairs({"Back", "Side", "Panel", "Raised", "Line"}) do
        UI[name].r, UI[name].g, UI[name].b = theme[i][1], theme[i][2], theme[i][3]
    end
    UI.SetAccent(JF.Get("accent"))

    local size = JF.Get("menu_size") / 100
    if size == (UI.Size or 1) then return end
    UI.Size = size
    makeFonts()
    local window = JF.Window
    if IsValid(window) then
        local page, args = window.Page, window.Args
        JF.OpenUI(window.Kind)
        if page ~= "wizard" then JF.Window:Go(page, unpack(args)) end
    end
end

function UI.Text(text, ...) return draw.SimpleText(JF.L(text), ...) end
function UI.Note(text, kind, seconds) notification.AddLegacy(JF.L(text), kind, seconds) end

function UI.Fit(text, font, width)
    text = JF.L(text)
    surface.SetFont(font)
    if surface.GetTextSize(text) <= width then return text end
    local length = utf8.len(text) or 0
    while length > 0 do
        length = length - 1
        local cut = utf8.sub(text, 1, length) .. "..."
        if surface.GetTextSize(cut) <= width then return cut end
    end
    return ""
end

function UI.Readable(c)
    local light = (c[1] * 0.3 + c[2] * 0.59 + c[3] * 0.11)
    local lift = math.max(0, 110 - light)
    return Color(math.min(255, c[1] + lift), math.min(255, c[2] + lift), math.min(255, c[3] + lift))
end

function UI.Label(parent, text, font, color, dock)
    local label = vgui.Create("DLabel", parent)
    label:SetFont("JobForge." .. (font or "18"))
    label:SetTextColor(color or UI.Cream)
    label:SetText(JF.L(text))
    label:SetWrap(true)
    label:SetAutoStretchVertical(true)
    label:Dock(dock or TOP)
    return label
end

function UI.Hover(panel)
    if not JF.Get("animations") then return panel:IsHovered() and 1 or 0 end
    panel.HoverFade = Lerp(math.min(1, FrameTime() * 12), panel.HoverFade or 0, panel:IsHovered() and 1 or 0)
    return panel.HoverFade
end

function UI.Mix(a, b, t)
    return Color(Lerp(t, a.r, b.r), Lerp(t, a.g, b.g), Lerp(t, a.b, b.b))
end

function UI.Pill(text, color, x, y, alignRight)
    text = JF.L(text)
    surface.SetFont("JobForge.B14")
    local w, h = (surface.GetTextSize(text)) + S(16), S(22)
    if alignRight then x = x - w end
    draw.RoundedBox(S(6), x, y, w, h, Color(color.r, color.g, color.b, 45))
    draw.SimpleText(text, "JobForge.B14", x + w / 2, y + h / 2, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    return w
end

function UI.Grid(parent, minWidth, gap)
    local grid = vgui.Create("DPanel", parent)
    grid:Dock(TOP)
    grid:SetPaintBackground(false)
    gap = S(gap or 10)
    function grid:PerformLayout(w)
        local columns = math.max(1, math.floor((w + gap) / (S(minWidth) + gap)))
        local each = math.floor((w - gap * (columns - 1)) / columns)
        local x, y, tallest = 0, 0, 0
        for i, child in ipairs(self:GetChildren()) do
            if i > 1 and (i - 1) % columns == 0 then x, y, tallest = 0, y + tallest + gap, 0 end
            child:SetPos(x, y)
            child:SetWide(each)
            tallest = math.max(tallest, child:GetTall())
            x = x + each + gap
        end
        if self:GetTall() ~= y + tallest then self:SetTall(y + tallest) end
    end
    return grid
end

function UI.Tile(parent, item, isOn, onClick)
    local tile = vgui.Create("DButton", parent)
    tile:SetText("")
    tile:SetTall(S(156))
    local pad = S(6)

    if item.model then
        local icon = vgui.Create("SpawnIcon", tile)
        icon:SetModel(item.model, item.skin or 0)
        icon:SetMouseInputEnabled(false)
        icon:SetTooltip(false)
        function tile:PerformLayout(w)
            icon:SetSize(S(92), S(92))
            icon:SetPos((w - S(92)) / 2, pad)
        end
    end

    function tile:Paint(w, h)
        local on, fade = isOn(), UI.Hover(self)
        draw.RoundedBox(S(8), 0, 0, w, h, on and UI.Ember or UI.Mix(UI.Panel, UI.Line, fade))
        draw.RoundedBox(S(8), S(2), S(2), w - S(4), h - S(4), UI.Mix(UI.Panel, UI.Raised, on and 1 or fade))
        if not item.model then
            draw.SimpleText(string.upper(utf8.sub(item.name, 1, 1)), "JobForge.B32", w / 2, S(52), UI.Muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        draw.SimpleText(UI.Fit(item.name, "JobForge.B16", w - pad * 3), "JobForge.B16", w / 2, h - S(44), on and UI.Cream or UI.Mix(UI.Muted, UI.Cream, fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        UI.Text(item.price, "JobForge.14", w / 2, h - S(22), on and UI.Ember or UI.Muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    function tile:DoClick()
        surface.PlaySound("ui/buttonclick.wav")
        onClick()
    end
    return tile
end

function UI.Picker(parent, items, placeholder, make)
    local holder = vgui.Create("DPanel", parent)
    holder:Dock(FILL)
    holder:SetPaintBackground(false)

    local scroll, text, limit = nil, "", 40
    local function fill()
        scroll:Clear()
        local grid = UI.Grid(scroll, 132, 8)
        grid:DockMargin(0, 0, S(8), S(8))
        local found = 0
        for _, item in ipairs(items) do
            if text == "" or string.find(item.search, text, 1, true) then
                found = found + 1
                if found <= limit then make(grid, item) end
            end
        end
        if found == 0 then UI.Label(scroll, "Nothing found.", "18", UI.Muted) end
        if found > limit then
            local more = UI.Button(scroll, "Show more", nil, function()
                limit = limit + 60
                fill()
            end)
            more:Dock(TOP)
            more:DockMargin(0, 0, S(8), S(8))
        end
    end

    local box = UI.Entry(holder, "", placeholder, function(typed)
        text, limit = string.lower(typed), 40
        fill()
    end)
    box:Dock(TOP)
    box:DockMargin(0, 0, S(8), S(8))
    scroll = UI.Scroll(holder)
    fill()
    return holder
end

function UI.Heading(parent, title, help)
    UI.Label(parent, title, "B20"):DockMargin(0, S(10), 0, S(4))
    if help then UI.Label(parent, help, "16", UI.Muted):DockMargin(0, 0, 0, S(8)) end
end

function UI.Button(parent, text, kind, onClick)
    local button = vgui.Create("DButton", parent)
    button:SetText("")
    button.Text = text
    button:SetTall(S(40))
    surface.SetFont("JobForge.B18")
    button:SetWide((surface.GetTextSize(JF.L(text))) + S(36))
    function button:Paint(w, h)
        local back, front = UI.Raised, UI.Cream
        if kind == "main" then back, front = UI.Ember, UI.Ink end
        if kind == "danger" then front = UI.Bad end
        local fade = UI.Hover(self)
        draw.RoundedBox(S(6), 0, 0, w, h, kind == "danger" and UI.Mix(back, UI.Bad, fade * 0.25) or UI.Mix(back, UI.Cream, fade * 0.14))
        if not self:IsEnabled() then draw.RoundedBox(S(6), 0, 0, w, h, ColorAlpha(UI.Back, 170)) end
        local font = self.Font or "JobForge.B18"
        draw.SimpleText(UI.Fit(self.Text, font, w - S(8)), font, w / 2, h / 2, front, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    function button:DoClick()
        surface.PlaySound("ui/buttonclick.wav")
        onClick(self)
    end
    return button
end

function UI.Entry(parent, value, placeholder, onChange, lines)
    local box = vgui.Create("DPanel", parent)
    box:SetTall(lines and S(26) * lines or S(40))
    box:DockPadding(S(8), lines and S(6) or 0, S(8), lines and S(6) or 0)
    box:SetCursor("beam")

    local entry = vgui.Create("DTextEntry", box)
    entry:Dock(FILL)
    entry:SetFont("JobForge.18")
    entry:SetMultiline(lines ~= nil)
    entry:SetDrawLanguageID(false)
    entry:SetUpdateOnType(true)
    entry:SetText(value or "")

    function box:Paint(w, h)
        draw.RoundedBox(S(6), 0, 0, w, h, entry:HasFocus() and UI.Ember or UI.Line)
        draw.RoundedBox(S(6), 1, 1, w - 2, h - 2, UI.Back)
    end
    function box:OnMousePressed() entry:RequestFocus() end
    function box:GetText() return entry:GetText() end
    function box:SetText(text) entry:SetText(text) end
    function box:SetNumeric(on) entry:SetNumeric(on) end
    function box:OnValueChange(text) if onChange then onChange(text) end end

    function entry:Paint(w, h)
        if self:GetText() == "" and not self:HasFocus() then
            UI.Text(placeholder or "", "JobForge.18", S(3), lines and 0 or h / 2, UI.Muted, TEXT_ALIGN_LEFT, lines and TEXT_ALIGN_TOP or TEXT_ALIGN_CENTER)
        end
        self:DrawTextEntryText(UI.Cream, UI.Ember, UI.Cream)
    end
    function entry:OnValueChange(text) box:OnValueChange(text) end
    local loseFocus = entry.OnLoseFocus
    function entry:OnLoseFocus()
        if loseFocus then loseFocus(self) end
        if box.OnLeave then box:OnLeave() end
    end
    return box
end

function UI.Scroll(parent)
    local scroll = vgui.Create("DScrollPanel", parent)
    scroll:Dock(FILL)
    local bar = scroll:GetVBar()
    bar:SetWide(S(8))
    bar:SetHideButtons(true)
    function bar:Paint() end
    function bar.btnGrip:Paint(w, h) draw.RoundedBox(w / 2, S(2), 0, w - S(2), h, UI.Line) end
    return scroll
end

function UI.Search(parent, scroll, placeholder)
    local box = UI.Entry(parent, "", placeholder, function(text)
        text = string.lower(text)
        for _, row in ipairs(scroll:GetCanvas():GetChildren()) do
            if row.SearchName then row:SetVisible(string.find(row.SearchName, text, 1, true) ~= nil) end
        end
        scroll:GetCanvas():InvalidateLayout(true)
        scroll:InvalidateLayout()
    end)
    box:Dock(TOP)
    box:DockMargin(0, 0, S(8), S(8))
end

function UI.Toggle(parent, text, value, onChange)
    local row = vgui.Create("DButton", parent)
    row:SetText("")
    row:SetTall(S(44))
    row:Dock(TOP)
    row:DockMargin(0, 0, 0, S(8))
    row.On = value == true
    function row:Paint(w, h)
        draw.RoundedBox(S(6), 0, 0, w, h, self:IsHovered() and UI.Raised or UI.Panel)
        UI.Text(UI.Fit(text, "JobForge.18", w - S(80)), "JobForge.18", S(12), h / 2, UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local r = ScrH() > 1500 and 16 or 8
        local tw = r * 5
        local x, y = w - tw - S(12), math.floor(h / 2 - r)
        draw.RoundedBox(r, x, y, tw, r * 2, self.On and UI.Ember or UI.Line)
        draw.RoundedBox(r, self.On and x + tw - r * 2 or x, y, r * 2, r * 2, UI.Cream)
    end
    function row:DoClick()
        self.On = not self.On
        onChange(self.On)
    end
    return row
end

function UI.Slider(parent, text, value, min, max, onChange, note)
    local row = vgui.Create("DPanel", parent)
    row:SetTall(S(70))
    row:Dock(TOP)
    row:DockMargin(0, 0, 0, S(8))
    function row:Paint(w, h)
        draw.RoundedBox(S(6), 0, 0, w, h, UI.Panel)
        UI.Text(text, "JobForge.18", S(12), S(19), UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        if note then UI.Text(note(), "JobForge.16", w - S(104), S(19), UI.Muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER) end
    end

    value = math.Clamp(value, min, math.max(min, max))
    local track, box

    local function set(new, fromBox)
        value = math.Clamp(math.Round(new), min, math.max(min, max))
        if not fromBox then box:SetText(tostring(value)) end
        onChange(value)
    end

    box = UI.Entry(row, tostring(value), "", nil)
    box:SetNumeric(true)
    function box:OnValueChange(typed)
        if tonumber(typed) then set(tonumber(typed), true) end
    end
    function box:OnLeave() self:SetText(tostring(value)) end

    track = vgui.Create("DPanel", row)
    track:SetCursor("hand")
    function track:Paint(w, h)
        local r = ScrH() > 1500 and 16 or 8
        local x = r + (w - r * 2) * (max > min and (value - min) / (max - min) or 0)
        draw.RoundedBox(S(2), r, h / 2 - S(2), w - r * 2, S(4), UI.Line)
        draw.RoundedBox(S(2), r, h / 2 - S(2), x - r, S(4), UI.Ember)
        draw.RoundedBox(r, x - r, h / 2 - r, r * 2, r * 2, UI.Cream)
    end
    local function drag(self)
        local r = ScrH() > 1500 and 16 or 8
        local f = math.Clamp((self:LocalCursorPos() - r) / math.max(1, self:GetWide() - r * 2), 0, 1)
        set(min + (max - min) * f)
    end
    function track:OnMousePressed(code)
        if code ~= MOUSE_LEFT then return end
        self.Dragging = true
        self:MouseCapture(true)
        drag(self)
    end
    function track:OnMouseReleased()
        self.Dragging = false
        self:MouseCapture(false)
    end
    function track:OnCursorMoved() if self.Dragging then drag(self) end end

    function row:PerformLayout(w, h)
        box:SetSize(S(80), S(54))
        box:SetPos(w - S(88), S(8))
        track:SetPos(S(4), S(36))
        track:SetSize(w - S(104), S(26))
    end
    return row
end

function UI.Model(parent)
    local view = vgui.Create("DModelPanel", parent)
    view.Yaw = 20
    function view:Show(m, wait)
        if not m then
            self.Current = nil
            if IsValid(self.Entity) then self.Entity:Remove() end
            return
        end
        self.Wanted = m
        if m.ws and not JF.IsMounted(m.ws.id) then
            self.Current = nil
            if IsValid(self.Entity) then self.Entity:Remove() end
            self.Waiting = wait and m or nil
            if wait then return end
            JF.Mount(m.ws.id, function(ok)
                if ok and IsValid(self) and self.Wanted == m then self:Show(m) end
            end)
            return
        end
        if self.Current ~= m.path or not IsValid(self.Entity) then
            self.Current = m.path
            self:SetModel(m.path)
            local ent = self.Entity
            if not IsValid(ent) then return end
            for _, name in ipairs({"idle_all_01", "idle_subtle", "menu_walk"}) do
                local sequence = ent:LookupSequence(name)
                if sequence and sequence > 0 then ent:ResetSequence(sequence) break end
            end
        end
        local ent = self.Entity
        if not IsValid(ent) then return end
        for i = 0, ent:GetNumBodyGroups() - 1 do ent:SetBodygroup(i, 0) end
        ent:SetSkin(m.skin or 0)
        for _, g in ipairs(m.groups or {}) do ent:SetBodygroup(g[1], g[2]) end
        self:SetCamPos(Vector(150, 0, 44))
        self:SetLookAt(Vector(0, 0, 36))
    end
    function view:LayoutEntity(ent)
        local across = math.max(44, 80 * self:GetWide() / math.max(1, self:GetTall()))
        self:SetFOV(math.deg(2 * math.atan(across / 2 / 150)))
        if self.Dragging then
            local x = gui.MouseX()
            self.Yaw = self.Yaw + (x - self.LastX)
            self.LastX = x
        end
        ent:SetAngles(Angle(0, self.Yaw, 0))
        self:RunAnimation()
    end
    function view:PaintOver(w, h)
        if self.Waiting then UI.Text("Click to load the model", "JobForge.16", w / 2, h / 2, UI.Muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
    end
    function view:OnMousePressed()
        if self.Waiting then return self:Show(self.Waiting) end
        self.Dragging, self.LastX = true, gui.MouseX()
        self:MouseCapture(true)
    end
    function view:OnMouseReleased()
        self.Dragging = false
        self:MouseCapture(false)
    end
    return view
end

function UI.Dialog(title, text, w, h)
    local cover = vgui.Create("EditablePanel")
    cover:SetSize(ScrW(), ScrH())
    cover:MakePopup()
    function cover:Paint(cw, ch)
        surface.SetDrawColor(0, 0, 0, 190)
        surface.DrawRect(0, 0, cw, ch)
    end

    local box = vgui.Create("DPanel", cover)
    box:SetSize(w, h)
    box:Center()
    box:DockPadding(S(20), S(14), S(20), S(20))
    function box:Paint(bw, bh) draw.RoundedBox(S(8), 0, 0, bw, bh, UI.Side) end
    UI.Heading(box, title, text)
    return box, function() cover:Remove() end
end

function UI.DialogButtons(box, close, yes, kind, onYes)
    local buttons = vgui.Create("DPanel", box)
    buttons:SetTall(S(40))
    buttons:Dock(BOTTOM)
    buttons:SetPaintBackground(false)
    UI.Button(buttons, yes, kind, onYes):Dock(RIGHT)
    local cancel = UI.Button(buttons, "Cancel", nil, close)
    cancel:Dock(RIGHT)
    cancel:DockMargin(0, 0, S(8), 0)
end

function UI.Confirm(title, text, yes, kind, onYes, placeholder)
    local box, close = UI.Dialog(title, text, S(460), S(placeholder and 250 or 200))
    local entry = placeholder and UI.Entry(box, "", placeholder)
    if entry then entry:Dock(TOP) end
    UI.DialogButtons(box, close, yes, kind, function()
        local typed = entry and entry:GetText()
        close()
        onYes(typed)
    end)
end

local blur = Material("pp/blurscreen")
function UI.Blur(panel)
    local x, y = panel:LocalToScreen(0, 0)
    surface.SetMaterial(blur)
    surface.SetDrawColor(255, 255, 255, 255)
    for i = 1, 3 do
        blur:SetFloat("$blur", i * 1.6)
        blur:Recompute()
        render.UpdateScreenEffectTexture()
        surface.DrawTexturedRect(-x, -y, ScrW(), ScrH())
    end
end

function UI.Window(kind, subtitle, tabs, bottom)
    if IsValid(JF.Window) then JF.Window:Remove() end

    local window = vgui.Create("EditablePanel")
    JF.Window = window
    window.Kind = kind
    window:SetSize(ScrW(), ScrH())
    window:MakePopup()
    if JF.Get("animations") then
        window:SetAlpha(0)
        window:AlphaTo(255, 0.15)
    end
    function window:Paint(w, h)
        if JF.Get("blur") then UI.Blur(self) end
        surface.SetDrawColor(0, 0, 0, JF.Get("dim") * 2.55)
        surface.DrawRect(0, 0, w, h)
    end
    function window:Think()
        if input.IsKeyDown(KEY_ESCAPE) then
            gui.HideGameUI()
            self:Remove()
        end
    end

    local box = vgui.Create("DPanel", window)
    box:SetSize(math.min(ScrW() - S(40), S(1280)), math.min(ScrH() - S(40), S(800)))
    box:Center()
    function box:Paint(w, h) draw.RoundedBox(S(12), 0, 0, w, h, UI.Back) end

    local side = vgui.Create("DPanel", box)
    side:SetWide(S(220))
    side:Dock(LEFT)
    side:DockPadding(S(12), S(96), S(12), S(12))
    function side:Paint(w, h)
        draw.RoundedBoxEx(S(12), 0, 0, w, h, UI.Side, true, false, true, false)
        draw.SimpleText(UI.Fit(JF.Get("menu_title"), "JobForge.B32", w - S(32)), "JobForge.B32", S(20), S(38), UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        UI.Text(subtitle, "JobForge.16", S(20), S(64), UI.Ember, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
    bottom(side)

    local body = vgui.Create("DPanel", box)
    body:Dock(FILL)
    body:DockPadding(S(28), S(24), S(52), S(24))
    body:SetPaintBackground(false)

    local close = vgui.Create("DButton", box)
    close:SetText("")
    close:SetSize(S(32), S(32))
    function box:PerformLayout(w) close:SetPos(w - S(40), S(10)) end
    function close:Paint(w, h)
        draw.RoundedBox(S(6), 0, 0, w, h, UI.Mix(UI.Back, UI.Bad, UI.Hover(self)))
        draw.SimpleText("X", "JobForge.B16", w / 2, h / 2, UI.Cream, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    function close:DoClick() window:Remove() end

    for _, tab in ipairs(tabs) do
        local button = vgui.Create("DButton", side)
        button:SetText("")
        button:SetTall(S(44))
        button:Dock(TOP)
        button:DockMargin(0, 0, 0, S(4))
        function button:Paint(w, h)
            local on, fade = window.Tab == tab[1], UI.Hover(self)
            if on or fade > 0.01 then draw.RoundedBox(S(8), 0, 0, w, h, UI.Mix(UI.Side, UI.Raised, on and 1 or fade * 0.6)) end
            if on then draw.RoundedBox(S(2), 0, h * 0.25, S(4), h * 0.5, UI.Ember) end
            UI.Text(tab[2], on and "JobForge.B18" or "JobForge.18", S(16), h / 2, UI.Mix(UI.Muted, UI.Cream, on and 1 or fade), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            local badge = tab[3] and tab[3]() or 0
            if badge > 0 then UI.Pill(tostring(badge), UI.Ember, w - S(10), h / 2 - S(11), true) end
        end
        function button:DoClick()
            surface.PlaySound("ui/buttonclick.wav")
            window:Go(tab[1])
        end
    end

    function window:Go(name, ...)
        self.Page, self.Tab, self.Args = name, JF.Pages[name].tab or name, {...}
        self.Refreshes, self.Update = JF.Pages[name].refresh, nil
        body:Clear()
        JF.Pages[name].build(body, ...)
    end
    window:Go(tabs[1][1])
    return window
end

function UI.Empty(body, text)
    local box = vgui.Create("DPanel", body)
    box:Dock(FILL)
    function box:Paint(w, h)
        draw.RoundedBox(S(10), 0, 0, w, h, UI.Side)
        UI.Text(UI.Fit(text, "JobForge.20", w - S(40)), "JobForge.20", w / 2, h / 2, UI.Muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

function UI.PageTop(body, title, help, buttonText, onClick)
    local top = vgui.Create("DPanel", body)
    top:SetTall(S(52))
    top:Dock(TOP)
    top:DockMargin(0, 0, 0, S(18))
    top:DockPadding(0, S(4), S(8), S(8))
    function top:Paint(w, h)
        UI.Text(title, "JobForge.B32", 0, S(16), UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        UI.Text(UI.Fit(help, "JobForge.16", w - S(buttonText and 220 or 40)), "JobForge.16", 0, S(42), UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
    if buttonText then UI.Button(top, buttonText, "main", onClick):Dock(RIGHT) end
    return top
end
