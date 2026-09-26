-- ASPI FOLIE v4: furnished house, hall of champions, loot auras and avatar equipment.
-- Every room is a real interior (floors, walls, ceiling, furniture) built from
-- native parts and materials. Loot lies on the floor between the furniture:
-- no pads, no discs under common objects. Rarity auras and player auras are
-- server-described (attributes, lights, rings) and animated by the client.
local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")

local World = {}
World.__index = World

-- Palette: mature simulator look. Warm woods, stone, brass and deep accents;
-- neon is reserved for auras, signs and a few highlights.
local COLORS = {
    navy = Color3.fromRGB(38, 52, 92),
    dark = Color3.fromRGB(24, 34, 64),
    ink = Color3.fromRGB(28, 32, 44),
    mint = Color3.fromRGB(64, 224, 178),
    cream = Color3.fromRGB(246, 238, 222),
    white = Color3.fromRGB(250, 250, 250),
    orange = Color3.fromRGB(236, 124, 52),
    amber = Color3.fromRGB(244, 170, 64),
    floor = Color3.fromRGB(240, 222, 190),
    wood = Color3.fromRGB(168, 118, 72),
    woodDark = Color3.fromRGB(96, 64, 40),
    woodLight = Color3.fromRGB(212, 176, 124),
    oak = Color3.fromRGB(190, 150, 100),
    wall = Color3.fromRGB(232, 226, 212),
    sky = Color3.fromRGB(150, 196, 235),
    metal = Color3.fromRGB(150, 160, 175),
    steelDark = Color3.fromRGB(80, 88, 102),
    iron = Color3.fromRGB(60, 64, 72),
    pink = Color3.fromRGB(255, 110, 170),
    yellow = Color3.fromRGB(255, 214, 70),
    gold = Color3.fromRGB(255, 196, 64),
    goldDeep = Color3.fromRGB(214, 150, 32),
    brass = Color3.fromRGB(196, 160, 80),
    blue = Color3.fromRGB(70, 150, 255),
    plum = Color3.fromRGB(112, 66, 148),
    violet = Color3.fromRGB(150, 110, 220),
    purple = Color3.fromRGB(160, 110, 255),
    cyan = Color3.fromRGB(90, 220, 255),
    red = Color3.fromRGB(200, 50, 60),
    burgundy = Color3.fromRGB(110, 40, 52),
    sage = Color3.fromRGB(160, 190, 160),
    terracotta = Color3.fromRGB(196, 98, 70),
    slate = Color3.fromRGB(70, 78, 96),
    charcoal = Color3.fromRGB(40, 44, 54),
    concrete = Color3.fromRGB(170, 175, 180),
    marble = Color3.fromRGB(236, 232, 224),
    marbleDark = Color3.fromRGB(44, 40, 52),
    glass = Color3.fromRGB(180, 220, 240),
    leaf = Color3.fromRGB(70, 150, 80),
    leafDark = Color3.fromRGB(40, 100, 60),
    soil = Color3.fromRGB(80, 55, 40),
    clay = Color3.fromRGB(200, 120, 80),
    screen = Color3.fromRGB(80, 200, 255),
    tv = Color3.fromRGB(20, 22, 28),
}

-- Materials added to Roblox in 2022 (Carpet, Plaster, CeramicTiles, Leather)
-- are used when the engine exposes them and fall back to classic materials.
local function material(name, fallback)
    local ok, value = pcall(function() return Enum.Material[name] end)
    if ok and value then return value end
    return Enum.Material[fallback or "SmoothPlastic"]
end
local MAT = {
    plastic = Enum.Material.SmoothPlastic,
    neon = Enum.Material.Neon,
    wood = Enum.Material.Wood,
    planks = Enum.Material.WoodPlanks,
    marble = Enum.Material.Marble,
    slate = Enum.Material.Slate,
    concrete = Enum.Material.Concrete,
    brick = Enum.Material.Brick,
    cobble = Enum.Material.Cobblestone,
    metal = Enum.Material.Metal,
    diamond = Enum.Material.DiamondPlate,
    rust = Enum.Material.CorrodedMetal,
    fabric = Enum.Material.Fabric,
    glass = Enum.Material.Glass,
    granite = Enum.Material.Granite,
    foil = Enum.Material.Foil,
    force = Enum.Material.ForceField,
    carpet = material("Carpet", "Fabric"),
    plaster = material("Plaster", "SmoothPlastic"),
    tiles = material("CeramicTiles", "Marble"),
    leather = material("Leather", "SmoothPlastic"),
}

local function rgb(value, fallback)
    if type(value) == "table" and tonumber(value[1]) and tonumber(value[2]) and tonumber(value[3]) then
        if math.max(value[1], value[2], value[3]) <= 1 then return Color3.new(value[1], value[2], value[3]) end
        return Color3.fromRGB(value[1], value[2], value[3])
    end
    return fallback or COLORS.mint
end
local function tint(color, amount) return color:Lerp(Color3.new(1, 1, 1), amount) end
local function shade(color, amount) return color:Lerp(Color3.new(0, 0, 0), amount) end

local function folder(parent, name)
    local found = parent:FindFirstChild(name)
    if found and found:IsA("Folder") then return found end
    if found then found:Destroy() end
    local object = Instance.new("Folder")
    object.Name = name
    object.Parent = parent
    return object
end

local function part(parent, name, size, cf, color, mat, collide)
    local object = Instance.new("Part")
    object.Name = name
    object.Size = size
    object.CFrame = cf
    object.Color = color or COLORS.navy
    object.Material = mat or MAT.plastic
    object.Anchored = true
    object.CanCollide = collide == true
    object.CanTouch = false
    object.CanQuery = collide == true
    object.TopSurface = Enum.SurfaceType.Smooth
    object.BottomSurface = Enum.SurfaceType.Smooth
    object.CastShadow = collide == true
    object.Parent = parent
    return object
end

local function cylinder(parent, name, diameter, length, cf, color, mat, collide)
    local object = part(parent, name, Vector3.new(length, diameter, diameter), cf * CFrame.Angles(0, 0, math.pi / 2), color, mat, collide)
    object.Shape = Enum.PartType.Cylinder
    return object
end

-- Cylinder lying along the world/local X axis of `cf` (rods, pipes, logs).
local function rod(parent, name, diameter, length, cf, color, mat, collide)
    local object = part(parent, name, Vector3.new(length, diameter, diameter), cf, color, mat, collide)
    object.Shape = Enum.PartType.Cylinder
    return object
end

local function ball(parent, name, size, cf, color, mat, collide)
    local object = part(parent, name, size, cf, color, mat, collide)
    object.Shape = Enum.PartType.Ball
    return object
end

local function wedge(parent, name, size, cf, color, mat, collide)
    local object = Instance.new("WedgePart")
    object.Name = name
    object.Size = size
    object.CFrame = cf
    object.Color = color or COLORS.navy
    object.Material = mat or MAT.plastic
    object.Anchored = true
    object.CanCollide = collide == true
    object.CanTouch = false
    object.CanQuery = collide == true
    object.TopSurface = Enum.SurfaceType.Smooth
    object.BottomSurface = Enum.SurfaceType.Smooth
    object.CastShadow = collide == true
    object.Parent = parent
    return object
end

local function light(parent, color, brightness, range, shadows)
    local object = Instance.new("PointLight")
    object.Name = "Lamp"
    object.Color = color or COLORS.cream
    object.Brightness = brightness or 1
    object.Range = range or 24
    object.Shadows = shadows == true
    object.Parent = parent
    return object
end

local function textLabel(parent, text, size, color)
    local label = Instance.new("TextLabel")
    label.Name = "Label"
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Text = text
    label.TextColor3 = color or COLORS.cream
    label.Font = Enum.Font.GothamBold
    label.TextScaled = true
    label.TextWrapped = true
    local limit = Instance.new("UITextSizeConstraint")
    limit.MaxTextSize = size or 40
    limit.MinTextSize = 10
    limit.Parent = label
    label.Parent = parent
    return label
end

local function floorText(parent, name, text, position, width, depth, color, base)
    local plate = part(parent, name, Vector3.new(width, 0.04, depth), CFrame.new(position), base or COLORS.ink)
    local gui = Instance.new("SurfaceGui")
    gui.Name = "Sign"
    gui.Face = Enum.NormalId.Top
    gui.CanvasSize = Vector2.new(700, math.max(100, 700 * depth / width))
    gui.LightInfluence = 0
    gui.Parent = plate
    textLabel(gui, text, 75, color)
    return plate
end

local function wallText(parent, name, text, size, cf, color, base, textSize, face)
    local plate = part(parent, name, Vector3.new(size.X, size.Y, 0.2), cf, base or COLORS.ink)
    local gui = Instance.new("SurfaceGui")
    gui.Name = "Sign"
    gui.Face = face or Enum.NormalId.Front
    gui.CanvasSize = Vector2.new(120 * size.X, 120 * size.Y)
    gui.LightInfluence = 0
    gui.Parent = plate
    local label = textLabel(gui, text, textSize or 90, color)
    label.Font = Enum.Font.GothamBlack
    return plate
end

local function billboard(parent, adornee, text, width, height, offset, color, distance)
    local gui = Instance.new("BillboardGui")
    gui.Name = "Label"
    gui.Adornee = adornee
    gui.Size = UDim2.fromOffset(width, height)
    gui.StudsOffsetWorldSpace = offset
    gui.AlwaysOnTop = false
    gui.MaxDistance = distance or 90
    gui.Parent = parent
    local label = textLabel(gui, text, 22, color)
    label.TextStrokeColor3 = COLORS.dark
    label.TextStrokeTransparency = 0.25
    return gui
end

local function sanitizedModel(source, name)
    if not source or (not source:IsA("Model") and not source:IsA("BasePart")) then return nil end
    local ok, clone = pcall(function() return source:Clone() end)
    if not ok or not clone then return nil end
    local model
    if clone:IsA("Model") then
        model = clone
    else
        model = Instance.new("Model")
        clone.Parent = model
    end
    model.Name = name
    for _, object in ipairs(model:GetDescendants()) do
        if object:IsA("LuaSourceContainer") or object:IsA("Constraint") or object:IsA("JointInstance") or object:IsA("ProximityPrompt") or object:IsA("ClickDetector") or object:IsA("Sound") then
            object:Destroy()
        elseif object:IsA("BasePart") then
            object.Anchored = true
            object.CanCollide = false
            object.CanTouch = false
            object.CanQuery = false
            object.Massless = true
        end
    end
    if not model.PrimaryPart then model.PrimaryPart = model:FindFirstChildWhichIsA("BasePart", true) end
    if not model.PrimaryPart then model:Destroy() return nil end
    return model
end

local function visualBounds(model)
    local minimum = Vector3.new(math.huge, math.huge, math.huge)
    local maximum = Vector3.new(-math.huge, -math.huge, -math.huge)
    local found = false
    for _, object in ipairs(model:GetDescendants()) do
        if object:IsA("BasePart") and object.Transparency < 1 then
            local half = object.Size / 2
            for _, x in ipairs({-1, 1}) do
                for _, y in ipairs({-1, 1}) do
                    for _, z in ipairs({-1, 1}) do
                        local point = object.CFrame * Vector3.new(half.X * x, half.Y * y, half.Z * z)
                        minimum = Vector3.new(math.min(minimum.X, point.X), math.min(minimum.Y, point.Y), math.min(minimum.Z, point.Z))
                        maximum = Vector3.new(math.max(maximum.X, point.X), math.max(maximum.Y, point.Y), math.max(maximum.Z, point.Z))
                    end
                end
            end
            found = true
        end
    end
    if not found then return model:GetBoundingBox() end
    return CFrame.new((minimum + maximum) / 2), maximum - minimum
end

local function normalize(model, targetSize)
    local _, box = visualBounds(model)
    local maximum = math.max(box.X, box.Y, box.Z)
    if maximum > 0.001 then
        local factor = math.clamp(targetSize / maximum, 0.001, 1000)
        model:ScaleTo(model:GetScale() * factor)
    end
    local bounding = visualBounds(model)
    -- Translation preserves authored axes even if the source PrimaryPart is rotated.
    model:PivotTo(model:GetPivot() - bounding.Position)
    local origin = part(model, "CustomOrigin", Vector3.new(0.12, 0.12, 0.12), CFrame.new(), COLORS.navy)
    origin.Transparency = 1
    model.PrimaryPart = origin
end

-- Authored decor (Mado, trophy, imported statue) placed with its visible
-- bottom on `groundY`, facing `yaw` radians around Y.
local function placeDecor(self, assetId, name, targetSize, position, groundY, yaw)
    local model = sanitizedModel(self.decorAssets:FindFirstChild(assetId), name)
    if not model then return nil end
    normalize(model, targetSize)
    local bounds, dimensions = visualBounds(model)
    local lift = (groundY or 0.1) - (bounds.Position.Y - dimensions.Y / 2)
    model:PivotTo(CFrame.new(position.X, lift, position.Z) * CFrame.Angles(0, yaw or 0, 0))
    model:SetAttribute("ArtId", assetId)
    model.Parent = self.decor
    return model
end

local function lootGeometry(parent, item)
    local color = rgb(item.color, COLORS.orange)
    local scale = math.clamp(tonumber(item.size) or 1.1, 0.5, 4)
    local cf = CFrame.new(0, scale * 0.36, 0)
    local shape = item.shape or "block"
    if shape == "sphere" then
        ball(parent, "Body", Vector3.new(scale, scale, scale), cf, color)
        ball(parent, "Shine", Vector3.new(scale * 0.18, scale * 0.13, scale * 0.18), cf * CFrame.new(-scale * 0.18, scale * 0.4, -scale * 0.15), COLORS.cream)
    elseif shape == "gem" then
        local lower = part(parent, "CrystalCore", Vector3.new(scale * 0.65, scale * 0.8, scale * 0.65), cf * CFrame.Angles(0, math.pi / 4, 0), color, MAT.glass)
        lower.Reflectance = 0.2
        local crown = part(parent, "CrystalCrown", Vector3.new(scale * 0.48, scale * 0.48, scale * 0.48), cf * CFrame.new(0, scale * 0.4, 0) * CFrame.Angles(0, math.pi / 4, math.pi / 4), color, MAT.neon)
        crown.Transparency = 0.12
    elseif shape == "cylinder" then
        cylinder(parent, "Tin", scale * 0.75, scale, cf, color, MAT.metal)
        cylinder(parent, "Lid", scale * 0.83, scale * 0.1, cf * CFrame.new(0, scale * 0.51, 0), COLORS.cream, MAT.metal)
        cylinder(parent, "Bottom", scale * 0.83, scale * 0.08, cf * CFrame.new(0, -scale * 0.5, 0), COLORS.navy)
        part(parent, "LabelBand", Vector3.new(scale * 0.55, scale * 0.25, scale * 0.04), cf * CFrame.new(0, 0, -scale * 0.375), COLORS.cream)
    elseif shape == "star" then
        for point = 1, 5 do
            local angle = (point - 1) * math.pi * 2 / 5
            local ray = CFrame.new(math.sin(angle) * scale * 0.24, scale * 0.3, math.cos(angle) * scale * 0.24) * CFrame.Angles(0, angle, 0)
            part(parent, "StarRay" .. point, Vector3.new(scale * 0.26, scale * 0.23, scale * 0.6), ray, color, MAT.neon)
        end
        ball(parent, "StarCentre", Vector3.new(scale * 0.52, scale * 0.34, scale * 0.52), CFrame.new(0, scale * 0.3, 0), color, MAT.neon)
    else
        part(parent, "Parcel", Vector3.new(scale, scale * 0.72, scale * 0.84), cf, color)
        part(parent, "RibbonA", Vector3.new(scale * 1.02, scale * 0.08, scale * 0.15), cf * CFrame.new(0, scale * 0.38, 0), COLORS.cream)
        part(parent, "RibbonB", Vector3.new(scale * 0.15, scale * 0.08, scale * 0.86), cf * CFrame.new(0, scale * 0.39, 0), COLORS.cream)
    end
    return scale
end

-- ---------------------------------------------------------------------------
-- Layout. Six rooms in a 3 x 2 grid, the vault behind the museum, the hall of
-- champions (boards, statue, Mado's workshop) to the south. World coordinates.
-- ---------------------------------------------------------------------------
local WALL_H, DOOR_H, DOOR_W, WALL_T = 14, 9, 10, 1.6
local BOUNDS = {
    GOU = {-80, -26, 0, 50}, JOU = {-26, 26, 0, 50}, ATE = {26, 80, 0, 50},
    SAL = {-80, -26, -52, 0}, TRE = {-26, 26, -52, 0}, COS = {26, 80, -52, 0},
    VAU = {-28, 28, -104, -52},
}
local HALL = {-34, 34, 50, 96}
-- Doorways: axis of the wall, fixed coordinate, opening range, rooms joined.
local DOORS = {
    {axis = "z", fixed = -26, from = 21, to = 31, a = "GOU", b = "JOU"},
    {axis = "z", fixed = 26, from = 21, to = 31, a = "JOU", b = "ATE"},
    {axis = "z", fixed = -26, from = -31, to = -21, a = "SAL", b = "TRE"},
    {axis = "z", fixed = 26, from = -31, to = -21, a = "TRE", b = "COS"},
    {axis = "x", fixed = 0, from = -57, to = -47, a = "GOU", b = "SAL"},
    {axis = "x", fixed = 0, from = -5, to = 5, a = "JOU", b = "TRE"},
    {axis = "x", fixed = 0, from = 47, to = 57, a = "ATE", b = "COS"},
    {axis = "x", fixed = -52, from = -5, to = 5, a = "TRE", b = "VAU"},
    {axis = "x", fixed = 50, from = -9, to = 9, a = "JOU", b = "HALL"},
}

local function reserve(self, x1, z1, x2, z2, pad)
    pad = pad or 0
    self.obstacles[#self.obstacles + 1] = {math.min(x1, x2) - pad, math.min(z1, z2) - pad, math.max(x1, x2) + pad, math.max(z1, z2) + pad}
end

-- Reserve the ground footprint of a w x d box placed at `base` (any yaw).
local function footprint(self, base, w, d, pad)
    local minX, minZ, maxX, maxZ = math.huge, math.huge, -math.huge, -math.huge
    for _, sx in ipairs({-1, 1}) do
        for _, sz in ipairs({-1, 1}) do
            local corner = base * Vector3.new(sx * w / 2, 0, sz * d / 2)
            minX, maxX = math.min(minX, corner.X), math.max(maxX, corner.X)
            minZ, maxZ = math.min(minZ, corner.Z), math.max(maxZ, corner.Z)
        end
    end
    reserve(self, minX, minZ, maxX, maxZ, pad)
end

-- Iterates the solid stretches of a run between `from` and `to`, skipping
-- openings ({from, to} pairs). Calls fn(a, b) for each solid stretch.
local function stretches(from, to, openings, fn)
    local cuts = {}
    for _, gap in ipairs(openings or {}) do
        if gap[2] > from and gap[1] < to then cuts[#cuts + 1] = {math.max(from, gap[1]), math.min(to, gap[2])} end
    end
    table.sort(cuts, function(p, q) return p[1] < q[1] end)
    local cursor = from
    for _, gap in ipairs(cuts) do
        if gap[1] - cursor > 0.05 then fn(cursor, gap[1]) end
        cursor = math.max(cursor, gap[2])
    end
    if to - cursor > 0.05 then fn(cursor, to) end
end

local function alongCFrame(axis, fixed, center, y)
    if axis == "x" then return CFrame.new(center, y, fixed) end
    return CFrame.new(fixed, y, center)
end
local function alongSize(axis, length, height, thickness)
    if axis == "x" then return Vector3.new(length, height, thickness) end
    return Vector3.new(thickness, height, length)
end

-- A wall along `axis` at `fixed`, from..to, with door openings (full gaps up to
-- DOOR_H, wall above) and window openings ({from, to, sill, top}: glass between).
local function wall(self, name, axis, fixed, from, to, color, mat, doors, windows, height)
    local room = self.decor
    height = height or WALL_H
    local gaps = {}
    for _, door in ipairs(doors or {}) do gaps[#gaps + 1] = {door[1], door[2]} end
    for _, win in ipairs(windows or {}) do gaps[#gaps + 1] = {win[1], win[2]} end
    stretches(from, to, gaps, function(a, b)
        part(room, name, alongSize(axis, b - a, height, WALL_T), alongCFrame(axis, fixed, (a + b) / 2, height / 2), color, mat, true)
    end)
    for _, door in ipairs(doors or {}) do
        local a, b = math.max(from, door[1]), math.min(to, door[2])
        if b > a then
            part(room, name .. "Lintel", alongSize(axis, b - a, height - DOOR_H, WALL_T), alongCFrame(axis, fixed, (a + b) / 2, DOOR_H + (height - DOOR_H) / 2), color, mat, true)
        end
    end
    for _, win in ipairs(windows or {}) do
        local a, b = math.max(from, win[1]), math.min(to, win[2])
        local sill, top = win[3] or 3.5, win[4] or 9.5
        if b > a then
            part(room, name .. "UnderWindow", alongSize(axis, b - a, sill, WALL_T), alongCFrame(axis, fixed, (a + b) / 2, sill / 2), color, mat, true)
            part(room, name .. "OverWindow", alongSize(axis, b - a, height - top, WALL_T), alongCFrame(axis, fixed, (a + b) / 2, top + (height - top) / 2), color, mat, true)
            local glass = part(room, name .. "Glass", alongSize(axis, b - a - 0.6, top - sill - 0.6, 0.3), alongCFrame(axis, fixed, (a + b) / 2, (sill + top) / 2), COLORS.glass, MAT.glass, true)
            glass.Transparency = 0.45
            glass.Reflectance = 0.15
            glass.CastShadow = false
            -- Frame: sill, head and two jambs in dark wood, plus a centre mullion.
            part(room, name .. "Sill", alongSize(axis, b - a + 0.4, 0.35, WALL_T + 0.8), alongCFrame(axis, fixed, (a + b) / 2, sill), COLORS.woodDark, MAT.wood, true)
            part(room, name .. "Head", alongSize(axis, b - a + 0.4, 0.35, WALL_T + 0.4), alongCFrame(axis, fixed, (a + b) / 2, top), COLORS.woodDark, MAT.wood, false)
            for _, edge in ipairs({a, b}) do
                part(room, name .. "Jamb", alongSize(axis, 0.35, top - sill, WALL_T + 0.4), alongCFrame(axis, fixed, edge, (sill + top) / 2), COLORS.woodDark, MAT.wood, false)
            end
            part(room, name .. "Mullion", alongSize(axis, 0.25, top - sill, WALL_T + 0.2), alongCFrame(axis, fixed, (a + b) / 2, (sill + top) / 2), COLORS.woodDark, MAT.wood, false)
            part(room, name .. "Transom", alongSize(axis, b - a, 0.25, WALL_T + 0.2), alongCFrame(axis, fixed, (a + b) / 2, sill + (top - sill) * 0.62), COLORS.woodDark, MAT.wood, false)
        end
    end
end

-- Doors of a room, expressed on each of its four sides.
local function roomDoors(id)
    local bounds = BOUNDS[id] or HALL
    local x1, x2, z1, z2 = bounds[1], bounds[2], bounds[3], bounds[4]
    local sides = {west = {}, east = {}, north = {}, south = {}}
    for _, door in ipairs(DOORS) do
        if door.a == id or door.b == id then
            if door.axis == "z" and door.fixed == x1 then sides.west[#sides.west + 1] = {door.from, door.to}
            elseif door.axis == "z" and door.fixed == x2 then sides.east[#sides.east + 1] = {door.from, door.to}
            elseif door.axis == "x" and door.fixed == z1 then sides.north[#sides.north + 1] = {door.from, door.to}
            elseif door.axis == "x" and door.fixed == z2 then sides.south[#sides.south + 1] = {door.from, door.to} end
        end
    end
    return sides
end

-- Interior finish of a room: baseboard, chair rail and crown along each wall
-- (skipping doorways), inner wall panels in the room colour, ceiling with a
-- glazed skylight, and a warm ceiling lamp. Walls themselves are shared.
local function finishRoom(self, id, style)
    local room = self.decor
    local bounds = BOUNDS[id]
    local x1, x2, z1, z2 = bounds[1] + WALL_T / 2, bounds[2] - WALL_T / 2, bounds[3] + WALL_T / 2, bounds[4] - WALL_T / 2
    local doors = roomDoors(id)
    local height = style.height or WALL_H
    local function trims(axis, fixed, from, to, openings, inward)
        stretches(from, to, openings, function(a, b)
            local length = b - a
            local center = (a + b) / 2
            local offset = inward * 0.35
            local baseCf = axis == "x" and CFrame.new(center, 0.5, fixed + offset) or CFrame.new(fixed + offset, 0.5, center)
            part(room, "Baseboard_" .. id, alongSize(axis, length, 1.0, 0.7), baseCf, style.trim or COLORS.woodDark, style.trimMaterial or MAT.wood, false)
            if style.rail ~= false then
                local railCf = axis == "x" and CFrame.new(center, 4.6, fixed + inward * 0.25) or CFrame.new(fixed + inward * 0.25, 4.6, center)
                part(room, "ChairRail_" .. id, alongSize(axis, length, 0.35, 0.5), railCf, style.trim or COLORS.woodDark, style.trimMaterial or MAT.wood, false)
                -- Lower panel by default; dark-themed rooms skin the whole wall.
                local panelHeight = style.fullSkin and (height - 1.6) or 3.6
                local panelY = style.fullSkin and (0.8 + panelHeight / 2) or 2.6
                local lowerCf = axis == "x" and CFrame.new(center, panelY, fixed + inward * 0.12) or CFrame.new(fixed + inward * 0.12, panelY, center)
                part(room, "Wainscot_" .. id, alongSize(axis, length, panelHeight, 0.24), lowerCf, style.wainscot or tint(style.wall, 0.35), style.wainscotMaterial or MAT.plastic, false)
            end
            local crownCf = axis == "x" and CFrame.new(center, height - 0.45, fixed + inward * 0.35) or CFrame.new(fixed + inward * 0.35, height - 0.45, center)
            part(room, "Crown_" .. id, alongSize(axis, length, 0.9, 0.7), crownCf, style.crown or COLORS.cream, MAT.plastic, false)
        end)
    end
    trims("x", z1, x1, x2, doors.north, 1)
    trims("x", z2, x1, x2, doors.south, -1)
    trims("z", x1, z1, z2, doors.west, 1)
    trims("z", x2, z1, z2, doors.east, -1)
    -- Ceiling: four slabs around a glazed skylight so the sun still reaches the floor.
    local cx, cz = (x1 + x2) / 2, (z1 + z2) / 2
    local w, d = x2 - x1, z2 - z1
    local sky = style.skylight or 22
    local ceilingColor = style.ceiling or COLORS.cream
    part(room, "Ceiling_" .. id, Vector3.new(w, 1, (d - sky) / 2), CFrame.new(cx, height + 0.5, z1 + (d - sky) / 4), ceilingColor, MAT.plastic, true)
    part(room, "Ceiling_" .. id, Vector3.new(w, 1, (d - sky) / 2), CFrame.new(cx, height + 0.5, z2 - (d - sky) / 4), ceilingColor, MAT.plastic, true)
    part(room, "Ceiling_" .. id, Vector3.new((w - sky) / 2, 1, sky), CFrame.new(x1 + (w - sky) / 4, height + 0.5, cz), ceilingColor, MAT.plastic, true)
    part(room, "Ceiling_" .. id, Vector3.new((w - sky) / 2, 1, sky), CFrame.new(x2 - (w - sky) / 4, height + 0.5, cz), ceilingColor, MAT.plastic, true)
    local pane = part(room, "Skylight_" .. id, Vector3.new(sky, 0.4, sky), CFrame.new(cx, height + 0.5, cz), COLORS.glass, MAT.glass, true)
    pane.Transparency = 0.55
    pane.CastShadow = false
    part(room, "SkylightFrameA_" .. id, Vector3.new(sky + 0.8, 0.6, 0.6), CFrame.new(cx, height + 0.4, cz - sky / 2), style.trim or COLORS.woodDark, MAT.wood, false)
    part(room, "SkylightFrameA_" .. id, Vector3.new(sky + 0.8, 0.6, 0.6), CFrame.new(cx, height + 0.4, cz + sky / 2), style.trim or COLORS.woodDark, MAT.wood, false)
    part(room, "SkylightFrameB_" .. id, Vector3.new(0.6, 0.6, sky + 0.8), CFrame.new(cx - sky / 2, height + 0.4, cz), style.trim or COLORS.woodDark, MAT.wood, false)
    part(room, "SkylightFrameB_" .. id, Vector3.new(0.6, 0.6, sky + 0.8), CFrame.new(cx + sky / 2, height + 0.4, cz), style.trim or COLORS.woodDark, MAT.wood, false)
    part(room, "SkylightBar_" .. id, Vector3.new(0.35, 0.5, sky), CFrame.new(cx, height + 0.45, cz), style.trim or COLORS.woodDark, MAT.wood, false)
    part(room, "SkylightBar_" .. id, Vector3.new(sky, 0.5, 0.35), CFrame.new(cx, height + 0.45, cz), style.trim or COLORS.woodDark, MAT.wood, false)
    -- Two pendant lamps light the halves that the skylight does not reach.
    for _, sign in ipairs({-1, 1}) do
        local lx = cx + sign * (w / 4 + 2)
        rod(room, "LampCord_" .. id, 0.12, 3.2, CFrame.new(lx, height - 1.6, cz) * CFrame.Angles(0, 0, math.pi / 2), COLORS.ink, MAT.metal, false)
        local shadeTop = cylinder(room, "LampShade_" .. id, 3.2, 1.4, CFrame.new(lx, height - 3.6, cz), style.lamp or COLORS.ink, MAT.metal, false)
        local bulb = cylinder(room, "LampBulb_" .. id, 2.4, 0.3, CFrame.new(lx, height - 4.35, cz), tint(style.light or COLORS.cream, 0.3), MAT.neon, false)
        light(bulb, style.light or Color3.fromRGB(255, 236, 200), style.lightBrightness or 0.8, 40, false)
        shadeTop.CastShadow = false
    end
end

-- Level gate in a doorway with a stone/wood door frame and a name plate.
-- The gate collides on the server; the client removes the collision locally
-- once the player's level (or vault pass) allows it.
local function doorway(self, door, sector, color, frameColor, frameMaterial)
    local room = self.decor
    local axis, fixed = door.axis, door.fixed
    local center, width = (door.from + door.to) / 2, door.to - door.from
    local frameSize = axis == "x" and Vector3.new(0.9, DOOR_H, WALL_T + 1.0) or Vector3.new(WALL_T + 1.0, DOOR_H, 0.9)
    for _, edge in ipairs({door.from, door.to}) do
        part(room, "DoorPost", frameSize, alongCFrame(axis, fixed, edge, DOOR_H / 2), frameColor or COLORS.woodDark, frameMaterial or MAT.wood, true)
    end
    part(room, "DoorHead", alongSize(axis, width + 0.9, 1.1, WALL_T + 1.0), alongCFrame(axis, fixed, center, DOOR_H + 0.35), frameColor or COLORS.woodDark, frameMaterial or MAT.wood, true)
    local keystone = part(room, "DoorKeystone", alongSize(axis, 2.2, 1.4, WALL_T + 1.2), alongCFrame(axis, fixed, center, DOOR_H + 0.5), color, MAT.plastic, false)
    keystone.CastShadow = false
    if not sector then return nil end
    local size = axis == "x" and Vector3.new(width, DOOR_H - 0.2, 0.6) or Vector3.new(0.6, DOOR_H - 0.2, width)
    local gate = part(room, "Gate_" .. sector.id, size, alongCFrame(axis, fixed, center, (DOOR_H - 0.2) / 2), color, MAT.force, true)
    gate.Transparency = 0.25
    gate.CanQuery = false
    gate:SetAttribute("GateLevel", sector.minLevel or 1)
    gate:SetAttribute("GateVault", sector.vault == true)
    local sign = Instance.new("BillboardGui")
    sign.Name = "GateSign"
    sign.Adornee = gate
    sign.Size = UDim2.fromOffset(260, 90)
    sign.StudsOffsetWorldSpace = Vector3.new(0, DOOR_H / 2 + 2.2, 0)
    sign.MaxDistance = 120
    sign.Parent = gate
    local label = textLabel(sign, sector.vault and ("🔒 CHAMBRE FORTE\nNiv. " .. tostring(sector.minLevel) .. " ou Pass") or ("🔒 NIVEAU " .. tostring(sector.minLevel)), 30, COLORS.cream)
    label.Font = Enum.Font.GothamBlack
    label.TextStrokeTransparency = 0
    label.Name = "GateLabel"
    -- Room name plate above the frame, both faces.
    for _, face in ipairs({1, -1}) do
        local plateCf = alongCFrame(axis, fixed + face * (WALL_T / 2 + 0.75), center, DOOR_H + 2.3)
        if axis == "z" then plateCf = plateCf * CFrame.Angles(0, math.pi / 2, 0) end
        local plate = wallText(room, "DoorPlate_" .. sector.id, string.upper(sector.name), Vector3.new(width + 0.5, 1.6), plateCf, tint(color, 0.15), COLORS.ink, 70, face == 1 and Enum.NormalId.Front or Enum.NormalId.Back)
        plate.CastShadow = false
    end
    return gate
end

-- Scatter loot spawn points on the free floor of a room: a jittered grid,
-- kept away from furniture footprints (obstacles) and from the walls.
local function scatterSpawns(self, sector, bounds, target, spacing, seed)
    local rng = Random.new(seed)
    local x1, x2, z1, z2 = bounds[1] + 4.5, bounds[2] - 4.5, bounds[3] + 4.5, bounds[4] - 4.5
    spacing = spacing or 6.2
    local columns = math.max(2, math.floor((x2 - x1) / spacing + 0.5))
    local rows = math.max(2, math.floor((z2 - z1) / spacing + 0.5))
    local candidates = {}
    for column = 0, columns do
        for row = 0, rows do
            local px = x1 + (x2 - x1) * column / columns + rng:NextNumber(-1.4, 1.4)
            local pz = z1 + (z2 - z1) * row / rows + rng:NextNumber(-1.4, 1.4)
            px, pz = math.clamp(px, x1, x2), math.clamp(pz, z1, z2)
            local blocked = false
            for _, box in ipairs(self.obstacles) do
                if px > box[1] - 1.2 and px < box[3] + 1.2 and pz > box[2] - 1.2 and pz < box[4] + 1.2 then blocked = true break end
            end
            if not blocked then candidates[#candidates + 1] = {px, pz, rng:NextNumber()} end
        end
    end
    -- Deterministic thinning to the target count keeps the layout even.
    table.sort(candidates, function(a, b) return a[3] < b[3] end)
    local added = 0
    for _, candidate in ipairs(candidates) do
        if added >= target then break end
        local ok = true
        for _, existing in ipairs(self.spawnPoints) do
            if existing.sector == sector.id and (existing.position - Vector3.new(candidate[1], 0.7, candidate[2])).Magnitude < 3.6 then ok = false break end
        end
        if ok then
            self.spawnPoints[#self.spawnPoints + 1] = {position = Vector3.new(candidate[1], 0.7, candidate[2]), sector = sector.id}
            added = added + 1
        end
    end
    return added
end

-- ---------------------------------------------------------------------------
-- Furniture kit. Every builder takes a floor CFrame `cf` (position at y = 0,
-- yaw around Y) centred on the piece; local -Z is the front. Big pieces
-- collide and reserve their footprint so loot never spawns inside them.
-- ---------------------------------------------------------------------------
local FACE = {N = math.pi, S = 0, W = -math.pi / 2, E = math.pi / 2}
local function at(x, z, yaw) return CFrame.new(x, 0, z) * CFrame.Angles(0, yaw or 0, 0) end
local kit = {}

function kit.sofa(self, cf, length, color, accent)
    local room = self.decor
    length = length or 8
    local base = part(room, "SofaBase", Vector3.new(length, 1.6, 3.2), cf * CFrame.new(0, 1.0, 0), color, MAT.leather, true)
    part(room, "SofaBack", Vector3.new(length, 2.2, 1.0), cf * CFrame.new(0, 2.5, 1.1), color, MAT.leather, true)
    for _, side in ipairs({-1, 1}) do
        part(room, "SofaArm", Vector3.new(0.9, 1.1, 3.2), cf * CFrame.new(side * (length / 2 - 0.45), 2.2, 0), shade(color, 0.12), MAT.leather, true)
    end
    local seats = math.max(1, math.floor(length / 2.6))
    for index = 1, seats do
        local sx = -length / 2 + 0.9 + (length - 1.8) * (index - 0.5) / seats
        part(room, "SofaCushion", Vector3.new((length - 1.8) / seats - 0.2, 0.5, 2.3), cf * CFrame.new(sx, 1.95, -0.25), tint(color, 0.12), MAT.fabric, false)
    end
    part(room, "SofaPillow", Vector3.new(1.4, 1.4, 0.5), cf * CFrame.new(-length / 2 + 1.7, 2.6, 0.55) * CFrame.Angles(0, 0, math.rad(12)), accent or COLORS.amber, MAT.fabric, false)
    part(room, "SofaPillow", Vector3.new(1.4, 1.4, 0.5), cf * CFrame.new(length / 2 - 1.7, 2.6, 0.55) * CFrame.Angles(0, 0, math.rad(-10)), accent or COLORS.amber, MAT.fabric, false)
    for _, sx in ipairs({-1, 1}) do
        for _, sz in ipairs({-1, 1}) do
            part(room, "SofaFoot", Vector3.new(0.3, 0.4, 0.3), cf * CFrame.new(sx * (length / 2 - 0.6), 0.2, sz * 1.2), COLORS.woodDark, MAT.wood, false)
        end
    end
    footprint(self, cf, length, 3.4)
    return base
end

function kit.armchair(self, cf, color)
    local room = self.decor
    part(room, "ChairSeat", Vector3.new(3.2, 1.6, 3.0), cf * CFrame.new(0, 1.0, 0), color, MAT.leather, true)
    part(room, "ChairBack", Vector3.new(3.2, 2.4, 0.8), cf * CFrame.new(0, 2.6, 1.1), color, MAT.leather, true)
    for _, side in ipairs({-1, 1}) do
        part(room, "ChairArm", Vector3.new(0.7, 1.0, 3.0), cf * CFrame.new(side * 1.3, 2.1, 0), shade(color, 0.12), MAT.leather, false)
    end
    part(room, "ChairCushion", Vector3.new(1.7, 0.4, 2.0), cf * CFrame.new(0, 1.95, -0.2), tint(color, 0.12), MAT.fabric, false)
    footprint(self, cf, 3.4, 3.2)
end

function kit.coffeeTable(self, cf, w, d)
    local room = self.decor
    w, d = w or 5, d or 2.6
    local top = part(room, "TableTop", Vector3.new(w, 0.25, d), cf * CFrame.new(0, 1.55, 0), COLORS.glass, MAT.glass, true)
    top.Transparency = 0.35
    part(room, "TableShelf", Vector3.new(w - 0.6, 0.2, d - 0.6), cf * CFrame.new(0, 0.6, 0), COLORS.woodDark, MAT.wood, false)
    for _, sx in ipairs({-1, 1}) do
        for _, sz in ipairs({-1, 1}) do
            part(room, "TableLeg", Vector3.new(0.22, 1.5, 0.22), cf * CFrame.new(sx * (w / 2 - 0.3), 0.75, sz * (d / 2 - 0.3)), COLORS.brass, MAT.metal, false)
        end
    end
    footprint(self, cf, w, d)
end

function kit.chair(self, cf, color)
    local room = self.decor
    part(room, "Seat", Vector3.new(1.8, 0.25, 1.8), cf * CFrame.new(0, 1.75, 0), color or COLORS.woodDark, MAT.wood, true)
    part(room, "SeatBack", Vector3.new(1.8, 2.0, 0.22), cf * CFrame.new(0, 2.9, 0.8), color or COLORS.woodDark, MAT.wood, true)
    for _, sx in ipairs({-1, 1}) do
        for _, sz in ipairs({-1, 1}) do
            part(room, "ChairLeg", Vector3.new(0.18, 1.7, 0.18), cf * CFrame.new(sx * 0.75, 0.85, sz * 0.75), color or COLORS.woodDark, MAT.wood, false)
        end
    end
end

function kit.diningTable(self, cf, diameter, chairs, color)
    local room = self.decor
    diameter = diameter or 6
    cylinder(room, "DiningTop", diameter, 0.3, cf * CFrame.new(0, 3.0, 0), color or COLORS.oak, MAT.wood, true)
    cylinder(room, "DiningPost", 0.9, 2.8, cf * CFrame.new(0, 1.5, 0), COLORS.woodDark, MAT.wood, true)
    cylinder(room, "DiningFoot", diameter * 0.55, 0.25, cf * CFrame.new(0, 0.12, 0), COLORS.woodDark, MAT.wood, false)
    ball(room, "FruitBowl", Vector3.new(1.6, 0.5, 1.6), cf * CFrame.new(0, 3.35, 0), COLORS.cream, MAT.marble, false)
    for index = 1, 4 do
        local angle = index * math.pi / 2
        ball(room, "Fruit", Vector3.new(0.5, 0.5, 0.5), cf * CFrame.new(math.cos(angle) * 0.35, 3.65, math.sin(angle) * 0.35), index % 2 == 0 and COLORS.red or COLORS.amber, MAT.plastic, false)
    end
    for index = 1, chairs or 4 do
        local angle = (index - 1) * math.pi * 2 / (chairs or 4)
        local seat = cf * CFrame.Angles(0, -angle, 0) * CFrame.new(0, 0, -(diameter / 2 + 1.2)) * CFrame.Angles(0, math.pi, 0)
        kit.chair(self, seat, COLORS.woodDark)
    end
    footprint(self, cf, diameter + 3.2, diameter + 3.2)
end

function kit.bookshelf(self, cf, width, height, color, bookColors)
    local room = self.decor
    width, height = width or 6, height or 8
    color = color or COLORS.woodDark
    part(room, "ShelfBack", Vector3.new(width, height, 0.3), cf * CFrame.new(0, height / 2, 0.6), shade(color, 0.1), MAT.wood, true)
    for _, side in ipairs({-1, 1}) do
        part(room, "ShelfSide", Vector3.new(0.35, height, 1.5), cf * CFrame.new(side * (width / 2 - 0.17), height / 2, 0), color, MAT.wood, true)
    end
    local shelves = math.max(2, math.floor(height / 2.4))
    for index = 0, shelves do
        local y = 0.2 + (height - 0.4) * index / shelves
        part(room, "ShelfBoard", Vector3.new(width - 0.7, 0.22, 1.5), cf * CFrame.new(0, y, 0), color, MAT.wood, false)
        if index < shelves then
            local slot = 0
            local x = -width / 2 + 0.7
            while x < width / 2 - 1.2 do
                slot = slot + 1
                local bw = 0.35 + (slot % 3) * 0.12
                local bh = 1.3 + ((slot + index) % 4) * 0.25
                local book = bookColors and bookColors[(slot + index) % #bookColors + 1] or COLORS.burgundy
                part(room, "Book", Vector3.new(bw, bh, 1.1), cf * CFrame.new(x + bw / 2, y + 0.11 + bh / 2, 0.05), book, MAT.plastic, false)
                x = x + bw + 0.08
                if (slot + index) % 5 == 4 then x = x + 0.6 end
            end
        end
    end
    part(room, "ShelfTop", Vector3.new(width, 0.35, 1.7), cf * CFrame.new(0, height + 0.1, 0), color, MAT.wood, false)
    footprint(self, cf, width, 1.8)
end

function kit.plant(self, cf, size, potColor)
    local room = self.decor
    size = size or 1
    local pot = cylinder(room, "Pot", 1.8 * size, 1.6 * size, cf * CFrame.new(0, 0.8 * size, 0), potColor or COLORS.clay, MAT.plastic, true)
    cylinder(room, "PotRim", 2.0 * size, 0.25 * size, cf * CFrame.new(0, 1.55 * size, 0), shade(potColor or COLORS.clay, 0.15), MAT.plastic, false)
    cylinder(room, "Soil", 1.6 * size, 0.2 * size, cf * CFrame.new(0, 1.65 * size, 0), COLORS.soil, MAT.slate, false)
    rod(room, "Stem", 0.22 * size, 2.4 * size, cf * CFrame.new(0, 2.8 * size, 0) * CFrame.Angles(0, 0, math.pi / 2), COLORS.leafDark, MAT.wood, false)
    for index = 1, 6 do
        local angle = index * math.pi / 3
        local leaf = ball(room, "Leaf", Vector3.new(1.4 * size, 0.6 * size, 2.4 * size), cf * CFrame.new(math.cos(angle) * 0.9 * size, 3.6 * size + (index % 2) * 0.5 * size, math.sin(angle) * 0.9 * size) * CFrame.Angles(0, -angle + math.pi / 2, math.rad(-25)), index % 2 == 0 and COLORS.leaf or COLORS.leafDark, MAT.plastic, false)
        leaf.CastShadow = true
    end
    ball(room, "LeafCrown", Vector3.new(1.6 * size, 1.2 * size, 1.6 * size), cf * CFrame.new(0, 4.3 * size, 0), COLORS.leaf, MAT.plastic, false)
    footprint(self, cf, 2.4 * size, 2.4 * size)
    return pot
end

function kit.floorLamp(self, cf, color, lampColor)
    local room = self.decor
    cylinder(room, "LampFoot", 1.4, 0.2, cf * CFrame.new(0, 0.1, 0), COLORS.iron, MAT.metal, true)
    rod(room, "LampPole", 0.16, 5.6, cf * CFrame.new(0, 3.0, 0) * CFrame.Angles(0, 0, math.pi / 2), COLORS.brass, MAT.metal, false)
    local shadePart = cylinder(room, "LampShade", 2.4, 1.6, cf * CFrame.new(0, 6.3, 0), color or COLORS.cream, MAT.fabric, false)
    local bulb = ball(room, "LampBulb", Vector3.new(0.7, 0.7, 0.7), cf * CFrame.new(0, 6.0, 0), tint(lampColor or COLORS.amber, 0.5), MAT.neon, false)
    light(bulb, lampColor or Color3.fromRGB(255, 220, 160), 0.7, 18, false)
    shadePart.CastShadow = false
    footprint(self, cf, 1.6, 1.6)
end

function kit.picture(self, cf, w, h, frameColor, canvas, accent)
    local room = self.decor
    part(room, "PictureFrame", Vector3.new(w, h, 0.25), cf, frameColor or COLORS.goldDeep, MAT.metal, false)
    part(room, "PictureCanvas", Vector3.new(w - 0.6, h - 0.6, 0.12), cf * CFrame.new(0, 0, -0.12), canvas or COLORS.sage, MAT.plastic, false)
    if accent then
        ball(room, "PictureMotif", Vector3.new(w * 0.4, h * 0.4, 0.08), cf * CFrame.new(-w * 0.12, h * 0.1, -0.2), accent, MAT.plastic, false)
        part(room, "PictureMotif", Vector3.new(w * 0.7, h * 0.25, 0.06), cf * CFrame.new(0, -h * 0.28, -0.2), shade(accent, 0.3), MAT.plastic, false)
    end
end

function kit.rug(self, cf, w, d, color, border, round)
    local room = self.decor
    if round then
        cylinder(room, "RugBorder", w, 0.08, cf * CFrame.new(0, 0.04, 0), border or COLORS.cream, MAT.carpet, false)
        cylinder(room, "Rug", w - 2.2, 0.1, cf * CFrame.new(0, 0.05, 0), color, MAT.carpet, false)
        cylinder(room, "RugCentre", w * 0.35, 0.11, cf * CFrame.new(0, 0.055, 0), border or COLORS.cream, MAT.carpet, false)
    else
        part(room, "RugBorder", Vector3.new(w, 0.08, d), cf * CFrame.new(0, 0.04, 0), border or COLORS.cream, MAT.carpet, false)
        part(room, "Rug", Vector3.new(w - 2.0, 0.1, d - 2.0), cf * CFrame.new(0, 0.05, 0), color, MAT.carpet, false)
        part(room, "RugCentre", Vector3.new(w * 0.45, 0.11, d * 0.45), cf * CFrame.new(0, 0.055, 0), border or COLORS.cream, MAT.carpet, false)
    end
end

function kit.counterRun(self, cf, length, color, top)
    local room = self.decor
    part(room, "Cabinet", Vector3.new(length, 3.0, 2.6), cf * CFrame.new(0, 1.5, 0), color, MAT.wood, true)
    part(room, "Countertop", Vector3.new(length + 0.3, 0.3, 2.9), cf * CFrame.new(0, 3.15, -0.1), top or COLORS.marble, MAT.marble, true)
    part(room, "Kickboard", Vector3.new(length, 0.5, 0.2), cf * CFrame.new(0, 0.25, -1.3), COLORS.ink, MAT.plastic, false)
    local doors = math.max(1, math.floor(length / 2.2))
    for index = 1, doors do
        local x = -length / 2 + (length) * (index - 0.5) / doors
        part(room, "CabinetDoor", Vector3.new(length / doors - 0.25, 2.1, 0.12), cf * CFrame.new(x, 1.55, -1.32), tint(color, 0.08), MAT.wood, false)
        part(room, "CabinetHandle", Vector3.new(0.6, 0.12, 0.12), cf * CFrame.new(x, 2.4, -1.42), COLORS.brass, MAT.metal, false)
    end
    footprint(self, cf, length, 2.8)
end

function kit.upperCabinets(self, cf, length, color)
    local room = self.decor
    part(room, "UpperCabinet", Vector3.new(length, 3.2, 1.6), cf * CFrame.new(0, 8.4, 0), color, MAT.wood, false)
    local doors = math.max(1, math.floor(length / 2.2))
    for index = 1, doors do
        local x = -length / 2 + (length) * (index - 0.5) / doors
        part(room, "UpperDoor", Vector3.new(length / doors - 0.25, 2.8, 0.12), cf * CFrame.new(x, 8.4, -0.82), tint(color, 0.08), MAT.wood, false)
        part(room, "UpperHandle", Vector3.new(0.12, 0.6, 0.12), cf * CFrame.new(x + (index % 2 == 0 and -0.6 or 0.6), 7.6, -0.92), COLORS.brass, MAT.metal, false)
    end
    part(room, "Backsplash", Vector3.new(length, 3.4, 0.2), cf * CFrame.new(0, 5.0, 0.7), COLORS.cream, MAT.tiles, false)
end

function kit.fridge(self, cf, color)
    local room = self.decor
    part(room, "Fridge", Vector3.new(3.2, 7.2, 2.8), cf * CFrame.new(0, 3.6, 0), color or COLORS.metal, MAT.metal, true)
    part(room, "FridgeDoorLine", Vector3.new(3.0, 0.08, 0.1), cf * CFrame.new(0, 4.6, -1.42), COLORS.ink, MAT.plastic, false)
    part(room, "FridgeHandle", Vector3.new(0.18, 2.2, 0.2), cf * CFrame.new(1.1, 2.9, -1.5), COLORS.ink, MAT.metal, false)
    part(room, "FridgeHandle", Vector3.new(0.18, 1.6, 0.2), cf * CFrame.new(1.1, 5.7, -1.5), COLORS.ink, MAT.metal, false)
    part(room, "FridgeMagnet", Vector3.new(0.5, 0.5, 0.08), cf * CFrame.new(-0.7, 5.4, -1.45), COLORS.red, MAT.plastic, false)
    part(room, "FridgeMagnet", Vector3.new(0.5, 0.6, 0.08), cf * CFrame.new(-0.1, 5.0, -1.45), COLORS.cyan, MAT.plastic, false)
    footprint(self, cf, 3.4, 3.0)
end

function kit.stove(self, cf)
    local room = self.decor
    part(room, "Stove", Vector3.new(3.4, 3.0, 2.6), cf * CFrame.new(0, 1.5, 0), COLORS.metal, MAT.metal, true)
    part(room, "StoveTop", Vector3.new(3.4, 0.2, 2.6), cf * CFrame.new(0, 3.1, 0), COLORS.ink, MAT.plastic, true)
    for _, sx in ipairs({-0.8, 0.8}) do
        for _, sz in ipairs({-0.6, 0.6}) do
            cylinder(room, "Burner", 1.0, 0.08, cf * CFrame.new(sx, 3.24, sz), COLORS.iron, MAT.metal, false)
        end
    end
    part(room, "OvenWindow", Vector3.new(2.4, 1.2, 0.1), cf * CFrame.new(0, 1.5, -1.32), COLORS.ink, MAT.glass, false)
    part(room, "OvenHandle", Vector3.new(2.6, 0.15, 0.2), cf * CFrame.new(0, 2.5, -1.42), COLORS.metal, MAT.metal, false)
    for index = 1, 4 do
        cylinder(room, "Knob", 0.3, 0.2, cf * CFrame.new(-1.2 + index * 0.5, 2.85, -1.38) * CFrame.Angles(math.pi / 2, 0, 0), COLORS.ink, MAT.plastic, false)
    end
    part(room, "Hood", Vector3.new(3.6, 1.4, 2.2), cf * CFrame.new(0, 8.2, 0.2), COLORS.metal, MAT.metal, false)
    part(room, "HoodDuct", Vector3.new(1.4, 4.8, 1.4), cf * CFrame.new(0, 11.2, 0.6), COLORS.metal, MAT.metal, false)
    for index = 1, 3 do
        local pan = cylinder(room, "Pan", 1.1, 0.25, cf * CFrame.new(-1.4 + index * 0.9, 6.3, 0.5) * CFrame.Angles(math.pi / 2, 0, 0), index == 2 and COLORS.brass or COLORS.iron, MAT.metal, false)
        pan.CastShadow = false
    end
    footprint(self, cf, 3.6, 2.8)
end

function kit.sink(self, cf)
    local room = self.decor
    part(room, "Basin", Vector3.new(2.6, 0.9, 1.8), cf * CFrame.new(0, 2.9, 0), COLORS.metal, MAT.metal, false)
    part(room, "BasinInside", Vector3.new(2.2, 0.4, 1.4), cf * CFrame.new(0, 3.2, 0), shade(COLORS.metal, 0.35), MAT.metal, false)
    rod(room, "Tap", 0.2, 1.6, cf * CFrame.new(0, 4.0, 0.8) * CFrame.Angles(0, 0, math.pi / 2), COLORS.metal, MAT.metal, false)
    rod(room, "TapSpout", 0.18, 1.2, cf * CFrame.new(0, 4.75, 0.3) * CFrame.Angles(0, math.pi / 2, 0), COLORS.metal, MAT.metal, false)
end

function kit.tv(self, cf, width)
    local room = self.decor
    width = width or 7
    part(room, "TvConsole", Vector3.new(width + 1, 1.6, 1.8), cf * CFrame.new(0, 0.8, 0), COLORS.woodDark, MAT.wood, true)
    part(room, "TvFrame", Vector3.new(width, width * 0.56, 0.3), cf * CFrame.new(0, 2.2 + width * 0.28, 0.4), COLORS.ink, MAT.plastic, false)
    local screen = part(room, "TvScreen", Vector3.new(width - 0.4, width * 0.56 - 0.4, 0.08), cf * CFrame.new(0, 2.2 + width * 0.28, 0.2), COLORS.screen, MAT.neon, false)
    screen.Transparency = 0.15
    light(screen, COLORS.screen, 0.5, 12, false)
    part(room, "Console", Vector3.new(1.6, 0.4, 1.0), cf * CFrame.new(-width / 4, 1.8, -0.2), COLORS.charcoal, MAT.plastic, false)
    part(room, "Speaker", Vector3.new(0.8, 1.6, 0.8), cf * CFrame.new(width / 2 + 1.2, 0.8, 0), COLORS.charcoal, MAT.fabric, false)
    part(room, "Speaker", Vector3.new(0.8, 1.6, 0.8), cf * CFrame.new(-width / 2 - 1.2, 0.8, 0), COLORS.charcoal, MAT.fabric, false)
    footprint(self, cf, width + 3.5, 2.0)
end

function kit.beanbag(self, cf, color)
    local room = self.decor
    ball(room, "Beanbag", Vector3.new(3.4, 2.0, 3.4), cf * CFrame.new(0, 0.95, 0), color, MAT.fabric, true)
    ball(room, "BeanbagTop", Vector3.new(2.6, 1.2, 2.6), cf * CFrame.new(0, 1.6, 0.3), shade(color, 0.1), MAT.fabric, false)
    footprint(self, cf, 3.4, 3.4)
end

function kit.toyChest(self, cf, color)
    local room = self.decor
    part(room, "Chest", Vector3.new(4.2, 2.2, 2.4), cf * CFrame.new(0, 1.1, 0), color, MAT.wood, true)
    part(room, "ChestLid", Vector3.new(4.4, 0.5, 2.6), cf * CFrame.new(0, 2.5, 0.2) * CFrame.Angles(math.rad(-25), 0, 0), shade(color, 0.15), MAT.wood, false)
    part(room, "ChestBand", Vector3.new(4.3, 0.3, 2.5), cf * CFrame.new(0, 1.4, 0), COLORS.brass, MAT.metal, false)
    ball(room, "ChestBall", Vector3.new(1.0, 1.0, 1.0), cf * CFrame.new(-1.0, 2.5, -0.2), COLORS.red, MAT.plastic, false)
    part(room, "ChestBlock", Vector3.new(0.8, 0.8, 0.8), cf * CFrame.new(1.0, 2.6, 0) * CFrame.Angles(0, math.rad(20), 0), COLORS.blue, MAT.plastic, false)
    footprint(self, cf, 4.4, 2.6)
end

function kit.hoop(self, cf)
    local room = self.decor
    part(room, "Backboard", Vector3.new(4.0, 3.0, 0.25), cf * CFrame.new(0, 8.5, 0), COLORS.white, MAT.plastic, false)
    part(room, "BackboardBox", Vector3.new(1.6, 1.2, 0.3), cf * CFrame.new(0, 8.0, -0.05), COLORS.red, MAT.plastic, false)
    local ring = cylinder(room, "Hoop", 1.8, 0.15, cf * CFrame.new(0, 7.4, -1.0), COLORS.orange, MAT.metal, false)
    ring.CastShadow = false
    cylinder(room, "Net", 1.5, 1.4, cf * CFrame.new(0, 6.6, -1.0), COLORS.white, MAT.fabric, false).Transparency = 0.35
end

function kit.workbench(self, cf, length)
    local room = self.decor
    length = length or 10
    part(room, "BenchTop", Vector3.new(length, 0.5, 3.2), cf * CFrame.new(0, 3.2, 0), COLORS.oak, MAT.planks, true)
    part(room, "BenchApron", Vector3.new(length, 1.0, 3.0), cf * CFrame.new(0, 2.5, 0), COLORS.steelDark, MAT.metal, true)
    for _, sx in ipairs({-1, 1}) do
        for _, sz in ipairs({-1, 1}) do
            part(room, "BenchLeg", Vector3.new(0.4, 2.2, 0.4), cf * CFrame.new(sx * (length / 2 - 0.5), 1.1, sz * 1.2), COLORS.steelDark, MAT.metal, false)
        end
    end
    part(room, "BenchShelf", Vector3.new(length - 1.2, 0.2, 2.6), cf * CFrame.new(0, 0.7, 0), COLORS.steelDark, MAT.metal, false)
    part(room, "Vice", Vector3.new(1.2, 0.9, 1.4), cf * CFrame.new(length / 2 - 2.0, 3.9, -0.6), COLORS.iron, MAT.metal, false)
    cylinder(room, "PaintCan", 0.9, 1.1, cf * CFrame.new(-length / 2 + 2.0, 4.0, 0.4), COLORS.amber, MAT.metal, false)
    cylinder(room, "PaintCan", 0.9, 1.1, cf * CFrame.new(-length / 2 + 3.1, 4.0, 0.1), COLORS.red, MAT.metal, false)
    part(room, "Toolbox", Vector3.new(2.4, 1.0, 1.2), cf * CFrame.new(0.5, 3.95, 0.5), COLORS.red, MAT.metal, false)
    part(room, "ToolboxHandle", Vector3.new(1.2, 0.2, 0.2), cf * CFrame.new(0.5, 4.55, 0.5), COLORS.ink, MAT.metal, false)
    footprint(self, cf, length, 3.4)
end

function kit.pegboard(self, cf, width, height)
    local room = self.decor
    width, height = width or 10, height or 5
    part(room, "Pegboard", Vector3.new(width, height, 0.3), cf * CFrame.new(0, 5.5 + height / 2, 0), COLORS.oak, MAT.planks, false)
    part(room, "PegboardFrame", Vector3.new(width + 0.4, height + 0.4, 0.2), cf * CFrame.new(0, 5.5 + height / 2, 0.1), COLORS.steelDark, MAT.metal, false)
    local tools = {{"Hammer", COLORS.iron}, {"Wrench", COLORS.metal}, {"Saw", COLORS.metal}, {"Screwdriver", COLORS.red}, {"Pliers", COLORS.iron}}
    for index, tool in ipairs(tools) do
        local x = -width / 2 + width * (index - 0.5) / #tools
        rod(room, tool[1], 0.22, 2.2, cf * CFrame.new(x, 6.5 + height / 2 - 0.5, -0.3) * CFrame.Angles(0, 0, math.pi / 2), COLORS.woodDark, MAT.wood, false)
        part(room, tool[1] .. "Head", Vector3.new(1.1, 0.5, 0.35), cf * CFrame.new(x, 7.7 + height / 2 - 0.5, -0.3), tool[2], MAT.metal, false)
    end
end

function kit.toolChest(self, cf, color)
    local room = self.decor
    part(room, "ToolChest", Vector3.new(4.0, 3.6, 2.2), cf * CFrame.new(0, 2.2, 0), color or COLORS.red, MAT.metal, true)
    for index = 1, 4 do
        part(room, "Drawer", Vector3.new(3.6, 0.7, 0.1), cf * CFrame.new(0, 0.9 + index * 0.8, -1.12), shade(color or COLORS.red, 0.1), MAT.metal, false)
        part(room, "DrawerHandle", Vector3.new(1.6, 0.14, 0.14), cf * CFrame.new(0, 0.9 + index * 0.8, -1.2), COLORS.metal, MAT.metal, false)
    end
    for _, sx in ipairs({-1, 1}) do
        for _, sz in ipairs({-1, 1}) do
            cylinder(room, "Caster", 0.5, 0.3, cf * CFrame.new(sx * 1.5, 0.25, sz * 0.8) * CFrame.Angles(0, 0, math.pi / 2), COLORS.ink, MAT.plastic, false)
        end
    end
    footprint(self, cf, 4.2, 2.4)
end

function kit.barrel(self, cf, color)
    local room = self.decor
    cylinder(room, "Barrel", 2.6, 3.4, cf * CFrame.new(0, 1.7, 0), color or COLORS.steelDark, MAT.rust, true)
    cylinder(room, "BarrelBand", 2.7, 0.3, cf * CFrame.new(0, 1.0, 0), COLORS.iron, MAT.metal, false)
    cylinder(room, "BarrelBand", 2.7, 0.3, cf * CFrame.new(0, 2.5, 0), COLORS.iron, MAT.metal, false)
    footprint(self, cf, 2.8, 2.8)
end

function kit.shelfUnit(self, cf, width, height, color, items)
    local room = self.decor
    width, height = width or 6, height or 7
    for _, sx in ipairs({-1, 1}) do
        for _, sz in ipairs({-1, 1}) do
            part(room, "ShelfPost", Vector3.new(0.3, height, 0.3), cf * CFrame.new(sx * (width / 2 - 0.15), height / 2, sz * 0.85), color or COLORS.steelDark, MAT.metal, true)
        end
    end
    local levels = math.max(2, math.floor(height / 2.3))
    for index = 0, levels do
        local y = 0.3 + (height - 0.6) * index / levels
        part(room, "ShelfPlank", Vector3.new(width, 0.2, 2.0), cf * CFrame.new(0, y, 0), color or COLORS.steelDark, MAT.metal, true)
        if index < levels and items then
            for slot = 1, 3 do
                local item = items[(slot + index) % #items + 1]
                local x = -width / 2 + width * (slot - 0.5) / 3
                if item.shape == "can" then
                    cylinder(room, "ShelfItem", 1.0, 1.2, cf * CFrame.new(x, y + 0.7, 0), item.color, MAT.metal, false)
                else
                    part(room, "ShelfItem", Vector3.new(1.4, 1.0, 1.2), cf * CFrame.new(x, y + 0.6, 0), item.color, MAT.plastic, false)
                end
            end
        end
    end
    footprint(self, cf, width, 2.2)
end

function kit.ladder(self, cf, height)
    local room = self.decor
    height = height or 9
    for _, side in ipairs({-1, 1}) do
        part(room, "LadderRail", Vector3.new(0.25, height, 0.35), cf * CFrame.new(side * 0.9, height / 2, 0) * CFrame.Angles(math.rad(-8), 0, 0), COLORS.oak, MAT.wood, false)
    end
    for index = 1, math.floor(height / 1.2) do
        rod(room, "LadderRung", 0.2, 1.8, cf * CFrame.new(0, index * 1.2 - 0.4, -(index * 1.2 - 0.4) * math.tan(math.rad(8))), COLORS.oak, MAT.wood, false)
    end
    footprint(self, cf, 2.0, 2.0)
end

function kit.gear(self, cf, diameter, color)
    local room = self.decor
    local disc = cylinder(room, "Gear", diameter, 0.4, cf * CFrame.Angles(math.pi / 2, 0, 0), color or COLORS.brass, MAT.metal, false)
    disc.CastShadow = false
    local teeth = math.max(6, math.floor(diameter * 2.2))
    for index = 1, teeth do
        local angle = index * math.pi * 2 / teeth
        part(room, "GearTooth", Vector3.new(diameter * 0.16, diameter * 0.14, 0.4), cf * CFrame.Angles(0, 0, angle) * CFrame.new(0, diameter / 2 + diameter * 0.06, 0), color or COLORS.brass, MAT.metal, false)
    end
    cylinder(room, "GearHub", diameter * 0.3, 0.5, cf * CFrame.Angles(math.pi / 2, 0, 0), COLORS.iron, MAT.metal, false)
end

function kit.fireplace(self, cf, width)
    local room = self.decor
    width = width or 8
    part(room, "Hearth", Vector3.new(width, 6.5, 2.6), cf * CFrame.new(0, 3.25, 0), COLORS.terracotta, MAT.brick, true)
    part(room, "Mantel", Vector3.new(width + 0.8, 0.5, 3.0), cf * CFrame.new(0, 6.6, 0), COLORS.woodDark, MAT.wood, true)
    part(room, "Chimney", Vector3.new(width * 0.6, WALL_H - 7, 2.2), cf * CFrame.new(0, 6.9 + (WALL_H - 7) / 2, 0.2), COLORS.terracotta, MAT.brick, false)
    part(room, "Firebox", Vector3.new(width * 0.5, 3.6, 1.6), cf * CFrame.new(0, 2.0, -0.6), COLORS.ink, MAT.slate, false)
    for index = 1, 3 do
        rod(room, "Log", 0.5, width * 0.35, cf * CFrame.new(0, 0.6 + index * 0.3, -0.7 + (index - 2) * 0.3), COLORS.woodDark, MAT.wood, false)
    end
    local flame = ball(room, "Flame", Vector3.new(width * 0.32, 2.0, 1.0), cf * CFrame.new(0, 1.9, -0.7), COLORS.amber, MAT.neon, false)
    ball(room, "FlameCore", Vector3.new(width * 0.18, 1.2, 0.7), cf * CFrame.new(0, 1.7, -0.75), COLORS.yellow, MAT.neon, false)
    light(flame, Color3.fromRGB(255, 170, 80), 1.6, 26, false)
    local fire = Instance.new("Fire")
    fire.Name = "HearthFire"
    fire.Size = 3
    fire.Heat = 6
    fire.Color = COLORS.amber
    fire.SecondaryColor = COLORS.red
    fire.Parent = flame
    part(room, "FireGrate", Vector3.new(width * 0.5, 0.9, 0.15), cf * CFrame.new(0, 0.6, -1.32), COLORS.iron, MAT.metal, false)
    footprint(self, cf, width + 1, 3.2)
end

function kit.column(self, cf, height, diameter, color, capital)
    local room = self.decor
    height, diameter = height or WALL_H, diameter or 2.4
    cylinder(room, "Column", diameter, height - 2.2, cf * CFrame.new(0, height / 2, 0), color or COLORS.marble, MAT.marble, true)
    part(room, "ColumnBase", Vector3.new(diameter + 1.0, 0.8, diameter + 1.0), cf * CFrame.new(0, 0.4, 0), capital or COLORS.goldDeep, MAT.metal, true)
    part(room, "ColumnCapital", Vector3.new(diameter + 1.2, 0.9, diameter + 1.2), cf * CFrame.new(0, height - 0.9, 0), capital or COLORS.goldDeep, MAT.metal, false)
    cylinder(room, "ColumnNeck", diameter + 0.4, 0.5, cf * CFrame.new(0, height - 1.55, 0), capital or COLORS.goldDeep, MAT.metal, false)
    footprint(self, cf, diameter + 1.2, diameter + 1.2)
end

function kit.pedestal(self, cf, size, color, itemColor, itemKind)
    local room = self.decor
    size = size or 2.4
    part(room, "Pedestal", Vector3.new(size, 3.4, size), cf * CFrame.new(0, 1.7, 0), color or COLORS.marble, MAT.marble, true)
    part(room, "PedestalCap", Vector3.new(size + 0.4, 0.3, size + 0.4), cf * CFrame.new(0, 3.55, 0), COLORS.goldDeep, MAT.metal, false)
    part(room, "PedestalFoot", Vector3.new(size + 0.6, 0.3, size + 0.6), cf * CFrame.new(0, 0.15, 0), COLORS.goldDeep, MAT.metal, false)
    if itemKind == "gem" then
        local gem = part(room, "ShowGem", Vector3.new(size * 0.5, size * 0.7, size * 0.5), cf * CFrame.new(0, 4.6, 0) * CFrame.Angles(0, math.pi / 4, 0), itemColor or COLORS.cyan, MAT.glass, false)
        gem.Reflectance = 0.3
        light(gem, itemColor or COLORS.cyan, 0.6, 10, false)
    elseif itemKind == "crown" then
        cylinder(room, "ShowCrown", size * 0.7, 0.5, cf * CFrame.new(0, 4.0, 0), COLORS.gold, MAT.metal, false)
        for index = 1, 5 do
            local angle = index * math.pi * 2 / 5
            part(room, "ShowCrownPoint", Vector3.new(0.3, 0.9, 0.3), cf * CFrame.new(math.cos(angle) * size * 0.3, 4.6, math.sin(angle) * size * 0.3), COLORS.gold, MAT.metal, false)
        end
    else
        ball(room, "ShowOrb", Vector3.new(size * 0.6, size * 0.6, size * 0.6), cf * CFrame.new(0, 4.4, 0), itemColor or COLORS.gold, MAT.metal, false)
    end
    local case = part(room, "GlassCase", Vector3.new(size + 0.2, 2.6, size + 0.2), cf * CFrame.new(0, 5.0, 0), COLORS.glass, MAT.glass, false)
    case.Transparency = 0.6
    case.CastShadow = false
    footprint(self, cf, size + 0.8, size + 0.8)
end

function kit.ropeLine(self, a, b)
    local room = self.decor
    for _, point in ipairs({a, b}) do
        cylinder(room, "RopePostBase", 1.1, 0.2, CFrame.new(point.X, 0.1, point.Z), COLORS.goldDeep, MAT.metal, false)
        rod(room, "RopePost", 0.22, 3.0, CFrame.new(point.X, 1.6, point.Z) * CFrame.Angles(0, 0, math.pi / 2), COLORS.goldDeep, MAT.metal, false)
        ball(room, "RopeKnob", Vector3.new(0.5, 0.5, 0.5), CFrame.new(point.X, 3.2, point.Z), COLORS.gold, MAT.metal, false)
    end
    local mid = (a + b) / 2
    local length = (b - a).Magnitude
    local look = CFrame.lookAt(Vector3.new(mid.X, 2.75, mid.Z), Vector3.new(b.X, 2.75, b.Z))
    local rope = rod(room, "Rope", 0.28, length - 0.4, look * CFrame.Angles(0, math.pi / 2, 0), COLORS.burgundy, MAT.fabric, false)
    rope.CastShadow = false
end

function kit.chandelier(self, cf, y, color)
    local room = self.decor
    rod(room, "ChandelierChain", 0.15, WALL_H - y - 0.5, cf * CFrame.new(0, y + (WALL_H - y) / 2, 0) * CFrame.Angles(0, 0, math.pi / 2), COLORS.brass, MAT.metal, false)
    local ring = cylinder(room, "ChandelierRing", 5.0, 0.4, cf * CFrame.new(0, y, 0), color or COLORS.goldDeep, MAT.metal, false)
    ring.CastShadow = false
    for index = 1, 8 do
        local angle = index * math.pi / 4
        local candle = ball(room, "ChandelierLight", Vector3.new(0.55, 0.55, 0.55), cf * CFrame.new(math.cos(angle) * 2.2, y + 0.6, math.sin(angle) * 2.2), Color3.fromRGB(255, 240, 200), MAT.neon, false)
        if index == 1 then light(candle, Color3.fromRGB(255, 226, 170), 1.2, 38, false) end
    end
    ball(room, "ChandelierCore", Vector3.new(1.6, 1.6, 1.6), cf * CFrame.new(0, y - 0.6, 0), COLORS.glass, MAT.glass, false).Transparency = 0.3
end

function kit.telescope(self, cf)
    local room = self.decor
    for index = 1, 3 do
        local angle = index * math.pi * 2 / 3
        local foot = Vector3.new(math.cos(angle) * 2.2, 0, math.sin(angle) * 2.2)
        local top = Vector3.new(0, 5.0, 0)
        local mid = (foot + top) / 2
        local look = CFrame.lookAt(mid, top)
        rod(room, "TripodLeg", 0.35, (top - foot).Magnitude, cf * look * CFrame.Angles(0, math.pi / 2, 0), COLORS.iron, MAT.metal, true)
    end
    ball(room, "TelescopeMount", Vector3.new(1.4, 1.4, 1.4), cf * CFrame.new(0, 5.2, 0), COLORS.steelDark, MAT.metal, false)
    local tube = cf * CFrame.new(0, 6.6, -1.2) * CFrame.Angles(math.rad(-40), 0, 0)
    part(room, "TelescopeTube", Vector3.new(1.6, 1.6, 7.5), tube, COLORS.cream, MAT.metal, false)
    part(room, "TelescopeBand", Vector3.new(1.8, 1.8, 0.6), tube * CFrame.new(0, 0, -2.6), COLORS.brass, MAT.metal, false)
    part(room, "TelescopeBand", Vector3.new(1.8, 1.8, 0.6), tube * CFrame.new(0, 0, 2.4), COLORS.brass, MAT.metal, false)
    local lens = part(room, "TelescopeLens", Vector3.new(1.3, 1.3, 0.2), tube * CFrame.new(0, 0, -3.8), COLORS.cyan, MAT.glass, false)
    lens.Reflectance = 0.4
    part(room, "Eyepiece", Vector3.new(0.5, 0.5, 1.2), tube * CFrame.new(0, 0.6, 3.6), COLORS.ink, MAT.metal, false)
    footprint(self, cf, 5.0, 5.0)
end

function kit.consoleDesk(self, cf, length)
    local room = self.decor
    length = length or 10
    part(room, "DeskBody", Vector3.new(length, 2.6, 2.6), cf * CFrame.new(0, 1.3, 0), COLORS.charcoal, MAT.metal, true)
    part(room, "DeskTop", Vector3.new(length, 0.3, 2.8), cf * CFrame.new(0, 2.75, 0), COLORS.slate, MAT.metal, true)
    local screens = math.max(1, math.floor(length / 3.2))
    for index = 1, screens do
        local x = -length / 2 + length * (index - 0.5) / screens
        part(room, "MonitorFrame", Vector3.new(2.8, 2.0, 0.2), cf * CFrame.new(x, 4.1, 0.8) * CFrame.Angles(math.rad(-10), 0, 0), COLORS.ink, MAT.plastic, false)
        local screen = part(room, "MonitorScreen", Vector3.new(2.5, 1.7, 0.08), cf * CFrame.new(x, 4.1, 0.68) * CFrame.Angles(math.rad(-10), 0, 0), index % 2 == 0 and COLORS.cyan or COLORS.purple, MAT.neon, false)
        screen.Transparency = 0.2
        if index == 1 then light(screen, COLORS.cyan, 0.6, 16, false) end
        for key = 1, 3 do
            part(room, "DeskKey", Vector3.new(0.5, 0.15, 0.4), cf * CFrame.new(x - 0.7 + key * 0.5, 2.98, -0.5), key == 2 and COLORS.red or COLORS.cyan, MAT.neon, false)
        end
    end
    footprint(self, cf, length, 2.8)
end

function kit.planet(self, cf, y, diameter, color, ringColor)
    local room = self.decor
    rod(room, "PlanetWire", 0.08, WALL_H - y, cf * CFrame.new(0, y + (WALL_H - y) / 2, 0) * CFrame.Angles(0, 0, math.pi / 2), COLORS.metal, MAT.metal, false)
    local body = ball(room, "Planet", Vector3.new(diameter, diameter, diameter), cf * CFrame.new(0, y, 0), color, MAT.plastic, false)
    body.CastShadow = false
    ball(room, "PlanetBand", Vector3.new(diameter * 1.02, diameter * 0.3, diameter * 1.02), cf * CFrame.new(0, y + diameter * 0.15, 0), shade(color, 0.2), MAT.plastic, false)
    if ringColor then
        local ring = cylinder(room, "PlanetRing", diameter * 2.1, 0.12, cf * CFrame.new(0, y, 0) * CFrame.Angles(math.rad(18), 0, math.rad(8)), ringColor, MAT.neon, false)
        ring.Transparency = 0.25
        ring.CastShadow = false
        local inner = cylinder(room, "PlanetRingInner", diameter * 1.4, 0.16, cf * CFrame.new(0, y, 0) * CFrame.Angles(math.rad(18), 0, math.rad(8)), shade(color, 0.3), MAT.plastic, false)
        inner.CastShadow = false
    end
end

function kit.globe(self, cf)
    local room = self.decor
    cylinder(room, "GlobeFoot", 1.8, 0.3, cf * CFrame.new(0, 0.15, 0), COLORS.woodDark, MAT.wood, true)
    rod(room, "GlobePost", 0.25, 2.4, cf * CFrame.new(0, 1.5, 0) * CFrame.Angles(0, 0, math.pi / 2), COLORS.brass, MAT.metal, false)
    ball(room, "Globe", Vector3.new(2.6, 2.6, 2.6), cf * CFrame.new(0, 3.6, 0), COLORS.blue, MAT.plastic, false)
    ball(room, "GlobeLand", Vector3.new(1.4, 1.0, 1.2), cf * CFrame.new(0.7, 3.9, -0.8), COLORS.leaf, MAT.plastic, false)
    ball(room, "GlobeLand", Vector3.new(1.1, 0.9, 1.3), cf * CFrame.new(-0.8, 3.3, 0.6), COLORS.leaf, MAT.plastic, false)
    local arc = cylinder(room, "GlobeArc", 3.2, 0.2, cf * CFrame.new(0, 3.6, 0) * CFrame.Angles(0, 0, math.rad(23)), COLORS.brass, MAT.metal, false)
    arc.CastShadow = false
    footprint(self, cf, 2.8, 2.8)
end

function kit.safeDoor(self, cf, diameter)
    local room = self.decor
    diameter = diameter or 11
    cylinder(room, "SafeDoor", diameter, 1.2, cf * CFrame.new(0, diameter / 2 + 0.5, 0) * CFrame.Angles(math.pi / 2, 0, 0), COLORS.metal, MAT.metal, false)
    cylinder(room, "SafeRim", diameter + 1.4, 0.8, cf * CFrame.new(0, diameter / 2 + 0.5, 0.4) * CFrame.Angles(math.pi / 2, 0, 0), COLORS.steelDark, MAT.metal, false)
    cylinder(room, "SafeHub", diameter * 0.2, 0.9, cf * CFrame.new(0, diameter / 2 + 0.5, -0.7) * CFrame.Angles(math.pi / 2, 0, 0), COLORS.goldDeep, MAT.metal, false)
    for index = 1, 3 do
        local spoke = part(room, "SafeSpoke", Vector3.new(0.5, diameter * 0.55, 0.5), cf * CFrame.new(0, diameter / 2 + 0.5, -0.9) * CFrame.Angles(0, 0, index * math.pi / 3), COLORS.goldDeep, MAT.metal, false)
        spoke.CastShadow = false
    end
    for index = 1, 12 do
        local angle = index * math.pi / 6
        cylinder(room, "SafeBolt", 0.7, 0.3, cf * CFrame.new(math.cos(angle) * (diameter / 2 - 0.9), diameter / 2 + 0.5 + math.sin(angle) * (diameter / 2 - 0.9), -0.7) * CFrame.Angles(math.pi / 2, 0, 0), COLORS.steelDark, MAT.metal, false)
    end
end

function kit.goldStack(self, cf, layers)
    local room = self.decor
    layers = layers or 3
    for layer = 1, layers do
        local count = layers - layer + 1
        for index = 1, count do
            local x = (index - (count + 1) / 2) * 1.5
            local bar = part(room, "GoldBar", Vector3.new(1.3, 0.6, 2.6), cf * CFrame.new(x, 0.3 + (layer - 1) * 0.62, 0) * CFrame.Angles(0, 0, 0), COLORS.gold, MAT.metal, layer == 1)
            bar.Reflectance = 0.25
        end
    end
    footprint(self, cf, layers * 1.5 + 0.5, 3.0)
end

function kit.coinPile(self, cf, radius)
    local room = self.decor
    radius = radius or 2.4
    cylinder(room, "CoinPile", radius * 2, 0.5, cf * CFrame.new(0, 0.25, 0), COLORS.gold, MAT.metal, false)
    cylinder(room, "CoinPile", radius * 1.4, 0.5, cf * CFrame.new(0, 0.75, 0), COLORS.gold, MAT.metal, false)
    cylinder(room, "CoinPile", radius * 0.8, 0.5, cf * CFrame.new(0, 1.25, 0), COLORS.goldDeep, MAT.metal, false)
    for index = 1, 5 do
        local angle = index * 1.3
        cylinder(room, "Coin", 0.9, 0.12, cf * CFrame.new(math.cos(angle) * radius * 1.1, 0.06, math.sin(angle) * radius * 1.1), COLORS.gold, MAT.metal, false)
    end
    footprint(self, cf, radius * 2.4, radius * 2.4)
end

function kit.laser(self, a, b, color)
    local room = self.decor
    local mid = (a + b) / 2
    local look = CFrame.lookAt(mid, b)
    local beam = rod(room, "Laser", 0.12, (b - a).Magnitude, look * CFrame.Angles(0, math.pi / 2, 0), color or COLORS.red, MAT.neon, false)
    beam.Transparency = 0.2
    beam.CastShadow = false
    return beam
end

function kit.sconce(self, cf, color)
    local room = self.decor
    part(room, "SconceBack", Vector3.new(1.2, 2.2, 0.3), cf, COLORS.iron, MAT.metal, false)
    local glow = part(room, "SconceGlow", Vector3.new(0.7, 1.4, 0.5), cf * CFrame.new(0, 0.1, -0.35), color or COLORS.amber, MAT.neon, false)
    light(glow, color or Color3.fromRGB(255, 190, 110), 0.9, 20, false)
    glow.CastShadow = false
end

-- ---------------------------------------------------------------------------
-- Rooms. Each builder dresses one sector: floor, finish, furniture (with
-- footprints) and wall art. Doors and shared walls are built by buildHouse.
-- ---------------------------------------------------------------------------
local function onWall(id, side, along, y, depth)
    local b = BOUNDS[id] or HALL
    local inner = WALL_T / 2 + (depth or 0)
    if side == "N" then return CFrame.new(along, y, b[3] + inner) * CFrame.Angles(0, FACE.N, 0)
    elseif side == "S" then return CFrame.new(along, y, b[4] - inner) * CFrame.Angles(0, FACE.S, 0)
    elseif side == "W" then return CFrame.new(b[1] + inner, y, along) * CFrame.Angles(0, FACE.W, 0) end
    return CFrame.new(b[2] - inner, y, along) * CFrame.Angles(0, FACE.E, 0)
end

local function slabFloor(self, id, color, mat)
    local b = BOUNDS[id] or HALL
    local w, d = b[2] - b[1], b[4] - b[3]
    return part(self.decor, "Floor_" .. id, Vector3.new(w, 1, d), CFrame.new((b[1] + b[2]) / 2, -0.5, (b[3] + b[4]) / 2), color, mat, true)
end

local function checkerFloor(self, id, tile, colorA, colorB, mat)
    local b = BOUNDS[id] or HALL
    slabFloor(self, id, colorB, mat)
    local x1, x2, z1, z2 = b[1] + WALL_T / 2, b[2] - WALL_T / 2, b[3] + WALL_T / 2, b[4] - WALL_T / 2
    local columns, rows = math.ceil((x2 - x1) / tile), math.ceil((z2 - z1) / tile)
    local tw, td = (x2 - x1) / columns, (z2 - z1) / rows
    for column = 1, columns do
        for row = 1, rows do
            if (column + row) % 2 == 0 then
                part(self.decor, "Tile_" .. id, Vector3.new(tw - 0.12, 0.06, td - 0.12), CFrame.new(x1 + (column - 0.5) * tw, 0.03, z1 + (row - 0.5) * td), colorA, mat, false)
            end
        end
    end
end

local rooms = {}

function rooms.GOU(self, sector)
    local id = "GOU"
    checkerFloor(self, id, 6.5, Color3.fromRGB(244, 236, 220), Color3.fromRGB(206, 180, 150), MAT.tiles)
    finishRoom(self, id, {wall = COLORS.wall, wainscot = Color3.fromRGB(226, 214, 190), wainscotMaterial = MAT.tiles, trim = COLORS.woodDark, light = Color3.fromRGB(255, 236, 200)})
    -- Kitchen run along the west wall: stove, counter with sink, fridge.
    kit.stove(self, onWall(id, "W", 12.3, 0, 1.3))
    kit.counterRun(self, onWall(id, "W", 23, 0, 1.3), 16, COLORS.sage, COLORS.marble)
    kit.sink(self, onWall(id, "W", 23, 0, 1.3))
    kit.upperCabinets(self, onWall(id, "W", 23, 0, 0.8), 16, COLORS.sage)
    kit.fridge(self, onWall(id, "W", 34.5, 0, 1.4), COLORS.metal)
    -- Breakfast table by the south windows, clear of the spawn.
    kit.diningTable(self, at(-40, 40, 0), 6, 4, COLORS.oak)
    kit.plant(self, at(-76.5, 46.5, 0), 1.1, COLORS.terracotta)
    kit.plant(self, at(-30.5, 4.5, 0), 0.9, COLORS.clay)
    -- Wall art: a clock and a framed print.
    local clockCf = onWall(id, "N", -70, 8.5, 0.2)
    cylinder(self.decor, "Clock", 3.0, 0.3, clockCf * CFrame.Angles(math.pi / 2, 0, 0), COLORS.cream, MAT.plastic, false)
    cylinder(self.decor, "ClockRim", 3.3, 0.2, clockCf * CFrame.new(0, 0, 0.1) * CFrame.Angles(math.pi / 2, 0, 0), COLORS.woodDark, MAT.wood, false)
    part(self.decor, "ClockHand", Vector3.new(0.14, 1.1, 0.1), clockCf * CFrame.new(0, 0.45, -0.2), COLORS.ink, MAT.plastic, false)
    part(self.decor, "ClockHand", Vector3.new(0.8, 0.14, 0.1), clockCf * CFrame.new(0.35, 0, -0.2), COLORS.ink, MAT.plastic, false)
    kit.picture(self, onWall(id, "N", -34, 8, 0.25), 4.5, 3.2, COLORS.woodDark, COLORS.terracotta, COLORS.amber)
    kit.picture(self, onWall(id, "E", 10, 8, 0.25), 4.0, 3.0, COLORS.woodDark, COLORS.sage, COLORS.red)
    return 30
end

function rooms.JOU(self, sector)
    local id = "JOU"
    slabFloor(self, id, Color3.fromRGB(221, 186, 130), MAT.planks)
    finishRoom(self, id, {wall = COLORS.wall, wainscot = Color3.fromRGB(150, 196, 235), trim = COLORS.cream, trimMaterial = MAT.plastic, light = Color3.fromRGB(255, 240, 220)})
    kit.rug(self, at(0, 25, 0), 22, 22, Color3.fromRGB(88, 130, 208), Color3.fromRGB(240, 200, 80), true)
    kit.tv(self, onWall(id, "N", -14, 0, 1.0), 7)
    kit.bookshelf(self, onWall(id, "N", 15, 0, 0.9), 7, 7, COLORS.cream, {COLORS.red, COLORS.blue, COLORS.amber, COLORS.leaf, COLORS.purple})
    kit.beanbag(self, at(-16, 9, 0), COLORS.red)
    kit.beanbag(self, at(-10, 10.5, 0), COLORS.amber)
    kit.toyChest(self, onWall(id, "W", 10, 0, 1.3), COLORS.blue)
    kit.hoop(self, onWall(id, "E", 40, 0, 0.3))
    kit.plant(self, at(23, 47, 0), 0.9, COLORS.cream)
    kit.picture(self, onWall(id, "W", 42, 8, 0.25), 3.6, 3.0, COLORS.cream, COLORS.sky, COLORS.yellow)
    kit.picture(self, onWall(id, "W", 46.5, 8, 0.25), 3.0, 2.6, COLORS.cream, COLORS.pink, COLORS.leaf)
    kit.picture(self, onWall(id, "E", 8, 8, 0.25), 4.0, 3.0, COLORS.cream, COLORS.amber, COLORS.blue)
    return 30
end

function rooms.ATE(self, sector)
    local id = "ATE"
    slabFloor(self, id, Color3.fromRGB(118, 122, 130), MAT.concrete)
    finishRoom(self, id, {wall = COLORS.concrete, wainscot = Color3.fromRGB(96, 102, 112), wainscotMaterial = MAT.metal, trim = COLORS.steelDark, trimMaterial = MAT.metal, crown = COLORS.steelDark, light = Color3.fromRGB(255, 244, 220), lamp = COLORS.steelDark})
    -- Hazard stripe around the workbench and a rubber mat.
    part(self.decor, "HazardStripe", Vector3.new(0.6, 0.05, 20), CFrame.new(72.4, 0.03, 20), COLORS.yellow, MAT.plastic, false)
    part(self.decor, "FloorMat", Vector3.new(10, 0.08, 6), CFrame.new(60, 0.04, 30), COLORS.charcoal, MAT.fabric, false)
    kit.workbench(self, onWall(id, "E", 18, 0, 1.6), 10)
    kit.pegboard(self, onWall(id, "E", 18, 0, 0.2), 10, 5)
    kit.toolChest(self, onWall(id, "E", 30, 0, 1.1), COLORS.red)
    kit.workbench(self, onWall(id, "N", 66, 0, 1.6), 10)
    kit.pegboard(self, onWall(id, "N", 66, 0, 0.2), 10, 4)
    kit.barrel(self, at(76.5, 46.5, 0), COLORS.steelDark)
    kit.barrel(self, at(73.2, 46.8, 0), COLORS.orange)
    kit.shelfUnit(self, onWall(id, "S", 52, 0, 1.1), 8, 7, COLORS.steelDark, {{shape = "can", color = COLORS.amber}, {shape = "box", color = COLORS.red}, {shape = "can", color = COLORS.cyan}, {shape = "box", color = COLORS.charcoal}})
    kit.ladder(self, onWall(id, "W", 42, 0, 1.0), 9)
    kit.gear(self, onWall(id, "N", 36, 8, 0.3), 4.5, COLORS.brass)
    kit.gear(self, onWall(id, "N", 40.5, 10.5, 0.3), 2.8, COLORS.iron)
    kit.gear(self, onWall(id, "S", 74, 9, 0.3), 3.8, COLORS.rust and COLORS.steelDark or COLORS.iron)
    kit.sconce(self, onWall(id, "W", 10, 8, 0.15), COLORS.amber)
    kit.sconce(self, onWall(id, "S", 42, 8, 0.15), COLORS.amber)
    return 30
end

function rooms.SAL(self, sector)
    local id = "SAL"
    slabFloor(self, id, Color3.fromRGB(150, 105, 62), MAT.planks)
    finishRoom(self, id, {wall = COLORS.wall, wainscot = Color3.fromRGB(176, 196, 170), trim = COLORS.woodDark, light = Color3.fromRGB(255, 226, 190)})
    kit.rug(self, at(-53, -39, 0), 16, 12, Color3.fromRGB(150, 56, 60), Color3.fromRGB(230, 205, 160), false)
    kit.fireplace(self, onWall(id, "N", -53, 0, 1.3), 8)
    kit.sofa(self, at(-53, -34, 0), 8, Color3.fromRGB(70, 96, 130), COLORS.amber)
    kit.coffeeTable(self, at(-53, -40, 0), 5, 2.6)
    kit.armchair(self, at(-74, -30, FACE.W), Color3.fromRGB(150, 56, 60))
    kit.bookshelf(self, onWall(id, "W", -14, 0, 0.9), 8, 8, COLORS.woodDark, {COLORS.burgundy, COLORS.navy, COLORS.leafDark, COLORS.amber, COLORS.cream})
    kit.floorLamp(self, at(-70, -47, 0), COLORS.cream, Color3.fromRGB(255, 220, 160))
    kit.plant(self, at(-30, -48, 0), 1.2, COLORS.clay)
    kit.plant(self, at(-30, -4, 0), 0.9, COLORS.cream)
    kit.picture(self, onWall(id, "N", -30, 8, 0.25), 5.0, 3.4, COLORS.goldDeep, COLORS.sage, COLORS.terracotta)
    kit.picture(self, onWall(id, "N", -62, 9, 0.25), 3.6, 4.4, COLORS.goldDeep, COLORS.navy, COLORS.amber)
    kit.picture(self, onWall(id, "E", -10, 8, 0.25), 4.4, 3.2, COLORS.woodDark, COLORS.cream, COLORS.leaf)
    return 30
end

function rooms.TRE(self, sector)
    local id = "TRE"
    checkerFloor(self, id, 6.5, Color3.fromRGB(238, 234, 226), Color3.fromRGB(52, 48, 60), MAT.marble)
    finishRoom(self, id, {wall = COLORS.burgundy, wainscot = Color3.fromRGB(120, 44, 58), wainscotMaterial = MAT.fabric, fullSkin = true, trim = COLORS.goldDeep, trimMaterial = MAT.metal, crown = COLORS.goldDeep, light = Color3.fromRGB(255, 232, 190), lamp = COLORS.goldDeep})
    kit.rug(self, at(0, -26, 0), 8, 46, Color3.fromRGB(150, 36, 46), COLORS.goldDeep, false)
    for _, sx in ipairs({-17, 17}) do
        for _, sz in ipairs({-12, -40}) do kit.column(self, at(sx, sz, 0), WALL_H, 2.4, COLORS.marble, COLORS.goldDeep) end
    end
    kit.pedestal(self, onWall(id, "W", -10, 0, 1.6), 2.4, COLORS.marble, COLORS.cyan, "gem")
    kit.pedestal(self, onWall(id, "W", -42, 0, 1.6), 2.4, COLORS.marble, COLORS.gold, "crown")
    kit.pedestal(self, onWall(id, "E", -10, 0, 1.6), 2.4, COLORS.marble, COLORS.pink, "gem")
    kit.pedestal(self, onWall(id, "E", -42, 0, 1.6), 2.4, COLORS.marble, COLORS.gold, "orb")
    kit.pedestal(self, onWall(id, "N", -14, 0, 1.6), 2.4, COLORS.marble, COLORS.purple, "gem")
    kit.pedestal(self, onWall(id, "N", 14, 0, 1.6), 2.4, COLORS.marble, COLORS.gold, "crown")
    for _, sx in ipairs({-5.5, 5.5}) do
        kit.ropeLine(self, Vector3.new(sx, 0, -46), Vector3.new(sx, 0, -34))
        kit.ropeLine(self, Vector3.new(sx, 0, -18), Vector3.new(sx, 0, -6))
    end
    kit.chandelier(self, CFrame.new(0, 0, -26), 10.5, COLORS.goldDeep)
    for _, side in ipairs({"W", "E"}) do
        kit.picture(self, onWall(id, side, -16, 8.5, 0.25), 4.6, 5.2, COLORS.goldDeep, COLORS.navy, COLORS.amber)
        kit.picture(self, onWall(id, side, -36, 8.5, 0.25), 4.6, 5.2, COLORS.goldDeep, COLORS.leafDark, COLORS.pink)
    end
    kit.picture(self, onWall(id, "N", -22, 8.5, 0.25), 3.6, 4.4, COLORS.goldDeep, COLORS.burgundy, COLORS.gold)
    kit.picture(self, onWall(id, "N", 22, 8.5, 0.25), 3.6, 4.4, COLORS.goldDeep, COLORS.plum, COLORS.gold)
    return 30
end

function rooms.COS(self, sector)
    local id = "COS"
    slabFloor(self, id, Color3.fromRGB(26, 30, 46), MAT.slate)
    finishRoom(self, id, {wall = COLORS.charcoal, wainscot = Color3.fromRGB(34, 40, 66), wainscotMaterial = MAT.slate, fullSkin = true, trim = COLORS.steelDark, trimMaterial = MAT.metal, crown = COLORS.steelDark, ceiling = COLORS.charcoal, light = Color3.fromRGB(170, 210, 255), lamp = COLORS.steelDark, lightBrightness = 0.6})
    -- Star map inlaid in the floor.
    cylinder(self.decor, "StarMap", 26, 0.06, CFrame.new(53, 0.03, -26), Color3.fromRGB(18, 22, 40), MAT.slate, false)
    local stars = {{46, -34}, {50, -20}, {58, -16}, {62, -28}, {56, -36}, {48, -27}, {60, -22}, {53, -30}}
    for index, star in ipairs(stars) do
        local dot = cylinder(self.decor, "StarDot", index % 3 == 0 and 0.7 or 0.45, 0.08, CFrame.new(star[1], 0.07, star[2]), COLORS.cyan, MAT.neon, false)
        dot.CastShadow = false
    end
    for _, link in ipairs({{1, 6}, {6, 2}, {2, 7}, {7, 4}, {4, 8}, {8, 5}, {5, 1}, {2, 3}}) do
        local a, b = stars[link[1]], stars[link[2]]
        local va, vb = Vector3.new(a[1], 0.06, a[2]), Vector3.new(b[1], 0.06, b[2])
        local line = part(self.decor, "StarLine", Vector3.new(0.12, 0.04, (vb - va).Magnitude), CFrame.lookAt((va + vb) / 2, vb), Color3.fromRGB(120, 200, 255), MAT.neon, false)
        line.Transparency = 0.35
        line.CastShadow = false
    end
    kit.telescope(self, at(71, -44, math.rad(30)))
    kit.consoleDesk(self, onWall(id, "E", -20, 0, 1.3), 10)
    kit.globe(self, at(31, -47, 0))
    kit.bookshelf(self, onWall(id, "N", 44, 0, 0.9), 8, 7, COLORS.steelDark, {COLORS.navy, COLORS.cyan, COLORS.purple, COLORS.slate})
    kit.planet(self, CFrame.new(40, 0, -20), 10, 3.0, COLORS.orange, COLORS.cyan)
    kit.planet(self, CFrame.new(56, 0, -36), 11, 2.2, COLORS.blue, nil)
    kit.planet(self, CFrame.new(64, 0, -10), 9.5, 1.8, COLORS.purple, COLORS.gold)
    kit.sconce(self, onWall(id, "W", -10, 7.5, 0.15), COLORS.cyan)
    kit.sconce(self, onWall(id, "W", -42, 7.5, 0.15), COLORS.purple)
    kit.sconce(self, onWall(id, "S", 36, 7.5, 0.15), COLORS.cyan)
    kit.sconce(self, onWall(id, "S", 70, 7.5, 0.15), COLORS.purple)
    kit.picture(self, onWall(id, "S", 62, 8.5, 0.25), 5.0, 3.4, COLORS.steelDark, COLORS.navy, COLORS.cyan)
    return 30
end

function rooms.VAU(self, sector)
    local id = "VAU"
    slabFloor(self, id, Color3.fromRGB(64, 66, 76), MAT.diamond)
    finishRoom(self, id, {wall = COLORS.iron, wainscot = COLORS.steelDark, wainscotMaterial = MAT.metal, fullSkin = true, trim = COLORS.goldDeep, trimMaterial = MAT.metal, crown = COLORS.steelDark, ceiling = COLORS.charcoal, skylight = 16, light = Color3.fromRGB(255, 214, 140), lamp = COLORS.steelDark, lightBrightness = 0.9})
    part(self.decor, "VaultRim", Vector3.new(50, 0.06, 0.8), CFrame.new(0, 0.03, -100), COLORS.goldDeep, MAT.metal, false)
    part(self.decor, "VaultRim", Vector3.new(50, 0.06, 0.8), CFrame.new(0, 0.03, -56), COLORS.goldDeep, MAT.metal, false)
    part(self.decor, "VaultRim", Vector3.new(0.8, 0.06, 44), CFrame.new(-25, 0.03, -78), COLORS.goldDeep, MAT.metal, false)
    part(self.decor, "VaultRim", Vector3.new(0.8, 0.06, 44), CFrame.new(25, 0.03, -78), COLORS.goldDeep, MAT.metal, false)
    kit.safeDoor(self, onWall(id, "N", 0, 0, 0.9), 11)
    for _, corner in ipairs({{-22, -98}, {22, -98}, {-22, -58}, {22, -58}}) do
        kit.goldStack(self, at(corner[1], corner[2], 0), 4)
    end
    kit.coinPile(self, at(-14, -96, 0), 2.4)
    kit.coinPile(self, at(14, -96, 0), 2.4)
    kit.column(self, at(-19, -78, 0), WALL_H, 2.2, COLORS.steelDark, COLORS.goldDeep)
    kit.column(self, at(19, -78, 0), WALL_H, 2.2, COLORS.steelDark, COLORS.goldDeep)
    kit.laser(self, Vector3.new(-27, 6.5, -60), Vector3.new(27, 8, -96), COLORS.red)
    kit.laser(self, Vector3.new(27, 7, -60), Vector3.new(-27, 9.5, -96), COLORS.red)
    kit.laser(self, Vector3.new(-27, 10.5, -78), Vector3.new(27, 10.5, -78), COLORS.red)
    for _, y in ipairs({4.5, 9.5}) do
        part(self.decor, "VaultBand", Vector3.new(0.5, 0.6, 50), CFrame.new(-27.2 + 0.8, y, -78), COLORS.steelDark, MAT.metal, false)
        part(self.decor, "VaultBand", Vector3.new(0.5, 0.6, 50), CFrame.new(27.2 - 0.8, y, -78), COLORS.steelDark, MAT.metal, false)
        part(self.decor, "VaultBand", Vector3.new(54, 0.6, 0.5), CFrame.new(0, y, -103.2 + 0.8), COLORS.steelDark, MAT.metal, false)
    end
    kit.sconce(self, onWall(id, "W", -66, 7.5, 0.15), COLORS.red)
    kit.sconce(self, onWall(id, "E", -66, 7.5, 0.15), COLORS.red)
    kit.sconce(self, onWall(id, "W", -90, 7.5, 0.15), COLORS.amber)
    kit.sconce(self, onWall(id, "E", -90, 7.5, 0.15), COLORS.amber)
    return 20
end

-- Assembles floors, shared walls, doorways, furniture and spawn points.
local function buildHouse(self)
    local room = self.decor
    local sectors = {}
    for _, sector in ipairs(self.catalog.Sectors) do sectors[sector.id] = sector end
    local plaster = COLORS.wall
    -- Outer shell with windows on the daylight sides.
    wall(self, "WallWest", "z", -80, -52, 50, plaster, MAT.plaster, nil, {{38, 46}, {-46, -38}, {-34, -26}})
    wall(self, "WallEast", "z", 80, -52, 50, plaster, MAT.plaster, nil, {{36, 44}, {-46, -38}})
    wall(self, "WallSouth", "x", 50, -80, 80, plaster, MAT.plaster, {{-9, 9}}, {{-72, -64}, {-44, -36}, {-20, -12}, {12, 20}, {30, 38}, {62, 70}})
    wall(self, "WallNorthWest", "x", -52, -80, -28, plaster, MAT.plaster, nil, {{-76, -68}, {-44, -36}})
    wall(self, "WallNorthEast", "x", -52, 28, 80, plaster, MAT.plaster)
    -- Interior walls with doorways between neighbouring rooms.
    wall(self, "WallColumnA", "z", -26, -52, 50, plaster, MAT.plaster, {{21, 31}, {-31, -21}})
    wall(self, "WallColumnB", "z", 26, -52, 50, plaster, MAT.plaster, {{21, 31}, {-31, -21}})
    wall(self, "WallRow", "x", 0, -80, 80, plaster, MAT.plaster, {{-57, -47}, {-5, 5}, {47, 57}})
    -- Vault box behind the museum: steel walls, one armoured door.
    wall(self, "VaultWest", "z", -28, -104, -52, COLORS.iron, MAT.metal)
    wall(self, "VaultEast", "z", 28, -104, -52, COLORS.iron, MAT.metal)
    wall(self, "VaultNorth", "x", -104, -28, 28, COLORS.iron, MAT.metal)
    wall(self, "VaultDoorWall", "x", -52, -28, 28, COLORS.iron, MAT.metal, {{-5, 5}})
    -- Rooms: floor, finish, furniture, then loot spread on the free floor.
    local seed = 4101
    for index, sector in ipairs(self.catalog.Sectors) do
        local builder = rooms[sector.id]
        local target = 30
        if builder then target = builder(self, sector) or 30 end
        local base = part(room, "Sector_" .. sector.id, Vector3.new(4, 0.02, 4), CFrame.new(sector.x, 0.005, sector.z), tint(rgb(sector.color), 0.8))
        base:SetAttribute("SectorId", sector.id)
        base.Transparency = 1
        base.CastShadow = false
        local bounds = BOUNDS[sector.id]
        if bounds then scatterSpawns(self, sector, bounds, target, sector.vault and 7.5 or 6.2, seed + index * 97) end
    end
    -- Doorways: frame, keystone in the colour of the room behind, level gate.
    local function doorFor(a, b)
        for _, door in ipairs(DOORS) do if door.a == a and door.b == b then return door end end
        return nil
    end
    local gates = {
        {doorFor("GOU", "JOU"), sectors.JOU}, {doorFor("JOU", "ATE"), sectors.ATE}, {doorFor("GOU", "SAL"), sectors.SAL},
        {doorFor("JOU", "TRE"), sectors.TRE}, {doorFor("SAL", "TRE"), sectors.TRE}, {doorFor("ATE", "COS"), sectors.COS},
        {doorFor("TRE", "COS"), sectors.COS}, {doorFor("TRE", "VAU"), sectors.VAU},
    }
    for _, entry in ipairs(gates) do
        local door, sector = entry[1], entry[2]
        if door and sector then
            local vault = sector.vault == true
            doorway(self, door, sector, rgb(sector.color), vault and COLORS.steelDark or COLORS.woodDark, vault and MAT.metal or MAT.wood)
        end
    end
    doorway(self, doorFor("JOU", "HALL"), nil, COLORS.goldDeep, COLORS.marbleDark, MAT.marble)
    -- Guidance on the floor: the way to the hall of champions and Mado.
    floorText(room, "Title", "ASPI FOLIE", Vector3.new(0, 0.05, 36), 18, 3, COLORS.gold, COLORS.woodDark)
    floorText(room, "ExitSign", "↓  HALL DES CHAMPIONS · MADO  ↓", Vector3.new(0, 0.06, 43), 22, 2.2, COLORS.cream, COLORS.woodDark)
    -- Spawn in the kitchen, facing the room; the marker stays invisible.
    local spawn = Instance.new("SpawnLocation")
    spawn.Name = "AspiSpawn"
    spawn.Size = Vector3.new(7, 0.15, 7)
    spawn.CFrame = CFrame.new(-52, 0.12, 46)
    spawn.Color = COLORS.mint
    spawn.Material = MAT.plastic
    spawn.Anchored = true
    spawn.CanCollide = false
    spawn.CanTouch = false
    spawn.CanQuery = false
    spawn.Neutral = true
    spawn.Duration = 0
    spawn.Transparency = 1
    spawn.Parent = room
    for _, child in ipairs(spawn:GetChildren()) do if child:IsA("Decal") then child:Destroy() end end
    -- Invisible perimeter keeps everyone inside the house and the hall.
    for _, descriptor in ipairs({
        {Vector3.new(4, 40, 220), Vector3.new(-82, 18, -20)},
        {Vector3.new(4, 40, 220), Vector3.new(82, 18, -20)},
        {Vector3.new(170, 40, 4), Vector3.new(0, 18, -106)},
        {Vector3.new(170, 40, 4), Vector3.new(0, 18, 99)},
    }) do
        local guard = part(room, "PerimeterGuard", descriptor[1], CFrame.new(descriptor[2]), COLORS.navy, nil, true)
        guard.Transparency = 1
        guard.CastShadow = false
    end
end

-- ---------------------------------------------------------------------------
-- Hall of champions: stone hall south of the house with the three boards, the
-- champion statue (imported DEC_STATUE or a native gold bust), the trophy and
-- Mado's workshop counter.
-- ---------------------------------------------------------------------------
local HALL_H = 15
local function hallWalls(self)
    local room = self.decor
    local bands = {{0, 5, Color3.fromRGB(226, 122, 58)}, {5, 10, Color3.fromRGB(240, 164, 72)}, {10, HALL_H, Color3.fromRGB(122, 72, 156)}}
    local function bandRun(name, axis, fixed, from, to, openings)
        for _, band in ipairs(bands) do
            local height = band[2] - band[1]
            stretches(from, to, openings, function(a, b)
                part(room, name, alongSize(axis, b - a, height, WALL_T), alongCFrame(axis, fixed, (a + b) / 2, band[1] + height / 2), band[3], MAT.brick, true)
            end)
        end
        for _, y in ipairs({5, 10}) do
            stretches(from, to, openings, function(a, b)
                local trim = part(room, name .. "Trim", alongSize(axis, b - a, 0.3, WALL_T + 0.3), alongCFrame(axis, fixed, (a + b) / 2, y), COLORS.gold, MAT.neon, false)
                trim.CastShadow = false
            end)
        end
    end
    bandRun("HallWest", "z", HALL[1], HALL[3], HALL[4])
    bandRun("HallEast", "z", HALL[2], HALL[3], HALL[4])
    bandRun("HallBack", "x", HALL[4], HALL[1], HALL[2])
    -- Inner skin of the shared front wall so the hall reads as one stone room.
    local skinZ = HALL[3] + WALL_T / 2 + 0.15
    for _, band in ipairs(bands) do
        local height = band[2] - band[1]
        stretches(HALL[1] + WALL_T / 2, HALL[2] - WALL_T / 2, {{-9.5, 9.5}}, function(a, b)
            part(room, "HallFrontSkin", Vector3.new(b - a, height, 0.3), CFrame.new((a + b) / 2, band[1] + height / 2, skinZ), band[3], MAT.brick, false)
        end)
    end
    part(room, "HallFrontSkin", Vector3.new(19, HALL_H - DOOR_H, 0.3), CFrame.new(0, DOOR_H + (HALL_H - DOOR_H) / 2, skinZ), bands[3][3], MAT.brick, false)
    -- Ceiling: plum slabs and a wide glazed skylight.
    local cx, cz = (HALL[1] + HALL[2]) / 2, (HALL[3] + HALL[4]) / 2
    local w, d, sky = HALL[2] - HALL[1], HALL[4] - HALL[3], 26
    local ceiling = Color3.fromRGB(70, 42, 92)
    part(room, "Ceiling_HALL", Vector3.new(w, 1, (d - sky) / 2), CFrame.new(cx, HALL_H + 0.5, HALL[3] + (d - sky) / 4), ceiling, MAT.plastic, true)
    part(room, "Ceiling_HALL", Vector3.new(w, 1, (d - sky) / 2), CFrame.new(cx, HALL_H + 0.5, HALL[4] - (d - sky) / 4), ceiling, MAT.plastic, true)
    part(room, "Ceiling_HALL", Vector3.new((w - sky) / 2, 1, sky), CFrame.new(HALL[1] + (w - sky) / 4, HALL_H + 0.5, cz), ceiling, MAT.plastic, true)
    part(room, "Ceiling_HALL", Vector3.new((w - sky) / 2, 1, sky), CFrame.new(HALL[2] - (w - sky) / 4, HALL_H + 0.5, cz), ceiling, MAT.plastic, true)
    local pane = part(room, "Skylight_HALL", Vector3.new(sky, 0.4, sky), CFrame.new(cx, HALL_H + 0.5, cz), COLORS.glass, MAT.glass, true)
    pane.Transparency = 0.55
    pane.CastShadow = false
    for _, sign in ipairs({-1, 1}) do
        part(room, "SkylightFrame_HALL", Vector3.new(sky + 0.8, 0.6, 0.6), CFrame.new(cx, HALL_H + 0.4, cz + sign * sky / 2), COLORS.goldDeep, MAT.metal, false)
        part(room, "SkylightFrame_HALL", Vector3.new(0.6, 0.6, sky + 0.8), CFrame.new(cx + sign * sky / 2, HALL_H + 0.4, cz), COLORS.goldDeep, MAT.metal, false)
    end
end

-- Physical leaderboard: dark frame, titled header, eight rows with rank medal,
-- avatar headshot, name and score. UpdateBoards fills the rows.
local function boardPanel(self, name, title, cf, color)
    local room = self.decor
    local frame = part(room, name .. "Frame", Vector3.new(16, 12.5, 0.8), cf, COLORS.ink, MAT.metal, true)
    part(room, name .. "Trim", Vector3.new(16.4, 12.9, 0.5), cf * CFrame.new(0, 0, 0.2), COLORS.goldDeep, MAT.metal, false)
    local face = part(room, name .. "Face", Vector3.new(15.2, 11.7, 0.3), cf * CFrame.new(0, 0, -0.45), Color3.fromRGB(22, 20, 34), MAT.plastic, false)
    local topLight = part(room, name .. "Lamp", Vector3.new(15, 0.25, 0.8), cf * CFrame.new(0, 6.6, -0.4), color, MAT.neon, false)
    topLight.CastShadow = false
    light(topLight, color, 0.8, 18, false)
    local gui = Instance.new("SurfaceGui")
    gui.Name = "Board"
    gui.Face = Enum.NormalId.Front
    gui.CanvasSize = Vector2.new(800, 615)
    gui.LightInfluence = 0
    gui.Parent = face
    local header = Instance.new("Frame")
    header.Name = "Header"
    header.BackgroundColor3 = color
    header.BorderSizePixel = 0
    header.Size = UDim2.new(1, 0, 0, 86)
    header.Parent = gui
    local headerCorner = Instance.new("UICorner")
    headerCorner.CornerRadius = UDim.new(0, 12)
    headerCorner.Parent = header
    local titleLabel = textLabel(header, title, 44, COLORS.white)
    titleLabel.Name = "Title"
    titleLabel.Font = Enum.Font.GothamBlack
    titleLabel.TextStrokeColor3 = COLORS.ink
    titleLabel.TextStrokeTransparency = 0.4
    local rows = {}
    for index = 1, 8 do
        local row = Instance.new("Frame")
        row.Name = "Row" .. index
        row.BackgroundColor3 = index % 2 == 0 and Color3.fromRGB(34, 32, 50) or Color3.fromRGB(44, 40, 64)
        row.BackgroundTransparency = 0.1
        row.BorderSizePixel = 0
        row.Position = UDim2.new(0, 12, 0, 96 + (index - 1) * 64)
        row.Size = UDim2.new(1, -24, 0, 58)
        row.Parent = gui
        local rowCorner = Instance.new("UICorner")
        rowCorner.CornerRadius = UDim.new(0, 10)
        rowCorner.Parent = row
        local rank = textLabel(row, tostring(index), 34, index <= 3 and COLORS.gold or COLORS.cream)
        rank.Name = "Rank"
        rank.Size = UDim2.new(0, 64, 1, 0)
        rank.Font = Enum.Font.GothamBlack
        local avatar = Instance.new("ImageLabel")
        avatar.Name = "Avatar"
        avatar.BackgroundColor3 = Color3.fromRGB(70, 66, 96)
        avatar.BorderSizePixel = 0
        avatar.Position = UDim2.new(0, 72, 0, 5)
        avatar.Size = UDim2.new(0, 48, 0, 48)
        avatar.Image = ""
        avatar.Parent = row
        local avatarCorner = Instance.new("UICorner")
        avatarCorner.CornerRadius = UDim.new(1, 0)
        avatarCorner.Parent = avatar
        local nameLabel = textLabel(row, "—", 30, COLORS.white)
        nameLabel.Name = "PlayerName"
        nameLabel.Position = UDim2.new(0, 132, 0, 0)
        nameLabel.Size = UDim2.new(1, -372, 1, 0)
        nameLabel.TextXAlignment = Enum.TextXAlignment.Left
        local score = textLabel(row, "", 30, color)
        score.Name = "Score"
        score.Position = UDim2.new(1, -236, 0, 0)
        score.Size = UDim2.new(0, 224, 1, 0)
        score.TextXAlignment = Enum.TextXAlignment.Right
        score.Font = Enum.Font.GothamBlack
        rows[index] = {frame = row, rank = rank, avatar = avatar, name = nameLabel, score = score}
    end
    self.boards[name] = {rows = rows, title = titleLabel, color = color}
    return face
end

local function compactNumber(value)
    value = math.floor(tonumber(value) or 0)
    if value >= 1000000000 then return string.format("%.1fMd", value / 1000000000) end
    if value >= 1000000 then return string.format("%.1fM", value / 1000000) end
    if value >= 10000 then return string.format("%.1fk", value / 1000) end
    return tostring(value)
end

local function goldBust(self, cf)
    local room = self.decor
    local gold, deep = COLORS.gold, COLORS.goldDeep
    local function g(name, size, offset, shape)
        local object
        if shape == "ball" then object = ball(room, name, size, cf * offset, gold, MAT.metal, false)
        else object = part(room, name, size, cf * offset, shape == "deep" and deep or gold, MAT.metal, false) end
        object.Reflectance = 0.28
        object.CastShadow = true
        return object
    end
    g("ChampionStatueBust", Vector3.new(3.6, 1.6, 2.2), CFrame.new(0, 0.8, 0), "deep")
    g("ChampionStatueShoulder", Vector3.new(4.2, 1.2, 2.4), CFrame.new(0, 1.7, 0), "ball")
    g("ChampionStatueCollar", Vector3.new(1.9, 0.5, 1.9), CFrame.new(0, 2.25, 0), "ball")
    g("ChampionStatueNeck", Vector3.new(1.3, 1.4, 1.3), CFrame.new(0, 2.8, 0), "ball")
    g("ChampionStatueHead", Vector3.new(2.5, 3.0, 2.5), CFrame.new(0, 4.5, 0), "ball")
    g("ChampionStatueJaw", Vector3.new(2.0, 1.3, 1.9), CFrame.new(0, 3.5, -0.15), "ball")
    g("ChampionStatueNose", Vector3.new(0.9, 0.8, 1.0), CFrame.new(0, 4.2, -1.35), "ball")
    g("ChampionStatueBrow", Vector3.new(2.2, 0.45, 0.8), CFrame.new(0, 5.05, -1.0), "ball")
    for _, side in ipairs({-1, 1}) do
        g("ChampionStatueEar", Vector3.new(0.5, 1.2, 0.9), CFrame.new(side * 1.35, 4.4, 0.1), "ball")
        g("ChampionStatueEye", Vector3.new(0.6, 0.4, 0.4), CFrame.new(side * 0.5, 4.75, -1.1), "ball")
    end
    g("ChampionStatueTeeth", Vector3.new(1.1, 0.35, 0.3), CFrame.new(0, 3.55, -1.05), "deep")
    for index = 1, 3 do
        g("ChampionStatueHair", Vector3.new(0.14, 0.9, 0.14), CFrame.new((index - 2) * 0.3, 6.3, 0.1) * CFrame.Angles(0, 0, math.rad((index - 2) * 22)), "deep")
    end
end

local function buildHall(self)
    local room = self.decor
    slabFloor(self, "HALL", Color3.fromRGB(58, 48, 70), MAT.marble)
    hallWalls(self)
    -- Carpet from the entrance to the counter, gold edged.
    part(room, "HallCarpetBorder", Vector3.new(13, 0.08, 30), CFrame.new(0, 0.04, 66), COLORS.goldDeep, MAT.carpet, false)
    part(room, "HallCarpet", Vector3.new(11.5, 0.1, 29), CFrame.new(0, 0.05, 66), Color3.fromRGB(96, 46, 128), MAT.carpet, false)
    floorText(room, "HallTitle", "HALL DES CHAMPIONS", Vector3.new(0, 0.12, 56), 11, 2.2, COLORS.gold, Color3.fromRGB(70, 32, 96))
    for _, sx in ipairs({-26, 26}) do
        for _, sz in ipairs({60, 84}) do kit.column(self, at(sx, sz, 0), HALL_H, 2.6, COLORS.marble, COLORS.goldDeep) end
    end
    for _, sz in ipairs({58, 72, 88}) do
        kit.sconce(self, onWall("HALL", "W", sz, 8, 0.15), COLORS.amber)
        kit.sconce(self, onWall("HALL", "E", sz, 8, 0.15), COLORS.amber)
    end
    kit.chandelier(self, CFrame.new(0, 0, 66), 11, COLORS.goldDeep)
    -- Boards: sales and duels on the back wall, records on the west wall.
    boardPanel(self, "Sales", "💰 TOP VENTES · SERVEUR", CFrame.new(-19, 7.6, HALL[4] - WALL_T / 2 - 0.45), Color3.fromRGB(64, 150, 255))
    boardPanel(self, "Trophies", "⚔️ TOP DUELS · MONDE", CFrame.new(19, 7.6, HALL[4] - WALL_T / 2 - 0.45), Color3.fromRGB(255, 96, 150))
    boardPanel(self, "Records", "⏱️ RECORDS DÉFI · MONDE", CFrame.new(HALL[1] + WALL_T / 2 + 0.45, 7.6, 70) * CFrame.Angles(0, FACE.W, 0), Color3.fromRGB(255, 160, 48))
    -- Champion statue (imported Meshy bust when present) and the trophy.
    local function plinth(x, z, name)
        part(room, name .. "Base", Vector3.new(6.5, 1.2, 6.5), CFrame.new(x, 0.6, z), COLORS.marble, MAT.marble, true)
        part(room, name .. "Step", Vector3.new(7.5, 0.4, 7.5), CFrame.new(x, 0.2, z), COLORS.goldDeep, MAT.metal, true)
        cylinder(room, name .. "Column", 4.2, 2.2, CFrame.new(x, 2.3, z), COLORS.marbleDark, MAT.marble, true)
        cylinder(room, name .. "Cap", 4.8, 0.4, CFrame.new(x, 3.6, z), COLORS.goldDeep, MAT.metal, true)
        local halo = cylinder(room, name .. "Halo", 5.4, 0.08, CFrame.new(x, 3.85, z), COLORS.gold, MAT.neon, false)
        halo.Transparency = 0.3
        halo.CastShadow = false
        light(halo, COLORS.gold, 1.2, 22, false)
        footprint(self, at(x, z, 0), 7.5, 7.5)
        return 3.8
    end
    local statueTop = plinth(24, 64, "ChampionStatue")
    local authored = placeDecor(self, "DEC_STATUE", "ChampionStatueAuthored", 6.5, Vector3.new(24, 0, 64), statueTop, math.rad(-135))
    if not authored then goldBust(self, at(24, statueTop, math.rad(-135))) end
    self.championPlaque = wallText(room, "ChampionPlaque", "CHAMPION\n—", Vector3.new(5.2, 1.6), CFrame.new(24, 1.9, 64 - 3.3) * CFrame.Angles(0, 0, 0), COLORS.gold, COLORS.ink, 60)
    local trophyTop = plinth(-24, 64, "HallTrophy")
    local trophy = placeDecor(self, "DEC_TROPHY", "MerchantTrophy", 4.5, Vector3.new(-24, 0, 64), trophyTop, math.rad(135))
    if not trophy then
        cylinder(room, "HallTrophyCup", 3.0, 2.6, CFrame.new(-24, trophyTop + 1.6, 64), COLORS.gold, MAT.metal, false)
        cylinder(room, "HallTrophyStem", 1.0, 1.0, CFrame.new(-24, trophyTop + 0.5, 64), COLORS.goldDeep, MAT.metal, false)
    end
    wallText(room, "TrophyPlaque", "TROPHÉE DU\nGRAND BAZAR", Vector3.new(5.2, 1.6), CFrame.new(-24, 1.9, 64 - 3.3), COLORS.gold, COLORS.ink, 60)
    -- Mado's workshop counter.
    part(room, "MerchantCounter", Vector3.new(18, 3.0, 3), CFrame.new(0, 1.5, 84), COLORS.woodDark, MAT.wood, true)
    part(room, "CounterTop", Vector3.new(18.6, 0.35, 3.6), CFrame.new(0, 3.17, 84), COLORS.marble, MAT.marble, true)
    part(room, "CounterFront", Vector3.new(17.4, 2.0, 0.2), CFrame.new(0, 1.6, 82.45), COLORS.oak, MAT.planks, false)
    for index = 1, 4 do
        part(room, "CounterPanel", Vector3.new(3.4, 1.6, 0.1), CFrame.new(-6.75 + (index - 1) * 4.5, 1.6, 82.35), COLORS.woodDark, MAT.wood, false)
    end
    local signBoard = wallText(room, "MerchantSign", "MADO · ATELIER", Vector3.new(14, 2.4), CFrame.new(0, 10.2, 83.5), COLORS.gold, Color3.fromRGB(28, 20, 40), 110)
    local signGlow = part(room, "MerchantSignGlow", Vector3.new(14.6, 3.0, 0.15), CFrame.new(0, 10.2, 83.7), COLORS.gold, MAT.neon, false)
    signGlow.Transparency = 0.5
    signGlow.CastShadow = false
    light(signBoard, COLORS.gold, 0.8, 24, false)
    for _, side in ipairs({-1, 1}) do
        rod(room, "SignChain", 0.12, HALL_H - 11.4, CFrame.new(side * 6.5, 11.4 + (HALL_H - 11.4) / 2, 83.5) * CFrame.Angles(0, 0, math.pi / 2), COLORS.brass, MAT.metal, false)
    end
    kit.shelfUnit(self, onWall("HALL", "S", 0, 0, 1.1), 14, 8, COLORS.woodDark, {{shape = "can", color = COLORS.mint}, {shape = "box", color = COLORS.orange}, {shape = "can", color = COLORS.metal}, {shape = "box", color = COLORS.cream}})
    cylinder(room, "CounterLampBase", 0.9, 0.2, CFrame.new(7.2, 3.45, 84.6), COLORS.brass, MAT.metal, false)
    rod(room, "CounterLampArm", 0.12, 2.2, CFrame.new(7.2, 4.5, 84.6) * CFrame.Angles(0, 0, math.pi / 2), COLORS.brass, MAT.metal, false)
    local lampHead = cylinder(room, "CounterLampHead", 1.4, 0.8, CFrame.new(6.6, 5.6, 84.0) * CFrame.Angles(math.rad(35), 0, math.rad(20)), COLORS.brass, MAT.metal, false)
    light(lampHead, Color3.fromRGB(255, 230, 180), 0.8, 14, false)
    -- Mado: authored model behind the counter, native fallback otherwise.
    local authoredMerchant = placeDecor(self, "DEC_MADO", "MadoAuthored", 6.5, Vector3.new(0, 0, 88.5), 0.1, 0)
    if not authoredMerchant then
        local merchant = Instance.new("Model")
        merchant.Name = "MadoMerchant"
        merchant.Parent = room
        cylinder(merchant, "Body", 2.3, 2.6, CFrame.new(0, 2.6, 88.5), COLORS.steelDark, MAT.metal)
        ball(merchant, "Head", Vector3.new(2.4, 2.0, 2.1), CFrame.new(0, 4.6, 88.5), COLORS.metal, MAT.metal)
        part(merchant, "Visor", Vector3.new(1.85, 0.65, 0.18), CFrame.new(0, 4.65, 87.5), COLORS.ink)
        for _, x in ipairs({-0.43, 0.43}) do
            ball(merchant, "Eye", Vector3.new(0.22, 0.28, 0.15), CFrame.new(x, 4.65, 87.35), COLORS.mint, MAT.neon)
        end
        cylinder(merchant, "HatRim", 2.7, 0.2, CFrame.new(0, 5.6, 88.5), COLORS.woodDark, MAT.wood)
        cylinder(merchant, "HatTop", 1.8, 0.65, CFrame.new(0, 6.0, 88.5), COLORS.woodDark, MAT.wood)
        for _, x in ipairs({-1.65, 1.65}) do
            ball(merchant, "Hand", Vector3.new(0.6, 0.6, 0.6), CFrame.new(x, 3.4, 86.2), COLORS.metal, MAT.metal)
        end
    end
    -- Interaction zone in front of the counter: a marble medallion, no pad.
    local medallion = cylinder(room, "MerchantInteraction", 13, 0.1, CFrame.new(0, 0.05, 77), COLORS.marbleDark, MAT.marble)
    local medallionRing = cylinder(room, "MerchantRing", 13.6, 0.08, CFrame.new(0, 0.05, 77), COLORS.gold, MAT.neon)
    medallionRing.Transparency = 0.35
    medallionRing.CastShadow = false
    cylinder(room, "MerchantInlay", 5, 0.12, CFrame.new(0, 0.06, 77), COLORS.goldDeep, MAT.metal)
    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = "MerchantPrompt"
    prompt.ActionText = "Vendre / Améliorer"
    prompt.ObjectText = "MADO • Marchand"
    prompt.KeyboardKeyCode = Enum.KeyCode.E
    prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
    prompt.MaxActivationDistance = 13
    prompt.RequiresLineOfSight = false
    prompt.HoldDuration = 0
    prompt.Parent = medallion
    billboard(medallion, medallion, "MADO\nVENDRE  •  AMÉLIORER", 240, 70, Vector3.new(0, 7.4, 0), COLORS.gold, 130)
    floorText(room, "ShopFloorLabel", "VENDS → AMÉLIORE → RECOMMENCE", Vector3.new(0, 0.12, 71), 24, 2.2, COLORS.gold, Color3.fromRGB(70, 32, 96))
end

local function applyLighting(self)
    if not Lighting then return end
    pcall(function()
        Lighting.ClockTime = 14.2
        Lighting.Brightness = 2.4
        Lighting.Ambient = Color3.fromRGB(118, 114, 130)
        Lighting.OutdoorAmbient = Color3.fromRGB(152, 154, 172)
        Lighting.GlobalShadows = true
        Lighting.ShadowSoftness = 0.4
        Lighting.ExposureCompensation = 0.05
        Lighting.EnvironmentDiffuseScale = 0.55
        Lighting.EnvironmentSpecularScale = 0.6
        Lighting.FogEnd = 100000
    end)
    for _, name in ipairs({"AspiBloom", "AspiColor", "AspiSunRays", "AspiAtmosphere", "AspiSky"}) do
        local previous = Lighting:FindFirstChild(name)
        if previous then previous:Destroy() end
    end
    pcall(function()
        local bloom = Instance.new("BloomEffect")
        bloom.Name = "AspiBloom"
        bloom.Intensity = 0.6
        bloom.Size = 30
        bloom.Threshold = 1.6
        bloom.Parent = Lighting
        local color = Instance.new("ColorCorrectionEffect")
        color.Name = "AspiColor"
        color.Saturation = 0.22
        color.Contrast = 0.12
        color.Brightness = 0.02
        color.TintColor = Color3.fromRGB(255, 250, 240)
        color.Parent = Lighting
        local rays = Instance.new("SunRaysEffect")
        rays.Name = "AspiSunRays"
        rays.Intensity = 0.12
        rays.Spread = 0.6
        rays.Parent = Lighting
        local atmosphere = Instance.new("Atmosphere")
        atmosphere.Name = "AspiAtmosphere"
        atmosphere.Density = 0.24
        atmosphere.Offset = 0.25
        atmosphere.Color = Color3.fromRGB(214, 206, 240)
        atmosphere.Decay = Color3.fromRGB(120, 130, 210)
        atmosphere.Glare = 0.3
        atmosphere.Haze = 1.2
        atmosphere.Parent = Lighting
        local sky = Instance.new("Sky")
        sky.Name = "AspiSky"
        sky.SunAngularSize = 16
        sky.StarCount = 0
        sky.Parent = Lighting
    end)
end

-- Quick chat bubble above a player's head (server-created so everyone sees it).
function World:Say(player, text)
    local character = player.Character
    local head = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
    if not head then return end
    local previous = head:FindFirstChild("AspiBubble")
    if previous then previous:Destroy() end
    local gui = Instance.new("BillboardGui")
    gui.Name = "AspiBubble"
    gui.Adornee = head
    gui.Size = UDim2.fromOffset(240, 64)
    gui.StudsOffset = Vector3.new(0, 3.2, 0)
    gui.AlwaysOnTop = true
    gui.MaxDistance = 80
    gui.Parent = head
    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromScale(1, 1)
    frame.BackgroundColor3 = Color3.new(1, 1, 1)
    frame.BorderSizePixel = 0
    frame.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 18)
    corner.Parent = frame
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 3
    stroke.Color = COLORS.dark
    stroke.Parent = frame
    local label = textLabel(frame, text, 26, COLORS.dark)
    label.Font = Enum.Font.FredokaOne
    Debris:AddItem(gui, 4)
end

function World:UpdateBoards(sales, trophies, records)
    if not self.boards then return end
    local function render(board, entries, unit)
        if not board then return end
        for index, row in ipairs(board.rows) do
            if not row.frame.Parent then return end
            local entry = entries and entries[index]
            local value = entry and (tonumber(entry.score) or tonumber(entry.value) or 0) or 0
            if entry and value > 0 then
                row.name.Text = tostring(entry.name or "Joueur")
                row.score.Text = compactNumber(value) .. " " .. unit
                local userId = tonumber(entry.userId)
                row.avatar.Image = (userId and userId > 0) and ("rbxthumb://type=AvatarHeadShot&id=" .. tostring(math.floor(userId)) .. "&w=48&h=48") or ""
                row.frame.BackgroundTransparency = 0.1
            else
                row.name.Text = "—"
                row.score.Text = ""
                row.avatar.Image = ""
                row.frame.BackgroundTransparency = 0.45
            end
        end
    end
    render(self.boards.Sales, sales, "pièces")
    render(self.boards.Trophies, trophies, "trophées")
    render(self.boards.Records, records, "pts")
    if self.championPlaque then
        local top = sales and sales[1]
        local label = self.championPlaque:FindFirstChild("Sign") and self.championPlaque.Sign:FindFirstChild("Label")
        if label then
            label.Text = (top and (tonumber(top.score) or 0) > 0) and ("CHAMPION\n" .. tostring(top.name or "Joueur")) or "CHAMPION\n—"
        end
    end
end

function World.Build(catalog, config)
    local previous = Workspace:FindFirstChild("AspiWorld")
    if previous then previous:Destroy() end
    local self = setmetatable({}, World)
    self.catalog = catalog
    self.config = config
    self.root = folder(Workspace, "AspiWorld")
    self.decor = folder(self.root, "Room")
    self.lootFolder = folder(self.root, "Loot")
    self.effects = folder(self.root, "Effects")
    self.assets = folder(ServerStorage, "AspiCustomAssets")
    self.objectAssets = folder(self.assets, "Objects")
    self.vacuumAssets = folder(self.assets, "VacuumBodies")
    self.moduleAssets = folder(self.assets, "Modules")
    self.decorAssets = folder(self.assets, "Decor")
    self.spawnPoints = {}
    self.obstacles = {}
    self.boards = {}
    self.spawnPosition = Vector3.new(-52, 3, 46)
    self.merchantPosition = Vector3.new(0, 2, 78)
    self.equipped = setmetatable({}, {__mode = "k"})
    buildHouse(self)
    buildHall(self)
    applyLighting(self)
    local oldPreviews = ReplicatedStorage:FindFirstChild("AspiPreviews")
    if oldPreviews then oldPreviews:Destroy() end
    self.previews = folder(ReplicatedStorage, "AspiPreviews")
    for _, id in ipairs(catalog.ItemOrder) do
        local item = catalog.Items[id]
        local preview = sanitizedModel(self.objectAssets:FindFirstChild(id), id)
        if not preview then
            preview = Instance.new("Model")
            preview.Name = id
            lootGeometry(preview, item)
            preview.PrimaryPart = preview:FindFirstChildWhichIsA("BasePart", true)
        end
        normalize(preview, 2)
        preview:SetAttribute("ItemId", id)
        preview.Parent = self.previews
    end
    return self
end

-- Loot on the floor. The rarity aura grows with the tier: ring and light
-- (uncommon), runes (rare), light pillar and label (epic), orbiting orbs and
-- sparkles (legendary), tilted halo (mythic). The client spins, bobs and adds
-- particles. Common objects get nothing under them: they simply lie there.
function World:CreateLoot(item, instanceId, position, attributes)
    attributes = attributes or {}
    local model = sanitizedModel(self.objectAssets:FindFirstChild(item.id), "Loot_" .. tostring(instanceId))
    local lootScale = math.clamp(tonumber(self.config and self.config.LOOT_SCALE) or 1.7, 0.8, 3)
    local scale = math.clamp((tonumber(item.size) or 1.1) * lootScale, 0.5, 6)
    if model then
        normalize(model, scale)
    else
        model = Instance.new("Model")
        model.Name = "Loot_" .. tostring(instanceId)
        lootGeometry(model, item)
    end
    local groundY = tonumber(attributes.GroundY) or 0.14
    local bounds, dimensions = visualBounds(model)
    local desiredBottom = groundY - position.Y
    local correction = desiredBottom - (bounds.Position.Y - dimensions.Y / 2)
    model:PivotTo(model:GetPivot() + Vector3.new(0, correction, 0))
    local origin = part(model, "LootOrigin", Vector3.new(0.2, 0.2, 0.2), CFrame.new(), COLORS.navy)
    origin.Transparency = 1
    model.PrimaryPart = origin
    local rarity = self.catalog.Rarities[item.rarityIndex or 1]
    local rareColor = rarity and rgb(rarity.color) or rgb(item.color)
    local tier = item.rarityIndex or 1
    local floorLocal = groundY - position.Y
    if tier >= 2 then
        local ring = cylinder(model, "AuraRing", scale * 1.45, 0.07, CFrame.new(0, floorLocal + 0.04, 0), rareColor, MAT.neon)
        ring.Transparency = tier >= 4 and 0.1 or 0.35
        ring.CastShadow = false
        local disc = cylinder(model, "AuraDisc", scale * 1.15, 0.04, CFrame.new(0, floorLocal + 0.02, 0), rareColor, MAT.neon)
        disc.Transparency = 0.82
        disc.CastShadow = false
        light(origin, rareColor, 0.4 + tier * 0.35, 4 + tier * 1.8, false).Name = "AuraLight"
    end
    if tier >= 3 then
        for index = 1, 4 do
            local rune = part(model, "AuraRune", Vector3.new(0.24, 0.14, 0.55), CFrame.new(0, floorLocal + 0.1, 0) * CFrame.Angles(0, index * math.pi / 2, 0) * CFrame.new(0, 0, scale * 0.72), rareColor, MAT.neon)
            rune.CastShadow = false
        end
    end
    if tier >= 4 then
        local pillar = cylinder(model, "AuraPillar", scale * 0.62, scale * 2.4, CFrame.new(0, floorLocal + scale * 1.2, 0), rareColor, MAT.neon)
        pillar.Transparency = 0.8
        pillar.CastShadow = false
        billboard(model, origin, string.upper(rarity and rarity.name or "") .. "\n" .. item.name, 200, 48, Vector3.new(0, scale + 1.1, 0), rareColor, 60)
    end
    if tier >= 5 then
        for index = 1, 3 do
            local angle = index * math.pi * 2 / 3
            local orb = ball(model, "AuraOrb", Vector3.new(0.34, 0.34, 0.34), CFrame.new(math.cos(angle) * scale * 0.95, floorLocal + scale * (0.6 + 0.25 * math.sin(angle * 2)), math.sin(angle) * scale * 0.95), rareColor, MAT.neon)
            orb.CastShadow = false
        end
        local sparkles = Instance.new("Sparkles")
        sparkles.SparkleColor = rareColor
        sparkles.Parent = origin
    end
    if tier >= 6 then
        -- Tilted halo built from segments so it reads as a ring, not a disc.
        local haloFrame = CFrame.new(0, floorLocal + scale * 0.9, 0) * CFrame.Angles(math.rad(70), 0, 0)
        for index = 1, 10 do
            local angle = index * math.pi * 2 / 10
            local segment = part(model, "AuraHalo", Vector3.new(scale * 0.52, 0.08, 0.16), haloFrame * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, scale * 0.85), rareColor, MAT.neon)
            segment.Transparency = 0.2
            segment.CastShadow = false
        end
    end
    model:SetAttribute("ItemId", item.id)
    model:SetAttribute("InstanceId", instanceId)
    model:SetAttribute("RequiredLevel", item.minLevel)
    model:SetAttribute("Rarity", item.rarity or (rarity and rarity.id) or "common")
    model:SetAttribute("RarityIndex", item.rarityIndex or 1)
    model:SetAttribute("Value", item.value)
    model:SetAttribute("Volume", item.volume)
    model:SetAttribute("OwnerUserId", tonumber(attributes.OwnerUserId) or 0)
    model:SetAttribute("ClaimedBy", tonumber(attributes.ClaimedBy) or 0)
    model:SetAttribute("ExpiresAt", tonumber(attributes.ExpiresAt) or 0)
    for key, value in pairs(attributes) do
        if type(key) == "string" and (type(value) == "number" or type(value) == "string" or type(value) == "boolean") then
            model:SetAttribute(key, value)
        end
    end
    model:PivotTo(CFrame.new(position))
    model.Parent = self.lootFolder
    return model
end

-- ---------------------------------------------------------------------------
-- Avatar equipment: vacuum body, nozzle, modules, cosmetics, bag and hoses.
-- ---------------------------------------------------------------------------
local function bindAssembly(model, target)
    for _, object in ipairs(model:GetDescendants()) do
        if object:IsA("BasePart") then
            object.Anchored = false
            object.CanCollide = false
            object.CanTouch = false
            object.CanQuery = false
            object.Massless = true
            object.CastShadow = false
            local joint = Instance.new("WeldConstraint")
            joint.Name = "AspiVisualWeld"
            joint.Part0 = target
            joint.Part1 = object
            joint.Parent = object
        end
    end
end

local COSMETIC_PALETTES = {
    {{221, 84, 68}, {85, 151, 202}},
    {{67, 201, 165}, {248, 171, 126}},
    {{47, 107, 218}, {161, 111, 213}},
    {{39, 51, 100}, {227, 150, 192}},
    {{227, 183, 67}, {174, 110, 63}},
    {{107, 78, 187}, {108, 210, 213}},
}
local COSMETIC_SYMBOLS = {
    {"M", "B", "///", "•••", "NU", "PA", "SAL", "NET"},
    {"ME", "PE", "Z", "+", "FE", "OO", "PAS", "TOUR"},
    {"CO", "VI", "#", "II", "COM", "+", "BU", "DAN"},
    {"NE", "AU", "L", "G", "OO", "CF", "MW", "JG"},
    {"OR", "CR", "+", "D", "*", "ARC", "ROI", "FA"},
    {"GA", "PR", "*", "<>" , "NEB", "OO", "SN", "0G"},
}

local function cosmeticStyle(catalog, id)
    if type(id) ~= "string" then return nil end
    local cosmetic
    for _, candidate in ipairs(catalog.Cosmetics or {}) do if candidate.id == id then cosmetic = candidate break end end
    if not cosmetic then return nil end
    local a, b = string.match(id, "^COS_(%d+)_(%d+)$")
    local tier, slot = tonumber(a), tonumber(b)
    if not tier or not slot or not COSMETIC_PALETTES[tier] or slot < 1 or slot > 8 then return nil end
    local colors = COSMETIC_PALETTES[tier]
    return {tier = tier, slot = slot, color = rgb(colors[slot % 2 == 1 and 1 or 2]), accent = rgb(colors[slot % 2 == 1 and 2 or 1]), symbol = COSMETIC_SYMBOLS[tier][slot], name = cosmetic.name, id = id}
end

local function graphicPatch(plate, face, style)
    local gui = Instance.new("SurfaceGui")
    gui.Name = "CosmeticGraphic"
    gui.Face = face
    gui.CanvasSize = Vector2.new(256, 256)
    gui.LightInfluence = 0
    gui.Parent = plate
    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromScale(1, 1)
    frame.BackgroundColor3 = style.color
    frame.BorderSizePixel = 0
    frame.ClipsDescendants = true
    frame.Parent = gui
    local function mark(x, y, width, height, color, rotation, round)
        local stripe = Instance.new("Frame")
        stripe.Position = UDim2.fromScale(x, y)
        stripe.Size = UDim2.fromScale(width, height)
        stripe.BackgroundColor3 = color
        stripe.BorderSizePixel = 0
        stripe.Rotation = rotation or 0
        stripe.Parent = frame
        if round then local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(1, 0); corner.Parent = stripe end
    end
    if style.slot == 1 then
        mark(0, 0.72, 1, 0.14, COLORS.cream, -18)
        mark(0, 0.88, 1, 0.05, style.accent, -18)
    elseif style.slot == 2 then
        mark(0.68, 0, 0.12, 1, COLORS.cream, 0)
        mark(0.84, 0, 0.06, 1, style.accent, 0)
    elseif style.slot == 3 then
        for index = 1, 3 do mark(-0.12, index * 0.25, 1.3, 0.085, COLORS.cream, -22) end
    elseif style.slot == 4 then
        for row = 0, 2 do for column = 0, 2 do if (row + column) % 2 == 0 then mark(column / 3, row / 3, 1 / 3, 1 / 3, style.accent, 0) end end end
    elseif style.slot == 5 then
        for index = 1, 4 do mark((index % 2) * 0.62 + 0.06, math.floor((index - 1) / 2) * 0.62 + 0.06, 0.19, 0.19, COLORS.cream, 0, true) end
    elseif style.slot == 6 then
        for index = 1, 5 do mark(((index * 3) % 7) / 9, ((index * 5) % 7) / 9, 0.11, 0.21, index % 2 == 0 and COLORS.cream or style.accent, index * 22) end
    elseif style.slot == 7 then
        mark(0.09, 0.09, 0.82, 0.82, COLORS.cream, 45)
        mark(0.16, 0.16, 0.68, 0.68, style.color, 45)
    else
        mark(0.07, 0.07, 0.86, 0.86, COLORS.cream, 0, true)
        mark(0.14, 0.14, 0.72, 0.72, style.color, 0, true)
    end
    local center = Instance.new("TextLabel")
    center.Size = UDim2.fromScale(0.86, 0.42)
    center.Position = UDim2.fromScale(0.07, 0.22)
    center.BackgroundColor3 = COLORS.navy
    center.BackgroundTransparency = 0.08
    center.BorderSizePixel = 0
    center.Font = Enum.Font.GothamBlack
    center.TextScaled = true
    center.TextColor3 = COLORS.cream
    center.Text = style.symbol
    center.Parent = frame
    local serial = Instance.new("TextLabel")
    serial.BackgroundTransparency = 1
    serial.Position = UDim2.fromScale(0.15, 0.78)
    serial.Size = UDim2.fromScale(0.7, 0.15)
    serial.Font = Enum.Font.GothamBold
    serial.TextScaled = true
    serial.TextColor3 = COLORS.cream
    serial.Text = string.format("%02d / %02d", style.tier, style.slot)
    serial.Parent = frame
end

local function applyCosmetic(self, assembly, torso, body, nozzle, hand, id)
    local style = cosmeticStyle(self.catalog, id)
    if not style then return end
    local accents = Instance.new("Model")
    accents.Name = "CosmeticAccents"
    accents:SetAttribute("CosmeticId", id)
    accents:SetAttribute("CosmeticName", style.name)
    accents.Parent = assembly
    local _, dimensions = body:GetBoundingBox()
    local back = part(accents, "CollectorPatch", Vector3.new(math.clamp(dimensions.X * 0.65, 0.58, 1.02), 0.7, 0.045), torso.CFrame * CFrame.new(0, 0.3, 0.91 + dimensions.Z / 2), style.color)
    graphicPatch(back, Enum.NormalId.Back, style)
    local top = part(accents, "CollectorTopPlate", Vector3.new(math.clamp(dimensions.X * 0.7, 0.6, 1.04), 0.045, math.clamp(dimensions.Z * 0.7, 0.4, 0.72)), torso.CFrame * CFrame.new(0, 0.08 + dimensions.Y / 2, 0.88), style.color)
    graphicPatch(top, Enum.NormalId.Top, style)
    -- A small mechanical badge adds silhouette without changing authored paint.
    for pin = 1, math.min(3, math.ceil(style.tier / 2)) do
        ball(accents, "CollectorPin", Vector3.new(0.13, 0.13, 0.075), torso.CFrame * CFrame.new(-0.2 + pin * 0.13, 0.78, 0.93 + dimensions.Z / 2), style.accent)
    end
    bindAssembly(accents, torso)
    if style.slot == 3 or style.slot == 4 then
        local nozzleAccents = Instance.new("Model")
        nozzleAccents.Name = "NozzleDecal"
        nozzleAccents.Parent = assembly
        local _, nozzleSize = nozzle:GetBoundingBox()
        local badge = part(nozzleAccents, "EmboutPatch", Vector3.new(0.48, 0.035, 0.4), hand.CFrame * CFrame.new(0, -0.08 + nozzleSize.Y / 2, -0.65), style.color)
        graphicPatch(badge, Enum.NormalId.Top, style)
        bindAssembly(nozzleAccents, hand)
    end
    assembly:SetAttribute("CosmeticId", id)
end

local function cosmeticColor(id, default)
    if type(id) ~= "string" or id == "" then return default end
    local hash = 0
    for index = 1, #id do hash = (hash * 31 + string.byte(id, index)) % 360 end
    return Color3.fromHSV(hash / 360, 0.64, 0.95)
end

-- The bag grows with its own upgrade line: a pouch under the vacuum body
-- that gets bigger, richer and shinier with every tier.
local BAG_COLORS = {
    Color3.fromRGB(196, 150, 96), Color3.fromRGB(88, 160, 255), Color3.fromRGB(255, 120, 80), Color3.fromRGB(90, 200, 120),
    Color3.fromRGB(255, 200, 60), Color3.fromRGB(230, 90, 170), Color3.fromRGB(120, 100, 230), Color3.fromRGB(60, 220, 200),
    Color3.fromRGB(255, 160, 40), Color3.fromRGB(255, 80, 120), Color3.fromRGB(160, 220, 255), Color3.fromRGB(255, 215, 90),
}
local function buildBag(assembly, torso, bagLevel)
    local tier = math.clamp(tonumber(bagLevel) or 1, 1, #BAG_COLORS)
    local color = BAG_COLORS[tier]
    local bag = Instance.new("Model")
    bag.Name = "Bag"
    bag:SetAttribute("BagLevel", tier)
    bag.Parent = assembly
    local width, height, depth = 1.05 + tier * 0.08, 0.7 + tier * 0.06, 0.42 + tier * 0.035
    local base = torso.CFrame * CFrame.new(0, -0.95 - height * 0.15, 0.62 + depth / 2)
    local material = tier >= 12 and MAT.metal or MAT.plastic
    part(bag, "Pouch", Vector3.new(width, height, depth), base, color, material)
    for _, side in ipairs({-1, 1}) do
        ball(bag, "PouchRound", Vector3.new(depth * 1.05, height, depth * 1.05), base * CFrame.new(side * width / 2, 0, 0), color, material)
    end
    part(bag, "Flap", Vector3.new(width * 0.9, height * 0.42, depth + 0.08), base * CFrame.new(0, height * 0.3, 0.02), shade(color, 0.18), material)
    part(bag, "Buckle", Vector3.new(0.26, 0.2, 0.08), base * CFrame.new(0, height * 0.08, depth / 2 + 0.06), COLORS.yellow, MAT.metal)
    for _, side in ipairs({-1, 1}) do
        part(bag, "Strap", Vector3.new(0.22, 0.9, 0.1), torso.CFrame * CFrame.new(side * 0.42, 0.25, -0.55), shade(color, 0.3))
    end
    if tier >= 5 then
        for _, side in ipairs({-1, 1}) do
            part(bag, "SidePocket", Vector3.new(0.3, height * 0.6, depth * 0.8), base * CFrame.new(side * (width / 2 + 0.25), -height * 0.1, 0), tint(color, 0.15), material)
        end
    end
    if tier >= 8 then
        part(bag, "NeonTrim", Vector3.new(width * 0.95, 0.08, depth + 0.1), base * CFrame.new(0, -height * 0.32, 0.02), tint(color, 0.5), MAT.neon)
    end
    if tier >= 11 then
        local sparkles = Instance.new("Sparkles")
        sparkles.SparkleColor = COLORS.yellow
        sparkles.Parent = bag:FindFirstChild("Pouch")
    end
    bindAssembly(bag, torso)
end

function World:EquipVacuum(player, level, cosmeticId, moduleId, bagLevel)
    local character = player.Character
    if not character then return end
    local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
    local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
    if not torso or not torso:IsA("BasePart") then return end
    hand = hand and hand:IsA("BasePart") and hand or torso
    local previous = character:FindFirstChild("AspiVacuum")
    if previous then previous:Destroy() end
    local assembly = Instance.new("Model")
    assembly.Name = "AspiVacuum"
    assembly.Parent = character
    self.equipped[player] = assembly
    local chassis
    for _, candidate in ipairs(self.catalog.Chassis or {}) do
        if (candidate.minLevel or 1) <= level and (not chassis or candidate.minLevel > chassis.minLevel) then chassis = candidate end
    end
    local source = chassis and self.vacuumAssets:FindFirstChild(chassis.id)
    local body = sanitizedModel(source, "Body")
    local paint = cosmeticColor(cosmeticId, level <= 1 and Color3.fromRGB(136, 122, 105) or COLORS.mint)
    if body then
        normalize(body, 2.25)
    else
        body = Instance.new("Model")
        body.Name = "Body"
        local anchor = part(body, "BodyOrigin", Vector3.new(0.15, 0.15, 0.15), CFrame.new(), paint)
        anchor.Transparency = 1
        body.PrimaryPart = anchor
        part(body, "Canister", Vector3.new(1.35, 1.7, 0.8), CFrame.new(), paint)
        cylinder(body, "TankCap", 1.28, 0.2, CFrame.new(0, 0.91, 0), COLORS.navy)
        cylinder(body, "TankBase", 1.28, 0.2, CFrame.new(0, -0.91, 0), COLORS.navy)
        part(body, "Window", Vector3.new(0.72, 0.95, 0.12), CFrame.new(0, 0.03, 0.45), COLORS.navy)
        for bar = 1, math.min(5, 1 + math.floor(level / 6)) do
            part(body, "PowerBar", Vector3.new(0.5, 0.1, 0.08), CFrame.new(0, -0.35 + bar * 0.17, 0.54), COLORS.orange, MAT.neon)
        end
        for _, x in ipairs({-0.78, 0.78}) do
            cylinder(body, "SideMotor", 0.5, 1.05, CFrame.new(x, 0.1, 0), COLORS.metal)
        end
        if level == 1 then
            for spot = 1, 4 do
                ball(body, "DustPatch", Vector3.new(0.22, 0.15, 0.09), CFrame.new(-0.45 + spot * 0.18, 0.65 - spot * 0.3, 0.43), Color3.fromRGB(174, 164, 141))
            end
        end
    end
    body.Parent = assembly
    body:PivotTo(torso.CFrame * CFrame.new(0, 0.05, 0.88))
    bindAssembly(body, torso)
    local equippedModule = type(moduleId) == "string" and self.catalog.Modules[moduleId] or nil
    if equippedModule and equippedModule.kind == "tank" then
        local tank = sanitizedModel(self.moduleAssets:FindFirstChild(moduleId), "TankModule")
        if tank then
            normalize(tank, 1.1)
        else
            tank = Instance.new("Model")
            tank.Name = "TankModule"
            local collar = part(tank, "TankUpgrade", Vector3.new(1.15, 0.35, 0.2), CFrame.new(), COLORS.orange)
            tank.PrimaryPart = collar
            part(tank, "ModuleLamp", Vector3.new(0.3, 0.14, 0.08), CFrame.new(0, 0, 0.13), COLORS.mint)
            if moduleId == "MOD_10" then
                for blade = 1, 3 do
                    part(tank, "TornadoBlade", Vector3.new(0.66, 0.1, 0.11), CFrame.new(0, 0.25, 0.17) * CFrame.Angles(0, 0, blade * math.pi / 3), COLORS.mint)
                end
            elseif moduleId == "MOD_11" then
                for bin = 1, 3 do
                    part(tank, "SortingTray", Vector3.new(0.28, 0.38, 0.2), CFrame.new(-0.6 + bin * 0.3, 0.14, 0.16), bin == 1 and COLORS.mint or (bin == 2 and COLORS.orange or COLORS.cream))
                end
            end
        end
        tank.Parent = assembly
        tank:PivotTo(torso.CFrame * CFrame.new(0, -0.45, 1.42))
        bindAssembly(tank, torso)
    end
    local nozzleSource = equippedModule and equippedModule.kind == "nozzle" and self.moduleAssets:FindFirstChild(moduleId)
    local nozzle = sanitizedModel(nozzleSource, "Nozzle")
    if nozzle then
        normalize(nozzle, 1.55)
    else
        nozzle = Instance.new("Model")
        nozzle.Name = "Nozzle"
        local neck = part(nozzle, "Grip", Vector3.new(0.25, 0.25, 1), CFrame.new(), COLORS.metal)
        nozzle.PrimaryPart = neck
        part(nozzle, "Intake", Vector3.new(0.95, 0.32, 0.5), CFrame.new(0, 0, -0.68), paint)
        part(nozzle, "Mouth", Vector3.new(0.75, 0.18, 0.05), CFrame.new(0, 0, -0.96), COLORS.navy)
        part(nozzle, "StatusLamp", Vector3.new(0.2, 0.04, 0.18), CFrame.new(0, 0.19, -0.65), COLORS.mint)
        if moduleId == "MOD_06" then
            for _, sign in ipairs({-1, 1}) do
                part(nozzle, "CometWing", Vector3.new(0.55, 0.13, 0.85), CFrame.new(sign * 0.6, 0.09, -0.4) * CFrame.Angles(0, sign * 0.25, 0), COLORS.orange)
            end
        end
    end
    nozzle.Parent = assembly
    nozzle:PivotTo(hand.CFrame * CFrame.new(0, -0.12, -0.4))
    bindAssembly(nozzle, hand)
    applyCosmetic(self, assembly, torso, body, nozzle, hand, cosmeticId)
    buildBag(assembly, torso, bagLevel)
    -- Two short, separately welded curves follow the torso and hand without
    -- constraining the avatar's joints or simulating rope physics.
    local hose = Instance.new("Model")
    hose.Name = "HoseBack"
    hose.Parent = assembly
    for index = 1, 5 do
        local angle = index * math.pi / 8
        ball(hose, "HoseRib", Vector3.new(0.3, 0.3, 0.38), torso.CFrame * CFrame.new(0.65 + math.sin(angle) * 0.45, -0.28 - index * 0.12, 0.68 - index * 0.12), COLORS.navy)
    end
    bindAssembly(hose, torso)
    local cuff = Instance.new("Model")
    cuff.Name = "HoseHand"
    cuff.Parent = assembly
    for index = 1, 3 do
        ball(cuff, "HoseRib", Vector3.new(0.29, 0.29, 0.32), hand.CFrame * CFrame.new(0, -0.12, 0.1 + index * 0.18), COLORS.navy)
    end
    bindAssembly(cuff, hand)
    assembly:SetAttribute("Level", level)
    assembly:SetAttribute("ChassisId", chassis and chassis.id or "ASP_01")
    -- Aura tier drives the client-side avatar aura (rings, particles, orbs).
    local auraTier = 1
    for index, candidate in ipairs(self.catalog.Chassis or {}) do
        if chassis and candidate.id == chassis.id then auraTier = index end
    end
    assembly:SetAttribute("AuraTier", auraTier)
    assembly:SetAttribute("AuraColor", cosmeticColor(cosmeticId, COLORS.mint):ToHex())
end

function World:Blow(position, direction)
    if not self.effects.Parent then return end
    local vector = typeof(direction) == "Vector3" and direction or Vector3.new(0, 0, -1)
    if vector.Magnitude < 0.01 then vector = Vector3.new(0, 0, -1) end
    vector = vector.Unit
    local puff = ball(self.effects, "BlowPuff", Vector3.new(1, 1, 1), CFrame.new(position + vector * 2), COLORS.cream, MAT.neon)
    puff.Transparency = 0.68
    TweenService:Create(puff, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Size = Vector3.new(7, 3, 7), CFrame = CFrame.new(position + vector * 7), Transparency = 1}):Play()
    Debris:AddItem(puff, 0.4)
end

function World:Destroy()
    for _, assembly in pairs(self.equipped) do if assembly.Parent then assembly:Destroy() end end
    self.equipped = {}
    if self.previews then self.previews:Destroy() end
    if self.root then self.root:Destroy() end
end

return World
