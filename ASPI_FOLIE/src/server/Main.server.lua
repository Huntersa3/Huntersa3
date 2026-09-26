-- ASPI FOLIE: authoritative runtime. No client supplies a reward or item value.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local shared = ReplicatedStorage:WaitForChild("AspiShared")
local Catalog = require(shared:WaitForChild("Catalog"))
local Config = require(shared:WaitForChild("Config"))
local core = require(shared:WaitForChild("Core")).new(Catalog)
local World = require(script.Parent:WaitForChild("World"))
local ProfileStore = require(script.Parent:WaitForChild("ProfileStore"))
local Contracts = require(script.Parent:WaitForChild("Contracts"))
local Commerce = require(script.Parent:WaitForChild("Commerce"))
local ProductConfig = require(shared:WaitForChild("ProductConfig"))
local Rankings = require(script.Parent:WaitForChild("Rankings"))
local Duels = require(script.Parent:WaitForChild("Duels"))
local Market = require(script.Parent:WaitForChild("Market"))
local AssetFactory = require(script.Parent:WaitForChild("AssetFactory"))
local ReleaseChecks = require(script.Parent:WaitForChild("ReleaseChecks"))
AssetFactory.Install()
local editReview = workspace:FindFirstChild("AspiArtReview")
if editReview then editReview:Destroy() end

local remotes = ReplicatedStorage:FindFirstChild("AspiRemotes")
if not remotes then
    remotes = Instance.new("Folder")
    remotes.Name = "AspiRemotes"
    remotes.Parent = ReplicatedStorage
end
local function remote(name)
    local object = remotes:FindFirstChild(name)
    if not object then
        object = Instance.new("RemoteEvent")
        object.Name = name
        object.Parent = remotes
    end
    assert(object:IsA("RemoteEvent"), "Invalid remote " .. name)
    return object
end
local Request, State, Feedback, Effect = remote("Request"), remote("State"), remote("Feedback"), remote("Effect")
local world = World.Build(Catalog, Config)
local store = ProfileStore.new(Config, core)
local rankings = Rankings.new(Config)
-- Trophy projection shares the ranking engine with a separate ordered store.
local duelRankings = Rankings.new(setmetatable({
    RANKINGS_DATASTORE_NAME = Config.DUEL_RANKINGS_DATASTORE_NAME or "AspiFolie_Trophies_v1",
    STUDIO_RANKINGS_DATASTORE_NAME = Config.STUDIO_DUEL_RANKINGS_DATASTORE_NAME or "AspiFolie_Trophies_Development_v1",
}, {__index = Config}))
local rng = Random.new()
local loot, occupied, captures, enabled, loaded = {}, {}, {}, {}, {}
local rates, lastBlow, motion, shields = {}, {}, {}, {}
local shuttingDown = false
local event = {name = "", active = false, endsAt = 0}
local nextEvent = workspace:GetServerTimeNow() + Config.EVENT_INTERVAL
local contracts, commerce, duels, market
local lastSay = {}
local questRefreshAt = {}
local function dayIndex() return math.floor(os.time() / 86400) end
local function vaultAllowed(player)
    local profile = store:Get(player)
    return profile ~= nil and (profile.vaultPass == true or (profile.level or 1) >= (Config.VAULT_MIN_LEVEL or 28))
end
local function captureSlots(stats)
    return math.max(1, math.min(Config.CAPTURE_MAX_SLOTS or 4, 1 + math.floor((stats.power or 10) / (Config.CAPTURE_SLOT_POWER or 45))))
end

local function now() return workspace:GetServerTimeNow() end
local function live(player) return player and player.Parent == Players end
local function feedback(player, data)
    if live(player) then Feedback:FireClient(player, data) end
end
local function message(player, text, kind)
    feedback(player, {kind = kind or "Info", message = text})
end
local function body(player)
    local character = player.Character
    if not character then return nil end
    local root = character:FindFirstChild("HumanoidRootPart")
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not root or not humanoid or humanoid.Health <= 0 then return nil end
    return root, humanoid
end
local function flat(vector) return Vector3.new(vector.X, 0, vector.Z) end
local function nearMerchant(player)
    local root = body(player)
    return root and (root.Position - world.merchantPosition).Magnitude <= Config.MERCHANT_DISTANCE or false
end
local function activeStats(player)
    if contracts and contracts:Active(player) then return contracts:Stats(player) end
    local profile = store:Get(player)
    return profile and core.stats(profile) or nil
end
local function sendState(player)
    if not live(player) then return end
    local profile = store:Get(player)
    if not profile then return end
    local data = core.snapshot(profile)
    data.persistenceMode = store:Mode(player)
    data.version = Config.VERSION
    local ready, readinessMessage = store:Ready(player)
    if not ready then data.status = readinessMessage end
    data.nearMerchant = nearMerchant(player)
    data.merchantPosition = {x = world.merchantPosition.X, y = world.merchantPosition.Y, z = world.merchantPosition.Z}
    data.suctionEnabled = enabled[player] ~= false
    data.event = {name = event.name, active = event.active, endsAt = event.endsAt}
    data.race = contracts and contracts:Snapshot(player) or {active = false}
    data.rankings = rankings:Snapshot()
    data.contractLeaderboard = contracts and contracts:Leaderboard() or {}
    data.commerce = commerce and commerce:Snapshot(player) or {enabled = false, offers = {}}
    data.duel = duels and duels:Snapshot(player) or {active = false}
    data.duelRankings = duelRankings:Snapshot()
    data.shieldUntil = shields[player] or 0
    data.serverTime = now()
    data.market = market and market:Snapshot(player) or {listings = {}}
    data.questDay = dayIndex()
    data.quests = core.questBoard(profile, data.questDay)
    data.vaultAllowed = vaultAllowed(player)
    data.vaultMinLevel = Config.VAULT_MIN_LEVEL or 28
    data.captureSlots = captureSlots(core.stats(profile))
    -- Robux objects below legendary require the level to aspirate them: no
    -- paying for something the player cannot use yet.
    if type(data.commerce) == "table" then
        for _, offer in ipairs(data.commerce.offers or {}) do
            local item = offer.kind == "item" and Catalog.Items[offer.itemId]
            if item and item.rarityIndex < 5 and item.minLevel > (profile.level or 1) then
                offer.available = false
                offer.reason = "Aspirateur niveau " .. item.minLevel .. " requis."
                offer.levelLocked = item.minLevel
            end
        end
    end
    if contracts and contracts:Active(player) then
        data.personalLevel = data.level
        data.level, data.power, data.range, data.capacity = 6, 30, 3, 30
        data.bagVolume = contracts:GetBagVolume(player)
        data.bagCount = contracts:GetBagCount(player)
        data.bagValue = 0
        data.chassisName = "Aspi prêté - défi"
        data.captureSlots = 1
    end
    data.leaderboard = {}
    for _, other in ipairs(Players:GetPlayers()) do
        local theirProfile = store:Get(other)
        if theirProfile then
            table.insert(data.leaderboard, {name = other.DisplayName, userId = other.UserId, value = theirProfile.totalSold or 0,
                level = theirProfile.level or 1, trophies = theirProfile.trophies or 0, peaceful = theirProfile.peaceful == true,
                inDuel = duels and duels:Active(other) ~= nil or false, inContract = contracts and contracts:Active(other) or false})
        end
    end
    table.sort(data.leaderboard, function(a, b)
        if a.value == b.value then return a.userId < b.userId end
        return a.value > b.value
    end)
    State:FireClient(player, data)
    local leaderstats = player:FindFirstChild("leaderstats")
    if leaderstats then
        leaderstats:FindFirstChild("Niveau").Value = profile.level
        leaderstats:FindFirstChild("Ventes").Value = math.min(profile.totalSold or 0, 2147483647)
        local trophies = leaderstats:FindFirstChild("Trophées")
        if trophies then trophies.Value = math.min(profile.trophies or 0, 2147483647) end
    end
end

local function removeLoot(id)
    local record = loot[id]
    if not record then return end
    if record.slot then occupied[record.slot] = nil end
    if record.claimedBy then
        local player = Players:GetPlayerByUserId(record.claimedBy)
        if player and captures[player] and captures[player][id] then
            captures[player][id] = nil
            if next(captures[player]) == nil then captures[player] = nil end
            feedback(player, {kind = "Capture", instanceId = id, progress = 0})
        end
    end
    if record.model then record.model:Destroy() end
    loot[id] = nil
end
local function registerLoot(itemId, position, attributes)
    local item = Catalog.Items[itemId]
    if not item then return nil end
    attributes = attributes or {}
    local id = HttpService:GenerateGUID(false)
    attributes.ExpiresAt = attributes.ExpiresAt or now() + Catalog.Rarities[item.rarityIndex].ttl
    local model = world:CreateLoot(item, id, position, attributes)
    local record = {
        id = id, item = item, model = model, position = position,
        ownerUserId = attributes.OwnerUserId or 0,
        contractUserId = attributes.ContractUserId or 0,
        vault = attributes.Vault == true,
        expiresAt = attributes.ExpiresAt,
        claimedBy = nil, finishing = false, slot = attributes.Slot,
    }
    loot[id] = record
    if record.slot then occupied[record.slot] = id end
    return record
end
contracts = Contracts.new(world, Catalog, Config, store, core, {
    registerLoot = registerLoot, removeLoot = removeLoot, feedback = feedback, state = sendState,
    recordBest = function(player, score) rankings:Submit(player.UserId, player.DisplayName, score) end,
})
commerce = Commerce.new(Catalog, Config, ProductConfig, store, core, {
    feedback = feedback,
    state = function(player)
        local profile = store:Get(player)
        if profile and not contracts:Active(player) then
            world:EquipVacuum(player, profile.level, profile.equippedCosmetic, profile.equippedModule, profile.bagLevel)
        end
        sendState(player)
    end,
})
commerce:Bind()
duels = Duels.new(Config, store, core, {
    now = now, players = Players, feedback = feedback, message = message, state = sendState,
    busy = function(player)
        if contracts:Active(player) then return "défi en cours" end
        if not loaded[player] or not store:Get(player) then return "chargement en cours" end
        if not body(player) then return "personnage indisponible" end
        return nil
    end,
    recordTrophies = function(player, trophies) duelRankings:Submit(player.UserId, player.DisplayName, trophies) end,
})
market = Market.new(Config, store, core, {
    now = now, players = Players, feedback = feedback, message = message, state = sendState,
    guid = function() return HttpService:GenerateGUID(false) end,
})
local offerRefreshing = false
local function refreshOffers()
    if offerRefreshing or shuttingDown then return end
    offerRefreshing = true
    task.spawn(function()
        local ok, err = pcall(function() commerce:RefreshOffers() end)
        if not ok then warn("ASPI offer refresh: " .. tostring(err)) end
        offerRefreshing = false
    end)
end
refreshOffers()

-- Several objects can be aspirated at once; releaseCapture drops one or all.
local function releaseCapture(player, lootId)
    local active = captures[player]
    if not active then return end
    for id, _ in pairs(active) do
        if lootId == nil or id == lootId then
            local record = loot[id]
            if record and not record.finishing then
                record.claimedBy = nil
                if record.model then record.model:SetAttribute("ClaimedBy", 0) end
            end
            active[id] = nil
            feedback(player, {kind = "Capture", instanceId = id, progress = 0})
        end
    end
    if next(active) == nil then captures[player] = nil end
end
local function lineOfSight(player, record)
    local root = body(player)
    if not root then return false end
    local ignore = {world.lootFolder}
    for _, p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(ignore, p.Character) end end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = ignore
    local start = root.Position - Vector3.new(0, 0.5, 0)
    local target = record.position + Vector3.new(0, 0.5, 0)
    return workspace:Raycast(start, target - start, params) == nil
end
local function eligible(player, record, stats, checkSight)
    if record.finishing then return false end
    if record.claimedBy and record.claimedBy ~= player.UserId then return false end
    if record.ownerUserId ~= 0 and record.ownerUserId ~= player.UserId then return false end
    local inContract = contracts:Active(player)
    if inContract then
        if record.contractUserId ~= player.UserId then return false end
        if not contracts:CanCollect(player, record) then return false end
    else
        if record.contractUserId ~= 0 then return false end
        local profile = store:Get(player)
        if not profile then return false end
        if record.vault then
            if not vaultAllowed(player) then return false end
        elseif record.item.minLevel > stats.level then return false end
        local volume = 0
        for _, entry in ipairs(profile.bag) do volume = volume + entry.volume end
        if volume + record.item.volume > stats.capacity then return false end
    end
    local root = body(player)
    if not root then return false end
    local delta = flat(record.position - root.Position)
    local distance = delta.Magnitude
    if distance > stats.range + 0.35 or math.abs(record.position.Y - root.Position.Y) > 8 then return false end
    local forward = flat(root.CFrame.LookVector)
    local cone = math.rad(Config.SUCTION_CONE_DEGREES * (stats.coneMultiplier or 1) / 2)
    if distance > 0.65 and forward.Magnitude > 0.1 and forward.Unit:Dot(delta.Unit) < math.cos(cone) then return false end
    if checkSight and not lineOfSight(player, record) then return false end
    return true, distance
end
local function finishCapture(player, record)
    record.finishing = true
    task.spawn(function()
        local ready, readinessMessage = store:Ready(player)
        if not ready then
            record.finishing = false
            releaseCapture(player)
            message(player, readinessMessage or "Profil indisponible.", "Error")
            return
        end
        local ok, result
        if record.contractUserId ~= 0 then
            ok, result = contracts:Collect(player, record)
        else
            ok, result = store:Update(player, function(profile)
                return core.collect(profile, record.item.id, record.id, record.vault)
            end, record.item.rarityIndex >= 3)
        end
        if ok then
            if record.contractUserId == 0 then duels:AddScore(player, record.item.value) end
            Effect:FireAllClients({kind = "Collect", position = record.position, playerId = player.UserId, itemId = record.item.id,
                value = record.item.value, rarityIndex = record.item.rarityIndex})
            removeLoot(record.id)
            feedback(player, {kind = "Capture", instanceId = record.id, progress = 0})
            feedback(player, {kind = "Collected", itemId = record.item.id, message = record.item.name, value = record.item.value,
                newDiscovery = type(result) == "table" and result.newDiscovery or false})
            sendState(player)
        else
            if type(result) == "table" and result.persistenceUncertain then
                -- The datastore may already contain this grant. Never offer it to a second player.
                removeLoot(record.id)
            elseif loot[record.id] then
                record.finishing = false
                releaseCapture(player, record.id)
            end
            message(player, type(result) == "table" and result.message or "Collecte indisponible, réessaie.", "Error")
        end
    end)
end

local pools = {}
local vaultSector = nil
for _, sector in ipairs(Catalog.Sectors) do
    pools[sector.id] = {{}, {}, {}, {}, {}, {}}
    if sector.vault then vaultSector = sector.id end
    for _, id in ipairs(Catalog.ItemOrder) do
        local item = Catalog.Items[id]
        -- The vault draws from every room, rare and above, with rigged odds.
        if item.sector == sector.id or (sector.vault and item.rarityIndex >= 2) then table.insert(pools[sector.id][item.rarityIndex], id) end
    end
end
local function randomTier(weights)
    weights = weights or Catalog.RarityWeights
    local roll, cumulative = rng:NextNumber(), 0
    for i, weight in ipairs(weights) do
        cumulative = cumulative + weight
        if roll < cumulative then return i end
    end
    return #weights
end
local function spawnOne(forcedSector, forcedId)
    local total = 0
    for _, record in pairs(loot) do if record.contractUserId == 0 and record.ownerUserId == 0 then total = total + 1 end end
    if total >= Config.MAX_LOOT then return end
    local options = {}
    for i, point in ipairs(world.spawnPoints) do
        if not occupied[i] and (not forcedSector or point.sector == forcedSector) then table.insert(options, i) end
    end
    if #options == 0 then return end
    local slot = options[rng:NextInteger(1, #options)]
    local point = world.spawnPoints[slot]
    local isVault = point.sector == vaultSector
    local tier = randomTier(isVault and Catalog.VaultWeights or nil)
    local pool = pools[point.sector][tier]
    while #pool == 0 and tier > 1 do tier = tier - 1; pool = pools[point.sector][tier] end
    if #pool == 0 then return end
    local id = forcedId or pool[rng:NextInteger(1, #pool)]
    return registerLoot(id, point.position, {Slot = slot, Vault = isVault or nil})
end
-- A populated room on first join; refill remains capped and server-controlled.
for _, sector in ipairs(Catalog.Sectors) do for _ = 1, (sector.vault and 8 or 16) do spawnOne(sector.id) end end

local function allow(player, action, interval)
    local info = rates[player]
    if not info then info = {tokens = 18, last = now(), actions = {}}; rates[player] = info end
    local t = now()
    info.tokens = math.min(18, info.tokens + (t - info.last) * 7)
    info.last = t
    if info.tokens < 1 or (info.actions[action] and t - info.actions[action] < interval) then return false end
    info.tokens = info.tokens - 1
    info.actions[action] = t
    return true
end
local function useCore(player, method, argument, requireMerchant)
    if requireMerchant and not nearMerchant(player) then message(player, "Rejoins Mado pour cette action.", "Error"); return end
    if contracts:Active(player) then message(player, "Termine ton défi avant de modifier ton équipement.", "Error"); return end
    task.spawn(function()
        local ok, result = store:Update(player, function(profile)
            return method(profile, argument)
        end, true)
        result = type(result) == "table" and result or {message = "Action indisponible."}
        if ok then
            message(player, result.message or "C'est fait !", "Success")
            local profile = store:Get(player)
            if profile then world:EquipVacuum(player, profile.level, profile.equippedCosmetic, profile.equippedModule, profile.bagLevel) end
            sendState(player)
        else message(player, result.message or "Réessaie dans un instant.", "Error") end
    end)
end

-- Rivalry: a blow aimed at another player knocks a few unpaid objects out of
-- their bag. The loot returns to the floor for anyone, the victim gets a shield.
local function trySteal(player, root, stats)
    if Config.STEAL_ENABLED == false then return end
    local profile = store:Get(player)
    if not profile or profile.peaceful or contracts:Active(player) or nearMerchant(player) then return end
    local range = Config.BLOW_RANGE * (stats.blowRangeMultiplier or 1) + (Config.STEAL_RANGE_BONUS or 2.5)
    local cone = math.cos(math.rad((Config.BLOW_CONE_DEGREES or 70) / 2))
    local forward = flat(root.CFrame.LookVector)
    local t = now()
    local victim, victimRoot, best = nil, nil, math.huge
    for _, other in ipairs(Players:GetPlayers()) do
        if other ~= player and loaded[other] and (shields[other] or 0) <= t and not contracts:Active(other) and not nearMerchant(other) then
            local otherRoot = body(other)
            local theirProfile = store:Get(other)
            local unpaid = 0
            if theirProfile then
                for _, entry in ipairs(theirProfile.bag) do if not entry.paid then unpaid = unpaid + 1 end end
            end
            if otherRoot and theirProfile and not theirProfile.peaceful and unpaid > 0 then
                local delta = flat(otherRoot.Position - root.Position)
                local distance = delta.Magnitude
                if distance <= range and distance < best and (distance < 1 or forward.Magnitude < 0.1 or forward.Unit:Dot(delta.Unit) >= cone) then
                    victim, victimRoot, best = other, otherRoot, distance
                end
            end
        end
    end
    if not victim then return end
    -- Reserve the victim immediately so two simultaneous blows cannot both drop;
    -- the shield is confirmed only once the drop is persisted.
    shields[victim] = t + 1
    local dropPosition = victimRoot.Position
    task.spawn(function()
        local ok, result = store:Update(victim, function(target)
            return core.dropFromBag(target, Config.STEAL_COUNT or 3, function() return rng:NextNumber() end)
        end, true)
        if not ok or type(result) ~= "table" then
            if (shields[victim] or 0) <= t + 1 then shields[victim] = nil end
            return
        end
        shields[victim] = t + (Config.STEAL_SHIELD_SECONDS or 12)
        for index, entry in ipairs(result.items or {}) do
            local angle = index * 2.1 + rng:NextNumber() * 0.8
            local spread = 2.2 + rng:NextNumber() * 1.6
            local position = Vector3.new(dropPosition.X + math.cos(angle) * spread, 0.7, dropPosition.Z + math.sin(angle) * spread)
            registerLoot(entry.itemId, position, {ExpiresAt = t + (Config.STEAL_LOOT_SECONDS or 40), Dropped = true, DroppedBy = victim.UserId})
        end
        Effect:FireAllClients({kind = "Steal", position = dropPosition, playerId = player.UserId, victimId = victim.UserId, count = result.count})
        store:Update(player, function(thief) return core.noteSteal(thief) end, false)
        message(victim, player.DisplayName .. " a fait tomber " .. tostring(result.count) .. " objet(s) de ton sac ! Bouclier " .. tostring(Config.STEAL_SHIELD_SECONDS or 12) .. " s.", "Robbed")
        message(player, "Tu as fait tomber " .. tostring(result.count) .. " objet(s) de " .. victim.DisplayName .. " ! Ramasse-les vite.", "Steal")
        sendState(victim)
        sendState(player)
    end)
end

local knownActions = {
    Hello = true, SetSuction = true, Sell = true, Upgrade = true,
    BuyModule = true, EquipModule = true, CraftCosmetic = true,
    EquipCosmetic = true, OpenPack = true, RequestPurchase = true,
    ClaimDelivery = true, Blow = true, StartContract = true,
    DuelInvite = true, DuelAccept = true, DuelDecline = true, SetPeaceful = true,
    UpgradeBag = true, ClaimQuest = true, MarketList = true, MarketCancel = true, MarketBuy = true, Say = true,
}

Request.OnServerEvent:Connect(function(player, action, payload)
    if shuttingDown or type(action) ~= "string" or not knownActions[action] then return end
    if payload ~= nil and type(payload) ~= "table" then return end
    if not allow(player, action, action == "Hello" and 1 or 0.3) then return end
    if not loaded[player] or not store:Get(player) then return end
    if action == "Hello" then sendState(player); return end
    if not body(player) then return end
    payload = payload or {}
    local id = type(payload.id) == "string" and #payload.id < 65 and payload.id or nil
    if action == "SetSuction" and type(payload.enabled) == "boolean" then
        enabled[player] = payload.enabled
        if not payload.enabled then releaseCapture(player) end
        sendState(player)
    elseif action == "Sell" then useCore(player, core.sell, nil, true)
    elseif action == "Upgrade" then useCore(player, core.upgrade, nil, true)
    elseif action == "BuyModule" and id then useCore(player, core.buyModule, id, true)
    elseif action == "EquipModule" and id then useCore(player, core.equipModule, id, true)
    elseif action == "CraftCosmetic" and id then useCore(player, core.craftCosmetic, id, false)
    elseif action == "EquipCosmetic" and id then useCore(player, core.equipCosmetic, id, false)
    elseif action == "OpenPack" then
        task.spawn(function()
            local ok, result = store:Update(player, function(profile)
                return core.openPack(profile, function() return rng:NextNumber() end)
            end, true)
            result = type(result) == "table" and result or {}
            if ok then
                result.kind = "PackOpened"
                feedback(player, result)
                sendState(player)
            else message(player, result.message or "Aucun pack disponible.", "Error") end
        end)
    elseif action == "RequestPurchase" and id then
        task.spawn(function()
            local ok, result = commerce:Prompt(player, id)
            if not ok then message(player, result.message or "Achat indisponible.", "Error") end
        end)
    elseif action == "ClaimDelivery" and id then
        if contracts:Active(player) then message(player, "Retire tes livraisons après ton défi.", "Info"); return end
        task.spawn(function()
            local ok, result = commerce:Claim(player, id)
            if not ok then message(player, result.message or "Retrait indisponible.", "Error") end
        end)
    elseif action == "Blow" then
        local stats = activeStats(player)
        if not stats or now() - (lastBlow[player] or -100) < Config.BLOW_COOLDOWN * (stats.blowCooldownMultiplier or 1) then return end
        lastBlow[player] = now()
        local root = body(player)
        if world.Blow then world:Blow(root.Position, root.CFrame.LookVector) end
        Effect:FireAllClients({kind = "Blow", position = root.Position, direction = root.CFrame.LookVector, playerId = player.UserId})
        message(player, "Souffle !", "Blow")
        trySteal(player, root, stats)
    elseif action == "DuelInvite" and tonumber(payload.userId) then
        local ok, result = duels:Invite(player, math.floor(tonumber(payload.userId)))
        message(player, result.message, ok and "Info" or "Error")
        sendState(player)
    elseif action == "DuelAccept" then
        local ok, result = duels:Accept(player, tonumber(payload.userId) and math.floor(tonumber(payload.userId)) or nil)
        if not ok then message(player, result.message, "Error"); sendState(player) end
    elseif action == "DuelDecline" then
        local ok, result = duels:Decline(player)
        message(player, result.message, ok and "Info" or "Error")
        sendState(player)
    elseif action == "SetPeaceful" and type(payload.enabled) == "boolean" then
        useCore(player, core.setPeaceful, payload.enabled, false)
    elseif action == "UpgradeBag" then useCore(player, core.upgradeBag, nil, true)
    elseif action == "ClaimQuest" and id then
        task.spawn(function()
            local day = dayIndex()
            local ok, result = store:Update(player, function(profile) return core.claimQuest(profile, id, day) end, true)
            result = type(result) == "table" and result or {}
            if ok then
                feedback(player, {kind = "QuestClaimed", coins = result.coins, packs = result.packs, message = result.message})
            else message(player, result.message or "Mission indisponible.", "Error") end
            sendState(player)
        end)
    elseif action == "MarketList" and id and tonumber(payload.price) then
        if contracts:Active(player) then message(player, "Termine ton défi d’abord.", "Error"); return end
        task.spawn(function()
            local ok, result = market:List(player, id, math.floor(tonumber(payload.price)))
            message(player, result.message, ok and "Success" or "Error")
        end)
    elseif action == "MarketCancel" and id then
        task.spawn(function()
            local ok, result = market:Cancel(player, id)
            message(player, result.message, ok and "Info" or "Error")
        end)
    elseif action == "MarketBuy" and id then
        if contracts:Active(player) then message(player, "Termine ton défi d’abord.", "Error"); return end
        task.spawn(function()
            local ok, result = market:Buy(player, id)
            if ok then
                feedback(player, {kind = "MarketBought", itemId = result.itemId, price = result.price, message = result.message})
            else message(player, result.message, "Error") end
        end)
    elseif action == "Say" and tonumber(payload.index) then
        local phrase = Config.QUICK_CHAT and Config.QUICK_CHAT[math.floor(tonumber(payload.index))]
        if type(phrase) == "string" and now() - (lastSay[player] or -10) >= 1.5 then
            lastSay[player] = now()
            world:Say(player, phrase)
            Effect:FireAllClients({kind = "Say", playerId = player.UserId, text = phrase})
        end
    elseif action == "StartContract" then
        releaseCapture(player)
        local ok, result = contracts:Start(player)
        if ok then
            local root = body(player)
            if root then
                motion[player] = {position = root.Position, validPosition = root.Position, allowance = 7,
                    time = now(), blockedUntil = 0, contract = true}
            end
        end -- Failed requests must never reset movement validation.
        if not ok then message(player, type(result) == "table" and result.message or tostring(result or "Défi indisponible."), "Error") end
        sendState(player)
    end
end)

local prompt = world.root:FindFirstChild("MerchantPrompt", true)
if prompt and prompt:IsA("ProximityPrompt") then
    prompt.Triggered:Connect(function(player)
        if loaded[player] and nearMerchant(player) and allow(player, "Merchant", 0.5) then
            sendState(player)
            feedback(player, {kind = "OpenMerchant", message = "Bienvenue chez Mado !"})
        end
    end)
end

local function setupCharacter(player, character)
    releaseCapture(player)
    contracts:Remove(player)
    motion[player] = nil
    task.spawn(function()
        local root = character:WaitForChild("HumanoidRootPart", 10)
        local humanoid = character:WaitForChild("Humanoid", 10)
        if not root or not humanoid or not live(player) then return end
        local torsoName = humanoid.RigType == Enum.HumanoidRigType.R15 and "UpperTorso" or "Torso"
        if not character:WaitForChild(torsoName, 5) or player.Character ~= character then return end
        character:PivotTo(CFrame.new(world.spawnPosition))
        motion[player] = {position = root.Position, validPosition = root.Position, allowance = 7,
            time = now(), blockedUntil = 0, contract = false}
        if not loaded[player] then humanoid.WalkSpeed = 0 end
        humanoid.JumpPower, humanoid.JumpHeight = 0, 0
        humanoid.Died:Connect(function()
            releaseCapture(player)
            contracts:Remove(player)
            sendState(player)
        end)
        local profile = store:Get(player)
        if profile then world:EquipVacuum(player, profile.level, profile.equippedCosmetic, profile.equippedModule, profile.bagLevel) end
    end)
end
local function joined(player)
    if shuttingDown then return end
    if #Players:GetPlayers() > Config.MAX_PLAYERS then player:Kick("Ce serveur accueille huit joueurs."); return end
    enabled[player] = true
    local ls = Instance.new("Folder"); ls.Name = "leaderstats"; ls.Parent = player
    for _, name in ipairs({"Niveau", "Ventes", "Trophées"}) do local v = Instance.new("IntValue"); v.Name = name; v.Parent = ls end
    player.CharacterAdded:Connect(function(character) setupCharacter(player, character) end)
    if player.Character then setupCharacter(player, player.Character) end
    task.spawn(function()
        local profile, err = store:Load(player)
        if not profile then
            if live(player) then player:Kick("Impossible de charger ta sauvegarde. Réessaie : " .. tostring(err or "connexion indisponible")) end
            return
        end
        if not live(player) then store:Save(player, true); store:Remove(player); return end
        loaded[player] = true
        store:Update(player, function(current) return core.refreshQuests(current, dayIndex()) end, false)
        questRefreshAt[player] = now() + 300
        rankings:Submit(player.UserId, player.DisplayName, profile.bestContractScore or 0)
        duelRankings:Submit(player.UserId, player.DisplayName, profile.trophies or 0)
        world:EquipVacuum(player, profile.level, profile.equippedCosmetic, profile.equippedModule, profile.bagLevel)
        -- Repeat the starter encounter until the first sale succeeds. A disconnect
        -- between a save and a world spawn must never consume the introduction.
        if not profile.firstSale then
            for i, id in ipairs({"OBJ_C01", "OBJ_C02", "OBJ_C02"}) do
                local offset = Vector3.new((i - 2) * 0.75, -2.1, -1.5 - i * 0.7)
                registerLoot(id, world.spawnPosition + offset, {OwnerUserId = player.UserId, ExpiresAt = now() + 180})
            end
        end
        sendState(player)
        message(player, "Avance vers les objets. Mado rachète tes trouvailles !", "Welcome")
    end)
end
Players.PlayerAdded:Connect(joined)
for _, player in ipairs(Players:GetPlayers()) do joined(player) end
Players.PlayerRemoving:Connect(function(player)
    loaded[player] = nil
    commerce:Remove(player)
    contracts:Remove(player)
    duels:Remove(player)
    market:Remove(player)
    releaseCapture(player)
    shields[player] = nil
    lastSay[player], questRefreshAt[player] = nil, nil
    for id, record in pairs(loot) do
        if record.ownerUserId == player.UserId or (record.claimedBy == player.UserId and record.finishing) then removeLoot(id) end
    end
    enabled[player], rates[player], lastBlow[player], motion[player] = nil, nil, nil, nil
    store:Save(player, true)
    store:Remove(player)
end)

local accumulator, spawnClock, stateClock, rotation = 0, 0, 0, 0
local nextRankingTick, nextOfferRefresh, nextBoardRefresh = 0, now() + 120, 0
RunService.Heartbeat:Connect(function(dt)
    if shuttingDown then return end
    accumulator, spawnClock, stateClock = accumulator + dt, spawnClock + dt, stateClock + dt
    if accumulator < Config.CAPTURE_TICK then return end
    local tick = math.min(accumulator, 0.4)
    accumulator = 0
    local t = now()
    contracts:Tick(tick)
    duels:Tick()
    market:Tick()
    for player, at in pairs(questRefreshAt) do
        if t >= at and live(player) and loaded[player] then
            questRefreshAt[player] = t + 300
            task.spawn(function() store:Update(player, function(current) return core.refreshQuests(current, dayIndex()) end, false) end)
        end
    end
    if t >= nextRankingTick then rankings:Tick(); duelRankings:Tick(); nextRankingTick = t + 1 end
    if t >= nextBoardRefresh and world.UpdateBoards then
        nextBoardRefresh = t + 5
        local sales = {}
        for _, other in ipairs(Players:GetPlayers()) do
            local theirProfile = store:Get(other)
            if theirProfile then table.insert(sales, {name = other.DisplayName, userId = other.UserId, score = theirProfile.totalSold or 0}) end
        end
        table.sort(sales, function(a, b) if a.score == b.score then return a.userId < b.userId end return a.score > b.score end)
        world:UpdateBoards(sales, duelRankings:Snapshot().entries, rankings:Snapshot().entries)
    end
    if t >= nextOfferRefresh then refreshOffers(); nextOfferRefresh = t + 120 end
    for id, record in pairs(loot) do
        if record.contractUserId == 0 and not record.finishing and not record.claimedBy and record.expiresAt <= t then removeLoot(id) end
    end
    if spawnClock >= Config.SPAWN_INTERVAL then
        spawnClock = 0
        -- Refill near active players 70% of the time, without changing rarity odds.
        local sector
        local present = Players:GetPlayers()
        if #present > 0 and rng:NextNumber() < 0.7 then
            local chosen = present[rng:NextInteger(1, #present)]
            local root = body(chosen)
            if root and not contracts:Active(chosen) then
                local best = math.huge
                for _, zone in ipairs(Catalog.Sectors) do
                    local distance = (flat(root.Position) - Vector3.new(zone.x, 0, zone.z)).Magnitude
                    if distance < best then sector, best = zone.id, distance end
                end
            end
        end
        if event.active then spawnOne("GOU", "OBJ_C01") else spawnOne(sector) end
    end
    if not event.active and t >= nextEvent then
        event.name, event.active, event.endsAt = "Pluie de popcorn", true, t + Config.EVENT_SECONDS
        -- Free vacant slots only; unclaimed common objects can be renewed.
        local reclaimed = 0
        for id, record in pairs(loot) do
            if reclaimed >= 18 then break end
            if record.slot and record.item.rarityIndex == 1 and not record.claimedBy and not record.finishing then removeLoot(id); reclaimed = reclaimed + 1 end
        end
        for _ = 1, 18 do spawnOne("GOU", "OBJ_C01") end
        for _, player in ipairs(Players:GetPlayers()) do message(player, "Pluie de popcorn dans le coin goûter !", "Event") end
    elseif event.active and t >= event.endsAt then
        event.active, event.name = false, ""
        nextEvent = t + Config.EVENT_INTERVAL
    end
    local present = Players:GetPlayers()
    -- Rotation removes a fixed user-order advantage; no promise of latency equality.
    rotation = rotation + 1
    for offset = 1, #present do
        local player = present[((offset + rotation - 1) % #present) + 1]
        local root, humanoid = body(player)
        local ready = loaded[player] and store:Ready(player)
        local stats = loaded[player] and activeStats(player) or nil
        if root and stats then
            local inContract = contracts:Active(player)
            local previous = motion[player]
            if previous and previous.contract ~= inContract then previous = nil end
            local denied = false
            local allowance = 7
            local validPosition = root.Position
            if previous then
                local elapsed = math.max(0.05, t - previous.time)
                allowance = (previous.allowance or 7) + stats.walkSpeed * 1.4 * elapsed
                local distance = (flat(root.Position) - flat(previous.position)).Magnitude
                allowance = allowance - distance
                if allowance < -0.1 then
                    previous.blockedUntil = t + 2
                    -- A burst allowance absorbs normal replication jitter; a
                    -- sustained impossible displacement cannot farm the map.
                    local safe = previous.validPosition or previous.position
                    root.CFrame = CFrame.new(safe) * root.CFrame.Rotation
                    root.AssemblyLinearVelocity = Vector3.new()
                    allowance = 0
                end
                allowance = math.min(7, allowance)
                denied = t < (previous.blockedUntil or 0)
                validPosition = denied and (previous.validPosition or root.Position) or root.Position
            end
            motion[player] = {position = root.Position, validPosition = validPosition,
                allowance = allowance, time = t, blockedUntil = previous and previous.blockedUntil or 0, contract = inContract}
            local active = captures[player]
            local busy = active ~= nil and next(active) ~= nil
            humanoid.WalkSpeed = stats.walkSpeed * (busy and (1 - 0.12 * (stats.captureSlowdownMultiplier or 1)) or 1)
            if not ready or enabled[player] == false or denied then
                if active then
                    for id, _ in pairs(active) do
                        local record = loot[id]
                        if not record or not record.finishing then releaseCapture(player, id) end
                    end
                end
            else
                if active then
                    for id, capture in pairs(active) do
                        local record = loot[id]
                        if not record then releaseCapture(player, id)
                        elseif not record.finishing then
                            if eligible(player, record, stats, true) then
                                capture.invalidSince = nil
                                capture.progress = capture.progress + tick / capture.duration
                                feedback(player, {kind = "Capture", itemId = record.item.id, instanceId = record.id, progress = math.min(1, capture.progress)})
                                if capture.progress >= 1 then finishCapture(player, record) end
                            else
                                capture.invalidSince = capture.invalidSince or t
                                if t - capture.invalidSince > Config.CAPTURE_GRACE then releaseCapture(player, id) end
                            end
                            if loot[id] and t - capture.started > Config.CLAIM_SECONDS and not record.finishing then releaseCapture(player, id) end
                        end
                    end
                end
                -- Fill free slots with the closest eligible objects (no cooldown).
                local slots = inContract and 1 or captureSlots(stats)
                local used = 0
                if captures[player] then for _ in pairs(captures[player]) do used = used + 1 end end
                if used < slots then
                    -- Volume already committed to running captures must leave room.
                    local pending = 0
                    if captures[player] then
                        for id, _ in pairs(captures[player]) do
                            if loot[id] then pending = pending + loot[id].item.volume end
                        end
                    end
                    local profile = store:Get(player)
                    local bagVolume = 0
                    if profile and not inContract then for _, entry in ipairs(profile.bag) do bagVolume = bagVolume + entry.volume end end
                    local candidates = {}
                    for _, record in pairs(loot) do
                        if not (captures[player] and captures[player][record.id]) then
                            local possible, d = eligible(player, record, stats, false)
                            if possible then table.insert(candidates, {record = record, distance = d}) end
                        end
                    end
                    table.sort(candidates, function(a, b) return a.distance < b.distance end)
                    for _, candidate in ipairs(candidates) do
                        if used >= slots then break end
                        local closest = candidate.record
                        local fits = inContract or (bagVolume + pending + closest.item.volume <= stats.capacity)
                        if fits and lineOfSight(player, closest) then
                            pending = pending + closest.item.volume
                            closest.claimedBy = player.UserId
                            closest.model:SetAttribute("ClaimedBy", player.UserId)
                            local requiredPower = Catalog.Levels[closest.item.minLevel].power
                            local ratio = stats.power / requiredPower
                            local minimum = Config.CAPTURE_MIN_SECONDS or 0.05
                            local duration
                            if not inContract and ratio >= (Config.CAPTURE_INSTANT_RATIO or 2.2) then
                                duration = minimum
                            else
                                duration = math.max(minimum, math.min(6, closest.item.captureSeconds * requiredPower / stats.power * (stats.captureMultiplier or 1)))
                            end
                            captures[player] = captures[player] or {}
                            captures[player][closest.id] = {id = closest.id, started = t, progress = 0, duration = duration}
                            used = used + 1
                        end
                    end
                end
            end
        else releaseCapture(player) end
    end
    if stateClock >= 0.75 then
        stateClock = 0
        for _, player in ipairs(present) do sendState(player) end
    end
end)

game:BindToClose(function()
    shuttingDown = true
    contracts:StopAll()
    duels:StopAll()
    rankings:Close()
    duelRankings:Close()
    store:Close()
end)
if RunService:IsStudio() and Config.STUDIO_DIAGNOSTICS then
    task.defer(function() ReleaseChecks.Run(world, Catalog, Config) end)
end
workspace:SetAttribute("AspiServerVersion", Config.VERSION)
print("ASPI FOLIE " .. Config.VERSION .. " started. See the Studio release-check report before public launch.")
