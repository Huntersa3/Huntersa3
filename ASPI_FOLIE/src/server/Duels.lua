-- ASPI FOLIE: consensual 1v1 duels. Both players keep their own equipment and
-- collect the shared room loot; the higher collected value after DUEL_SECONDS
-- wins a trophy and a coin bonus. Scores, timers and rewards are server-owned.
local Duels = {}
Duels.__index = Duels

local INVITE_SECONDS = 25

local function integer(value, minimum, maximum)
    return type(value) == "number" and value == value and value >= minimum and value <= maximum and value == math.floor(value)
end

-- callbacks: now(), players (service with GetPlayers/GetPlayerByUserId), feedback(player, data),
-- message(player, text, kind), state(player), busy(player) -> reason|nil, recordTrophies(player, count)
function Duels.new(Config, store, core, callbacks)
    local self = setmetatable({}, Duels)
    self.config = Config
    self.store = store
    self.core = core
    self.callbacks = callbacks
    self.invites = {}   -- [targetUserId] = {from = userId, fromName = string, expiresAt = number}
    self.rounds = {}    -- [userId] = round (shared table for both players)
    self.cooldowns = {} -- [userId] = time when a new duel may start
    self.seconds = math.max(20, tonumber(Config.DUEL_SECONDS) or 60)
    self.spawn = callbacks.spawn or task.spawn
    return self
end

function Duels:_now() return self.callbacks.now() end

function Duels:Active(player)
    return player and self.rounds[player.UserId] or nil
end

function Duels:_live(userId)
    local player = self.callbacks.players:GetPlayerByUserId(userId)
    return player and player.Parent == self.callbacks.players and player or nil
end

function Duels:_available(player)
    if self.rounds[player.UserId] then return false, "Un duel est déjà en cours." end
    local reason = self.callbacks.busy and self.callbacks.busy(player)
    if reason then return false, reason end
    if (self.cooldowns[player.UserId] or 0) > self:_now() then
        return false, "Prochain duel dans " .. math.ceil(self.cooldowns[player.UserId] - self:_now()) .. " s."
    end
    return true
end

function Duels:Invite(player, targetUserId)
    if not integer(targetUserId, 1, 9007199254740991) or targetUserId == player.UserId then
        return false, {message = "Choisis un autre joueur."}
    end
    local target = self:_live(targetUserId)
    if not target then return false, {message = "Ce joueur n'est plus là."} end
    local ok, reason = self:_available(player)
    if not ok then return false, {message = reason} end
    ok, reason = self:_available(target)
    if not ok then return false, {message = target.DisplayName .. " n'est pas disponible : " .. reason} end
    local existing = self.invites[targetUserId]
    if existing and existing.expiresAt > self:_now() and existing.from ~= player.UserId then
        return false, {message = target.DisplayName .. " a déjà un défi en attente."}
    end
    self.invites[targetUserId] = {from = player.UserId, fromName = player.DisplayName, expiresAt = self:_now() + INVITE_SECONDS}
    self.callbacks.feedback(target, {kind = "DuelInvite", fromUserId = player.UserId, fromName = player.DisplayName,
        expiresAt = self.invites[targetUserId].expiresAt, message = player.DisplayName .. " te défie en duel !"})
    self.callbacks.state(target)
    return true, {message = "Défi envoyé à " .. target.DisplayName .. ". En attente de sa réponse…"}
end

function Duels:Decline(player)
    local invite = self.invites[player.UserId]
    if not invite then return false, {message = "Aucun défi en attente."} end
    self.invites[player.UserId] = nil
    local from = self:_live(invite.from)
    if from then
        self.callbacks.message(from, player.DisplayName .. " a refusé le duel.", "Info")
        self.callbacks.state(from)
    end
    return true, {message = "Défi refusé."}
end

function Duels:Accept(player, fromUserId)
    local invite = self.invites[player.UserId]
    if not invite or (fromUserId and invite.from ~= fromUserId) then return false, {message = "Aucun défi en attente."} end
    if invite.expiresAt <= self:_now() then
        self.invites[player.UserId] = nil
        return false, {message = "Ce défi a expiré."}
    end
    local from = self:_live(invite.from)
    if not from then
        self.invites[player.UserId] = nil
        return false, {message = "Ton adversaire est parti."}
    end
    local ok, reason = self:_available(player)
    if not ok then return false, {message = reason} end
    ok, reason = self:_available(from)
    if not ok then
        self.invites[player.UserId] = nil
        return false, {message = from.DisplayName .. " n'est plus disponible : " .. reason}
    end
    self.invites[player.UserId] = nil
    local now = self:_now()
    local round = {
        a = from.UserId, b = player.UserId, names = {[from.UserId] = from.DisplayName, [player.UserId] = player.DisplayName},
        startedAt = now, endsAt = now + self.seconds, scores = {[from.UserId] = 0, [player.UserId] = 0},
        captures = {[from.UserId] = 0, [player.UserId] = 0}, finished = false,
    }
    self.rounds[from.UserId] = round
    self.rounds[player.UserId] = round
    for _, member in ipairs({from, player}) do
        local other = member == from and player or from
        self.callbacks.feedback(member, {kind = "DuelStart", opponentUserId = other.UserId, opponentName = other.DisplayName,
            endsAt = round.endsAt, message = "DUEL contre " .. other.DisplayName .. " ! Aspire le plus de valeur en " .. self.seconds .. " s."})
        self.callbacks.state(member)
    end
    return true, {message = "Duel lancé !"}
end

function Duels:AddScore(player, value)
    local round = self.rounds[player.UserId]
    if not round or round.finished or not integer(value, 0, 1000000) then return false end
    round.scores[player.UserId] = round.scores[player.UserId] + value
    round.captures[player.UserId] = round.captures[player.UserId] + 1
    return true
end

function Duels:_reward(round, userId, won, draw, coins)
    local player = self:_live(userId)
    if not player then return end
    local other = userId == round.a and round.b or round.a
    local myScore, theirScore = round.scores[userId], round.scores[other]
    local function announce(profileTrophies, message)
        self.callbacks.feedback(player, {kind = "DuelEnd", won = won, draw = draw, myScore = myScore, theirScore = theirScore,
            opponentName = round.names[other], coins = won and coins or 0, trophies = profileTrophies, message = message})
        self.callbacks.state(player)
    end
    local ok, result = self.store:Update(player, function(profile)
        return self.core.duelResult(profile, won, coins)
    end, true)
    if ok then
        local profile = self.store:Get(player)
        if profile and self.callbacks.recordTrophies then self.callbacks.recordTrophies(player, profile.trophies) end
        announce(profile and profile.trophies or 0, draw and ("Égalité " .. myScore .. " - " .. theirScore .. " ! Personne ne gagne de trophée.") or result.message)
    else
        announce(0, type(result) == "table" and result.message or "Résultat du duel non enregistré. Reconnecte-toi.")
    end
end

function Duels:_finish(round, forfeitUserId)
    if round.finished then return end
    round.finished = true
    self.rounds[round.a] = nil
    self.rounds[round.b] = nil
    local scoreA, scoreB = round.scores[round.a], round.scores[round.b]
    local winner
    if forfeitUserId then
        winner = forfeitUserId == round.a and round.b or round.a
    elseif scoreA > scoreB then winner = round.a
    elseif scoreB > scoreA then winner = round.b end
    local coins = 25 + math.floor((scoreA + scoreB) * 0.25)
    coins = math.min(coins, 100000)
    local now = self:_now()
    self.cooldowns[round.a] = now + (tonumber(self.config.DUEL_COOLDOWN) or 10)
    self.cooldowns[round.b] = now + (tonumber(self.config.DUEL_COOLDOWN) or 10)
    for _, userId in ipairs({round.a, round.b}) do
        if userId ~= forfeitUserId then
            local won = winner == userId
            -- Persistence may yield; rewards run outside the caller's frame.
            self.spawn(function() self:_reward(round, userId, won, winner == nil, coins) end)
        end
    end
end

function Duels:Tick()
    local now = self:_now()
    for userId, invite in pairs(self.invites) do
        if invite.expiresAt <= now then
            self.invites[userId] = nil
            local from = self:_live(invite.from)
            if from then self.callbacks.message(from, "Défi sans réponse.", "Info") end
        end
    end
    local seen = {}
    for _, round in pairs(self.rounds) do
        if not seen[round] then
            seen[round] = true
            if not round.finished and round.endsAt <= now then self:_finish(round) end
        end
    end
end

function Duels:Remove(player)
    local userId = player.UserId
    self.invites[userId] = nil
    for target, invite in pairs(self.invites) do
        if invite.from == userId then self.invites[target] = nil end
    end
    local round = self.rounds[userId]
    if round and not round.finished then
        -- Leaving hands the win to the opponent: a duel cannot be escaped once it starts.
        self:_finish(round, userId)
        local other = self:_live(userId == round.a and round.b or round.a)
        if other then self.callbacks.message(other, round.names[userId] .. " a quitté le duel. Victoire par forfait !", "Success") end
    end
end

function Duels:Snapshot(player)
    local userId = player.UserId
    local now = self:_now()
    local round = self.rounds[userId]
    local snapshot = {active = round ~= nil and not round.finished, cooldown = math.max(0, (self.cooldowns[userId] or 0) - now)}
    if snapshot.active then
        local other = userId == round.a and round.b or round.a
        snapshot.opponentUserId = other
        snapshot.opponentName = round.names[other]
        snapshot.myScore = round.scores[userId]
        snapshot.theirScore = round.scores[other]
        snapshot.myCaptures = round.captures[userId]
        snapshot.endsAt = round.endsAt
        snapshot.timeLeft = math.max(0, round.endsAt - now)
    end
    local invite = self.invites[userId]
    if invite and invite.expiresAt > now then
        snapshot.invite = {fromUserId = invite.from, fromName = invite.fromName, expiresAt = invite.expiresAt}
    end
    for target, pending in pairs(self.invites) do
        if pending.from == userId and pending.expiresAt > now then
            local targetPlayer = self:_live(target)
            snapshot.sentTo = targetPlayer and targetPlayer.DisplayName or "?"
        end
    end
    return snapshot
end

function Duels:StopAll()
    local seen = {}
    for _, round in pairs(self.rounds) do
        if not seen[round] then seen[round] = true; self:_finish(round) end
    end
end

return Duels
