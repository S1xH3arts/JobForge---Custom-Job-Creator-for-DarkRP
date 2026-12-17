AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel(JobForge.Get("npc_model"))
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-16, -16, 0), Vector(16, 16, 72))
    self:SetUseType(SIMPLE_USE)

    for _, name in ipairs({"idle_all_01", "idle_subtle", "idle01"}) do
        local sequence = self:LookupSequence(name)
        if sequence and sequence > 0 then
            self:ResetSequence(sequence)
            break
        end
    end
end

function ENT:Use(activator)
    if not IsValid(activator) or not activator:IsPlayer() then return end
    if (activator.JobForgeNextUse or 0) > CurTime() then return end
    activator.JobForgeNextUse = CurTime() + 1
    JobForge.OpenMenu(activator)
end

function ENT:Think()
    self:NextThink(CurTime())
    return true
end

function ENT:CanTool() return false end
function ENT:CanProperty() return false end
function ENT:OnTakeDamage() end
