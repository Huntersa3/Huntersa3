-- ASPI FOLIE: deterministic, server-owned economy. Plain Lua / Luau.
-- This module never trusts client-supplied prices, volumes or rarity.
-- Call every operation inside ProfileStore:Update; validation does not provide
-- cross-server locking. World instance IDs must also be claimed by the server.
local Core = {}

Core.VERSION = 3
Core.LIMITS = {
    coins = 1000000000, threads = 1000000000, count = 1000000000,
    packs = 100000, bag = 512, recent = 128, receipts = 20000,
    deliveries = 100000, contractScore = 100000,
}

-- Rotating missions: three per day, chosen from this list by the day index.
Core.QUESTS = {
    {id = "collect15", kind = "collect", target = 15, coins = 40, packs = 0, title = "Aspire 15 objets"},
    {id = "sell200", kind = "sell", target = 200, coins = 60, packs = 0, title = "Vends pour 200 pièces"},
    {id = "rare2", kind = "collectRare", target = 2, coins = 90, packs = 1, title = "Trouve 2 objets rares ou mieux"},
    {id = "duelWin", kind = "duelWin", target = 1, coins = 120, packs = 1, title = "Gagne un duel"},
    {id = "pack1", kind = "pack", target = 1, coins = 50, packs = 0, title = "Ouvre un pack"},
    {id = "steal2", kind = "steal", target = 2, coins = 80, packs = 0, title = "Fais tomber le sac de 2 rivaux"},
    {id = "collect50", kind = "collect", target = 50, coins = 100, packs = 1, title = "Aspire 50 objets"},
    {id = "sell1000", kind = "sell", target = 1000, coins = 250, packs = 0, title = "Vends pour 1 000 pièces"},
    {id = "epic1", kind = "collectEpic", target = 1, coins = 200, packs = 1, title = "Trouve un objet épique ou mieux"},
    {id = "market1", kind = "market", target = 1, coins = 70, packs = 0, title = "Vends un objet au Marché"},
}

local function finite(value)
    return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function integer(value, minimum, maximum)
    return finite(value) and value == math.floor(value) and value >= minimum and value <= maximum
end

local function bounded(value, minimum, maximum, fallback)
    if not finite(value) then return fallback end
    return math.max(minimum, math.min(maximum, math.floor(value)))
end

local function validId(value)
    return type(value) == "string" and #value > 0 and #value <= 128 and not value:find("%c")
end

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local result = {}
    seen[value] = result
    for key, item in pairs(value) do result[clone(key, seen)] = clone(item, seen) end
    return result
end
Core.clone = clone

local function fail(code, message)
    return false, {code = code, message = message}
end

local function countMap(map)
    local count = 0
    for _ in pairs(map) do count = count + 1 end
    return count
end

function Core.new(Catalog)
    assert(type(Catalog) == "table", "Catalog required")
    assert(type(Catalog.Levels) == "table" and #Catalog.Levels > 0, "Catalog.Levels required")
    local model = {clone = clone, LIMITS = Core.LIMITS, VERSION = Core.VERSION}
    local limits = Core.LIMITS
    local cosmetics = {}
    local pools = {{}, {}, {}, {}, {}, {}}
    for _, cosmetic in ipairs(Catalog.Cosmetics) do
        assert(validId(cosmetic.id) and integer(cosmetic.rarityIndex, 1, 6), "Invalid cosmetic catalog entry")
        assert(not cosmetics[cosmetic.id], "Duplicate cosmetic ID")
        cosmetics[cosmetic.id] = cosmetic
        table.insert(pools[cosmetic.rarityIndex], cosmetic)
    end
    for tier = 1, 6 do
        assert(#pools[tier] > 0, "Every rarity needs a cosmetic")
        assert(finite(Catalog.RarityWeights[tier]) and Catalog.RarityWeights[tier] > 0, "Invalid rarity weight")
    end

    function model.newProfile()
        local owned = {}
        if Catalog.Modules.MOD_01 then owned.MOD_01 = true end
        if Catalog.Modules.MOD_07 then owned.MOD_07 = true end
        return {
            version = Core.VERSION, coins = 0, level = 1, bag = {}, album = {},
            ownedModules = owned, equippedModule = Catalog.Modules.MOD_01 and "MOD_01" or "",
            ownedCosmetics = {}, equippedCosmetic = "", packs = 0, threads = 0,
            pityRare = 0, pityMythic = 0, firstSale = false, tutorialGranted = false,
            totalSold = 0, totalCollected = 0, receipts = {}, vouchers = 0,
            deliveries = {}, bestContractScore = 0, contractsCompleted = 0,
            trophies = 0, duelsPlayed = 0, duelsWon = 0, peaceful = false,
            bagLevel = 1, vaultPass = false, quests = {day = 0, progress = {}, claimed = {}},
            -- This is a bounded replay backstop; permanent duplication prevention
            -- belongs to world claims and the persistence transaction boundary.
            recentCollectionIds = {},
        }
    end

    -- Loading canonicalises old data. Unknown IDs/fields are removed; known bag
    -- instances are repriced using the current server catalog. Oversize bags and
    -- receipt ledgers are rejected instead of silently losing player property.
    function model.migrate(data)
        if data == nil then return model.newProfile() end
        if type(data) ~= "table" then return nil, "Profil illisible." end
        local oldVersion = data.version
        if oldVersion == nil then oldVersion = 0 end
        if not integer(oldVersion, 0, Core.VERSION) then
            return nil, "Version de profil non prise en charge."
        end
        local profile = model.newProfile()
        profile.level = bounded(data.level, 1, #Catalog.Levels, 1)
        profile.coins = bounded(data.coins, 0, limits.coins, 0)
        profile.packs = bounded(data.packs, 0, limits.packs, 0)
        profile.threads = bounded(data.threads, 0, limits.threads, 0)
        profile.pityRare = bounded(data.pityRare, 0, 9, 0)
        profile.pityMythic = bounded(data.pityMythic, 0, 199, 0)
        profile.totalSold = bounded(data.totalSold, 0, limits.count, 0)
        profile.totalCollected = bounded(data.totalCollected, 0, limits.count, 0)
        profile.bestContractScore = bounded(data.bestContractScore, 0, limits.contractScore, 0)
        profile.contractsCompleted = bounded(data.contractsCompleted, 0, limits.count, 0)
        profile.vouchers = bounded(data.vouchers, 0, limits.count, 0)
        profile.trophies = bounded(data.trophies, 0, limits.contractScore, 0)
        profile.duelsPlayed = bounded(data.duelsPlayed, 0, limits.count, 0)
        profile.duelsWon = bounded(data.duelsWon, 0, limits.count, 0)
        profile.peaceful = data.peaceful == true
        profile.bagLevel = bounded(data.bagLevel, 1, #Catalog.Bags, 1)
        profile.vaultPass = data.vaultPass == true
        if type(data.quests) == "table" then
            profile.quests.day = bounded(data.quests.day, 0, 100000, 0)
            for key, value in pairs(type(data.quests.progress) == "table" and data.quests.progress or {}) do
                if type(key) == "string" and integer(value, 0, limits.count) then profile.quests.progress[key] = value end
            end
            for key, value in pairs(type(data.quests.claimed) == "table" and data.quests.claimed or {}) do
                if type(key) == "string" and value == true then profile.quests.claimed[key] = true end
            end
        end
        profile.firstSale = data.firstSale == true or (oldVersion == 0 and profile.totalSold > 0)
        profile.tutorialGranted = data.tutorialGranted == true or profile.firstSale or profile.totalCollected > 0
        local function knownMap(source, destination, registry)
            if type(source) ~= "table" then return end
            for key, value in pairs(source) do
                if type(key) == "string" and registry[key] and value == true then destination[key] = true end
            end
        end
        knownMap(data.album, profile.album, Catalog.Items)
        knownMap(data.ownedModules, profile.ownedModules, Catalog.Modules)
        knownMap(data.ownedCosmetics, profile.ownedCosmetics, cosmetics)
        if type(data.equippedModule) == "string" and profile.ownedModules[data.equippedModule]
            and Catalog.Modules[data.equippedModule].minLevel <= profile.level then
            profile.equippedModule = data.equippedModule
        end
        if type(data.equippedCosmetic) == "string" and profile.ownedCosmetics[data.equippedCosmetic] then
            profile.equippedCosmetic = data.equippedCosmetic
        end
        local seen = {}
        if type(data.bag) == "table" then
            local entries = 0
            for _ in pairs(data.bag) do entries = entries + 1 end
            if entries > limits.bag then return nil, "Inventaire trop volumineux ; récupération nécessaire." end
            -- The persisted bag is an array. A sparse malformed bag is rejected,
            -- rather than silently dropping entries after its first hole.
            for index = 1, entries do
                if data.bag[index] == nil then return nil, "Inventaire non séquentiel." end
                local entry = data.bag[index]
                if type(entry) == "table" and validId(entry.id) and type(entry.itemId) == "string" then
                    local item = Catalog.Items[entry.itemId]
                    if item and not seen[entry.id] then
                        table.insert(profile.bag, {id = entry.id, itemId = item.id, value = item.value, volume = item.volume,
                            paid = entry.paid == true or nil})
                        seen[entry.id] = true
                        profile.album[item.id] = true
                    end
                end
            end
        end
        local recentSeen = {}
        if type(data.recentCollectionIds) == "table" then
            for _, id in ipairs(data.recentCollectionIds) do
                if validId(id) and not recentSeen[id] then
                    recentSeen[id] = true
                    table.insert(profile.recentCollectionIds, id)
                    if #profile.recentCollectionIds > limits.recent then table.remove(profile.recentCollectionIds, 1) end
                end
            end
        end
        if type(data.receipts) == "table" then
            local receiptCount = 0
            for id, granted in pairs(data.receipts) do
                if validId(id) and granted == true then
                    receiptCount = receiptCount + 1
                    if receiptCount > limits.receipts then return nil, "Historique des reçus trop volumineux." end
                    profile.receipts[id] = true
                end
            end
        end
        if data.deliveries ~= nil and type(data.deliveries) ~= "table" then return nil, "Livraisons illisibles." end
        for itemId, amount in pairs(data.deliveries or {}) do
            -- Paid contents must never disappear during a catalog migration.
            if not Catalog.Items[itemId] or not integer(amount, 1, limits.deliveries) then
                return nil, "Livraison incompatible : restauration du catalogue nécessaire."
            end
            profile.deliveries[itemId] = amount
        end
        return profile
    end

    function model.stats(profile)
        local level = Catalog.Levels[profile.level]
        assert(level, "Invalid profile level; migrate data before use")
        local bag = Catalog.Bags[profile.bagLevel] or Catalog.Bags[1]
        local result = {
            level = profile.level, power = level.power, capacity = bag.capacity, bagLevel = profile.bagLevel, bagName = bag.name,
            range = level.range, walkSpeed = 16, captureMultiplier = 1,
            coneMultiplier = 1, captureSlowdownMultiplier = 1,
            blowRangeMultiplier = 1, blowCooldownMultiplier = 1, blowRecoilMultiplier = 1,
        }
        local module = Catalog.Modules[profile.equippedModule]
        if module and profile.ownedModules[profile.equippedModule] and profile.level >= module.minLevel then
            local effect = module.effect
            if type(effect) == "table" then
                result.range = result.range * (effect.rangeMultiplier or 1)
                result.capacity = math.ceil(result.capacity * (effect.capacityMultiplier or 1))
                result.walkSpeed = result.walkSpeed * (effect.walkSpeedMultiplier or 1)
                result.captureMultiplier = effect.captureMultiplier or 1
                result.coneMultiplier = effect.coneMultiplier or 1
                result.captureSlowdownMultiplier = effect.captureSlowdownMultiplier or 1
                result.blowRangeMultiplier = effect.blowRangeMultiplier or 1
                result.blowCooldownMultiplier = effect.blowCooldownMultiplier or 1
                result.blowRecoilMultiplier = effect.blowRecoilMultiplier or 1
            end
        end
        return result
    end

    local function bagTotals(profile)
        local volume, value = 0, 0
        for _, entry in ipairs(profile.bag) do
            volume = volume + entry.volume
            value = value + entry.value
        end
        return volume, value
    end

    -- Operations accept canonical profiles only. Malformed data fails closed.
    -- Remote callers never receive a profile reference, including in snapshots.
    local function validProfile(profile)
        if type(profile) ~= "table" or profile.version ~= Core.VERSION then return false end
        for _, pair in ipairs({{"coins", limits.coins}, {"threads", limits.threads}, {"packs", limits.packs},
            {"totalSold", limits.count}, {"totalCollected", limits.count}, {"vouchers", limits.count},
            {"pityRare", 9}, {"pityMythic", 199}, {"bestContractScore", limits.contractScore}, {"contractsCompleted", limits.count},
            {"trophies", limits.contractScore}, {"duelsPlayed", limits.count}, {"duelsWon", limits.count}}) do
            if not integer(profile[pair[1]], 0, pair[2]) then return false end
        end
        if not integer(profile.level, 1, #Catalog.Levels) then return false end
        if type(profile.firstSale) ~= "boolean" or type(profile.tutorialGranted) ~= "boolean" or type(profile.peaceful) ~= "boolean" or type(profile.vaultPass) ~= "boolean" then return false end
        if not integer(profile.bagLevel, 1, #Catalog.Bags) then return false end
        if type(profile.quests) ~= "table" or type(profile.quests.progress) ~= "table" or type(profile.quests.claimed) ~= "table" or not integer(profile.quests.day, 0, 100000) then return false end
        for _, key in ipairs({"bag", "album", "ownedModules", "ownedCosmetics", "receipts", "recentCollectionIds", "deliveries"}) do
            if type(profile[key]) ~= "table" then return false end
        end
        if type(profile.equippedModule) ~= "string" or type(profile.equippedCosmetic) ~= "string" then return false end
        if #profile.bag > limits.bag or #profile.recentCollectionIds > limits.recent then return false end
        local seen = {}
        local bagEntries = 0
        for key, entry in pairs(profile.bag) do
            bagEntries = bagEntries + 1
            if not integer(key, 1, #profile.bag) or type(entry) ~= "table" or not validId(entry.id)
                or type(entry.itemId) ~= "string" then return false end
            local item = Catalog.Items[entry.itemId]
            if not item or entry.value ~= item.value or entry.volume ~= item.volume or seen[entry.id]
                or (entry.paid ~= nil and type(entry.paid) ~= "boolean") then return false end
            seen[entry.id] = true
        end
        if bagEntries ~= #profile.bag then return false end
        for id, owned in pairs(profile.ownedModules) do
            if not Catalog.Modules[id] or owned ~= true then return false end
        end
        for id, owned in pairs(profile.ownedCosmetics) do
            if not cosmetics[id] or owned ~= true then return false end
        end
        for id, amount in pairs(profile.deliveries) do
            if not Catalog.Items[id] or not integer(amount, 1, limits.deliveries) then return false end
        end
        return true
    end

    local function questProgress(profile, kind, amount)
        for _, quest in ipairs(Core.QUESTS) do
            if quest.kind == kind and not profile.quests.claimed[quest.id] then
                local current = profile.quests.progress[quest.id] or 0
                profile.quests.progress[quest.id] = math.min(limits.count, current + amount)
            end
        end
    end
    model.questProgress = questProgress

    local function collectItem(profile, itemId, instanceId, paid, bypassLevel)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        local item = type(itemId) == "string" and Catalog.Items[itemId] or nil
        if not item or not validId(instanceId) then return fail("ITEM_INVALID", "Objet inconnu.") end
        if not paid and not bypassLevel and profile.level < item.minLevel then return fail("LEVEL_LOW", "Aspirateur niveau " .. item.minLevel .. " requis.") end
        for _, entry in ipairs(profile.bag) do
            if entry.id == instanceId then return fail("ALREADY_COLLECTED", "Objet déjà aspiré.") end
        end
        for _, id in ipairs(profile.recentCollectionIds) do
            if id == instanceId then return fail("ALREADY_COLLECTED", "Objet déjà aspiré.") end
        end
        local volume = bagTotals(profile)
        if #profile.bag >= limits.bag or volume + item.volume > model.stats(profile).capacity then
            return fail("BAG_FULL", "Cuve pleine : vends tes objets chez Mado !")
        end
        if profile.totalCollected >= limits.count then return fail("COUNTER_LIMIT", "Limite de collection atteinte.") end
        table.insert(profile.bag, {id = instanceId, itemId = item.id, value = item.value, volume = item.volume, paid = paid or nil})
        table.insert(profile.recentCollectionIds, instanceId)
        if #profile.recentCollectionIds > limits.recent then table.remove(profile.recentCollectionIds, 1) end
        local newDiscovery = not profile.album[item.id]
        profile.album[item.id] = true
        profile.totalCollected = profile.totalCollected + 1
        if not paid then
            questProgress(profile, "collect", 1)
            if item.rarityIndex >= 3 then questProgress(profile, "collectRare", 1) end
            if item.rarityIndex >= 4 then questProgress(profile, "collectEpic", 1) end
        end
        return true, {itemId = item.id, instanceId = instanceId, value = item.value, volume = item.volume,
            rarityIndex = item.rarityIndex, newDiscovery = newDiscovery, message = item.name .. " aspiré !"}
    end

    -- bypassLevel is reserved for vault loot: the room itself is the gate.
    function model.collect(profile, itemId, instanceId, bypassLevel)
        return collectItem(profile, itemId, instanceId, false, bypassLevel == true)
    end

    function model.claimDelivery(profile, itemId, instanceId)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        if type(itemId) ~= "string" or not profile.deliveries[itemId] then
            return fail("DELIVERY_EMPTY", "Aucune livraison de cet objet.")
        end
        local ok, result = collectItem(profile, itemId, instanceId, true)
        if not ok then return false, result end
        profile.deliveries[itemId] = profile.deliveries[itemId] - 1
        if profile.deliveries[itemId] == 0 then profile.deliveries[itemId] = nil end
        result.message = Catalog.Items[itemId].name .. " ajouté à ta cuve."
        return true, result
    end

    -- Only the server's validated immutable ProductConfig may call this method.
    -- The grant AND permanent receipt tombstone share one durable profile write.
    function model.grantPurchase(profile, product, purchaseId)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        if type(purchaseId) ~= "string" or #purchaseId > 96 or not validId(purchaseId) then
            return fail("RECEIPT_INVALID", "Reçu invalide.")
        end
        local key = "purchase:" .. purchaseId
        if profile.receipts[key] then return true, {alreadyGranted = true, message = "Achat déjà livré."} end
        if countMap(profile.receipts) >= limits.receipts then
            return fail("RECEIPT_LIMIT", "Achat en attente : maintenance de l'historique requise.")
        end
        if type(product) ~= "table" then return fail("PRODUCT_INVALID", "Produit inconnu.") end
        local result = {kind = product.kind, productId = product.productId}
        if product.kind == "coins" or (product.kind == "level" and profile.level >= #Catalog.Levels) then
            local amount = product.kind == "coins" and product.amount or product.maxLevelCoins
            if not integer(amount, 1, 1000000) then return fail("PRODUCT_INVALID", "Montant de produit invalide.") end
            if profile.coins + amount > limits.coins then
                return fail("BALANCE_LIMIT", "Achat en attente : dépense des pièces puis reconnecte-toi pour recevoir le solde.")
            end
            profile.coins = profile.coins + amount
            result.amount = amount
            result.message = "+" .. amount .. " pièces livrées !"
        elseif product.kind == "level" then
            if product.amount ~= 1 or not integer(product.maxLevelCoins, 1, 1000000) then
                return fail("PRODUCT_INVALID", "Produit de niveau invalide.")
            end
            profile.level = profile.level + 1
            result.level = profile.level
            result.message = "Aspirateur niveau " .. profile.level .. " !"
        elseif product.kind == "item" then
            local item = Catalog.Items[product.itemId]
            if not item or product.amount ~= 1 then return fail("PRODUCT_INVALID", "Objet de produit invalide.") end
            local count = profile.deliveries[item.id] or 0
            if count >= limits.deliveries then return fail("DELIVERY_LIMIT", "Retire tes livraisons avant de recevoir cet achat.") end
            profile.deliveries[item.id] = count + 1
            result.itemId = item.id
            result.message = item.name .. " livré ! Retire-le dans l'onglet Livraisons."
        elseif product.kind == "vault" then
            if profile.vaultPass then
                local refund = integer(product.maxLevelCoins, 1, 1000000) and product.maxLevelCoins or 1000
                if profile.coins + refund > limits.coins then return fail("BALANCE_LIMIT", "Achat en attente : dépense des pièces puis reconnecte-toi.") end
                profile.coins = profile.coins + refund
                result.message = "Pass déjà possédé : +" .. refund .. " pièces."
            else
                profile.vaultPass = true
                result.message = "Chambre forte débloquée ! La porte s'ouvre pour toi."
            end
        elseif product.kind == "cosmetic" then
            local cosmetic = cosmetics[product.cosmeticId]
            if not cosmetic or not integer(product.duplicateThreads, 1, 1000000) then
                return fail("PRODUCT_INVALID", "Style de produit invalide.")
            end
            if profile.ownedCosmetics[cosmetic.id] then
                if profile.threads + product.duplicateThreads > limits.threads then
                    return fail("BALANCE_LIMIT", "Achat en attente : utilise des fils puis reconnecte-toi.")
                end
                profile.threads = profile.threads + product.duplicateThreads
                result.message = "Style déjà possédé : +" .. product.duplicateThreads .. " fils."
                result.threads = product.duplicateThreads
            else
                profile.ownedCosmetics[cosmetic.id] = true
                result.message = cosmetic.name .. " débloqué !"
            end
            result.cosmeticId = cosmetic.id
        else return fail("PRODUCT_INVALID", "Type de produit inconnu.") end
        profile.receipts[key] = true
        return true, result
    end

    function model.sell(profile)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        if #profile.bag == 0 then return fail("BAG_EMPTY", "Ta cuve est vide.") end
        local _, value = bagTotals(profile)
        local earned = false
        for _, entry in ipairs(profile.bag) do if not entry.paid then earned = true; break end end
        local firstEarnedSale = not profile.firstSale and earned
        local bonus = firstEarnedSale and 30 or 0
        local packsGranted = firstEarnedSale and 1 or 0
        if profile.coins + value + bonus > limits.coins or profile.totalSold + value > limits.count
            or profile.packs + packsGranted > limits.packs then
            return fail("BALANCE_LIMIT", "Solde maximal atteint : utilise tes ressources avant de vendre.")
        end
        local count = #profile.bag
        profile.coins = profile.coins + value + bonus
        profile.totalSold = profile.totalSold + value
        profile.packs = profile.packs + packsGranted
        profile.bag = {}
        profile.firstSale = profile.firstSale or earned
        if earned then questProgress(profile, "sell", value) end
        return true, {value = value, bonus = bonus, coins = value + bonus, count = count,
            packsGranted = packsGranted, message = "+" .. (value + bonus) .. " pièces" .. (packsGranted > 0 and " et ton premier pack !" or " !")}
    end

    function model.upgrade(profile)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        local nextLevel = Catalog.Levels[profile.level + 1]
        if not nextLevel then return fail("MAX_LEVEL", "Ton aspirateur est au niveau maximal.") end
        if profile.coins < nextLevel.cost then return fail("COINS_LOW", "Il te manque " .. (nextLevel.cost - profile.coins) .. " pièces.") end
        profile.coins = profile.coins - nextLevel.cost
        profile.level = profile.level + 1
        return true, {level = profile.level, cost = nextLevel.cost, message = "Aspirateur niveau " .. profile.level .. " !"}
    end

    function model.upgradeBag(profile)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        local nextBag = Catalog.Bags[profile.bagLevel + 1]
        if not nextBag then return fail("MAX_BAG", "Ton sac est déjà le plus grand.") end
        if profile.coins < nextBag.cost then return fail("COINS_LOW", "Il te manque " .. (nextBag.cost - profile.coins) .. " pièces.") end
        profile.coins = profile.coins - nextBag.cost
        profile.bagLevel = profile.bagLevel + 1
        return true, {bagLevel = profile.bagLevel, cost = nextBag.cost, capacity = nextBag.capacity, message = nextBag.name .. " : " .. nextBag.capacity .. " de place !"}
    end

    function model.buyModule(profile, id)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        local module = type(id) == "string" and Catalog.Modules[id] or nil
        if not module then return fail("MODULE_INVALID", "Module inconnu.") end
        if profile.ownedModules[id] then return fail("ALREADY_OWNED", "Tu possèdes déjà ce module.") end
        if profile.level < module.minLevel then return fail("LEVEL_LOW", "Niveau " .. module.minLevel .. " requis.") end
        if profile.coins < module.cost then return fail("COINS_LOW", "Pas assez de pièces.") end
        profile.coins = profile.coins - module.cost
        profile.ownedModules[id] = true
        return true, {id = id, cost = module.cost, message = module.name .. " acheté. Équipe-le à l’atelier !"}
    end

    function model.equipModule(profile, id)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        local module = type(id) == "string" and Catalog.Modules[id] or nil
        if not module then return fail("MODULE_INVALID", "Module inconnu.") end
        if not profile.ownedModules[id] then return fail("NOT_OWNED", "Tu ne possèdes pas ce module.") end
        if profile.level < module.minLevel then return fail("LEVEL_LOW", "Niveau " .. module.minLevel .. " requis.") end
        -- A smaller tank keeps every existing object, even while over capacity.
        -- Further captures are refused until the player sells enough inventory.
        profile.equippedModule = id
        return true, {id = id, message = module.name .. " équipé."}
    end

    local function draw(rng)
        local ok, number = pcall(rng)
        if not ok or not finite(number) or number < 0 or number >= 1 then return nil end
        return number
    end

    local itemPools = {{}, {}, {}, {}, {}, {}}
    for _, id in ipairs(Catalog.ItemOrder) do
        local item = Catalog.Items[id]
        table.insert(itemPools[item.rarityIndex], item)
    end
    for tier = 1, 6 do assert(#itemPools[tier] > 0, "Every rarity needs an object") end

    -- A pack reveals one OBJECT (delivered, no level needed). Duplicates of an
    -- object already in the album also grant threads for cosmetic crafting.
    function model.openPack(profile, rngFunction)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        if profile.packs < 1 then return fail("PACKS_EMPTY", "Gagne des packs avec les missions, les défis et ta première vente.") end
        local rng = rngFunction or math.random
        if type(rng) ~= "function" then return fail("RNG_INVALID", "Tirage indisponible.") end
        -- Always consume two draws, including guaranteed rarity packs, making
        -- deterministic tests/replay independent of pity branch selection.
        local rarityRoll, itemRoll = draw(rng), draw(rng)
        if rarityRoll == nil or itemRoll == nil then return fail("RNG_INVALID", "Tirage indisponible. Pack conservé.") end
        local tier, guaranteed = 6, "none"
        if profile.pityMythic >= 199 then
            guaranteed = "mythic"
        else
            local firstTier = 1
            if profile.pityRare >= 9 then firstTier = 3; guaranteed = "rare" end
            local total = 0
            for index = firstTier, 6 do total = total + Catalog.RarityWeights[index] end
            local target, cumulative = rarityRoll * total, 0
            for index = firstTier, 6 do
                cumulative = cumulative + Catalog.RarityWeights[index]
                if target < cumulative then tier = index; break end
            end
        end
        local pool = itemPools[tier]
        local item = pool[math.floor(itemRoll * #pool) + 1]
        local duplicate = profile.album[item.id] == true
        local threads = duplicate and (Catalog.DuplicateThreads and Catalog.DuplicateThreads[tier] or 5) or 0
        if profile.threads + threads > limits.threads then return fail("BALANCE_LIMIT", "Utilise tes fils avant d’ouvrir ce pack.") end
        local count = profile.deliveries[item.id] or 0
        if count >= limits.deliveries then return fail("DELIVERY_LIMIT", "Retire tes livraisons avant d’ouvrir un pack.") end
        profile.packs = profile.packs - 1
        profile.deliveries[item.id] = count + 1
        profile.album[item.id] = true
        profile.threads = profile.threads + threads
        profile.pityRare = tier >= 3 and 0 or profile.pityRare + 1
        profile.pityMythic = tier == 6 and 0 or profile.pityMythic + 1
        questProgress(profile, "pack", 1)
        return true, {id = item.id, itemId = item.id, name = item.name, rarityIndex = tier,
            duplicate = duplicate, threads = threads, guaranteed = guaranteed,
            message = item.name .. (duplicate and (" (déjà dans l’album) : +" .. threads .. " fils !") or " découvert !")}
    end

    function model.craftCosmetic(profile, id)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        local cosmetic = type(id) == "string" and cosmetics[id] or nil
        if not cosmetic then return fail("COSMETIC_INVALID", "Style inconnu.") end
        if profile.ownedCosmetics[id] then return fail("ALREADY_OWNED", "Tu possèdes déjà ce style.") end
        if profile.threads < cosmetic.craftThreads then return fail("THREADS_LOW", "Pas assez de fils.") end
        profile.threads = profile.threads - cosmetic.craftThreads
        profile.ownedCosmetics[id] = true
        return true, {id = id, cost = cosmetic.craftThreads, message = cosmetic.name .. " fabriqué !"}
    end

    function model.equipCosmetic(profile, id)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        if id == "" then
            profile.equippedCosmetic = ""
            return true, {id = "", message = "Apparence d’origine."}
        end
        local cosmetic = type(id) == "string" and cosmetics[id] or nil
        if not cosmetic then return fail("COSMETIC_INVALID", "Style inconnu.") end
        if not profile.ownedCosmetics[id] then return fail("NOT_OWNED", "Tu ne possèdes pas ce style.") end
        profile.equippedCosmetic = id
        return true, {id = id, message = cosmetic.name .. " équipé."}
    end

    -- Rivalry. A blow from another player knocks unpaid objects out of the bag;
    -- they return to the floor as free loot. Paid deliveries are never dropped.
    function model.dropFromBag(profile, count, rngFunction)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        if not integer(count, 1, 64) then return fail("COUNT_INVALID", "Quantité invalide.") end
        local candidates = {}
        for index, entry in ipairs(profile.bag) do
            if not entry.paid then table.insert(candidates, index) end
        end
        if #candidates == 0 then return fail("BAG_EMPTY", "Rien à faire tomber.") end
        local rng = rngFunction or math.random
        local dropped = {}
        for _ = 1, math.min(count, #candidates) do
            local roll = draw(rng)
            if roll == nil then return fail("RNG_INVALID", "Tirage indisponible.") end
            local pick = math.floor(roll * #candidates) + 1
            local index = table.remove(candidates, pick)
            table.insert(dropped, index)
        end
        table.sort(dropped, function(a, b) return a > b end)
        local items = {}
        for _, index in ipairs(dropped) do
            local entry = table.remove(profile.bag, index)
            table.insert(items, {id = entry.id, itemId = entry.itemId, value = entry.value, volume = entry.volume})
        end
        local value = 0
        for _, entry in ipairs(items) do value = value + entry.value end
        return true, {items = items, count = #items, value = value, message = #items .. " objet(s) tombé(s) de ton sac !"}
    end

    function model.noteSteal(profile)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        questProgress(profile, "steal", 1)
        return true, {}
    end

    function model.setPeaceful(profile, enabled)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        if type(enabled) ~= "boolean" then return fail("VALUE_INVALID", "Valeur invalide.") end
        profile.peaceful = enabled
        return true, {peaceful = enabled, message = enabled and "Mode paisible activé : personne ne peut te voler, et tu ne peux pas voler." or "Mode rivalité activé : attention à ton sac !"}
    end

    -- Duel outcome. Trophies and coins are granted once per finished duel; the
    -- server decides who won. Losers keep everything they collected.
    function model.duelResult(profile, won, coins)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        if type(won) ~= "boolean" or not integer(coins, 0, 1000000) then return fail("VALUE_INVALID", "Résultat invalide.") end
        if profile.duelsPlayed >= limits.count or profile.coins + coins > limits.coins or profile.trophies >= limits.contractScore then
            return fail("BALANCE_LIMIT", "Limite atteinte.")
        end
        profile.duelsPlayed = profile.duelsPlayed + 1
        if won then
            profile.duelsWon = profile.duelsWon + 1
            profile.trophies = profile.trophies + 1
            profile.coins = profile.coins + coins
            questProgress(profile, "duelWin", 1)
        end
        return true, {won = won, coins = won and coins or 0, trophies = profile.trophies,
            message = won and ("Victoire ! +1 trophée et +" .. coins .. " pièces.") or "Défaite… Tu gardes tout ce que tu as aspiré. Revanche ?"}
    end

    -- Missions: three per day. refreshQuests resets progress when the day changes.
    local function dailySet(day)
        local count = #Core.QUESTS
        local picks, seen = {}, {}
        for slot = 0, 2 do
            local index = ((day * 7 + slot * 3) % count) + 1
            while seen[index] do index = (index % count) + 1 end
            seen[index] = true
            table.insert(picks, Core.QUESTS[index])
        end
        return picks
    end
    model.dailySet = dailySet

    function model.refreshQuests(profile, day)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        if not integer(day, 0, 100000) then return fail("VALUE_INVALID", "Jour invalide.") end
        if profile.quests.day ~= day then
            profile.quests.day = day
            profile.quests.progress = {}
            profile.quests.claimed = {}
        end
        return true, {day = day}
    end

    function model.questBoard(profile, day)
        local board = {}
        local active = profile.quests.day == day
        for _, quest in ipairs(dailySet(day)) do
            table.insert(board, {id = quest.id, title = quest.title, kind = quest.kind, target = quest.target,
                coins = quest.coins, packs = quest.packs,
                progress = active and math.min(quest.target, profile.quests.progress[quest.id] or 0) or 0,
                claimed = active and profile.quests.claimed[quest.id] == true or false})
        end
        return board
    end

    function model.claimQuest(profile, questId, day)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        if profile.quests.day ~= day then return fail("QUEST_STALE", "Nouvelle journée : les missions ont changé.") end
        local quest
        for _, candidate in ipairs(dailySet(day)) do if candidate.id == questId then quest = candidate end end
        if not quest then return fail("QUEST_INVALID", "Mission inconnue.") end
        if profile.quests.claimed[quest.id] then return fail("QUEST_CLAIMED", "Récompense déjà récupérée.") end
        if (profile.quests.progress[quest.id] or 0) < quest.target then return fail("QUEST_INCOMPLETE", "Mission pas encore terminée.") end
        if profile.coins + quest.coins > limits.coins or profile.packs + quest.packs > limits.packs then
            return fail("BALANCE_LIMIT", "Limite atteinte : dépense d’abord tes ressources.")
        end
        profile.quests.claimed[quest.id] = true
        profile.coins = profile.coins + quest.coins
        profile.packs = profile.packs + quest.packs
        return true, {coins = quest.coins, packs = quest.packs, message = "Mission réussie : +" .. quest.coins .. " pièces" .. (quest.packs > 0 and (" et +" .. quest.packs .. " pack !") or " !")}
    end

    -- Market (same-server trading). Escrow removes the object from the seller's
    -- bag; delivering it to a buyer reuses collectItem so every rule applies.
    function model.marketTake(profile, instanceId)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        for index, entry in ipairs(profile.bag) do
            if entry.id == instanceId then
                if entry.paid then return fail("PAID_ITEM", "Les objets achetés en Robux ne se revendent pas.") end
                table.remove(profile.bag, index)
                -- The object may come back (cancelled sale, seller leaving): it must
                -- not be treated as a replayed capture.
                for position = #profile.recentCollectionIds, 1, -1 do
                    if profile.recentCollectionIds[position] == instanceId then table.remove(profile.recentCollectionIds, position) end
                end
                return true, {entry = {id = entry.id, itemId = entry.itemId, value = entry.value, volume = entry.volume}}
            end
        end
        return fail("ITEM_MISSING", "Cet objet n’est plus dans ton sac.")
    end

    function model.marketGive(profile, entry)
        if type(entry) ~= "table" then return fail("VALUE_INVALID", "Objet invalide.") end
        local ok, result = collectItem(profile, entry.itemId, entry.id, false, true)
        if not ok then return false, result end
        -- Market objects were already counted when first aspirated.
        profile.totalCollected = math.max(0, profile.totalCollected - 1)
        return true, result
    end

    function model.marketPay(profile, price)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        if not integer(price, 1, limits.coins) then return fail("VALUE_INVALID", "Prix invalide.") end
        if profile.coins < price then return fail("COINS_LOW", "Il te manque " .. (price - profile.coins) .. " pièces.") end
        profile.coins = profile.coins - price
        return true, {price = price}
    end

    function model.marketEarn(profile, price, refund)
        if not validProfile(profile) then return fail("PROFILE_INVALID", "Profil invalide.") end
        if not integer(price, 0, limits.coins) then return fail("VALUE_INVALID", "Prix invalide.") end
        if profile.coins + price > limits.coins then return fail("BALANCE_LIMIT", "Solde maximal atteint.") end
        profile.coins = profile.coins + price
        if not refund then questProgress(profile, "market", 1) end
        return true, {price = price}
    end

    function model.snapshot(profile)
        local stats = model.stats(profile)
        local volume, value = bagTotals(profile)
        local nextLevel = Catalog.Levels[profile.level + 1]
        local chassisName = "Aspirateur"
        for _, chassis in ipairs(Catalog.Chassis) do
            if profile.level >= chassis.minLevel then chassisName = chassis.name end
        end
        local state = {
            version = profile.version, level = profile.level, coins = profile.coins,
            bagCount = #profile.bag, bagVolume = volume, bagValue = value,
            capacity = stats.capacity, power = stats.power, range = stats.range,
            walkSpeed = stats.walkSpeed, captureMultiplier = stats.captureMultiplier,
            nextCost = nextLevel and nextLevel.cost or 0,
            nextLevel = nextLevel and profile.level + 1 or profile.level,
            chassisName = chassisName, album = clone(profile.album), albumCount = countMap(profile.album),
            ownedModules = clone(profile.ownedModules), equippedModule = profile.equippedModule,
            ownedCosmetics = clone(profile.ownedCosmetics), equippedCosmetic = profile.equippedCosmetic,
            packs = profile.packs, threads = profile.threads, pityRare = profile.pityRare,
            pityMythic = profile.pityMythic, totalSold = profile.totalSold,
            totalCollected = profile.totalCollected, vouchers = profile.vouchers,
            firstSale = profile.firstSale, tutorialGranted = profile.tutorialGranted,
            deliveries = clone(profile.deliveries), deliveryCount = 0,
            bestContractScore = profile.bestContractScore, contractsCompleted = profile.contractsCompleted,
            trophies = profile.trophies, duelsPlayed = profile.duelsPlayed, duelsWon = profile.duelsWon,
            peaceful = profile.peaceful, bagLevel = profile.bagLevel, bagName = stats.bagName,
            nextBagCost = Catalog.Bags[profile.bagLevel + 1] and Catalog.Bags[profile.bagLevel + 1].cost or 0,
            nextBagCapacity = Catalog.Bags[profile.bagLevel + 1] and Catalog.Bags[profile.bagLevel + 1].capacity or 0,
            nextBagName = Catalog.Bags[profile.bagLevel + 1] and Catalog.Bags[profile.bagLevel + 1].name or "",
            vaultPass = profile.vaultPass, bag = clone(profile.bag),
        }
        for _, count in pairs(profile.deliveries) do state.deliveryCount = state.deliveryCount + count end
        return state
    end

    return model
end

return Core
