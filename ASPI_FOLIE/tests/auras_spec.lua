-- lua5.4 tests/auras_spec.lua
-- Executes the ACTUAL client Auras module under the engine adapter with fake
-- characters: build, animate, cull, reduced mode, refresh and removal.
package.path = "tests/?.lua;" .. package.path
local Mock = require("roblox_mock")
Mock.setClient(true)
local checks = 0
local function check(value, message) assert(value, message); checks = checks + 1 end
local scripts = Instance.new("Folder"); scripts.Name = "PlayerScripts"; scripts.Parent = game:GetService("Players")
local Auras = require(Mock.module(scripts, "Auras", "src/client/Auras.lua"))
check(#Auras.STYLES == 7, "Seven aura styles, one per chassis")
local characters = {}
for tier = 1, 7 do
    local character, root = Mock.character("P" .. tier, Vector3.new(tier * 6, 3, 0))
    character.Parent = workspace
    characters[tier] = character
    local record = Auras.apply(character, tier, tier % 2 == 0 and "ff40c0" or nil)
    check(record and record.tier == tier and record.model and record.model.Parent, "Aura built for tier " .. tier)
    local parts = Mock.parts(record.model)
    check(#parts <= 80, "Aura part budget for tier " .. tier .. ": " .. #parts)
    for _, object in ipairs(parts) do
        check(object.Anchored and not object.CanCollide and not object.CanQuery and object.Material == Enum.Material.Neon, "Aura part is anchored neon FX: " .. object.Name)
    end
    check((tier >= 2) == (record.pieces.groundRing ~= nil), "Ground ring from tier 2: " .. tier)
    check(#record.pieces.orbs == Auras.STYLES[tier].orbs and #record.pieces.pillars == Auras.STYLES[tier].pillars, "Orbs and pillars per style " .. tier)
    check((tier >= 2) == (root:FindFirstChild("AuraLight") ~= nil), "Point light from tier 2: " .. tier)
    check(root:FindFirstChild("AuraParticles") ~= nil, "Particle emitter attached: " .. tier)
    if tier == 7 then check(#record.pieces.beams == 3 and root:FindFirstChild("Lightning"), "Mythic lightning beams") end
    if tier % 2 == 0 then check(record.accent ~= nil, "Accent colour parsed from hex for tier " .. tier) end
end
check(Auras.count() == 7, "Seven auras tracked")
-- Animate: every frame keeps geometry finite and around the character.
local camera = Vector3.new(20, 8, 20)
for frame = 1, 90 do Auras.step(1 / 60, camera) end
for tier, character in ipairs(characters) do
    local record = Auras.get(character)
    local root = character.HumanoidRootPart
    for _, object in ipairs(Mock.parts(record.model)) do
        local offset = object.Position - root.Position
        check(Mock.finite(object.Position.X) and Mock.finite(object.Position.Y) and Mock.finite(object.Position.Z), "Finite aura position: " .. object.Name)
        check(Vector3.new(offset.X, 0, offset.Z).Magnitude <= 9 and math.abs(offset.Y) <= 8, "Aura piece stays around the player: " .. object.Name)
    end
end
-- Mythic shockwaves spawn and expire (tweens complete immediately in the adapter).
local mythic = Auras.get(characters[7])
local waves = 0
for _, object in ipairs(mythic.model:GetChildren()) do if object.Name == "Shockwave" then waves = waves + 1 end end
check(waves == 0, "Shockwave rings are cleaned up after their tween")
-- Culling far auras hides pieces and disables emitters; coming back restores them.
Auras.step(1 / 60, Vector3.new(900, 0, 900))
check(mythic.visible == false and mythic.pieces.particles.Enabled == false, "Far auras hide")
Auras.step(1 / 60, camera)
check(mythic.visible == true and mythic.pieces.particles.Enabled == true, "Near auras show again")
-- Reduced mode strips runes, orbs and particles but keeps the ring and light.
Auras.setReduced(true)
check(Auras.isReduced(), "Reduced flag set")
local reducedRecord = Auras.get(characters[7])
check(reducedRecord.pieces.groundRing and #reducedRecord.pieces.orbs == 0 and #reducedRecord.pieces.ground == 0 and reducedRecord.pieces.particles == nil, "Reduced mythic aura keeps only the ring")
check(characters[7].HumanoidRootPart:FindFirstChild("AuraParticles") == nil and characters[7].HumanoidRootPart:FindFirstChild("AuraLight") ~= nil, "Reduced mode removes emitters, keeps the light")
Auras.setReduced(false)
check(#Auras.get(characters[7]).pieces.orbs == 6, "Full mode rebuilds the orbs")
-- Re-applying the same tier is a no-op; a new tier rebuilds.
local before = Auras.get(characters[3]).model
check(Auras.apply(characters[3], 3, nil).model == before, "Same tier keeps the model")
check(Auras.apply(characters[3], 5, nil).model ~= before and before.Parent == nil, "New tier rebuilds and destroys the old model")
-- Removal and character loss.
Auras.remove(characters[1])
check(Auras.get(characters[1]) == nil and characters[1].HumanoidRootPart:FindFirstChild("AuraParticles") == nil, "Remove clears the aura")
characters[2].Parent = nil
Auras.step(1 / 60, camera)
check(Auras.get(characters[2]) == nil, "Auras of removed characters are dropped on the next step")
check(Auras.describe(7) == "Mythique", "Aura names available for the HUD")
Auras.destroy()
check(Auras.count() == 0 and workspace:FindFirstChild("AspiAuraFX") == nil, "Destroy clears everything")
print("PASS: " .. checks .. " client aura checks under the engine adapter; particles, beams and rendering remain a Studio gate.")
