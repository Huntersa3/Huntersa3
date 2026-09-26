-- Syntax portability gate; this is not a Roblox runtime execution.
local files = {
    "src/shared/Catalog.lua",
    "src/shared/Config.lua",
    "src/shared/Core.lua",
    "src/shared/ProductConfig.lua",
    "src/server/AssetFactory.lua",
    "src/server/AssetManifest.lua",
    "src/server/Commerce.lua",
    "src/server/Contracts.lua",
    "src/server/Duels.lua",
    "src/server/Market.lua",
    "src/server/Main.server.lua",
    "src/server/ProfileStore.lua",
    "src/server/Rankings.lua",
    "src/server/ReleaseChecks.lua",
    "src/server/World.lua",
    "src/client/Main.client.lua",
    "src/client/Auras.lua",
}
for _, path in ipairs(files) do local chunk, err = loadfile(path); assert(chunk, path .. ": " .. tostring(err)) end
print("PASS: 17 source scripts parse; engine execution remains a Studio gate")
