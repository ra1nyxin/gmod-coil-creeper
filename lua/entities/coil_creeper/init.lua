AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")

local function config(name)
    return GetConVar("coil_" .. name):GetFloat()
end
function ENT:Initialize()
    self:SetModel("models/props_junk/PopCan01a.mdl")
    self:SetNoDraw(true)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_NONE)
    self:SetHealth(config("health"))
    self.NextBite = 0
    self.NextEscape = 0
    self.NextTarget = 0
    local body = ents.Create("prop_ragdoll")
    if not IsValid(body) then self:Remove(); return end
    body:SetModel("models/props_lab/power_cable001.mdl")
    body:SetPos(self:GetPos())
    body:SetAngles(self:GetAngles())
    body:Spawn()
    body:Activate()
    self.CoilMass = 0
    for i = 0, body:GetPhysicsObjectCount() - 1 do
        local segment = body:GetPhysicsObjectNum(i)
        if IsValid(segment) then self.CoilMass = self.CoilMass + segment:GetMass() end
    end
    body:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    body.CoilController = self
    self.CoilBody = body
    self:DeleteOnRemove(body)
    body:CallOnRemove("CoilController", function()
        if IsValid(self) then self:Remove() end
    end)
end

function ENT:FindTarget()
    local best, distance = nil, config("detection") ^ 2
    for _, ply in ipairs(player.GetAll()) do
        local d = self:GetPos():DistToSqr(ply:GetPos())
        if ply:Alive() and d < distance then best, distance = ply, d end
    end
    if config("ragdolls") == 1 then
        for _, rag in ipairs(ents.FindInSphere(self:GetPos(), config("detection"))) do
            if rag:GetClass() == "prop_ragdoll" and not IsValid(rag.CoilController) then
                local d = self:GetPos():DistToSqr(rag:WorldSpaceCenter())
                if d < distance then best, distance = rag, d end
            end
        end
    end
    return best
end

function ENT:Attach(ply)
    local names = {"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_Pelvis", "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_R_Calf"}
    local roll = math.random(100)
    local index = roll <= 40 and 1 or roll <= 80 and 2 or roll <= 90 and 3 or roll <= 95 and 4 or 5
    self.Victim = ply
    self.AttachBone = ply:LookupBone(names[index])
    self.AttachUntil = CurTime() + 12
    self.AttachOffset = Vector(math.Rand(-3, 3), math.Rand(-3, 3), math.Rand(-3, 3))
    self.NextBite = CurTime() + 1
    self.NextEscape = CurTime() + 1
    self.WasJumping = ply:IsPlayer() and ply:KeyDown(IN_JUMP) or false
end

function ENT:ReleaseVictim()
    self.Victim = nil
    self.AttachBone = nil
    self.AttachCooldown = CurTime() + 2
end

local function attachmentPosition(ent, bone, offset)
    if bone then
        if not ent:IsPlayer() then
            local index = ent:TranslateBoneToPhysBone(bone)
            local anchor = index and index >= 0 and ent:GetPhysicsObjectNum(index)
            if IsValid(anchor) then return anchor:LocalToWorld(offset), anchor:GetVelocity() end
        end
        local matrix = ent:GetBoneMatrix(bone)
        if matrix then
            local position = LocalToWorld(offset, angle_zero, matrix:GetTranslation(), matrix:GetAngles())
            return position, ent:GetVelocity()
        end
        local position, angles = ent:GetBonePosition(bone)
        if position and angles and position ~= ent:GetPos() then
            local worldPosition = LocalToWorld(offset, angle_zero, position, angles)
            return worldPosition, ent:GetVelocity()
        end
    end
    return ent:LocalToWorld(Vector(0, 0, 32) + offset), ent:GetVelocity()
end

function ENT:Think()
    local body = self.CoilBody
    if not IsValid(body) then self:Remove(); return end
    if self.Dead then return end
    local phys = body:GetPhysicsObjectNum(9)
    if not IsValid(phys) then return end
    self:SetPos(phys:GetPos())
    local now = CurTime()
    if body:IsPlayerHolding() then
        if self.Victim then self:ReleaseVictim() end
        self:NextThink(now + 0.05)
        return true
    end
    if IsValid(self.Victim) and ((self.Victim:IsPlayer() and self.Victim:Alive()) or (self.Victim:GetClass() == "prop_ragdoll" and config("ragdolls") == 1 and now < self.AttachUntil)) then
        local ply = self.Victim
        local pos, velocity = attachmentPosition(ply, self.AttachBone, self.AttachOffset)
        phys:Wake()
        phys:SetPos(pos)
        phys:SetVelocity(velocity)
        phys:AddAngleVelocity(Vector(0, 0, math.sin(now * 8) * 0.1))
        if not ply:IsPlayer() then
            local body = ply:GetPhysicsObject()
            if IsValid(body) and body:IsMotionEnabled() then
                body:Wake()
                body:ApplyForceOffset(Vector(math.sin(now * 7), math.cos(now * 7), 0.25) * math.min(body:GetMass() * 12, 500), self:GetPos())
            end
        end
        if now >= self.NextBite then
            self.NextBite = now + 1
            local dmg = DamageInfo()
            dmg:SetDamage(config("damage"))
            dmg:SetDamageType(DMG_GENERIC)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            ply:TakeDamageInfo(dmg)
        end
        if ply:IsPlayer() then
        local jumping = ply:KeyDown(IN_JUMP)
        local jumpPressed = jumping and not self.WasJumping and ply:OnGround()
        self.WasJumping = jumping
        local sprinting = ply:KeyDown(IN_SPEED) and ply:GetVelocity():Length2D() > ply:GetWalkSpeed() * 1.1
        if jumpPressed and math.Rand(0, 100) < config("jump_escape") then
            self:ReleaseVictim()
        elseif sprinting and now >= self.NextEscape then
            self.NextEscape = now + 1
            if math.Rand(0, 100) < config("run_escape") then self:ReleaseVictim() end
        end
        end
    else
        if self.Victim then self:ReleaseVictim() end
        if now >= self.NextTarget then self.Target = self:FindTarget(); self.NextTarget = now + 0.5 end
        if IsValid(self.Target) then
            local delta = self.Target:WorldSpaceCenter() - self:GetPos()
            if delta:Length() < 45 and now >= (self.AttachCooldown or 0) and not util.TraceLine({start = self:GetPos(), endpos = self.Target:WorldSpaceCenter(), filter = {self, body, self.Target}}).Hit then
                self:Attach(self.Target)
            else
                local horizontal = Vector(delta.x, delta.y, 0)
                horizontal:Normalize()
                local wall = util.TraceLine({start = self:GetPos(), endpos = self:GetPos() + horizontal * 20, filter = self, mask = MASK_SOLID_BRUSHONLY})
                local speed = config("speed")
                local climbing = wall.Hit and delta.z > 35
                local desired = horizontal * speed
                if climbing then desired = Vector(0, 0, speed) - wall.HitNormal * 20 end
                local sway = Vector(-horizontal.y, horizontal.x, 0) * math.sin(now * 8) * speed * 0.15
                local current = phys:GetVelocity()
                local velocityError = desired + sway - current
                if not climbing then velocityError.z = 0 end
                local traction = velocityError * math.max(self.CoilMass, phys:GetMass()) * 6
                local forceLimit = config("force")
                local forceLength = traction:Length()
                if forceLength > forceLimit and forceLength > 0 then
                    traction = traction * (forceLimit / forceLength)
                end
                phys:Wake()
                phys:ApplyForceCenter(traction)
            end
        end
    end
    self:NextThink(now + 0.05)
    return true
end

function ENT:OnTakeDamage(dmg)
    if self.Dead then return end
    local attacker = dmg:GetAttacker()
    if not IsValid(attacker) or not attacker:IsPlayer() then return end
    self:SetHealth(self:Health() - dmg:GetDamage())
    if self:Health() <= 0 then
        self.Dead = true
        self:ReleaseVictim()
        self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
        SafeRemoveEntityDelayed(self, 120)
    end
end

hook.Add("EntityTakeDamage", "CoilBodyDamage", function(ent, dmg)
    if IsValid(ent.CoilController) then
        ent.CoilController:OnTakeDamage(dmg)
        return true
    end
end)
