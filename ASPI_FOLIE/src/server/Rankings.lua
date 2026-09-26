-- Eventual global contract records. Personal-best progression is persisted first
-- in ProfileStore; this optional projection never owns currency or grants rewards.
-- Submit/Tick/Snapshot never yield. All remote datastore/name work is spawned.
local Rankings = {}
Rankings.__index = Rankings

local MAX_SCORE = 100000
local function integer(value, minimum, maximum)
    return type(value) == "number" and value == value and value >= minimum and value <= maximum and value == math.floor(value)
end

local function cleanName(value, userId)
    if type(value) ~= "string" or value == "" then return "Joueur " .. tostring(userId) end
    return value:gsub("[%c]", "")
end

local function sortedEntries(values)
    local entries = {}
    for _, entry in pairs(values) do
        if entry.score > 0 then
            entries[#entries + 1] = { userId = entry.userId, name = entry.name, score = entry.score }
        end
    end
    table.sort(entries, function(a, b)
        if a.score == b.score then return a.userId < b.userId end
        return a.score > b.score
    end)
    while #entries > 10 do table.remove(entries) end
    for rank, entry in ipairs(entries) do entry.rank = rank end
    return entries
end

function Rankings.new(Config, dependencies)
    local deps = dependencies or {}
    local studio = deps.isStudio
    if studio == nil then studio = game:GetService("RunService"):IsStudio() end
    local enabled = Config.RANKINGS_ENABLED ~= false
    local mode = not enabled and "DISABLED" or (studio and (Config.STUDIO_PERSISTENCE and "DEVELOPMENT" or "SESSION") or "GLOBAL")
    local self = setmetatable({
        config = Config, mode = mode, now = deps.clock or os.clock, wallClock = deps.wallClock or os.time,
        spawn = deps.spawn or task.spawn, backend = nil, entries = {}, localBest = {}, names = {}, nameQueue = {},
        pending = {}, submitted = {}, busy = false, closing = false, nextFlush = 0, nextRefresh = 0,
        nextName = 0, lastRefresh = nil, updatedAt = 0, readError = nil, writeError = nil,
        flushSeconds = math.max(2, Config.RANKINGS_FLUSH_SECONDS or 5),
        refreshSeconds = math.max(15, Config.RANKINGS_REFRESH_SECONDS or 60),
        maxWrites = math.max(1, math.min(8, Config.RANKINGS_WRITES_PER_FLUSH or 2)),
    }, Rankings)
    if mode == "GLOBAL" or mode == "DEVELOPMENT" then
        local dataStoreService = deps.dataStoreService or (not deps.backend and game:GetService("DataStoreService"))
        local storeName
        if mode == "DEVELOPMENT" then
            storeName = Config.STUDIO_RANKINGS_DATASTORE_NAME or (Config.STUDIO_DATASTORE_NAME or "AspiFolie_Development_v01") .. "_ContractBest_v1"
        else
            storeName = Config.RANKINGS_DATASTORE_NAME or (Config.DATASTORE_NAME or "AspiFolie_v01") .. "_ContractBest_v1"
        end
        self.storeName = storeName
        if deps.backend then self.backend = deps.backend else
            local ok, backend = pcall(function() return dataStoreService:GetOrderedDataStore(storeName) end)
            if ok then self.backend = backend else self.readError = "Classement mondial temporairement indisponible." end
        end
        self.budget = deps.budget or function(kind)
            -- Current Roblox budgets: UpdateAsync consumes OrderedRead AND OrderedWrite.
            local requestTypes = Enum.DataStoreRequestType
            local request = kind == "read" and requestTypes.OrderedRead
                or (kind == "write" and requestTypes.OrderedWrite or requestTypes.OrderedList)
            return dataStoreService:GetRequestBudgetForRequestType(request)
        end
        self.resolveName = deps.resolveName or function(userId)
            return game:GetService("Players"):GetNameFromUserIdAsync(userId)
        end
    end
    return self
end

function Rankings:_hasBudget(kind)
    if not self.budget then return false end
    local ok, remaining = pcall(self.budget, kind)
    return ok and type(remaining) == "number" and remaining >= 1
end

function Rankings:Submit(userId, name, score)
    if self.closing then return false, "Classement en cours de fermeture." end
    local minUserId = self.mode == "GLOBAL" and 1 or -9007199254740991
    if not integer(userId, minUserId, 9007199254740991) or userId == 0 or not integer(score, 0, MAX_SCORE) then
        return false, "Record invalide."
    end
    if self.mode == "DISABLED" then return false, "Classement désactivé." end
    self.names[userId] = cleanName(name, userId)
    self.nameQueue[userId] = nil
    if score == 0 then return true end
    local previous = self.localBest[userId]
    local bestScore = math.max(previous and previous.score or 0, score)
    self.localBest[userId] = { userId = userId, name = self.names[userId], score = bestScore }
    if self.mode == "SESSION" then
        self.entries = sortedEntries(self.localBest)
        self.updatedAt = self.wallClock()
        return true
    end
    -- Rejoin submits the profile's saved best, repairing a missed/failed projection.
    if bestScore <= (self.submitted[userId] or 0) then return true end
    local pending = self.pending[userId]
    if pending then pending.score = math.max(pending.score, bestScore) else
        self.pending[userId] = { score = bestScore, attempts = 0, nextAttempt = self.now() }
    end
    return true
end

function Rankings:_flush(limit)
    if not self.backend then return end
    local waiting = {}
    for userId, entry in pairs(self.pending) do
        if entry.nextAttempt <= self.now() then waiting[#waiting + 1] = { userId = userId, entry = entry } end
    end
    table.sort(waiting, function(a, b)
        if a.entry.nextAttempt == b.entry.nextAttempt then return a.userId < b.userId end
        return a.entry.nextAttempt < b.entry.nextAttempt
    end)
    local attempted = 0
    for _, queued in ipairs(waiting) do
        if attempted >= limit then break end
        if not self:_hasBudget("read") or not self:_hasBudget("write") then break end
        local userId, entry = queued.userId, queued.entry
        if self.pending[userId] == entry then
            attempted = attempted + 1
            local score = entry.score
            local ok, saved = pcall(function()
                return self.backend:UpdateAsync(tostring(userId), function(previous)
                    local existing = integer(previous, 0, MAX_SCORE) and previous or 0
                    -- Older/lower submissions from another server can never lower a valid record.
                    return math.max(existing, score)
                end)
            end)
            if ok and integer(saved, score, MAX_SCORE) then
                self.submitted[userId] = math.max(self.submitted[userId] or 0, saved)
                if self.pending[userId] == entry then
                    if entry.score <= saved then self.pending[userId] = nil else
                        entry.attempts, entry.nextAttempt = 0, self.now() + self.flushSeconds
                    end
                end
                self.writeError = nil
            else
                entry.attempts = entry.attempts + 1
                entry.nextAttempt = self.now() + math.min(120, self.flushSeconds * 2 ^ math.min(entry.attempts, 5))
                self.writeError = "Synchronisation des records retardée. Ton record personnel reste sauvegardé."
            end
        end
    end
end

function Rankings:_refresh()
    if not self.backend or not self:_hasBudget("list") then return end
    local ok, page = pcall(function()
        return self.backend:GetSortedAsync(false, 10, 1, MAX_SCORE):GetCurrentPage()
    end)
    if not ok or type(page) ~= "table" then
        self.readError = "Classement mondial temporairement indisponible. Derniers résultats conservés."
        return
    end
    local values = {}
    for _, row in ipairs(page) do
        local userId = tonumber(row.key)
        local minUserId = self.mode == "GLOBAL" and 1 or -9007199254740991
        if integer(userId, minUserId, 9007199254740991) and userId ~= 0 and integer(row.value, 1, MAX_SCORE) then
            values[userId] = { userId = userId, score = row.value, name = self.names[userId] or ("Joueur " .. tostring(userId)) }
            if not self.names[userId] and not self.nameQueue[userId] then self.nameQueue[userId] = self.now() end
        end
    end
    self.entries = sortedEntries(values)
    self.updatedAt, self.lastRefresh = self.wallClock(), self.now()
    self.readError = nil
end

function Rankings:_resolveOneName()
    if not self.resolveName or self.now() < self.nextName then return end
    local candidate
    for userId, retryAt in pairs(self.nameQueue) do
        if retryAt <= self.now() and (not candidate or userId < candidate) then candidate = userId end
    end
    if not candidate then return end
    -- At most one lookup per three seconds, in this background worker, never in Snapshot.
    self.nextName = self.now() + 3
    local ok, name = pcall(self.resolveName, candidate)
    if ok and type(name) == "string" and name ~= "" then
        self.names[candidate] = cleanName(name, candidate)
        self.nameQueue[candidate] = nil
        for _, entry in ipairs(self.entries) do
            if entry.userId == candidate then entry.name = self.names[candidate] end
        end
    else self.nameQueue[candidate] = self.now() + 300 end
end

function Rankings:_startWorker(shutdown)
    if self.busy or not self.backend then return end
    self.busy = true
    self.spawn(function()
        local ok = pcall(function()
            local now = self.now()
            if shutdown or now >= self.nextFlush then
                self.nextFlush = now + self.flushSeconds
                self:_flush(shutdown and math.min(4, self.maxWrites) or self.maxWrites)
            end
            if not shutdown and not self.closing then
                if now >= self.nextRefresh then
                    self.nextRefresh = now + self.refreshSeconds
                    self:_refresh()
                end
                self:_resolveOneName()
            end
        end)
        if not ok then self.readError = "Classement temporairement indisponible." end
        self.busy = false
    end)
end

function Rankings:Tick()
    if self.closing or self.mode == "SESSION" or self.mode == "DISABLED" then return end
    if self.now() < self.nextFlush and self.now() < self.nextRefresh and (not next(self.nameQueue) or self.now() < self.nextName) then return end
    self:_startWorker(false)
end

function Rankings:Snapshot()
    local entries = {}
    for index, entry in ipairs(self.entries) do
        entries[index] = { rank = entry.rank, userId = entry.userId, name = self.names[entry.userId] or entry.name, score = entry.score }
    end
    local global = self.mode == "GLOBAL" or self.mode == "DEVELOPMENT"
    local stale = global and (not self.lastRefresh or self.now() - self.lastRefresh > self.refreshSeconds * 2) or false
    local status = "ready"
    if self.mode == "DISABLED" then status = "disabled"
    elseif self.readError or self.writeError then status = "unavailable"
    elseif global and not self.lastRefresh then status = "loading"
    elseif next(self.pending) then status = "syncing" end
    local message = self.mode == "SESSION" and "Records de cette session — aucun classement mondial en mode Studio local."
        or (self.mode == "DEVELOPMENT" and "Classement de test séparé des records publics."
        or (self.mode == "DISABLED" and "Classement mondial désactivé." or "Records mondiaux des défis à équipement identique. Actualisation différée."))
    return { mode = self.mode, status = status, entries = entries, updatedAt = self.updatedAt,
        stale = stale, message = self.readError or self.writeError or message }
end

function Rankings:Close()
    if self.closing then return end
    self.closing = true
    -- Only bounded, budget-checked writes already in the queue. No shutdown queries.
    -- Saved personal bests are resubmitted on the next join if this best effort fails.
    self:_startWorker(true)
end

return Rankings
