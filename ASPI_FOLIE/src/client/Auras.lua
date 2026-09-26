-- ASPI FOLIE v4: avatar auras. Purely visual, built on every client for every
-- character that carries an AspiVacuum assembly. The server only publishes the
-- tier (AuraTier attribute = chassis rank 1..7) and an accent colour; the
-- client builds neon rune rings, orbiting orbs, light pillars, particles and
-- lightning, then animates them every frame. Reduced-effects mode keeps a
-- single ring and the light so low-end phones stay smooth.
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local Auras = {}
Auras.__index = Auras

local NEON = Enum.Material.Neon
local WHITE = Color3.new(1, 1, 1)

-- One style per chassis rank. Rings float around the chest, runes spin on the
-- ground, orbs orbit, pillars rise around the player.
Auras.STYLES = {
    {name = "Poussière", primary = Color3.fromRGB(196, 190, 176), secondary = Color3.fromRGB(240, 236, 226), groundRunes = 0, rings = 0, orbs = 0, pillars = 0, particles = 3, light = 0, radius = 2.0},
    {name = "Brise menthe", primary = Color3.fromRGB(64, 224, 178), secondary = Color3.fromRGB(220, 255, 244), groundRunes = 6, rings = 0, orbs = 0, pillars = 0, particles = 8, light = 0.5, radius = 2.2},
    {name = "Circuit azur", primary = Color3.fromRGB(70, 150, 255), secondary = Color3.fromRGB(120, 230, 255), groundRunes = 8, rings = 1, orbs = 0, pillars = 0, particles = 12, light = 0.7, radius = 2.3},
    {name = "Ouragan", primary = Color3.fromRGB(80, 220, 140), secondary = Color3.fromRGB(255, 200, 80), groundRunes = 8, rings = 2, orbs = 0, pillars = 0, particles = 16, light = 0.9, radius = 2.4, storm = true},
    {name = "Or royal", primary = Color3.fromRGB(255, 196, 64), secondary = Color3.fromRGB(255, 240, 200), groundRunes = 10, rings = 2, orbs = 3, pillars = 0, particles = 20, light = 1.1, radius = 2.5, sparkles = true},
    {name = "Comète", primary = Color3.fromRGB(160, 110, 255), secondary = Color3.fromRGB(90, 220, 255), groundRunes = 12, rings = 2, orbs = 4, pillars = 4, particles = 26, light = 1.3, radius = 2.7, trails = true},
    {name = "Mythique", primary = Color3.fromRGB(255, 80, 190), secondary = Color3.fromRGB(110, 240, 255), groundRunes = 12, rings = 3, orbs = 6, pillars = 6, particles = 34, light = 1.7, radius = 2.9, trails = true, sparkles = true, shockwave = true, lightning = true},
}

local records = {}
local reduced = false
local container = nil
local clock = 0

local function folder()
    if container and container.Parent then return container end
    container = Workspace:FindFirstChild("AspiAuraFX")
    if not container then
        container = Instance.new("Folder")
        container.Name = "AspiAuraFX"
        container.Parent = Workspace
    end
    return container
end

local function neonPart(parent, name, size, color, shape, transparency)
    local object = Instance.new("Part")
    object.Name = name
    object.Size = size
    object.Color = color
    object.Material = NEON
    object.Anchored = true
    object.CanCollide = false
    object.CanTouch = false
    object.CanQuery = false
    object.CastShadow = false
    object.Massless = true
    object.Transparency = transparency or 0
    if shape then object.Shape = shape end
    object.Parent = parent
    return object
end

local function hexColor(value, fallback)
    if type(value) ~= "string" or #value ~= 6 then return fallback end
    local r, g, b = tonumber(value:sub(1, 2), 16), tonumber(value:sub(3, 4), 16), tonumber(value:sub(5, 6), 16)
    if not r or not g or not b then return fallback end
    return Color3.fromRGB(r, g, b)
end

local function emitter(parent, style, accent)
    local object = Instance.new("ParticleEmitter")
    object.Name = "AuraParticles"
    object.Color = ColorSequence.new({ColorSequenceKeypoint.new(0, style.primary), ColorSequenceKeypoint.new(0.5, accent or style.secondary), ColorSequenceKeypoint.new(1, WHITE)})
    object.LightEmission = 1
    object.LightInfluence = 0
    object.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(0.4, 0.34), NumberSequenceKeypoint.new(1, 0)})
    object.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.7, 0.5), NumberSequenceKeypoint.new(1, 1)})
    object.Lifetime = NumberRange.new(0.9, 1.6)
    object.Rate = style.particles
    object.Speed = NumberRange.new(1.5, 3.5)
    object.SpreadAngle = Vector2.new(180, 180)
    object.Acceleration = Vector3.new(0, 3.5, 0)
    object.Rotation = NumberRange.new(0, 360)
    object.RotSpeed = NumberRange.new(-120, 120)
    object.Drag = 1.2
    object.LockedToPart = false
    object.Parent = parent
    return object
end

local function pointLight(parent, style)
    local object = Instance.new("PointLight")
    object.Name = "AuraLight"
    object.Color = style.primary
    object.Brightness = style.light
    object.Range = 10 + style.light * 6
    object.Shadows = false
    object.Parent = parent
    return object
end

-- Builds the visual pieces for one character.
local function build(record)
    local style = record.style
    local model = Instance.new("Model")
    model.Name = "AspiAura_" .. tostring(record.tier)
    model.Parent = folder()
    record.model = model
    record.pieces = {ground = {}, rings = {}, orbs = {}, pillars = {}, beams = {}}
    local primary, secondary, accent = style.primary, style.secondary, record.accent or style.secondary
    if record.tier >= 2 then
        record.pieces.groundRing = neonPart(model, "GroundRing", Vector3.new(0.08, style.radius * 2, style.radius * 2), primary, Enum.PartType.Cylinder, 0.35)
        record.pieces.groundDisc = neonPart(model, "GroundDisc", Vector3.new(0.05, style.radius * 1.5, style.radius * 1.5), accent, Enum.PartType.Cylinder, 0.85)
    end
    local root = record.root
    if not reduced then
        for index = 1, style.groundRunes do
            record.pieces.ground[index] = neonPart(model, "GroundRune", Vector3.new(0.5, 0.12, 0.22), index % 2 == 0 and accent or primary, nil, 0.1)
        end
        for ring = 1, style.rings do
            local runes = {}
            for index = 1, 6 do
                runes[index] = neonPart(model, "RingRune", Vector3.new(0.34, 0.5, 0.16), ring % 2 == 0 and accent or primary, nil, 0.05)
            end
            local band = {}
            for index = 1, 10 do
                band[index] = neonPart(model, "RingBand", Vector3.new((style.radius * 0.8 + ring * 0.25) * 0.64, 0.1, 0.12), ring % 2 == 0 and primary or secondary, nil, 0.25)
            end
            record.pieces.rings[ring] = {runes = runes, band = band}
        end
        for index = 1, style.orbs do
            local orb = neonPart(model, "Orb", Vector3.new(0.42, 0.42, 0.42), index % 2 == 0 and secondary or primary, Enum.PartType.Ball, 0)
            if style.trails then
                local a0 = Instance.new("Attachment")
                a0.Position = Vector3.new(-0.18, 0, 0)
                a0.Parent = orb
                local a1 = Instance.new("Attachment")
                a1.Position = Vector3.new(0.18, 0, 0)
                a1.Parent = orb
                local trail = Instance.new("Trail")
                trail.Attachment0 = a0
                trail.Attachment1 = a1
                trail.Color = ColorSequence.new(primary, accent)
                trail.LightEmission = 1
                trail.Lifetime = 0.45
                trail.WidthScale = NumberSequence.new(1, 0)
                trail.Transparency = NumberSequence.new(0.2, 1)
                trail.Parent = orb
            end
            record.pieces.orbs[index] = orb
        end
        for index = 1, style.pillars do
            record.pieces.pillars[index] = neonPart(model, "Pillar", Vector3.new(6.5, 0.2, 0.2), index % 2 == 0 and accent or primary, Enum.PartType.Cylinder, 0.45)
        end
        if root then
            record.pieces.particles = emitter(root, style, accent)
            if style.sparkles then
                local sparkles = Instance.new("Sparkles")
                sparkles.Name = "AuraSparkles"
                sparkles.SparkleColor = accent
                sparkles.Parent = root
                record.pieces.sparkles = sparkles
            end
        end
        if style.lightning and root then
            for index = 1, 3 do
                local a0 = Instance.new("Attachment")
                a0.Name = "AuraBolt" .. index
                a0.Position = Vector3.new(math.cos(index * 2.1) * 1.2, -2.6, math.sin(index * 2.1) * 1.2)
                a0.Parent = root
                local a1 = Instance.new("Attachment")
                a1.Name = "AuraBoltTop" .. index
                a1.Position = Vector3.new(math.cos(index * 2.1 + 1.5) * 2.2, 1.6, math.sin(index * 2.1 + 1.5) * 2.2)
                a1.Parent = root
                local beam = Instance.new("Beam")
                beam.Name = "Lightning"
                beam.Attachment0 = a0
                beam.Attachment1 = a1
                beam.Color = ColorSequence.new(secondary, WHITE)
                beam.LightEmission = 1
                beam.LightInfluence = 0
                beam.Width0 = 0.18
                beam.Width1 = 0.06
                beam.Segments = 10
                beam.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.8)})
                beam.FaceCamera = true
                beam.Parent = root
                record.pieces.beams[index] = beam
            end
        end
    end
    if root and style.light > 0 then record.pieces.light = pointLight(root, style) end
    record.nextShock = clock + 1.5
end

local function clear(record)
    if record.model then record.model:Destroy() end
    local root = record.root
    if root and root.Parent then
        for _, child in ipairs(root:GetChildren()) do
            if child.Name == "AuraParticles" or child.Name == "AuraSparkles" or child.Name == "AuraLight" or child.Name == "Lightning" or child.Name:match("^AuraBolt") then child:Destroy() end
        end
    end
    record.model = nil
    record.pieces = nil
end

function Auras.setReduced(flag)
    flag = flag == true
    if flag == reduced then return end
    reduced = flag
    for _, record in pairs(records) do
        clear(record)
        build(record)
    end
end

function Auras.isReduced() return reduced end

-- Attaches (or refreshes) the aura of a character for the given tier.
function Auras.apply(character, tier, accentHex)
    if not character or not character.Parent then return nil end
    tier = math.clamp(math.floor(tonumber(tier) or 1), 1, #Auras.STYLES)
    local root = character:FindFirstChild("HumanoidRootPart")
    if not root then return nil end
    local existing = records[character]
    if existing and existing.tier == tier and existing.root == root and existing.accentHex == accentHex and existing.model and existing.model.Parent then return existing end
    if existing then clear(existing) end
    local record = {character = character, root = root, tier = tier, style = Auras.STYLES[tier], accentHex = accentHex, accent = hexColor(accentHex, nil), phase = math.random() * math.pi * 2, humanoid = character:FindFirstChildOfClass("Humanoid"), visible = true}
    records[character] = record
    build(record)
    return record
end

function Auras.remove(character)
    local record = records[character]
    if not record then return end
    clear(record)
    records[character] = nil
end

function Auras.count()
    local total = 0
    for _ in pairs(records) do total = total + 1 end
    return total
end

function Auras.get(character) return records[character] end

local function setVisible(record, visible)
    if record.visible == visible then return end
    record.visible = visible
    if record.model then
        for _, object in ipairs(record.model:GetDescendants()) do
            if object:IsA("BasePart") then object.Transparency = visible and (object:GetAttribute("BaseTransparency") or object.Transparency) or 1 end
        end
    end
    if record.pieces and record.pieces.particles then record.pieces.particles.Enabled = visible end
    if record.pieces and record.pieces.sparkles then record.pieces.sparkles.Enabled = visible end
end

-- Advances every aura by dt seconds. cameraPosition culls distant auras.
function Auras.step(dt, cameraPosition)
    clock = clock + (dt or 0)
    for character, record in pairs(records) do
        local root = record.root
        if not character.Parent or not root or not root.Parent then
            clear(record)
            records[character] = nil
        else
            local position = root.Position
            local far = cameraPosition and (position - cameraPosition).Magnitude > 140
            if far then
                setVisible(record, false)
            else
                if not record.visible then setVisible(record, true) end
                local pieces = record.pieces
                if pieces then
                    local style = record.style
                    local t = clock + record.phase
                    local hip = (record.humanoid and record.humanoid.HipHeight or 2) + root.Size.Y / 2
                    local floorY = position.Y - hip + 0.12
                    local base = CFrame.new(position.X, floorY, position.Z)
                    if pieces.groundRing then
                        local pulse = 1 + math.sin(t * 2.4) * 0.04
                        pieces.groundRing.CFrame = base * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.pi / 2)
                        pieces.groundRing.Size = Vector3.new(0.08, style.radius * 2 * pulse, style.radius * 2 * pulse)
                        pieces.groundDisc.CFrame = base * CFrame.new(0, 0.03, 0) * CFrame.Angles(0, 0, math.pi / 2)
                    end
                    local runeCount = #pieces.ground
                    for index, rune in ipairs(pieces.ground) do
                        local angle = t * 0.8 + index * math.pi * 2 / runeCount
                        rune.CFrame = base * CFrame.Angles(0, -angle, 0) * CFrame.new(style.radius * 0.92, 0.12, 0)
                    end
                    for ringIndex, ring in ipairs(pieces.rings) do
                        local direction = ringIndex % 2 == 0 and -1 or 1
                        local height = position.Y - 0.6 + ringIndex * 0.9 + math.sin(t * 1.7 + ringIndex) * 0.25
                        local tilt = math.rad(12 + ringIndex * 8)
                        local frame = CFrame.new(position.X, height, position.Z) * CFrame.Angles(0, t * (1.1 + ringIndex * 0.35) * direction, 0) * CFrame.Angles(tilt, 0, 0)
                        local radius = style.radius * 0.8 + ringIndex * 0.25
                        for index, segment in ipairs(ring.band) do
                            local angle = index * math.pi * 2 / #ring.band + math.pi / 10
                            segment.CFrame = frame * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, radius)
                        end
                        for index, rune in ipairs(ring.runes) do
                            local angle = index * math.pi * 2 / #ring.runes
                            rune.CFrame = frame * CFrame.Angles(0, angle, 0) * CFrame.new(radius, 0, 0) * CFrame.Angles(0, 0, math.rad(20))
                        end
                    end
                    for index, orb in ipairs(pieces.orbs) do
                        local angle = t * 1.9 + index * math.pi * 2 / #pieces.orbs
                        local radius = style.radius + 0.4
                        orb.CFrame = CFrame.new(position.X + math.cos(angle) * radius, position.Y + math.sin(t * 2.6 + index * 1.3) * 1.1, position.Z + math.sin(angle) * radius)
                    end
                    for index, pillar in ipairs(pieces.pillars) do
                        local angle = -t * 0.7 + index * math.pi * 2 / #pieces.pillars
                        local radius = style.radius + 0.9
                        local rise = math.sin(t * 1.5 + index) * 0.4
                        pillar.CFrame = CFrame.new(position.X + math.cos(angle) * radius, floorY + 3.2 + rise, position.Z + math.sin(angle) * radius) * CFrame.Angles(0, 0, math.pi / 2)
                        pillar.Transparency = 0.35 + (math.sin(t * 3 + index) + 1) * 0.15
                    end
                    for index, beam in ipairs(pieces.beams) do
                        beam.CurveSize0 = math.sin(t * 17 + index * 5) * 2.2
                        beam.CurveSize1 = math.cos(t * 13 + index * 3) * 2.2
                        beam.Enabled = math.sin(t * 6 + index * 2) > -0.2
                    end
                    if style.shockwave and not reduced and clock >= (record.nextShock or 0) then
                        record.nextShock = clock + 2.2
                        local wave = neonPart(record.model, "Shockwave", Vector3.new(0.06, 1.5, 1.5), style.secondary, Enum.PartType.Cylinder, 0.2)
                        wave.CFrame = base * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.pi / 2)
                        local tween = TweenService:Create(wave, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Size = Vector3.new(0.06, style.radius * 5.5, style.radius * 5.5), Transparency = 1})
                        tween.Completed:Connect(function() if wave.Parent then wave:Destroy() end end)
                        tween:Play()
                    end
                end
            end
        end
    end
end

-- Announce text for the HUD when a player unlocks a new aura.
function Auras.describe(tier)
    local style = Auras.STYLES[math.clamp(math.floor(tonumber(tier) or 1), 1, #Auras.STYLES)]
    return style.name, style.primary
end

function Auras.destroy()
    for character in pairs(records) do Auras.remove(character) end
    if container and container.Parent then container:Destroy() end
    container = nil
end

return Auras
