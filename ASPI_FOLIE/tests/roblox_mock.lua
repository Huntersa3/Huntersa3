-- Deterministic Roblox engine adapter for offline execution of World.lua and
-- the client Auras module. Vectors, CFrames (full 3x3 rotation), Instances,
-- attributes, signals, services, Enum items and scheduling are simulated.
-- Rendering, physics, replication, lighting and Studio behaviour are NOT.
local Mock = {}

-- ---------------------------------------------------------------------------
-- Luau standard extensions missing from Lua 5.4
-- ---------------------------------------------------------------------------
math.clamp = math.clamp or function(value, low, high)
    assert(low <= high, "math.clamp: min must be <= max")
    if value < low then return low elseif value > high then return high end
    return value
end
math.round = math.round or function(value) return value >= 0 and math.floor(value + 0.5) or math.ceil(value - 0.5) end
math.sign = math.sign or function(value) return value > 0 and 1 or (value < 0 and -1 or 0) end
table.find = table.find or function(list, value, init)
    for index = init or 1, #list do if list[index] == value then return index end end
    return nil
end
table.clear = table.clear or function(list) for key in pairs(list) do list[key] = nil end end
table.create = table.create or function(count, value)
    local out = {}
    if value ~= nil then for index = 1, count do out[index] = value end end
    return out
end
string.split = string.split or function(text, separator)
    separator = separator or ","
    local out = {}
    for piece in (text .. separator):gmatch("(.-)" .. separator:gsub("%p", "%%%0")) do out[#out + 1] = piece end
    return out
end
if not utf8.charpattern then utf8.charpattern = "[%z\1-\127\194-\244][\128-\191]*" end

local function finite(n) return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge end
Mock.finite = finite

-- ---------------------------------------------------------------------------
-- Vector3 / Vector2
-- ---------------------------------------------------------------------------
local Vector3 = {}
local V3 = {}
V3.__index = function(v, key)
    if key == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end
    if key == "Unit" then local m = v.Magnitude; if m > 0 then return Vector3.new(v.X / m, v.Y / m, v.Z / m) end return Vector3.new(0, 0, 0) end
    return Vector3[key]
end
V3.__add = function(a, b) return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V3.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V3.__unm = function(a) return Vector3.new(-a.X, -a.Y, -a.Z) end
V3.__mul = function(a, b)
    if type(a) == "number" then return Vector3.new(a * b.X, a * b.Y, a * b.Z) end
    if type(b) == "number" then return Vector3.new(a.X * b, a.Y * b, a.Z * b) end
    return Vector3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, b)
    if type(b) == "number" then return Vector3.new(a.X / b, a.Y / b, a.Z / b) end
    return Vector3.new(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
V3.__eq = function(a, b) return math.abs(a.X - b.X) < 1e-9 and math.abs(a.Y - b.Y) < 1e-9 and math.abs(a.Z - b.Z) < 1e-9 end
V3.__tostring = function(v) return string.format("%.3f, %.3f, %.3f", v.X, v.Y, v.Z) end
V3.__type = "Vector3"
function Vector3.new(x, y, z)
    x, y, z = x or 0, y or 0, z or 0
    assert(type(x) == "number" and type(y) == "number" and type(z) == "number", "Vector3.new expects numbers")
    return setmetatable({ X = x, Y = y, Z = z }, V3)
end
function Vector3:Dot(other) return self.X * other.X + self.Y * other.Y + self.Z * other.Z end
function Vector3:Cross(o) return Vector3.new(self.Y * o.Z - self.Z * o.Y, self.Z * o.X - self.X * o.Z, self.X * o.Y - self.Y * o.X) end
function Vector3:Lerp(other, alpha) return self + (other - self) * alpha end
function Vector3:Abs() return Vector3.new(math.abs(self.X), math.abs(self.Y), math.abs(self.Z)) end
function Vector3:Max(other) return Vector3.new(math.max(self.X, other.X), math.max(self.Y, other.Y), math.max(self.Z, other.Z)) end
function Vector3:Min(other) return Vector3.new(math.min(self.X, other.X), math.min(self.Y, other.Y), math.min(self.Z, other.Z)) end
function Vector3:FuzzyEq(other, epsilon) return (self - other).Magnitude <= (epsilon or 1e-5) end
Vector3.zero = Vector3.new(0, 0, 0)
Vector3.one = Vector3.new(1, 1, 1)
Vector3.xAxis = Vector3.new(1, 0, 0)
Vector3.yAxis = Vector3.new(0, 1, 0)
Vector3.zAxis = Vector3.new(0, 0, 1)
_G.Vector3 = Vector3

local Vector2 = {}
local V2 = { __type = "Vector2" }
V2.__index = function(v, key)
    if key == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y) end
    return Vector2[key]
end
V2.__add = function(a, b) return Vector2.new(a.X + b.X, a.Y + b.Y) end
V2.__sub = function(a, b) return Vector2.new(a.X - b.X, a.Y - b.Y) end
V2.__mul = function(a, b) if type(a) == "number" then return Vector2.new(a * b.X, a * b.Y) end return Vector2.new(a.X * b, a.Y * b) end
function Vector2.new(x, y) return setmetatable({ X = x or 0, Y = y or 0 }, V2) end
Vector2.zero = Vector2.new(0, 0)
_G.Vector2 = Vector2

-- ---------------------------------------------------------------------------
-- CFrame: position + 3x3 rotation (row-major r[1..9])
-- ---------------------------------------------------------------------------
local CFrame = {}
local CF = { __type = "CFrame" }
local function cfraw(px, py, pz, r)
    return setmetatable({ p = Vector3.new(px, py, pz), r = r }, CF)
end
local IDENTITY = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local function mulmat(a, b)
    return {
        a[1] * b[1] + a[2] * b[4] + a[3] * b[7], a[1] * b[2] + a[2] * b[5] + a[3] * b[8], a[1] * b[3] + a[2] * b[6] + a[3] * b[9],
        a[4] * b[1] + a[5] * b[4] + a[6] * b[7], a[4] * b[2] + a[5] * b[5] + a[6] * b[8], a[4] * b[3] + a[5] * b[6] + a[6] * b[9],
        a[7] * b[1] + a[8] * b[4] + a[9] * b[7], a[7] * b[2] + a[8] * b[5] + a[9] * b[8], a[7] * b[3] + a[8] * b[6] + a[9] * b[9],
    }
end
local function mulvec(r, v)
    return Vector3.new(r[1] * v.X + r[2] * v.Y + r[3] * v.Z, r[4] * v.X + r[5] * v.Y + r[6] * v.Z, r[7] * v.X + r[8] * v.Y + r[9] * v.Z)
end
local function transpose(r) return { r[1], r[4], r[7], r[2], r[5], r[8], r[3], r[6], r[9] } end
CF.__index = function(cf, key)
    if key == "Position" then return cf.p end
    if key == "X" then return cf.p.X elseif key == "Y" then return cf.p.Y elseif key == "Z" then return cf.p.Z end
    local r = cf.r
    if key == "LookVector" then return Vector3.new(-r[3], -r[6], -r[9]) end
    if key == "RightVector" or key == "XVector" then return Vector3.new(r[1], r[4], r[7]) end
    if key == "UpVector" or key == "YVector" then return Vector3.new(r[2], r[5], r[8]) end
    if key == "ZVector" then return Vector3.new(r[3], r[6], r[9]) end
    if key == "Rotation" then return cfraw(0, 0, 0, r) end
    return CFrame[key]
end
CF.__mul = function(a, b)
    if getmetatable(b) == V3 then return mulvec(a.r, b) + a.p end
    assert(getmetatable(b) == CF, "CFrame * expects CFrame or Vector3")
    local p = mulvec(a.r, b.p) + a.p
    return cfraw(p.X, p.Y, p.Z, mulmat(a.r, b.r))
end
CF.__add = function(a, b) assert(getmetatable(b) == V3, "CFrame + Vector3"); return cfraw(a.p.X + b.X, a.p.Y + b.Y, a.p.Z + b.Z, a.r) end
CF.__sub = function(a, b) assert(getmetatable(b) == V3, "CFrame - Vector3"); return cfraw(a.p.X - b.X, a.p.Y - b.Y, a.p.Z - b.Z, a.r) end
CF.__eq = function(a, b)
    if (a.p - b.p).Magnitude > 1e-6 then return false end
    for index = 1, 9 do if math.abs(a.r[index] - b.r[index]) > 1e-6 then return false end end
    return true
end
CF.__tostring = function(cf) return "CFrame(" .. tostring(cf.p) .. ")" end
function CFrame.new(x, y, z, ...)
    if x == nil then return cfraw(0, 0, 0, IDENTITY) end
    if getmetatable(x) == V3 then
        if getmetatable(y) == V3 then return CFrame.lookAt(x, y) end
        return cfraw(x.X, x.Y, x.Z, IDENTITY)
    end
    assert(type(x) == "number" and type(y) == "number" and type(z) == "number", "CFrame.new expects numbers")
    local extra = { ... }
    if #extra == 9 then return cfraw(x, y, z, extra) end
    if #extra == 4 then
        local qx, qy, qz, qw = extra[1], extra[2], extra[3], extra[4]
        return cfraw(x, y, z, {
            1 - 2 * (qy * qy + qz * qz), 2 * (qx * qy - qz * qw), 2 * (qx * qz + qy * qw),
            2 * (qx * qy + qz * qw), 1 - 2 * (qx * qx + qz * qz), 2 * (qy * qz - qx * qw),
            2 * (qx * qz - qy * qw), 2 * (qy * qz + qx * qw), 1 - 2 * (qx * qx + qy * qy),
        })
    end
    return cfraw(x, y, z, IDENTITY)
end
function CFrame.Angles(rx, ry, rz)
    rx, ry, rz = rx or 0, ry or 0, rz or 0
    local cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    -- Rotations are applied in Z, Y, X order (matrix = Rx * Ry * Rz).
    local r = {
        cy * cz, -cy * sz, sy,
        cx * sz + sx * sy * cz, cx * cz - sx * sy * sz, -sx * cy,
        sx * sz - cx * sy * cz, sx * cz + cx * sy * sz, cx * cy,
    }
    return cfraw(0, 0, 0, r)
end
CFrame.fromEulerAnglesXYZ = CFrame.Angles
function CFrame.fromEulerAnglesYXZ(rx, ry, rz)
    return CFrame.Angles(0, ry, 0) * CFrame.Angles(rx, 0, 0) * CFrame.Angles(0, 0, rz)
end
CFrame.fromOrientation = CFrame.fromEulerAnglesYXZ
function CFrame.fromAxisAngle(axis, angle)
    local u = axis.Unit
    local c, s = math.cos(angle), math.sin(angle)
    local t = 1 - c
    return cfraw(0, 0, 0, {
        t * u.X * u.X + c, t * u.X * u.Y - s * u.Z, t * u.X * u.Z + s * u.Y,
        t * u.X * u.Y + s * u.Z, t * u.Y * u.Y + c, t * u.Y * u.Z - s * u.X,
        t * u.X * u.Z - s * u.Y, t * u.Y * u.Z + s * u.X, t * u.Z * u.Z + c,
    })
end
function CFrame.fromMatrix(position, vx, vy, vz)
    vz = vz or vx:Cross(vy)
    return cfraw(position.X, position.Y, position.Z, { vx.X, vy.X, vz.X, vx.Y, vy.Y, vz.Y, vx.Z, vy.Z, vz.Z })
end
function CFrame.lookAt(position, target, up)
    up = up or Vector3.new(0, 1, 0)
    local forward = (target - position)
    if forward.Magnitude < 1e-9 then return cfraw(position.X, position.Y, position.Z, IDENTITY) end
    forward = forward.Unit
    if math.abs(forward:Dot(up.Unit)) > 0.9999 then up = Vector3.new(0, 0, 1) end
    local right = forward:Cross(up).Unit
    local trueUp = right:Cross(forward)
    return CFrame.fromMatrix(position, right, trueUp, -forward)
end
CFrame.lookAlong = function(position, direction, up) return CFrame.lookAt(position, position + direction, up) end
function CFrame:Inverse()
    local rt = transpose(self.r)
    local p = mulvec(rt, self.p)
    return cfraw(-p.X, -p.Y, -p.Z, rt)
end
function CFrame:ToWorldSpace(other) return self * other end
function CFrame:ToObjectSpace(other) return self:Inverse() * other end
function CFrame:PointToWorldSpace(v) return self * v end
function CFrame:PointToObjectSpace(v) return self:Inverse() * v end
function CFrame:VectorToWorldSpace(v) return mulvec(self.r, v) end
function CFrame:VectorToObjectSpace(v) return mulvec(transpose(self.r), v) end
function CFrame:GetComponents() local r = self.r; return self.p.X, self.p.Y, self.p.Z, r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9] end
function CFrame:Lerp(goal, alpha)
    -- Position lerp with rotation snapped to the nearer endpoint (adequate for tests).
    local p = self.p:Lerp(goal.p, alpha)
    return cfraw(p.X, p.Y, p.Z, alpha < 0.5 and self.r or goal.r)
end
function CFrame:ToEulerAnglesXYZ()
    local r = self.r
    local ry = math.asin(math.clamp(r[3], -1, 1))
    local rx = math.atan(-r[6], r[9])
    local rz = math.atan(-r[2], r[1])
    return rx, ry, rz
end
function CFrame:ToOrientation()
    local r = self.r
    local rx = math.asin(math.clamp(-r[6], -1, 1))
    local ry = math.atan(r[3], r[9])
    local rz = math.atan(r[4], r[5])
    return rx, ry, rz
end
function CFrame:Orthonormalize() return self end
CFrame.identity = CFrame.new()
_G.CFrame = CFrame

-- ---------------------------------------------------------------------------
-- Color3 and sequences
-- ---------------------------------------------------------------------------
local Color3 = {}
local C3 = { __type = "Color3" }
C3.__index = Color3
C3.__eq = function(a, b) return math.abs(a.R - b.R) < 1e-6 and math.abs(a.G - b.G) < 1e-6 and math.abs(a.B - b.B) < 1e-6 end
C3.__tostring = function(c) return string.format("Color3(%.2f, %.2f, %.2f)", c.R, c.G, c.B) end
function Color3.new(r, g, b)
    r, g, b = r or 0, g or 0, b or 0
    assert(finite(r) and finite(g) and finite(b), "Color3.new expects finite numbers")
    return setmetatable({ R = r, G = g, B = b }, C3)
end
function Color3.fromRGB(r, g, b)
    assert(finite(r) and finite(g) and finite(b), "Color3.fromRGB expects numbers")
    return Color3.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255)
end
function Color3.fromHSV(h, s, v)
    local i = math.floor(h * 6)
    local f = h * 6 - i
    local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    local m = i % 6
    if m == 0 then return Color3.new(v, t, p) elseif m == 1 then return Color3.new(q, v, p) elseif m == 2 then return Color3.new(p, v, t)
    elseif m == 3 then return Color3.new(p, q, v) elseif m == 4 then return Color3.new(t, p, v) end
    return Color3.new(v, p, q)
end
function Color3.fromHex(hex)
    hex = hex:gsub("#", "")
    return Color3.fromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
end
function Color3:Lerp(other, alpha) return Color3.new(self.R + (other.R - self.R) * alpha, self.G + (other.G - self.G) * alpha, self.B + (other.B - self.B) * alpha) end
function Color3:ToHSV()
    local r, g, b = self.R, self.G, self.B
    local maximum, minimum = math.max(r, g, b), math.min(r, g, b)
    local delta = maximum - minimum
    local h = 0
    if delta > 0 then
        if maximum == r then h = ((g - b) / delta) % 6 elseif maximum == g then h = (b - r) / delta + 2 else h = (r - g) / delta + 4 end
        h = h / 6
    end
    return h, maximum > 0 and delta / maximum or 0, maximum
end
function Color3:ToHex() return string.format("%02x%02x%02x", math.floor(self.R * 255 + 0.5), math.floor(self.G * 255 + 0.5), math.floor(self.B * 255 + 0.5)) end
_G.Color3 = Color3

local function simpleType(name, fields)
    local meta = { __type = name }
    meta.__index = meta
    local ctor = {}
    function ctor.new(...)
        local args = { ... }
        local object = setmetatable({}, meta)
        for index, key in ipairs(fields) do object[key] = args[index] end
        object.__args = args
        return object
    end
    return ctor, meta
end
_G.NumberSequenceKeypoint = simpleType("NumberSequenceKeypoint", { "Time", "Value", "Envelope" })
_G.ColorSequenceKeypoint = simpleType("ColorSequenceKeypoint", { "Time", "Value" })
do
    local NS, meta = simpleType("NumberSequence", {})
    function NS.new(a, b)
        local object = setmetatable({}, meta)
        if type(a) == "table" and getmetatable(a) == nil then
            object.Keypoints = a
        else
            assert(finite(a), "NumberSequence.new expects a number or keypoints")
            object.Keypoints = { NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b or a) }
        end
        return object
    end
    _G.NumberSequence = NS
end
do
    local CS, meta = simpleType("ColorSequence", {})
    function CS.new(a, b)
        local object = setmetatable({}, meta)
        if type(a) == "table" and getmetatable(a) == nil then object.Keypoints = a
        else
            assert(getmetatable(a) == C3, "ColorSequence.new expects a Color3 or keypoints")
            object.Keypoints = { ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(1, b or a) }
        end
        return object
    end
    _G.ColorSequence = CS
end
do
    local NR, meta = simpleType("NumberRange", { "Min", "Max" })
    local base = NR.new
    function NR.new(a, b) assert(finite(a), "NumberRange.new expects a number"); local o = base(a, b or a); assert(o.Max >= o.Min, "NumberRange max < min"); return o end
    _G.NumberRange = NR
end
_G.UDim = simpleType("UDim", { "Scale", "Offset" })
do
    local UDim2, meta = simpleType("UDim2", {})
    function UDim2.new(a, b, c, d)
        local object = setmetatable({}, meta)
        if getmetatable(a) ~= nil then object.X, object.Y = a, b else object.X, object.Y = UDim.new(a or 0, b or 0), UDim.new(c or 0, d or 0) end
        return object
    end
    function UDim2.fromOffset(x, y) return UDim2.new(0, x, 0, y) end
    function UDim2.fromScale(x, y) return UDim2.new(x, 0, y, 0) end
    _G.UDim2 = UDim2
end
_G.Rect = simpleType("Rect", { "Min", "Max" })
_G.TweenInfo = simpleType("TweenInfo", { "Time", "EasingStyle", "EasingDirection", "RepeatCount", "Reverses", "DelayTime" })
_G.PhysicalProperties = simpleType("PhysicalProperties", { "Density", "Friction", "Elasticity" })
_G.BrickColor = { new = function(name) return { Name = name, Color = Color3.fromRGB(163, 162, 165) } end, Random = function() return { Name = "Random", Color = Color3.new(0.5, 0.5, 0.5) } end }
_G.Font = { new = function(family, weight, style) return { Family = family, Weight = weight, Style = style } end, fromEnum = function(item) return { Family = tostring(item) } end }
_G.RaycastParams = { new = function() return { FilterDescendantsInstances = {}, FilterType = nil, IgnoreWater = false } end }
_G.OverlapParams = { new = function() return {} end }
_G.Random = { new = function(seed)
    local state = (seed or 91823) % 2147483647
    if state == 0 then state = 1 end
    local function number() state = (state * 48271) % 2147483647; return state / 2147483647 end
    return { NextNumber = function(_, low, high) local n = number(); if low then return low + n * ((high or 1) - low) end return n end,
        NextInteger = function(_, low, high) return low + math.floor(number() * (high - low + 1)) end,
        NextUnitVector = function() return Vector3.new(number() - 0.5, number() - 0.5, number() - 0.5).Unit end }
end }

-- ---------------------------------------------------------------------------
-- Enum
-- ---------------------------------------------------------------------------
local enumItems = {}
local ENUM_META = { __type = "EnumItem", __tostring = function(item) return "Enum." .. item.EnumType .. "." .. item.Name end }
ENUM_META.__index = ENUM_META
local KNOWN_ENUM_VALUES = {
    Material = { Plastic = 256, SmoothPlastic = 272, Neon = 288, Wood = 512, WoodPlanks = 528, Marble = 784, Slate = 800, Concrete = 816, Granite = 832, Brick = 848, Pebble = 864, Cobblestone = 880, Metal = 1088, DiamondPlate = 1056, Foil = 1072, CorrodedMetal = 1040, Grass = 1280, Sand = 1296, Fabric = 1312, Ice = 1536, Glass = 1568, ForceField = 1584, Basalt = 788, CrackedLava = 804, Asphalt = 1376, LeafyGrass = 1284, Limestone = 820, Mud = 1344, Pavement = 1392, Rock = 896, Salt = 1392, Sandstone = 912, Snow = 1408, Glacier = 1552, Ground = 1360, Cardboard = 2304, Carpet = 2306, CeramicTiles = 2307, ClayRoofTiles = 2308, RoofShingles = 2309, Leather = 2310, Plaster = 2311, Rubber = 2312 },
}
_G.Enum = setmetatable({}, { __index = function(enums, enumType)
    local items = setmetatable({}, { __index = function(list, name)
        if name == "GetEnumItems" then return function() local out = {}; for _, item in pairs(enumItems[enumType] or {}) do out[#out + 1] = item end return out end end
        local known = KNOWN_ENUM_VALUES[enumType]
        if known and known[name] == nil then error("Unknown Enum." .. enumType .. "." .. tostring(name)) end
        local item = setmetatable({ EnumType = enumType, Name = name, Value = known and known[name] or 0 }, ENUM_META)
        rawset(list, name, item)
        enumItems[enumType] = enumItems[enumType] or {}
        enumItems[enumType][name] = item
        return item
    end })
    rawset(enums, enumType, items)
    return items
end })
-- Materials must be real Roblox materials; unknown names raise above. Pre-touch common enums.
for _, name in ipairs({ "Ball", "Block", "Cylinder", "Wedge", "CornerWedge" }) do local _ = Enum.PartType[name] end

function _G.typeof(value)
    local meta = getmetatable(value)
    if type(value) == "table" and meta then
        if meta.__type then return meta.__type end
        if meta.__isInstance then return "Instance" end
    end
    return type(value)
end

-- ---------------------------------------------------------------------------
-- Signals and scheduling
-- ---------------------------------------------------------------------------
local Signal = {}
Signal.__index = Signal
function Signal.new() return setmetatable({ callbacks = {} }, Signal) end
function Signal:Connect(callback)
    local entry = { callback = callback, connected = true }
    self.callbacks[#self.callbacks + 1] = entry
    local connection = { Connected = true }
    function connection:Disconnect() entry.connected = false; self.Connected = false end
    return connection
end
Signal.connect = Signal.Connect
function Signal:Once(callback)
    local connection
    connection = self:Connect(function(...) connection:Disconnect(); callback(...) end)
    return connection
end
function Signal:Fire(...)
    for _, entry in ipairs({ table.unpack(self.callbacks) }) do if entry.connected then entry.callback(...) end end
end
function Signal:Wait() return nil end
Mock.Signal = Signal

local clock = 0
local scheduled = {}
_G.task = {
    spawn = function(callback, ...)
        local co = coroutine.create(callback)
        local ok, err = coroutine.resume(co, ...)
        if not ok then error(err, 0) end
        return co
    end,
    defer = function(callback, ...) local args = { ... }; scheduled[#scheduled + 1] = { at = clock, fn = function() callback(table.unpack(args)) end } end,
    delay = function(seconds, callback, ...) local args = { ... }; scheduled[#scheduled + 1] = { at = clock + (seconds or 0), fn = function() callback(table.unpack(args)) end } end,
    wait = function(seconds) clock = clock + (seconds or 0.03); return seconds or 0.03 end,
    cancel = function() end,
    synchronize = function() end,
    desynchronize = function() end,
}
function Mock.advance(seconds)
    clock = clock + (seconds or 0)
    local guard = 0
    while true do
        local index
        for i, entry in ipairs(scheduled) do if entry.at <= clock then index = i; break end end
        if not index then break end
        guard = guard + 1
        assert(guard < 100000, "Scheduler did not settle")
        local entry = table.remove(scheduled, index)
        entry.fn()
    end
end
function Mock.clock() return clock end
_G.tick = function() return clock end
_G.time = function() return clock end
_G.wait = function(seconds) return task.wait(seconds) end
_G.warn = function(...) io.stderr:write("WARN: " .. table.concat({ ... }, " ") .. "\n") end
_G.settings = function() return { Rendering = { QualityLevel = 10 } } end
_G.UserSettings = function() return { GetService = function() return { GetPropertyChangedSignal = function() return Signal.new() end, ComputerCameraMovementMode = 0 } end } end

-- ---------------------------------------------------------------------------
-- Instances
-- ---------------------------------------------------------------------------
local SUPER = {
    Part = "BasePart", WedgePart = "BasePart", CornerWedgePart = "BasePart", MeshPart = "BasePart", SpawnLocation = "BasePart", TrussPart = "BasePart", UnionOperation = "BasePart", Seat = "BasePart", VehicleSeat = "BasePart", Terrain = "BasePart",
    BasePart = "PVInstance", Model = "PVInstance", PVInstance = "Instance",
    Folder = "Instance", Attachment = "Instance", Bone = "Attachment",
    PointLight = "Light", SpotLight = "Light", SurfaceLight = "Light", Light = "Instance",
    Frame = "GuiObject", TextLabel = "GuiObject", TextButton = "GuiObject", ImageLabel = "GuiObject", ImageButton = "GuiObject", ScrollingFrame = "GuiObject", ViewportFrame = "GuiObject", CanvasGroup = "GuiObject", GuiObject = "GuiBase2d",
    ScreenGui = "LayerCollector", SurfaceGui = "LayerCollector", BillboardGui = "LayerCollector", LayerCollector = "GuiBase2d", GuiBase2d = "Instance",
    UICorner = "UIComponent", UIStroke = "UIComponent", UIGradient = "UIComponent", UIListLayout = "UIComponent", UIGridLayout = "UIComponent", UIPadding = "UIComponent", UITextSizeConstraint = "UIComponent", UIAspectRatioConstraint = "UIComponent", UIScale = "UIComponent", UISizeConstraint = "UIComponent", UIComponent = "Instance",
    Script = "LuaSourceContainer", LocalScript = "LuaSourceContainer", ModuleScript = "LuaSourceContainer", LuaSourceContainer = "Instance",
    WeldConstraint = "Constraint", RopeConstraint = "Constraint", HingeConstraint = "Constraint", AlignPosition = "Constraint", AlignOrientation = "Constraint", Constraint = "Instance",
    Weld = "JointInstance", Motor6D = "JointInstance", Snap = "JointInstance", ManualWeld = "JointInstance", JointInstance = "Instance",
    ParticleEmitter = "Instance", Sparkles = "Instance", Fire = "Instance", Smoke = "Instance", Beam = "Instance", Trail = "Instance", Highlight = "Instance", Decal = "FaceInstance", Texture = "FaceInstance", FaceInstance = "Instance", SurfaceAppearance = "Instance",
    BloomEffect = "PostEffect", ColorCorrectionEffect = "PostEffect", SunRaysEffect = "PostEffect", BlurEffect = "PostEffect", DepthOfFieldEffect = "PostEffect", PostEffect = "Instance",
    Atmosphere = "Instance", Sky = "Instance", Clouds = "Instance", ProximityPrompt = "Instance", ClickDetector = "Instance", Sound = "Instance", SoundGroup = "Instance", Humanoid = "Instance", Player = "Instance", Camera = "Instance", RemoteEvent = "Instance", RemoteFunction = "Instance", BindableEvent = "Instance", IntValue = "ValueBase", StringValue = "ValueBase", NumberValue = "ValueBase", BoolValue = "ValueBase", ObjectValue = "ValueBase", ValueBase = "Instance", Animation = "Instance", AnimationTrack = "Instance", Animator = "Instance", BodyVelocity = "Instance", Configuration = "Instance",
    Workspace = "Instance", Lighting = "Instance", ServerStorage = "Instance", ReplicatedStorage = "Instance", ReplicatedFirst = "Instance", ServerScriptService = "Instance", StarterPlayer = "Instance", StarterGui = "Instance", StarterPack = "Instance", Players = "Instance", TweenService = "Instance", RunService = "Instance", Debris = "Instance", HttpService = "Instance", CollectionService = "Instance", SoundService = "Instance", UserInputService = "Instance", ContentProvider = "Instance", TextService = "Instance", MarketplaceService = "Instance", DataStoreService = "Instance", TeleportService = "Instance", GuiService = "Instance", Chat = "Instance", TextChatService = "Instance", PhysicsService = "Instance", ContextActionService = "Instance", LocalizationService = "Instance", PolicyService = "Instance", VRService = "Instance", HapticService = "Instance",
}
local function isA(class, wanted)
    local current = class
    while current do
        if current == wanted then return true end
        current = SUPER[current]
    end
    return wanted == "Instance"
end
Mock.isA = isA

local methods = {}
local INSTANCE_META = { __isInstance = true }
local partCounter = 0
local DEFAULTS = {
    BasePart = function(o)
        o._properties.Size = Vector3.new(4, 1, 2); o._properties.CFrame = CFrame.new(); o._properties.Color = Color3.fromRGB(163, 162, 165)
        o._properties.Material = Enum.Material.Plastic; o._properties.Transparency = 0; o._properties.Reflectance = 0
        o._properties.Anchored = false; o._properties.CanCollide = true; o._properties.CanTouch = true; o._properties.CanQuery = true
        o._properties.CastShadow = true; o._properties.Massless = false; o._properties.Locked = false
        o._properties.TopSurface = Enum.SurfaceType.Studs; o._properties.BottomSurface = Enum.SurfaceType.Inlet
        o._properties.AssemblyLinearVelocity = Vector3.zero; o._properties.AssemblyAngularVelocity = Vector3.zero
        o._properties.PivotOffset = CFrame.new()
    end,
    Part = function(o) o._properties.Shape = Enum.PartType.Block end,
    Model = function(o) o._properties.PrimaryPart = nil; o._scale = 1 end,
    Attachment = function(o) o._properties.CFrame = CFrame.new(); o._properties.Position = Vector3.zero end,
    Humanoid = function(o) o._properties.Health = 100; o._properties.MaxHealth = 100; o._properties.WalkSpeed = 16; o._properties.JumpPower = 50; o._properties.RigType = Enum.HumanoidRigType.R15 end,
    Lighting = function(o) o._properties.ClockTime = 14; o._properties.Brightness = 1; o._properties.Ambient = Color3.new(0, 0, 0); o._properties.OutdoorAmbient = Color3.new(0.5, 0.5, 0.5); o._properties.GlobalShadows = true; o._properties.Technology = Enum.Technology.ShadowMap end,
    Camera = function(o) o._properties.CFrame = CFrame.new(0, 10, 20); o._properties.FieldOfView = 70 end,
}
local function applyDefaults(object, class)
    local chain = {}
    local current = class
    while current do table.insert(chain, 1, current); current = SUPER[current] end
    for _, name in ipairs(chain) do if DEFAULTS[name] then DEFAULTS[name](object) end end
end
local function newInstance(class)
    partCounter = partCounter + 1
    local object = setmetatable({ _properties = { ClassName = class, Name = class, Archivable = true }, _children = {}, _attributes = {}, _signals = {}, _attributeSignals = {}, _propertySignals = {}, _serial = partCounter }, INSTANCE_META)
    applyDefaults(object, class)
    return object
end
local function signalOf(object, name)
    if not object._signals[name] then object._signals[name] = Signal.new() end
    return object._signals[name]
end
local SIGNAL_NAMES = { ChildAdded = true, ChildRemoved = true, DescendantAdded = true, DescendantRemoving = true, AncestryChanged = true, Destroying = true, Changed = true, AttributeChanged = true,
    Touched = true, TouchEnded = true, Triggered = true, PromptButtonHoldBegan = true, MouseClick = true, Died = true, Running = true, StateChanged = true, CharacterAdded = true, CharacterRemoving = true, PlayerAdded = true, PlayerRemoving = true,
    OnServerEvent = true, OnClientEvent = true, Event = true, Heartbeat = true, RenderStepped = true, Stepped = true, PreRender = true, PreSimulation = true, PostSimulation = true, Completed = true, Activated = true, MouseButton1Click = true, InputBegan = true, InputEnded = true, InputChanged = true, Ended = true, Played = true, Stopped = true, TouchTap = true, JumpRequest = true, LastInputTypeChanged = true, Loaded = true, DescendantRemoved = true }
INSTANCE_META.__index = function(self, key)
    local props = rawget(self, "_properties")
    local value = props[key]
    if value ~= nil then return value end
    if methods[key] then return methods[key] end
    if SIGNAL_NAMES[key] then return signalOf(self, key) end
    if key == "Position" and props.CFrame then return props.CFrame.Position end
    if key == "Orientation" and props.CFrame then local rx, ry, rz = props.CFrame:ToOrientation(); return Vector3.new(math.deg(rx), math.deg(ry), math.deg(rz)) end
    if key == "WorldPosition" and props.ClassName == "Attachment" then return self:GetWorldCFrame().Position end
    if key == "WorldCFrame" and props.ClassName == "Attachment" then return self:GetWorldCFrame() end
    if key == "CurrentCamera" and props.ClassName == "Workspace" then return nil end
    if key == "LocalPlayer" and props.ClassName == "Players" then return rawget(self, "_localPlayer") end
    if key == "Character" and props.ClassName == "Player" then return rawget(self, "_character") end
    if key == "Terrain" and props.ClassName == "Workspace" then return nil end
    -- Children are reachable by name like in Roblox.
    for _, child in ipairs(rawget(self, "_children")) do if child._properties.Name == key then return child end end
    if type(key) == "string" and key:match("^%u") and not props.ClassName then return nil end
    return nil
end
local function checkProperty(self, key, value)
    local isPart = isA(self._properties.ClassName, "BasePart")
    if key == "Size" and isPart then assert(getmetatable(value) == V3, "Size expects Vector3 on " .. tostring(self._properties.Name)); assert(finite(value.X) and finite(value.Y) and finite(value.Z), "Non-finite Size on " .. tostring(self._properties.Name)); assert(value.X > 0 and value.Y > 0 and value.Z > 0, "Size must be positive on " .. tostring(self._properties.Name)) end
    if key == "CFrame" then assert(getmetatable(value) == CF, "CFrame expects CFrame on " .. tostring(self._properties.Name)); assert(finite(value.p.X) and finite(value.p.Y) and finite(value.p.Z), "Non-finite CFrame on " .. tostring(self._properties.Name)); for index = 1, 9 do assert(finite(value.r[index]), "Non-finite rotation on " .. tostring(self._properties.Name)) end end
    if key == "Position" and (isPart or self._properties.ClassName == "Attachment") then assert(getmetatable(value) == V3, "Position expects Vector3") end
    if key == "Color" and (self._properties.ClassName == "ParticleEmitter" or self._properties.ClassName == "Beam" or self._properties.ClassName == "Trail") then
        assert(typeof(value) == "ColorSequence", key .. " expects ColorSequence on " .. tostring(self._properties.Name))
    elseif key == "Color" or key == "Color3" or key == "TextColor3" or key == "BackgroundColor3" or key == "Ambient" or key == "OutdoorAmbient" or key == "SparkleColor" or key == "TintColor" or key == "FogColor" or key == "ImageColor3" or key == "TextStrokeColor3" or key == "FillColor" or key == "OutlineColor" then assert(getmetatable(value) == C3, key .. " expects Color3 on " .. tostring(self._properties.Name)) end
    if key == "Material" then assert(getmetatable(value) == ENUM_META and value.EnumType == "Material", "Material expects Enum.Material") end
    if key == "Shape" then assert(getmetatable(value) == ENUM_META and value.EnumType == "PartType", "Shape expects Enum.PartType") end
    local sequenceClass = self._properties.ClassName == "ParticleEmitter" or self._properties.ClassName == "Beam" or self._properties.ClassName == "Trail"
    if key == "Transparency" and sequenceClass then
        assert(typeof(value) == "NumberSequence", "Transparency expects NumberSequence on " .. tostring(self._properties.Name))
    elseif key == "Transparency" or key == "Brightness" or key == "Range" or key == "Reflectance" then assert(finite(value), key .. " expects a finite number on " .. tostring(self._properties.Name)) end
    if key == "Parent" then assert(value == nil or getmetatable(value) == INSTANCE_META, "Parent expects an Instance or nil") end
end
INSTANCE_META.__newindex = function(self, key, value)
    local props = rawget(self, "_properties")
    checkProperty(self, key, value)
    if key == "Parent" then
        local old = props.Parent
        if old == value then return end
        if old then
            for index = #old._children, 1, -1 do if old._children[index] == self then table.remove(old._children, index) end end
            if old._signals.ChildRemoved then old._signals.ChildRemoved:Fire(self) end
        end
        props.Parent = value
        if value then
            value._children[#value._children + 1] = self
            if value._signals.ChildAdded then value._signals.ChildAdded:Fire(self) end
            local ancestor = value
            while ancestor do
                if ancestor._signals.DescendantAdded then
                    ancestor._signals.DescendantAdded:Fire(self)
                    for _, descendant in ipairs(self:GetDescendants()) do ancestor._signals.DescendantAdded:Fire(descendant) end
                end
                ancestor = ancestor._properties.Parent
            end
        end
        if self._signals.AncestryChanged then self._signals.AncestryChanged:Fire(self, value) end
        return
    end
    if key == "Position" and (isA(props.ClassName, "BasePart")) then
        local cf = props.CFrame
        props.CFrame = cfraw(value.X, value.Y, value.Z, cf.r)
        return
    end
    if key == "Position" and props.ClassName == "Attachment" then
        props.Position = value
        props.CFrame = cfraw(value.X, value.Y, value.Z, props.CFrame and props.CFrame.r or IDENTITY)
        return
    end
    if key == "CFrame" and props.ClassName == "Attachment" then
        props.CFrame = value
        props.Position = value.Position
        return
    end
    if key == "Character" and props.ClassName == "Player" then
        rawset(self, "_character", value)
        if value then self.CharacterAdded:Fire(value) end
        return
    end
    props[key] = value
    if self._propertySignals[key] then self._propertySignals[key]:Fire() end
    if self._signals.Changed then self._signals.Changed:Fire(key) end
end
INSTANCE_META.__tostring = function(self) return self._properties.Name end
INSTANCE_META.__eq = function(a, b) return rawequal(a, b) end

function methods:IsA(class) return isA(self._properties.ClassName, class) end
function methods:GetChildren() local out = {}; for index, child in ipairs(self._children) do out[index] = child end; return out end
function methods:GetDescendants()
    local out = {}
    local function visit(node) for _, child in ipairs(node._children) do out[#out + 1] = child; visit(child) end end
    visit(self)
    return out
end
function methods:FindFirstChild(name, recursive)
    for _, child in ipairs(self._children) do if child._properties.Name == name then return child end end
    if recursive then for _, child in ipairs(self._children) do local found = child:FindFirstChild(name, true); if found then return found end end end
    return nil
end
function methods:FindFirstChildWhichIsA(class, recursive)
    for _, child in ipairs(self._children) do if child:IsA(class) then return child end end
    if recursive then for _, child in ipairs(self._children) do local found = child:FindFirstChildWhichIsA(class, true); if found then return found end end end
    return nil
end
function methods:FindFirstChildOfClass(class) for _, child in ipairs(self._children) do if child._properties.ClassName == class then return child end end return nil end
function methods:FindFirstAncestorOfClass(class) local node = self._properties.Parent; while node do if node._properties.ClassName == class then return node end node = node._properties.Parent end return nil end
function methods:FindFirstAncestorWhichIsA(class) local node = self._properties.Parent; while node do if node:IsA(class) then return node end node = node._properties.Parent end return nil end
function methods:FindFirstAncestor(name) local node = self._properties.Parent; while node do if node._properties.Name == name then return node end node = node._properties.Parent end return nil end
function methods:WaitForChild(name, timeout)
    local found = self:FindFirstChild(name)
    if found then return found end
    if timeout then return nil end
    error("WaitForChild would block forever: " .. tostring(self._properties.Name) .. "." .. tostring(name))
end
function methods:IsDescendantOf(other) local node = self._properties.Parent; while node do if node == other then return true end node = node._properties.Parent end return false end
function methods:IsAncestorOf(other) return other:IsDescendantOf(self) end
function methods:GetFullName()
    local names = {}
    local node = self
    while node do table.insert(names, 1, node._properties.Name); node = node._properties.Parent end
    return table.concat(names, ".")
end
function methods:SetAttribute(key, value)
    assert(type(key) == "string", "Attribute names must be strings")
    local kind = type(value)
    assert(value == nil or kind == "string" or kind == "number" or kind == "boolean" or (kind == "table" and getmetatable(value) ~= nil), "Unsupported attribute type for " .. key)
    if kind == "number" then assert(finite(value), "Non-finite attribute " .. key) end
    self._attributes[key] = value
    if self._attributeSignals[key] then self._attributeSignals[key]:Fire() end
    if self._signals.AttributeChanged then self._signals.AttributeChanged:Fire(key) end
end
function methods:GetAttribute(key) return self._attributes[key] end
function methods:GetAttributes() local out = {}; for key, value in pairs(self._attributes) do out[key] = value end; return out end
function methods:GetAttributeChangedSignal(key) if not self._attributeSignals[key] then self._attributeSignals[key] = Signal.new() end; return self._attributeSignals[key] end
function methods:GetPropertyChangedSignal(key) if not self._propertySignals[key] then self._propertySignals[key] = Signal.new() end; return self._propertySignals[key] end
function methods:AddTag(tag) self._tags = self._tags or {}; self._tags[tag] = true end
function methods:HasTag(tag) return self._tags ~= nil and self._tags[tag] == true end
function methods:RemoveTag(tag) if self._tags then self._tags[tag] = nil end end
function methods:GetTags() local out = {}; for tag in pairs(self._tags or {}) do out[#out + 1] = tag end; return out end
function methods:Destroy()
    if self._signals.Destroying then self._signals.Destroying:Fire() end
    for _, child in ipairs(self:GetChildren()) do child:Destroy() end
    self.Parent = nil
    rawset(self, "_destroyed", true)
end
function methods:ClearAllChildren() for _, child in ipairs(self:GetChildren()) do child:Destroy() end end
function methods:Clone()
    if not self._properties.Archivable then return nil end
    local copy = newInstance(self._properties.ClassName)
    for key, value in pairs(self._properties) do if key ~= "Parent" then copy._properties[key] = value end end
    for key, value in pairs(self._attributes) do copy._attributes[key] = value end
    if self._tags then copy._tags = {}; for tag in pairs(self._tags) do copy._tags[tag] = true end end
    rawset(copy, "_scale", rawget(self, "_scale"))
    local primary = self._properties.PrimaryPart
    for _, child in ipairs(self._children) do
        local childCopy = child:Clone()
        if childCopy then
            childCopy.Parent = copy
            if primary and child == primary then copy._properties.PrimaryPart = childCopy end
        end
    end
    if primary and copy._properties.PrimaryPart == primary then copy._properties.PrimaryPart = nil end
    return copy
end
-- PVInstance / Model geometry ------------------------------------------------
local function partCorners(part)
    local cf, size = part._properties.CFrame, part._properties.Size
    local half = size / 2
    local corners = {}
    for _, x in ipairs({ -1, 1 }) do for _, y in ipairs({ -1, 1 }) do for _, z in ipairs({ -1, 1 }) do
        corners[#corners + 1] = cf * Vector3.new(half.X * x, half.Y * y, half.Z * z)
    end end end
    return corners
end
Mock.partCorners = partCorners
local function boundsOf(instance)
    local minimum, maximum = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
    local found = false
    local list = instance:GetDescendants()
    if instance:IsA("BasePart") then list[#list + 1] = instance end
    for _, object in ipairs(list) do
        if object:IsA("BasePart") then
            for _, corner in ipairs(partCorners(object)) do minimum = minimum:Min(corner); maximum = maximum:Max(corner) end
            found = true
        end
    end
    if not found then return CFrame.new(), Vector3.zero end
    return CFrame.new((minimum + maximum) / 2), maximum - minimum
end
function methods:GetBoundingBox() return boundsOf(self) end
function methods:GetExtentsSize() local _, size = boundsOf(self); return size end
function methods:GetPivot()
    if self:IsA("BasePart") then return self._properties.CFrame * self._properties.PivotOffset end
    local primary = self._properties.PrimaryPart
    if primary and not rawget(primary, "_destroyed") then return primary._properties.CFrame * primary._properties.PivotOffset end
    if self._properties.WorldPivot then return self._properties.WorldPivot end
    local center = boundsOf(self)
    return center
end
function methods:PivotTo(target)
    assert(getmetatable(target) == CF, "PivotTo expects a CFrame")
    local current = self:GetPivot()
    local delta = target * current:Inverse()
    if self:IsA("BasePart") then self.CFrame = delta * self._properties.CFrame; return end
    for _, object in ipairs(self:GetDescendants()) do
        if object:IsA("BasePart") then object.CFrame = delta * object._properties.CFrame end
    end
    self._properties.WorldPivot = target
end
function methods:SetPrimaryPartCFrame(cf) self:PivotTo(cf) end
function methods:GetPrimaryPartCFrame() return self:GetPivot() end
function methods:MoveTo(position) self:PivotTo(CFrame.new(position) * self:GetPivot().Rotation) end
function methods:GetScale() return rawget(self, "_scale") or 1 end
function methods:ScaleTo(scale)
    assert(finite(scale) and scale > 0, "ScaleTo expects a positive number")
    local factor = scale / self:GetScale()
    local pivot = self:GetPivot()
    for _, object in ipairs(self:GetDescendants()) do
        if object:IsA("BasePart") then
            local relative = pivot:ToObjectSpace(object._properties.CFrame)
            object._properties.Size = object._properties.Size * factor
            object.CFrame = pivot * (CFrame.new(relative.Position * factor) * relative.Rotation)
        elseif object:IsA("Attachment") then
            object.Position = object._properties.Position * factor
        elseif object:IsA("Light") and object._properties.Range then
            object._properties.Range = object._properties.Range * factor
        end
    end
    rawset(self, "_scale", scale)
end
function methods:GetWorldCFrame()
    local parent = self._properties.Parent
    local local_ = self._properties.CFrame or CFrame.new()
    if parent and parent:IsA("BasePart") then return parent._properties.CFrame * local_ end
    return local_
end
function methods:GetMass() local size = self._properties.Size or Vector3.one; return size.X * size.Y * size.Z * 0.7 end
function methods:GetRootPart() return self end
function methods:GetNetworkOwner() return nil end
function methods:SetNetworkOwner() end
function methods:CanSetNetworkOwnership() return true end
function methods:Play() end
function methods:Stop() end
function methods:Pause() end
function methods:Cancel() end
function methods:Emit(count) self._emitted = (self._emitted or 0) + (count or 1) end
function methods:Clear() end
function methods:LoadAnimation() return newInstance("AnimationTrack") end
function methods:GetState() return Enum.HumanoidStateType.Running end
function methods:ChangeState() end
function methods:GetPlayers() local out = {}; for _, child in ipairs(self._children) do if child._properties.ClassName == "Player" then out[#out + 1] = child end end; return out end
function methods:GetPlayerFromCharacter(character) for _, player in ipairs(self:GetPlayers()) do if rawget(player, "_character") == character then return player end end return nil end
function methods:GetUserThumbnailAsync(userId, thumbType, size) return "rbxthumb://type=AvatarHeadShot&id=" .. tostring(userId) .. "&w=150&h=150", true end
function methods:GetNameFromUserIdAsync(userId) return "User" .. tostring(userId) end
function methods:GenerateGUID() partCounter = partCounter + 1; return string.format("guid-%d", partCounter) end
function methods:JSONEncode(value) return tostring(value) end
function methods:Create(target, info, goals)
    local tween = newInstance("Tween")
    tween._target, tween._goals = target, goals
    function tween:Play() for key, value in pairs(goals) do self._target[key] = value end; self.Completed:Fire(Enum.PlaybackState.Completed) end
    return tween
end
function methods:AddItem(item, lifetime) task.delay(lifetime or 10, function() if item and not rawget(item, "_destroyed") then item:Destroy() end end) end
function methods:IsClient() return rawget(self, "_isClient") == true end
function methods:IsServer() return rawget(self, "_isClient") ~= true end
function methods:IsStudio() return true end
function methods:IsRunning() return true end
function methods:BindToRenderStep() end
function methods:UnbindFromRenderStep() end
function methods:GetTagged() return {} end
function methods:PreloadAsync() end
function methods:GetService(name) return _G.game:GetService(name) end
function methods:Raycast() return nil end
function methods:GetPartBoundsInBox() return {} end
function methods:GetPartBoundsInRadius() return {} end
function methods:GetPartsInPart() return {} end
function methods:BreakJoints() end
function methods:MakeJoints() end
function methods:SetAttributeChangedSignal() end
function methods:Kick() end
function methods:GetMouse() return { Hit = CFrame.new() } end
function methods:GetTextBoundsAsync() return Vector2.new(100, 20) end
function methods:BindAction() end
function methods:UnbindAction() end
function methods:GetFocusedTextBox() return nil end
function methods:GetLastInputType() return Enum.UserInputType.MouseMovement end
function methods:Fire(...) if self._signals.Event then self._signals.Event:Fire(...) end end
function methods:FireServer(...) self._fired = self._fired or {}; self._fired[#self._fired + 1] = { ... } end
function methods:FireClient(player, ...) self._fired = self._fired or {}; self._fired[#self._fired + 1] = { player, ... } end
function methods:FireAllClients(...) self._fired = self._fired or {}; self._fired[#self._fired + 1] = { ... } end

_G.Instance = { new = function(class, parent)
    assert(type(class) == "string", "Instance.new expects a class name")
    assert(SUPER[class] or class == "Instance" or class == "Tween", "Unknown Instance class: " .. class)
    local object = newInstance(class)
    if parent then object.Parent = parent end
    return object
end }
Mock.newInstance = newInstance

-- ---------------------------------------------------------------------------
-- DataModel and services
-- ---------------------------------------------------------------------------
local services = {}
local game = newInstance("DataModel")
game._properties.Name = "Game"
local function service(name)
    if not services[name] then
        local object = newInstance(SUPER[name] and name or "Folder")
        object._properties.Name = name
        object._properties.ClassName = name
        object.Parent = game
        services[name] = object
    end
    return services[name]
end
rawset(game, "_serviceProvider", true)
game._properties.GetService = function(_, name)
    assert(type(name) == "string", "GetService expects a name")
    return service(name)
end
game._properties.FindService = game._properties.GetService
game._properties.PlaceId = 0
game._properties.JobId = "offline"
game._properties.CreatorId = 0
game._properties.BindToClose = function() end
game._properties.IsLoaded = function() return true end
setmetatable(game._properties, { __index = function(_, key) if type(key) == "string" and SUPER[key] then return service(key) end end })
_G.game = game
_G.workspace = service("Workspace")
_G.Workspace = _G.workspace
local camera = newInstance("Camera")
camera._properties.Name = "Camera"
_G.workspace._properties.CurrentCamera = camera
service("Lighting"); service("ServerStorage"); service("ReplicatedStorage"); service("Players"); service("TweenService"); service("RunService"); service("Debris")
service("HttpService"); service("CollectionService"); service("SoundService"); service("UserInputService"); service("ContentProvider"); service("StarterPlayer"); service("StarterGui")
Mock.service = service
Mock.game = game
function Mock.setClient(isClient) rawset(service("RunService"), "_isClient", isClient == true) end
function Mock.addPlayer(userId, name)
    local player = newInstance("Player")
    player._properties.Name = name or ("Player" .. userId)
    player._properties.DisplayName = player._properties.Name
    player._properties.UserId = userId
    player.Parent = service("Players")
    return player
end
function Mock.setLocalPlayer(player) rawset(service("Players"), "_localPlayer", player) end

-- Build an R15-shaped character (root, torso, hands, head, humanoid).
function Mock.character(name, position)
    local character = newInstance("Model")
    character._properties.Name = name or "Character"
    local function limb(limbName, size, offset)
        local part = newInstance("Part")
        part._properties.Name = limbName
        part._properties.Size = size
        part._properties.CFrame = CFrame.new((position or Vector3.new(0, 3, 0)) + offset)
        part.Parent = character
        return part
    end
    local root = limb("HumanoidRootPart", Vector3.new(2, 2, 1), Vector3.zero)
    limb("UpperTorso", Vector3.new(2, 1.6, 1), Vector3.new(0, 0.2, 0))
    limb("LowerTorso", Vector3.new(2, 0.4, 1), Vector3.new(0, -0.8, 0))
    limb("Head", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 1.6, 0))
    limb("RightHand", Vector3.new(1, 0.3, 1), Vector3.new(1.5, -0.8, 0))
    limb("LeftHand", Vector3.new(1, 0.3, 1), Vector3.new(-1.5, -0.8, 0))
    limb("RightFoot", Vector3.new(1, 0.3, 1), Vector3.new(0.5, -2.7, 0))
    limb("LeftFoot", Vector3.new(1, 0.3, 1), Vector3.new(-0.5, -2.7, 0))
    local humanoid = newInstance("Humanoid")
    humanoid.Parent = character
    character._properties.PrimaryPart = root
    return character, root, humanoid
end

-- Load a module file the way `require(script)` would.
function Mock.load(path, scriptObject)
    local chunk, err = loadfile(path)
    assert(chunk, err)
    local previous = _G.script
    _G.script = scriptObject
    local result = chunk()
    _G.script = previous
    return result
end
_G.require = function(target)
    if type(target) == "string" then return require(target) end
    if getmetatable(target) == INSTANCE_META then
        local loader = rawget(target, "_loader")
        assert(loader, "No loader registered for module " .. tostring(target._properties.Name))
        if rawget(target, "_loaded") == nil then rawset(target, "_loaded", loader()) end
        return rawget(target, "_loaded")
    end
    error("require expects a path or ModuleScript")
end
function Mock.module(parent, name, path)
    local object = newInstance("ModuleScript")
    object._properties.Name = name
    object.Parent = parent
    rawset(object, "_loader", function() return Mock.load(path, object) end)
    return object
end

-- Iterate all BaseParts under an instance.
function Mock.parts(instance)
    local out = {}
    for _, object in ipairs(instance:GetDescendants()) do if object:IsA("BasePart") then out[#out + 1] = object end end
    return out
end

-- Serialise parts for the offline renderer.
function Mock.exportParts(instance)
    local out = {}
    for _, part in ipairs(Mock.parts(instance)) do
        local props = part._properties
        local shape = "box"
        if props.ClassName == "WedgePart" then shape = "wedge"
        elseif props.ClassName == "CornerWedgePart" then shape = "cornerwedge"
        elseif props.ClassName == "Part" then
            if props.Shape == Enum.PartType.Ball then shape = "sphere" elseif props.Shape == Enum.PartType.Cylinder then shape = "cylinder" end
        end
        local cf = props.CFrame
        out[#out + 1] = {
            name = props.Name, shape = shape,
            size = { props.Size.X, props.Size.Y, props.Size.Z },
            position = { cf.p.X, cf.p.Y, cf.p.Z },
            matrix = { cf.r[1], cf.r[2], cf.r[3], cf.r[4], cf.r[5], cf.r[6], cf.r[7], cf.r[8], cf.r[9] },
            color = { math.floor(props.Color.R * 255 + 0.5), math.floor(props.Color.G * 255 + 0.5), math.floor(props.Color.B * 255 + 0.5) },
            material = props.Material.Name, transparency = props.Transparency or 0,
            collide = props.CanCollide == true,
        }
    end
    return out
end

local function jsonString(value)
    return '"' .. value:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
end
function Mock.json(value)
    local kind = type(value)
    if kind == "table" then
        if #value > 0 or next(value) == nil then
            local items = {}
            for index = 1, #value do items[index] = Mock.json(value[index]) end
            return "[" .. table.concat(items, ",") .. "]"
        end
        local items = {}
        for key, entry in pairs(value) do items[#items + 1] = jsonString(tostring(key)) .. ":" .. Mock.json(entry) end
        table.sort(items)
        return "{" .. table.concat(items, ",") .. "}"
    elseif kind == "string" then return jsonString(value)
    elseif kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then return "null" end
        if math.type(value) == "integer" then return tostring(value) end
        return string.format("%.5f", value)
    elseif kind == "boolean" then return tostring(value) end
    return "null"
end

return Mock
