-- texlua tests/runtime_smoke_spec.lua
-- Executes the ACTUAL Main.server.lua with actual Core/ProfileStore/Contracts/
-- Rankings/Commerce. Roblox signals, scheduling, vectors and World geometry are
-- deterministic adapters. This is an integration smoke test, NOT Studio, physics,
-- rendering, network replication, datastore connectivity, or receipt validation.
local clock, checks, tasks = 0, 0, {}
os.clock = function() return clock end
local function check(value, message) assert(value, message); checks = checks + 1 end
local function signal()
    local self = { callbacks = {} }
    function self:Connect(fn)
        self.callbacks[#self.callbacks + 1] = fn
        return { Disconnect = function() end }
    end
    function self:Fire(...) for _, callback in ipairs(self.callbacks) do callback(...) end end
    return self
end
task = {}
function task.spawn(callback, ...)
    local args = { ... }
    local co = coroutine.create(function() callback(table.unpack(args)) end)
    tasks[#tasks + 1] = { co = co, at = clock }
    return co
end
task.defer = task.spawn
function task.wait(seconds) return coroutine.yield(seconds or 0.03) end
function task.cancel(co)
    for index = #tasks, 1, -1 do if tasks[index].co == co then table.remove(tasks, index) end end
end
local function drain()
    local guard = 0
    while true do
        local index
        for i, entry in ipairs(tasks) do if entry.at <= clock then index = i; break end end
        if not index then break end
        guard = guard + 1; assert(guard < 10000, "Scheduler did not settle")
        local entry = table.remove(tasks, index)
        local ok, delay = coroutine.resume(entry.co)
        assert(ok, delay)
        if coroutine.status(entry.co) ~= "dead" then
            entry.at = clock + math.max(0.001, tonumber(delay) or 0.03)
            tasks[#tasks + 1] = entry
        end
    end
end
local V = {}
V.__index = function(v, key)
    if key == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end
    if key == "Unit" then local m = v.Magnitude; return m > 0 and Vector3.new(v.X / m, v.Y / m, v.Z / m) or Vector3.zero end
    if key == "Dot" then return function(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end end
end
V.__add = function(a, b) return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, b)
    if type(a) == "number" then return Vector3.new(a * b.X, a * b.Y, a * b.Z) end
    return Vector3.new(a.X * b, a.Y * b, a.Z * b)
end
Vector3 = { new = function(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end }
Vector3.zero = Vector3.new()
local CF = {}
CF.__index = function(cf, key)
    if key == "Rotation" then return setmetatable({ Position = Vector3.zero, LookVector = cf.LookVector }, CF) end
end
CF.__mul = function(a, b) return setmetatable({ Position = a.Position + b.Position, LookVector = b.LookVector }, CF) end
CFrame = { new = function(x, y, z)
    return setmetatable({ Position = type(x) == "table" and x or Vector3.new(x, y, z), LookVector = Vector3.new(0, 0, -1) }, CF)
end }
function CFrame.lookAt(position, target) return setmetatable({ Position = position, LookVector = (target - position).Unit }, CF) end
function CFrame.Angles() return CFrame.new() end
Color3 = { fromRGB = function(...) return { ... } end, new = function(...) return { ... } end }
UDim2 = { fromOffset = function(...) return { ... } end, fromScale = function(...) return { ... } end }
UDim = { new = function(...) return { ... } end }
Enum = setmetatable({}, { __index = function(t, key)
    local v = setmetatable({}, { __index = function(_, item) return key .. "." .. item end })
    rawset(t, key, v); return v
end })
RaycastParams = { new = function() return {} end }
Random = { new = function()
    local seed = 91823
    local function number() seed = (seed * 48271) % 2147483647; return seed / 2147483647 end
    return { NextNumber = function() return number() end,
        NextInteger = function(_, low, high) return low + math.floor(number() * (high - low + 1)) end }
end }
local methods = {}
local objectMT = {
    __index = function(self, key) return self._properties[key] or methods[key] end,
    __newindex = function(self, key, value)
        if key == "Parent" then
            local old = self._properties.Parent
            if old then for index = #old._children, 1, -1 do if old._children[index] == self then table.remove(old._children, index) end end end
            if value then value._children[#value._children + 1] = self end
        elseif key == "CFrame" then self._properties.Position = value.Position
        elseif key == "Position" then
            local cf = self._properties.CFrame
            self._properties.CFrame = CFrame.new(value)
            if cf then self._properties.CFrame.LookVector = cf.LookVector end
        end
        self._properties[key] = value
    end,
}
Instance = { new = function(class)
    local object = setmetatable({ _properties = { ClassName = class, Name = class }, _children = {}, _attributes = {} }, objectMT)
    if class == "RemoteEvent" then object.OnServerEvent = signal(); object.fired = {} end
    if class == "Player" then object.CharacterAdded = signal() end
    if class == "Humanoid" then object.Died = signal() end
    if class == "ProximityPrompt" then object.Triggered = signal() end
    return object
end }
function methods:IsA(class) return self.ClassName == class or (class == "BasePart" and self.ClassName == "Part") end
function methods:GetChildren() local out = {}; for _, child in ipairs(self._children) do out[#out + 1] = child end; return out end
function methods:FindFirstChild(name, recursive)
    for _, child in ipairs(self._children) do if child.Name == name then return child end end
    if recursive then for _, child in ipairs(self._children) do local found = child:FindFirstChild(name, true); if found then return found end end end
end
function methods:WaitForChild(name) return assert(self:FindFirstChild(name), "Missing mock child: " .. name) end
function methods:FindFirstChildOfClass(class) for _, child in ipairs(self._children) do if child:IsA(class) then return child end end end
function methods:SetAttribute(key, value) self._attributes[key] = value end
function methods:GetAttribute(key) return self._attributes[key] end
function methods:Destroy() self.Parent = nil; self.destroyed = true end
function methods:FireClient(player, value) self.fired[#self.fired + 1] = { player = player, value = value }; player.lastRemote = player.lastRemote or {}; player.lastRemote[self.Name] = value end
function methods:FireAllClients(value) self.fired[#self.fired + 1] = { value = value } end
function methods:PivotTo(cf) self:WaitForChild("HumanoidRootPart").CFrame = cf end
function methods:Kick(reason) self.kickReason = reason end

local players, replicated = Instance.new("Players"), Instance.new("ReplicatedStorage")
players.PlayerAdded, players.PlayerRemoving = signal(), signal()
function players:GetPlayers() local list = {}; for _, p in ipairs(self._children) do if p:IsA("Player") then list[#list + 1] = p end end; return list end
function players:GetPlayerByUserId(id) for _, p in ipairs(self:GetPlayers()) do if p.UserId == id then return p end end end
workspace = Instance.new("Workspace")
function workspace:GetServerTimeNow() return 1000000 + clock end
function workspace:Raycast() return nil end
local runService = { Heartbeat = signal(), IsStudio = function() return true end }
local httpSequence = 0
local services = { Players = players, ReplicatedStorage = replicated, RunService = runService, Workspace = workspace,
    HttpService = { GenerateGUID = function() httpSequence = httpSequence + 1; return "runtime-" .. httpSequence end },
    MarketplaceService = { PromptProductPurchaseFinished = signal() },
}
local closeCallback
game = { GetService = function(_, name) return assert(services[name], "Unexpected service: " .. name) end,
    BindToClose = function(_, fn) closeCallback = fn end }
warn = function() end
local function folder(parent, name) local f = Instance.new("Folder"); f.Name, f.Parent = name, parent; return f end
local shared = folder(replicated, "AspiShared")
local server = folder(nil, "AspiServer")
script = { Parent = server }
local modules = {}
local function module(parent, name, value) local token = folder(parent, name); modules[token] = value end
local Catalog, Config = dofile("src/shared/Catalog.lua"), dofile("src/shared/Config.lua")
local Core = dofile("src/shared/Core.lua")
local ProductConfig = dofile("src/shared/ProductConfig.lua")
module(shared, "Catalog", Catalog); module(shared, "Config", Config); module(shared, "Core", Core); module(shared, "ProductConfig", ProductConfig)
local actualStore = dofile("src/server/ProfileStore.lua")
local store
module(server, "ProfileStore", { new = function(config, core)
    store = actualStore.new(config, core, { isStudio = true, autoStart = false,
        now = function() return math.floor(1000000 + clock) end, monotonic = function() return clock end,
        spawn = task.spawn, wait = task.wait, guid = function() return "runtime-session" end, warn = warn })
    return store
end })
local actualContracts = dofile("src/server/Contracts.lua")
local contracts
module(server, "Contracts", { new = function(...)
    contracts = actualContracts.new(...)
    return contracts
end })
module(server, "Rankings", dofile("src/server/Rankings.lua"))
local actualDuels = dofile("src/server/Duels.lua")
local duels
module(server, "Duels", { new = function(...)
    duels = actualDuels.new(...)
    return duels
end })
module(server, "Commerce", dofile("src/server/Commerce.lua"))
module(server, "Market", dofile("src/server/Market.lua"))
module(server, "AssetFactory", { Install = function() end })
module(server, "ReleaseChecks", { Run = function() end })
local world
module(server, "World", { Build = function(catalog)
    world = { root = folder(workspace, "AspiWorld"), merchantPosition = Vector3.new(0, 3, 78),
        spawnPosition = Vector3.new(-50, 3, 44), spawnPoints = {}, gear = {} }
    world.lootFolder = folder(world.root, "Loot")
    for _, sector in ipairs(catalog.Sectors) do
        for col = 1, 6 do for row = 1, 5 do
            world.spawnPoints[#world.spawnPoints + 1] = { sector = sector.id, position = Vector3.new(sector.x - 18 + (col - 1) * 7.2, 0.7, sector.z - 13 + (row - 1) * 7) }
        end end
    end
    function world:CreateLoot(item, id, position, attributes)
        local model = Instance.new("Model"); model.Name, model.Parent = id, self.lootFolder
        local base = Instance.new("Part"); base.CFrame, base.Parent = CFrame.new(position), model
        model.PrimaryPart = base
        for key, value in pairs(attributes) do model:SetAttribute(key, value) end
        model:SetAttribute("ItemId", item.id); model:SetAttribute("InstanceId", id)
        return model
    end
    function world:EquipVacuum(player, level) self.gear[player.UserId] = level end
    function world:Blow() end
    function world:Say(player, text) self.lastSay = { player = player, text = text } end
    function world:UpdateBoards(sales, trophies, records) self.boards = { sales = sales, trophies = trophies, records = records } end
    return world
end })
local luaRequire = require
require = function(token) return modules[token] or luaRequire(token) end
dofile("src/server/Main.server.lua")
drain()
check(workspace:GetAttribute("AspiServerVersion") == Config.VERSION, "Actual Main initializes and announces its version")
local remotes = replicated:WaitForChild("AspiRemotes")
local request = remotes:WaitForChild("Request")
local function tick(seconds)
    clock = clock + seconds
    runService.Heartbeat:Fire(seconds)
    drain()
end
local function send(player, action, payload) request.OnServerEvent:Fire(player, action, payload); drain() end
local player = Instance.new("Player"); player.UserId, player.DisplayName = 101, "SmokePlayer"
local character = Instance.new("Model")
local root = Instance.new("Part"); root.Name, root.CFrame, root.Parent = "HumanoidRootPart", CFrame.new(0, 3, 0), character
local humanoid = Instance.new("Humanoid"); humanoid.Health, humanoid.RigType, humanoid.Parent = 100, Enum.HumanoidRigType.R15, character
local torso = Instance.new("Part"); torso.Name, torso.Parent = "UpperTorso", character
player.Character, player.Parent = character, players
players.PlayerAdded:Fire(player); drain()
check(store:Get(player) and store:Get(player).level == 1 and not player.kickReason, "Actual join pipeline loads a level-one profile")
check((root.Position - world.spawnPosition).Magnitude == 0, "Character startup places player at the tutorial encounter")
check(player.lastRemote.State.commerce.enabled == false and player.lastRemote.State.rankings.mode == "SESSION", "State integrates explicit Studio commerce/ranking modes")
local stateRemote = remotes:WaitForChild("State")
local beforeUnknownSpam = #stateRemote.fired
for index = 1, 25 do send(player, "Unknown_" .. index, {}) end
send(player, "Hello")
check(#stateRemote.fired == beforeUnknownSpam + 1, "Unknown action spam neither drains the token budget nor blocks the next valid Hello")
for _ = 1, 15 do tick(0.1) end
root.CFrame = CFrame.new(-50, 3, 41.5)
for _ = 1, 25 do tick(0.1) end
check(#store:Get(player).bag >= 1, "Actual Heartbeat suction captures server-owned tutorial loot")
local collected = store:Get(player).totalCollected
send(player, "Collect", { itemId = "OBJ_M01", value = 10000000 })
check(store:Get(player).totalCollected == collected, "Client-supplied Collect/reward payload is ignored")
send(player, "Upgrade")
check(store:Get(player).level == 1, "Upgrade remote cannot bypass merchant distance")

local function moveTo(position, speed)
    local distance = (position - root.Position).Magnitude
    while distance > 0.1 do
        local direction = (position - root.Position).Unit
        root.CFrame = CFrame.lookAt(root.Position + direction * math.min(distance, (speed or 12) * 0.1), position)
        tick(0.1)
        distance = (position - root.Position).Magnitude
    end
end
moveTo(Vector3.new(0, 3, 78))
send(player, "Sell")
check(#store:Get(player).bag == 0 and store:Get(player).firstSale and store:Get(player).packs == 1, "Actual Sell path grants first-sale bonus and one earned pack")
check(store:Update(player, function(profile) profile.coins = profile.coins + 100; return true, {} end, true), "Controlled test funding uses the actual transactional store")
tick(0.4); send(player, "Upgrade")
check(store:Get(player).level == 2 and world.gear[player.UserId] == 2, "Actual merchant Upgrade updates persistent stats and equipped body")
tick(0.4); send(player, "StartContract")
check(contracts:Active(player) and player.lastRemote.State.level == 6, "Actual request enters a fixed-equipment contract")
check(player.lastRemote.State.personalLevel == 2, "Contract overlay preserves the personal progression level")
local legalPosition = root.Position
tick(0.4)
root.CFrame = CFrame.new(root.Position.X + 8, 3, 126)
send(player, "StartContract") -- Already active: must NOT reset the motion baseline.
tick(0.1)
check((root.Position - legalPosition).Magnitude < 0.01, "Rejected StartContract cannot reset anti-teleport validation")
for _ = 1, 22 do tick(0.1) end
local longStep = root.Position + Vector3.new(0, 0, -16)
root.CFrame = CFrame.new(longStep); tick(1)
check((root.Position - longStep).Magnitude < 0.01, "Legal movement over a one-second Heartbeat gap is accepted")
local record = store._records[tostring(player.UserId)]
record.busy = true
local startBusy = root.Position
for _ = 1, 12 do root.CFrame = CFrame.new(root.Position + Vector3.new(0.5, 0, 0)); tick(0.1) end
record.busy = false
tick(0.1)
check((root.Position - (startBusy + Vector3.new(6, 0, 0))).Magnitude < 0.01, "Legal movement during a busy save does not rubberband when readiness returns")

local iterations = 0
while contracts:Active(player) do
    iterations = iterations + 1; assert(iterations < 1000, "Contract timer failed to terminate")
    local target
    if contracts:GetBagVolume(player) >= 27 then
        target = Vector3.new(contracts.rounds[player.UserId].lane.x, 3, 164)
    else
        local nearest = math.huge
        for _, item in ipairs(world.lootFolder:GetChildren()) do
            if item:GetAttribute("ContractUserId") == player.UserId then
                local position = item.PrimaryPart.Position
                local at = Vector3.new(position.X, 3, position.Z)
                local distance = (at - root.Position).Magnitude
                if distance < nearest then nearest, target = distance, at end
            end
        end
    end
    if target then
        local difference = target - root.Position
        local position = difference.Magnitude > 0.1 and root.Position + difference.Unit * math.min(1.2, difference.Magnitude) or root.Position
        root.CFrame = CFrame.lookAt(position, target + Vector3.new(0, 0, -0.01))
    end
    tick(0.1)
end
drain(); tick(1)
local profile = store:Get(player)
check(profile.contractsCompleted == 1 and profile.bestContractScore >= 120, "Full actual Main loop completes, qualifies and durably records a contract")
check(profile.vouchers == 1 and #profile.bag == 0, "Contract rewards do not leak temporary loot into exploration inventory")
check(world.gear[player.UserId] == 2 and (root.Position - Vector3.new(0, 3, 78)).Magnitude < 0.11, "Contract finish restores personal gear and original location")
check(player.lastRemote.State.rankings.entries[1].score == profile.bestContractScore, "Saved contract best reaches the integrated rankings snapshot")
check(player.lastRemote.State.contractLeaderboard.entries[1].verified == true, "Completed server result is marked verified only after save")

-- Rivalry: stealing blows and 1v1 duels through the actual Main request pipeline.
local rival = Instance.new("Player"); rival.UserId, rival.DisplayName = 202, "Rival"
local rivalCharacter = Instance.new("Model")
local rivalRoot = Instance.new("Part"); rivalRoot.Name, rivalRoot.CFrame, rivalRoot.Parent = "HumanoidRootPart", CFrame.new(0, 3, 0), rivalCharacter
local rivalHumanoid = Instance.new("Humanoid"); rivalHumanoid.Health, rivalHumanoid.RigType, rivalHumanoid.Parent = 100, Enum.HumanoidRigType.R15, rivalCharacter
local rivalTorso = Instance.new("Part"); rivalTorso.Name, rivalTorso.Parent = "UpperTorso", rivalCharacter
rival.Character, rival.Parent = rivalCharacter, players
players.PlayerAdded:Fire(rival); drain(); tick(0.2)
check(store:Get(rival) and store:Get(rival).level == 1, "Second player joins with a fresh profile")
moveTo(Vector3.new(-40, 3, 30))
check(store:Update(player, function(profile)
    for index = 1, 5 do table.insert(profile.bag, { id = "steal-" .. index, itemId = "OBJ_C01", value = 1, volume = 1 }) end
    return true, {}
end, true), "Controlled funding fills the victim bag")
send(player, "SetSuction", { enabled = false }); tick(0.2)
local function walk(root, position, speed)
    local distance = (position - root.Position).Magnitude
    while distance > 0.1 do
        local direction = (position - root.Position).Unit
        root.CFrame = CFrame.lookAt(root.Position + direction * math.min(distance, (speed or 12) * 0.1), position)
        tick(0.1)
        distance = (position - root.Position).Magnitude
    end
end
walk(rivalRoot, Vector3.new(-40, 3, 34))
rivalRoot.CFrame = CFrame.lookAt(rivalRoot.Position, root.Position); tick(0.2)
local function droppedCount()
    local n = 0
    for _, model in ipairs(world.lootFolder:GetChildren()) do if model:GetAttribute("Dropped") then n = n + 1 end end
    return n
end
send(rival, "Blow"); tick(0.2)
check(#store:Get(player).bag == 2, "A blow aimed at a loaded player knocks three unpaid objects out of the bag")
check(droppedCount() == 3, "Dropped objects return to the floor as free loot")
check(player.lastRemote.State.shieldUntil > workspace:GetServerTimeNow(), "The victim receives a shield")
tick(9); send(rival, "Blow"); tick(0.2)
check(#store:Get(player).bag == 2, "The shield blocks a second steal")
tick(4); send(player, "SetPeaceful", { enabled = true }); tick(0.2)
check(store:Get(player).peaceful == true, "Peaceful mode is persisted in the profile")
send(rival, "Blow"); tick(0.2)
check(#store:Get(player).bag == 2, "Peaceful players cannot be robbed")
send(player, "SetPeaceful", { enabled = false }); tick(0.2)
send(player, "SetSuction", { enabled = true }); tick(0.2)
send(player, "DuelInvite", { userId = 202 }); tick(0.1)
check(rival.lastRemote.Feedback and rival.lastRemote.Feedback.kind == "DuelInvite", "Duel invitation reaches the target")
check(player.lastRemote.State.duel.sentTo == "Rival", "Inviter sees the pending invitation")
send(rival, "DuelAccept", { userId = 101 }); tick(0.1)
check(duels:Active(player) and duels:Active(rival) and player.lastRemote.State.duel.active, "Accepting starts a shared duel round")
send(rival, "DuelInvite", { userId = 101 })
check(rival.lastRemote.Feedback.kind == "Error", "A running duel refuses a new invitation")
local target
for _, model in ipairs(world.lootFolder:GetChildren()) do
    if model:GetAttribute("Dropped") then target = model.PrimaryPart.Position; break end
end
check(target ~= nil, "Dropped loot is tagged for the client")
walk(root, Vector3.new(target.X, 3, target.Z + 2.2)); for _ = 1, 20 do tick(0.1) end
check(player.lastRemote.State.duel.myScore >= 1, "Collected value scores in the duel")
for _ = 1, 620 do tick(0.1) end
drain(); tick(0.5)
check(not duels:Active(player) and store:Get(player).trophies == 1 and store:Get(player).duelsWon == 1, "The higher score wins one trophy after the duel timer")
check(store:Get(rival).duelsPlayed == 1 and store:Get(rival).trophies == 0, "The loser keeps loot and gains no trophy")
check(player.lastRemote.State.duelRankings.entries[1].userId == 101, "Trophies reach the duel ranking projection")
check(world.boards and world.boards.sales[1] ~= nil, "Server refreshes the physical leaderboards")

-- v3: bags, missions, market, quick chat, vault.
send(player, "Say", { index = 1 }); tick(0.1)
check(world.lastSay and world.lastSay.text == Config.QUICK_CHAT[1], "Quick chat shows a preset bubble through the world")
check(store:Update(player, function(profile) profile.coins = profile.coins + 500; return true, {} end, true), "Fund coins")
moveTo(Vector3.new(0, 3, 78)); tick(0.3)
local bagBefore = store:Get(player).bagLevel
send(player, "UpgradeBag"); tick(0.3)
check(store:Get(player).bagLevel == bagBefore + 1 and player.lastRemote.State.capacity == 26, "Bag upgrades independently at Mado")
check(store:Get(player).level == 2, "Bag upgrade leaves the vacuum level alone")
check(type(player.lastRemote.State.quests) == "table" and #player.lastRemote.State.quests == 3, "Three daily missions are exposed")
local quest = player.lastRemote.State.quests[1]
check(store:Update(player, function(profile) profile.quests.progress[quest.id] = quest.target; return true, {} end, true), "Force mission progress")
local coinsBefore = store:Get(player).coins
send(player, "ClaimQuest", { id = quest.id }); tick(0.3)
check(store:Get(player).coins == coinsBefore + quest.coins, "Claiming a finished mission pays its coins")
send(player, "ClaimQuest", { id = quest.id }); tick(0.2)
check(store:Get(player).coins == coinsBefore + quest.coins, "A mission pays once")
check(store:Update(player, function(profile)
    table.insert(profile.bag, { id = "market-item-1", itemId = "OBJ_C01", value = 1, volume = 1 })
    return true, {}
end, true), "Seed a bag object for the market")
send(player, "MarketList", { id = "market-item-1", price = 25 }); tick(0.3)
check(#player.lastRemote.State.market.listings == 1 and player.lastRemote.State.market.listings[1].mine == true, "Listing appears in the market")
local listingId = player.lastRemote.State.market.listings[1].id
local sellerBag = #store:Get(player).bag
check(store:Update(rival, function(profile) profile.coins = 100; return true, {} end, true), "Fund the buyer")
send(rival, "MarketCancel", { id = listingId }); tick(0.2)
check(store:Get(player).coins == coinsBefore + quest.coins, "Only the seller can cancel")
send(rival, "MarketBuy", { id = listingId }); tick(0.3)
check(store:Get(rival).coins == 75 and #store:Get(rival).bag >= 1, "Buyer pays and receives the object")
check(store:Get(player).coins == coinsBefore + quest.coins + 25, "Seller receives the coins")
check(#store:Get(player).bag == sellerBag, "Escrow object never returns to the seller after a sale")
check(#player.lastRemote.State.market.listings == 0, "Sold listing disappears")
send(player, "SetSuction", { enabled = true }); tick(0.2)
moveTo(Vector3.new(0, 3, -60), 16); tick(0.5)
local vaultLoot, vaultDistance = nil, math.huge
for _, model in ipairs(world.lootFolder:GetChildren()) do
    if model:GetAttribute("Vault") then
        local d = (model.PrimaryPart.Position - root.Position).Magnitude
        if d < vaultDistance then vaultLoot, vaultDistance = model, d end
    end
end
check(vaultLoot ~= nil, "Vault loot spawns in the vault room")
local vaultPosition = vaultLoot.PrimaryPart.Position
moveTo(Vector3.new(vaultPosition.X, 3, vaultPosition.Z + 2.2), 16); for _ = 1, 20 do tick(0.1) end
check(vaultLoot.Parent ~= nil and (vaultLoot:GetAttribute("ClaimedBy") or 0) == 0, "Without the pass, vault loot cannot be aspirated")
check(store:Update(player, function(profile) profile.vaultPass = true; return true, {} end, true), "Grant the vault pass")
for _ = 1, 40 do tick(0.1) end
check(vaultLoot.Parent == nil, "With the pass, the vault object is aspirated despite the level gate")
check(player.lastRemote.State.captureSlots >= 1, "Capture slots are reported")
players.PlayerRemoving:Fire(rival); rival.Parent = nil; drain(); tick(0.1)
players.PlayerRemoving:Fire(player); player.Parent = nil; drain(); tick(0.1)
check(not store:Get(player) and not contracts.rounds[player.UserId], "PlayerRemoving releases profile and contract state")
for _, model in ipairs(world.lootFolder:GetChildren()) do
    check(model:GetAttribute("OwnerUserId") ~= player.UserId, "Disconnect removes all player-owned world loot")
end
closeCallback(); drain()
print("PASS: " .. checks .. " actual-Main integration smoke checks (incl. duels/steal) with engine/World adapters; no Studio/physics/live-API claim.")
