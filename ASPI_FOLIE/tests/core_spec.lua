-- Run from project root: texlua tests/core_spec.lua
-- Actual Roblox Studio/runtime verification is separate from these pure tests.
local scriptPath = arg and arg[0] or "tests/core_spec.lua"
local prefix = scriptPath:match("^(.*[/\\])tests[/\\][^/\\]+$") or ""
local Core = dofile(prefix .. "src/shared/Core.lua")
local Catalog = dofile(prefix .. "src/shared/Catalog.lua")
local core = Core.new(Catalog)
local passed = 0

local function eq(a, b, message)
    assert(a == b, (message or "Values differ") .. ": got " .. tostring(a) .. ", expected " .. tostring(b))
end
local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for key, value in pairs(a) do if not same(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end
local function good(ok, result)
    assert(ok, result and result.message or "Operation failed")
    return result
end
local function rejectedUnchanged(profile, operation, expectedCode)
    local before = Core.clone(profile)
    local ok, result = operation()
    eq(ok, false, "Expected refusal")
    if expectedCode then eq(result.code, expectedCode, "Refusal code") end
    assert(same(before, profile), "Refused operation mutated profile")
end
local function test(name, run)
    local ok, reason = pcall(run)
    if not ok then error("FAIL: " .. name .. "\n" .. tostring(reason), 0) end
    passed = passed + 1
    print("PASS " .. name)
end
local function rngPair(first, second)
    local calls = 0
    return function()
        calls = calls + 1
        return calls % 2 == 1 and first or (second or 0)
    end
end
local cheap = Catalog.Items.OBJ_C01
assert(cheap and cheap.minLevel == 1, "First tutorial item must exist and be level 1")

test("catalog counts and stable rarity definitions", function()
    eq(#Catalog.ItemOrder, 62)
    eq(#Catalog.Bags, 12)
    eq(#Catalog.Sectors, 7)
    eq(#Catalog.Levels, 30)
    eq(#Catalog.Cosmetics, 48)
    eq(#Catalog.Chassis, 7)
    local seen, byRarity = {}, {0, 0, 0, 0, 0, 0}
    for _, cosmetic in ipairs(Catalog.Cosmetics) do
        assert(not seen[cosmetic.id]); seen[cosmetic.id] = true
        byRarity[cosmetic.rarityIndex] = byRarity[cosmetic.rarityIndex] + 1
    end
    for index = 1, 6 do eq(byRarity[index], 8) end
end)

test("new profiles are independent and initially empty", function()
    local p, other = core.newProfile(), core.newProfile()
    eq(p.level, 1); eq(p.coins, 0); eq(p.packs, 0)
    eq(p.firstSale, false); eq(p.tutorialGranted, false)
    good(core.collect(p, cheap.id, "initial"))
    eq(#other.bag, 0); eq(other.album[cheap.id], nil)
end)

test("catalog price is authoritative and duplicate instance is refused", function()
    local p = core.newProfile()
    good(core.collect(p, cheap.id, "one"))
    eq(p.bag[1].value, cheap.value); eq(p.bag[1].volume, cheap.volume)
    eq(p.album[cheap.id], true); eq(p.totalCollected, 1)
    rejectedUnchanged(p, function() return core.collect(p, cheap.id, "one") end, "ALREADY_COLLECTED")
    p.recentCollectionIds = {}
    rejectedUnchanged(p, function() return core.collect(p, cheap.id, "one") end, "ALREADY_COLLECTED")
end)

test("invalid IDs and low levels cannot collect", function()
    local p = core.newProfile()
    for _, bad in ipairs({false, 10, {}, "", "NOT_AN_ITEM"}) do
        rejectedUnchanged(p, function() return core.collect(p, bad, "id") end, "ITEM_INVALID")
    end
    rejectedUnchanged(p, function() return core.collect(p, cheap.id, string.rep("x", 129)) end, "ITEM_INVALID")
    rejectedUnchanged(p, function() return core.collect(p, cheap.id, "bad\nID") end, "ITEM_INVALID")
    local high
    for _, id in ipairs(Catalog.ItemOrder) do if Catalog.Items[id].minLevel > 1 then high = id; break end end
    assert(high)
    rejectedUnchanged(p, function() return core.collect(p, high, "high") end, "LEVEL_LOW")
end)

test("full bag refuses atomically without album unlock", function()
    local p = core.newProfile()
    local capacity = core.stats(p).capacity
    for index = 1, math.floor(capacity / cheap.volume) do good(core.collect(p, cheap.id, "full" .. index)) end
    rejectedUnchanged(p, function() return core.collect(p, cheap.id, "overflow") end, "BAG_FULL")
    assert(core.snapshot(p).bagVolume <= capacity)
end)

test("first sale pays once, grants one pack, retains album", function()
    local p = core.newProfile()
    rejectedUnchanged(p, function() return core.sell(p) end, "BAG_EMPTY")
    good(core.collect(p, cheap.id, "sale1"))
    local result = good(core.sell(p))
    eq(result.bonus, 30); eq(result.packsGranted, 1); eq(result.count, 1)
    eq(p.coins, cheap.value + 30); eq(p.totalSold, cheap.value)
    eq(p.packs, 1); eq(p.firstSale, true); eq(#p.bag, 0); eq(p.album[cheap.id], true)
    rejectedUnchanged(p, function() return core.sell(p) end, "BAG_EMPTY")
    rejectedUnchanged(p, function() return core.collect(p, cheap.id, "sale1") end, "ALREADY_COLLECTED")
    good(core.collect(p, cheap.id, "sale2"))
    result = good(core.sell(p))
    eq(result.bonus, 0); eq(result.packsGranted, 0)
    eq(p.coins, cheap.value * 2 + 30); eq(p.packs, 1)
end)

test("currency overflow preserves bag and reward eligibility", function()
    local p = core.newProfile()
    good(core.collect(p, cheap.id, "cap"))
    p.coins = core.LIMITS.coins
    rejectedUnchanged(p, function() return core.sell(p) end, "BALANCE_LIMIT")
    p.coins = 0; p.packs = core.LIMITS.packs
    rejectedUnchanged(p, function() return core.sell(p) end, "BALANCE_LIMIT")
    eq(p.firstSale, false)
end)

test("forged bag values are rejected before economic mutation", function()
    local p = core.newProfile()
    good(core.collect(p, cheap.id, "forged"))
    p.bag[1].value = 999999
    rejectedUnchanged(p, function() return core.sell(p) end, "PROFILE_INVALID")
end)

test("upgrades use target-level price and enforce maximum", function()
    local p = core.newProfile()
    rejectedUnchanged(p, function() return core.upgrade(p) end, "COINS_LOW")
    p.coins = Catalog.Levels[2].cost
    good(core.upgrade(p)); eq(p.level, 2); eq(p.coins, 0)
    p.level = #Catalog.Levels
    rejectedUnchanged(p, function() return core.upgrade(p) end, "MAX_LEVEL")
end)

test("nonfinite and fractional canonical balances fail closed", function()
    for _, value in ipairs({-1, 0.5, math.huge, -math.huge, 0 / 0}) do
        local p = core.newProfile(); p.coins = value
        local ok, result = core.upgrade(p)
        eq(ok, false); eq(result.code, "PROFILE_INVALID")
    end
end)

test("modules require level, balance and ownership; only one is active", function()
    local p = core.newProfile()
    rejectedUnchanged(p, function() return core.buyModule(p, "BAD") end, "MODULE_INVALID")
    rejectedUnchanged(p, function() return core.equipModule(p, "MOD_08") end, "NOT_OWNED")
    rejectedUnchanged(p, function() return core.buyModule(p, "MOD_08") end, "LEVEL_LOW")
    p.level = 5
    rejectedUnchanged(p, function() return core.buyModule(p, "MOD_08") end, "COINS_LOW")
    p.coins = 10000
    local before = p.coins
    good(core.buyModule(p, "MOD_08")); eq(p.coins, before - Catalog.Modules.MOD_08.cost)
    rejectedUnchanged(p, function() return core.buyModule(p, "MOD_08") end, "ALREADY_OWNED")
    before = p.coins
    good(core.equipModule(p, "MOD_08")); eq(p.coins, before)
    eq(core.stats(p).capacity, math.ceil(Catalog.Bags[1].capacity * 1.2))
    eq(core.stats(p).walkSpeed, 16 * 0.95)
    good(core.equipModule(p, "MOD_01"))
    eq(core.stats(p).capacity, Catalog.Bags[1].capacity)
end)

test("switching to a smaller tank never deletes inventory", function()
    local p = core.newProfile(); p.level = 10; p.coins = 10000
    good(core.buyModule(p, "MOD_08")); good(core.equipModule(p, "MOD_08"))
    for index = 1, math.floor(core.stats(p).capacity / cheap.volume) do
        good(core.collect(p, cheap.id, "tank" .. index))
    end
    local savedBag = Core.clone(p.bag)
    good(core.buyModule(p, "MOD_09")); good(core.equipModule(p, "MOD_09"))
    assert(same(p.bag, savedBag)); assert(core.snapshot(p).bagVolume > core.stats(p).capacity)
    rejectedUnchanged(p, function() return core.collect(p, cheap.id, "extra") end, "BAG_FULL")
    good(core.sell(p))
end)

test("packs cannot be opened without earned packs", function()
    local p = core.newProfile(); p.coins = 100000
    rejectedUnchanged(p, function() return core.openPack(p, function() return 0 end) end, "PACKS_EMPTY")
end)

test("base random selection reaches each catalog rarity", function()
    local total, cumulative = 0, 0
    for _, weight in ipairs(Catalog.RarityWeights) do total = total + weight end
    for tier = 1, 6 do
        local p = core.newProfile(); p.packs = 1
        local roll = (cumulative + Catalog.RarityWeights[tier] / 2) / total
        local result = good(core.openPack(p, rngPair(roll, 0.999999)))
        eq(result.rarityIndex, tier); eq(Catalog.Items[result.itemId].rarityIndex, tier)
        eq(p.packs, 0); eq(p.deliveries[result.itemId], 1); eq(p.album[result.itemId], true)
        cumulative = cumulative + Catalog.RarityWeights[tier]
    end
end)

test("tenth below-rare draw uses conditional Rare+ weights", function()
    local p = core.newProfile(); p.packs = 10
    for _ = 1, 9 do eq(good(core.openPack(p, rngPair(0, 0))).rarityIndex, 1) end
    eq(p.pityRare, 9)
    local result = good(core.openPack(p, rngPair(0, 0)))
    eq(result.rarityIndex, 3); eq(result.guaranteed, "rare"); eq(p.pityRare, 0)
    for _, pair in ipairs({{0.74, 3}, {0.85, 4}, {0.975, 5}, {0.9995, 6}}) do
        p = core.newProfile(); p.packs = 1; p.pityRare = 9
        eq(good(core.openPack(p, rngPair(pair[1], 0))).rarityIndex, pair[2])
    end
end)

test("two hundredth missed Mythic is guaranteed, priority over Rare", function()
    local p = core.newProfile(); p.packs = 200
    for _ = 1, 199 do assert(good(core.openPack(p, rngPair(0, 0))).rarityIndex < 6) end
    eq(p.pityMythic, 199)
    local result = good(core.openPack(p, rngPair(0, 0)))
    eq(result.rarityIndex, 6); eq(result.guaranteed, "mythic")
    eq(p.pityMythic, 0); eq(p.pityRare, 0)
end)

test("duplicate objects grant threads but never coins or power", function()
    local p = core.newProfile(); p.packs = 2
    local first = good(core.openPack(p, rngPair(0, 0)))
    eq(first.duplicate, false); eq(p.threads, 0); eq(first.itemId, "OBJ_C01")
    local stats = core.stats(p)
    local second = good(core.openPack(p, rngPair(0, 0)))
    eq(second.duplicate, true); eq(second.threads, Catalog.DuplicateThreads[1])
    eq(p.threads, second.threads); eq(p.coins, 0); eq(p.deliveries.OBJ_C01, 2)
    assert(same(stats, core.stats(p)))
    good(core.claimDelivery(p, "OBJ_C01", "pack-claim-1")); eq(#p.bag, 1); eq(p.deliveries.OBJ_C01, 1)
    p.threads = 100000
    good(core.craftCosmetic(p, Catalog.Cosmetics[1].id)); good(core.equipCosmetic(p, Catalog.Cosmetics[1].id))
end)

test("RNG errors and boundary values preserve pack and pity", function()
    local p = core.newProfile(); p.packs = 1; p.pityRare = 9
    for _, value in ipairs({-0.1, 1, math.huge, 0 / 0}) do
        rejectedUnchanged(p, function() return core.openPack(p, function() return value end) end, "RNG_INVALID")
    end
    rejectedUnchanged(p, function() return core.openPack(p, function() error("failure") end) end, "RNG_INVALID")
    rejectedUnchanged(p, function() return core.openPack(p, rngPair(0, 1)) end, "RNG_INVALID")
end)

test("thread overflow cannot consume a duplicate pack", function()
    local p = core.newProfile(); p.packs = 2
    good(core.openPack(p, rngPair(0, 0))); p.threads = core.LIMITS.threads
    rejectedUnchanged(p, function() return core.openPack(p, rngPair(0, 0)) end, "BALANCE_LIMIT")
end)

test("crafting is deterministic, paid in threads, and cannot repeat", function()
    local p = core.newProfile()
    local cosmetic = Catalog.Cosmetics[48]
    rejectedUnchanged(p, function() return core.craftCosmetic(p, "invalid") end, "COSMETIC_INVALID")
    rejectedUnchanged(p, function() return core.equipCosmetic(p, cosmetic.id) end, "NOT_OWNED")
    rejectedUnchanged(p, function() return core.craftCosmetic(p, cosmetic.id) end, "THREADS_LOW")
    p.threads = cosmetic.craftThreads
    good(core.craftCosmetic(p, cosmetic.id)); eq(p.threads, 0); eq(p.coins, 0)
    rejectedUnchanged(p, function() return core.craftCosmetic(p, cosmetic.id) end, "ALREADY_OWNED")
    good(core.equipCosmetic(p, cosmetic.id)); eq(p.equippedCosmetic, cosmetic.id)
    good(core.equipCosmetic(p, "")); eq(p.equippedCosmetic, "")
end)

test("snapshots never expose mutable profile references or receipts", function()
    local p = core.newProfile(); good(core.collect(p, cheap.id, "snap"))
    p.receipts.private = true
    local state = core.snapshot(p)
    eq(state.bagCount, 1); eq(state.bagValue, cheap.value); eq(state.bagVolume, cheap.volume)
    eq(state.albumCount, 1); eq(state.receipts, nil); eq(state.recentCollectionIds, nil)
    state.album[cheap.id] = false; state.ownedModules.MOD_01 = false
    eq(p.album[cheap.id], true); eq(p.ownedModules.MOD_01, true)
end)

test("migration rejects future versions and invalid input", function()
    eq(core.migrate({version = Core.VERSION + 1}), nil)
    eq(core.migrate({version = "1"}), nil)
    eq(core.migrate(false), nil)
    assert(core.migrate(nil))
end)

test("migration sanitises nonfinite fields and canonicalises item values", function()
    local p = assert(core.migrate({
        level = 999, coins = math.huge, packs = -4, threads = 7.9,
        pityRare = 100, pityMythic = 999, totalSold = 1,
        bag = {{id = "m1", itemId = cheap.id, value = 999999, volume = -1},
            {id = "m1", itemId = cheap.id}, {id = "m2", itemId = "BAD"}},
        ownedModules = {MOD_08 = true, BAD = true}, equippedModule = "BAD",
        ownedCosmetics = {COS_01_01 = true, BAD = true},
        album = {BAD = true}, receipts = {purchase = true, denied = false},
    }))
    eq(p.level, 30); eq(p.coins, 0); eq(p.packs, 0); eq(p.threads, 7)
    eq(p.pityRare, 9); eq(p.pityMythic, 199)
    eq(#p.bag, 1); eq(p.bag[1].value, cheap.value); eq(p.bag[1].volume, cheap.volume)
    eq(p.firstSale, true); eq(p.tutorialGranted, true)
    eq(p.ownedModules.BAD, nil); eq(p.ownedCosmetics.BAD, nil); eq(p.album.BAD, nil)
    eq(p.receipts.purchase, true); eq(p.receipts.denied, nil)
    good(core.sell(p))
end)

test("migration preserves full bag despite capacity decrease", function()
    local p = core.newProfile(); p.level = 30; p.bagLevel = #Catalog.Bags
    for index = 1, 50 do good(core.collect(p, cheap.id, "preserve" .. index)) end
    p.level = 1; p.bagLevel = 1
    local migrated = assert(core.migrate(p))
    eq(#migrated.bag, 50)
    rejectedUnchanged(migrated, function() return core.collect(migrated, cheap.id, "full") end, "BAG_FULL")
end)

test("migration rejects oversized or sparse inventory without silent truncation", function()
    local p = core.newProfile()
    p.bag = {[2] = {id = "sparse", itemId = cheap.id}}
    eq(core.migrate(p), nil)
    p.bag = {}
    for index = 1, core.LIMITS.bag + 1 do p.bag[index] = {id = "large" .. index, itemId = cheap.id} end
    eq(core.migrate(p), nil)
end)

test("collection replay backstop is bounded and survives migration", function()
    local p = core.newProfile()
    for index = 1, 300 do
        good(core.collect(p, cheap.id, "history" .. index)); good(core.sell(p))
    end
    eq(#p.recentCollectionIds, core.LIMITS.recent)
    eq(p.recentCollectionIds[#p.recentCollectionIds], "history300")
    local migrated = assert(core.migrate(p))
    rejectedUnchanged(migrated, function() return core.collect(migrated, cheap.id, "history300") end, "ALREADY_COLLECTED")
end)

test("migration round-trip is deterministic and preserves all canonical data", function()
    local p = core.newProfile(); p.coins = 200; p.tutorialGranted = true
    good(core.collect(p, cheap.id, "roundtrip")); good(core.sell(p))
    good(core.openPack(p, rngPair(0.998, 0.5)))
    assert(same(p, assert(core.migrate(p))))
end)

test("rivalry: stolen objects leave the bag, paid deliveries never do", function()
    local p = core.newProfile(); p.tutorialGranted = true
    for index = 1, 5 do good(core.collect(p, cheap.id, "bag" .. index)) end
    p.deliveries[cheap.id] = 1
    good(core.claimDelivery(p, cheap.id, "paid-one"))
    eq(#p.bag, 6)
    local rolls = { 0.0, 0.5, 0.99 }
    local index = 0
    local result = good(core.dropFromBag(p, 3, function() index = index + 1; return rolls[index] end))
    eq(result.count, 3, "Three objects dropped")
    eq(#p.bag, 3)
    for _, entry in ipairs(result.items) do assert(entry.itemId == cheap.id and entry.value == cheap.value, "Dropped entries carry catalog values") end
    local paidStillThere = false
    for _, entry in ipairs(p.bag) do if entry.paid then paidStillThere = true end end
    assert(paidStillThere, "The paid object survived every drop")
    good(core.dropFromBag(p, 10, function() return 0 end))
    eq(#p.bag, 1, "Only the paid object remains")
    rejectedUnchanged(p, function() return core.dropFromBag(p, 3, function() return 0 end) end, "BAG_EMPTY")
    rejectedUnchanged(p, function() return core.dropFromBag(p, 0, function() return 0 end) end, "COUNT_INVALID")
    assert(same(p, assert(core.migrate(p))), "Profile stays canonical after drops")
end)

test("rivalry: duel results grant one trophy per win and persist", function()
    local p = core.newProfile()
    local win = good(core.duelResult(p, true, 40))
    eq(win.trophies, 1); eq(p.coins, 40); eq(p.duelsPlayed, 1); eq(p.duelsWon, 1)
    good(core.duelResult(p, false, 40))
    eq(p.trophies, 1, "A loss never removes trophies"); eq(p.coins, 40, "A loss never pays"); eq(p.duelsPlayed, 2)
    rejectedUnchanged(p, function() return core.duelResult(p, "yes", 40) end, "VALUE_INVALID")
    rejectedUnchanged(p, function() return core.duelResult(p, true, -1) end, "VALUE_INVALID")
    good(core.setPeaceful(p, true)); eq(p.peaceful, true)
    rejectedUnchanged(p, function() return core.setPeaceful(p, "true") end, "VALUE_INVALID")
    local migrated = assert(core.migrate(p))
    eq(migrated.trophies, 1); eq(migrated.peaceful, true); eq(migrated.duelsWon, 1)
    local snapshot = core.snapshot(migrated)
    eq(snapshot.trophies, 1); eq(snapshot.peaceful, true)
    local legacy = assert(core.migrate({ version = 1, level = 3, coins = 10 }))
    eq(legacy.trophies, 0); eq(legacy.peaceful, false, "Legacy profiles default to rivalry enabled")
end)

test("bags upgrade independently of the vacuum level", function()
    local p = core.newProfile(); p.coins = 10
    eq(core.stats(p).capacity, Catalog.Bags[1].capacity)
    rejectedUnchanged(p, function() return core.upgradeBag(p) end, "COINS_LOW")
    p.coins = 100000
    for tier = 2, #Catalog.Bags do
        good(core.upgradeBag(p)); eq(p.bagLevel, tier); eq(core.stats(p).capacity, Catalog.Bags[tier].capacity)
    end
    rejectedUnchanged(p, function() return core.upgradeBag(p) end, "MAX_BAG")
    eq(p.level, 1, "Bag upgrades never touch the vacuum level")
    local migrated = assert(core.migrate(p)); eq(migrated.bagLevel, #Catalog.Bags)
end)

test("vault loot bypasses the level gate; the pass is a one-time grant", function()
    local p = core.newProfile()
    local high
    for _, id in ipairs(Catalog.ItemOrder) do if Catalog.Items[id].minLevel > 1 then high = id; break end end
    rejectedUnchanged(p, function() return core.collect(p, high, "vault-no") end, "LEVEL_LOW")
    good(core.collect(p, high, "vault-yes", true)); eq(#p.bag, 1)
    local product = {kind = "vault", productId = 7, maxLevelCoins = 1000}
    good(core.grantPurchase(p, product, "receipt-vault-1")); eq(p.vaultPass, true)
    local before = p.coins
    good(core.grantPurchase(p, product, "receipt-vault-2")); eq(p.coins, before + 1000, "Second pass refunds coins")
    eq(assert(core.migrate(p)).vaultPass, true)
end)

test("missions rotate daily, track progress and pay once", function()
    local p = core.newProfile(); p.tutorialGranted = true
    good(core.refreshQuests(p, 100))
    local board = core.questBoard(p, 100); eq(#board, 3)
    local ids = {}
    for _, quest in ipairs(board) do assert(not ids[quest.id], "Distinct daily missions"); ids[quest.id] = true end
    for index = 1, 15 do good(core.collect(p, cheap.id, "quest" .. index)) end
    good(core.sell(p))
    local collectQuest
    for _, quest in ipairs(core.dailySet(100)) do if quest.kind == "collect" then collectQuest = quest end end
    if collectQuest then
        eq(math.min(collectQuest.target, p.quests.progress[collectQuest.id] or 0), math.min(collectQuest.target, 15))
    end
    rejectedUnchanged(p, function() return core.claimQuest(p, "nope", 100) end, "QUEST_INVALID")
    rejectedUnchanged(p, function() return core.claimQuest(p, board[1].id, 101) end, "QUEST_STALE")
    p.quests.progress[board[1].id] = board[1].target
    local coins = p.coins
    local result = good(core.claimQuest(p, board[1].id, 100)); eq(p.coins, coins + result.coins)
    rejectedUnchanged(p, function() return core.claimQuest(p, board[1].id, 100) end, "QUEST_CLAIMED")
    good(core.refreshQuests(p, 101)); eq(next(p.quests.claimed), nil, "A new day resets missions")
    assert(same(p, assert(core.migrate(p))))
end)

test("market escrow moves an object between profiles at the agreed price", function()
    local seller, buyer = core.newProfile(), core.newProfile()
    seller.tutorialGranted, buyer.tutorialGranted = true, true
    good(core.collect(seller, cheap.id, "market-1"))
    local taken = good(core.marketTake(seller, "market-1")); eq(#seller.bag, 0)
    rejectedUnchanged(seller, function() return core.marketTake(seller, "market-1") end, "ITEM_MISSING")
    rejectedUnchanged(buyer, function() return core.marketPay(buyer, 50) end, "COINS_LOW")
    buyer.coins = 60
    good(core.marketPay(buyer, 50)); eq(buyer.coins, 10)
    good(core.marketGive(buyer, taken.entry)); eq(#buyer.bag, 1); eq(buyer.album[cheap.id], true)
    rejectedUnchanged(buyer, function() return core.marketGive(buyer, taken.entry) end, "ALREADY_COLLECTED")
    good(core.marketEarn(seller, 50)); eq(seller.coins, 50)
    good(core.collect(seller, cheap.id, "market-2"))
    local back = good(core.marketTake(seller, "market-2"))
    good(core.marketGive(seller, back.entry), "A cancelled sale returns the object despite the replay backstop"); eq(#seller.bag, 1)
    seller.deliveries[cheap.id] = 1; good(core.claimDelivery(seller, cheap.id, "paid-x"))
    rejectedUnchanged(seller, function() return core.marketTake(seller, "paid-x") end, "PAID_ITEM")
    assert(same(buyer, assert(core.migrate(buyer))))
end)

print("\n" .. passed .. " economy tests passed (plain Lua; Roblox Studio execution not covered).")
