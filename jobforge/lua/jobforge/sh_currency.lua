local JF = JobForge
JF.Currencies = JF.Currencies or {}
JF.Balances = JF.Balances or {}

function JF.RegisterCurrency(id, def)
    def.format = def.format or function(n) return string.Comma(n) .. (def.suffix or "") end
    JF.Currencies[id] = def
end

local function has(...)
    local meta = FindMetaTable("Player")
    for _, name in ipairs({...}) do
        if not isfunction(meta[name]) then return false end
    end
    return true
end

JF.RegisterCurrency("credits", {
    name = "JobForge credits",
    format = function(n) return string.Comma(n) .. " " .. JF.Get("credits_name") end,
    available = function() return true end,
    get = function(ply) return JF.Credits[ply:SteamID64()] end,
    add = function(ply, amount) JF.AddCredits(ply:SteamID64(), amount) end,
})

JF.RegisterCurrency("darkrp", {
    name = "DarkRP cash",
    format = function(n) return DarkRP.formatMoney(n) end,
    available = function() return true end,
    get = function(ply) return ply:getDarkRPVar("money") end,
    add = function(ply, amount) ply:addMoney(amount) end,
})

JF.RegisterCurrency("ps1", {
    name = "Pointshop 1", suffix = " points",
    available = function() return has("PS_GetPoints", "PS_GivePoints", "PS_TakePoints") end,
    get = function(ply) return ply:PS_GetPoints() end,
    add = function(ply, amount)
        if amount < 0 then ply:PS_TakePoints(-amount) else ply:PS_GivePoints(amount) end
    end,
})

JF.RegisterCurrency("ps2", {
    name = "Pointshop 2 (standard)", suffix = " points",
    available = function() return has("PS2_AddStandardPoints") end,
    get = function(ply) return ply.PS2_Wallet and ply.PS2_Wallet.points end,
    add = function(ply, amount) ply:PS2_AddStandardPoints(amount, "Custom job") end,
})

JF.RegisterCurrency("ps2premium", {
    name = "Pointshop 2 (premium)", suffix = " premium points",
    available = function() return has("PS2_AddPremiumPoints") end,
    get = function(ply) return ply.PS2_Wallet and ply.PS2_Wallet.premiumPoints end,
    add = function(ply, amount) ply:PS2_AddPremiumPoints(amount) end,
})

JF.RegisterCurrency("sh", {
    name = "SH Pointshop (standard)", suffix = " points",
    available = function() return has("SH_GetStandardPoints", "SH_AddStandardPoints") end,
    get = function(ply) return ply:SH_GetStandardPoints() end,
    add = function(ply, amount) ply:SH_AddStandardPoints(amount) end,
})

JF.RegisterCurrency("shpremium", {
    name = "SH Pointshop (premium)", suffix = " premium points",
    available = function() return has("SH_GetPremiumPoints", "SH_AddPremiumPoints") end,
    get = function(ply) return ply:SH_GetPremiumPoints() end,
    add = function(ply, amount) ply:SH_AddPremiumPoints(amount) end,
})

JF.RegisterCurrency("mtokens", {
    name = "mTokens", suffix = " tokens",
    available = function()
        return istable(mTokens) and isfunction(mTokens.GetPlayerTokens) and isfunction(mTokens.AddPlayerTokens) and isfunction(mTokens.TakePlayerTokens)
    end,
    get = function(ply) return mTokens.GetPlayerTokens(ply) end,
    add = function(ply, amount)
        if amount < 0 then mTokens.TakePlayerTokens(ply, -amount) else mTokens.AddPlayerTokens(ply, amount) end
    end,
})

JF.RegisterCurrency("bricks", {
    name = "Brick's Credit Store", suffix = " credits",
    available = function() return has("GetBRCS_Credits", "AddBRCS_Credits") end,
    get = function(ply) return ply:GetBRCS_Credits() end,
    add = function(ply, amount) ply:AddBRCS_Credits(amount) end,
})

JF.RegisterCurrency("custom", {
    name = "Own currency",
    format = function(n) return string.Comma(n) .. " " .. JF.Get("custom_name") end,
    available = function()
        local get, add = JF.Get("custom_get"), JF.Get("custom_add")
        return get ~= "" and add ~= "" and has(get, add)
    end,
    get = function(ply) return ply[JF.Get("custom_get")](ply) end,
    add = function(ply, amount) ply[JF.Get("custom_add")](ply, amount) end,
})

function JF.GetCurrency(id)
    id = id or JF.Get("currency")
    return JF.Currencies[id] or JF.Currencies.credits, id
end

function JF.Format(amount, id)
    return JF.GetCurrency(id).format(amount)
end

function JF.IsCurrencyAvailable(id)
    local currency = JF.Currencies[id]
    if not currency then return false end
    if CLIENT then return JF.Balances[id] ~= nil end
    return currency.available() == true
end

function JF.GetBalance(ply, id)
    if not JF.IsCurrencyAvailable(id) then return nil end
    if CLIENT then
        if id == "darkrp" then return ply:getDarkRPVar("money") end
        return tonumber(JF.Balances[id])
    end
    local ok, balance = pcall(JF.Currencies[id].get, ply)
    if not ok then
        ErrorNoHalt("[JobForge] " .. JF.Currencies[id].name .. " had an error: " .. tostring(balance) .. "\n")
        return nil
    end
    return tonumber(balance)
end

function JF.Pay(ply, id, amount)
    local ok, problem = pcall(JF.Currencies[id].add, ply, amount)
    if not ok then ErrorNoHalt("[JobForge] " .. JF.Currencies[id].name .. " had an error: " .. tostring(problem) .. "\n") end
    return ok
end
