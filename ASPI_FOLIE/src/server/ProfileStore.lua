-- Server-only persistence. Never require this module from the client.
-- Studio is explicitly SESSION by default; production never falls back to a new
-- profile after a DataStore failure. See docs/PERSISTENCE.md for failure semantics.
local ProfileStore = {}
ProfileStore.__index = ProfileStore

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then error("Cyclic profile") end
    seen[value] = true
    local result = {}
    for key, child in pairs(value) do result[key] = clone(child, seen) end
    seen[value] = nil
    return result
end

local function userKey(player)
    return tostring(player.UserId)
end

local function failure(message, uncertain)
    return false, {message = message, persistenceUncertain = uncertain or nil}
end

function ProfileStore.new(config, core, deps)
    deps = deps or {}
    local self = setmetatable({}, ProfileStore)
    self._config = config
    self._core = core
    self._records = {}
    self._loading = {}
    self._closing = false
    self._closed = false
    self._sequence = 0
    self._now = deps.now or os.time
    self._monotonic = deps.monotonic or os.clock
    self._wait = deps.wait or task.wait
    self._spawn = deps.spawn or task.spawn
    self._warn = deps.warn or warn
    self._cancelThread = deps.cancelThread or (task and task.cancel)
    local isStudio = deps.isStudio
    if isStudio == nil then isStudio = game:GetService("RunService"):IsStudio() end
    self._mode = isStudio and (config.STUDIO_PERSISTENCE and "DEVELOPMENT" or "SESSION") or "LIVE"
    local guid = deps.guid
    if not guid then
        local http = game:GetService("HttpService")
        guid = function() return http:GenerateGUID(false) end
    end
    self._sessionId = guid()
    if self._mode ~= "SESSION" then
        local storeName = self._mode == "DEVELOPMENT" and config.STUDIO_DATASTORE_NAME or config.DATASTORE_NAME
        assert(type(storeName) == "string" and #storeName > 0, "A DataStore name is required")
        assert(self._mode ~= "DEVELOPMENT" or storeName ~= config.DATASTORE_NAME,
            "Studio persistence MUST use a different DataStore from production")
        self._backend = deps.backend or game:GetService("DataStoreService"):GetDataStore(storeName)
    end
    if deps.autoStart ~= false then
        self._spawn(function()
            while not self._closing do
                self._wait(config.AUTOSAVE_SECONDS or 30)
                if not self._closing then
                    -- Each player has an independent write lock; a slow request
                    -- cannot prevent other players from renewing their leases.
                    for _, record in pairs(self._records) do
                        if not record.busy and not record.lost and not record.uncertain and not record.released and not record.leaving then
                            local player = record.player
                            self._spawn(function()
                                local ok, err = self:Save(player, false)
                                if not ok then self._warn("ASPI autosave: " .. tostring(err)) end
                            end)
                        end
                    end
                end
            end
        end)
    end
    return self
end

function ProfileStore:_id()
    self._sequence = self._sequence + 1
    return self._sessionId .. ":" .. tostring(self._sequence)
end

function ProfileStore:_decode(raw)
    if raw == nil then
        return self._core.newProfile(), nil, 0
    end
    if type(raw) ~= "table" then return nil, "Format de sauvegarde invalide." end
    local stored = raw
    local revision = 0
    local lease
    if raw.__aspiEnvelope ~= nil then
        if raw.__aspiEnvelope ~= 1 or type(raw.profile) ~= "table"
            or type(raw.revision) ~= "number" or raw.revision < 1 or raw.revision % 1 ~= 0 then
            return nil, "Version ou enveloppe de sauvegarde invalide."
        end
        stored = raw.profile
        revision = raw.revision
        lease = raw.lease
        if lease ~= nil and (type(lease) ~= "table" or type(lease.token) ~= "string"
            or type(lease.expiresAt) ~= "number" or lease.expiresAt ~= lease.expiresAt) then
            return nil, "Bail de sauvegarde invalide."
        end
    end
    local ok, profile, err = pcall(self._core.migrate, clone(stored))
    if not ok then return nil, "Migration de sauvegarde impossible." end
    if not profile then return nil, err or "Sauvegarde incompatible." end
    return profile, nil, revision, lease
end

function ProfileStore:_leaseLost(record, message)
    if record.lost then return end
    record.lost = true
    record.error = message
    -- Defer the kick outside UpdateAsync's non-yielding transform callback.
    self._spawn(function()
        if record.player.Kick then pcall(function() record.player:Kick(message) end) end
    end)
end

function ProfileStore:_canUse(record)
    if record.removed or record.released then return false, "Session fermée. Reconnecte-toi." end
    if record.lost then return false, record.error or "Session de sauvegarde perdue." end
    if record.uncertain then
        return false, "Sauvegarde incertaine : session suspendue. Reconnecte-toi dans deux minutes."
    end
    if record.mode ~= "SESSION" and self._now() >= record.leaseUntil then
        self:_leaseLost(record, "Connexion à la sauvegarde expirée. Reconnecte-toi pour reprendre ta partie.")
        return false, record.error
    end
    return true
end

function ProfileStore:Load(player)
    local id = userKey(player)
    if self._closing then return nil, "Serveur en cours de fermeture." end
    local existing = self._records[id]
    if existing then
        if existing.player ~= player then return nil, "Une session locale utilise déjà ce profil." end
        local ok, err = self:_canUse(existing)
        return ok and existing.profile or nil, err
    end
    if self._loading[id] then return nil, "Chargement du profil déjà en cours." end
    local token = self:_id()
    local loading = {token = token, cancelled = false}
    self._loading[id] = loading
    local record = {player = player, token = token, key = "Player_" .. id, mode = self._mode,
        busy = false, revision = 0, leaseUntil = 0, removed = false}
    if self._mode == "SESSION" then
        record.profile = self._core.newProfile()
    else
        local lastError = "Sauvegarde indisponible. Réessaie dans un instant."
        local loaded
        for attempt = 1, (self._config.SAVE_RETRIES or 3) do
            if loading.cancelled or self._closing then break end
            local refused
            local ok, raw = pcall(function()
                return self._backend:UpdateAsync(record.key, function(previous)
                    if loading.cancelled or self._closing then
                        refused = "Chargement annulé."
                        return nil
                    end
                    local profile, err, revision, lease = self:_decode(previous)
                    if not profile then refused = err; return nil end
                    local now = self._now()
                    if lease and lease.token ~= token and lease.expiresAt > now then
                        refused = "Ton profil est encore ouvert sur un autre serveur. Réessaie dans deux minutes."
                        return nil
                    end
                    -- A retried acquisition with our token is idempotent. No
                    -- new blank profile can replace an existing valid record.
                    if lease and lease.token == token then
                        if lease.expiresAt <= now then
                            refused = "Le chargement a expiré. Reconnecte-toi."
                            return nil
                        end
                        return previous
                    end
                    return {__aspiEnvelope = 1, profile = clone(profile), revision = revision + 1,
                        lease = {token = token, expiresAt = now + (self._config.LEASE_SECONDS or 120)},
                        lastTransaction = token, updatedAt = now}
                end)
            end)
            if ok then
                if raw and raw.lease and raw.lease.token == token then
                    local profile, decodeError = self:_decode(raw)
                    if profile then
                        record.profile = profile
                        record.revision = raw.revision
                        record.leaseUntil = raw.lease.expiresAt
                        loaded = true
                    else
                        lastError = decodeError
                    end
                else
                    lastError = refused or "Le profil n'a pas pu être verrouillé."
                end
                break
            end
            self._warn("ASPI Load attempt " .. tostring(attempt) .. ": " .. tostring(raw))
            if attempt < (self._config.SAVE_RETRIES or 3) then self._wait(0.4 * 2 ^ (attempt - 1)) end
        end
        if not loaded then
            self._loading[id] = nil
            return nil, lastError
        end
    end
    self._loading[id] = nil
    if loading.cancelled or self._closing then
        -- If a player left during loading, release only our own acquired lease.
        -- On failure, it expires naturally; never overwrite a new owner's data.
        if record.mode ~= "SESSION" then self:_persist(record, record.profile, true) end
        return nil, "Chargement annulé."
    end
    self._records[id] = record
    local ok, err = self:_canUse(record)
    if not ok then return nil, err end
    return record.profile
end

function ProfileStore:Get(player)
    local record = self._records[userKey(player)]
    return record and record.profile or nil
end

function ProfileStore:Mode(player)
    local record = player and self._records[userKey(player)]
    return record and record.mode or self._mode
end

-- Non-yielding gate for activities which must eventually grant durable rewards.
-- Get remains a read-only view even while persistence is suspended, so the UI
-- can explain the error instead of discarding the player's displayed progress.
function ProfileStore:Ready(player)
    if self._closing then return false, "Serveur en cours de fermeture." end
    local record = self._records[userKey(player)]
    if not record then return false, "Profil en cours de chargement." end
    local usable, err = self:_canUse(record)
    if not usable then return false, err end
    if record.leaving then return false, "Session en cours de fermeture." end
    if record.busy then return false, "Sauvegarde en cours, réessaie dans un instant." end
    return true
end

-- Caller owns record.busy. The candidate is a detached snapshot, never changed
-- while UpdateAsync yields. Revision + token form the write fence.
function ProfileStore:_persist(record, candidate, release)
    local tx = self:_id()
    local baseRevision = record.revision
    local frozen = clone(candidate)
    local lastError
    local hadTransportError = false
    for attempt = 1, (self._config.SAVE_RETRIES or 3) do
        if self._closeDeadline and self._monotonic() >= self._closeDeadline then break end
        local refused, lost
        local ok, raw = pcall(function()
            return self._backend:UpdateAsync(record.key, function(previous)
                if type(previous) ~= "table" or previous.__aspiEnvelope ~= 1 then
                    refused = "Sauvegarde introuvable ou incompatible."
                    lost = true
                    return nil
                end
                -- Covers a response lost after a successful commit. The same
                -- transaction is never applied twice, including lock release.
                if previous.lastTransaction == tx and previous.revision == baseRevision + 1 then
                    return previous
                end
                local lease = previous.lease
                if not lease or lease.token ~= record.token then
                    refused = "Ton profil est maintenant ouvert ailleurs. Reconnecte-toi."
                    lost = true
                    return nil
                end
                if lease.expiresAt <= self._now() then
                    refused = "Connexion à la sauvegarde expirée. Reconnecte-toi."
                    lost = true
                    return nil
                end
                if previous.revision ~= baseRevision then
                    refused = "La sauvegarde a changé. Reconnecte-toi pour la recharger."
                    lost = true
                    return nil
                end
                local now = self._now()
                return {__aspiEnvelope = 1, profile = clone(frozen), revision = baseRevision + 1,
                    lease = not release and {token = record.token,
                        expiresAt = now + (self._config.LEASE_SECONDS or 120)} or nil,
                    lastTransaction = tx, updatedAt = now}
            end)
        end)
        if ok then
            if raw and raw.lastTransaction == tx and raw.revision == baseRevision + 1 then
                record.revision = raw.revision
                record.leaseUntil = raw.lease and raw.lease.expiresAt or 0
                record.released = release == true
                return true
            end
            if lost then self:_leaseLost(record, refused) end
            -- A later owner can replace lastTransaction after an earlier attempt
            -- committed but lost its response. Ownership loss is then also an
            -- ambiguous grant: world callers must not reoffer the same item.
            if hadTransportError then record.uncertain = true end
            return false, refused or "Sauvegarde refusée. Aucun changement appliqué.", hadTransportError
        end
        hadTransportError = true
        lastError = tostring(raw)
        self._warn("ASPI Save attempt " .. tostring(attempt) .. ": " .. lastError)
        if attempt < (self._config.SAVE_RETRIES or 3) then self._wait(0.4 * 2 ^ (attempt - 1)) end
    end
    -- It is impossible to prove whether a network failure occurred before or
    -- after a remote commit. Keep old memory intact and prevent all later writes
    -- from rolling back a potentially committed transaction.
    record.uncertain = true
    return false, "Sauvegarde incertaine : action interrompue. Reconnecte-toi dans deux minutes.", true
end

function ProfileStore:Update(player, fn, durable)
    local record = self._records[userKey(player)]
    if not record then return failure("Profil en cours de chargement.") end
    if self._closing then return failure("Serveur en cours de fermeture.") end
    if record.leaving then return failure("Session en cours de fermeture.") end
    local usable, err = self:_canUse(record)
    if not usable then return failure(err, record.uncertain) end
    if record.busy then return failure("Sauvegarde en cours, réessaie dans un instant.") end
    record.busy = true
    local candidate = clone(record.profile)
    local thread = coroutine.create(function() return fn(candidate) end)
    local executed, accepted, result = coroutine.resume(thread)
    if not executed or coroutine.status(thread) ~= "dead" then
        if coroutine.status(thread) ~= "dead" and self._cancelThread then
            pcall(self._cancelThread, thread)
        end
        record.busy = false
        self._warn("ASPI profile mutation failed or yielded: " .. tostring(accepted))
        return failure("Action impossible. Aucun changement appliqué.")
    end
    if accepted ~= true then
        record.busy = false
        return false, type(result) == "table" and result or {message = "Action refusée."}
    end
    if durable and record.mode ~= "SESSION" then
        local saved, saveError, uncertain = self:_persist(record, candidate, false)
        if not saved then record.busy = false; return failure(saveError, uncertain) end
    end
    record.profile = candidate
    record.busy = false
    return true, result
end

function ProfileStore:Save(player, release)
    local record = self._records[userKey(player)]
    if not record then return false, "Profil absent." end
    if record.released then return true end
    if release then
        -- PlayerRemoving may run while an autosave or durable transaction is in
        -- flight. Stop new mutations, wait for the existing candidate to commit,
        -- then release the lease using the newest profile/revision. Ordinary
        -- gameplay calls never wait in a per-player queue.
        record.leaving = true
        local deadline = math.min(self._monotonic() + 25, self._closeDeadline or math.huge)
        while record.busy and self._monotonic() < deadline do self._wait(0.05) end
        if record.released then return true end
    elseif record.leaving then
        return false, "Session en cours de fermeture."
    end
    local usable, err = self:_canUse(record)
    if not usable then return false, err end
    if record.busy then return false, "Sauvegarde déjà en cours." end
    if record.mode == "SESSION" then
        record.released = release == true
        return true
    end
    record.busy = true
    local ok, saveError = self:_persist(record, clone(record.profile), release == true)
    record.busy = false
    return ok, saveError
end

function ProfileStore:Remove(player)
    local id = userKey(player)
    if self._loading[id] then self._loading[id].cancelled = true end
    local record = self._records[id]
    if record then record.removed = true end
    self._records[id] = nil
end

function ProfileStore:Close()
    if self._closing then return end
    self._closing = true
    self._closeDeadline = self._monotonic() + 25
    for _, loading in pairs(self._loading) do loading.cancelled = true end
    local pending = 0
    for _, record in pairs(self._records) do
        if not record.released and not record.lost and not record.uncertain then
            pending = pending + 1
            local player = record.player
            self._spawn(function()
                while record.busy and self._monotonic() < self._closeDeadline do self._wait(0.05) end
                if self._monotonic() < self._closeDeadline then
                    local ok, err = self:Save(player, true)
                    if not ok then self._warn("ASPI final save: " .. tostring(err)) end
                end
                pending = pending - 1
            end)
        end
    end
    while pending > 0 and self._monotonic() < self._closeDeadline do self._wait(0.05) end
    self._closed = true
end

return ProfileStore
