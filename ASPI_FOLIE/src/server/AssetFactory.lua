-- Authored geometry is embedded in the place. This factory also supports source
-- installations through Rojo, and repairs a missing template without downloads.
local ServerStorage = game:GetService("ServerStorage")
local Manifest = require(script.Parent:WaitForChild("AssetManifest"))
local Factory = {}
local function folder(parent, name)
    local existing = parent:FindFirstChild(name)
    if existing then assert(existing:IsA("Folder"), "Expected asset folder " .. name); return existing end
    local result = Instance.new("Folder"); result.Name = name; result.Parent = parent; return result
end
function Factory.Install()
    local root = folder(ServerStorage, "AspiCustomAssets")
    local added = 0
    for _, definition in ipairs(Manifest.models) do
        local destination = folder(root, definition.category)
        if not destination:FindFirstChild(definition.id) then
            local model = Instance.new("Model")
            model.Name = definition.id
            for index, data in ipairs(definition.parts) do
                local piece = Instance.new(data.shape == "cornerwedge" and "CornerWedgePart" or (data.shape == "wedge" and "WedgePart" or "Part"))
                piece.Name = data.name or ("Piece" .. index)
                if piece:IsA("Part") then
                    piece.Shape = data.shape == "sphere" and Enum.PartType.Ball or (data.shape == "cylinder" and Enum.PartType.Cylinder or Enum.PartType.Block)
                end
                piece.Size = Vector3.new(data.size[1], data.size[2], data.size[3])
                local p, r = data.position, data.rotation or {0, 0, 0}
                piece.CFrame = CFrame.new(p[1], p[2], p[3]) * CFrame.Angles(math.rad(r[1]), math.rad(r[2]), math.rad(r[3]))
                local c = data.color
                piece.Color = Color3.fromRGB(c[1], c[2], c[3])
                piece.Material = Enum.Material[data.material or "SmoothPlastic"]
                piece.Transparency = data.transparency or 0
                piece.Anchored, piece.CanCollide, piece.CanTouch, piece.CanQuery = true, false, false, false
                piece.TopSurface, piece.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
                piece.Massless = true
                piece.Parent = model
                if not model.PrimaryPart then model.PrimaryPart = piece end
            end
            model:SetAttribute("AuthoredAsset", true)
            model:SetAttribute("AssetName", definition.name)
            model.Parent = destination
            added = added + 1
        end
    end
    return added
end
return Factory
