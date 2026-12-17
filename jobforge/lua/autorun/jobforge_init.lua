JobForge = JobForge or {}
JobForge.Version = "0.8.1"

local shared = {"sh_config", "sh_core", "sh_workshop", "sh_currency", "sh_slots"}
local server = {"sv_data", "sv_logs", "sv_jobs", "sv_limits", "sv_market", "sv_payouts", "sv_workshop", "sv_net", "sv_npc"}
local client = {"cl_lang", "cl_theme", "cl_hud", "cl_net", "cl_menu", "cl_market", "cl_wizard", "cl_admin"}

for _, name in ipairs(shared) do
    if SERVER then AddCSLuaFile("jobforge/" .. name .. ".lua") end
    include("jobforge/" .. name .. ".lua")
end

if SERVER then
    for _, name in ipairs(client) do AddCSLuaFile("jobforge/" .. name .. ".lua") end
    for _, name in ipairs(server) do include("jobforge/" .. name .. ".lua") end
else
    for _, name in ipairs(client) do include("jobforge/" .. name .. ".lua") end
end
