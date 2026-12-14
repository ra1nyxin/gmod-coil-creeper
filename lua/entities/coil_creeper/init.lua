AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")

local function config(name)
    return GetConVar("coil_" .. name):GetFloat()
end

function ENT:Initialize()
    self:SetModel("models/props_junk/garbage_metalcan001a.mdl")
    self:SetMaterial("models/debug/debugwhite")
    self:SetColor(Color(35, 28, 24))
    self:SetModelScale(0.1, 0)
    self:PhysicsInitSphere(2.5, "metal")
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    self:SetHealth(config("health"))
    self.Segments = {}
    self.NextBite = 0
    self.NextEscape = 0
    self.NextTarget = 0
    local head = self:GetPhysicsObject()
    if IsValid(head) then head:SetMass(2); head:Wake() end
    local previous = self
    for i = 1, 9 do
        local part = ents.Create("coil_segment")
        if not IsValid(part) then break end
        part:SetPos(self:GetPos() - self:GetForward() * (i * 5))
        part.CoilHead = self
        part:Spawn()
        self.Segments[#self.Segments + 1] = part
        local rope, visual = constraint.Rope(previous, part, 0, 0, vector_origin, vector_origin, 5, 0, 0, 2, "cable/cable2", true)
        if IsValid(rope) then self:DeleteOnRemove(rope) end
        if IsValid(visual) then self:DeleteOnRemove(visual) end
        previous = part
    end
end

function ENT:FindTarget()
    local best, distance = nil, config("detection") ^ 2
    for _, ply in ipairs(player.GetAll()) do
        local d = self:GetPos():DistToSqr(ply:GetPos())
        if ply:Alive() and d < distance then best, distance = ply, d end
    end
    if config("ragdolls") == 1 then
        for _, rag in ipairs(ents.FindInSphere(self:GetPos(), config("detection"))) do
            if rag:GetClass() == "prop_ragdoll" then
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

function ENT:Think()
    local phys = self:GetPhysicsObject()
    if self.Dead or not IsValid(phys) then return end
    local now = CurTime()
    if IsValid(self.Victim) and ((self.Victim:IsPlayer() and self.Victim:Alive()) or (self.Victim:GetClass() == "prop_ragdoll" and config("ragdolls") == 1 and now < self.AttachUntil)) then
        local ply = self.Victim
        local pos
        if self.AttachBone then pos = ply:GetBonePosition(self.AttachBone) end
        pos = (pos or (ply:GetPos() + Vector(0, 0, 32))) + self.AttachOffset
        local correction = (pos - self:GetPos()) * 12 - phys:GetVelocity() * 4
        local length = correction:Length()
        if length > 450 then correction = correction * (450 / length) end
        phys:Wake()
        phys:SetVelocity(correction)
        for i, segment in ipairs(self.Segments) do
            if IsValid(segment) then
                local body = segment:GetPhysicsObject()
                if IsValid(body) and body:IsMotionEnabled() then
                    local phase = now * 9 - i * 0.65
                    body:ApplyForceCenter(Vector(math.sin(phase), math.cos(phase), math.sin(phase * 0.7)) * body:GetMass() * 20)
                end
            end
        end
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
            if delta:Length() < 45 and now >= (self.AttachCooldown or 0) and not util.TraceLine({start = self:GetPos(), endpos = self.Target:WorldSpaceCenter(), filter = {self, self.Target}}).Hit then
                self:Attach(self.Target)
            else
                local horizontal = Vector(delta.x, delta.y, 0)
                horizontal:Normalize()
                local wall = util.TraceLine({start = self:GetPos(), endpos = self:GetPos() + horizontal * 20, filter = self, mask = MASK_SOLID_BRUSHONLY})
                local desired = horizontal * config("speed")
                if wall.Hit and delta.z > 35 then desired = Vector(0, 0, config("speed")) - wall.HitNormal * 20 end
                local sway = Vector(-horizontal.y, horizontal.x, 0) * math.sin(now * 8) * config("speed") * 0.15
                local current = phys:GetVelocity()
                phys:Wake()
                phys:SetVelocity(Vector(desired.x + sway.x, desired.y + sway.y, wall.Hit and desired.z or current.z))
            end
        end
    end
    self:NextThink(now + 0.05)
    return true
end

function ENT:OnTakeDamage(dmg)
    if self.Dead then return end
    self:SetHealth(self:Health() - dmg:GetDamage())
    if self:Health() <= 0 then
        self.Dead = true
        self:ReleaseVictim()
        self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
        SafeRemoveEntityDelayed(self, 120)
    end
end

function ENT:OnRemove()
    for _, part in ipairs(self.Segments or {}) do
        if IsValid(part) then part:Remove() end
    end
end
