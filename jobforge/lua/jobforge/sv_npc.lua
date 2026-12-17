local JF = JobForge
local npcs, loaded = {}, false

local function spawnAll()
    if not loaded then return end
    for _, ent in ipairs(ents.FindByClass("jobforge_npc")) do ent:Remove() end
    for i, n in ipairs(npcs) do
        local ent = ents.Create("jobforge_npc")
        if IsValid(ent) then
            ent:SetPos(Vector(n.x, n.y, n.z))
            ent:SetAngles(Angle(0, n.yaw, 0))
            ent:Spawn()
            ent.JobForgeIndex = i
        end
    end
end

JF.RespawnNPCs = spawnAll

local mapReady = false

function JF.LoadNPCs()
    JF.FetchNPCs(game.GetMap(), function(list)
        npcs, loaded = list, true
        if mapReady then spawnAll() end
    end)
end

hook.Add("InitPostEntity", "JobForge.NPCs", function()
    mapReady = true
    spawnAll()
end)
hook.Add("PostCleanupMap", "JobForge.NPCs", spawnAll)

function JF.AddNPC(ply)
    if not JF.Can(ply, "settings") then return false, "You don't have permission to do that." end
    if not loaded then return false, "Jobs are still loading. Try again in a moment." end
    local hit = ply:GetEyeTrace().HitPos
    local yaw = (ply:GetPos() - hit):Angle().yaw
    table.insert(npcs, {x = hit.x, y = hit.y, z = hit.z, yaw = yaw})
    JF.SaveNPCs(game.GetMap(), npcs)
    spawnAll()
    return true, "NPC placed. It will be here after restarts too."
end

function JF.RemoveNPC(ply)
    if not JF.Can(ply, "settings") then return false, "You don't have permission to do that." end
    local ent = ply:GetEyeTrace().Entity
    if not IsValid(ent) or not ent.JobForgeIndex then return false, "Look at a job NPC first." end
    table.remove(npcs, ent.JobForgeIndex)
    JF.SaveNPCs(game.GetMap(), npcs)
    spawnAll()
    return true, "NPC removed."
end

local function command(action)
    return function(ply)
        if not IsValid(ply) then return end
        local ok, text = action(ply)
        JF.Notify(ply, ok, text)
    end
end
concommand.Add("jobforge_npc_add", command(JF.AddNPC))
concommand.Add("jobforge_npc_remove", command(JF.RemoveNPC))
