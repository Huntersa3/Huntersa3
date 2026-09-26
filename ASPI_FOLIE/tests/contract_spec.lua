-- Standalone behavioral tests: texlua tests/contract_spec.lua
-- Roblox rendering/physics are mocked; this does not replace a Studio playtest.
local clock = 0
os.clock = function() return clock end
local checks = 0
local function check(condition, message)
    assert(condition, message)
    checks = checks + 1
end

local vectorMT = {}
vectorMT.__index = function(v, k)
    if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end
end
vectorMT.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
Vector3 = { new = function(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, vectorMT) end }
Vector3.zero = Vector3.new(0, 0, 0)
Color3 = { fromRGB = function(...) return { ... } end, new = function(...) return { ... } end }
UDim2 = { fromOffset = function(...) return { ... } end, fromScale = function(...) return { ... } end }
UDim = { new = function(...) return { ... } end }
CFrame = { new = function(x, y, z) return { Position = Vector3.new(x, y, z) } end }
Enum = { Material = { SmoothPlastic = 1 }, SurfaceType = { Smooth = 1 }, Font = { GothamBold = 1 } }
Instance = { new = function(class) return { ClassName = class } end }
task = { spawn = function(callback) callback() end }
local players = {}
local guid = 0
game = { GetService = function(_, name)
    if name == "Players" then return players end
    if name == "Workspace" then return { GetServerTimeNow = function() return clock + 1000000 end } end
    if name == "HttpService" then return { GenerateGUID = function()
        guid = guid + 1
        return "test-guid-" .. guid
    end } end
    error("Unexpected service " .. name)
end }

local Catalog = dofile("src/shared/Catalog.lua")
local Config = dofile("src/shared/Config.lua")
-- The mechanism tests were written for the 90 s tuning; the shipped values are
-- shorter (Config.lua) but the rules are identical.
Config.CONTRACT_SECONDS, Config.CONTRACT_ACTIVE_SECONDS, Config.CONTRACT_CAPTURES_REQUIRED, Config.CONTRACT_COOLDOWN = 90, 45, 12, 15
local Core = dofile("src/shared/Core.lua").new(Catalog)
local Contracts = dofile("src/server/Contracts.lua")
local profiles, loot = {}, {}
local failSave = false
local uncertainSave = false
local suspended = {}
local gear = {}
local recorded = {}
local failCount = 0
local calls = 0
local store = {
    Get = function(_, player) return profiles[player.UserId] end,
    Ready = function(_, player)
        if suspended[player.UserId] then return false, "Profil suspendu : reconnecte-toi dans deux minutes." end
        return profiles[player.UserId] ~= nil
    end,
    Update = function(_, player, callback, durable)
        check(durable == true, "Contract rewards must always request durable writes")
        calls = calls + 1
        if uncertainSave then return false, { persistenceUncertain = true, message = "Sauvegarde indéterminée : reconnecte-toi dans deux minutes." } end
        if failSave then failCount = failCount + 1 return false, { message = "save offline" } end
        local copy = Core.clone(profiles[player.UserId])
        local ok, result = callback(copy)
        if ok then profiles[player.UserId] = copy end
        return ok, result
    end,
}
local serial = 0
local service = Contracts.new({ root = {}, EquipVacuum = function(_, player, level) gear[player.UserId] = level end }, Catalog, Config, store, Core, {
    registerLoot = function(id, position, attributes)
        serial = serial + 1
        local record = { id = "instance-" .. serial, item = Catalog.Items[id], position = position,
            ownerUserId = attributes.OwnerUserId, contractUserId = attributes.ContractUserId }
        loot[record.id] = record
        return record
    end,
    removeLoot = function(id) loot[id] = nil end,
    feedback = function() end,
    state = function() end,
    recordBest = function(player, score)
        recorded[player.UserId] = (recorded[player.UserId] or 0) + 1
        check(score == profiles[player.UserId].bestContractScore, "Ranking callback only receives durably saved personal best")
    end,
})
local function makePlayer(id)
    local root = setmetatable({ Position = Vector3.new(0, 3, 0), _cframe = CFrame.new(0, 3, 0) }, {
        __index = function(value, key) if key == "CFrame" then return rawget(value, "_cframe") end end,
        __newindex = function(value, key, child)
            if key == "CFrame" then rawset(value, "_cframe", child); rawset(value, "Position", child.Position)
            else rawset(value, key, child) end
        end,
    })
    local human = { Health = 100, WalkSpeed = 16 }
    local character = {
        FindFirstChildOfClass = function() return human end,
        FindFirstChild = function() return root end,
    }
    local player = { UserId = id, DisplayName = "Player" .. id, Parent = players, Character = character }
    profiles[id] = Core.newProfile()
    return player, root, human
end
local function count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end
local function choose(player, itemId)
    -- Deterministic under Lua 5.4 hash randomisation: lowest volume first, then id.
    local best
    for _, record in pairs(loot) do
        if record.contractUserId == player.UserId and (not itemId or record.item.id == itemId) then
            if not best or record.item.volume < best.item.volume or (record.item.volume == best.item.volume and record.id < best.id) then best = record end
        end
    end
    return best
end
local function collect(player, itemId)
    local record = assert(choose(player, itemId), "No matching test loot")
    check(service:Collect(player, record), "Expected capture accepted")
    return record
end
local function advance(seconds)
    clock = clock + seconds
    service:Tick(seconds)
end
local function qualify(player)
    -- Twenty legitimate captures across ten windows: first-to-last elapsed >=45s.
    for window = 1, 10 do
        collect(player)
        collect(player)
        if window < 10 then advance(5) end
    end
end

local p1, root1, human1 = makePlayer(1)
check(service:Start(p1), "Loaded player can start")
check(service:Active(p1), "Round active")
check(count(loot) == 14, "Fourteen initial slots")
check(not service:Start(p1), "Cannot start a second overlapping round")
check(service:Stats(p1).power == 30 and service:Stats(p1).level == 6, "Fixed equipment applies")
local captured = collect(p1, "OBJ_C01")
check(not service:Collect(p1, captured), "Repeated instance cannot score twice")
collect(p1, "OBJ_C03")
collect(p1, "OBJ_U01")
check(service:Snapshot(p1).score == 50, "Three captures plus triplet = fifty points")
local persistent = profiles[1]
check(#persistent.bag == 0 and persistent.totalCollected == 0, "Contract loot never enters persistent inventory")
local score = service:Snapshot(p1).score
root1.Position = service.rounds[1].lane.depotPosition
advance(1)
check(service:GetBagVolume(p1) == 0 and service:GetBagCount(p1) == 0, "Depot clears temporary bag")
check(service:Snapshot(p1).score == score, "Depot does not award score a second time")
root1.Position = Vector3.new(service.rounds[1].lane.x, 3, 145)
qualify(p1)
local beforeCoins = profiles[1].coins
failSave = true
local ended = service.rounds[1]
advance(90)
check(not service:Active(p1), "Completed round stops collecting while reward pending")
check(service:Snapshot(p1).rewardPending == true, "Failed save leaves visible pending reward")
check(profiles[1].coins == beforeCoins and profiles[1].vouchers == 0, "Failed save grants nothing locally")
check(not service:Start(p1), "Pending reward blocks a new round")
failSave = false
advance(2)
check(profiles[1].coins > beforeCoins and profiles[1].vouchers == 1, "Retry commits reward exactly once")
check(profiles[1].receipts[ended.rewardKey] == true, "Reward idempotence receipt persisted")
check(profiles[1].bestContractScore == ended.score and profiles[1].contractsCompleted == 1, "Qualified round durably updates personal record and completion count")
check(recorded[1] == 1, "Qualified saved result queues one ranking submission")
local afterCoins, afterCalls = profiles[1].coins, calls
service:_tryReward(ended)
advance(3)
check(profiles[1].coins == afterCoins and calls == afterCalls, "Closed reward cannot run again")
check(profiles[1].contractsCompleted == 1 and recorded[1] == 1, "Repeated closed reward neither increments completion nor submits again")
check(count(loot) == 0, "End removes contract loot")

local p2 = makePlayer(2)
check(service:Start(p2), "Second player starts")
local p2Coins = profiles[2].coins
advance(91)
check(profiles[2].coins == p2Coins and profiles[2].vouchers == 0, "Idle contract earns no currency or voucher")
check(service:Snapshot(p2).phase == "unqualified", "Idle contract explains absent reward")

advance(16)
check(service:Start(p2), "Cooldown eventually expires")
for i = 1, 12 do collect(p2) end
advance(91)
check(profiles[2].vouchers == 0, "Twelve captures in one window do not satisfy participation")

advance(16)
check(service:Start(p2), "Boundary-window participation test starts")
for window = 1, 9 do
    collect(p2)
    collect(p2)
    if window < 9 then advance(5) end
end
check(service:Snapshot(p2).activeWindows == 9 and service:Snapshot(p2).participationSpan == 40, "Nine occupied windows can still span only forty seconds")
advance(51)
check(profiles[2].vouchers == 0 and profiles[2].bestContractScore == 0, "Forty-second window-boundary activity cannot earn or publish a forty-five-second result")

local p3, _, human3 = makePlayer(3)
check(service:Start(p3), "Third player starts")
collect(p3)
human3.Health = 0
advance(0.1)
check(not service:Active(p3) and not service.rounds[3], "Death cancels active round")
check(profiles[3].vouchers == 0 and #profiles[3].bag == 0, "Death awards no partial loot")
check(not choose(p3), "Death removes personal contract loot")

local p4 = makePlayer(4)
profiles[4].vouchers = 2
check(service:Start(p4), "Voucher-conversion player starts")
qualify(p4)
advance(90)
check(profiles[4].packs == 1 and profiles[4].vouchers == 0, "Third voucher converts to one earned pack")
check(profiles[4].coins >= 20 and profiles[4].coins <= 60, "Reward coins remain in configured range")

local p5 = makePlayer(5)
profiles[5].coins = Core.LIMITS.coins
check(service:Start(p5), "Max-coin player can play")
qualify(p5)
advance(90)
check(service:Snapshot(p5).rewardPending, "Coin overflow leaves the full reward pending")
check(profiles[5].coins == Core.LIMITS.coins and profiles[5].vouchers == 0, "Overflow never corrupts balances or partially grants")
profiles[5].coins = profiles[5].coins - 100
advance(2)
check(not service.rounds[5] and profiles[5].vouchers == 1, "Spending frees pending coin reward")

local p6 = makePlayer(6)
profiles[6].packs, profiles[6].vouchers = Core.LIMITS.packs, 2
check(service:Start(p6), "Max-pack player can play")
qualify(p6)
advance(90)
check(service:Snapshot(p6).rewardPending and profiles[6].vouchers == 2, "Pack overflow does not consume vouchers")
profiles[6].packs = profiles[6].packs - 1
advance(2)
check(profiles[6].packs == Core.LIMITS.packs and profiles[6].vouchers == 0, "Opening one pack frees pending earned pack")

local p7 = makePlayer(7)
profiles[7].receipts["future-purchase-id"] = true
for index = 1, 110 do profiles[7].receipts["contract:1000000000:old-" .. index] = true end
check(service:Start(p7), "Receipt-pruning test player starts")
qualify(p7)
advance(90)
check(count(profiles[7].receipts) == 101, "Contract receipt retention is bounded to one hundred")
check(profiles[7].receipts["future-purchase-id"], "Contract pruning never removes purchase receipts")

local p8, root8 = makePlayer(8)
local original8 = root8.CFrame
check(service:Start(p8), "Uncertain-write test starts with a healthy profile")
check(gear[8] == 6, "Contract visually equips loan gear")
qualify(p8)
uncertainSave = true
advance(90)
local uncertain = service:Snapshot(p8)
check(uncertain.phase == "uncertain" and uncertain.rewardUncertain and uncertain.requiresReconnect, "Uncertain save exposes a distinct reconnect state")
check(not uncertain.active and not uncertain.rewardPending, "Uncertain reward is not presented as active or automatically retrying")
check(uncertain.message == "Sauvegarde indéterminée : reconnecte-toi dans deux minutes.", "Store's uncertainty message reaches the player unchanged")
check(profiles[8].coins == 0 and profiles[8].vouchers == 0, "Unconfirmed reward never announces or grants local success")
check(not recorded[8] and profiles[8].bestContractScore == 0, "Uncertain persistence cannot publish an unconfirmed ranking")
check(root8.CFrame == original8 and gear[8] == profiles[8].level, "Uncertain reward leaves neither player nor loan gear inside the contract")
local uncertainCalls = calls
advance(30)
check(calls == uncertainCalls, "Uncertain persistence stops all automatic reward attempts")
check(not service:Start(p8), "Uncertain contract cannot be restarted")
service:Remove(p8)
check(service:Snapshot(p8).phase == "uncertain", "Respawn does not hide an uncertain completed reward")
p8.Parent = nil
advance(0.1)
check(not service.rounds[8], "Disconnected uncertain round is cleaned without a retry")
uncertainSave = false

local p9 = makePlayer(9)
suspended[9] = true
local readyOk, readyError = service:Start(p9)
check(not readyOk and readyError.message == "Profil suspendu : reconnecte-toi dans deux minutes.", "Ready rejects suspended profiles with the store's explanation")
check(not service.rounds[9] and gear[9] == nil, "Refused Start neither reserves a lane nor equips loan gear")

local p10, _, human10 = makePlayer(10)
check(service:Start(p10), "Completed-pending respawn test starts")
qualify(p10)
failSave = true
advance(90)
check(service:Snapshot(p10).rewardPending, "Transient write failure remains pending")
human10.Health = 0
service:Remove(p10)
check(service.rounds[10] and service:Snapshot(p10).rewardPending, "Death after completion preserves a legitimate pending reward")
failSave = false
advance(2)
check(profiles[10].vouchers == 1 and not service.rounds[10], "Completed reward still commits after a respawn")

local p11, root11 = makePlayer(11)
local p12 = makePlayer(12)
check(service:Start(p11) and service:Start(p12), "Two players can enter independent equal-equipment lanes")
collect(p11)
collect(p12)
collect(p12)
local serverBoard = service:Leaderboard()
local eleven, twelve
for index, entry in ipairs(serverBoard.entries) do
    if entry.userId == 11 then eleven = entry end
    if entry.userId == 12 then twelve = entry end
    if index > 1 then check(serverBoard.entries[index - 1].score >= entry.score, "Live server round leaderboard sorts by score") end
end
check(eleven and twelve and eleven.score == 10 and twelve.score == 20, "Server board exposes synchronized independent round scores")
check(eleven.phase == "active" and not eleven.verified, "Live score never masquerades as a confirmed personal best")
check(not service:CanCollect(p11, choose(p12)), "A rival's private contract loot cannot be collected")
local legalPosition = root11.Position
root11.Position = Vector3.new(service.rounds[11].lane.x + 30, 3, 140)
check(not service:CanCollect(p11, choose(p11)), "Server rejects capture outside player's own lane")
root11.Position = Vector3.new(service.rounds[11].lane.x, 30, 140)
check(not service:CanCollect(p11, choose(p11)), "Server rejects implausible vertical capture position")
root11.Position = legalPosition
check(service:CanCollect(p11, choose(p11)), "Returning within the lane restores capture eligibility")
local scoreBeforeDeadline = service:Snapshot(p11).score
clock = service.rounds[11].startedAt + service.rounds[11].duration
check(not service:Collect(p11, choose(p11)), "Exact ninety-second deadline rejects a late capture before the next Tick")
check(service:Snapshot(p11).score == scoreBeforeDeadline, "Late capture cannot inflate final score")
advance(0)

local absent = { UserId = 999, Parent = players }
check(not service:Start(absent), "Unloaded profiles cannot enter contracts")
service:StopAll()
check(not service:Start(p1), "Shutdown blocks new contracts")
print("PASS: " .. checks .. " contract behavior checks; Roblox visuals/physics remain untested.")
