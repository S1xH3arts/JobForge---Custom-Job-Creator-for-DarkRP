local JF = JobForge

JF.Themes = {
    charcoal = {name = "Charcoal", {24, 22, 21}, {31, 28, 27}, {40, 37, 35}, {56, 51, 47}, {66, 60, 55}},
    midnight = {name = "Midnight blue", {17, 21, 32}, {22, 27, 41}, {29, 36, 54}, {41, 50, 73}, {51, 62, 89}},
    forest   = {name = "Forest", {17, 24, 20}, {22, 31, 26}, {30, 41, 35}, {42, 57, 49}, {53, 70, 61}},
    plum     = {name = "Plum", {25, 18, 28}, {32, 23, 36}, {43, 31, 48}, {59, 44, 66}, {71, 54, 79}},
    black    = {name = "Black", {10, 10, 11}, {16, 16, 17}, {25, 25, 27}, {40, 40, 43}, {51, 51, 55}},
}

JF.HUDPlaces = {
    ["top left"] = {name = "Top left"}, ["top"] = {name = "Top middle"}, ["top right"] = {name = "Top right"},
    ["left"] = {name = "Left side"}, ["right"] = {name = "Right side"},
    ["bottom left"] = {name = "Bottom left"}, ["bottom"] = {name = "Bottom middle"}, ["bottom right"] = {name = "Bottom right"},
}
JF.HUDTimers = {hover = {name = "Holding C or hovering"}, always = {name = "Always"}, never = {name = "Never"}}

JF.MarketModes = {
    free = {name = "Owner picks, between min and max"},
    paid = {name = "What they paid, plus a little"},
}

JF.SettingDefs, JF.SettingOrder = {}, {}
JF.SettingValues = JF.SettingValues or {}

function JF.RegisterSetting(def)
    if not JF.SettingDefs[def.key] then table.insert(JF.SettingOrder, def.key) end
    JF.SettingDefs[def.key] = def
end

function JF.Get(key)
    local value = JF.SettingValues[key]
    if value ~= nil then return value end
    return JF.SettingDefs[key].default
end

function JF.CleanSetting(key, value)
    local def = JF.SettingDefs[key]
    if not def then return nil end

    if def.type == "bool" then
        if isbool(value) then return value end
    elseif def.type == "number" then
        value = tonumber(value)
        if not value or value ~= value then return nil end
        return math.Clamp(math.floor(value), def.min or 0, def.max or 1000000000)
    elseif def.type == "choice" then
        if isstring(value) and def.options()[value] then return value end
    elseif def.type == "color" then
        if not istable(value) then return nil end
        local out = {}
        for i = 1, 3 do
            local c = tonumber(value[i])
            if not c or c ~= c then return nil end
            out[i] = math.Clamp(math.floor(c), 0, 255)
        end
        return out
    elseif def.type == "text" then
        if not isstring(value) or #value > (def.length or 400) or not utf8.len(value) then return nil end
        value = string.Trim((string.gsub(value, "[%z\1-\31\127]", "")))
        if def.check and not def.check(value) then return nil end
        return value
    end
    return nil
end

function JF.GetList(key)
    local out = {}
    for word in string.gmatch(string.lower(JF.Get(key)), "[^,]+") do
        word = string.Trim(word)
        if word ~= "" then table.insert(out, word) end
    end
    return out
end

JF.Perms = {
    {"jobs", "Manage jobs"},
    {"credits", "Give credits"},
    {"catalog", "Weapons and models"},
    {"settings", "Settings and NPCs"},
    {"logs", "See logs"},
}
JF.Perks = {
    {"discount", "Discount (%)", 100},
    {"payout", "Extra credits from payouts (%)", 1000},
    {"bonus", "Higher limits for health, speed and so on (%)", 1000},
    {"max_jobs", "Jobs they can own", 100},
    {"max_weapons", "Weapons per job", 50},
    {"max_models", "Player models per job", 20},
    {"max_members", "Friends per job", 50},
}

local function defaultRanks()
    return {owner = {perms = {jobs = true, credits = true, catalog = true, settings = true, logs = true}}}
end
JF.Ranks = JF.Ranks or defaultRanks()

function JF.CleanRank(raw)
    if not istable(raw) then return nil end
    local out = {perms = {}}
    for _, perk in ipairs(JF.Perks) do
        local value = tonumber(raw[perk[1]])
        if value and value == value then out[perk[1]] = math.Clamp(math.floor(value), 0, perk[3]) end
    end
    for _, perm in ipairs(JF.Perms) do
        if istable(raw.perms) and raw.perms[perm[1]] == true then out.perms[perm[1]] = true end
    end
    return out
end

function JF.CleanRankName(name)
    if not isstring(name) then return nil end
    name = string.lower(string.Trim(name))
    return #name <= 40 and string.match(name, "^[%w_%- ]+$") and name or nil
end

local function rankOf(ply) return JF.Ranks[string.lower(ply:GetUserGroup())] end

function JF.Can(ply, perm)
    if not IsValid(ply) then return false end
    if ply:IsSuperAdmin() then return true end
    local rank = rankOf(ply)
    return rank ~= nil and rank.perms[perm] == true
end

function JF.IsAdmin(ply)
    if not IsValid(ply) then return false end
    if ply:IsSuperAdmin() then return true end
    local rank = rankOf(ply)
    return rank ~= nil and next(rank.perms) ~= nil
end

function JF.Limit(ply, key)
    local base = JF.SettingDefs[key] and JF.Get(key) or 0
    local rank = rankOf(ply)
    local value = rank and rank[key] or base
    if JF.Can(ply, "jobs") then
        value = math.max(value, base)
        for _, other in pairs(JF.Ranks) do value = math.max(value, other[key] or 0) end
    end
    return value
end

function JF.Discounted(amount, ply)
    local rank = rankOf(ply)
    return math.floor(amount * (100 - (rank and rank.discount or 0)) / 100)
end

function JF.CanBuy(ply)
    if JF.Can(ply, "jobs") then return true end
    if not JF.Get("enabled") then return false end
    local ranks = JF.GetList("create_ranks")
    return #ranks == 0 or table.HasValue(ranks, string.lower(ply:GetUserGroup()))
end

JF.Catalog = JF.Catalog or {weapons = {}, models = {}, categories = {}}
local ruleModes = {everyone = true, only = true, except = true, nobody = true}

function JF.CleanCatalogItem(kind, item)
    if not istable(item) then return nil end
    local mode = ruleModes[item.mode or ""] and item.mode or nil
    local who = ""
    if (mode == "only" or mode == "except") and isstring(item.who) and #item.who <= 1000 and utf8.len(item.who) then
        who = string.Trim((string.gsub(item.who, "[%z\1-\31\127]", " ")))
    end
    if kind == "categories" then return {mode = mode or "everyone", who = who} end

    if not isbool(item.on) then return nil end
    local price = tonumber(item.price)
    if not price or price ~= price then return nil end
    local clean = {on = item.on, price = math.Clamp(math.floor(price), 0, 1000000000)}
    if kind == "weapons" and mode then clean.mode, clean.who = mode, who end
    return clean
end

function JF.ApplySettings(data)
    JF.SettingValues, JF.Catalog = {}, {weapons = {}, models = {}, categories = {}}
    for key, value in pairs(data) do
        if JF.SettingDefs[key] then JF.SettingValues[key] = JF.CleanSetting(key, value) end
    end
    JF.Secrets = istable(data.secrets) and data.secrets or {}

    if istable(data.ranks) then
        JF.Ranks = {}
        for name, rank in pairs(data.ranks) do
            name = JF.CleanRankName(name)
            if name then JF.Ranks[name] = JF.CleanRank(rank) end
        end
    else
        JF.Ranks = defaultRanks()
        for word in string.gmatch(isstring(data.admin_groups) and string.lower(data.admin_groups) or "", "[^,]+") do
            local name = JF.CleanRankName(word)
            if name and name ~= "superadmin" then JF.Ranks[name] = table.Copy(defaultRanks().owner) end
        end
    end

    for kind, items in pairs(istable(data.catalog) and data.catalog or {}) do
        if JF.Catalog[kind] and istable(items) then
            for id, item in pairs(items) do
                if isstring(id) then JF.Catalog[kind][id] = JF.CleanCatalogItem(kind, item) end
            end
        end
    end
    JF.SettingsChanged()
end

function JF.SettingsChanged()
    JF.ClearCatalogs()
    JF.ApplyCategory()
    if CLIENT then
        JF.UI.ApplyLook()
        JF.HideUnused()
        JF.RefreshHUD()
    end
end

function JF.ExportSettings(forClient)
    local out = table.Copy(JF.SettingValues)
    out.catalog, out.ranks = JF.Catalog, JF.Ranks
    if forClient then
        out.secrets = {}
        for key, def in pairs(JF.SettingDefs) do
            if def.secret then
                out.secrets[key] = (out[key] or "") ~= ""
                out[key] = nil
            end
        end
    end
    return out
end

function JF.ResetSettings()
    JF.ApplySettings({})
end

local function setting(group, key, kind, default, label, extra)
    local def = {group = group, key = key, type = kind, default = default, label = label}
    for k, v in pairs(extra or {}) do def[k] = v end
    JF.RegisterSetting(def)
end

setting("General", "currency", "choice", "credits", "Currency jobs are bought with", {options = function() return JF.Currencies end})
setting("General", "base_price", "number", 2500, "Base price of any job")
setting("General", "edit_price", "number", 250, "Price to edit a job, plus the cost of anything added")
setting("General", "max_jobs", "number", 3, "Jobs each player can own", {min = 1, max = 50})
setting("General", "approval", "bool", false, "New and edited jobs need admin approval")
setting("General", "refund", "number", 0, "Refund when a player deletes a job (%)", {max = 100})
setting("General", "open_anywhere", "bool", false, "Open with !jobforge from anywhere (no NPC needed)")
setting("General", "enabled", "bool", true, "JobForge is open for players")
setting("General", "create_ranks", "text", "", "Only these ranks can buy jobs (empty = everyone)")
setting("General", "credits_name", "text", "cr", "Short name for JobForge credits", {length = 20})
setting("General", "chat_command", "text", "!jobforge", "Chat command that opens the menu", {length = 30, check = function(text) return string.match(text, "^%S+$") ~= nil end})
setting("General", "admin_command", "text", "!jfadmin", "Chat command that opens the admin panel", {length = 30, check = function(text) return string.match(text, "^%S+$") ~= nil end})
setting("Loading", "online_only", "bool", true, "Only load jobs while the owner or a friend is online")
setting("Loading", "unload_minutes", "number", 5, "Minutes to keep a job loaded after they leave", {max = 1440})
setting("Loading", "max_total", "number", 1000, "Most custom jobs the server will store", {min = 1, max = 20000})
setting("Loading", "limit_days", "number", 0, "Days to fix a job that's outside the limits before it's blocked (0 = never)", {max = 365})
setting("Look", "show_others", "bool", false, "Show other people's custom jobs in the F4 menu")
setting("Look", "category_name", "text", JF.Config.Category, "F4 category name", {length = 40, check = function(text) return text ~= "" end})
setting("Look", "menu_title", "text", "JobForge", "Title at the top of the menu", {length = 24, check = function(text) return text ~= "" end})
setting("Look", "theme", "choice", "charcoal", "Menu theme", {options = function() return JF.Themes end})
setting("Look", "accent", "color", {240, 122, 48}, "Button and highlight colour")
setting("Look", "blur", "bool", true, "Blur the game behind the menu")
setting("Look", "dim", "number", 40, "Darken the game behind the menu (%)", {max = 95})
setting("Look", "menu_size", "number", 100, "Menu size (%)", {min = 80, max = 120})
setting("Look", "animations", "bool", true, "Fade and hover animations")
setting("General", "setup_done", "bool", false, "First-time setup finished", {hidden = true})
setting("HUD and payouts", "hud_on", "bool", true, "Show players their credits on screen")
setting("HUD and payouts", "hud_place", "choice", "top right", "Where it goes", {options = function() return JF.HUDPlaces end})
setting("HUD and payouts", "hud_x", "number", 20, "Distance from the side", {max = 2000})
setting("HUD and payouts", "hud_y", "number", 20, "Distance from the top or bottom", {max = 1200})
setting("HUD and payouts", "hud_size", "number", 100, "Size (%)", {min = 60, max = 160})
setting("HUD and payouts", "hud_opacity", "number", 80, "Background (%, 0 = none)", {max = 100})
setting("HUD and payouts", "hud_label", "text", "Credits", "Text before the number", {length = 20})
setting("HUD and payouts", "hud_timer", "choice", "hover", "Show the payout timer", {options = function() return JF.HUDTimers end})
setting("HUD and payouts", "pay_on", "bool", false, "Give players JobForge credits for playing")
setting("HUD and payouts", "pay_amount", "number", 50, "Credits each time")
setting("HUD and payouts", "pay_minutes", "number", 30, "Minutes between payouts", {min = 1, max = 1440})
setting("HUD and payouts", "pay_afk", "number", 10, "Skip players away for this many minutes (0 = pay anyway)", {max = 1440})
setting("Marketplace", "market_on", "bool", false, "Players can sell their custom jobs to each other")
setting("Marketplace", "market_mode", "choice", "free", "How the price is set", {options = function() return JF.MarketModes end})
setting("Marketplace", "market_min", "number", 500, "Lowest price")
setting("Marketplace", "market_max", "number", 100000, "Highest price")
setting("Marketplace", "market_percent", "number", 5, "Extra on top of what they paid (%)", {max = 100})
setting("Marketplace", "market_free_friend", "bool", true, "A buyer can add 1 friend for free")
setting("Discord", "d_market", "bool", true, "A job was sold or put up for sale")
setting("Rentals", "rent_on", "bool", false, "Jobs run out and have to be renewed")
setting("Rentals", "rent_days", "number", 30, "Days a job lasts", {min = 1, max = 3650})
setting("Rentals", "rent_cost", "number", 100, "Renewal price (% of what the job is worth)", {max = 1000})
setting("Rentals", "rent_warn", "number", 3, "Warn the owner this many days before", {max = 60})
setting("Discord", "webhook", "text", "", "Webhook link", {length = 300, secret = true, super = true, check = function(text)
    return text == "" or string.match(text, "^https?://%S+$") ~= nil
end})
setting("Discord", "d_waiting", "bool", true, "A job needs approval")
setting("Discord", "d_created", "bool", true, "A job was bought")
setting("Discord", "d_edited", "bool", false, "A job was edited")
setting("Discord", "d_deleted", "bool", true, "A job was deleted")
setting("Discord", "d_rent", "bool", false, "A rental was renewed or ran out")
setting("Discord", "d_staff", "bool", true, "Staff changed something")
setting("Own currency", "custom_name", "text", "", "Name shown after the amount", {length = 30, super = true})
local function methodName(text) return text == "" or string.match(text, "^[%a_][%w_]*$") ~= nil end
setting("Own currency", "custom_get", "text", "", "Player function that returns the balance, like GetPoints", {length = 60, super = true, check = methodName})
setting("Own currency", "custom_add", "text", "", "Player function that adds an amount, like AddPoints", {length = 60, super = true, check = methodName})
setting("General", "log_days", "number", 30, "Days to keep player logs", {min = 1, max = 3650})
setting("General", "banned_words", "text", "admin, moderator, server owner", "Words not allowed in job names")
setting("NPC", "npc_name", "text", "Job Forge", "Name above the NPC")
setting("NPC", "npc_subtitle", "text", "Design your own job", "Line under the name")
setting("NPC", "npc_model", "text", "models/humans/group03/male_07.mdl", "NPC model", {check = function(path)
    return string.match(string.lower(path), "^models/[%w_%-%./ ]+%.mdl$") ~= nil and not string.find(path, "..", 1, true)
end})
setting("Weapons", "max_weapons", "number", 5, "Weapons per job", {max = 20})
setting("Models", "max_models", "number", 1, "Player models per job", {min = 1, max = 10})
setting("Models", "auto_models", "bool", true, "Offer new player models automatically")
setting("Models", "auto_model_price", "number", 750, "Default price of those models")
setting("Workshop", "ws_on", "bool", true, "Players can import models from the Workshop")
setting("Workshop", "ws_approval", "bool", true, "Jobs with Workshop models need admin approval")
setting("Workshop", "ws_max_mb", "number", 50, "Biggest addon allowed (MB)", {min = 1, max = 2000})
setting("Workshop", "ws_price", "number", 1000, "Price per addon")
setting("Workshop", "ws_price_mb", "number", 100, "Extra price per MB")
setting("Workshop", "ws_own", "bool", true, "Players can import addons they uploaded themselves")
setting("Workshop", "ws_banned", "text", "", "Banned addon IDs", {length = 8000, check = function(text) return string.match(text, "^[%d, ]*$") ~= nil end})
setting("Crew", "max_members", "number", 4, "Friends that can share a job", {max = 20})
setting("Crew", "friend_pays", "bool", true, "Owners can invite friends who pay for their own place")
setting("Crew", "friend_refund", "number", 50, "Back to a friend who paid if they're removed (%)", {max = 90})
setting("Crew", "member_percent", "number", 25, "Extra cost per friend (% of the job)", {max = 1000})

JF.Fields, JF.FieldOrder = {}, {}

function JF.RegisterField(def)
    if not JF.Fields[def.id] then table.insert(JF.FieldOrder, def.id) end
    JF.Fields[def.id] = def

    local key = "f_" .. def.id
    if def.type == "number" then
        setting("Job options", key .. "_on", "bool", true, def.label .. ": available")
        setting("Job options", key .. "_max", "number", def.max, def.label .. ": highest allowed", {min = def.min})
        if not def.both then setting("Job options", key .. "_free", "number", def.default, def.label .. ": free up to", {min = def.min}) end
        setting("Job options", key .. "_price", "number", def.price, def.label .. (def.both and ": price per point changed" or ": price per point above that"))
    else
        setting("Job options", key .. "_on", "bool", true, def.label .. ": available")
        setting("Job options", key .. "_price", "number", def.price, def.label .. ": price")
    end
end

function JF.FieldOn(def) return JF.Get("f_" .. def.id .. "_on") end

function JF.FieldMax(def, ply)
    local max = JF.Get("f_" .. def.id .. "_max")
    if ply and not def.noBonus then max = math.floor(max * (100 + JF.Limit(ply, "bonus")) / 100) end
    return math.max(def.min, def.default, max)
end

function JF.FieldPrice(def, value)
    local price = JF.Get("f_" .. def.id .. "_price")
    if not JF.FieldOn(def) then return 0 end
    if def.both then return math.abs((value or def.default) - def.default) * price end
    if def.type == "number" then
        return math.max(0, (value or def.default) - JF.Get("f_" .. def.id .. "_free")) * price
    end
    return value and price or 0
end

JF.RegisterField{id = "salary", label = "Salary", type = "number", min = 0, max = 250, default = 45, price = 20}
JF.RegisterField{
    id = "health", label = "Starting health", type = "number", min = 1, max = 200, default = 100, price = 30,
    onSpawn = function(ply, value)
        ply:SetMaxHealth(value)
        ply:SetHealth(value)
    end
}
JF.RegisterField{
    id = "armor", label = "Starting armor", type = "number", min = 0, max = 100, default = 0, price = 25,
    onSpawn = function(ply, value)
        if value > 0 then ply:SetArmor(value) end
    end
}
JF.RegisterField{
    id = "speed", label = "Speed (%)", type = "number", min = 50, max = 130, default = 100, price = 60,
    onSpawn = function(ply, value)
        if value == 100 then return end
        ply:SetWalkSpeed(ply:GetWalkSpeed() * value / 100)
        ply:SetRunSpeed(ply:GetRunSpeed() * value / 100)
    end
}
JF.RegisterField{
    id = "jump", label = "Jump power (%)", type = "number", min = 50, max = 150, default = 100, price = 40,
    onSpawn = function(ply, value)
        if value ~= 100 then ply:SetJumpPower(ply:GetJumpPower() * value / 100) end
    end
}
JF.RegisterField{id = "size", label = "Size (%)", type = "number", min = 80, max = 115, default = 100, price = 80, both = true, noBonus = true}
JF.RegisterField{
    id = "ammo", once = true, label = "Starting ammo per weapon", type = "number", min = 0, max = 300, default = 0, price = 4,
    onSpawn = function(ply, value, job)
        if value <= 0 then return end
        local given = {}
        for _, class in ipairs(job.spec.weapons) do
            local weapon = ply:GetWeapon(class)
            local ammo = IsValid(weapon) and weapon:GetPrimaryAmmoType() or -1
            if ammo >= 0 and not given[ammo] then
                given[ammo] = true
                ply:GiveAmmo(value, ammo, true)
            end
        end
    end
}
JF.RegisterField{id = "license", label = "Gun license", type = "bool", default = false, price = 1500}
JF.RegisterField{id = "nofall", label = "No fall damage", type = "bool", default = false, price = 2000}

local cache = {}

local function finish(kind, all, key)
    local offered, byKey, allByKey = {}, {}, {}
    for _, item in ipairs(all) do
        allByKey[item[key]] = item
        local changed = JF.Catalog[kind][item[key]]
        if changed then
            item.on, item.price, item.mode, item.who = changed.on, changed.price, changed.mode, changed.who
        end
        if item.on then
            table.insert(offered, item)
            byKey[item[key]] = item
        end
    end
    local function order(a, b)
        if a.price ~= b.price then return a.price < b.price end
        return a[key] < b[key]
    end
    table.sort(offered, order)
    table.sort(all, function(a, b)
        if a.on ~= b.on then return a.on end
        return order(a, b)
    end)
    cache[kind] = {all = all, offered = offered, byKey = byKey, allByKey = allByKey}
end

local function buildWeapons()
    local all, seen = {}, {}
    local spawnlist = list.Get("Weapon")

    local function add(class, name, price, on)
        if seen[class] then return end
        local stored = weapons.GetStored(class)
        if not stored and not spawnlist[class] then return end
        seen[class] = true
        name = name or (stored and stored.PrintName) or (spawnlist[class] and spawnlist[class].PrintName)
        if not isstring(name) or name == "" then name = class end
        local category = stored and stored.Category or (spawnlist[class] and spawnlist[class].Category)
        if not isstring(category) or category == "" then category = "Other" end
        table.insert(all, {class = class, name = name, model = stored and stored.WorldModel or JF.Config.WeaponIcons[class], category = category, price = price, on = on and not JF.Config.WeaponBlacklist[class]})
    end

    for _, w in ipairs(JF.Config.Weapons) do add(w.class, w.name, w.price, true) end

    for _, swep in ipairs(weapons.GetList()) do
        local class = swep.ClassName
        if class and swep.Spawnable then
            local price, on = 1500, false
            for _, pack in ipairs(JF.Config.WeaponPacks) do
                if string.StartWith(class, pack.prefix) then
                    price, on = pack.price, not swep.AdminOnly
                    break
                end
            end
            add(class, nil, price, on)
        end
    end
    for class in pairs(spawnlist) do add(class, nil, 1500, false) end

    finish("weapons", all, "class")
end

function JF.TidyName(name)
    name = string.gsub(name, "[_%s]+", " ")
    return (string.gsub(name, "(%S)(%S*)", function(a, b) return string.upper(a) .. b end))
end

local function buildModels()
    local all, seen = {}, {}

    local function add(path, name, price, on)
        path = string.lower(path)
        if seen[path] then return end
        seen[path] = true
        table.insert(all, {path = path, name = name, price = price, on = on and not JF.Config.ModelBlacklist[path]})
    end

    for _, m in ipairs(JF.Config.Models) do add(m.path, m.name, m.price, true) end

    local found = {}
    for name, path in pairs(player_manager.AllValidModels()) do
        table.insert(found, {name = name, path = path})
    end
    table.sort(found, function(a, b) return a.name < b.name end)
    for _, m in ipairs(found) do add(m.path, JF.TidyName(m.name), JF.Get("auto_model_price"), JF.Get("auto_models")) end

    finish("models", all, "path")
end

local function get(kind, build)
    if not cache[kind] then build() end
    return cache[kind]
end

function JF.GetWeapons() local c = get("weapons", buildWeapons) return c.offered, c.byKey end
function JF.GetModels() local c = get("models", buildModels) return c.offered, c.byKey end
function JF.GetAllWeapons() return get("weapons", buildWeapons).all end
function JF.GetAllModels() return get("models", buildModels).all end

function JF.GetWeapon(class) return get("weapons", buildWeapons).allByKey[class] end

function JF.GetWeaponCategories()
    local out, seen = {}, {}
    for _, w in ipairs(JF.GetAllWeapons()) do
        if not seen[w.category] then
            seen[w.category] = {name = w.category, count = 0}
            table.insert(out, seen[w.category])
        end
        seen[w.category].count = seen[w.category].count + 1
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function listed(ply, who)
    local rank, sid64, sid = string.lower(ply:GetUserGroup()), ply:SteamID64(), string.lower(ply:SteamID())
    for word in string.gmatch(string.lower(who or ""), "[^,]+") do
        word = string.Trim(word)
        if word ~= "" and (word == rank or word == sid64 or word == sid) then return true end
    end
    return false
end

function JF.CanHaveWeapon(ply, class)
    local weapon = JF.GetWeapon(class)
    if not weapon or JF.Can(ply, "jobs") then return true end
    local rule = weapon.mode and weapon or JF.Catalog.categories[weapon.category]
    if not rule or rule.mode == "everyone" then return true end
    if rule.mode == "only" then return listed(ply, rule.who) end
    if rule.mode == "except" then return not listed(ply, rule.who) end
    return false
end

function JF.ClearCatalogs()
    cache = {}
end
hook.Add("InitPostEntity", "JobForge.Catalogs", JF.ClearCatalogs)

local function cleanText(text, keepLines)
    if not isstring(text) or #text > 4096 or not utf8.len(text) then return nil end
    text = string.gsub(text, "\r", "")
    text = string.gsub(text, keepLines and "[%z\1-\9\11-\31\127]" or "[%z\1-\31\127]", "")
    text = string.gsub(text, "\226\128[\139-\143\168-\174]", "")
    text = string.gsub(text, "\226\129[\160-\175]", "")
    text = string.gsub(text, "\239\187\191", "")
    text = string.gsub(text, "\194\173", "")
    return string.Trim(text)
end

local function bannedWord(text)
    text = string.lower(text)
    for _, word in ipairs(JF.GetList("banned_words")) do
        if string.find(text, word, 1, true) then return word end
    end
end

local function int(value, low, high)
    value = tonumber(value)
    if not value or value ~= value then return nil end
    value = math.floor(value)
    if value < low or value > high then return nil end
    return value
end

function JF.IsSteamID64(sid)
    return isstring(sid) and #sid == 17 and string.match(sid, "^7656119%d+$") ~= nil
end

function JF.IsServerModel(path)
    if get("models", buildModels).allByKey[path] then return true end
    return SERVER and game.IsDedicated() and not JF.IsModelMounted(path) and file.Exists(path, "GAME")
end

function JF.DefaultSpec(name)
    local spec = {
        name = name or "", description = "", color = {240, 122, 48},
        fields = {}, weapons = {}, models = {}, members = {}
    }
    for _, id in ipairs(JF.FieldOrder) do spec.fields[id] = JF.Fields[id].default end
    return spec
end

function JF.CleanSpec(raw, ownerSid, ply)
    if not istable(raw) then return nil, "That job couldn't be read." end
    local spec = {fields = {}, weapons = {}, models = {}, members = {}}

    local name = cleanText(raw.name)
    if not name then return nil, "The job name has characters that aren't allowed." end
    name = string.Trim((string.gsub(name, "^#+", "")))
    local length = utf8.len(name)
    if length < 3 or length > 24 then return nil, "The job name must be 3 to 24 characters." end

    local description = cleanText(raw.description, true)
    if not description then return nil, "The description has characters that aren't allowed." end
    if utf8.len(description) > 300 then return nil, "The description can be up to 300 characters." end

    local bad = bannedWord(name) or bannedWord(description)
    if bad then return nil, "\"" .. bad .. "\" can't be used in a job name or description." end
    spec.name, spec.description = name, description

    if not istable(raw.color) then return nil, "Pick a colour." end
    spec.color = {}
    for i = 1, 3 do
        local c = int(raw.color[i], 0, 255)
        if not c then return nil, "Pick a colour." end
        spec.color[i] = c
    end

    local fields = istable(raw.fields) and raw.fields or {}
    for _, id in ipairs(JF.FieldOrder) do
        local def = JF.Fields[id]
        if def.type == "number" then
            local value = fields[id]
            if value == nil then value = def.default end
            local highest = JF.FieldMax(def, ply)
            if JF.FieldOn(def) then value = int(value, def.min, highest) else value = def.default end
            if not value then
                return nil, def.label .. " must be between " .. def.min .. " and " .. highest .. "."
            end
            spec.fields[id] = value
        else
            spec.fields[id] = fields[id] == true and JF.FieldOn(def)
        end
    end

    local _, weaponByClass = JF.GetWeapons()
    local seen = {}
    for _, class in ipairs(istable(raw.weapons) and raw.weapons or {}) do
        if not isstring(class) or not weaponByClass[class] then return nil, "One of those weapons isn't available any more." end
        if not JF.CanHaveWeapon(ply, class) then return nil, "You aren't allowed the weapon " .. weaponByClass[class].name .. "." end
        if not seen[class] then
            seen[class] = true
            table.insert(spec.weapons, class)
            if #spec.weapons > JF.Limit(ply, "max_weapons") then
                return nil, "You can pick up to " .. JF.Limit(ply, "max_weapons") .. " weapons."
            end
        end
    end

    local _, modelByPath = JF.GetModels()
    seen = {}
    for _, m in ipairs(istable(raw.models) and raw.models or {}) do
        local path = istable(m) and isstring(m.path) and string.lower(m.path)
        local ws
        if path and istable(m.ws) then
            local id = JF.WorkshopID(m.ws.id)
            local info = id and JF.WorkshopInfo[id]
            if not JF.Get("ws_on") then return nil, "Workshop models are turned off on this server." end
            if not info then return nil, "Load that Workshop model again first." end
            if JF.IsAddonBanned(id) then return nil, "The Workshop addon for one of those models is banned." end
            if info.size > JF.Get("ws_max_mb") * 1048576 then return nil, "The Workshop addon for one of those models is too big." end
            if not JF.IsModelPath(path) then return nil, "That Workshop model has a file name that can't be used." end
            if JF.IsServerModel(path) then return nil, "One of those Workshop models is already on this server. Pick it from the list instead." end
            ws = {id = id, title = info.title, size = info.size, updated = info.updated}
        elseif not path or not modelByPath[path] then
            return nil, "One of those player models isn't available any more."
        end
        if not seen[path] then
            seen[path] = true
            local clean = {path = path, skin = int(m.skin or 0, 0, 63) or 0, groups = {}, ws = ws}
            for _, g in ipairs(istable(m.groups) and m.groups or {}) do
                local id, value = istable(g) and int(g[1], 0, 63), istable(g) and int(g[2], 0, 63)
                if id and value and value > 0 and #clean.groups < 32 then table.insert(clean.groups, {id, value}) end
            end
            table.insert(spec.models, clean)
            if #spec.models > JF.Limit(ply, "max_models") then
                return nil, "You can pick up to " .. JF.Limit(ply, "max_models") .. " player models."
            end
        end
    end
    if #spec.models == 0 then return nil, "Pick at least one player model." end

    seen = {}
    for _, m in ipairs(istable(raw.members) and raw.members or {}) do
        local sid = istable(m) and m.sid
        if not JF.IsSteamID64(sid) then return nil, "One of those friends doesn't have a valid SteamID." end
        if not seen[sid] and sid ~= ownerSid then
            seen[sid] = true
            local nick = cleanText(m.name) or ""
            if utf8.len(nick) > 32 or nick == "" then nick = sid end
            table.insert(spec.members, {sid = sid, name = nick})
            if #spec.members > JF.Limit(ply, "max_members") then
                return nil, "You can share a job with up to " .. JF.Limit(ply, "max_members") .. " friends."
            end
        end
    end

    return spec
end

function JF.Price(spec, freeFriends)
    local lines, total = {}, 0
    local function add(label, amount)
        if amount <= 0 then return end
        total = total + amount
        table.insert(lines, {label, amount})
    end

    add("Base price", JF.Get("base_price"))

    for _, id in ipairs(JF.FieldOrder) do
        add(JF.Fields[id].label, JF.FieldPrice(JF.Fields[id], spec.fields[id]))
    end

    local _, weaponByClass = JF.GetWeapons()
    for _, class in ipairs(spec.weapons) do
        local w = weaponByClass[class]
        if w then add(w.name, w.price) end
    end

    local _, modelByPath = JF.GetModels()
    for _, m in ipairs(spec.models) do
        local item = modelByPath[m.path]
        if item and not m.ws then add(item.name, item.price) end
    end
    for _, ws in ipairs(JF.AddonsOf(spec)) do add("Workshop: " .. ws.title, JF.WorkshopPrice(ws)) end

    local counted = math.max(0, #spec.members - (freeFriends or 0))
    if counted > 0 then
        local extra = math.floor(total * counted * JF.Get("member_percent") / 100)
        add("Shared with " .. counted, extra)
    end

    return total, lines
end

local function same(a, b)
    if not istable(a) or not istable(b) then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
JF.SameSpec = same

function JF.EditFee(job, spec)
    if job.status == "rejected" or job.issues or same(job.spec, spec) then return 0 end
    if job.freeFriends and #spec.members <= job.freeFriends then
        local a, b = table.Copy(job.spec), table.Copy(spec)
        a.members, b.members = {}, {}
        if same(a, b) then return 0 end
    end
    return JF.Get("edit_price")
end

function JF.EditCost(job, spec, ply)
    return JF.Discounted(math.max(0, (JF.Price(spec, job.freeFriends)) - JF.Covered(job, spec)) + JF.EditFee(job, spec), ply)
end

function JF.Covered(job, spec)
    local covered, staying = math.max(job.worth or 0, (JF.Price(job.spec, job.freeFriends))), {}
    for _, m in ipairs(spec.members) do staying[m.sid] = true end
    for _, m in ipairs(job.spec.members) do
        if m.share and not staying[m.sid] then covered = covered - m.share end
    end
    return covered
end

function JF.SalePrice(job)
    if JF.Get("market_mode") == "paid" then
        return math.floor((job.boughtFor or job.paid) * (100 + JF.Get("market_percent")) / 100), nil, nil, job.boughtFor and job.boughtIn or job.currency
    end
    local _, currency = JF.GetCurrency()
    return nil, JF.Get("market_min"), math.max(JF.Get("market_min"), JF.Get("market_max")), currency
end

function JF.RenewPrice(job, ply)
    return JF.Discounted(math.floor((JF.Price(job.spec, job.freeFriends)) * JF.Get("rent_cost") / 100), ply)
end

function JF.IsMember(job, sid)
    if job.owner == sid then return true end
    for _, m in ipairs(job.spec.members) do
        if m.sid == sid then return true end
    end
    return false
end

function JF.CanUse(ply, job)
    return job ~= nil and job.status == "active" and not job.expired and not job.off and not job.overdue and not job.sale and JF.IsMember(job, ply:SteamID64())
end
