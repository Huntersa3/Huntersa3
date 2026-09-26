-- lua5.4 tools/export_room.lua
-- Builds the real World.lua under the engine adapter and writes every visible
-- part (shape, size, rotation matrix, colour, material) to art/room_geometry.json
-- for tools/render_room.py. Loot samples are added on their spawn points so
-- the preview shows objects lying on the floor. Not a Studio capture.
package.path = "tests/?.lua;" .. package.path
local Mock = require("roblox_mock")
local Catalog = dofile("src/shared/Catalog.lua")
local Config = dofile("src/shared/Config.lua")
local server = Instance.new("Folder"); server.Name = "AspiServer"; server.Parent = game:GetService("ServerScriptService")
local worldModule = Mock.module(server, "World", "src/server/World.lua")
Mock.module(server, "AssetManifest", "src/server/AssetManifest.lua")
require(Mock.module(server, "AssetFactory", "src/server/AssetFactory.lua")).Install()
local World = require(worldModule)
local world = World.Build(Catalog, Config)
-- Populate roughly like the live server: 16 objects per room, 8 in the vault.
local rng = Random.new(7)
local pools = {}
for _, sector in ipairs(Catalog.Sectors) do
    pools[sector.id] = {}
    for _, id in ipairs(Catalog.ItemOrder) do
        local item = Catalog.Items[id]
        if item.sector == sector.id or (sector.vault and item.rarityIndex >= 3) then pools[sector.id][#pools[sector.id] + 1] = id end
    end
end
local used = {}
for _, sector in ipairs(Catalog.Sectors) do
    local wanted = sector.vault and 8 or 16
    local placed = 0
    for index, point in ipairs(world.spawnPoints) do
        if placed >= wanted then break end
        if point.sector == sector.id and rng:NextNumber() < 0.6 then
            local pool = pools[sector.id]
            local id = pool[rng:NextInteger(1, #pool)]
            world:CreateLoot(Catalog.Items[id], "P" .. index, point.position, {Slot = index})
            placed = placed + 1
        end
    end
end
local player = Mock.addPlayer(1, "Yadso")
local character = Mock.character("Yadso", Vector3.new(-40, 3, 30))
player.Character = character
world:EquipVacuum(player, 12, "COS_2_3", "MOD_02", 4)
local export = {parts = Mock.exportParts(world.root), spawnPoints = {}, obstacles = world.obstacles}
for _, point in ipairs(world.spawnPoints) do export.spawnPoints[#export.spawnPoints + 1] = {point.position.X, point.position.Y, point.position.Z, point.sector} end
local file = assert(io.open("art/room_geometry.json", "w"))
file:write(Mock.json(export))
file:close()
print("Exported " .. #export.parts .. " parts and " .. #export.spawnPoints .. " spawn points to art/room_geometry.json")
