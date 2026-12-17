local JF = JobForge
local UI = JF.UI

JF.ShowHUD = CreateClientConVar("jobforge_hud", "1", true, false, "Show your JobForge credits on screen")

local hud, payAt = nil, nil

function JF.SetPayout(left) payAt = left and CurTime() + left or nil JF.RefreshHUD() end

function JF.HUDPosition(place, x, y, w, h, screenW, screenH)
    local px = string.find(place, "left", 1, true) and x or string.find(place, "right", 1, true) and screenW - w - x or (screenW - w) / 2
    local py = string.find(place, "top", 1, true) and y or string.find(place, "bottom", 1, true) and screenH - h - y or (screenH - h) / 2
    return px, py
end

local fontSize
local function makeFonts(scale)
    if fontSize == scale then return end
    fontSize = scale
    surface.CreateFont("JobForge.HUD", {font = "Roboto", size = math.Round(24 * scale), weight = 800, extended = true})
    surface.CreateFont("JobForge.HUDSmall", {font = "Roboto", size = math.Round(16 * scale), weight = 500, extended = true})
end

function JF.RefreshHUD()
    hud = nil
    if not JF.Synced or not JF.Get("hud_on") or JF.Get("currency") ~= "credits" then return end
    local balance = tonumber(JF.Balances.credits)
    if not balance then return end

    local scale = math.Clamp(ScrH() / 1080, 0.6, 2.5) * JF.Get("hud_size") / 100
    makeFonts(scale)
    local new = {
        label = JF.L(JF.Get("hud_label")), value = JF.Format(balance, "credits"),
        pad = math.Round(12 * scale), gap = math.Round(8 * scale), line = math.Round(20 * scale),
        timer = (payAt or JF.Can(LocalPlayer(), "settings")) and JF.Get("hud_timer") or "never", scale = scale,
        key = input.GetKeyCode(input.LookupBinding("+menu_context") or "c"),
        back = Color(UI.Back.r, UI.Back.g, UI.Back.b, JF.Get("hud_opacity") * 2.55),
    }
    surface.SetFont("JobForge.HUDSmall")
    new.labelW = new.label ~= "" and (surface.GetTextSize(new.label)) + new.gap or 0
    local timerW = (surface.GetTextSize(JF.L("Next payout in 00:00:00")))
    surface.SetFont("JobForge.HUD")
    new.w = math.max(new.labelW + (surface.GetTextSize(new.value)), new.timer == "never" and 0 or timerW) + new.pad * 2
    new.h = math.Round(40 * scale)
    hud = new
end
hook.Add("OnScreenSizeChanged", "JobForge.HUD", function() fontSize = nil JF.RefreshHUD() end)

local lastSecond, timerText
local function payoutText()
    if not payAt then return JF.L("Payouts are off") end
    local left = math.max(0, math.ceil(payAt - CurTime()))
    if left ~= lastSecond then
        lastSecond = left
        local time = left >= 3600 and string.format("%d:%02d:%02d", math.floor(left / 3600), math.floor(left / 60) % 60, left % 60)
            or string.format("%d:%02d", math.floor(left / 60), left % 60)
        timerText = JF.L("Next payout in") .. " " .. time
    end
    return timerText
end

hook.Add("HUDPaint", "JobForge.HUD", function()
    local h = hud
    if not h or not JF.ShowHUD:GetBool() or IsValid(JF.Window) then return end
    if hook.Run("HUDShouldDraw", "JobForgeCredits") == false then return end

    local place, x, y = JF.Get("hud_place"), JF.Get("hud_x"), JF.Get("hud_y")
    local px, py = JF.HUDPosition(place, x, y, h.w, h.h, ScrW(), ScrH())

    local open = h.timer == "always"
    if h.timer == "hover" then
        open = h.key and h.key > 0 and input.IsKeyDown(h.key) and not LocalPlayer():IsTyping() and not gui.IsConsoleVisible()
        if not open and vgui.CursorVisible() then
            local mx, my = input.GetCursorPos()
            local edge = 10 + (h.wasOpen and h.line or 0)
            open = mx >= px - 10 and mx <= px + h.w + 10 and my >= py - edge and my <= py + h.h + edge
        end
    end
    h.wasOpen = open
    local tall = h.h + (open and h.line or 0)
    if open then px, py = JF.HUDPosition(place, x, y, h.w, tall, ScrW(), ScrH()) end

    if h.back.a > 0 then draw.RoundedBox(8, px, py, h.w, tall, h.back) end
    if h.label ~= "" then draw.SimpleText(h.label, "JobForge.HUDSmall", px + h.pad, py + h.h / 2, UI.Muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
    draw.SimpleText(h.value, "JobForge.HUD", px + h.pad + h.labelW, py + h.h / 2, UI.Ember, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    if open then draw.SimpleText(payoutText(), "JobForge.HUDSmall", px + h.pad, py + h.h + h.line / 2 - h.pad / 3, UI.Cream, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
end)
