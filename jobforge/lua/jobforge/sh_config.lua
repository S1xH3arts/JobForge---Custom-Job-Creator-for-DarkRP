local C = {}
JobForge.Config = C

-- max custom jobs in use at once (darkrp caps out at 255 total)
C.SlotCount = 64

-- f4 category
C.Category = "Custom Jobs"
C.CategoryColor = Color(240, 122, 48)

-- default weapons + prices
C.Weapons = {
    {class = "weapon_glock2",       name = "Glock",           price = 400},
    {class = "weapon_p2282",        name = "P228",            price = 400},
    {class = "weapon_fiveseven2",   name = "FiveSeven",       price = 450},
    {class = "weapon_deagle2",      name = "Deagle",          price = 700},
    {class = "weapon_mac102",       name = "Mac10",           price = 900},
    {class = "weapon_mp52",         name = "MP5",             price = 1100},
    {class = "weapon_pumpshotgun2", name = "Pump Shotgun",    price = 1400},
    {class = "weapon_m42",          name = "M4",              price = 1800},
    {class = "weapon_ak472",        name = "AK47",            price = 1800},
    {class = "ls_sniper",           name = "Silenced Sniper", price = 2500},
    {class = "lockpick",            name = "Lockpick",        price = 800},
    {class = "keypad_cracker",      name = "Keypad Cracker",  price = 1200},
    {class = "med_kit",             name = "Medkit",          price = 1000},
    {class = "weapon_crowbar",      name = "Crowbar",         price = 250},
}

-- hl2 weapon icons
C.WeaponIcons = {}
for class, model in pairs({
    weapon_crowbar = "crowbar", weapon_stunstick = "stunbaton", weapon_pistol = "pistol", weapon_357 = "357",
    weapon_smg1 = "smg1", weapon_ar2 = "irifle", weapon_shotgun = "shotgun", weapon_crossbow = "crossbow",
    weapon_rpg = "rocket_launcher", weapon_frag = "grenade", weapon_physcannon = "physics", weapon_slam = "slam",
    weapon_bugbait = "bugbait",
}) do C.WeaponIcons[class] = "models/weapons/w_" .. model .. ".mdl" end

-- weapon packs
C.WeaponPacks = {
    {prefix = "m9k_",   price = 1500},
    {prefix = "cw_",    price = 1500},
    {prefix = "fas2_",  price = 1500},
    {prefix = "arccw_", price = 1500},
    {prefix = "arc9_",  price = 1500},
    {prefix = "tfa_",   price = 1500},
}

-- off by default
C.WeaponBlacklist = {
    ["m9k_davy_crockett"] = true,
    ["m9k_orbital_strike"] = true,
    ["m9k_suicide_bomb"] = true,
    ["m9k_nitro"] = true,
    ["m9k_proxy_mine"] = true,
    ["m9k_rpg7"] = true,
    ["m9k_matador"] = true,
    ["m9k_milkormgl"] = true,
    ["m9k_m202"] = true,
    ["m9k_ied_detonator"] = true,
    ["m9k_sticky_grenade"] = true,
}

-- default models
C.Models = {
    {path = "models/player/group01/male_01.mdl",   name = "Citizen 1",  price = 0},
    {path = "models/player/group01/male_07.mdl",   name = "Citizen 2",  price = 0},
    {path = "models/player/group01/female_01.mdl", name = "Citizen 3",  price = 0},
    {path = "models/player/group01/female_04.mdl", name = "Citizen 4",  price = 0},
    {path = "models/player/group03/male_04.mdl",   name = "Rebel 1",    price = 250},
    {path = "models/player/group03/female_02.mdl", name = "Rebel 2",    price = 250},
}

-- off by default
C.ModelBlacklist = {
    ["models/player/zombie_fast.mdl"] = true,
}
