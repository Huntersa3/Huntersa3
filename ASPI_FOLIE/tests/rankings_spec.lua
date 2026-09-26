-- texlua tests/rankings_spec.lua
-- Real module, deterministic async scheduler and OrderedDataStore stand-in.
local Rankings = dofile("src/server/Rankings.lua")
local count = 0
local function check(value, message) assert(value, message); count = count + 1 end
local clock, work = 0, {}
local function spawn(fn) work[#work + 1] = fn end
local function run()
    local queue = work
    work = {}
    for _, fn in ipairs(queue) do fn() end
end
local function time() return clock end
local values, writes, reads, lookups = {}, 0, 0, 0
local failWrite, failRead = false, false
local budgets = { read = 100, write = 100, list = 100 }
local duringUpdate
local backend = {
    UpdateAsync = function(_, key, transform)
        writes = writes + 1
        if failWrite then error("simulated network write failure") end
        local value = transform(values[key])
        if duringUpdate then local callback = duringUpdate; duringUpdate = nil; callback() end
        values[key] = value
        return value
    end,
    GetSortedAsync = function(_, ascending, pageSize, minimum, maximum)
        reads = reads + 1
        check(ascending == false and pageSize == 10 and minimum == 1 and maximum == 100000, "Global query bounded to descending valid top ten")
        if failRead then error("simulated network read failure") end
        local rows = {}
        for key, value in pairs(values) do
            if value >= minimum and value <= maximum then rows[#rows + 1] = { key = key, value = value } end
        end
        table.sort(rows, function(a, b) if a.value == b.value then return a.key < b.key end return a.value > b.value end)
        while #rows > pageSize do table.remove(rows) end
        return { GetCurrentPage = function() return rows end }
    end,
}
local function dependencies(studio)
    return {
        isStudio = studio, backend = backend, clock = time, wallClock = time, spawn = spawn,
        budget = function(kind) return budgets[kind] end,
        resolveName = function(id) lookups = lookups + 1; return "Resolved" .. id end,
    }
end

local session = Rankings.new({ STUDIO_PERSISTENCE = false }, dependencies(true))
check(session:Snapshot().mode == "SESSION", "Default Studio has only session records")
for id = 1, 12 do check(session:Submit(id, "Player" .. id, id * 10), "Valid session record accepted") end
session:Tick()
check(writes == 0 and reads == 0 and #work == 0, "Studio session makes no API requests")
local entries = session:Snapshot().entries
check(#entries == 10 and entries[1].userId == 12 and entries[10].userId == 3, "Session leaderboard is descending top ten")
session:Submit(12, "Player12", 1)
check(session:Snapshot().entries[1].score == 120, "Lower score cannot replace a session record")
entries[1].score = -1
check(session:Snapshot().entries[1].score == 120, "Snapshot cannot mutate cached records")
check(not session:Submit(1, "Bad", 0 / 0), "Reject NaN score")
check(not session:Submit(1, "Bad", 10.5), "Reject fractional score")
check(not session:Submit(1, "Bad", 100001), "Reject score outside audited bound")

values["1"] = 900
values["9"] = 700
local global = Rankings.new({ RANKINGS_ENABLED = true }, dependencies(false))
check(global:Submit(1, "One", 300), "Durable best queues for global projection")
check(global:Submit(2, "Two", 100), "Second record queues")
global:Tick()
check(writes == 0 and reads == 0 and #work == 1, "Tick schedules rather than yielding for datastore work")
check(global:Snapshot().status == "loading", "No fabricated global ranking before first query")
run()
check(writes == 2 and reads == 1, "Worker runs bounded queued writes and one read")
check(values["1"] == 900, "UpdateAsync preserves a higher concurrent/server record")
check(global:Snapshot().entries[1].score == 900 and global:Snapshot().entries[1].name == "One", "Confirmed global results use cached current names")
check(lookups == 1, "Missing remote name resolved in background")
local beforeLookups = lookups
for _ = 1, 100 do global:Snapshot() end
check(lookups == beforeLookups, "Snapshot never performs a name lookup")
local beforeWrites = writes
global:Submit(1, "One", 200)
clock = clock + 5; global:Tick(); run()
check(writes == beforeWrites, "Repeated/lower record does not create a redundant write")

global:Submit(1, "One", 950)
duringUpdate = function() global:Submit(1, "One", 1000) end
clock = clock + 5; global:Tick(); run()
check(values["1"] == 950 and global.pending[1].score == 1000, "Higher score arriving during a write remains queued")
clock = clock + 5; global:Tick(); run()
check(values["1"] == 1000 and not global.pending[1], "Next flush persists the newer queued maximum")

global:Submit(3, "Three", 400)
budgets.read = 0
beforeWrites = writes
clock = clock + 5; global:Tick(); run()
check(writes == beforeWrites and global.pending[3], "OrderedRead exhaustion prevents UpdateAsync")
budgets.read, budgets.write = 100, 0
clock = clock + 5; global:Tick(); run()
check(writes == beforeWrites and global.pending[3], "OrderedWrite exhaustion also prevents UpdateAsync")
budgets.write = 100
failWrite = true
clock = clock + 5; global:Tick(); run()
check(global.pending[3] and not values["3"], "Failed projection retains queued saved record")
check(global:Snapshot().message:find("personnel reste sauvegardé", 1, true), "Projection failure does not claim player progression was lost")
beforeWrites = writes
clock = clock + 5; global:Tick(); run()
check(writes == beforeWrites, "Write failures back off instead of retrying every tick")
failWrite = false
clock = clock + 6; global:Tick(); run()
check(values["3"] == 400 and not global.pending[3], "Recovered backend eventually receives pending maximum")

local previousTop = global:Snapshot().entries[1].score
failRead = true
clock = clock + 180; global:Tick(); run()
check(global:Snapshot().entries[1].score == previousTop, "Read outage preserves last confirmed top ten")
check(global:Snapshot().stale and global:Snapshot().status == "unavailable", "Stale cached ranking is explicitly marked")
failRead = false
clock = clock + 61; global:Tick(); run()
check(global:Snapshot().entries[1].score == 1000 and not global:Snapshot().stale, "Read recovery refreshes displayed records")

local requestedStore
local developmentDeps = dependencies(true)
developmentDeps.backend = nil
developmentDeps.dataStoreService = { GetOrderedDataStore = function(_, name) requestedStore = name; return backend end }
local development = Rankings.new({ STUDIO_PERSISTENCE = true, DATASTORE_NAME = "Production", STUDIO_DATASTORE_NAME = "Development" }, developmentDeps)
check(development:Snapshot().mode == "DEVELOPMENT" and requestedStore == "Development_ContractBest_v1", "Persistent Studio records use a separate datastore")
local disabled = Rankings.new({ RANKINGS_ENABLED = false }, dependencies(false))
check(not disabled:Submit(1, "One", 10) and disabled:Snapshot().mode == "DISABLED", "Disabled ranking stays explicitly unavailable")

global:Submit(4, "Four", 200)
global:Submit(5, "Five", 250)
global:Submit(6, "Six", 300)
local readsAtClose, writesAtClose = reads, writes
global:Close()
check(not global:Submit(7, "Seven", 500), "Shutdown refuses new projection work")
run()
check(reads == readsAtClose and writes - writesAtClose <= 2, "Shutdown only flushes a bounded number of already queued writes")
check(values["4"] == 200 and values["5"] == 250 and not values["6"], "Remaining shutdown work can be recovered by saved-best resubmission on next join")

print("PASS: " .. count .. " ranking behavior checks; live DataStore/network integration remains a Studio/published-place gate.")
