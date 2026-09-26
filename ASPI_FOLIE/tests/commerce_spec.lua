-- Run: texlua tests/commerce_spec.lua. Deterministic API/DataStore fakes only.
local Commerce = dofile("src/server/Commerce.lua")
local Catalog = dofile("src/shared/Catalog.lua")
local Core = dofile("src/shared/Core.lua")
local core = Core.new(Catalog)
local passed = 0
local function eq(a, b) assert(a == b, tostring(a) .. " != " .. tostring(b)) end
local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then error("FAIL " .. name .. ": " .. tostring(err)) end
    passed = passed + 1; print("PASS " .. name)
end
local function setup()
    local config = {MONETIZATION_ENABLED = true}
    local productConfig = {Enabled = true, PromptReceiptLimit = 18000, ReceiptWaitSeconds = 2,
        Products = {
            {id = "coins", productId = 101, enabled = true, kind = "coins", amount = 500, name = "500 pièces"},
            {id = "item", productId = 102, enabled = true, kind = "item", itemId = "OBJ_R01", amount = 1},
            {id = "style", productId = 103, enabled = true, kind = "cosmetic", cosmeticId = Catalog.Cosmetics[1].id, duplicateThreads = 100},
            {id = "level", productId = 104, enabled = true, kind = "level", amount = 1, maxLevelCoins = 5000, name = "+1 niveau"},
            {id = "retired", productId = 105, enabled = false, kind = "coins", amount = 100, name = "Ancien lot"},
        }}
    local player = {UserId = 42}
    local players = {current = player}
    function players:GetPlayerByUserId(id) if self.current and self.current.UserId == id then return self.current end end
    local store = {profile = core.newProfile(), updates = 0, mode = "LIVE", loaded = true}
    store.saved = core.clone(store.profile)
    function store:Get(_) return self.loaded and self.profile or nil end
    function store:Mode(_) return self.mode end
    function store:Ready(_) return self.loaded and not self.busy and not self.suspended, "Sauvegarde indisponible." end
    function store:Update(_, fn, durable)
        eq(durable, true)
        self.updates = self.updates + 1
        if self.busy or self.suspended then return false, {message = "Sauvegarde indisponible."} end
        local candidate = core.clone(self.profile)
        local ok, result = fn(candidate)
        if not ok then return false, result end
        if self.failNext then self.failNext = false; return false, {message = "Storage failed"} end
        self.saved = core.clone(candidate)
        if self.loseResponse then
            self.loseResponse = false; self.suspended = true
            return false, {persistenceUncertain = true, message = "Reconnecte-toi."}
        end
        self.profile = candidate
        return true, result
    end
    local market = {prompts = {}, infoCalls = 0, price = 17}
    function market:GetProductInfoAsync(id, infoType)
        eq(infoType, "Product")
        self.infoCalls = self.infoCalls + 1
        if self.onInfo then self.onInfo() end
        if self.infoError then error("info unavailable") end
        if self.badInfo then return self.badInfo end
        return {ProductId = id, PriceInRobux = self.price, IsForSale = true}
    end
    function market:PromptProductPurchase(p, id)
        if self.promptError then error("prompt failure") end
        table.insert(self.prompts, {player = p, id = id})
    end
    market.PromptProductPurchaseFinished = {}
    function market.PromptProductPurchaseFinished:Connect(fn) self.fn = fn; return {} end
    local clock = {now = 100}
    local events = {}
    local deps = {marketplace = market, players = players, now = function() return clock.now end,
        wait = function(seconds) clock.now = clock.now + seconds; if clock.onWait then clock.onWait() end end,
        warn = function() end, guid = function() clock.guid = (clock.guid or 0) + 1; return "g" .. clock.guid end,
        productInfoType = "Product", granted = "GRANTED", pending = "PENDING"}
    local callbacks = {feedback = function(_, data) events[#events + 1] = data end, state = function() end}
    local commerce = Commerce.new(Catalog, config, productConfig, store, core, callbacks, deps)
    return commerce, store, market, player, players, clock, events, config, productConfig, deps
end
local function receipt(productId, purchaseId)
    return {PlayerId = 42, ProductId = productId or 101, PurchaseId = purchaseId or "r1"}
end

test("all 67 zero-ID presets stay hidden and cannot prompt", function()
    local _, store, _, player, _, _, _, config, _, deps = setup()
    local products = dofile("src/shared/ProductConfig.lua")
    eq(#products.Products, 67)
    local commerce = Commerce.new(Catalog, config, products, store, core, {}, deps)
    eq(#commerce:Snapshot(player).offers, 0)
    eq(commerce:Prompt(player, "coins_small"), false)
end)

test("duplicate numeric product IDs are refused", function()
    local _, store, _, _, _, _, _, config, products, deps = setup()
    products.Products[2].productId = 101
    eq(pcall(Commerce.new, Catalog, config, products, store, core, {}, deps), false)
end)

test("unrecognized random product kinds are refused", function()
    local _, store, _, _, _, _, _, config, products, deps = setup()
    products.Products[1].kind = "random_pack"
    eq(pcall(Commerce.new, Catalog, config, products, store, core, {}, deps), false)
end)

test("receipt and coin grant commit together and replay only once", function()
    local commerce, store = setup()
    eq(commerce:ProcessReceipt(receipt()), "GRANTED")
    eq(store.profile.coins, 500)
    eq(store.saved.receipts["purchase:r1"], true)
    eq(commerce:ProcessReceipt(receipt()), "GRANTED")
    eq(store.profile.coins, 500)
    eq(store.updates, 1)
end)

test("distinct purchases of the same SKU grant distinct fixed amounts", function()
    local commerce, store = setup()
    eq(commerce:ProcessReceipt(receipt(101, "first")), "GRANTED")
    eq(commerce:ProcessReceipt(receipt(101, "second")), "GRANTED")
    eq(store.profile.coins, 1000)
end)

test("failed durable save never acknowledges or mutates visible rewards", function()
    local commerce, store = setup()
    store.failNext = true
    eq(commerce:ProcessReceipt(receipt()), "PENDING")
    eq(store.profile.coins, 0)
    eq(store.profile.receipts["purchase:r1"], nil)
    eq(commerce:ProcessReceipt(receipt()), "GRANTED")
    eq(store.profile.coins, 500)
end)

test("ambiguous commit resumes from durable receipt after reconnect without duplicate", function()
    local commerce, store = setup()
    store.loseResponse = true
    eq(commerce:ProcessReceipt(receipt()), "PENDING")
    eq(store.profile.coins, 0)
    eq(store.saved.coins, 500)
    store.profile = core.clone(store.saved); store.suspended = false
    eq(commerce:ProcessReceipt(receipt()), "GRANTED")
    eq(store.profile.coins, 500)
    eq(store.updates, 1)
end)

test("retired mapping and globally disabled storefront still honor paid receipts", function()
    local commerce, store, _, player, _, _, _, config = setup()
    config.MONETIZATION_ENABLED = false
    eq(commerce:Prompt(player, "retired"), false)
    eq(commerce:ProcessReceipt(receipt(105)), "GRANTED")
    eq(store.profile.coins, 100)
end)

test("unknown product and malformed receipts remain unacknowledged", function()
    local commerce, store = setup()
    eq(commerce:ProcessReceipt(receipt(999)), "PENDING")
    eq(commerce:ProcessReceipt({PlayerId = 42, ProductId = 101}), "PENDING")
    eq(commerce:ProcessReceipt({PlayerId = -4, ProductId = 101, PurchaseId = "bad"}), "PENDING")
    eq(commerce:ProcessReceipt({PlayerId = 42, ProductId = 101, PurchaseId = string.rep("x", 97)}), "PENDING")
    eq(store.updates, 0)
end)

test("disconnected buyer is retried on next join", function()
    local commerce, store, _, player, players = setup()
    players.current = nil
    eq(commerce:ProcessReceipt(receipt()), "PENDING")
    eq(store.updates, 0)
    players.current = player
    eq(commerce:ProcessReceipt(receipt()), "GRANTED")
end)

test("receipt waits for asynchronous join profile load", function()
    local commerce, store, _, _, _, clock = setup()
    store.loaded = false
    clock.onWait = function() store.loaded = true end
    eq(commerce:ProcessReceipt(receipt()), "GRANTED")
    assert(clock.now > 100)
    eq(store.profile.coins, 500)
end)

test("receipt wait is bounded if profile never becomes ready", function()
    local commerce, store, _, _, _, clock = setup()
    store.loaded = false
    eq(commerce:ProcessReceipt(receipt()), "PENDING")
    eq(clock.now, 102)
    eq(store.updates, 0)
end)

test("Studio SESSION and DEVELOPMENT can never acknowledge real purchases", function()
    local commerce, store, _, player = setup()
    for _, mode in ipairs({"SESSION", "DEVELOPMENT"}) do
        store.mode = mode
        eq(commerce:ProcessReceipt(receipt()), "PENDING")
        eq(commerce:Prompt(player, "coins"), false)
    end
    eq(store.updates, 0)
end)

test("fixed-item payment works with low level, full bag and expired world item", function()
    local commerce, store = setup()
    for index = 1, core.stats(store.profile).capacity do
        assert(core.collect(store.profile, "OBJ_C01", "full" .. index))
    end
    eq(commerce:ProcessReceipt(receipt(102)), "GRANTED")
    eq(store.profile.level, 1)
    eq(store.profile.deliveries.OBJ_R01, 1)
    eq(store.profile.album.OBJ_R01, nil)
    -- No world reference or expiration appears in the receipt promise.
end)

test("claim fails with full bag and preserves permanent delivery", function()
    local commerce, store, _, player = setup()
    eq(commerce:ProcessReceipt(receipt(102)), "GRANTED")
    for index = 1, core.stats(store.profile).capacity do assert(core.collect(store.profile, "OBJ_C01", "full" .. index)) end
    eq(commerce:Claim(player, "OBJ_R01"), false)
    eq(store.profile.deliveries.OBJ_R01, 1)
    assert(core.sell(store.profile))
    assert(commerce:Claim(player, "OBJ_R01"))
    eq(store.profile.deliveries.OBJ_R01, nil)
    eq(store.profile.album.OBJ_R01, true)
    eq(store.profile.bag[1].paid, true)
    eq(store.profile.level, 1)
end)

test("paid item sale alone never creates a paid random pack", function()
    local commerce, store, _, player = setup()
    assert(commerce:ProcessReceipt(receipt(102)) == "GRANTED")
    assert(commerce:Claim(player, "OBJ_R01"))
    assert(core.sell(store.profile))
    eq(store.profile.packs, 0)
    eq(store.profile.firstSale, false)
    assert(core.collect(store.profile, "OBJ_C01", "earned"))
    assert(core.sell(store.profile))
    eq(store.profile.packs, 1)
    eq(store.profile.firstSale, true)
end)

test("claim storage failure preserves delivery and does not unlock album", function()
    local commerce, store, _, player = setup()
    eq(commerce:ProcessReceipt(receipt(102)), "GRANTED")
    store.failNext = true
    eq(commerce:Claim(player, "OBJ_R01"), false)
    eq(store.profile.deliveries.OBJ_R01, 1)
    eq(store.profile.album.OBJ_R01, nil)
end)

test("fixed level upgrades immediately without spending coins", function()
    local commerce, store = setup()
    eq(commerce:ProcessReceipt(receipt(104)), "GRANTED")
    eq(store.profile.level, 2)
    eq(store.profile.coins, 0)
    eq(commerce:ProcessReceipt(receipt(104)), "GRANTED")
    eq(store.profile.level, 2)
end)

test("late level receipt at maximum grants advertised fixed compensation", function()
    local commerce, store, _, player = setup()
    store.profile.level = 30
    eq(commerce:Prompt(player, "level"), false)
    eq(commerce:ProcessReceipt(receipt(104)), "GRANTED")
    eq(store.profile.level, 30)
    eq(store.profile.coins, 5000)
end)

test("fixed cosmetic grants precisely its ID with deterministic duplicate threads", function()
    local commerce, store, _, player = setup()
    local cosmeticId = Catalog.Cosmetics[1].id
    eq(commerce:ProcessReceipt(receipt(103, "c1")), "GRANTED")
    eq(store.profile.ownedCosmetics[cosmeticId], true)
    eq(commerce:Prompt(player, "style"), false)
    eq(commerce:ProcessReceipt(receipt(103, "c2")), "GRANTED")
    eq(store.profile.threads, 100)
    eq(store.profile.packs, 0)
end)

test("snapshot includes real numeric product IDs and excludes retired offers", function()
    local commerce, _, market, player = setup()
    commerce:RefreshOffers()
    local snapshot = commerce:Snapshot(player)
    eq(#snapshot.offers, 4)
    eq(snapshot.offers[1].productId, 101)
    eq(snapshot.offers[1].priceRobux, market.price)
    eq(snapshot.offers[1].priceIsEstimate, true)
    eq(snapshot.offers[1].available, true)
end)

test("server validates price and allows at most one active prompt", function()
    local commerce, _, market, player = setup()
    assert(commerce:Prompt(player, "coins"))
    eq(market.infoCalls, 1)
    eq(#market.prompts, 1)
    eq(commerce:Prompt(player, "level"), false)
    eq(#market.prompts, 1)
end)

test("prompt finish only unlocks UI and never grants purchases", function()
    local commerce, store, market, player, _, clock = setup()
    commerce:Bind()
    assert(commerce:Prompt(player, "coins"))
    market.PromptProductPurchaseFinished.fn(42, 101, true)
    eq(store.profile.coins, 0)
    eq(store.updates, 0)
    clock.now = clock.now + 5
    assert(commerce:Prompt(player, "coins"))
    eq(market.ProcessReceipt(receipt()), "GRANTED")
    eq(store.profile.coins, 500)
end)

test("failed or malformed price metadata prevents prompting", function()
    for _, badInfo in ipairs({{}, {PriceInRobux = 0, IsForSale = true},
        {PriceInRobux = 10, IsForSale = false}, {PriceInRobux = math.huge, IsForSale = true},
        {PriceInRobux = 10, IsForSale = true, ProductId = 999}}) do
        local commerce, _, market, player = setup()
        market.badInfo = badInfo
        eq(commerce:Prompt(player, "coins"), false)
        eq(#market.prompts, 0)
    end
    local commerce, _, market, player = setup()
    market.infoError = true
    eq(commerce:Prompt(player, "coins"), false)
    eq(#market.prompts, 0)
end)

test("disconnect or profile busy during product-info yield prevents prompt", function()
    local commerce, _, market, player, players = setup()
    market.onInfo = function() players.current = nil end
    eq(commerce:Prompt(player, "coins"), false)
    eq(#market.prompts, 0)
    local second, store, m2, p2 = setup()
    m2.onInfo = function() store.busy = true end
    eq(second:Prompt(p2, "coins"), false)
    eq(#m2.prompts, 0)
end)

test("preemptive ledger closure leaves a reserve for already-paid receipts", function()
    local commerce, store, _, player = setup()
    for i = 1, 18000 do store.profile.receipts["purchase:old" .. i] = true end
    eq(commerce:Prompt(player, "coins"), false)
    eq(commerce:ProcessReceipt(receipt()), "GRANTED")
    eq(store.profile.receipts["purchase:old1"], true)
    eq(store.profile.coins, 500)
end)

test("hard ledger limit never prunes old payments or acknowledges missing grant", function()
    local commerce, store = setup()
    for i = 1, core.LIMITS.receipts do store.profile.receipts["purchase:old" .. i] = true end
    eq(commerce:ProcessReceipt(receipt()), "PENDING")
    eq(store.profile.coins, 0)
    eq(store.profile.receipts["purchase:old1"], true)
    eq(commerce:ProcessReceipt(receipt(101, "old1")), "GRANTED")
end)

test("profile migration preserves deliveries, paid provenance and competitive records", function()
    local profile = core.newProfile()
    assert(core.grantPurchase(profile, {kind = "item", itemId = "OBJ_R01", amount = 1}, "delivery"))
    assert(core.claimDelivery(profile, "OBJ_R01", "claimed"))
    profile.deliveries.OBJ_R01 = 5
    profile.bestContractScore, profile.contractsCompleted = 470, 9
    local restored = assert(core.migrate(profile))
    eq(restored.deliveries.OBJ_R01, 5)
    eq(restored.bag[1].paid, true)
    eq(restored.bestContractScore, 470)
    eq(restored.contractsCompleted, 9)
    local snapshot = core.snapshot(restored)
    eq(snapshot.deliveryCount, 5)
    snapshot.deliveries.OBJ_R01 = 999
    eq(restored.deliveries.OBJ_R01, 5)
    eq(snapshot.receipts, nil)
end)

test("legacy version 1 profiles gain delivery and contract fields", function()
    local restored = assert(core.migrate({version = 1, coins = 42}))
    eq(restored.version, 3)
    eq(restored.coins, 42)
    eq(next(restored.deliveries), nil)
    eq(restored.bestContractScore, 0)
    eq(restored.contractsCompleted, 0)
end)

test("migration refuses unknown or malformed paid deliveries instead of deleting them", function()
    local profile = core.newProfile()
    profile.deliveries.UNKNOWN_REMOVED_ITEM = 1
    eq(core.migrate(profile), nil)
    profile.deliveries = {OBJ_C01 = 1.5}
    eq(core.migrate(profile), nil)
end)

test("receipt waits for a temporarily unknown persistence mode", function()
    local commerce, store, _, _, _, clock = setup()
    store.mode = nil
    clock.onWait = function() store.mode = "LIVE" end
    eq(commerce:ProcessReceipt(receipt()), "GRANTED")
    assert(clock.now > 100)
end)

test("configuration is snapshotted and callbacks cannot undo a persisted delivery", function()
    local commerce, store, _, _, _, _, _, _, products = setup()
    products.Products[1].amount = 999999
    commerce.callbacks.feedback = function() error("client disconnected") end
    commerce.callbacks.state = function() error("render failed") end
    eq(commerce:ProcessReceipt(receipt()), "GRANTED")
    eq(store.saved.coins, 500)
end)

local function realStoreHarness()
    local _, _, market, player, players, clock, _, config, products, deps = setup()
    local ProfileStore = dofile("src/server/ProfileStore.lua")
    local backend = {calls = 0}
    function backend:UpdateAsync(_, transform)
        self.calls = self.calls + 1
        local nextValue = transform(core.clone(self.value))
        if nextValue ~= nil then self.value = core.clone(nextValue) end
        if self.failAfter then self.failAfter = false; error("lost response") end
        return core.clone(nextValue)
    end
    local storeConfig = {DATASTORE_NAME = "CommerceTest", STUDIO_DATASTORE_NAME = "CommerceDevTest",
        STUDIO_PERSISTENCE = false, LEASE_SECONDS = 120, SAVE_RETRIES = 1}
    local generation = 0
    local function newStore()
        generation = generation + 1
        return ProfileStore.new(storeConfig, core, {backend = backend, isStudio = false, autoStart = false,
            now = function() return math.floor(clock.now) end, monotonic = function() return clock.now end,
            wait = deps.wait, spawn = function(fn) fn() end, warn = function() end,
            guid = function() return "commerce-test-session-" .. generation end})
    end
    local store = newStore()
    assert(store:Load(player))
    local commerce = Commerce.new(Catalog, config, products, store, core, {}, deps)
    return commerce, store, backend, player, clock, newStore, config, products, deps
end

test("real ProfileStore atomically persists purchase contents and receipt under its lease", function()
    local commerce, store, backend, player = realStoreHarness()
    eq(commerce:ProcessReceipt(receipt()), "GRANTED")
    eq(store:Get(player).coins, 500)
    eq(backend.value.profile.coins, 500)
    eq(backend.value.profile.receipts["purchase:r1"], true)
    eq(backend.value.revision, 2)
    eq(commerce:ProcessReceipt(receipt()), "GRANTED")
    eq(backend.value.revision, 2)
end)

test("real lost response, lease expiry and fresh session cannot duplicate a paid grant", function()
    local commerce, store, backend, player, clock, newStore, config, products, deps = realStoreHarness()
    backend.failAfter = true
    eq(commerce:ProcessReceipt(receipt()), "PENDING")
    eq(store:Get(player).coins, 0)
    eq(backend.value.profile.coins, 500)
    eq(store:Save(player, true), false)
    store:Remove(player)
    clock.now = clock.now + 121
    local restored = newStore()
    assert(restored:Load(player))
    local nextCommerce = Commerce.new(Catalog, config, products, restored, core, {}, deps)
    eq(nextCommerce:ProcessReceipt(receipt()), "GRANTED")
    eq(restored:Get(player).coins, 500)
    eq(backend.value.profile.coins, 500)
end)

print("Commerce: " .. passed .. " tests passed; real Roblox billing not exercised.")
