-- Run from project root: texlua tests/profile_spec.lua
-- Deterministic fake DataStore tests. These do not execute Roblox Studio.
local ProfileStore = dofile("src/server/ProfileStore.lua")
local passed = 0
local function eq(actual, expected, message)
    assert(actual == expected, (message or "mismatch") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function cp(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = cp(v) end
    return out
end
local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then error("FAIL " .. name .. "\n" .. tostring(err)) end
    passed = passed + 1
    print("PASS " .. name)
end
local config = {STUDIO_PERSISTENCE = false, DATASTORE_NAME = "TestLive", STUDIO_DATASTORE_NAME = "TestDev",
    LEASE_SECONDS = 120, SAVE_RETRIES = 3, AUTOSAVE_SECONDS = 30}
local core = {
    newProfile = function() return {version = 1, coins = 0, bag = {}} end,
    migrate = function(data)
        if type(data) ~= "table" or data.version ~= 1 or type(data.coins) ~= "number" then
            return nil, "Invalid profile"
        end
        return cp(data)
    end,
}
local sequence = 0
local function setup(isStudio, backend, time)
    backend = backend or {value = nil, calls = 0, failBefore = 0, failAfter = 0}
    time = time or {now = 1000, monotonic = 0}
    function backend:UpdateAsync(key, transform)
        self.calls = self.calls + 1
        if self.hook then self.hook(key) end
        if self.failBefore > 0 then self.failBefore = self.failBefore - 1; error("before commit") end
        local candidate = transform(cp(self.value))
        if self.repeatTransform then candidate = transform(cp(self.value)) end
        if candidate ~= nil then self.value = cp(candidate) end
        if self.failAfter > 0 then self.failAfter = self.failAfter - 1; error("after commit") end
        return candidate and cp(candidate) or nil
    end
    local player = {UserId = 42, kicks = {}}
    function player:Kick(reason) table.insert(self.kicks, reason) end
    sequence = sequence + 1
    local guid = "session-" .. sequence
    local deps = {backend = backend, isStudio = isStudio, autoStart = false,
        now = function() return math.floor(time.now) end,
        monotonic = function() return time.monotonic end,
        wait = function(seconds) time.now = time.now + seconds; time.monotonic = time.monotonic + seconds end,
        spawn = function(fn) fn() end,
        guid = function() return guid end,
        warn = function() end}
    return ProfileStore.new(cp(config), core, deps), player, backend, time, deps
end
local function add(amount)
    return function(profile)
        profile.coins = profile.coins + amount
        return true, {message = "Granted", amount = amount}
    end
end

test("Studio defaults to explicit memory-only SESSION", function()
    local store, player, backend = setup(true)
    assert(store:Load(player))
    assert(store:Update(player, add(10), true))
    assert(store:Save(player))
    eq(store:Get(player).coins, 10)
    eq(store:Mode(player), "SESSION")
    eq(backend.calls, 0)
end)

test("development persistence refuses production store name", function()
    local _, _, _, _, deps = setup(true)
    local unsafe = cp(config)
    unsafe.STUDIO_PERSISTENCE = true
    unsafe.STUDIO_DATASTORE_NAME = unsafe.DATASTORE_NAME
    eq(pcall(ProfileStore.new, unsafe, core, deps), false)
end)

test("development persistence uses explicit DEVELOPMENT mode", function()
    local _, player, _, _, deps = setup(true)
    local cfg = cp(config)
    cfg.STUDIO_PERSISTENCE = true
    local store = ProfileStore.new(cfg, core, deps)
    assert(store:Load(player))
    eq(store:Mode(player), "DEVELOPMENT")
end)

test("new LIVE profile is leased before returning", function()
    local store, player, backend = setup(false)
    local profile = assert(store:Load(player))
    eq(profile.coins, 0)
    eq(backend.value.__aspiEnvelope, 1)
    eq(backend.value.revision, 1)
    eq(backend.value.lease.expiresAt, 1120)
end)

test("legacy profile migrates without resetting progress", function()
    local store, player, backend = setup(false)
    backend.value = {version = 1, coins = 937, bag = {}}
    eq(assert(store:Load(player)).coins, 937)
    eq(backend.value.profile.coins, 937)
end)

test("bad migration never overwrites stored profile", function()
    local store, player, backend = setup(false)
    backend.value = {version = 999, coins = 937}
    local profile, err = store:Load(player)
    eq(profile, nil)
    assert(err)
    eq(backend.value.version, 999)
    eq(backend.value.coins, 937)
end)

test("read failures never create a fallback profile", function()
    local store, player, backend = setup(false)
    backend.value = {version = 1, coins = 937, bag = {}}
    backend.failBefore = 3
    local profile, err = store:Load(player)
    eq(profile, nil)
    assert(err)
    eq(store:Get(player), nil)
    eq(backend.value.coins, 937)
    eq(backend.calls, 3)
end)

test("two servers cannot acquire one live lease", function()
    local first, p1, backend, time = setup(false)
    assert(first:Load(p1))
    local second, p2 = setup(false, backend, time)
    local profile, err = second:Load(p2)
    eq(profile, nil)
    assert(string.find(err, "autre serveur", 1, true))
    eq(backend.value.revision, 1)
end)

test("lease release permits immediate acquisition by next server", function()
    local first, p1, backend, time = setup(false)
    assert(first:Load(p1))
    assert(first:Update(p1, add(50), false))
    assert(first:Save(p1, true))
    eq(backend.value.lease, nil)
    local second, p2 = setup(false, backend, time)
    eq(assert(second:Load(p2)).coins, 50)
    eq(first:Update(p1, add(5), false), false)
end)

test("memory collects persist only at autosave boundary", function()
    local store, player, backend = setup(false)
    assert(store:Load(player))
    assert(store:Update(player, add(10), false))
    eq(backend.calls, 1)
    eq(backend.value.profile.coins, 0)
    eq(store:Get(player).coins, 10)
    assert(store:Save(player, false))
    eq(backend.value.profile.coins, 10)
end)

test("failed mutation discards the entire candidate", function()
    local store, player = setup(true)
    assert(store:Load(player))
    eq(store:Update(player, function(profile)
        profile.coins = 99
        table.insert(profile.bag, {id = "bad"})
        return false, {message = "Rejected"}
    end, false), false)
    eq(store:Get(player).coins, 0)
    eq(#store:Get(player).bag, 0)
end)

test("throwing and yielding mutations cannot commit", function()
    local store, player = setup(true)
    assert(store:Load(player))
    eq(store:Update(player, function(profile) profile.coins = 5; error("oops") end), false)
    eq(store:Update(player, function(profile) profile.coins = 8; coroutine.yield() end), false)
    eq(store:Get(player).coins, 0)
    assert(store:Update(player, add(1)))
end)

test("concurrent updates are rejected while the write yields", function()
    local store, player, backend = setup(false)
    assert(store:Load(player))
    local refused = false
    backend.hook = function()
        local ok, result = store:Update(player, add(500), false)
        eq(ok, false)
        assert(string.find(result.message, "en cours", 1, true))
        refused = true
    end
    assert(store:Update(player, add(20), true))
    assert(refused)
    eq(store:Get(player).coins, 20)
    eq(backend.value.profile.coins, 20)
end)

test("durable commit becomes visible only after storage succeeds", function()
    local store, player, backend = setup(false)
    assert(store:Load(player))
    backend.hook = function() eq(store:Get(player).coins, 0) end
    assert(store:Update(player, add(20), true))
    eq(store:Get(player).coins, 20)
    eq(backend.value.profile.coins, 20)
end)

test("repeated transform does not rerun gameplay mutation", function()
    local store, player, backend = setup(false)
    assert(store:Load(player))
    backend.repeatTransform = true
    local calls = 0
    assert(store:Update(player, function(profile)
        calls = calls + 1
        profile.coins = profile.coins + 10
        return true, {}
    end, true))
    eq(calls, 1)
    eq(backend.value.profile.coins, 10)
end)

test("response loss after commit retries the same transaction once", function()
    local store, player, backend = setup(false)
    assert(store:Load(player))
    backend.failAfter = 1
    assert(store:Update(player, add(20), true))
    eq(store:Get(player).coins, 20)
    eq(backend.value.profile.coins, 20)
    eq(backend.value.revision, 2)
    eq(backend.calls, 3)
end)

test("exhausted write retries preserve old memory and freeze subsequent writes", function()
    local store, player, backend = setup(false)
    assert(store:Load(player))
    backend.failBefore = 3
    local ok, result = store:Update(player, add(20), true)
    eq(ok, false)
    eq(result.persistenceUncertain, true)
    eq(store:Get(player).coins, 0)
    eq(backend.value.profile.coins, 0)
    local calls = backend.calls
    eq(store:Update(player, add(5), false), false)
    eq(store:Save(player, true), false)
    eq(backend.calls, calls)
end)

test("ambiguous remote commit is never overwritten by stale shutdown save", function()
    local store, player, backend = setup(false)
    assert(store:Load(player))
    backend.failAfter = 3
    eq(store:Update(player, add(20), true), false)
    eq(store:Get(player).coins, 0)
    eq(backend.value.profile.coins, 20)
    eq(backend.value.revision, 2)
    store:Close()
    eq(backend.value.profile.coins, 20)
    assert(backend.value.lease)
end)

test("autosave renews the lease even without gameplay changes", function()
    local store, player, backend, time = setup(false)
    assert(store:Load(player))
    time.now = 1090
    assert(store:Save(player, false))
    eq(backend.value.lease.expiresAt, 1210)
end)

test("expired lease refuses even memory grants and kicks session", function()
    local store, player, backend, time = setup(false)
    assert(store:Load(player))
    time.now = 1120
    eq(store:Update(player, add(20), false), false)
    eq(store:Get(player).coins, 0)
    eq(#player.kicks, 1)
    eq(backend.value.profile.coins, 0)
end)

test("changed owner cannot be overwritten before local expiry", function()
    local store, player, backend = setup(false)
    assert(store:Load(player))
    backend.value.lease.token = "another-server"
    backend.value.profile.coins = 500
    eq(store:Update(player, add(20), true), false)
    eq(backend.value.profile.coins, 500)
    eq(store:Get(player).coins, 0)
    eq(#player.kicks, 1)
end)

test("revision fence refuses stale same-owner snapshot", function()
    local store, player, backend = setup(false)
    assert(store:Load(player))
    backend.value.revision = backend.value.revision + 1
    backend.value.profile.coins = 500
    eq(store:Save(player), false)
    eq(backend.value.profile.coins, 500)
    eq(#player.kicks, 1)
end)

test("expired lock can be acquired by a new server without reset", function()
    local first, p1, backend, time = setup(false)
    assert(first:Load(p1))
    assert(first:Update(p1, add(35), true))
    time.now = 1121
    local second, p2 = setup(false, backend, time)
    eq(assert(second:Load(p2)).coins, 35)
    eq(first:Save(p1, true), false)
    eq(backend.value.profile.coins, 35)
end)

test("leaving during load cancels lease acquisition", function()
    local store, player, backend = setup(false)
    backend.hook = function() store:Remove(player) end
    local profile = store:Load(player)
    eq(profile, nil)
    eq(store:Get(player), nil)
    eq(backend.value, nil)
end)

test("close saves and releases loaded profiles", function()
    local store, player, backend = setup(false)
    assert(store:Load(player))
    assert(store:Update(player, add(8), false))
    store:Close()
    eq(backend.value.profile.coins, 8)
    eq(backend.value.lease, nil)
    eq(store:Update(player, add(1)), false)
    eq(store:Load({UserId = 9}), nil)
end)

test("real Core collection, sale and cosmetic survive a released session", function()
    local catalog = dofile("src/shared/Catalog.lua")
    local realCore = dofile("src/shared/Core.lua").new(catalog)
    local store, player, backend, time = setup(false)
    store._core = realCore
    assert(store:Load(player))
    assert(store:Update(player, function(profile)
        return realCore.collect(profile, "OBJ_C01", "integration-loot-1")
    end, false))
    assert(store:Update(player, realCore.sell, true))
    eq(store:Get(player).coins, 31)
    eq(store:Get(player).packs, 1)
    assert(store:Update(player, function(profile)
        return realCore.openPack(profile, function() return 0.1 end)
    end, true))
    assert(store:Save(player, true))
    local second, p2 = setup(false, backend, time)
    second._core = realCore
    local restored = assert(second:Load(p2))
    eq(restored.coins, 31)
    eq(restored.packs, 0)
    assert(next(restored.deliveries), "Pack object delivered")
    eq(restored.album.OBJ_C01, true)
    eq(second:Update(p2, function(profile)
        return realCore.collect(profile, "OBJ_C01", "integration-loot-1")
    end, false), false)
end)

test("real Core failed durable pack does not consume or reroll the in-memory pack", function()
    local realCore = dofile("src/shared/Core.lua").new(dofile("src/shared/Catalog.lua"))
    local store, player, backend = setup(false)
    store._core = realCore
    assert(store:Load(player))
    assert(store:Update(player, function(profile) profile.packs = 1; return true, {} end, true))
    backend.failBefore = 3
    local rngCalls = 0
    local ok = store:Update(player, function(profile)
        return realCore.openPack(profile, function() rngCalls = rngCalls + 1; return 0.1 end)
    end, true)
    eq(ok, false)
    eq(rngCalls, 2)
    eq(store:Get(player).packs, 1)
    eq(next(store:Get(player).deliveries), nil)
    eq(backend.value.profile.packs, 1)
end)

test("Ready distinguishes loading, active, busy, suspended and closing sessions", function()
    local store, player, backend = setup(false)
    eq(store:Ready(player), false)
    assert(store:Load(player))
    eq(store:Ready(player), true)
    backend.hook = function() eq(store:Ready(player), false) end
    assert(store:Update(player, add(20), true))
    eq(store:Ready(player), true)
    backend.hook = nil
    backend.failBefore = 3
    eq(store:Update(player, add(20), true), false)
    local ready, err = store:Ready(player)
    eq(ready, false)
    assert(string.find(err, "incertaine", 1, true))
    store:Close()
    eq(store:Ready(player), false)
end)

test("release waits for an in-flight mutation and saves its latest candidate", function()
    local store, player, backend, time = setup(false)
    assert(store:Load(player))
    local mutationSucceeded
    backend.hook = function() coroutine.yield("writing") end
    local writer = coroutine.create(function()
        mutationSucceeded = store:Update(player, add(25), true)
    end)
    local resumed, status = coroutine.resume(writer)
    eq(resumed, true)
    eq(status, "writing")
    eq(store:Get(player).coins, 0)
    backend.hook = nil
    local waits = 0
    store._wait = function(seconds)
        waits = waits + 1
        time.monotonic = time.monotonic + seconds
        time.now = time.now + seconds
        eq(store:Ready(player), false)
        eq(store:Update(player, add(999), false), false)
        assert(coroutine.resume(writer))
    end
    assert(store:Save(player, true))
    eq(waits, 1)
    eq(mutationSucceeded, true)
    eq(store:Get(player).coins, 25)
    eq(backend.value.profile.coins, 25)
    eq(backend.value.lease, nil)
    eq(backend.value.revision, 3)
end)

test("release wait is bounded when an in-flight write cannot finish", function()
    local store, player, backend, time = setup(false)
    assert(store:Load(player))
    backend.hook = function() coroutine.yield("blocked") end
    local writer = coroutine.create(function() store:Update(player, add(25), true) end)
    assert(coroutine.resume(writer))
    eq(store:Save(player, true), false)
    assert(time.monotonic >= 25 and time.monotonic < 25.1)
    eq(store:Get(player).coins, 0)
    assert(backend.value.lease)
    eq(store:Ready(player), false)
    -- A late completion remains fenced and can never overwrite a future owner.
    store:Remove(player)
    backend.hook = nil
    assert(coroutine.resume(writer))
    eq(store:Get(player), nil)
end)

test("owner change after lost commit response still marks the world grant uncertain", function()
    local store, player, backend = setup(false)
    assert(store:Load(player))
    backend.failAfter = 1
    backend.hook = function()
        if backend.calls == 3 then
            -- Another acquisition after an unusually delayed request/lease expiry
            -- has preserved the candidate but replaced its transaction metadata.
            backend.value.lease.token = "new-owner"
            backend.value.lastTransaction = "new-owner-load"
            backend.value.revision = backend.value.revision + 1
        end
    end
    local ok, result = store:Update(player, add(25), true)
    eq(ok, false)
    eq(result.persistenceUncertain, true)
    eq(store:Get(player).coins, 0)
    eq(backend.value.profile.coins, 25)
    eq(#player.kicks, 1)
    eq(store:Save(player, true), false)
    eq(backend.value.profile.coins, 25)
end)

print("ProfileStore: " .. passed .. " tests passed")
