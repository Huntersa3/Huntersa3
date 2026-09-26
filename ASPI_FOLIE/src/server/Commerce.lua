-- One server-owned ProcessReceipt handler for deterministic developer products.
-- Never award purchases from PromptProductPurchaseFinished or a client remote.
local Commerce = {}
Commerce.__index = Commerce

local function integer(value, low, high)
    return type(value) == "number" and value == value and value == math.floor(value)
        and value >= low and value <= high
end
local function idString(value, maxLength)
    return type(value) == "string" and #value > 0 and #value <= (maxLength or 96) and not value:find("%c")
end
local function clone(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for k, v in pairs(value) do result[k] = clone(v) end
    return result
end
local function fail(code, message)
    return false, {code = code, message = message}
end
local function countMap(map)
    local count = 0
    for _ in pairs(map or {}) do count = count + 1 end
    return count
end

function Commerce.new(catalog, config, productConfig, store, core, callbacks, deps)
    deps = deps or {}
    local self = setmetatable({}, Commerce)
    self.catalog, self.config, self.store, self.core = catalog, config, store, core
    self.products = clone(productConfig)
    self.callbacks = callbacks or {}
    self.marketplace = deps.marketplace or game:GetService("MarketplaceService")
    self.players = deps.players or game:GetService("Players")
    self.now, self.wait = deps.now or os.clock, deps.wait or task.wait
    self.warn = deps.warn or warn
    self.guid = deps.guid or function() return game:GetService("HttpService"):GenerateGUID(false) end
    self.productInfoType = deps.productInfoType or Enum.InfoType.Product
    self.granted = deps.granted or Enum.ProductPurchaseDecision.PurchaseGranted
    self.pending = deps.pending or Enum.ProductPurchaseDecision.NotProcessedYet
    self.byId, self.byProduct, self.prices, self.prompting, self.lastPrompt, self.processing = {}, {}, {}, {}, {}, {}
    self.order = {}
    self.bound = false
    local cosmetics = {}
    for _, cosmetic in ipairs(catalog.Cosmetics) do cosmetics[cosmetic.id] = cosmetic end
    for _, product in ipairs(self.products.Products or {}) do
        assert(idString(product.id, 64) and not self.byId[product.id], "Duplicate/invalid commerce SKU")
        assert(integer(product.productId, 0, 9007199254740991), "Invalid Developer Product ID")
        if product.kind == "coins" then
            assert(integer(product.amount, 1, 1000000), "Invalid fixed coin amount")
        elseif product.kind == "level" then
            assert(product.amount == 1 and integer(product.maxLevelCoins, 1, 1000000), "Invalid level product")
        elseif product.kind == "item" then
            assert(catalog.Items[product.itemId] and product.amount == 1, "Invalid fixed item product")
            product.name = product.name or catalog.Items[product.itemId].name
        elseif product.kind == "cosmetic" then
            assert(cosmetics[product.cosmeticId] and integer(product.duplicateThreads, 1, 1000000), "Invalid fixed cosmetic product")
            product.name = product.name or cosmetics[product.cosmeticId].name
        elseif product.kind == "vault" then
            assert(integer(product.maxLevelCoins, 1, 1000000), "Vault pass needs a duplicate compensation")
            product.name = product.name or "Pass Chambre forte"
        else error("Commerce accepts deterministic products only") end
        assert(idString(product.name, 160), "Product name required")
        self.byId[product.id] = product
        if product.productId > 0 then
            assert(not self.byProduct[product.productId], "Developer Product ID must map to exactly one immutable grant")
            self.byProduct[product.productId] = product
            table.insert(self.order, product.id)
        end
    end
    assert(integer(self.products.PromptReceiptLimit or 18000, 1, (core.LIMITS.receipts or 20000) - 100),
        "Receipt prompt threshold must leave a fulfillment reserve")
    return self
end

function Commerce:_connected(player)
    return player and self.players:GetPlayerByUserId(player.UserId) == player
end

function Commerce:_feedback(player, kind, message, data)
    if self:_connected(player) and self.callbacks.feedback then
        local payload = data or {}
        payload.kind, payload.message = kind, message
        pcall(self.callbacks.feedback, player, payload)
    end
end

function Commerce:_state(player)
    if self:_connected(player) and self.callbacks.state then pcall(self.callbacks.state, player) end
end

function Commerce:_enabled(player)
    if not self.config.MONETIZATION_ENABLED or not self.products.Enabled then
        return false, "Boutique Robux non configurée."
    end
    if self.store:Mode(player) ~= "LIVE" then
        return false, "Achats Robux indisponibles dans cette session de test."
    end
    local profile = self.store:Get(player)
    if not profile then return false, "Profil en cours de chargement." end
    if countMap(profile.receipts) >= (self.products.PromptReceiptLimit or 18000) then
        return false, "Boutique temporairement fermée pour maintenance de ton historique d'achats."
    end
    return true
end

function Commerce:_eligible(profile, product)
    if product.kind == "coins" and profile.coins + product.amount > self.core.LIMITS.coins then
        return false, "Dépense des pièces avant cet achat."
    elseif product.kind == "level" and profile.level >= #self.catalog.Levels then
        return false, "Ton aspirateur est déjà au niveau maximal."
    elseif product.kind == "item" and (profile.deliveries[product.itemId] or 0) >= self.core.LIMITS.deliveries - 100 then
        return false, "Retire tes livraisons avant cet achat."
    elseif product.kind == "cosmetic" and profile.ownedCosmetics[product.cosmeticId] then
        return false, "Tu possèdes déjà ce style."
    end
    return true
end

function Commerce:_price(product)
    local ok, info = pcall(function()
        -- Current API; legacy fallback supports older Studio versions.
        if self.marketplace.GetProductInfoAsync then
            return self.marketplace:GetProductInfoAsync(product.productId, self.productInfoType)
        end
        return self.marketplace:GetProductInfo(product.productId, self.productInfoType)
    end)
    if not ok or type(info) ~= "table" or not integer(info.PriceInRobux, 1, 1000000000)
        or info.IsForSale ~= true or (info.ProductId ~= nil and info.ProductId ~= product.productId) then
        self.prices[product.id] = nil
        return nil, "Ce produit est actuellement indisponible sur Roblox."
    end
    self.prices[product.id] = {value = info.PriceInRobux, fetchedAt = self.now()}
    return info.PriceInRobux
end

function Commerce:RefreshOffers()
    if not self.config.MONETIZATION_ENABLED or not self.products.Enabled then return end
    for _, id in ipairs(self.order) do
        local product = self.byId[id]
        if product.enabled then self:_price(product) end
    end
end

-- Non-yielding. The native Roblox confirmation remains the authoritative price
-- for regional/personalized pricing. No hardcoded price is sent to the client.
function Commerce:Snapshot(player)
    local enabled, reason = self:_enabled(player)
    local result = {enabled = enabled, reason = reason, offers = {}}
    local profile = self.store:Get(player)
    for _, id in ipairs(self.order) do
        local product = self.byId[id]
        if product.enabled then
            local cached = self.prices[id]
            local eligible, unavailable = false, reason
            if profile then eligible, unavailable = self:_eligible(profile, product) end
            table.insert(result.offers, {id = id, productId = product.productId, name = product.name, description = product.description,
                kind = product.kind, itemId = product.itemId, cosmeticId = product.cosmeticId,
                amount = product.amount, maxLevelCoins = product.maxLevelCoins,
                priceRobux = cached and cached.value or nil,
                priceIsEstimate = true,
                available = enabled and eligible and cached ~= nil,
                reason = unavailable or (not cached and "Prix Roblox en cours de vérification." or nil)})
        end
    end
    if #result.offers == 0 then result.enabled = false; result.reason = "Boutique Robux non configurée." end
    return result
end

function Commerce:Prompt(player, skuId)
    if not self:_connected(player) then return fail("PLAYER_ABSENT", "Joueur déconnecté.") end
    local enabled, why = self:_enabled(player)
    if not enabled then return fail("SHOP_DISABLED", why) end
    local ready, err = self.store:Ready(player)
    if not ready then return fail("PROFILE_BUSY", err) end
    local product = type(skuId) == "string" and self.byId[skuId]
    if not product or product.productId <= 0 or not product.enabled then return fail("PRODUCT_INVALID", "Produit indisponible.") end
    local eligible, reason = self:_eligible(self.store:Get(player), product)
    if not eligible then return fail("PRODUCT_INELIGIBLE", reason) end
    local userId, clock = player.UserId, self.now()
    local pending = self.prompting[userId]
    if pending and clock - pending.startedAt < (self.products.PromptTimeout or 120) then
        return fail("PROMPT_OPEN", "Termine d'abord la fenêtre d'achat ouverte.")
    end
    if clock - (self.lastPrompt[userId] or -100000) < (self.products.PromptCooldown or 4) then
        return fail("RATE_LIMIT", "Attends quelques secondes avant un autre achat.")
    end
    local lock = {productId = product.productId, startedAt = clock}
    self.prompting[userId], self.lastPrompt[userId] = lock, clock
    local price, priceError = self:_price(product)
    local function clear() if self.prompting[userId] == lock then self.prompting[userId] = nil end end
    if not price then clear(); return fail("PRICE_UNAVAILABLE", priceError) end
    -- DataStore readiness/eligibility can change while GetProductInfo yields.
    local stillReady, readyError = self.store:Ready(player)
    local stillEnabled, enableError = self:_enabled(player)
    if not self:_connected(player) or not stillReady or not stillEnabled then
        clear(); return fail("PROFILE_BUSY", readyError or enableError or "Session fermée.")
    end
    eligible, reason = self:_eligible(self.store:Get(player), product)
    if not eligible then clear(); return fail("PRODUCT_INELIGIBLE", reason) end
    local ok, promptError = pcall(function() self.marketplace:PromptProductPurchase(player, product.productId) end)
    if not ok then
        clear(); self.warn("ASPI purchase prompt failed: " .. tostring(promptError))
        return fail("PROMPT_FAILED", "La fenêtre Roblox n'a pas pu s'ouvrir. Aucun achat attribué.")
    end
    self:_feedback(player, "PurchasePrompt", "Vérifie le contenu et le prix final dans la fenêtre Roblox.")
    return true, {message = "Fenêtre d'achat Roblox ouverte.", productId = product.productId}
end

function Commerce:ProcessReceipt(receipt)
    if type(receipt) ~= "table" or not integer(receipt.PlayerId, 1, 9007199254740991)
        or not integer(receipt.ProductId, 1, 9007199254740991) or not idString(receipt.PurchaseId, 96) then
        self.warn("ASPI malformed developer product receipt")
        return self.pending
    end
    local product = self.byProduct[receipt.ProductId]
    -- Never gate paid receipts on storefront enabled/price/current world state.
    if not product then self.warn("ASPI unknown product receipt: " .. receipt.ProductId); return self.pending end
    if self.processing[receipt.PurchaseId] then return self.pending end
    self.processing[receipt.PurchaseId] = true
    local executed, decision = pcall(function()
        local player = self.players:GetPlayerByUserId(receipt.PlayerId)
        if not player then return self.pending end
        local deadline = self.now() + (self.products.ReceiptWaitSeconds or 20)
        while self:_connected(player) do
            local mode = self.store:Mode(player)
            if mode == "SESSION" or mode == "DEVELOPMENT" then return self.pending end
            local profile = self.store:Get(player)
            if mode == "LIVE" and profile and profile.receipts["purchase:" .. receipt.PurchaseId] then return self.granted end
            if mode == "LIVE" and profile and self.store:Ready(player) then break end
            if self.now() >= deadline then return self.pending end
            self.wait(0.25)
        end
        if not self:_connected(player) then return self.pending end
        local ok, result = self.store:Update(player, function(profile)
            return self.core.grantPurchase(profile, product, receipt.PurchaseId)
        end, true)
        if not ok then
            self:_feedback(player, "Error", type(result) == "table" and result.message
                or "Achat en attente de sauvegarde. Reconnecte-toi pour reprendre la livraison.")
            return self.pending
        end
        -- Callbacks/character changes cannot invalidate a durable grant.
        self:_feedback(player, "PurchaseGranted", result.message or "Achat livré !", result)
        self:_state(player)
        return self.granted
    end)
    self.processing[receipt.PurchaseId] = nil
    if not executed then self.warn("ASPI receipt processing failed: " .. tostring(decision)); return self.pending end
    return decision
end

function Commerce:Claim(player, itemId)
    if not self:_connected(player) then return fail("PLAYER_ABSENT", "Joueur déconnecté.") end
    if not idString(itemId, 40) then return fail("ITEM_INVALID", "Objet inconnu.") end
    local instanceId = "delivery:" .. self.guid()
    local ok, result = self.store:Update(player, function(profile)
        return self.core.claimDelivery(profile, itemId, instanceId)
    end, true)
    if ok then
        self:_feedback(player, "DeliveryClaimed", result.message, result)
        self:_state(player)
    end
    return ok, result
end

function Commerce:Bind()
    assert(not self.bound, "Commerce:Bind must be called once")
    self.bound = true
    -- This project has exactly one receipt handler. Do not install another one.
    self.marketplace.ProcessReceipt = function(receipt) return self:ProcessReceipt(receipt) end
    self.finishedConnection = self.marketplace.PromptProductPurchaseFinished:Connect(function(userId, productId, _purchased)
        local pending = self.prompting[userId]
        if pending and pending.productId == productId then self.prompting[userId] = nil end
        -- Closing a prompt NEVER proves payment and NEVER grants a benefit.
    end)
end

function Commerce:Remove(player)
    self.prompting[player.UserId], self.lastPrompt[player.UserId] = nil, nil
end

return Commerce
