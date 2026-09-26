-- Fixed-equipment solo contracts. Collectible instances and rewards stay server-owned.
-- Contract bags never enter the persistent exploration inventory.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Contracts = {}
Contracts.__index = Contracts

local POOL = { "OBJ_C01", "OBJ_C02", "OBJ_C03", "OBJ_C04", "OBJ_U01", "OBJ_U02", "OBJ_U03" }
local TRIPLET = { "OBJ_C01", "OBJ_C03", "OBJ_U01" }
local TIME_EPSILON = 0.0001 -- Ignore floating-point subtraction noise, not meaningful play time.
local FIXED_STATS = {
    level = 6, power = 30, capacity = 30, range = 3,
    captureMultiplier = 1, walkSpeed = 16, coneMultiplier = 1,
}
local COLORS = {
    Color3.fromRGB(62, 203, 214), Color3.fromRGB(161, 133, 239),
    Color3.fromRGB(242, 176, 86), Color3.fromRGB(91, 208, 151),
    Color3.fromRGB(241, 131, 162), Color3.fromRGB(102, 166, 239),
    Color3.fromRGB(221, 201, 109), Color3.fromRGB(189, 158, 126),
}

local function copyStats()
    local stats = {}
    for key, value in pairs(FIXED_STATS) do stats[key] = value end
    return stats
end

local function rootOf(player)
    local character = player.Character
    if not character then return nil end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")
    if not root or not humanoid or humanoid.Health <= 0 then return nil end
    return root, humanoid, character
end

local function part(parent, name, position, size, color)
    local object = Instance.new("Part")
    object.Name = name
    object.Anchored = true
    object.Size = size
    object.Position = position
    object.Color = color
    object.Material = Enum.Material.SmoothPlastic
    object.TopSurface = Enum.SurfaceType.Smooth
    object.BottomSurface = Enum.SurfaceType.Smooth
    object.Parent = parent
    return object
end

local function label(parent, name, text, offset, width)
    local gui = Instance.new("BillboardGui")
    gui.Name = name
    gui.Adornee = parent
    gui.Size = UDim2.fromOffset(width or 260, 64)
    gui.StudsOffset = offset or Vector3.new(0, 4, 0)
    gui.AlwaysOnTop = false
    gui.MaxDistance = 90
    gui.Parent = parent
    local textLabel = Instance.new("TextLabel")
    textLabel.Name = "Text"
    textLabel.Size = UDim2.fromScale(1, 1)
    textLabel.BackgroundColor3 = Color3.fromRGB(24, 35, 51)
    textLabel.BackgroundTransparency = 0.15
    textLabel.TextColor3 = Color3.new(1, 1, 1)
    textLabel.Text = text
    textLabel.TextWrapped = true
    textLabel.Font = Enum.Font.GothamBold
    textLabel.TextSize = 16
    textLabel.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = textLabel
    return textLabel
end

function Contracts.new(world, Catalog, Config, store, core, callbacks)
    local self = setmetatable({
        world = world, catalog = Catalog, config = Config, store = store,
        core = core, callbacks = callbacks, rounds = {}, lanes = {},
        cooldowns = {}, recent = {}, competitionResults = {}, stopped = false,
    }, Contracts)
    for _, id in ipairs(POOL) do
        assert(Catalog.Items[id], "Missing contract item: " .. id)
        assert(Catalog.Items[id].minLevel <= FIXED_STATS.level, "Contract item above fixed level: " .. id)
    end
    local folder = Instance.new("Folder")
    folder.Name = "ContractLanes"
    folder.Parent = world.root
    self.folder = folder
    for index = 1, math.min(Config.MAX_PLAYERS or 8, 8) do
        local lane = { index = index, x = index * 28 - 126, z = 140, owner = nil }
        local model = Instance.new("Model")
        model.Name = "Lane_" .. index
        model.Parent = folder
        lane.model = model
        local tint = COLORS[index]
        part(model, "Floor", Vector3.new(lane.x, -0.5, 140), Vector3.new(24, 1, 40), Color3.fromRGB(46, 57, 71))
        part(model, "LeftWall", Vector3.new(lane.x - 12, 3, 140), Vector3.new(1, 6, 41), tint)
        part(model, "RightWall", Vector3.new(lane.x + 12, 3, 140), Vector3.new(1, 6, 41), tint)
        part(model, "BackWall", Vector3.new(lane.x, 3, 120), Vector3.new(24, 6, 1), tint)
        local entry = part(model, "LaneMarker", Vector3.new(lane.x, 0.1, 155), Vector3.new(18, 0.2, 1), tint)
        lane.label = label(entry, "LaneLabel", "CONTRAT SOLO " .. index .. "\nLibre", Vector3.new(0, 6, 0))
        lane.depotPosition = Vector3.new(lane.x, 1, 164)
        local depot = part(model, "Depot", Vector3.new(lane.x, -0.4, 164), Vector3.new(24, 1, 8), tint)
        label(depot, "DepotLabel", "DÉPÔT\nPasse ici pour vider la cuve", Vector3.new(0, 4, 0), 270)
        lane.slots = {}
        local columns = { -8, -3, 3, 8 }
        local rows = { 125, 133, 141, 149 }
        for slot = 1, 14 do
            local column = ((slot - 1) % 4) + 1
            local row = math.floor((slot - 1) / 4) + 1
            lane.slots[slot] = Vector3.new(lane.x + columns[column], 1.1, rows[row])
        end
        self.lanes[index] = lane
    end
    return self
end

function Contracts:Active(player)
    local round = self.rounds[player.UserId]
    return round ~= nil and round.phase == "active"
end

function Contracts:Stats(_player)
    return copyStats()
end

function Contracts:GetBagVolume(player)
    local round = self.rounds[player.UserId]
    return round and round.bagVolume or 0
end

function Contracts:GetBagCount(player)
    local round = self.rounds[player.UserId]
    return round and round.bagCount or 0
end

function Contracts:_feedback(player, kind, message)
    if player.Parent == Players then
        self.callbacks.feedback(player, { kind = kind, message = message })
    end
end

function Contracts:_state(player)
    if player.Parent == Players then self.callbacks.state(player) end
end

function Contracts:_spawnSlot(round, slot)
    if round.phase ~= "active" or self.stopped then return end
    local id = POOL[((round.spawnCursor - 1) % #POOL) + 1]
    round.spawnCursor = round.spawnCursor + 1
    local record = self.callbacks.registerLoot(id, round.lane.slots[slot], {
        OwnerUserId = round.player.UserId,
        ContractUserId = round.player.UserId,
        ContractId = round.id,
        ExpiresAt = Workspace:GetServerTimeNow() + round.duration + 30,
    })
    if record and record.id then
        round.loot[record.id] = { record = record, slot = slot }
        round.slotIds[slot] = record.id
    else
        -- Register may briefly fail when the exploration room is at its spawn cap.
        round.refills[slot] = round.elapsed + 1
    end
end

function Contracts:Start(player)
    if self.stopped then return false, { message = "Les contrats sont fermés pour le moment." } end
    if not self.store:Get(player) then return false, { message = "Ton profil doit terminer son chargement." } end
    if self.store.Ready then
        local ready, reason = self.store:Ready(player)
        if not ready then return false, { message = reason or "Ton profil ne peut pas encore enregistrer un contrat." } end
    end
    local userId = player.UserId
    if self.rounds[userId] and self.rounds[userId].phase == "uncertain" then
        return false, { message = self.rounds[userId].rewardMessage, persistenceUncertain = true }
    end
    if self.rounds[userId] then return false, { message = "Ton contrat est déjà en cours ou sa récompense est en cours de sauvegarde." } end
    if (self.cooldowns[userId] or 0) > os.clock() then
        return false, { message = "Prochain contrat dans " .. math.ceil(self.cooldowns[userId] - os.clock()) .. " s." }
    end
    local root, humanoid, character = rootOf(player)
    if not root then return false, { message = "Attends que ton personnage soit prêt." } end
    local lane
    for _, candidate in ipairs(self.lanes) do
        if not candidate.owner then lane = candidate break end
    end
    if not lane then return false, { message = "Toutes les pistes sont occupées. Réessaie dans un instant." } end
    local round = {
        id = HttpService:GenerateGUID(false), player = player, phase = "active", lane = lane,
        character = character, originalCFrame = root.CFrame, startedAt = os.clock(), elapsed = 0,
        duration = self.config.CONTRACT_SECONDS or 90,
        lastSnapshot = 0, score = 0, captures = 0, bagCount = 0, bagVolume = 0,
        scored = {}, triplet = {}, activeWindows = {}, windowCount = 0,
        spawnCursor = 1, loot = {}, slotIds = {}, refills = {}, firstCaptureAt = nil, lastCaptureAt = nil,
    }
    self.rounds[userId] = round
    self.recent[userId] = nil
    lane.owner = userId
    lane.label.Text = "CONTRAT SOLO " .. lane.index .. "\n" .. player.DisplayName
    root.CFrame = CFrame.new(lane.x, 4, 155)
    root.AssemblyLinearVelocity = Vector3.zero
    humanoid.WalkSpeed = FIXED_STATS.walkSpeed
    if self.world.EquipVacuum then self.world:EquipVacuum(player, FIXED_STATS.level, "", "") end
    for slot = 1, #lane.slots do self:_spawnSlot(round, slot) end
    self:_feedback(player, "Info", "90 s : aspire et vide ta cuve au dépôt ! Équipement identique pour tous. Reste actif pour gagner le bon.")
    self:_state(player)
    return true, { message = "Contrat solo lancé : 90 secondes !" }
end

function Contracts:CanCollect(player, record)
    local round = self.rounds[player.UserId]
    if not round or round.phase ~= "active" then return false, "Tu n'as pas de contrat actif." end
    if os.clock() - round.startedAt >= round.duration then return false, "Le contrat est terminé." end
    local root, _, character = rootOf(player)
    if not root or character ~= round.character then return false, "Ton personnage n'est plus dans ce contrat." end
    local position = root.Position
    if math.abs(position.X - round.lane.x) > 12.5 or position.Z < 119 or position.Z > 169
        or position.Y < -1 or position.Y > 12 then
        return false, "Retourne dans ta piste pour aspirer les objets du contrat."
    end
    if not record or record.contractUserId ~= player.UserId or not round.loot[record.id] then
        return false, "Cet objet n'appartient pas à ton contrat."
    end
    if record.ownerUserId and record.ownerUserId ~= 0 and record.ownerUserId ~= player.UserId then
        return false, "Cet objet est réservé à un autre joueur."
    end
    if round.scored[record.id] then return false, "Cet objet a déjà été compté." end
    local item = record.item
    if not item or item.minLevel > FIXED_STATS.level then return false, "Niveau de l'aspirateur insuffisant." end
    if round.bagVolume + item.volume > FIXED_STATS.capacity then
        return false, "Cuve pleine : passe au dépôt de ta piste."
    end
    return true
end

function Contracts:Collect(player, record)
    local allowed, reason = self:CanCollect(player, record)
    if not allowed then return false, { message = reason } end
    local round = self.rounds[player.UserId]
    local item = record.item
    local entry = round.loot[record.id]
    round.scored[record.id] = true
    round.loot[record.id] = nil
    round.slotIds[entry.slot] = nil
    round.refills[entry.slot] = round.elapsed + 0.5
    round.bagCount = round.bagCount + 1
    round.bagVolume = round.bagVolume + item.volume
    round.captures = round.captures + 1
    round.score = round.score + 10
    round.triplet[item.id] = (round.triplet[item.id] or 0) + 1
    local tripletReady = true
    for _, id in ipairs(TRIPLET) do
        if (round.triplet[id] or 0) < 1 then tripletReady = false end
    end
    if tripletReady then
        for _, id in ipairs(TRIPLET) do round.triplet[id] = round.triplet[id] - 1 end
        round.score = round.score + 20
        local names = {}
        for _, id in ipairs(TRIPLET) do names[#names + 1] = self.catalog.Items[id].name end
        self:_feedback(player, "Success", "Trio " .. table.concat(names, " + ") .. " : +20 points !")
    end
    local capturedAt = math.max(0, os.clock() - round.startedAt)
    round.firstCaptureAt = round.firstCaptureAt or capturedAt
    round.lastCaptureAt = capturedAt
    local window = math.floor((capturedAt + TIME_EPSILON) / 5)
    if not round.activeWindows[window] then
        round.activeWindows[window] = true
        round.windowCount = round.windowCount + 1
    end
    self.callbacks.removeLoot(record.id)
    self:_state(player)
    return true, { message = "+10 points", score = round.score, itemId = item.id, contract = true }
end

function Contracts:_cleanLoot(round)
    for id in pairs(round.loot) do self.callbacks.removeLoot(id) end
    round.loot = {}
    round.refills = {}
    round.slotIds = {}
    round.bagCount = 0
    round.bagVolume = 0
end

function Contracts:_releaseLane(round, restore)
    self:_cleanLoot(round)
    if round.lane and round.lane.owner == round.player.UserId then
        round.lane.owner = nil
        round.lane.label.Text = "CONTRAT SOLO " .. round.lane.index .. "\nLibre"
    end
    if restore then
        local root, humanoid, character = rootOf(round.player)
        if root and character == round.character then
            root.CFrame = round.originalCFrame
            root.AssemblyLinearVelocity = Vector3.zero
            local profile = self.store:Get(round.player)
            local stats = profile and self.core.stats(profile)
            humanoid.WalkSpeed = stats and stats.walkSpeed or self.config.BASE_SPEED or 16
            if profile and self.world.EquipVacuum then
                self.world:EquipVacuum(round.player, profile.level, profile.equippedCosmetic, profile.equippedModule)
            end
        end
    end
end

local function recordReceipt(profile, key)
    profile.receipts = profile.receipts or {}
    -- Only contract receipt keys may be pruned. Purchase receipts are never touched.
    local contractKeys = {}
    for existing in pairs(profile.receipts) do
        if type(existing) == "string" and string.sub(existing, 1, 9) == "contract:" then
            contractKeys[#contractKeys + 1] = existing
        end
    end
    table.sort(contractKeys)
    while #contractKeys >= 100 do
        profile.receipts[table.remove(contractKeys, 1)] = nil
    end
    profile.receipts[key] = true
end

function Contracts:_tryReward(round)
    if round.rewardBusy or round.phase ~= "pending" or self.stopped then return end
    if round.player.Parent ~= Players or not self.store:Get(round.player) then return end
    round.rewardBusy = true
    task.spawn(function()
        -- A durable clone transaction prevents a failed save from granting local currency.
        local ran, ok, result = pcall(function()
            return self.store:Update(round.player, function(profile)
                profile.receipts = profile.receipts or {}
                if profile.receipts[round.rewardKey] then
                    return true, { coins = round.rewardCoins, vouchers = 1, alreadyGranted = true,
                        bestScore = profile.bestContractScore or 0, contractsCompleted = profile.contractsCompleted or 0 }
                end
                profile.coins = profile.coins + round.rewardCoins
                local vouchers = (profile.vouchers or 0) + 1
                local perPack = self.config.VOUCHERS_PER_PACK or 3
                local packs = math.floor(vouchers / perPack)
                local limits = self.core.LIMITS or { coins = 1000000000, packs = 100000, receipts = 2000 }
                if profile.coins > limits.coins or (profile.packs or 0) + packs > limits.packs then
                    return false, { code = "BALANCE_LIMIT", message = "Récompense en attente : utilise des pièces ou ouvre des packs pour libérer ton solde." }
                end
                if (profile.contractsCompleted or 0) >= (limits.count or 1000000000)
                    or round.score > (limits.contractScore or 100000) then
                    return false, { code = "SCORE_LIMIT", message = "Ce résultat nécessite une vérification avant de pouvoir être enregistré." }
                end
                profile.vouchers = vouchers % perPack
                profile.packs = (profile.packs or 0) + packs
                local newBest = round.score > (profile.bestContractScore or 0)
                profile.bestContractScore = math.max(profile.bestContractScore or 0, round.score)
                profile.contractsCompleted = (profile.contractsCompleted or 0) + 1
                recordReceipt(profile, round.rewardKey)
                local receiptCount = 0
                for _ in pairs(profile.receipts) do receiptCount = receiptCount + 1 end
                if receiptCount > limits.receipts then
                    return false, { code = "RECEIPT_LIMIT", message = "Récompense en attente : l'historique du profil nécessite une vérification." }
                end
                return true, { coins = round.rewardCoins, vouchers = 1, packs = packs,
                    bestScore = profile.bestContractScore, contractsCompleted = profile.contractsCompleted, newBest = newBest }
            end, true)
        end)
        round.rewardBusy = false
        if self.rounds[round.player.UserId] ~= round or round.phase ~= "pending" then return end
        if ran and ok then
            round.phase = "complete"
            self.recent[round.player.UserId] = {
                active = false, phase = "complete", score = round.score,
                captures = round.captures, coins = round.rewardCoins, vouchers = 1,
                packs = result and result.packs or 0, expiresAt = os.clock() + 20,
                bestScore = result and result.bestScore or round.score,
                newBest = result and result.newBest or false,
                message = "Contrat terminé : +" .. round.rewardCoins .. " pièces et +1 bon !",
            }
            self.competitionResults[round.player.UserId] = {
                player = round.player, name = round.player.DisplayName, score = round.score,
                phase = "complete", expiresAt = os.clock() + 180,
            }
            self.rounds[round.player.UserId] = nil
            if self.callbacks.recordBest then
                -- Ranking availability must never roll back a durably earned reward.
                pcall(self.callbacks.recordBest, round.player, result and result.bestScore or round.score)
            end
            self:_feedback(round.player, "Success", self.recent[round.player.UserId].message)
            self:_state(round.player)
        elseif ran and type(result) == "table" and result.persistenceUncertain then
            -- The backend may already have committed this reward. The store has
            -- suspended this session: retrying here cannot confirm or safely grant it.
            round.phase = "uncertain"
            round.rewardMessage = result.message or "Sauvegarde indéterminée. Reconnecte-toi dans deux minutes pour vérifier ton solde."
            round.nextRewardAttempt = nil
            self:_feedback(round.player, "Error", round.rewardMessage)
            self:_state(round.player)
        else
            round.nextRewardAttempt = os.clock() + 2
            if not round.warnedSave then
                round.warnedSave = true
                local explanation = ran and type(result) == "table" and result.code and result.message
                    or "Récompense en attente de sauvegarde. Nouvelle tentative automatique : reste connecté."
                self:_feedback(round.player, "Info", explanation)
                self:_state(round.player)
            end
        end
    end)
end

function Contracts:_finish(round)
    if round.phase ~= "active" then return end
    local userId = round.player.UserId
    round.phase = "pending"
    self.cooldowns[userId] = os.clock() + (self.config.CONTRACT_COOLDOWN or 15)
    self:_releaseLane(round, true)
    local windowsRequired = math.ceil((self.config.CONTRACT_ACTIVE_SECONDS or 45) / 5)
    local participationSpan = round.firstCaptureAt and (round.lastCaptureAt - round.firstCaptureAt) or 0
    local capturesRequired = self.config.CONTRACT_CAPTURES_REQUIRED or 12
    if round.captures < capturesRequired or round.windowCount < windowsRequired
        or participationSpan + TIME_EPSILON < (self.config.CONTRACT_ACTIVE_SECONDS or 45) then
        self.rounds[userId] = nil
        self.recent[userId] = {
            active = false, phase = "unqualified", score = round.score, captures = round.captures,
            coins = 0, vouchers = 0, expiresAt = os.clock() + 20,
            message = "Manche terminée. Pour le bon : " .. capturesRequired .. " captures, " .. windowsRequired .. " périodes actives et " .. (self.config.CONTRACT_ACTIVE_SECONDS or 45) .. " s entre la première et la dernière capture.",
        }
        self:_feedback(round.player, "Info", self.recent[userId].message)
        self:_state(round.player)
        return
    end
    round.rewardCoins = 20 + math.min(40, math.floor(round.score / 25))
    -- Timestamp prefix makes old contract-only receipt pruning deterministic.
    round.rewardKey = "contract:" .. tostring(os.time()) .. ":" .. round.id
    round.nextRewardAttempt = 0
    self:_state(round.player)
    self:_tryReward(round)
end

function Contracts:Snapshot(player)
    local round = self.rounds[player.UserId]
    if not round then
        local recent = self.recent[player.UserId]
        if recent and recent.expiresAt > os.clock() then
            local snapshot = {}
            for key, value in pairs(recent) do if key ~= "expiresAt" then snapshot[key] = value end end
            snapshot.cooldown = math.max(0, math.ceil((self.cooldowns[player.UserId] or 0) - os.clock()))
            return snapshot
        end
        return {
            active = false, phase = "idle",
            bestScore = (self.store:Get(player) or {}).bestContractScore or 0,
            cooldown = math.max(0, math.ceil((self.cooldowns[player.UserId] or 0) - os.clock())),
        }
    end
    return {
        active = round.phase == "active", phase = round.phase,
        name = "Contrat solo", score = round.score, captures = round.captures,
        remaining = math.max(0, math.ceil(round.duration - round.elapsed)),
        duration = round.duration, bagCount = round.bagCount, bagVolume = round.bagVolume,
        capacity = FIXED_STATS.capacity, activeWindows = round.windowCount,
        bestScore = (self.store:Get(player) or {}).bestContractScore or 0,
        participationSpan = round.firstCaptureAt and math.floor(round.lastCaptureAt - round.firstCaptureAt + TIME_EPSILON) or 0,
        participationRequired = self.config.CONTRACT_ACTIVE_SECONDS or 45,
        windowsRequired = math.ceil((self.config.CONTRACT_ACTIVE_SECONDS or 45) / 5),
        capturesRequired = self.config.CONTRACT_CAPTURES_REQUIRED or 12, lane = round.lane.index,
        rewardPending = round.phase == "pending",
        rewardUncertain = round.phase == "uncertain",
        requiresReconnect = round.phase == "uncertain",
        message = round.rewardMessage or (round.phase == "pending" and "Sauvegarde de la récompense…" or "Aspire et passe au dépôt pour vider la cuve."),
    }
end

function Contracts:Leaderboard()
    local entries, seen = {}, {}
    local function add(userId, player, score, phase, remaining)
        if player.Parent ~= Players then return end
        local profile = self.store:Get(player)
        entries[#entries + 1] = {
            userId = userId, name = player.DisplayName, score = score,
            bestScore = profile and profile.bestContractScore or 0,
            phase = phase, remaining = remaining or 0, verified = phase == "complete",
        }
        seen[userId] = true
    end
    for userId, round in pairs(self.rounds) do
        add(userId, round.player, round.score, round.phase, math.max(0, math.ceil(round.duration - round.elapsed)))
    end
    for userId, result in pairs(self.competitionResults) do
        if not seen[userId] and result.expiresAt > os.clock() then add(userId, result.player, result.score, result.phase) end
    end
    table.sort(entries, function(a, b)
        if a.score == b.score then return a.userId < b.userId end
        return a.score > b.score
    end)
    for index, entry in ipairs(entries) do entry.rank = index end
    return { entries = entries, scope = "server", message = "Défis en cours et derniers résultats — équipement identique." }
end

function Contracts:Tick(_dt)
    if self.stopped then return end
    for userId, round in pairs(self.rounds) do
        if round.player.Parent ~= Players then
            self:Remove(round.player)
        elseif round.phase == "active" then
            local root, _, character = rootOf(round.player)
            if not root or character ~= round.character then
                self:Remove(round.player)
            else
                -- Real server elapsed time keeps a round at 90 seconds even during a stall.
                -- Active windows are only marked by successful captures, never by waiting.
                round.elapsed = math.max(0, os.clock() - round.startedAt)
                if round.elapsed >= round.duration then
                    self:_finish(round)
                else
                    local offset = root.Position - round.lane.depotPosition
                    local flatDistance = Vector3.new(offset.X, 0, offset.Z).Magnitude
                    if flatDistance <= 5 and math.abs(offset.Y) <= 7 and round.bagCount > 0 then
                        round.bagCount = 0
                        round.bagVolume = 0
                        self:_feedback(round.player, "Info", "Cuve vidée ! Retourne aspirer : les points sont déjà comptés.")
                        self:_state(round.player)
                    end
                    for slot, when in pairs(round.refills) do
                        if round.elapsed >= when then
                            round.refills[slot] = nil
                            self:_spawnSlot(round, slot)
                        end
                    end
                    if round.elapsed - round.lastSnapshot >= 1 then
                        round.lastSnapshot = round.elapsed
                        self:_state(round.player)
                    end
                end
            end
        elseif round.phase == "pending" and os.clock() >= (round.nextRewardAttempt or 0) then
            self:_tryReward(round)
        end
    end
    local now = os.clock()
    for userId, recent in pairs(self.recent) do
        if recent.expiresAt <= now then self.recent[userId] = nil end
    end
    for userId, untilTime in pairs(self.cooldowns) do
        if untilTime <= now then self.cooldowns[userId] = nil end
    end
    for userId, result in pairs(self.competitionResults) do
        if result.expiresAt <= now or result.player.Parent ~= Players then self.competitionResults[userId] = nil end
    end
end

function Contracts:Remove(player)
    local round = self.rounds[player.UserId]
    if round then
        if player.Parent == Players and (round.phase == "pending" or round.phase == "uncertain") then
            -- A completed round is already outside its lane. Respawning must not
            -- erase a save retry or hide an uncertain result. A true disconnect is
            -- removed immediately here or by the next Tick after PlayerRemoving.
            return
        end
        -- Death, respawn, or disconnect cancels the unpersisted round. No partial reward.
        round.phase = "cancelled"
        self:_releaseLane(round, false)
        self.rounds[player.UserId] = nil
        self.cooldowns[player.UserId] = os.clock() + (self.config.CONTRACT_COOLDOWN or 15)
        if player.Parent == Players then
            self:_feedback(player, "Info", "Contrat interrompu. Ta collection et tes pièces sont conservées.")
            self:_state(player)
        end
    end
    if player.Parent ~= Players then
        self.cooldowns[player.UserId] = nil
        self.recent[player.UserId] = nil
        self.competitionResults[player.UserId] = nil
    end
end

function Contracts:StopAll()
    self.stopped = true
    for _, round in pairs(self.rounds) do
        round.phase = "cancelled"
        self:_releaseLane(round, true)
    end
    self.rounds = {}
end

return Contracts
