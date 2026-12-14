AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel("models/props_junk/garbage_metalcan001a.mdl")
    self:PhysicsInitSphere(2, "metal")
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:SetMass(0.5); phys:Wake() end
end

function ENT:OnTakeDamage(dmg)
    if IsValid(self.CoilHead) then self.CoilHead:OnTakeDamage(dmg) end
    self:TakePhysicsDamage(dmg)
end
