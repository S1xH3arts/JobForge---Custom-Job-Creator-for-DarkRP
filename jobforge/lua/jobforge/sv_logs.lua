local JF = JobForge

function JF.Log(kind, ply, text)
    local sid = IsValid(ply) and (ply:SteamID64() or "") or ""
    local name = IsValid(ply) and ply:Nick() or "Server"
    JF.SaveLog(sid, name, kind, text)
    if DarkRP.log then DarkRP.log("[JobForge] " .. name .. " " .. text, Color(240, 122, 48)) end
    if JF.Get("d_" .. kind) then JF.Discord(kind, name, sid, text) end
end

local titles = {
    created = {"Job bought", 8306798}, edited = {"Job edited", 15235632}, deleted = {"Job deleted", 14833740},
    waiting = {"Needs approval", 15235632}, rent = {"Rental", 8306798}, market = {"Marketplace", 5939172}, staff = {"Staff", 9936031}, test = {"Test", 8306798},
}
local queue, sending, request = {}, false, nil

local function getRequest()
    if request then return request end
    if util.IsBinaryModuleInstalled then
        if util.IsBinaryModuleInstalled("chttp") and pcall(require, "chttp") and CHTTP then request = CHTTP end
        if not request and util.IsBinaryModuleInstalled("reqwest") and pcall(require, "reqwest") and reqwest then request = reqwest end
    end
    request = request or HTTP
    return request
end

local function plain(text)
    return (string.gsub(text, "([\\%*_`~|%[%]%(%)<>#@])", "\\%1"))
end

local function sendNext()
    if sending or #queue == 0 then return end
    local url = JF.Get("webhook")
    if url == "" then queue = {} return end
    local item = table.remove(queue, 1)
    sending = true

    local finished = false
    local function finish(ok, problem)
        if finished then return end
        finished = true
        if not ok then print("[JobForge] Discord message failed: " .. problem) end
        if item.callback then item.callback(ok, problem) end
        timer.Simple(2, function()
            sending = false
            sendNext()
        end)
    end

    getRequest()({
        url = url, method = "POST", type = "application/json",
        headers = {["User-Agent"] = "JobForge (Garry's Mod addon, " .. JF.Version .. ")"},
        body = item.body,
        success = function(code)
            if code >= 200 and code < 300 then return finish(true) end
            if code == 404 or code == 401 then return finish(false, "Discord doesn't recognise that webhook link.") end
            if code == 403 then return finish(false, "Discord refused it. Your server may need the chttp module or a webhook proxy.") end
            finish(false, "Discord answered with error " .. code .. ".")
        end,
        failed = function(problem) finish(false, "Couldn't reach Discord (" .. tostring(problem) .. ").") end,
    })
end

function JF.Discord(kind, name, sid, text, callback)
    if JF.Get("webhook") == "" or #queue >= 50 then return end
    local title = titles[kind]
    table.insert(queue, {callback = callback, body = util.TableToJSON({
        username = "JobForge",
        allowed_mentions = {parse = {}},
        embeds = {{
            title = title[1], color = title[2], description = plain(string.sub(name .. " " .. text, 1, 1200)),
            footer = {text = GetHostName() .. (sid ~= "" and ("  |  " .. sid) or "")},
        }},
    })})
    sendNext()
end
