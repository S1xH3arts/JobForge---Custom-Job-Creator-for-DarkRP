include("shared.lua")

function ENT:Draw()
    self:DrawModel()

    local distance = self:GetPos():DistToSqr(EyePos())
    if distance > 500 * 500 then return end

    local pos = self:GetPos() + Vector(0, 0, 80)
    local ang = Angle(0, EyeAngles().y - 90, 90)

    cam.Start3D2D(pos, ang, 0.06)
        JobForge.UI.Text(JobForge.Get("npc_name"), "JobForge.World", 2, 2, Color(0, 0, 0, 180), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
        JobForge.UI.Text(JobForge.Get("npc_name"), "JobForge.World", 0, 0, JobForge.UI.Cream, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
        JobForge.UI.Text(JobForge.Get("npc_subtitle"), "JobForge.WorldSmall", 0, 0, JobForge.UI.Ember, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
    cam.End3D2D()
end
