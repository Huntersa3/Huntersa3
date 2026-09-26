-- lua5.4 tests/world_spec.lua
-- Executes the ACTUAL World.lua (v4 house, hall, auras, equipment) under the
-- deterministic engine adapter in tests/roblox_mock.lua. This checks structure,
-- geometry, attributes and API usage; it is NOT rendering, physics or Studio.
package.path = "tests/?.lua;" .. package.path
local Mock = require("roblox_mock")
local checks = 0
local function check(value, message) assert(value, message); checks = checks + 1 end

local Catalog = dofile("src/shared/Catalog.lua")
local Config = dofile("src/shared/Config.lua")
local server = Instance.new("Folder"); server.Name = "AspiServer"; server.Parent = game:GetService("ServerScriptService")
local worldModule = Mock.module(server, "World", "src/server/World.lua")
Mock.module(server, "AssetManifest", "src/server/AssetManifest.lua")
local factoryModule = Mock.module(server, "AssetFactory", "src/server/AssetFactory.lua")
check(require(factoryModule).Install() == 89, "AssetFactory installs the 89 authored models")
local World = require(worldModule)

-- Statue slot: an authored DEC_STATUE must replace the native bust.
local function buildWorld(withStatue)
    local decor = game:GetService("ServerStorage"):FindFirstChild("AspiCustomAssets"):FindFirstChild("Decor")
    local existing = decor:FindFirstChild("DEC_STATUE")
    if existing then existing:Destroy() end
    if withStatue then
        local statue = Instance.new("Model"); statue.Name = "DEC_STATUE"
        local mesh = Instance.new("MeshPart"); mesh.Name = "Bust"; mesh.Size = Vector3.new(2, 3.4, 2); mesh.CFrame = CFrame.new(100, 50, 100); mesh.Parent = statue
        statue.PrimaryPart = mesh
        statue.Parent = decor
    end
    return World.Build(Catalog, Config)
end

local world = buildWorld(false)
check(workspace:FindFirstChild("AspiWorld") == world.root, "World root lives in Workspace")
check(world.decor and world.lootFolder and world.effects, "Room, Loot and Effects folders exist")
check((world.spawnPosition - Vector3.new(-52, 3, 46)).Magnitude < 0.01, "Spawn position unchanged for Main/contracts")
check((world.merchantPosition - Vector3.new(0, 2, 78)).Magnitude < 0.01, "Merchant position unchanged for nearMerchant()")

-- Geometry sanity: every part finite, positive, anchored, real material.
local parts = Mock.parts(world.root)
check(#parts >= 1200 and #parts <= 3200, "Part budget within range: " .. #parts)
local names = {}
for _, object in ipairs(parts) do
    local size, cf = object.Size, object.CFrame
    check(size.X > 0 and size.Y > 0 and size.Z > 0, "Positive size on " .. object.Name)
    check(Mock.finite(cf.Position.X) and Mock.finite(cf.Position.Y) and Mock.finite(cf.Position.Z), "Finite position on " .. object.Name)
    check(object.Anchored == true, "Anchored: " .. object.Name)
    check(typeof(object.Material) == "EnumItem", "Material enum on " .. object.Name)
    check(object.Transparency >= 0 and object.Transparency <= 1, "Transparency range on " .. object.Name)
    names[object.Name] = (names[object.Name] or 0) + 1
end
check(not names["Pad_GOU"] and not names["PadRim_GOU"] and not names["RugTrim_GOU"], "No loot pads or pad rims under the loot spots")
for _, needed in ipairs({"Floor_GOU", "Floor_JOU", "Floor_ATE", "Floor_SAL", "Floor_TRE", "Floor_COS", "Floor_VAU", "Floor_HALL", "Ceiling_GOU", "Ceiling_HALL", "Skylight_TRE", "SofaBase", "Fridge", "Stove", "BenchTop", "Hearth", "Column", "Pedestal", "TelescopeTube", "SafeDoor", "GoldBar", "Laser", "MerchantCounter", "MerchantInteraction", "SalesFace", "TrophiesFace", "RecordsFace", "ChampionStatueHead", "WallWestGlass", "DoorPost", "Baseboard_SAL", "Crown_COS", "LampBulb_JOU", "StarDot", "PlanetRing", "HallWest", "HallFrontSkin"}) do
    check(names[needed], "Expected geometry present: " .. needed)
end
check(names["ChampionStatueAuthored"] == nil, "Native bust is used when no DEC_STATUE is provided")

-- Spawn points: 30 per room, 20 in the vault, all inside their room, none in furniture.
local counts = {}
for _, point in ipairs(world.spawnPoints) do counts[point.sector] = (counts[point.sector] or 0) + 1 end
local BOUNDS = {GOU = {-80, -26, 0, 50}, JOU = {-26, 26, 0, 50}, ATE = {26, 80, 0, 50}, SAL = {-80, -26, -52, 0}, TRE = {-26, 26, -52, 0}, COS = {26, 80, -52, 0}, VAU = {-28, 28, -104, -52}}
for _, sector in ipairs(Catalog.Sectors) do
    local expected = sector.vault and 20 or 30
    check(counts[sector.id] == expected, sector.id .. " has " .. tostring(counts[sector.id]) .. " spawn points (expected " .. expected .. ")")
end
check(#world.spawnPoints == 200, "200 spawn points in total")
for _, point in ipairs(world.spawnPoints) do
    local b = BOUNDS[point.sector]
    local p = point.position
    check(p.X > b[1] + 3 and p.X < b[2] - 3 and p.Z > b[3] + 3 and p.Z < b[4] - 3, "Spawn inside room " .. point.sector)
    check(math.abs(p.Y - 0.7) < 0.001, "Spawn height 0.7")
    for _, box in ipairs(world.obstacles) do
        check(not (p.X > box[1] and p.X < box[3] and p.Z > box[2] and p.Z < box[4]), "Spawn point outside furniture footprints in " .. point.sector)
    end
end
for i = 1, #world.spawnPoints do
    for j = i + 1, #world.spawnPoints do
        local a, b = world.spawnPoints[i], world.spawnPoints[j]
        if a.sector == b.sector then check((a.position - b.position).Magnitude >= 3.5, "Spawn points keep their distance in " .. a.sector) end
    end
end
-- Doorway lanes stay free of furniture so every room is reachable.
local lanes = {
    {-30, 19, -22, 33}, {22, 19, 30, 33}, {-30, -33, -22, -19}, {22, -33, 30, -19},
    {-59, -4, -45, 4}, {-7, -4, 7, 4}, {45, -4, 59, 4}, {-7, -56, 7, -48}, {-11, 46, 11, 54},
}
for _, lane in ipairs(lanes) do
    for _, box in ipairs(world.obstacles) do
        local overlap = box[1] < lane[3] and box[3] > lane[1] and box[2] < lane[4] and box[4] > lane[2]
        check(not overlap, string.format("Doorway lane (%d,%d)-(%d,%d) free of furniture", lane[1], lane[2], lane[3], lane[4]))
    end
end
-- Furniture stays inside its room (no piece crosses a shared wall).
for _, box in ipairs(world.obstacles) do
    local inside = false
    for _, b in pairs(BOUNDS) do
        if box[1] >= b[1] - 0.5 and box[3] <= b[2] + 0.5 and box[2] >= b[3] - 0.5 and box[4] <= b[4] + 0.5 then inside = true end
    end
    if box[1] >= -34.5 and box[3] <= 34.5 and box[2] >= 49.5 and box[4] <= 96.5 then inside = true end
    check(inside, string.format("Furniture footprint (%.1f,%.1f)-(%.1f,%.1f) stays inside one room", box[1], box[2], box[3], box[4]))
end

-- Gates: one per gated room (TRE and COS have two doors), with level attributes.
local gates = {}
for _, object in ipairs(world.decor:GetChildren()) do
    if object:IsA("BasePart") and object:GetAttribute("GateLevel") then
        gates[#gates + 1] = object
        check(object:FindFirstChild("GateSign") and object.GateSign:FindFirstChild("GateLabel"), "Gate carries a sign the client can retitle")
    end
end
check(#gates == 8, "Eight level gates: " .. #gates)
local gateLevels = {}
for _, gate in ipairs(gates) do gateLevels[gate:GetAttribute("GateLevel")] = (gateLevels[gate:GetAttribute("GateLevel")] or 0) + 1 end
check(gateLevels[5] == 1 and gateLevels[10] == 1 and gateLevels[15] == 1 and gateLevels[20] == 2 and gateLevels[25] == 2 and gateLevels[28] == 1, "Gate levels match the sector levels")
local vaultGates = 0
for _, gate in ipairs(gates) do if gate:GetAttribute("GateVault") then vaultGates = vaultGates + 1 end end
check(vaultGates == 1, "Exactly one vault gate")
for _, gate in ipairs(gates) do check(gate.CanCollide == true and gate.CanQuery == false, "Gates collide server-side and do not block raycasts") end

-- Merchant prompt within reach of the merchant position.
local medallion = world.decor:FindFirstChild("MerchantInteraction")
check(medallion and medallion:FindFirstChild("MerchantPrompt") and medallion.MerchantPrompt:IsA("ProximityPrompt"), "Merchant proximity prompt exists")
check((medallion.Position - world.merchantPosition).Magnitude <= Config.MERCHANT_DISTANCE, "Prompt sits inside MERCHANT_DISTANCE")
check(world.decor:FindFirstChild("MadoAuthored"), "Authored Mado model is placed behind the counter")
check(world.decor:FindFirstChild("MerchantTrophy"), "Authored trophy placed on its plinth")

-- Boards render rows with avatars, names and compact scores, and clear again.
check(world.boards.Sales and world.boards.Trophies and world.boards.Records, "Three boards registered")
world:UpdateBoards({{name = "Alice", userId = 11, score = 12345}, {name = "Bob", userId = 12, score = 20}}, {{name = "Cara", userId = 13, score = 7}}, {})
check(world.boards.Sales.rows[1].name.Text == "Alice" and world.boards.Sales.rows[1].score.Text == "12.3k pièces", "Sales row 1 rendered: " .. world.boards.Sales.rows[1].score.Text)
check(world.boards.Sales.rows[1].avatar.Image == "rbxthumb://type=AvatarHeadShot&id=11&w=48&h=48", "Avatar headshot thumbnail for row 1")
check(world.boards.Sales.rows[2].name.Text == "Bob" and world.boards.Sales.rows[3].name.Text == "—", "Unused rows show a dash")
check(world.boards.Trophies.rows[1].score.Text == "7 trophées", "Trophies unit")
check(world.boards.Records.rows[1].name.Text == "—", "Empty records board")
check(world.championPlaque.Sign.Label.Text == "CHAMPION\nAlice", "Champion plaque names the top seller")
world:UpdateBoards({}, {}, {})
check(world.boards.Sales.rows[1].name.Text == "—" and world.championPlaque.Sign.Label.Text == "CHAMPION\n—", "Boards clear when nobody scored")
world:UpdateBoards(nil, nil, nil)

-- Lighting effects installed once.
local lighting = game:GetService("Lighting")
for _, name in ipairs({"AspiBloom", "AspiColor", "AspiSunRays", "AspiAtmosphere", "AspiSky"}) do check(lighting:FindFirstChild(name), "Lighting effect " .. name) end

-- Previews for the album.
local previews = game:GetService("ReplicatedStorage"):FindFirstChild("AspiPreviews")
check(previews and #previews:GetChildren() == #Catalog.ItemOrder, "One preview per catalogue item")

-- Loot: every item builds, sits on the floor, and carries its aura by tier.
local rarityCount = {}
for index, id in ipairs(Catalog.ItemOrder) do
    local item = Catalog.Items[id]
    local position = Vector3.new(index * 3, 0.7, 10)
    local model = world:CreateLoot(item, "L" .. id, position, {Slot = index})
    check(model.Parent == world.lootFolder and model.PrimaryPart and model.PrimaryPart.Name == "LootOrigin", "Loot model for " .. id)
    check((model:GetPivot().Position - position).Magnitude < 0.01, "Loot pivot at requested position for " .. id)
    check(model:GetAttribute("ItemId") == id and model:GetAttribute("RarityIndex") == item.rarityIndex and model:GetAttribute("Slot") == index, "Loot attributes for " .. id)
    local tier = item.rarityIndex
    rarityCount[tier] = (rarityCount[tier] or 0) + 1
    local function has(name) return model:FindFirstChild(name, true) ~= nil end
    local function hasClass(class)
        for _, object in ipairs(model:GetDescendants()) do if object.ClassName == class then return true end end
        return false
    end
    check(has("AuraRing") == (tier >= 2), "Ring only from uncommon: " .. id)
    check(has("AuraLight") == (tier >= 2), "Light only from uncommon: " .. id)
    check(has("AuraRune") == (tier >= 3), "Runes from rare: " .. id)
    check(has("AuraPillar") == (tier >= 4) and hasClass("BillboardGui") == (tier >= 4), "Pillar and label from epic: " .. id)
    check(has("AuraOrb") == (tier >= 5) and hasClass("Sparkles") == (tier >= 5), "Orbs and sparkles from legendary: " .. id)
    check(has("AuraHalo") == (tier >= 6), "Halo only for mythic: " .. id)
    -- Visible bottom rests near the floor (0.14) rather than floating.
    local low = math.huge
    for _, object in ipairs(Mock.parts(model)) do
        if object.Transparency < 1 and not object.Name:match("^Aura") and object.Name ~= "LootOrigin" then
            for _, corner in ipairs(Mock.partCorners(object)) do low = math.min(low, corner.Y) end
        end
    end
    check(low > -0.6 and low < 0.6, string.format("Loot %s bottom near the floor (%.2f)", id, low))
end
check(rarityCount[6] == 12 and rarityCount[1] == 10, "Catalogue tiers as expected (12 mythic, 10 common)")

-- Equipment for a test player across every chassis, with the aura attribute.
local player = Mock.addPlayer(101, "Tester")
local character = Mock.character("Tester", Vector3.new(-52, 3, 46))
player.Character = character
local seenTiers = {}
for _, level in ipairs({1, 5, 10, 15, 20, 25, 30}) do
    world:EquipVacuum(player, level, "COS_2_3", level >= 10 and (level >= 25 and "MOD_10" or "MOD_02") or nil, math.min(12, level))
    local assembly = character:FindFirstChild("AspiVacuum")
    check(assembly and assembly:FindFirstChild("Body") and assembly:FindFirstChild("Nozzle") and assembly:FindFirstChild("Bag") and assembly:FindFirstChild("HoseBack"), "Assembly complete at level " .. level)
    check(assembly:GetAttribute("Level") == level and type(assembly:GetAttribute("ChassisId")) == "string", "Assembly attributes at level " .. level)
    local tier = assembly:GetAttribute("AuraTier")
    check(type(tier) == "number" and tier >= 1 and tier <= 7, "AuraTier set at level " .. level)
    check(type(assembly:GetAttribute("AuraColor")) == "string" and #assembly:GetAttribute("AuraColor") == 6, "AuraColor hex set")
    seenTiers[tier] = true
    for _, object in ipairs(Mock.parts(assembly)) do
        check(object.Anchored == false and object.Massless == true and object.CanCollide == false, "Equipment parts are welded, massless, non-colliding")
        check(object:FindFirstChild("AspiVisualWeld") ~= nil, "Weld on " .. object.Name)
    end
    check(#character:GetChildren() > 0 and character:FindFirstChild("AspiVacuum") == assembly, "Single assembly replaces the previous one")
end
check(seenTiers[1] and seenTiers[7], "Aura tiers span the first and last chassis")
world:Blow(Vector3.new(0, 3, 0), Vector3.new(0, 0, -1))
check(world.effects:FindFirstChild("BlowPuff"), "Blow puff created")
world:Say(player, "Salut !")
check(character.Head:FindFirstChild("AspiBubble"), "Chat bubble created above the head")
Mock.advance(6)
check(character.Head:FindFirstChild("AspiBubble") == nil, "Chat bubble expires")

-- Rebuild with an imported statue: authored model wins, native bust removed.
local second = buildWorld(true)
check(workspace:FindFirstChild("AspiWorld") == second.root and world.root.Parent == nil, "Rebuilding replaces the previous world")
local partsNow = Mock.parts(second.root)
local authored, native = false, false
for _, object in ipairs(partsNow) do
    if object.Name == "Bust" then authored = true end
    if object.Name == "ChampionStatueHead" then native = true end
end
check(authored and not native, "Imported DEC_STATUE replaces the native bust on the plinth")
local statue = second.decor:FindFirstChild("ChampionStatueAuthored")
local _, size = statue:GetBoundingBox()
check(math.abs(math.max(size.X, size.Y, size.Z) - 6.5) < 0.2, "Imported statue normalised to 6.5 studs")
local low = math.huge
for _, corner in ipairs(Mock.partCorners(statue.Bust)) do low = math.min(low, corner.Y) end
check(math.abs(low - 3.8) < 0.05, "Imported statue stands on the plinth cap (" .. tostring(low) .. ")")
second:Destroy()
check(workspace:FindFirstChild("AspiWorld") == nil, "Destroy removes the world")
print("PASS: " .. checks .. " World.lua v4 checks under the engine adapter; rendering, physics and Studio remain untested.")
