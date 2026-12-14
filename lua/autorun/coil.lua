if SERVER then AddCSLuaFile() end

list.Set("NPC", "coil_creeper", {
    Name = "Coil",
    Class = "coil_creeper",
    Category = "Coil"
})

local settings = {
    health = {"25", "Health", 1, 1000},
    speed = {"100", "Speed", 10, 400},
    damage = {"1", "Damage per second", 0, 100},
    detection = {"1200", "Detection distance", 100, 5000},
    run_escape = {"15", "Sprint escape chance (%)", 0, 100},
    jump_escape = {"35", "Jump escape chance (%)", 0, 100},
    ragdolls = {"0", "Feed on ragdolls", 0, 1},
    natural = {"0", "Natural spawning", 0, 1},
    interval = {"30", "Spawn interval (seconds)", 2, 300},
    limit = {"5", "Maximum natural Coils", 0, 50},
    min_distance = {"500", "Minimum spawn distance", 100, 3000},
    max_distance = {"1200", "Maximum spawn distance", 200, 5000},
    hidden = {"1", "Spawn outside player view", 0, 1},
    behind_wall = {"0", "Require cover from all players", 0, 1}
}

if SERVER then
    for key, info in pairs(settings) do
        CreateConVar("coil_" .. key, info[1], FCVAR_ARCHIVE, info[2], info[3], info[4])
    end
    local nextSpawn = 0
    hook.Add("Think", "CoilNaturalSpawn", function()
        if GetConVar("coil_natural"):GetBool() == false or CurTime() < nextSpawn then return end
        nextSpawn = CurTime() + GetConVar("coil_interval"):GetFloat()
        local count = 0
        for _, ent in ipairs(ents.FindByClass("coil_creeper")) do
            if ent.CoilNatural and not ent.Dead then count = count + 1 end
        end
        if count >= GetConVar("coil_limit"):GetInt() then return end
        local players = player.GetAll()
        if #players == 0 then return end
        local target = players[math.random(#players)]
        if not target:Alive() then return end
        local min = GetConVar("coil_min_distance"):GetFloat()
        local max = math.max(min, GetConVar("coil_max_distance"):GetFloat())
        for _ = 1, 12 do
            local offset = VectorRand()
            offset.z = 0
            offset:Normalize()
            local candidate = target:GetPos() + offset * math.Rand(min, max)
            local floor = util.TraceLine({start = candidate + Vector(0, 0, 256), endpos = candidate - Vector(0, 0, 512), mask = MASK_SOLID_BRUSHONLY})
            if floor.Hit and floor.HitNormal.z > 0.7 then
                local pos = floor.HitPos + Vector(0, 0, 8)
                local clear = not util.TraceHull({start = pos, endpos = pos, mins = Vector(-8, -8, -4), maxs = Vector(8, 8, 12), mask = MASK_SOLID}).Hit
                for _, ply in ipairs(players) do
                    if clear and ply:Alive() then
                        local delta = pos - ply:EyePos()
                        local visible = not util.TraceLine({start = ply:EyePos(), endpos = pos, filter = ply, mask = MASK_VISIBLE}).Hit
                        if GetConVar("coil_behind_wall"):GetBool() and visible then clear = false end
                        if GetConVar("coil_hidden"):GetBool() and visible and ply:EyeAngles():Forward():Dot(delta:GetNormalized()) > 0.35 then clear = false end
                    end
                end
                if clear then
                    local coil = ents.Create("coil_creeper")
                    if IsValid(coil) then coil:SetPos(pos); coil.CoilNatural = true; coil:Spawn() end
                    return
                end
            end
        end
    end)
else
    hook.Add("PopulateToolMenu", "CoilSettings", function()
        spawnmenu.AddToolMenuOption("Utilities", "Admin", "CoilSettings", "Coil", "", "", function(panel)
            panel:Help("Coil")
            for _, key in ipairs({"natural", "hidden", "behind_wall", "ragdolls", "health", "speed", "damage", "detection", "run_escape", "jump_escape", "interval", "limit", "min_distance", "max_distance"}) do
                local info = settings[key]
                if key == "natural" or key == "hidden" or key == "behind_wall" or key == "ragdolls" then
                    panel:CheckBox(info[2], "coil_" .. key)
                else
                    panel:NumSlider(info[2], "coil_" .. key, info[3], info[4], 0)
                end
            end
        end)
    end)
end
