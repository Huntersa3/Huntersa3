-- ASPI FOLIE: same-server market. A seller lists an object from their bag at a
-- fixed coin price; the object is held in escrow until bought, cancelled or the
-- seller leaves. Every coin and object movement goes through Core inside
-- ProfileStore:Update, so the market never creates value.
local Market = {}
Market.__index = Market

local MAX_LISTINGS_PER_PLAYER = 6
local MAX_PRICE = 1000000

local function integer(value, minimum, maximum)
    return type(value) == "number" and value == value and value >= minimum and value <= maximum and value == math.floor(value)
end

-- callbacks: now(), players, feedback(player, data), message(player, text, kind), state(player), spawn(fn), guid()
function Market.new(Config, store, core, callbacks)
    local self = setmetatable({}, Market)
    self.config = Config
    self.store = store
    self.core = core
    self.callbacks = callbacks
    self.listings = {}
    self.order = {}
    self.pendingPayouts = {}
    self.spawn = callbacks.spawn or task.spawn
    self.guid = callbacks.guid or function() return game:GetService("HttpService"):GenerateGUID(false) end
    return self
end

function Market:_live(userId)
    local player = self.callbacks.players:GetPlayerByUserId(userId)
    return player and player.Parent == self.callbacks.players and player or nil
end

function Market:_countFor(userId)
    local count = 0
    for _, listing in pairs(self.listings) do if listing.sellerUserId == userId then count = count + 1 end end
    return count
end

function Market:_remove(id)
    if not self.listings[id] then return end
    self.listings[id] = nil
    for index, candidate in ipairs(self.order) do
        if candidate == id then table.remove(self.order, index) break end
    end
end

function Market:List(player, instanceId, price)
    if type(instanceId) ~= "string" or #instanceId == 0 or #instanceId > 64 then return false, {message = "Objet invalide."} end
    if not integer(price, 1, MAX_PRICE) then return false, {message = "Choisis un prix entre 1 et 1 000 000 pièces."} end
    if self:_countFor(player.UserId) >= MAX_LISTINGS_PER_PLAYER then return false, {message = "Tu as déjà " .. MAX_LISTINGS_PER_PLAYER .. " objets en vente."} end
    local ok, result = self.store:Update(player, function(profile)
        return self.core.marketTake(profile, instanceId)
    end, true)
    if not ok then return false, {message = type(result) == "table" and result.message or "Mise en vente impossible."} end
    local id = self.guid()
    self.listings[id] = {id = id, sellerUserId = player.UserId, sellerName = player.DisplayName, entry = result.entry,
        price = price, createdAt = self.callbacks.now(), busy = false}
    table.insert(self.order, id)
    self.callbacks.state(player)
    return true, {id = id, message = "En vente au Marché pour " .. price .. " pièces !"}
end

function Market:_returnToSeller(listing)
    local seller = self:_live(listing.sellerUserId)
    if not seller then return false end
    local ok = self.store:Update(seller, function(profile)
        return self.core.marketGive(profile, listing.entry)
    end, true)
    return ok
end

function Market:Cancel(player, listingId)
    local listing = type(listingId) == "string" and self.listings[listingId] or nil
    if not listing or listing.sellerUserId ~= player.UserId then return false, {message = "Cette annonce n’existe plus."} end
    if listing.busy then return false, {message = "Quelqu’un est en train d’acheter cet objet."} end
    listing.busy = true
    local ok, result = self.store:Update(player, function(profile)
        return self.core.marketGive(profile, listing.entry)
    end, true)
    listing.busy = false
    if not ok then return false, {message = type(result) == "table" and result.message or "Fais de la place dans ton sac pour récupérer l’objet."} end
    self:_remove(listing.id)
    self.callbacks.state(player)
    return true, {message = "Annonce retirée : l’objet est de retour dans ton sac."}
end

function Market:Buy(player, listingId)
    local listing = type(listingId) == "string" and self.listings[listingId] or nil
    if not listing then return false, {message = "Cet objet a déjà été vendu."} end
    if listing.sellerUserId == player.UserId then return false, {message = "C’est ton propre objet : retire l’annonce pour le reprendre."} end
    if listing.busy then return false, {message = "Quelqu’un est déjà en train d’acheter cet objet."} end
    local seller = self:_live(listing.sellerUserId)
    if not seller then
        self:_remove(listing.id)
        return false, {message = "Le vendeur est parti."}
    end
    listing.busy = true
    local paid, payResult = self.store:Update(player, function(profile)
        return self.core.marketPay(profile, listing.price)
    end, true)
    if not paid then
        listing.busy = false
        return false, {message = type(payResult) == "table" and payResult.message or "Paiement impossible."}
    end
    local given, giveResult = self.store:Update(player, function(profile)
        return self.core.marketGive(profile, listing.entry)
    end, true)
    if not given then
        -- Refund: the object never left escrow.
        self.store:Update(player, function(profile) return self.core.marketEarn(profile, listing.price, true) end, true)
        listing.busy = false
        return false, {message = type(giveResult) == "table" and giveResult.message or "Pas assez de place dans ton sac."}
    end
    self:_remove(listing.id)
    local earned = self.store:Update(seller, function(profile)
        return self.core.marketEarn(profile, listing.price, false)
    end, true)
    if not earned then
        self.pendingPayouts[seller.UserId] = (self.pendingPayouts[seller.UserId] or 0) + listing.price
    end
    self.callbacks.message(seller, player.DisplayName .. " a acheté ton objet : +" .. listing.price .. " pièces !", "Success")
    self.callbacks.state(seller)
    self.callbacks.state(player)
    return true, {itemId = listing.entry.itemId, price = listing.price, message = "Acheté pour " .. listing.price .. " pièces !"}
end

function Market:Tick()
    for userId, amount in pairs(self.pendingPayouts) do
        local seller = self:_live(userId)
        if seller then
            local ok = self.store:Update(seller, function(profile) return self.core.marketEarn(profile, amount, false) end, true)
            if ok then self.pendingPayouts[userId] = nil; self.callbacks.state(seller) end
        else
            self.pendingPayouts[userId] = nil
        end
    end
end

function Market:Remove(player)
    for _, id in ipairs({table.unpack(self.order)}) do
        local listing = self.listings[id]
        if listing and listing.sellerUserId == player.UserId then
            self:_returnToSeller(listing)
            self:_remove(id)
        end
    end
    self.pendingPayouts[player.UserId] = nil
end

function Market:Snapshot(player)
    local entries = {}
    for _, id in ipairs(self.order) do
        local listing = self.listings[id]
        if listing then
            table.insert(entries, {id = listing.id, sellerUserId = listing.sellerUserId, sellerName = listing.sellerName,
                itemId = listing.entry.itemId, price = listing.price, mine = listing.sellerUserId == player.UserId, busy = listing.busy})
        end
    end
    return {listings = entries, maxListings = MAX_LISTINGS_PER_PLAYER}
end

return Market
