-- Executes in REAL Roblox Studio on Play. Offline tests do not mark this passed.
local ServerStorage = game:GetService("ServerStorage")
local HttpService = game:GetService("HttpService")
local Checks = {}
function Checks.Run(world, Catalog, Config)
    local report = {version = Config.VERSION, runtime = "Roblox Studio", checks = {}, passed = true}
    local function check(name, passed, detail)
        report.checks[#report.checks + 1] = {name = name, passed = passed == true, detail = detail}
        if not passed then report.passed = false end
    end
    local assets = ServerStorage:FindFirstChild("AspiCustomAssets")
    local missing, total, parts = {}, 0, 0
    for _, category in ipairs({"Objects", "VacuumBodies", "Modules", "Decor"}) do
        local folder = assets and assets:FindFirstChild(category)
        check("Dossier " .. category, folder ~= nil)
        if folder then
            for _, model in ipairs(folder:GetChildren()) do
                total = total + 1
                local ok, bounds = pcall(function() local _, size = model:GetBoundingBox(); return size end)
                check("Modèle " .. model.Name, ok and bounds.Magnitude > 0 and bounds.Magnitude < 1000)
                for _, piece in ipairs(model:GetDescendants()) do
                    if piece:IsA("BasePart") then parts = parts + 1 end
                end
            end
        end
    end
    for _, id in ipairs(Catalog.ItemOrder) do
        if not assets or not assets:FindFirstChild("Objects") or not assets.Objects:FindFirstChild(id) then missing[#missing + 1] = id end
    end
    check("62 objets modélisés", #missing == 0 and #Catalog.ItemOrder == 62, table.concat(missing, ","))
    check("Points d'apparition", #world.spawnPoints == 200)
    check("Salle active", world.root.Parent == workspace)
    check("Marchand accessible", (world.merchantPosition - world.spawnPosition).Magnitude < 100)
    local floorParams = RaycastParams.new()
    floorParams.FilterType = Enum.RaycastFilterType.Exclude
    floorParams.FilterDescendantsInstances = {world.lootFolder}
    local hit = workspace:Raycast(world.spawnPosition + Vector3.new(0, 4, 0), Vector3.new(0, -20, 0), floorParams)
    check("Sol sous l'apparition", hit ~= nil)
    check("Budget de templates", parts <= 4000, tostring(parts) .. " pièces dans " .. total .. " modèles")
    report.scope = "Contrôles structurels seulement ; jouer à plusieurs et mesurer le mobile restent nécessaires."
    world.root:SetAttribute("StructuralChecksPassed", report.passed)
    print("ASPI_RELEASE_CHECK " .. HttpService:JSONEncode(report))
    if not report.passed then warn("ASPI : un contrôle structurel a échoué. Voir ASPI_RELEASE_CHECK dans Output.") end
    return report
end
return Checks
