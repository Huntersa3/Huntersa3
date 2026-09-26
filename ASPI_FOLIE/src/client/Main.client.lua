-- ASPI FOLIE v2: close third-person camera, capture animations, rarity auras,
-- simulator-style interface, duels and rivalry. All rewards remain server-owned;
-- this script only renders state and sends requests.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local SoundService = game:GetService("SoundService")
local MarketplaceService = game:GetService("MarketplaceService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui", 15)
if not playerGui then
    warn("ASPI FOLIE: PlayerGui unavailable")
    return
end
local previous = playerGui:FindFirstChild("AspiInterface")
if previous then previous:Destroy() end
local reducedEffects = player:GetAttribute("AspiReducedEffects") == true
local soundMuted = player:GetAttribute("AspiSoundMuted") == true
local lastInteraction = 0
local activeUiPress = false
local playUiSound = function() end
-- Avatar auras module (same folder). A missing module degrades to no auras.
local Auras
do
    local auraModule = script.Parent:FindFirstChild("Auras") or script.Parent:WaitForChild("Auras", 10)
    local ok, loaded = pcall(function() return auraModule and require(auraModule) end)
    if ok and type(loaded) == "table" then
        Auras = loaded
    else
        if not ok then warn("ASPI FOLIE Auras: " .. tostring(loaded)) end
        Auras = { apply = function() end, remove = function() end, step = function() end, setReduced = function() end, destroy = function() end, describe = function() return "", nil end }
    end
end
Auras.setReduced(reducedEffects)

-- ---------------------------------------------------------------------------
-- Theme: bright simulator look (thick dark outlines, rounded fonts, gradients).
-- ---------------------------------------------------------------------------
local T = {
    ink = Color3.fromRGB(28, 36, 74),          -- outlines / text stroke
    panel = Color3.fromRGB(86, 168, 255),      -- main panel top
    panelBottom = Color3.fromRGB(54, 116, 235),
    card = Color3.fromRGB(64, 122, 236),       -- inner card
    cardDark = Color3.fromRGB(46, 92, 200),
    white = Color3.fromRGB(255, 255, 255),
    text = Color3.fromRGB(255, 255, 255),
    muted = Color3.fromRGB(214, 228, 255),
    gold = Color3.fromRGB(255, 214, 64),
    goldDeep = Color3.fromRGB(255, 166, 32),
    green = Color3.fromRGB(88, 224, 96),
    greenDeep = Color3.fromRGB(44, 176, 66),
    red = Color3.fromRGB(255, 84, 84),
    redDeep = Color3.fromRGB(206, 44, 52),
    pink = Color3.fromRGB(255, 110, 170),
    purple = Color3.fromRGB(176, 118, 255),
    mint = Color3.fromRGB(80, 230, 190),
    orange = Color3.fromRGB(255, 150, 60),
    coin = Color3.fromRGB(255, 200, 40),
    dim = Color3.fromRGB(10, 14, 40),
}
local FONT = Enum.Font.FredokaOne
local FONT_TITLE = Enum.Font.LuckiestGuy
local RARITY_FALLBACK = { name = "Commun", color = { 190, 200, 215 } }

local function make(className, properties, parent)
    local node = Instance.new(className)
    for key, value in pairs(properties or {}) do node[key] = value end
    node.Parent = parent
    return node
end
local function corner(node, radius)
    return make("UICorner", { CornerRadius = UDim.new(0, radius or 14) }, node)
end
local function stroke(node, color, thickness, transparency)
    return make("UIStroke", {
        Color = color or T.ink, Thickness = thickness or 3, Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Round,
    }, node)
end
local function gradient(node, top, bottom, rotation)
    return make("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = rotation or 90 }, node)
end
local function colorFrom(rgb, fallback)
    if type(rgb) ~= "table" then return fallback or T.mint end
    local r, g, b = tonumber(rgb[1]), tonumber(rgb[2]), tonumber(rgb[3])
    if not r or not g or not b then return fallback or T.mint end
    if r <= 1 and g <= 1 and b <= 1 then return Color3.new(r, g, b) end
    return Color3.fromRGB(r, g, b)
end
local function darker(color, amount)
    local h, s, v = color:ToHSV()
    return Color3.fromHSV(h, math.min(1, s + 0.08), math.max(0, v - (amount or 0.22)))
end
local function label(parent, content, size, color, props)
    local properties = {
        BackgroundTransparency = 1, Text = content or "", TextSize = size or 16,
        TextColor3 = color or T.text, Font = FONT, TextStrokeColor3 = T.ink, TextStrokeTransparency = 0.15,
        TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center,
        BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 24), RichText = false,
    }
    for key, value in pairs(props or {}) do properties[key] = value end
    return make("TextLabel", properties, parent)
end
local function compact(value)
    value = tonumber(value) or 0
    if value >= 1000000 then return string.format("%.1fM", value / 1000000) end
    if value >= 10000 then return string.format("%.1fk", value / 1000) end
    return tostring(math.floor(value))
end

-- Buttons: colour body + darker "bevel" frame behind, press animation.
local function button(parent, content, callback, props, colors)
    local body = colors and colors.body or T.card
    local properties = {
        BackgroundColor3 = body, Text = content, TextSize = 16, TextColor3 = T.white,
        Font = FONT, AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.new(0, 130, 0, 42),
        Selectable = true, TextStrokeColor3 = T.ink, TextStrokeTransparency = 0.2,
        AnchorPoint = Vector2.new(0, 0),
    }
    for key, value in pairs(props or {}) do properties[key] = value end
    local node = make("TextButton", properties, parent)
    local radius = colors and colors.radius or 12
    corner(node, radius)
    stroke(node, T.ink, 3)
    -- UIGradient multiplies BackgroundColor3: white-to-grey keeps the body colour and adds a bevel.
    gradient(node, Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200))
    local shine = make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.72, Size = UDim2.new(1, 0, 0.45, 0), BorderSizePixel = 0, ZIndex = node.ZIndex }, node)
    corner(shine, radius)
    local baseSize = node.Size
    node.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonA then
            lastInteraction = os.clock()
            activeUiPress = true
            baseSize = node.Size
            TweenService:Create(node, TweenInfo.new(0.08), { Size = UDim2.new(baseSize.X.Scale * 0.96, baseSize.X.Offset * 0.96, baseSize.Y.Scale * 0.94, baseSize.Y.Offset * 0.94) }):Play()
        end
    end)
    node.InputEnded:Connect(function()
        TweenService:Create(node, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Size = baseSize }):Play()
    end)
    node.Activated:Connect(function()
        lastInteraction = os.clock()
        playUiSound("Click")
        if callback then callback() end
    end)
    return node
end
-- Cards use a white background: the UIGradient then paints the exact colours.
local function card(parent, props, top, bottom, radius)
    local properties = { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }
    for key, value in pairs(props or {}) do properties[key] = value end
    local node = make("Frame", properties, parent)
    corner(node, radius or 16)
    stroke(node, T.ink, 3)
    gradient(node, top or T.panel, bottom or T.panelBottom)
    return node
end
local function pill(parent, props, color)
    return card(parent, props, color or T.card, darker(color or T.card), 999)
end
local function coinIcon(parent, size, props)
    local properties = { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(size, size), BorderSizePixel = 0 }
    for key, value in pairs(props or {}) do properties[key] = value end
    local icon = make("Frame", properties, parent)
    corner(icon, 999)
    stroke(icon, T.ink, 2)
    gradient(icon, Color3.fromRGB(255, 232, 120), T.goldDeep)
    label(icon, "$", math.floor(size * 0.66), T.ink, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 1, ZIndex = icon.ZIndex + 1 })
    return icon
end

-- ---------------------------------------------------------------------------
-- Root and shared state
-- ---------------------------------------------------------------------------
local gui = make("ScreenGui", {
    Name = "AspiInterface", ResetOnSpawn = false, IgnoreGuiInset = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 10,
}, playerGui)
pcall(function() gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets end)
local root = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, gui)
local uiScale = make("UIScale", { Scale = 1 }, root)

local state = nil
local Catalog = nil
local Config = {}
local requestRemote = nil
local currentPanel = nil
local currentTab = ""
local revision = 0
local renderedRevision = -1
local renderedSignature = nil
local dynamicLabels = {}
local previewRecords = {}
local compactMode = false
local portraitMode = false
local targetItem = nil
local captureProgress = 0
local captureItemId = nil
local captureInstanceId = nil
local captureMap = {}        -- instanceId -> {progress, itemId}
local captureCount = 0
local function refreshCaptureSummary()
    captureProgress, captureItemId, captureInstanceId, captureCount = 0, nil, nil, 0
    for id, entry in pairs(captureMap) do
        captureCount = captureCount + 1
        if entry.progress >= captureProgress then
            captureProgress, captureItemId, captureInstanceId = entry.progress, entry.itemId, id
        end
    end
end
local suctionConeDegrees = 80
local toastSerial = 0
local blowReadyAt = 0
local cosmeticResult = nil
local stopped = false
local selectedOfferId = nil
local targetOffer = nil
local pressedOfferId = nil
local soundObjects = {}
local soundTimestamps = {}
local productPrices = {}
local productPriceRequests = {}
local productPriceQueue = {}
local productPriceWorkers = 0
local duelResultCard = nil
local playCheer = function() end   -- assigned below, used by earlier effects
local fovPunch = function() end
local soundGroup = make("SoundGroup", { Name = "AspiLocalAudio", Volume = soundMuted and 0 or 1 }, SoundService)
playUiSound = function(name)
    local sound = soundObjects[name]
    if soundMuted or not sound then return end
    if os.clock() - (soundTimestamps[name] or -10) < (name == "Capture" and 0.14 or 0.05) then return end
    soundTimestamps[name] = os.clock()
    sound:Play()
end
local function configureAudio(config)
    if type(config) ~= "table" or config.Enabled ~= true then return end
    for _, name in ipairs({ "Click", "Capture", "Sell", "Upgrade", "Pack", "Obtain", "Blow", "Suction", "Ambient" }) do
        local id = config[name]
        if type(id) == "number" and id > 0 then id = "rbxassetid://" .. tostring(math.floor(id)) end
        if type(id) == "string" and string.match(id, "^rbxassetid://%d+$") and id ~= "rbxassetid://0" then
            soundObjects[name] = make("Sound", {
                Name = "Aspi" .. name, SoundId = id, Volume = math.clamp(tonumber(config.Volume) or 0.45, 0, 1),
                SoundGroup = soundGroup, Looped = name == "Ambient" or name == "Suction",
            }, SoundService)
        end
    end
    if soundObjects.Ambient and not soundMuted then soundObjects.Ambient:Play() end
end
local function serverNow()
    local ok, value = pcall(function() return Workspace:GetServerTimeNow() end)
    return ok and value or os.time()
end
local function remaining(data)
    if type(data) ~= "table" then return 0 end
    if tonumber(data.endsAt) then return math.max(0, math.ceil(data.endsAt - serverNow())) end
    return math.max(0, math.ceil(tonumber(data.timeLeft or data.remaining) or 0))
end
local function rarity(index)
    if Catalog and Catalog.Rarities then return Catalog.Rarities[index or 1] or Catalog.Rarities[1] end
    return RARITY_FALLBACK
end

-- ---------------------------------------------------------------------------
-- HUD (top-left): coins, level, bag
-- ---------------------------------------------------------------------------
local hud = make("Frame", { Position = UDim2.fromOffset(14, 12), Size = UDim2.fromOffset(300, 150), BackgroundTransparency = 1 }, root)
local titleTag = label(hud, "ASPI FOLIE", 30, Color3.new(1, 1, 1), { Position = UDim2.fromOffset(4, -2), Size = UDim2.fromOffset(280, 36), Font = FONT_TITLE, TextStrokeTransparency = 0, Rotation = -3 })
make("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 240, 150), T.goldDeep), Rotation = 90 }, titleTag)
local coinPill = pill(hud, { Position = UDim2.fromOffset(0, 40), Size = UDim2.fromOffset(190, 44) }, T.cardDark)
coinIcon(coinPill, 34, { Position = UDim2.fromOffset(5, 5), ZIndex = 2 })
local coinsLabel = label(coinPill, "…", 24, T.gold, { Position = UDim2.fromOffset(48, 0), Size = UDim2.new(1, -56, 1, 0), ZIndex = 2, TextStrokeTransparency = 0 })
local levelPill = pill(hud, { Position = UDim2.fromOffset(0, 90), Size = UDim2.fromOffset(230, 34) }, T.cardDark)
local levelLabel = label(levelPill, "NIV. 1", 16, T.white, { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -20, 1, 0), ZIndex = 2, TextTruncate = Enum.TextTruncate.AtEnd })
local bagCard = card(hud, { Position = UDim2.fromOffset(0, 130), Size = UDim2.fromOffset(230, 40) }, T.cardDark, darker(T.cardDark))
label(bagCard, "🎒", 18, T.white, { Position = UDim2.fromOffset(8, 0), Size = UDim2.fromOffset(26, 40), ZIndex = 2, TextStrokeTransparency = 1, TextXAlignment = Enum.TextXAlignment.Center })
local bagLabel = label(bagCard, "Sac 0 / 18", 14, T.white, { Position = UDim2.fromOffset(36, 2), Size = UDim2.new(1, -44, 0, 20), ZIndex = 2 })
local bagTrack = make("Frame", { Position = UDim2.fromOffset(36, 25), Size = UDim2.new(1, -46, 0, 9), BackgroundColor3 = T.ink, BorderSizePixel = 0, ZIndex = 2 }, bagCard)
corner(bagTrack, 999)
local bagFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3 }, bagTrack)
corner(bagFill, 999)
gradient(bagFill, Color3.fromRGB(150, 255, 150), T.greenDeep)
local objectiveCard = card(root, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.fromOffset(460, 54), ZIndex = 5 }, T.gold, T.goldDeep)
local modeBadge = label(objectiveCard, "Ton aspi arrive…", 19, T.ink, {
    Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 1, 0), TextStrokeTransparency = 1, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6, TextWrapped = true, TextScaled = true,
})
make("UITextSizeConstraint", { MaxTextSize = 20, MinTextSize = 12 }, modeBadge)

-- Duel / challenge status (top-left under HUD)
local raceCard = card(root, { Position = UDim2.fromOffset(14, 214), Size = UDim2.fromOffset(280, 92) }, T.pink, darker(T.pink))
raceCard.Visible = false
local raceTitle = label(raceCard, "DUEL", 15, T.white, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 22), ZIndex = 2, TextStrokeTransparency = 0 })
local raceText = label(raceCard, "", 15, T.white, { Position = UDim2.fromOffset(12, 30), Size = UDim2.new(1, -24, 0, 56), TextWrapped = true, ZIndex = 2, TextYAlignment = Enum.TextYAlignment.Top })

-- ---------------------------------------------------------------------------
-- Side menu (right): big round icon buttons
-- ---------------------------------------------------------------------------
local menu = make("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(84, 500), BackgroundTransparency = 1 }, root)
make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center }, menu)
-- Secondary buttons live bottom-left, out of the joystick zone on phones.
local menuSmall = make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -14), Size = UDim2.fromOffset(310, 78), BackgroundTransparency = 1 }, root)
make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Bottom }, menuSmall)
local openPanel
local menuButtons = {}
local function iconButton(order, glyph, caption, color, callback, parentFrame, size)
    size = size or 60
    local holder = make("Frame", { Size = UDim2.fromOffset(size + 24, size + 18), BackgroundTransparency = 1, LayoutOrder = order }, parentFrame or menu)
    local node = button(holder, glyph, callback, {
        AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(size, size),
        TextSize = math.floor(size * 0.5), TextStrokeTransparency = 1,
    }, { body = color, radius = 999 })
    local cap = label(holder, caption, size >= 60 and 13 or 11, T.white, { Position = UDim2.fromOffset(0, size), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0 })
    local badge = label(node, "", 13, T.white, {
        AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 4, 0, -4), Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 0,
        BackgroundColor3 = T.red, TextXAlignment = Enum.TextXAlignment.Center, Visible = false, ZIndex = 5, TextStrokeTransparency = 1,
    })
    corner(badge, 999)
    stroke(badge, T.ink, 2)
    menuButtons[caption] = { holder = holder, node = node, badge = badge, caption = cap }
    return node
end
iconButton(1, "🛠️", "ATELIER", T.orange, function() openPanel("merchant", "Vendre") end)
iconButton(2, "📖", "ALBUM", T.green, function() openPanel("album", "Tous") end)
iconButton(3, "🎁", "PACKS", T.purple, function() openPanel("packs", "Ouvrir") end)
iconButton(4, "🏷️", "MARCHÉ", T.mint, function() openPanel("market", "Acheter") end)
iconButton(5, "🎯", "MISSIONS", T.gold, function() openPanel("quests", "Missions") end)
iconButton(6, "⚔️", "DUEL", T.pink, function() openPanel("duel", "Joueurs") end)
iconButton(1, "💬", "PARLER", T.card, function() openPanel("chat", "Phrases") end, menuSmall, 48)
iconButton(2, "⏱️", "DÉFI", T.card, function() openPanel("contract", "Défi") end, menuSmall, 48)
iconButton(3, "🛒", "BOUTIQUE", T.gold, function() openPanel("commerce", (state and (state.deliveryCount or 0) > 0) and "Livraisons" or "Objets") end, menuSmall, 48)
iconButton(4, "⚙️", "RÉGLAGES", T.cardDark, function() openPanel("settings", "Confort") end, menuSmall, 48)

-- ---------------------------------------------------------------------------
-- Action card (bottom centre)
-- ---------------------------------------------------------------------------
local actionCard = card(root, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(380, 132) }, T.panel, T.panelBottom)
local targetLabel = label(actionCard, "Avance vers le bazar !", 20, T.white, {
    Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 28), TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 2, TextStrokeTransparency = 0,
})
local targetHint = label(actionCard, "Ton aspirateur ramasse automatiquement.", 13, T.muted, {
    Position = UDim2.fromOffset(10, 34), Size = UDim2.new(1, -20, 0, 24), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, ZIndex = 2,
})
local captureTrack = make("Frame", { Position = UDim2.fromOffset(14, 62), Size = UDim2.new(1, -28, 0, 11), BackgroundColor3 = T.ink, BorderSizePixel = 0, ZIndex = 2 }, actionCard)
corner(captureTrack, 999)
local captureFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3 }, captureTrack)
corner(captureFill, 999)
gradient(captureFill, Color3.fromRGB(180, 255, 235), T.mint)
local lastRequest = {}
local function send(action, payload)
    if not requestRemote or not state then
        return false
    end
    local now = os.clock()
    if now - (lastRequest[action] or -100) < 0.25 then return false end
    lastRequest[action] = now
    requestRemote:FireServer(action, payload)
    return true
end
local obtainButton = button(actionCard, "", function()
    local offerId = pressedOfferId or (targetOffer and targetOffer.id)
    pressedOfferId = nil
    if not offerId then return end
    selectedOfferId = offerId
    openPanel("commerce", "Objets")
end, {
    AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -8),
    Size = UDim2.new(1, 0, 0, 40), TextColor3 = T.ink, Visible = false, TextStrokeTransparency = 1,
}, { body = T.gold })
obtainButton.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonA then
        pressedOfferId = targetOffer and targetOffer.id or nil
    end
end)
local autoButton = button(actionCard, "ASPI : OUI", function()
    if state then send("SetSuction", { enabled = state.suctionEnabled == false }) end
end, { Position = UDim2.new(0, 12, 0, 82), Size = UDim2.new(0.42, -14, 0, 40), TextSize = 15, ZIndex = 2 }, { body = T.green })
local function blow()
    if os.clock() < blowReadyAt then return end
    if send("Blow") then blowReadyAt = os.clock() + (tonumber(Config.BLOW_COOLDOWN) or 8) end
end
local blowButton = button(actionCard, "💨 SOUFFLER [F]", blow, { Position = UDim2.new(0.42, 4, 0, 82), Size = UDim2.new(0.58, -16, 0, 40), TextSize = 15, ZIndex = 2 }, { body = T.orange })

-- ---------------------------------------------------------------------------
-- Toasts and centre announcements
-- ---------------------------------------------------------------------------
local toast = card(root, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 74), Size = UDim2.new(0.5, 0, 0, 58), Visible = false, ZIndex = 30 }, T.cardDark, darker(T.cardDark))
make("UISizeConstraint", { MinSize = Vector2.new(240, 58), MaxSize = Vector2.new(520, 84) }, toast)
local toastLabel = label(toast, "", 16, T.white, { Position = UDim2.fromOffset(14, 6), Size = UDim2.new(1, -28, 1, -12), TextWrapped = true, ZIndex = 31, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0 })
local function notify(message, kind)
    if type(message) ~= "string" or message == "" then return end
    toastSerial = toastSerial + 1
    local serial = toastSerial
    toastLabel.Text = message
    local isError = kind == "Error" or kind == "Warning" or kind == "Robbed"
    toastLabel.TextColor3 = isError and Color3.fromRGB(255, 226, 226) or T.white
    local tint = isError and T.red or (kind == "Success" and T.green or (kind == "Steal" and T.orange or T.cardDark))
    for _, child in ipairs(toast:GetChildren()) do
        if child:IsA("UIGradient") then child.Color = ColorSequence.new(tint, darker(tint)) end
    end
    toast.Visible = true
    toast.Size = UDim2.new(0.5, 0, 0, 58)
    task.delay(4.2, function()
        if serial == toastSerial and toast.Parent then toast.Visible = false end
    end)
end
local announceSerial = 0
local function announce(bigText, smallText, color, seconds)
    announceSerial = announceSerial + 1
    local serial = announceSerial
    local holder = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.3, 0), Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, ZIndex = 40 }, root)
    local big = label(holder, bigText, 54, color or T.gold, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(700, 70), Font = FONT_TITLE, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0, ZIndex = 41 })
    if smallText then
        label(holder, smallText, 22, T.white, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 34), Size = UDim2.fromOffset(700, 30), TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0, ZIndex = 41 })
    end
    holder.Size = UDim2.fromOffset(700, 110)
    big.Rotation = -4
    big.TextSize = 12
    TweenService:Create(big, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { TextSize = 54, Rotation = -2 }):Play()
    task.delay(seconds or 2.4, function()
        if holder.Parent then
            TweenService:Create(big, TweenInfo.new(0.25), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
            task.wait(0.28)
            holder:Destroy()
        end
    end)
    return serial
end

-- ---------------------------------------------------------------------------
-- Panel overlay
-- ---------------------------------------------------------------------------
local overlay = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.dim, BackgroundTransparency = 0.45, Visible = false, ZIndex = 20 }, root)
local panel = card(overlay, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromScale(0.9, 0.86), ZIndex = 21 }, T.panel, T.panelBottom)
make("UISizeConstraint", { MaxSize = Vector2.new(820, 620) }, panel)
stroke(panel, T.ink, 4)
local banner = card(panel, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -6, 0, 6), Size = UDim2.new(0.62, 0, 0, 58), ZIndex = 23, Rotation = -2 }, Color3.fromRGB(120, 190, 255), T.cardDark)
local panelTitle = label(banner, "ATELIER", 30, T.white, { Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -30, 1, 0), Font = FONT_TITLE, ZIndex = 24, TextStrokeTransparency = 0 })
local panelSubtitle = label(panel, "", 14, T.muted, { Position = UDim2.fromOffset(20, 40), Size = UDim2.new(1, -110, 0, 40), TextWrapped = true, ZIndex = 22, TextYAlignment = Enum.TextYAlignment.Bottom })
local function closePanel()
    currentPanel = nil
    overlay.Visible = false
    for _, record in ipairs(previewRecords) do
        if record.node.Parent then
            record.node.CurrentCamera = nil
            for _, child in ipairs(record.node:GetChildren()) do child:Destroy() end
            record.loaded = false
        end
    end
end
local closeButton = button(panel, "X", closePanel, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 8, 0, 6), Size = UDim2.fromOffset(60, 52), TextSize = 30, ZIndex = 25, Rotation = 3, TextStrokeTransparency = 0 }, { body = T.red })
local tabs = make("ScrollingFrame", {
    Position = UDim2.fromOffset(18, 86), Size = UDim2.new(1, -36, 0, 44),
    BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0,
    ScrollingDirection = Enum.ScrollingDirection.X, CanvasSize = UDim2.new(),
    AutomaticCanvasSize = Enum.AutomaticSize.X, ZIndex = 22,
}, panel)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, tabs)
local content = make("ScrollingFrame", {
    Position = UDim2.fromOffset(18, 138), Size = UDim2.new(1, -36, 1, -154),
    BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6,
    ScrollBarImageColor3 = T.ink, CanvasSize = UDim2.new(),
    AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
    ZIndex = 22,
}, panel)
local function clearContent()
    dynamicLabels = {}
    previewRecords = {}
    for _, child in ipairs(content:GetChildren()) do child:Destroy() end
    make("UIPadding", { PaddingRight = UDim.new(0, 10), PaddingBottom = UDim.new(0, 14), PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4) }, content)
    make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, content)
end
local function row(height, order, color)
    local base = color or T.card
    return card(content, { Size = UDim2.new(1, -4, 0, height), LayoutOrder = order or 1, ZIndex = 23 }, base, darker(base, 0.18))
end
local function heroRow(height, order)
    local node = row(height, order, T.gold)
    for _, child in ipairs(node:GetChildren()) do
        if child:IsA("UIGradient") then child.Color = ColorSequence.new(Color3.fromRGB(255, 236, 130), T.goldDeep) end
    end
    return node
end
local function paragraph(text, tint, height, order, color)
    local node = row(height or 66, order, color)
    label(node, text, 15, tint or T.white, { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 1, -16), TextWrapped = true, ZIndex = 24, TextYAlignment = Enum.TextYAlignment.Top })
    return node
end
local function liveParagraph(reader, tint, height, order, color)
    local node = paragraph(reader(), tint, height, order, color)
    table.insert(dynamicLabels, { node = node:FindFirstChildWhichIsA("TextLabel"), reader = reader })
    return node
end
local function itemPreview(parent, id, props)
    local properties = {
        BackgroundTransparency = 1, Size = UDim2.fromOffset(76, 76),
        Ambient = Color3.fromRGB(200, 210, 230), LightColor = Color3.fromRGB(255, 245, 225),
        LightDirection = Vector3.new(-1, -2, -1), ZIndex = 25,
    }
    for key, value in pairs(props or {}) do properties[key] = value end
    local viewport = make("ViewportFrame", properties, parent)
    table.insert(previewRecords, { node = viewport, id = id, loaded = false, spin = 0 })
    return viewport
end
local function refreshPreviews()
    if not overlay.Visible then return end
    local library = ReplicatedStorage:FindFirstChild("AspiPreviews")
    if not library then return end
    local visibleTop = content.AbsolutePosition.Y
    local visibleBottom = visibleTop + content.AbsoluteSize.Y
    local activeCount = 0
    for _, record in ipairs(previewRecords) do
        if record.loaded then activeCount = activeCount + 1 end
    end
    for _, record in ipairs(previewRecords) do
        local viewport = record.node
        if viewport.Parent and viewport.AbsolutePosition.Y + viewport.AbsoluteSize.Y >= visibleTop and viewport.AbsolutePosition.Y <= visibleBottom then
            if not record.loaded and activeCount < 12 then
                local source = library:FindFirstChild(record.id)
                if source and source:IsA("Model") then
                    local clone = source:Clone()
                    local worldModel = make("WorldModel", {}, viewport)
                    clone.Parent = worldModel
                    local bounds, size = clone:GetBoundingBox()
                    local center = bounds.Position
                    local distance = math.max(size.X, size.Y, size.Z, 0.5) * 2.3
                    local camera = make("Camera", {
                        FieldOfView = 30,
                        CFrame = CFrame.lookAt(center + Vector3.new(1, 0.8, 1).Unit * distance, center),
                    }, viewport)
                    viewport.CurrentCamera = camera
                    record.loaded = true
                    record.model = clone
                    record.center = center
                    record.distance = distance
                    record.camera = camera
                    activeCount = activeCount + 1
                end
            end
        elseif record.loaded then
            viewport.CurrentCamera = nil
            for _, child in ipairs(viewport:GetChildren()) do child:Destroy() end
            record.loaded = false
            activeCount = math.max(0, activeCount - 1)
        end
    end
end
content:GetPropertyChangedSignal("CanvasPosition"):Connect(refreshPreviews)

local function stableSignature(value)
    local valueType = type(value)
    if valueType ~= "table" then return valueType .. ":" .. tostring(value) end
    local keys = {}
    for key in pairs(value) do table.insert(keys, key) end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, key in ipairs(keys) do
        local item = value[key]
        local encoded = stableSignature(item)
        table.insert(parts, tostring(#tostring(key)) .. ":" .. tostring(key) .. tostring(#encoded) .. ":" .. encoded)
    end
    return "{" .. table.concat(parts, "|") .. "}"
end
local renderPanel
local function setTabs(names)
    for _, child in ipairs(tabs:GetChildren()) do
        if child:IsA("GuiButton") then child:Destroy() end
    end
    for index, name in ipairs(names) do
        local active = currentTab == name
        local node = button(tabs, name, function()
            currentTab = name
            content.CanvasPosition = Vector2.new(0, 0)
            renderedRevision = -1
            renderPanel()
        end, {
            Size = UDim2.fromOffset(math.max(96, #name * 9 + 26), 38), LayoutOrder = index, TextSize = 15,
            TextColor3 = active and T.ink or T.white, ZIndex = 23, TextStrokeTransparency = active and 1 or 0.2,
        }, { body = active and T.gold or T.cardDark, radius = 999 })
    end
end

local function merchantSubtitle()
    if state and state.nearMerchant then return "Tu es chez Mado. Vends ton butin et améliore ton aspi." end
    local distance = ""
    local character = player.Character
    local hrp = character and character:FindFirstChild("HumanoidRootPart")
    local position = state and state.merchantPosition
    if hrp and type(position) == "table" and tonumber(position.x) and tonumber(position.y) and tonumber(position.z) then
        distance = " (" .. math.floor((Vector3.new(position.x, position.y, position.z) - hrp.Position).Magnitude) .. " pas)"
    end
    return "Rejoins Mado à la sortie sud" .. distance .. " pour vendre ou acheter."
end
local moduleDescriptions = {
    range = "Aspire les objets de plus loin.", power = "Augmente la puissance de ton aspirateur.",
    capacity = "Emporte davantage de butin avant de vendre.", speed = "Déplace-toi plus vite.",
    capture = "Aspire les objets plus rapidement.", captureMultiplier = "Aspire les objets plus rapidement.",
    walkSpeed = "Déplace-toi plus vite.",
}
local function sortedValues(dictionary)
    local values = {}
    for _, value in pairs(dictionary or {}) do if type(value) == "table" then table.insert(values, value) end end
    table.sort(values, function(a, b)
        if (a.minLevel or 0) ~= (b.minLevel or 0) then return (a.minLevel or 0) < (b.minLevel or 0) end
        return tostring(a.id) < tostring(b.id)
    end)
    return values
end
local function findCosmetic(id)
    for _, cosmetic in pairs(Catalog and Catalog.Cosmetics or {}) do
        if cosmetic.id == id then return cosmetic end
    end
    return nil
end
local function priceTag(parent, text, props)
    local holder = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(110, 30), ZIndex = 25 }, parent)
    for key, value in pairs(props or {}) do holder[key] = value end
    coinIcon(holder, 26, { Position = UDim2.fromOffset(0, 2), ZIndex = 26 })
    label(holder, text, 19, T.gold, { Position = UDim2.fromOffset(32, 0), Size = UDim2.new(1, -32, 1, 0), ZIndex = 26, TextStrokeTransparency = 0 })
    return holder
end

-- ---------------------------------------------------------------------------
-- Panels
-- ---------------------------------------------------------------------------
local function renderMerchant()
    panelTitle.Text = "ATELIER MADO"
    panelSubtitle.Text = merchantSubtitle()
    setTabs({ "Vendre", "Aspirateur", "Sac", "Modules" })
    if currentTab == "Sac" then
        local summary = row(120, 1)
        label(summary, "🎒 " .. tostring(state.bagName or "Sac"), 24, T.gold, { Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 30), ZIndex = 24, Font = FONT_TITLE, TextStrokeTransparency = 0 })
        label(summary, "Place : " .. compact(state.bagVolume) .. " / " .. compact(state.capacity) .. "   ·   Sac niveau " .. tostring(state.bagLevel or 1) .. " / " .. tostring(#(Catalog.Bags or {})), 16, T.white, { Position = UDim2.fromOffset(14, 48), Size = UDim2.new(1, -28, 0, 26), ZIndex = 24 })
        label(summary, "Le sac s'améliore à part : un plus grand sac = moins d'allers-retours chez Mado.", 14, T.muted, { Position = UDim2.fromOffset(14, 78), Size = UDim2.new(1, -28, 0, 36), TextWrapped = true, ZIndex = 24 })
        if (state.nextBagCost or 0) > 0 then
            local upgrade = heroRow(112, 2)
            label(upgrade, "🎒 " .. tostring(state.nextBagName or "Sac suivant") .. "  →  " .. tostring(state.nextBagCapacity or 0) .. " de place", 19, T.ink, { Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -160, 0, 30), ZIndex = 24, Font = FONT_TITLE, TextStrokeTransparency = 1 })
            priceTag(upgrade, compact(state.nextBagCost), { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(130, 30) })
            local affordable = (state.coins or 0) >= (state.nextBagCost or 0)
            button(upgrade, affordable and "⬆️ AGRANDIR LE SAC" or ("IL MANQUE " .. compact((state.nextBagCost or 0) - (state.coins or 0)) .. " PIÈCES"), function() send("UpgradeBag") end, { Position = UDim2.fromOffset(12, 52), Size = UDim2.new(1, -24, 0, 46), TextSize = 18, ZIndex = 24 }, { body = affordable and T.green or T.cardDark })
        else
            paragraph("Ton sac est le plus grand possible. Bravo !", T.white, 60, 2)
        end
        local ladder = row(28 + 26 * #(Catalog.Bags or {}), 3)
        label(ladder, "TOUS LES SACS", 14, T.white, { Position = UDim2.fromOffset(14, 6), ZIndex = 24 })
        for index, bag in ipairs(Catalog.Bags or {}) do
            local owned = index <= (state.bagLevel or 1)
            label(ladder, (owned and "✅ " or "🔒 ") .. bag.name .. "  ·  " .. bag.capacity .. " de place" .. (bag.cost > 0 and ("  ·  " .. compact(bag.cost) .. " $") or ""), 14, owned and T.white or T.muted, { Position = UDim2.fromOffset(14, 28 + (index - 1) * 26), Size = UDim2.new(1, -28, 0, 24), ZIndex = 24, TextStrokeTransparency = owned and 0.15 or 0.6 })
        end
    elseif currentTab == "Vendre" then
        local summary = heroRow(140, 1)
        label(summary, "TON BUTIN", 15, T.ink, { Position = UDim2.fromOffset(16, 10), ZIndex = 24, TextStrokeTransparency = 1 })
        coinIcon(summary, 44, { Position = UDim2.fromOffset(16, 40), ZIndex = 24 })
        label(summary, compact(state.bagValue) .. " pièces", 36, T.ink, { Position = UDim2.fromOffset(70, 36), Size = UDim2.new(1, -90, 0, 50), ZIndex = 24, Font = FONT_TITLE, TextStrokeTransparency = 1 })
        label(summary, tostring(state.bagCount or 0) .. " objets  ·  " .. compact(state.bagVolume) .. " / " .. compact(state.capacity) .. " de volume", 15, T.ink, { Position = UDim2.fromOffset(16, 100), Size = UDim2.new(1, -32, 0, 24), ZIndex = 24, TextStrokeTransparency = 1 })
        local actions = row(70, 2)
        button(actions, "💰 VENDRE TOUT", function() send("Sell") end, { Position = UDim2.fromOffset(12, 12), Size = UDim2.new(1, -24, 0, 46), TextSize = 20, ZIndex = 24 }, { body = T.green })
        paragraph("Les objets vendus restent dans ton album. Ton premier passage chez Mado offre un bonus et un pack de looks.", T.white, 70, 3)
        paragraph("Mado est derrière la sortie sud (suis la flèche). Dans la maison, un rival peut souffler sur toi et faire tomber 3 objets de ton sac !", T.white, 84, 4, T.pink)
    elseif currentTab == "Aspirateur" then
        local summary = row(150, 1)
        label(summary, state.chassisName or "Aspirateur", 24, T.gold, { Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 30), ZIndex = 24, Font = FONT_TITLE, TextStrokeTransparency = 0 })
        label(summary, "NIVEAU " .. tostring(state.level or 1), 16, T.white, { Position = UDim2.fromOffset(14, 46), ZIndex = 24 })
        label(summary, "⚡ Puissance " .. compact(state.power) .. "   🌀 " .. tostring(state.captureSlots or 1) .. " objet(s) à la fois   📏 Portée " .. string.format("%.1f", state.range or 0), 15, T.muted, { Position = UDim2.fromOffset(14, 76), Size = UDim2.new(1, -28, 0, 60), TextWrapped = true, ZIndex = 24 })
        if state.nextLevel and state.nextLevel > (state.personalLevel or state.level or 1) and (state.nextCost or 0) > 0 then
            local upgrade = heroRow(112, 2)
            label(upgrade, "NIVEAU " .. tostring(state.nextLevel), 20, T.ink, { Position = UDim2.fromOffset(14, 10), Size = UDim2.new(0.5, 0, 0, 28), ZIndex = 24, Font = FONT_TITLE, TextStrokeTransparency = 1 })
            priceTag(upgrade, compact(state.nextCost), { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(130, 30) })
            local affordable = (state.coins or 0) >= (state.nextCost or 0)
            button(upgrade, affordable and "⬆️ AMÉLIORER L'ASPI" or ("IL MANQUE " .. compact((state.nextCost or 0) - (state.coins or 0)) .. " PIÈCES"), function() send("Upgrade") end, { Position = UDim2.fromOffset(12, 52), Size = UDim2.new(1, -24, 0, 46), TextSize = 18, ZIndex = 24 }, { body = affordable and T.green or T.cardDark })
        else
            paragraph("Niveau maximum atteint. Complète ta collection et vise les classements !", T.white, 70, 2)
        end
        paragraph("Un aspi plus puissant aspire instantanément les petits objets, en avale plusieurs à la fois et ouvre les pièces suivantes de la maison.", T.muted, 66, 3)
    else
        paragraph("Un seul module équipé à la fois. Achète-le chez Mado puis choisis celui qui correspond à ta prochaine collecte.", T.muted, 66, 0)
        for index, module in ipairs(sortedValues(Catalog.Modules)) do
            local entry = row(132, index)
            local owned = state.ownedModules and state.ownedModules[module.id]
            local equipped = state.equippedModule == module.id
            label(entry, module.name, 18, equipped and T.gold or T.white, { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -24, 0, 24), ZIndex = 24 })
            label(entry, module.description or moduleDescriptions[module.kind] or "Modifie les performances de ton aspirateur.", 14, T.muted, { Position = UDim2.fromOffset(14, 34), Size = UDim2.new(1, -160, 0, 40), TextWrapped = true, ZIndex = 24 })
            label(entry, "Niv. " .. tostring(module.minLevel or 1), 14, T.white, { Position = UDim2.fromOffset(14, 84), Size = UDim2.fromOffset(120, 24), ZIndex = 24 })
            if not owned then priceTag(entry, compact(module.cost), { Position = UDim2.fromOffset(90, 80), Size = UDim2.fromOffset(120, 30) }) end
            button(entry, equipped and "✅ ÉQUIPÉ" or (owned and "ÉQUIPER" or "ACHETER"), function()
                if equipped then return end
                send(owned and "EquipModule" or "BuyModule", { id = module.id })
            end, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.fromOffset(140, 40), TextSize = 15, ZIndex = 24 }, { body = equipped and T.gold or (owned and T.green or T.orange) })
        end
    end
end

local albumSelection = nil
local function renderAlbum()
    panelTitle.Text = "ALBUM"
    panelSubtitle.Text = tostring(state.albumCount or 0) .. " / " .. tostring(#Catalog.ItemOrder) .. " découvertes. Touche un objet pour voir ses caractéristiques."
    setTabs({ "Tous", "Trouvés", "À trouver" })
    if albumSelection and Catalog.Items[albumSelection] then
        local item = Catalog.Items[albumSelection]
        local rare = rarity(item.rarityIndex)
        local found = state.album and state.album[item.id]
        local detail = row(110, 0, colorFrom(rare.color))
        itemPreview(detail, item.id, { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(94, 94), ImageColor3 = found and Color3.new(1, 1, 1) or Color3.fromRGB(8, 8, 14) })
        label(detail, found and item.name or "???", 22, T.white, { Position = UDim2.fromOffset(110, 8), Size = UDim2.new(1, -120, 0, 30), ZIndex = 24, TextStrokeTransparency = 0 })
        label(detail, string.upper(rare.name) .. "  ·  Niveau " .. item.minLevel .. "  ·  " .. (found and "Découvert ✅" or "À découvrir"), 14, T.white, { Position = UDim2.fromOffset(110, 40), Size = UDim2.new(1, -120, 0, 24), ZIndex = 24 })
        label(detail, found and ("Valeur " .. compact(item.value) .. " pièces  ·  Volume " .. item.volume) or ("Se trouve : " .. (function() for _, sector in ipairs(Catalog.Sectors) do if sector.id == item.sector then return sector.name end end return "?" end)() .. "  ·  Aspire-le pour le découvrir !"), 14, T.white, { Position = UDim2.fromOffset(110, 66), Size = UDim2.new(1, -120, 0, 36), TextWrapped = true, ZIndex = 24 })
    end
    local grid = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -4, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, ZIndex = 23 }, content)
    local columns = panel.AbsoluteSize.X < 520 and 2 or (panel.AbsoluteSize.X < 700 and 3 or 4)
    make("UIGridLayout", {
        CellPadding = UDim2.fromOffset(8, 8), CellSize = UDim2.new(1 / columns, -8, 0, 172),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, grid)
    for index, id in ipairs(Catalog.ItemOrder) do
        local item = Catalog.Items[id]
        local found = state.album and state.album[id]
        if currentTab == "Tous" or (currentTab == "Trouvés" and found) or (currentTab == "À trouver" and not found) then
            local rare = rarity(item.rarityIndex)
            local rareColor = colorFrom(rare.color)
            local entry = button(grid, "", function()
                albumSelection = id
                renderPanel()
            end, { LayoutOrder = index, ZIndex = 24, TextStrokeTransparency = 1 }, { body = found and rareColor or T.cardDark, radius = 16 })
            label(entry, found and "TROUVÉ" or "?", 12, T.white, { Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 18), ZIndex = 25, TextStrokeTransparency = 0 })
            itemPreview(entry, id, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 24), Size = UDim2.fromOffset(104, 78), ImageColor3 = found and Color3.new(1, 1, 1) or Color3.fromRGB(8, 8, 14) })
            if not found then
                label(entry, "?", 40, T.white, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 34), Size = UDim2.fromOffset(60, 60), TextXAlignment = Enum.TextXAlignment.Center, Font = FONT_TITLE, ZIndex = 26, TextStrokeTransparency = 0 })
            end
            label(entry, found and item.name or "???", 15, T.white, { Position = UDim2.fromOffset(8, 104), Size = UDim2.new(1, -16, 0, 40), TextWrapped = true, ZIndex = 25, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0 })
            label(entry, rare.name .. " · niv. " .. item.minLevel, 12, T.white, { Position = UDim2.fromOffset(8, 146), Size = UDim2.new(1, -16, 0, 20), ZIndex = 25, TextXAlignment = Enum.TextXAlignment.Center })
        end
    end
end

local function renderPacks()
    panelTitle.Text = "VESTIAIRE"
    panelSubtitle.Text = tostring(state.packs or 0) .. " packs  ·  " .. compact(state.threads) .. " fils  ·  Packs gagnés avec les missions, les défis et ta première vente."
    setTabs({ "Ouvrir", "Mes looks", "Fabriquer" })
    if currentTab == "Ouvrir" then
        local hero = heroRow(150, 1)
        label(hero, "🎁 UN OBJET SURPRISE T'ATTEND", 22, T.ink, { Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 40), TextWrapped = true, Font = FONT_TITLE, ZIndex = 24, TextStrokeTransparency = 1 })
        label(hero, "Chaque pack révèle un objet en 3D (parfois légendaire ou mythique !). Les doublons donnent des fils pour fabriquer des looks.", 14, T.ink, { Position = UDim2.fromOffset(14, 54), Size = UDim2.new(1, -28, 0, 40), TextWrapped = true, ZIndex = 24, TextStrokeTransparency = 1 })
        button(hero, "OUVRIR UN PACK  ·  " .. tostring(state.packs or 0), function()
            if (state.packs or 0) < 1 then notify("Gagne un pack avec ta première vente ou les défis.", "Warning") return end
            send("OpenPack")
        end, { Position = UDim2.fromOffset(12, 100), Size = UDim2.new(1, -24, 0, 42), TextSize = 18, ZIndex = 24 }, { body = (state.packs or 0) > 0 and T.green or T.cardDark })
        if cosmeticResult then
            local revealed = Catalog.Items[cosmeticResult.itemId or cosmeticResult.id]
            local rare = rarity(revealed and revealed.rarityIndex or cosmeticResult.rarityIndex)
            local resultText = revealed and revealed.name or cosmeticResult.name or cosmeticResult.message or "Nouvelle surprise !"
            paragraph("DERNIER PACK · " .. string.upper(rare.name) .. "\n" .. resultText .. (cosmeticResult.duplicate and "\nDoublon : fils ajoutés." or "\nRetrouve-le dans BOUTIQUE ▸ Livraisons."), T.white, 96, 2, colorFrom(rare.color))
        end
        local odds = {}
        for index, weight in ipairs(Catalog.RarityWeights or {}) do
            local value = type(weight) == "table" and (weight.weight or weight.chance or 0) or weight
            table.insert(odds, { name = rarity(index).name, value = tonumber(value) or 0 })
        end
        local total = 0
        for _, value in ipairs(odds) do total = total + value.value end
        if total > 0 then
            local parts = {}
            for _, value in ipairs(odds) do table.insert(parts, value.name .. " " .. string.format("%.2f", value.value / total * 100) .. " %") end
            paragraph("Probabilités du pack :\n" .. table.concat(parts, "  ·  "), T.muted, 96, 3)
        end
        paragraph("Garantie rare ou mieux dans " .. math.max(1, 10 - (state.pityRare or 0)) .. " packs maximum. Garantie mythique dans " .. math.max(1, 200 - (state.pityMythic or 0)) .. " packs maximum.", T.white, 70, 4)
    else
        if currentTab == "Fabriquer" then paragraph("Utilise les fils de tes doublons pour choisir le look que tu veux. Aucun tirage aléatoire.", T.muted, 60, 0) end
        local shown = 0
        for index, cosmetic in ipairs(Catalog.Cosmetics or {}) do
            local owned = state.ownedCosmetics and state.ownedCosmetics[cosmetic.id]
            local equipped = state.equippedCosmetic == cosmetic.id
            if currentTab == "Fabriquer" or owned then
                shown = shown + 1
                local rare = rarity(cosmetic.rarityIndex)
                local entry = row(76, index, colorFrom(rare.color))
                label(entry, cosmetic.name, 17, T.white, { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -180, 0, 28), TextWrapped = true, ZIndex = 24, TextStrokeTransparency = 0 })
                label(entry, string.upper(rare.name) .. "  ·  Motif d'aspi", 13, T.white, { Position = UDim2.fromOffset(14, 40), Size = UDim2.new(1, -180, 0, 24), ZIndex = 24 })
                local actionText = equipped and "✅ ÉQUIPÉ" or (owned and "ÉQUIPER" or ("🧵 " .. compact(cosmetic.craftThreads) .. " FILS"))
                button(entry, actionText, function()
                    if equipped then return end
                    send(owned and "EquipCosmetic" or "CraftCosmetic", { id = cosmetic.id })
                end, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(150, 40), ZIndex = 24, TextSize = 14 }, { body = equipped and T.gold or (owned and T.green or T.cardDark) })
            end
        end
        if shown == 0 then paragraph("Ton vestiaire attend son premier look ! Vends ton premier sac pour obtenir un pack.", T.white, 80, 1, T.gold) end
    end
end

local function offerPrice(offer)
    local productId = type(offer) == "table" and tonumber(offer.productId) or nil
    local price = productId and productPrices[productId] or nil
    if not price or price ~= price or price < 0 or price == math.huge then return nil end
    return tostring(math.floor(price))
end
local function resolveProductPrices(commerce)
    if type(commerce) ~= "table" or not commerce.enabled then return end
    for _, offer in ipairs(commerce.offers or {}) do
        local productId = tonumber(offer.productId)
        if productId and productId > 0 and (not productPriceRequests[productId] or os.clock() - productPriceRequests[productId] > 90) then
            productPriceRequests[productId] = os.clock()
            table.insert(productPriceQueue, productId)
        end
    end
    while productPriceWorkers < 3 and #productPriceQueue > 0 do
        productPriceWorkers = productPriceWorkers + 1
        task.spawn(function()
            while not stopped and #productPriceQueue > 0 do
                local productId = table.remove(productPriceQueue, 1)
                local ok, info = pcall(function()
                    return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
                end)
                if not stopped then
                    if ok and type(info) == "table" and tonumber(info.PriceInRobux) and info.PriceInRobux >= 0 then
                        productPrices[productId] = info.PriceInRobux
                    else
                        productPrices[productId] = nil
                    end
                end
            end
            productPriceWorkers = math.max(0, productPriceWorkers - 1)
        end)
    end
end
local function matchingOffer(itemId)
    local commerce = state and state.commerce
    if type(commerce) ~= "table" or not commerce.enabled then return nil end
    for _, offer in ipairs(commerce.offers or {}) do
        if offer.available and offer.kind == "item" and offer.itemId == itemId and offerPrice(offer) then return offer end
    end
    return nil
end
local function robuxTag(parent, text, props)
    local holder = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(120, 34), ZIndex = 25 }, parent)
    for key, value in pairs(props or {}) do holder[key] = value end
    local icon = make("Frame", { BackgroundColor3 = T.green, Size = UDim2.fromOffset(28, 28), Position = UDim2.fromOffset(0, 3), Rotation = 45, ZIndex = 26 }, holder)
    corner(icon, 6)
    stroke(icon, T.ink, 2)
    label(holder, text, 20, T.white, { Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -38, 1, 0), ZIndex = 26, TextStrokeTransparency = 0 })
    return holder
end
local function renderCommerce()
    local commerce = type(state.commerce) == "table" and state.commerce or {}
    panelTitle.Text = "BOUTIQUE"
    panelSubtitle.Text = "Du contenu précis, annoncé avant l'achat. Le prix final est confirmé par Roblox."
    setTabs({ "Objets", "Pièces", "Chambre forte", "Livraisons" })
    if currentTab == "Livraisons" then
        panelSubtitle.Text = "Tes objets achetés restent ici jusqu'à leur retrait. Aucun délai, aucun niveau requis."
        local ids = {}
        for id, count in pairs(state.deliveries or {}) do if tonumber(count) and count > 0 then table.insert(ids, id) end end
        table.sort(ids)
        if #ids == 0 then paragraph("Aucune livraison en attente. Les objets achetés apparaîtront ici.", T.muted, 70, 1) end
        for index, id in ipairs(ids) do
            local item = Catalog.Items[id]
            if item then
                local count = state.deliveries[id]
                local entry = row(150, index)
                itemPreview(entry, id, { Position = UDim2.fromOffset(8, 10), Size = UDim2.fromOffset(86, 85) })
                label(entry, item.name .. " ×" .. tostring(count), 18, T.white, { Position = UDim2.fromOffset(104, 9), Size = UDim2.new(1, -118, 0, 44), TextWrapped = true, ZIndex = 24 })
                label(entry, "Volume " .. item.volume .. " · Valeur " .. compact(item.value), 14, T.gold, { Position = UDim2.fromOffset(104, 57), Size = UDim2.new(1, -118, 0, 34), TextWrapped = true, ZIndex = 24 })
                local fits = (state.capacity or 0) - (state.bagVolume or 0) >= item.volume
                button(entry, fits and "RÉCUPÉRER DANS MON SAC" or "FAIS DE LA PLACE DANS TON SAC", function()
                    if not fits then notify("Vends ton butin ou améliore la cuve. Ta livraison reste ici.", "Warning") return end
                    send("ClaimDelivery", { id = id })
                end, { Position = UDim2.fromOffset(10, 102), Size = UDim2.new(1, -20, 0, 40), TextSize = 14, ZIndex = 24 }, { body = fits and T.green or T.cardDark })
            end
        end
        return
    end
    if not commerce.enabled then
        paragraph("Les achats sont momentanément indisponibles. Tu peux continuer à tout explorer et faire progresser ton aspi en jouant.", T.white, 90, 1)
        paragraph("Une livraison en attente ? Retrouve-la dans l'onglet Livraisons.", T.muted, 60, 2)
        return
    end
    local expectedKind = currentTab == "Pièces" and "coins" or (currentTab == "Chambre forte" and "vault" or "item")
    if expectedKind == "vault" then
        paragraph(state.vaultAllowed and "✅ La Chambre forte t'est ouverte ! Elle se trouve derrière le Musée des trésors." or ("🔒 La Chambre forte : uniquement du rare, de l'épique, du légendaire et du mythique (chances truquées !). Ouverte au niveau " .. tostring(state.vaultMinLevel or 28) .. " ou avec le Pass."), T.white, 84, 0, T.pink)
    elseif expectedKind == "item" then
        paragraph("Un objet acheté doit pouvoir être aspiré par ton aspi (niveau requis), sauf les légendaires et mythiques qui sont livrés directement.", T.muted, 66, 0)
    end
    local shown = 0
    for index, offer in ipairs(commerce.offers or {}) do
        if offer.kind == expectedKind or (expectedKind == "coins" and offer.kind == "level") or (expectedKind == "vault" and offer.kind == "cosmetic") then
            shown = shown + 1
            local item = offer.itemId and Catalog.Items[offer.itemId]
            local price = offerPrice(offer)
            local available = offer.available and price ~= nil
            local featured = offer.id == selectedOfferId
            local entry = featured and heroRow(150, 1) or row(150, index + 2)
            local textColor = featured and T.ink or T.white
            if item then
                itemPreview(entry, item.id, { Position = UDim2.fromOffset(8, 10), Size = UDim2.fromOffset(100, 100) })
            else
                label(entry, offer.kind == "level" and "+1\nNIV." or (offer.kind == "vault" and "💎" or (expectedKind == "coins" and "+" .. compact(offer.amount) or "LOOK")), 26, textColor, { Position = UDim2.fromOffset(8, 16), Size = UDim2.fromOffset(100, 90), TextXAlignment = Enum.TextXAlignment.Center, Font = FONT_TITLE, ZIndex = 24, TextWrapped = true, TextStrokeTransparency = featured and 1 or 0 })
            end
            label(entry, offer.name or (item and item.name) or "Offre", 22, textColor, { Position = UDim2.fromOffset(118, 10), Size = UDim2.new(1, -280, 0, 32), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 24, Font = FONT_TITLE, TextStrokeTransparency = featured and 1 or 0 })
            local explanation = item and ("• 1 × " .. item.name .. "\n• Livraison conservée jusqu'au retrait") or (expectedKind == "coins" and ("• " .. compact(offer.amount) .. " pièces ajoutées à ton solde") or "• Un look précis pour ton aspirateur")
            if offer.kind == "level" then explanation = "• +1 niveau immédiat\n• Déjà niveau 30 ? " .. compact(offer.maxLevelCoins) .. " pièces à la place" end
            if offer.kind == "vault" then explanation = "• Accès permanent à la Chambre forte\n• Déjà possédé ? " .. compact(offer.maxLevelCoins) .. " pièces à la place" end
            if offer.levelLocked then explanation = "🔒 Aspirateur niveau " .. tostring(offer.levelLocked) .. " requis pour cet objet.\nAméliore ton aspi chez Mado d'abord." end
            label(entry, explanation, 14, textColor, { Position = UDim2.fromOffset(118, 46), Size = UDim2.new(1, -280, 0, 70), TextWrapped = true, ZIndex = 24, TextYAlignment = Enum.TextYAlignment.Top, TextStrokeTransparency = featured and 1 or 0.2 })
            if available then robuxTag(entry, price, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(120, 34) }) end
            button(entry, available and "OBTENIR" or (offer.levelLocked and ("NIVEAU " .. tostring(offer.levelLocked)) or (offer.available and "PRIX INDISPONIBLE" or "INDISPONIBLE")), function()
                if not available then notify("Cette offre est indisponible pour le moment.", "Warning") return end
                send("RequestPurchase", { id = offer.id })
            end, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -12), Size = UDim2.fromOffset(150, 44), TextSize = 18, ZIndex = 24 }, { body = available and T.green or T.cardDark })
        end
    end
    if shown == 0 then paragraph("Aucune offre disponible dans cette catégorie pour le moment.", T.muted, 70, 1) end
end

local function renderSettings()
    panelTitle.Text = "RÉGLAGES"
    panelSubtitle.Text = "Ces réglages s'appliquent à ta partie."
    setTabs({ "Confort" })
    local rivalry = row(120, 0, T.pink)
    label(rivalry, "⚔️ MODE RIVALITÉ", 17, T.white, { Position = UDim2.fromOffset(14, 8), ZIndex = 24, TextStrokeTransparency = 0 })
    label(rivalry, "Rivalité : les autres peuvent souffler sur toi pour faire tomber 3 objets, et toi aussi. Paisible : personne ne vole personne.", 13, T.white, { Position = UDim2.fromOffset(14, 32), Size = UDim2.new(1, -28, 0, 40), ZIndex = 24, TextWrapped = true })
    local peaceful = state.peaceful == true
    button(rivalry, peaceful and "🕊️ PAISIBLE — activer la rivalité" or "⚔️ RIVALITÉ — passer en paisible", function()
        send("SetPeaceful", { enabled = not peaceful })
    end, { Position = UDim2.fromOffset(12, 74), Size = UDim2.new(1, -24, 0, 38), ZIndex = 24, TextSize = 15 }, { body = peaceful and T.cardDark or T.orange })
    local effects = row(104, 1)
    label(effects, "✨ EFFETS VISUELS", 16, T.white, { Position = UDim2.fromOffset(14, 8), ZIndex = 24 })
    label(effects, "Moins de particules et d'animations sur les petits téléphones.", 13, T.muted, { Position = UDim2.fromOffset(14, 32), Size = UDim2.new(1, -28, 0, 22), ZIndex = 24, TextWrapped = true })
    button(effects, reducedEffects and "RÉDUITS" or "COMPLETS", function()
        reducedEffects = not reducedEffects
        player:SetAttribute("AspiReducedEffects", reducedEffects)
        Auras.setReduced(reducedEffects)
        renderedSignature = nil
        renderPanel()
    end, { Position = UDim2.fromOffset(12, 60), Size = UDim2.new(1, -24, 0, 36), ZIndex = 24 }, { body = reducedEffects and T.cardDark or T.green })
    local audio = row(96, 2)
    label(audio, "🔊 SON", 16, T.white, { Position = UDim2.fromOffset(14, 8), ZIndex = 24 })
    button(audio, soundMuted and "COUPÉ" or "ACTIVÉ", function()
        soundMuted = not soundMuted
        player:SetAttribute("AspiSoundMuted", soundMuted)
        soundGroup.Volume = soundMuted and 0 or 1
        if soundObjects.Ambient then
            if soundMuted then soundObjects.Ambient:Pause() else soundObjects.Ambient:Play() end
        end
        renderedSignature = nil
        renderPanel()
    end, { Position = UDim2.fromOffset(12, 44), Size = UDim2.new(1, -24, 0, 38), ZIndex = 24 }, { body = soundMuted and T.cardDark or T.green })
    paragraph(UserInputService.TouchEnabled and "Joystick : bouger · glisse sur l'écran pour tourner la caméra · pince pour zoomer. L'aspi ramasse devant toi." or "ZQSD / WASD : bouger · Clic droit ou glisser : tourner la caméra · Molette : zoom\nF : souffler · E : atelier · C : album · V : duel · B : fermer", T.muted, 96, 3)
end

local function renderRankings()
    local rankings = type(state.rankings) == "table" and state.rankings or {}
    local titles = { GLOBAL = "RECORDS MONDIAUX", SESSION = "RECORDS DE CETTE SESSION", DEVELOPMENT = "RECORDS DE TEST", DISABLED = "RECORDS" }
    panelTitle.Text = titles[rankings.mode] or "RECORDS"
    panelSubtitle.Text = "Défi Express · Même aspi pour tous · Seuls les défis validés comptent."
    local personal = heroRow(88, 0)
    label(personal, "TON RECORD", 13, T.ink, { Position = UDim2.fromOffset(14, 8), ZIndex = 24, TextStrokeTransparency = 1 })
    label(personal, compact(state.bestContractScore) .. " POINTS", 30, T.ink, { Position = UDim2.fromOffset(14, 34), Size = UDim2.new(1, -28, 0, 40), ZIndex = 24, Font = FONT_TITLE, TextStrokeTransparency = 1 })
    if rankings.status == "unavailable" or rankings.mode == "DISABLED" then
        paragraph("Les records ne sont pas disponibles pour le moment. Tu peux toujours jouer un défi.", T.muted, 66, 1)
    elseif rankings.status == "loading" then
        paragraph("Chargement des records…", T.muted, 50, 1)
    elseif rankings.stale or rankings.status == "syncing" then
        paragraph("Mise à jour des records en cours.", T.muted, 50, 1)
    end
    local entries = rankings.entries or {}
    if #entries == 0 and rankings.status ~= "loading" then paragraph("Le tableau attend ses premiers records. À toi de jouer !", T.white, 60, 2) end
    for index, entry in ipairs(entries) do
        local line = row(60, index + 3)
        local own = entry.userId == player.UserId
        label(line, tostring(index <= 3 and ({ "🥇", "🥈", "🥉" })[index] or string.format("%02d", tonumber(entry.rank) or index)), 24, T.white, { Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(48, 60), Font = FONT_TITLE, ZIndex = 24 })
        label(line, tostring(entry.name or "Joueur") .. (own and "  · TOI" or ""), 17, own and T.gold or T.white, { Position = UDim2.fromOffset(66, 0), Size = UDim2.new(1, -220, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 24 })
        label(line, compact(entry.score) .. " pts", 17, T.gold, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 0), Size = UDim2.fromOffset(140, 60), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 24, TextStrokeTransparency = 0 })
    end
end
local function renderContract()
    panelTitle.Text = "DÉFI 90 s"
    panelSubtitle.Text = "Même aspirateur pour tous : montre ton habileté."
    setTabs({ "Défi", "Records" })
    if currentTab == "Records" then renderRankings() return end
    local contract = state.contract or state.race or {}
    local uncertain = contract.phase == "uncertain" or contract.rewardUncertain or contract.requiresReconnect
    if uncertain then
        panelSubtitle.Text = "Reconnecte-toi pour vérifier ta progression. Aucun nouveau défi ne sera lancé."
        paragraph(tostring(contract.message or "La sauvegarde n'a pas pu être confirmée. Reconnecte-toi pour vérifier ta progression."), T.white, 110, 0, T.red)
    end
    paragraph("⏱️ 90 SECONDES. LE MÊME ASPI POUR TOUS.\nAspire régulièrement, vide ta cuve au DÉPÔT et bats ton record.", T.white, 76, 1)
    paragraph("Pour valider : 12 objets, 9 périodes actives de 5 s et au moins 45 s entre ta première et ta dernière capture. Un défi validé = 1 ticket. Trois tickets = 1 pack.", T.muted, 96, 2)
    local action = heroRow(70, 3)
    local actionText = uncertain and "RECONNEXION REQUISE" or (contract.rewardPending and "ENREGISTREMENT…" or (contract.active and "DÉFI EN COURS" or "▶ COMMENCER LE DÉFI"))
    button(action, actionText, function()
        if uncertain then notify(tostring(contract.message or "Reconnecte-toi pour vérifier ta progression."), "Warning") return end
        if contract.rewardPending then notify("Le serveur enregistre ta récompense. Patiente un instant.") return end
        if contract.active then closePanel() return end
        if send("StartContract") then closePanel() end
    end, { Position = UDim2.fromOffset(12, 12), Size = UDim2.new(1, -24, 0, 46), TextSize = 19, ZIndex = 24 }, { body = T.green })
    if contract.active then liveParagraph(function()
        local current = state.race or {}
        return "Temps : " .. remaining(current) .. " s · " .. compact(current.score) .. " points\nPrises " .. tostring(current.captures or 0) .. "/" .. tostring(current.capturesRequired or 12) .. " · Régularité " .. tostring(current.activeWindows or 0) .. "/" .. tostring(current.windowsRequired or 9) .. "\nParticipation " .. math.floor(current.participationSpan or 0) .. "/" .. tostring(current.participationRequired or 45) .. " s"
    end, T.white, 90, 4) end
    if contract.message and not uncertain then paragraph(tostring(contract.message), T.white, 66, 5) end
    liveParagraph(function()
        local current = state.race or {}
        return (tonumber(current.cooldown) or 0) > 0 and ("Prochain défi dans " .. math.ceil(current.cooldown) .. " secondes.") or ("🏆 Ton record : " .. compact(state.bestContractScore) .. " points")
    end, T.muted, 46, 6)
    if state.vouchers or contract.vouchers then paragraph("🎟️ Tes tickets : " .. tostring(state.vouchers or contract.vouchers) .. " / 3", T.muted, 46, 7) end
end

local function renderDuel()
    panelTitle.Text = "DUEL 1 CONTRE 1"
    local duel = type(state.duel) == "table" and state.duel or {}
    panelSubtitle.Text = "Défie un joueur du serveur : " .. tostring(Config.DUEL_SECONDS or 60) .. " s pour aspirer le plus de valeur. Le gagnant remporte un trophée et des pièces."
    setTabs({ "Joueurs", "Classement" })
    if currentTab == "Classement" then
        local rankings = type(state.duelRankings) == "table" and state.duelRankings or {}
        local personal = heroRow(88, 0)
        label(personal, "TES TROPHÉES", 13, T.ink, { Position = UDim2.fromOffset(14, 8), ZIndex = 24, TextStrokeTransparency = 1 })
        label(personal, "🏆 " .. tostring(state.trophies or 0) .. "   ·   " .. tostring(state.duelsWon or 0) .. " victoires / " .. tostring(state.duelsPlayed or 0) .. " duels", 26, T.ink, { Position = UDim2.fromOffset(14, 34), Size = UDim2.new(1, -28, 0, 40), ZIndex = 24, Font = FONT_TITLE, TextStrokeTransparency = 1 })
        local entries = rankings.entries or {}
        if #entries == 0 then paragraph(rankings.status == "loading" and "Chargement du classement…" or "Le classement mondial des duels attend ses premiers champions !", T.white, 60, 1) end
        for index, entry in ipairs(entries) do
            local line = row(60, index + 2)
            local own = entry.userId == player.UserId
            label(line, tostring(index <= 3 and ({ "🥇", "🥈", "🥉" })[index] or string.format("%02d", tonumber(entry.rank) or index)), 24, T.white, { Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(48, 60), Font = FONT_TITLE, ZIndex = 24 })
            label(line, tostring(entry.name or "Joueur") .. (own and "  · TOI" or ""), 17, own and T.gold or T.white, { Position = UDim2.fromOffset(66, 0), Size = UDim2.new(1, -220, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 24 })
            label(line, "🏆 " .. compact(entry.score), 17, T.gold, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 0), Size = UDim2.fromOffset(140, 60), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 24, TextStrokeTransparency = 0 })
        end
        return
    end
    if duel.active then
        liveParagraph(function()
            local current = state.duel or {}
            return "⚔️ DUEL EN COURS contre " .. tostring(current.opponentName or "?") .. "\n" .. remaining(current) .. " s restantes\nToi " .. compact(current.myScore) .. "  ·  " .. compact(current.theirScore) .. " " .. tostring(current.opponentName or "")
        end, T.white, 96, 0, T.pink)
    elseif duel.invite then
        local invite = heroRow(120, 0)
        label(invite, "⚔️ " .. tostring(duel.invite.fromName) .. " te défie !", 22, T.ink, { Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 30), Font = FONT_TITLE, ZIndex = 24, TextStrokeTransparency = 1 })
        table.insert(dynamicLabels, { node = label(invite, "", 14, T.ink, { Position = UDim2.fromOffset(14, 42), Size = UDim2.new(1, -28, 0, 22), ZIndex = 24, TextStrokeTransparency = 1 }), reader = function()
            local current = state.duel and state.duel.invite
            return current and ("Réponds dans " .. remaining(current) .. " s.") or "Défi expiré."
        end })
        button(invite, "✅ ACCEPTER", function() send("DuelAccept", { userId = duel.invite.fromUserId }) end, { Position = UDim2.fromOffset(12, 70), Size = UDim2.new(0.5, -18, 0, 40), ZIndex = 24 }, { body = T.green })
        button(invite, "REFUSER", function() send("DuelDecline") end, { Position = UDim2.new(0.5, 6, 0, 70), Size = UDim2.new(0.5, -18, 0, 40), ZIndex = 24 }, { body = T.red })
    elseif duel.sentTo then
        paragraph("⏳ Défi envoyé à " .. tostring(duel.sentTo) .. ". En attente de sa réponse…", T.white, 56, 0)
    elseif (duel.cooldown or 0) > 0 then
        liveParagraph(function()
            local current = state.duel or {}
            return "Prochain duel possible dans " .. math.ceil(current.cooldown or 0) .. " s."
        end, T.white, 50, 0)
    end
    paragraph("Comment ça marche : chacun garde son propre aspirateur. Pendant " .. tostring(Config.DUEL_SECONDS or 60) .. " s, la valeur de tout ce que tu aspires compte. Souffler sur ton adversaire fait tomber ses objets… que tu peux ramasser !", T.muted, 96, 1)
    local others = 0
    for index, entry in ipairs(state.leaderboard or {}) do
        if entry.userId ~= player.UserId then
            others = others + 1
            local line = row(74, index + 2)
            local busy = entry.inDuel or entry.inContract
            label(line, tostring(entry.name or "Joueur"), 18, T.white, { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -200, 0, 26), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 24, TextStrokeTransparency = 0 })
            label(line, "Niv. " .. tostring(entry.level or 1) .. "  ·  🏆 " .. tostring(entry.trophies or 0) .. "  ·  " .. compact(entry.value) .. " pièces vendues" .. (entry.peaceful and "  ·  🕊️" or ""), 13, T.muted, { Position = UDim2.fromOffset(14, 38), Size = UDim2.new(1, -200, 0, 24), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 24 })
            button(line, busy and "OCCUPÉ" or "⚔️ DÉFIER", function()
                if busy then notify("Ce joueur est occupé.", "Warning") return end
                if duel.active then notify("Termine ton duel d'abord.", "Warning") return end
                send("DuelInvite", { userId = entry.userId })
            end, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(150, 42), ZIndex = 24, TextSize = 16 }, { body = busy and T.cardDark or T.pink })
        end
    end
    if others == 0 then paragraph("Personne d'autre sur ce serveur pour l'instant. Invite tes amis à te rejoindre pour lancer un duel !", T.white, 70, 3) end
end


-- ---------------------------------------------------------------------------
-- Market, missions, quick chat
-- ---------------------------------------------------------------------------
local marketPrices = {}   -- itemId -> chosen price (client-side draft)
local function renderMarket()
    panelTitle.Text = "MARCHÉ"
    local market = type(state.market) == "table" and state.market or { listings = {} }
    panelSubtitle.Text = "Vends tes objets aux autres joueurs du serveur, ou achète les leurs. Pièces uniquement, jamais de Robux."
    setTabs({ "Acheter", "Vendre", "Mes ventes" })
    if currentTab == "Acheter" then
        local shown = 0
        for index, listing in ipairs(market.listings or {}) do
            if not listing.mine then
                shown = shown + 1
                local item = Catalog.Items[listing.itemId]
                local rare = item and rarity(item.rarityIndex) or RARITY_FALLBACK
                local entry = row(112, index, colorFrom(rare.color))
                itemPreview(entry, listing.itemId, { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(96, 96) })
                label(entry, item and item.name or "?", 19, T.white, { Position = UDim2.fromOffset(112, 8), Size = UDim2.new(1, -300, 0, 28), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 24, TextStrokeTransparency = 0 })
                label(entry, string.upper(rare.name) .. "  ·  vendu par " .. tostring(listing.sellerName), 13, T.white, { Position = UDim2.fromOffset(112, 38), Size = UDim2.new(1, -300, 0, 22), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 24 })
                label(entry, item and ("Valeur chez Mado : " .. compact(item.value) .. " $") or "", 13, T.muted, { Position = UDim2.fromOffset(112, 62), Size = UDim2.new(1, -300, 0, 22), ZIndex = 24 })
                priceTag(entry, compact(listing.price), { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 12), Size = UDim2.fromOffset(150, 30) })
                local affordable = (state.coins or 0) >= listing.price
                button(entry, affordable and "🛒 ACHETER" or "PAS ASSEZ", function()
                    if not affordable then notify("Il te manque " .. compact(listing.price - (state.coins or 0)) .. " pièces.", "Warning") return end
                    send("MarketBuy", { id = listing.id })
                end, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -12), Size = UDim2.fromOffset(150, 42), TextSize = 16, ZIndex = 24 }, { body = affordable and T.green or T.cardDark })
            end
        end
        if shown == 0 then paragraph("Rien en vente pour l'instant. Mets tes objets en vente dans l'onglet Vendre, ou reviens plus tard !", T.white, 70, 1) end
    elseif currentTab == "Vendre" then
        paragraph("Choisis un objet de ton sac et un prix. Il quitte ton sac le temps de la vente ; tu peux le reprendre à tout moment.", T.muted, 66, 0)
        local groups, order = {}, {}
        for _, entry in ipairs(state.bag or {}) do
            if not entry.paid then
                if not groups[entry.itemId] then groups[entry.itemId] = {}; table.insert(order, entry.itemId) end
                table.insert(groups[entry.itemId], entry)
            end
        end
        if #order == 0 then paragraph("Ton sac est vide. Aspire des objets, puis reviens ici pour les vendre aux autres joueurs.", T.white, 70, 1) end
        for index, itemId in ipairs(order) do
            local item = Catalog.Items[itemId]
            local entries = groups[itemId]
            if item then
                local rare = rarity(item.rarityIndex)
                local entry = row(118, index, colorFrom(rare.color))
                itemPreview(entry, itemId, { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(96, 96) })
                label(entry, item.name .. "  ×" .. tostring(#entries), 19, T.white, { Position = UDim2.fromOffset(112, 8), Size = UDim2.new(1, -300, 0, 28), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 24, TextStrokeTransparency = 0 })
                label(entry, string.upper(rare.name) .. "  ·  Mado paie " .. compact(item.value) .. " $", 13, T.white, { Position = UDim2.fromOffset(112, 38), Size = UDim2.new(1, -300, 0, 22), ZIndex = 24 })
                local price = marketPrices[itemId] or math.max(1, math.floor(item.value * 1.5))
                local priceLabel = label(entry, "", 18, T.gold, { Position = UDim2.fromOffset(112, 66), Size = UDim2.fromOffset(150, 40), ZIndex = 24, TextStrokeTransparency = 0 })
                local function refresh() priceLabel.Text = "Prix : " .. compact(price) .. " $" end
                refresh()
                button(entry, "−", function() price = math.max(1, math.floor(price * 0.8)); marketPrices[itemId] = price; refresh() end, { Position = UDim2.fromOffset(262, 68), Size = UDim2.fromOffset(40, 36), TextSize = 22, ZIndex = 24 }, { body = T.cardDark })
                button(entry, "+", function() price = math.min(1000000, math.max(price + 1, math.floor(price * 1.25))); marketPrices[itemId] = price; refresh() end, { Position = UDim2.fromOffset(308, 68), Size = UDim2.fromOffset(40, 36), TextSize = 22, ZIndex = 24 }, { body = T.cardDark })
                button(entry, "🏷️ METTRE EN VENTE", function()
                    send("MarketList", { id = entries[1].id, price = price })
                end, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -12), Size = UDim2.fromOffset(190, 42), TextSize = 15, ZIndex = 24 }, { body = T.mint })
            end
        end
    else
        local shown = 0
        for index, listing in ipairs(market.listings or {}) do
            if listing.mine then
                shown = shown + 1
                local item = Catalog.Items[listing.itemId]
                local entry = row(96, index)
                itemPreview(entry, listing.itemId, { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(80, 80) })
                label(entry, (item and item.name or "?") .. "  ·  " .. compact(listing.price) .. " $", 18, T.white, { Position = UDim2.fromOffset(100, 8), Size = UDim2.new(1, -280, 0, 28), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 24 })
                label(entry, "En vente. Les autres joueurs du serveur peuvent l'acheter.", 13, T.muted, { Position = UDim2.fromOffset(100, 40), Size = UDim2.new(1, -280, 0, 40), TextWrapped = true, ZIndex = 24 })
                button(entry, "REPRENDRE", function() send("MarketCancel", { id = listing.id }) end, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(150, 42), TextSize = 15, ZIndex = 24 }, { body = T.red })
            end
        end
        if shown == 0 then paragraph("Aucune vente en cours. Va dans Vendre pour proposer un objet (" .. tostring(market.maxListings or 6) .. " maximum).", T.white, 70, 1) end
    end
end

local function renderQuests()
    panelTitle.Text = "MISSIONS DU JOUR"
    panelSubtitle.Text = "Trois missions par jour. Termine-les pour gagner des pièces et des packs !"
    setTabs({ "Missions" })
    for index, quest in ipairs(state.quests or {}) do
        local done = quest.progress >= quest.target
        local entry = quest.claimed and row(108, index, T.cardDark) or (done and heroRow(108, index) or row(108, index))
        local ink = (done and not quest.claimed) and T.ink or T.white
        label(entry, (quest.claimed and "✅ " or "🎯 ") .. quest.title, 19, ink, { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -200, 0, 28), ZIndex = 24, TextStrokeTransparency = (done and not quest.claimed) and 1 or 0 })
        label(entry, "Récompense : " .. compact(quest.coins) .. " $" .. (quest.packs > 0 and (" + " .. quest.packs .. " pack 🎁") or ""), 14, ink, { Position = UDim2.fromOffset(14, 38), Size = UDim2.new(1, -200, 0, 22), ZIndex = 24, TextStrokeTransparency = (done and not quest.claimed) and 1 or 0.2 })
        local track = make("Frame", { Position = UDim2.fromOffset(14, 70), Size = UDim2.new(1, -200, 0, 18), BackgroundColor3 = T.ink, BorderSizePixel = 0, ZIndex = 24 }, entry)
        corner(track, 999)
        local fill = make("Frame", { Size = UDim2.fromScale(math.clamp(quest.progress / math.max(1, quest.target), 0, 1), 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 25 }, track)
        corner(fill, 999)
        gradient(fill, Color3.fromRGB(150, 255, 150), T.greenDeep)
        label(track, tostring(quest.progress) .. " / " .. tostring(quest.target), 12, T.white, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 26, TextStrokeTransparency = 0 })
        button(entry, quest.claimed and "RÉCUPÉRÉ" or (done and "🎁 RÉCUPÉRER" or "EN COURS"), function()
            if done and not quest.claimed then send("ClaimQuest", { id = quest.id }) end
        end, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(160, 46), TextSize = 16, ZIndex = 24 }, { body = quest.claimed and T.cardDark or (done and T.green or T.card) })
    end
    paragraph("Les missions changent chaque jour à minuit. Une mission terminée reste à récupérer jusqu'à ce soir.", T.muted, 60, 10)
end

local function renderChat()
    panelTitle.Text = "PARLER"
    panelSubtitle.Text = "Touche une phrase : elle s'affiche au-dessus de ta tête pour tout le monde. Tu peux aussi utiliser le chat Roblox en haut à gauche."
    setTabs({ "Phrases" })
    local grid = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -4, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, ZIndex = 23 }, content)
    local columns = panel.AbsoluteSize.X < 520 and 1 or 2
    make("UIGridLayout", { CellPadding = UDim2.fromOffset(8, 8), CellSize = UDim2.new(1 / columns, -8, 0, 52), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
    for index, phrase in ipairs(Config.QUICK_CHAT or {}) do
        button(grid, phrase, function()
            send("Say", { index = index })
            closePanel()
        end, { LayoutOrder = index, TextSize = 18, ZIndex = 24 }, { body = index % 2 == 0 and T.card or T.cardDark, radius = 999 })
    end
end

local function panelSignature()
    if not state or not currentPanel then return "" end
    local value = {}
    if currentPanel == "merchant" then
        value = { state.coins, state.level, state.personalLevel, state.capacity, state.power, state.range, state.nextCost, state.nextLevel, state.chassisName, state.bagCount, state.bagVolume, state.bagValue, state.nearMerchant, state.ownedModules, state.equippedModule }
    elseif currentPanel == "album" then
        value = { albumSelection, state.album, state.albumCount }
    elseif currentPanel == "packs" then
        value = { state.packs, state.threads, state.pityRare, state.pityMythic, state.ownedCosmetics, state.equippedCosmetic, cosmeticResult }
    elseif currentPanel == "contract" then
        local race = state.race or {}
        value = { race.phase, race.active, race.rewardPending, race.rewardUncertain, race.requiresReconnect, race.message, state.bestContractScore, state.vouchers }
        if currentTab == "Records" then value.rankings = state.rankings end
    elseif currentPanel == "commerce" then
        value = { state.commerce, state.deliveries, state.capacity, state.bagVolume, state.level, productPrices, selectedOfferId }
    elseif currentPanel == "settings" then
        value = { reducedEffects, soundMuted, state.peaceful }
    elseif currentPanel == "market" then
        value = { state.market, state.coins, state.bag }
    elseif currentPanel == "quests" then
        value = { state.quests, state.questDay }
    elseif currentPanel == "chat" then
        value = { "chat" }
    elseif currentPanel == "duel" then
        local duel = state.duel or {}
        local roster = {}
        for _, entry in ipairs(state.leaderboard or {}) do table.insert(roster, { entry.userId, entry.inDuel, entry.inContract, entry.level, entry.trophies, entry.peaceful }) end
        value = { duel.active, duel.invite and duel.invite.fromUserId, duel.sentTo, (duel.cooldown or 0) > 0, roster, state.trophies, state.duelsPlayed }
        if currentTab == "Classement" then value.rankings = state.duelRankings end
    end
    return tostring(currentPanel) .. tostring(currentTab) .. tostring(panel.AbsoluteSize.X < 520) .. stableSignature(value)
end

renderPanel = function()
    if not currentPanel or not state or not Catalog then return end
    local scroll = content.CanvasPosition
    clearContent()
    if currentPanel == "merchant" then renderMerchant()
    elseif currentPanel == "album" then renderAlbum()
    elseif currentPanel == "packs" then renderPacks()
    elseif currentPanel == "contract" then renderContract()
    elseif currentPanel == "commerce" then renderCommerce()
    elseif currentPanel == "settings" then renderSettings()
    elseif currentPanel == "duel" then renderDuel()
    elseif currentPanel == "market" then renderMarket()
    elseif currentPanel == "quests" then renderQuests()
    elseif currentPanel == "chat" then renderChat() end
    renderedRevision = revision
    renderedSignature = panelSignature()
    task.defer(function()
        if content.Parent then
            content.CanvasPosition = Vector2.new(0, math.min(scroll.Y, math.max(0, content.AbsoluteCanvasSize.Y - content.AbsoluteSize.Y)))
            refreshPreviews()
        end
    end)
end
openPanel = function(name, tab)
    if not state or not Catalog then notify("Connexion en cours…", "Warning") return end
    if currentPanel == name and currentTab == tab then closePanel() return end
    currentPanel = name
    currentTab = tab
    overlay.Visible = true
    panel.Size = UDim2.fromScale(0.86, 0.8)
    TweenService:Create(panel, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromScale(0.9, 0.86) }):Play()
    content.CanvasPosition = Vector2.new()
    if name == "commerce" then resolveProductPrices(state.commerce) end
    renderPanel()
end

-- ---------------------------------------------------------------------------
-- HUD updates
-- ---------------------------------------------------------------------------
local shownCoins = nil
local function updateHud()
    if not state then return end
    local coins = state.coins or 0
    if shownCoins ~= nil and coins > shownCoins then
        coinsLabel.TextSize = 30
        TweenService:Create(coinsLabel, TweenInfo.new(0.35, Enum.EasingStyle.Back), { TextSize = 24 }):Play()
    end
    shownCoins = coins
    coinsLabel.Text = compact(coins)
    levelLabel.Text = state.race and state.race.active and "DÉFI · ASPI DE PRÊT" or ("NIV. " .. tostring(state.level or 1) .. "  ·  " .. (state.chassisName or "Aspi"))
    bagLabel.Text = "Sac " .. compact(state.bagVolume) .. " / " .. compact(state.capacity) .. "  ·  " .. compact(state.bagValue) .. " $"
    local ratio = math.clamp((state.bagVolume or 0) / math.max(1, state.capacity or 1), 0, 1)
    bagFill.Size = UDim2.fromScale(ratio, 1)
    for _, child in ipairs(bagFill:GetChildren()) do
        if child:IsA("UIGradient") then child.Color = ratio > 0.9 and ColorSequence.new(Color3.fromRGB(255, 160, 160), T.redDeep) or ColorSequence.new(Color3.fromRGB(150, 255, 150), T.greenDeep) end
    end
    autoButton.Text = state.suctionEnabled == false and "ASPI : NON" or "ASPI : OUI"
    local packsBadge = menuButtons.PACKS.badge
    packsBadge.Visible = (state.packs or 0) > 0
    packsBadge.Text = tostring(state.packs or 0)
    local shopBadge = menuButtons.BOUTIQUE.badge
    shopBadge.Visible = (state.deliveryCount or 0) > 0
    shopBadge.Text = tostring(state.deliveryCount or 0)
    local duelBadge = menuButtons.DUEL.badge
    duelBadge.Visible = state.duel and state.duel.invite ~= nil or false
    duelBadge.Text = "!"
    local introduced = (state.totalCollected or 0) >= 3 or state.firstSale or (state.level or 1) > 1
    menuButtons.ALBUM.holder.Visible = introduced or (state.totalCollected or 0) > 0
    menuButtons.PACKS.holder.Visible = introduced or (state.packs or 0) > 0
    menuButtons["DÉFI"].holder.Visible = introduced or (state.race and (state.race.active == true or state.race.requiresReconnect == true)) or false
    menuButtons.DUEL.holder.Visible = introduced or (state.duel and (state.duel.active == true or state.duel.invite ~= nil)) or false
    menuButtons.BOUTIQUE.holder.Visible = introduced or (state.deliveryCount or 0) > 0
    local mode = string.lower(tostring(state.persistenceMode or ""))
    modeBadge.TextColor3 = T.ink
    local objectiveColor = T.gold
    local full = (state.bagVolume or 0) >= (state.capacity or 1)
    if not state.firstSale and (state.bagCount or 0) < 3 then
        modeBadge.Text = "🎯 Marche sur les objets : ton aspi les avale ! (" .. tostring(math.min(3, state.bagCount or 0)) .. "/3)"
    elseif not state.firstSale then
        modeBadge.Text = "🎯 Suis la flèche : va vendre ton sac à Mado !"
        objectiveColor = T.green
    elseif full then
        modeBadge.Text = "🎒 Sac plein ! Suis la flèche jusqu'à Mado pour vendre."
        objectiveColor = T.red
    elseif (state.personalLevel or state.level or 1) == 1 then
        modeBadge.Text = "🎯 Chez Mado : améliore ton aspi (50 pièces)"
    elseif (state.nextCost or 0) > 0 and (state.coins or 0) >= (state.nextCost or 0) then
        modeBadge.Text = "⬆️ Tu peux améliorer ton aspi chez Mado !"
        objectiveColor = T.green
    else
        local claimable = false
        for _, quest in ipairs(state.quests or {}) do if not quest.claimed and quest.progress >= quest.target then claimable = true end end
        if claimable then
            modeBadge.Text = "🎯 Mission réussie ! Récupère ta récompense (MISSIONS)"
            objectiveColor = T.green
        else
            modeBadge.Text = "Aspire · Vends · Améliore · Défie tes amis"
            objectiveColor = T.card
            modeBadge.TextColor3 = T.white
        end
    end
    if mode == "session" and introduced and not full then
        modeBadge.Text = modeBadge.Text .. "  (essai Studio)"
    end
    if type(state.status) == "string" and state.status ~= "" then
        modeBadge.Text = state.status
        modeBadge.TextColor3 = T.white
        objectiveColor = T.red
    end
    for _, child in ipairs(objectiveCard:GetChildren()) do
        if child:IsA("UIGradient") then child.Color = ColorSequence.new(objectiveColor, darker(objectiveColor)) end
    end
    local questBadge = menuButtons.MISSIONS.badge
    local claimableCount = 0
    for _, quest in ipairs(state.quests or {}) do if not quest.claimed and quest.progress >= quest.target then claimableCount = claimableCount + 1 end end
    questBadge.Visible = claimableCount > 0
    questBadge.Text = tostring(claimableCount)
    menuButtons["MARCHÉ"].holder.Visible = introduced
    menuButtons.MISSIONS.holder.Visible = introduced
end

local function updateRace()
    if not state then return end
    local race = type(state.race) == "table" and state.race or {}
    local duel = type(state.duel) == "table" and state.duel or {}
    local event = type(state.event) == "table" and state.event or {}
    local eventName = (type(event.name) == "string" and event.name ~= "" and event.name) or (type(event.title) == "string" and event.title ~= "" and event.title)
    local contract = state.contract or race or event.contract
    local uncertain = contract.phase == "uncertain" or contract.rewardUncertain or contract.requiresReconnect
    local shield = math.max(0, (tonumber(state.shieldUntil) or 0) - serverNow())
    raceCard.Visible = true
    local color = T.pink
    if uncertain then
        raceTitle.Text = "RECONNEXION REQUISE"
        raceText.Text = tostring(contract.message or "Reconnecte-toi pour vérifier ta progression.")
        color = T.red
    elseif contract.rewardPending or contract.phase == "pending" then
        raceTitle.Text = "DÉFI"
        raceText.Text = tostring(contract.message or "Sauvegarde de la récompense en cours…")
        color = T.card
    elseif contract.active then
        raceTitle.Text = "⏱️ DÉFI · " .. remaining(contract) .. " s"
        raceText.Text = tostring(contract.captures or 0) .. "/" .. tostring(contract.capturesRequired or 12) .. " objets · " .. tostring(contract.activeWindows or 0) .. "/" .. tostring(contract.windowsRequired or 9) .. " périodes · " .. compact(contract.score) .. " pts"
        color = T.card
    elseif duel.active then
        raceTitle.Text = "⚔️ DUEL · " .. remaining(duel) .. " s"
        raceText.Text = "Toi " .. compact(duel.myScore) .. "  —  " .. compact(duel.theirScore) .. " " .. tostring(duel.opponentName or "")
        color = (duel.myScore or 0) >= (duel.theirScore or 0) and T.green or T.red
    elseif duel.invite then
        raceTitle.Text = "⚔️ DÉFI REÇU"
        raceText.Text = tostring(duel.invite.fromName) .. " te défie ! Ouvre DUEL pour accepter (" .. remaining(duel.invite) .. " s)."
        color = T.gold
    elseif shield > 0 then
        raceTitle.Text = "🛡️ BOUCLIER " .. math.ceil(shield) .. " s"
        raceText.Text = "Personne ne peut voler ton sac pendant ce temps."
        color = T.card
    elseif event.active and eventName then
        raceTitle.Text = "🍿 ÉVÉNEMENT"
        raceText.Text = eventName .. " · " .. remaining(event) .. " s"
        color = T.orange
    else
        raceCard.Visible = not compactMode
        raceTitle.Text = "⚔️ RIVALITÉ" .. (state.peaceful and " · 🕊️ paisible" or "")
        local rankings = type(state.rankings) == "table" and state.rankings or {}
        local leader = type(rankings.entries) == "table" and rankings.entries[1]
        raceText.Text = "🏆 " .. tostring(state.trophies or 0) .. " trophées · Ouvre DUEL pour défier un ami." .. (leader and ("\nRecord monde : " .. tostring(leader.name) .. " · " .. compact(leader.score) .. " pts") or "")
        color = T.cardDark
    end
    for _, child in ipairs(raceCard:GetChildren()) do
        if child:IsA("UIGradient") then child.Color = ColorSequence.new(color, darker(color)) end
    end
end

local function resize()
    local size = gui.AbsoluteSize
    local scale = math.clamp(math.min(size.X / 1280, size.Y / 720), 0.55, 1)
    if size.X < 700 then scale = math.clamp(size.X / 900, 0.5, 0.8) end
    uiScale.Scale = scale
    local logicalWidth, logicalHeight = size.X / scale, size.Y / scale
    compactMode = logicalWidth < 900 or logicalHeight < 560
    portraitMode = size.X < size.Y
    if portraitMode then
        actionCard.Position = UDim2.new(0.5, 0, 1, -170)
        actionCard.Size = UDim2.fromOffset(math.min(360, logicalWidth - 40), 132)
        menu.Position = UDim2.new(1, -10, 0.42, 0)
        menuSmall.Position = UDim2.new(0, 14, 1, -100)
    elseif compactMode then
        -- Small landscape phones: keep the action card above the small menu.
        actionCard.Position = UDim2.new(0.5, 40, 1, -12)
        actionCard.Size = UDim2.fromOffset(340, 132)
        menu.Position = UDim2.new(1, -12, 0.5, 0)
        menuSmall.Position = UDim2.new(0, 10, 1, -12)
    else
        actionCard.Position = UDim2.new(0.5, 0, 1, -16)
        actionCard.Size = UDim2.fromOffset(380, 132)
        menu.Position = UDim2.new(1, -12, 0.5, 0)
        menuSmall.Position = UDim2.new(0, 14, 1, -14)
    end
    toast.Position = UDim2.new(0.5, 0, 0, compactMode and 66 or 74)
    if currentPanel then renderedRevision = -1 renderedSignature = nil end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
resize()

UserInputService.InputBegan:Connect(function(input, processed)
    if processed or UserInputService:GetFocusedTextBox() then return end
    if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonX then
        if not currentPanel then blow() end
    elseif input.KeyCode == Enum.KeyCode.B or input.KeyCode == Enum.KeyCode.ButtonB then
        closePanel()
    elseif input.KeyCode == Enum.KeyCode.E then
        openPanel("merchant", "Vendre")
    elseif input.KeyCode == Enum.KeyCode.C then
        openPanel("album", "Tous")
    elseif input.KeyCode == Enum.KeyCode.V then
        openPanel("duel", "Joueurs")
    elseif input.KeyCode == Enum.KeyCode.M then
        openPanel("market", "Acheter")
    elseif input.KeyCode == Enum.KeyCode.T then
        openPanel("chat", "Phrases")
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonA then
        activeUiPress = false
        lastInteraction = os.clock()
    end
end)
UserInputService.WindowFocusReleased:Connect(function() activeUiPress = false end)

-- ---------------------------------------------------------------------------
-- Camera: Roblox classic third-person, close to the character.
-- ---------------------------------------------------------------------------
local function setupCamera(character)
    local camera = Workspace.CurrentCamera
    if not camera then return end
    camera.CameraType = Enum.CameraType.Custom
    camera.FieldOfView = 70
    player.CameraMode = Enum.CameraMode.Classic
    player.CameraMinZoomDistance = tonumber(Config.CAMERA_MIN_ZOOM) or 6
    player.CameraMaxZoomDistance = tonumber(Config.CAMERA_MAX_ZOOM) or 22
    task.spawn(function()
        local hrp = character:WaitForChild("HumanoidRootPart", 10)
        local humanoid = character:WaitForChild("Humanoid", 10)
        if not hrp or not humanoid then return end
        humanoid.CameraOffset = Vector3.new(0, 1.2, 0)
        task.wait(0.15)
        if camera.CameraSubject ~= humanoid then camera.CameraSubject = humanoid end
        local distance = tonumber(Config.CAMERA_START_ZOOM) or 13
        -- The default camera keeps whatever distance the CFrame currently has; a
        -- temporary zoom cap guarantees the close view on every spawn.
        local back = hrp.CFrame.LookVector * -1
        camera.CFrame = CFrame.lookAt(hrp.Position + back * distance * 0.8 + Vector3.new(0, distance * 0.6, 0), hrp.Position + Vector3.new(0, 1.5, 0))
        player.CameraMaxZoomDistance = distance
        task.wait(0.4)
        player.CameraMaxZoomDistance = tonumber(Config.CAMERA_MAX_ZOOM) or 22
    end)
end
player.CharacterAdded:Connect(setupCamera)
if player.Character then setupCamera(player.Character) end

-- ---------------------------------------------------------------------------
-- Loot presentation: bob, spin, rarity particles, capture wobble.
-- ---------------------------------------------------------------------------
local lootRecords = {}
local cachedLootFolder = nil
local watchLootFolder = nil
local function getLootFolder()
    if cachedLootFolder and cachedLootFolder.Parent then return cachedLootFolder end
    local world = Workspace:FindFirstChild("AspiWorld")
    if world then cachedLootFolder = world:FindFirstChild("Loot") end
    return cachedLootFolder
end
local function rarityColorOf(model)
    local tier = tonumber(model:GetAttribute("RarityIndex")) or 1
    return colorFrom(rarity(tier).color), tier
end
local function registerLoot(model)
    if not model:IsA("Model") or lootRecords[model] then return end
    task.delay(0.1, function()
        if not model.Parent or lootRecords[model] then return end
        local origin = model.PrimaryPart or model:FindFirstChild("LootOrigin")
        if not origin then return end
        local color, tier = rarityColorOf(model)
        local record = { model = model, origin = origin, base = model:GetPivot(), tier = tier, color = color, phase = math.random() * math.pi * 2, near = false, particles = nil }
        lootRecords[model] = record
    end)
end
local function unregisterLoot(model)
    lootRecords[model] = nil
end
local function attachLootParticles(record)
    if record.particles or reducedEffects or record.tier < 3 then return end
    local emitter = make("ParticleEmitter", {
        Name = "AspiAura", Color = ColorSequence.new(record.color, Color3.new(1, 1, 1)), LightEmission = 1,
        Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(0.5, 0.42 + record.tier * 0.06), NumberSequenceKeypoint.new(1, 0) }),
        Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) }),
        Lifetime = NumberRange.new(0.9, 1.5), Rate = 4 + record.tier * 4, Speed = NumberRange.new(1, 2.2),
        SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, 2.5, 0), Rotation = NumberRange.new(0, 360),
        RotSpeed = NumberRange.new(-90, 90), Drag = 1, LockedToPart = false,
    }, record.origin)
    record.particles = emitter
end
local function watchLoot()
    local folder = getLootFolder()
    if not folder or folder == watchLootFolder then return end
    watchLootFolder = folder
    for _, child in ipairs(folder:GetChildren()) do registerLoot(child) end
    folder.ChildAdded:Connect(registerLoot)
    folder.ChildRemoved:Connect(unregisterLoot)
end
local lootScanClock = 0
local lootClock = 0
RunService.RenderStepped:Connect(function(dt)
    if stopped then return end
    lootClock = lootClock + dt
    lootScanClock = lootScanClock + dt
    local camera = Workspace.CurrentCamera
    if not camera then return end
    local scan = lootScanClock >= 0.5
    if scan then lootScanClock = 0 watchLoot() end
    local cameraPosition = camera.CFrame.Position
    local limit = reducedEffects and 40 or 75
    for model, record in pairs(lootRecords) do
        if not model.Parent then
            lootRecords[model] = nil
        else
            if scan then
                record.near = (record.base.Position - cameraPosition).Magnitude <= limit
                if record.near then attachLootParticles(record) elseif record.particles then record.particles:Destroy() record.particles = nil end
            end
            if record.near then
                local captureEntry = captureMap[model:GetAttribute("InstanceId") or ""]
                local capturing = captureEntry ~= nil
                local speed = capturing and 6 or (0.6 + record.tier * 0.25)
                local bob = math.sin(lootClock * 2.2 + record.phase) * (0.12 + record.tier * 0.04)
                local pull = Vector3.new()
                if capturing then
                    local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
                    local p = captureEntry.progress
                    if hrp then pull = (hrp.Position - record.base.Position) * (0.35 * p) + Vector3.new(0, 1.2 * p, 0) end
                end
                local shake = capturing and Vector3.new(math.sin(lootClock * 40) * 0.08, 0, math.cos(lootClock * 37) * 0.08) or Vector3.new()
                model:PivotTo(record.base * CFrame.Angles(0, lootClock * speed + record.phase, 0) + Vector3.new(0, bob, 0) + pull + shake)
            end
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Avatar auras: every character wearing an AspiVacuum assembly gets the aura
-- of its chassis tier (AuraTier attribute set by the server), animated here.
-- ---------------------------------------------------------------------------
do -- scoped: keeps the main chunk under Luau's 200-local limit
local auraWatch = setmetatable({}, { __mode = "k" })
local function refreshAura(character)
    if not character or not character.Parent then return end
    local assembly = character:FindFirstChild("AspiVacuum")
    if assembly then
        Auras.apply(character, tonumber(assembly:GetAttribute("AuraTier")) or 1, assembly:GetAttribute("AuraColor"))
    else
        Auras.remove(character)
    end
end
local function watchCharacter(character)
    if auraWatch[character] then return end
    auraWatch[character] = true
    character.ChildAdded:Connect(function(child)
        if child.Name == "AspiVacuum" then task.defer(refreshAura, character) end
    end)
    character.ChildRemoved:Connect(function(child)
        if child.Name == "AspiVacuum" then task.defer(refreshAura, character) end
    end)
    task.defer(refreshAura, character)
end
local function watchPlayer(other)
    other.CharacterAdded:Connect(watchCharacter)
    other.CharacterRemoving:Connect(function(character) Auras.remove(character) end)
    if other.Character then watchCharacter(other.Character) end
end
for _, other in ipairs(Players:GetPlayers()) do watchPlayer(other) end
Players.PlayerAdded:Connect(watchPlayer)
Players.PlayerRemoving:Connect(function(other) if other.Character then Auras.remove(other.Character) end end)
RunService.RenderStepped:Connect(function(dt)
    if stopped then return end
    local camera = Workspace.CurrentCamera
    Auras.step(dt, camera and camera.CFrame.Position or nil)
end)
end

-- Suction tornado on the local nozzle while capturing.
local suctionEmitter = nil
local function nozzlePart()
    local character = player.Character
    local assembly = character and character:FindFirstChild("AspiVacuum")
    local nozzle = assembly and assembly:FindFirstChild("Nozzle")
    local part = nozzle and (nozzle.PrimaryPart or nozzle:FindFirstChildWhichIsA("BasePart"))
    if part then return part end
    return character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm") or character:FindFirstChild("HumanoidRootPart"))
end
local function updateSuctionFx(active)
    local part = nozzlePart()
    if not part then return end
    if suctionEmitter and suctionEmitter.Parent ~= part then suctionEmitter:Destroy() suctionEmitter = nil end
    if active and not reducedEffects then
        if not suctionEmitter then
            suctionEmitter = make("ParticleEmitter", {
                Name = "AspiSuction", Color = ColorSequence.new(T.mint, Color3.new(1, 1, 1)), LightEmission = 0.8,
                Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0.05) }),
                Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(0.3, 0.3), NumberSequenceKeypoint.new(1, 1) }),
                Lifetime = NumberRange.new(0.2, 0.35), Rate = 45, Speed = NumberRange.new(2.5, 4.5), SpreadAngle = Vector2.new(30, 30),
                EmissionDirection = Enum.NormalId.Front, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(200, 400),
            }, part)
        end
        suctionEmitter.Enabled = true
    elseif suctionEmitter then
        suctionEmitter.Enabled = false
    end
end

-- ---------------------------------------------------------------------------
-- Target highlight & action card text
-- ---------------------------------------------------------------------------
local targetHighlight = make("Highlight", {
    Name = "AspiLocalTarget", FillTransparency = 0.8, OutlineTransparency = 0,
    FillColor = T.mint, OutlineColor = Color3.new(1, 1, 1), DepthMode = Enum.HighlightDepthMode.Occluded,
    Enabled = false,
}, Workspace)
local function updateTarget()
    if not state or not Catalog then return end
    local character = player.Character
    local hrp = character and character:FindFirstChild("HumanoidRootPart")
    local lootFolder = getLootFolder()
    local nearest, captured = nil, nil
    local nearestDistance, nearestPriority = math.huge, math.huge
    if hrp and lootFolder then
        local inContract = state.race and state.race.active
        local effectiveLevel = inContract and 6 or (state.level or 1)
        local equipped = Catalog.Modules[state.equippedModule]
        local coneMultiplier = (not inContract and equipped and equipped.effect and equipped.effect.coneMultiplier) or 1
        local coneDot = math.cos(math.rad(suctionConeDegrees * coneMultiplier / 2))
        local direction = hrp.CFrame.LookVector
        local forward = Vector3.new(direction.X, 0, direction.Z)
        local range = (state.range or 3) + 0.35
        local ignore = { lootFolder }
        for _, other in ipairs(Players:GetPlayers()) do
            if other.Character then table.insert(ignore, other.Character) end
        end
        local rayParams = RaycastParams.new()
        rayParams.FilterType = Enum.RaycastFilterType.Exclude
        rayParams.FilterDescendantsInstances = ignore
        local sightStart = hrp.Position - Vector3.new(0, 0.5, 0)
        for model, record in pairs(lootRecords) do
            if model.Parent then
                if captureProgress > 0 and captureInstanceId and model:GetAttribute("InstanceId") == captureInstanceId then
                    captured = model
                end
                local owner = model:GetAttribute("OwnerUserId") or 0
                local claim = model:GetAttribute("ClaimedBy") or 0
                local contractOwner = model:GetAttribute("ContractUserId") or 0
                local contractMatches = (inContract and contractOwner == player.UserId) or (not inContract and contractOwner == 0)
                local id = model:GetAttribute("ItemId")
                local item = Catalog.Items[id]
                if item and contractMatches and (owner == 0 or owner == player.UserId) and (claim == 0 or claim == player.UserId) then
                    local position = record.base.Position
                    local offset = position - hrp.Position
                    local delta = Vector3.new(offset.X, 0, offset.Z)
                    local distance = delta.Magnitude
                    local inCone = distance <= 0.65 or forward.Magnitude < 0.1 or forward.Unit:Dot(delta.Unit) >= coneDot
                    if inCone and distance <= range + 4 then
                        local vaultOk = model:GetAttribute("Vault") == true and state.vaultAllowed == true
                        local usable = (vaultOk or effectiveLevel >= item.minLevel) and (state.bagVolume or 0) + item.volume <= (state.capacity or 0)
                        local priority = (distance <= range and 0 or 2) + (usable and 0 or 1)
                        if priority < nearestPriority or (priority == nearestPriority and distance < nearestDistance) then
                            local sightTarget = position + Vector3.new(0, 0.5, 0)
                            if Workspace:Raycast(sightStart, sightTarget - sightStart, rayParams) == nil then
                                nearest = model
                                nearestDistance = distance
                                nearestPriority = priority
                            end
                        end
                    end
                end
            end
        end
    end
    if captureProgress > 0 then nearest = captured end
    targetItem = nearest
    targetHighlight.Adornee = nearest
    targetHighlight.Enabled = nearest ~= nil and not currentPanel
    local itemId = (captureProgress > 0 and captureItemId) or (nearest and nearest:GetAttribute("ItemId"))
    local item = itemId and Catalog.Items[itemId]
    targetOffer = nil
    obtainButton.Visible = false
    targetHighlight.FillTransparency = reducedEffects and 1 or 0.8
    if state.suctionEnabled == false then
        targetLabel.Text = "Aspirateur en pause"
        targetLabel.TextColor3 = T.muted
        targetHint.Text = "Appuie sur ASPI pour reprendre."
    elseif item then
        local effectiveLevel = state.race and state.race.active and 6 or (state.level or 1)
        local vaultOk = nearest ~= nil and nearest:GetAttribute("Vault") == true and state.vaultAllowed == true
        local accessible = vaultOk or captureProgress > 0 or effectiveLevel >= item.minLevel
        local rare = rarity(item.rarityIndex)
        targetLabel.Text = item.name .. "  ·  " .. rare.name
        targetLabel.TextColor3 = accessible and colorFrom(rare.color) or T.gold
        targetHighlight.FillColor = accessible and colorFrom(rare.color) or T.gold
        targetHighlight.OutlineColor = accessible and Color3.new(1, 1, 1) or T.gold
        if not accessible then
            targetHint.Text = "🔒 Niveau " .. item.minLevel .. " requis · Améliore ton aspi chez Mado"
            if not (state.race and state.race.active) then
                local commerce = state.commerce
                if type(commerce) == "table" and commerce.enabled then resolveProductPrices(commerce) end
                targetOffer = matchingOffer(item.id)
                obtainButton.Visible = targetOffer ~= nil and not currentPanel
                if targetOffer then obtainButton.Text = "OBTENIR · " .. offerPrice(targetOffer) .. " R$" end
            end
        elseif (state.bagVolume or 0) + item.volume > (state.capacity or 0) then
            targetHint.Text = state.race and state.race.active and "Cuve pleine · Passe sur le DÉPÔT" or "Sac plein · Va vendre chez Mado"
        else
            targetHint.Text = "💰 " .. compact(item.value) .. " pièces · 📦 " .. item.volume .. " · " .. (captureProgress > 0 and (captureCount > 1 and ("Aspiration ×" .. captureCount .. " !") or "Aspiration…") or "Approche-toi pour aspirer")
        end
    else
        targetLabel.TextColor3 = T.white
        if (state.bagVolume or 0) >= (state.capacity or 1) then
            targetLabel.Text = "Ton sac est plein !"
            targetHint.Text = state.race and state.race.active and "Passe sur le DÉPÔT pour vider ta cuve." or "Sors par le sud et vends chez Mado."
        elseif state.nearMerchant and (state.bagCount or 0) > 0 then
            targetLabel.Text = "Mado t'attend !"
            targetHint.Text = "Appuie sur ATELIER (ou E) pour vendre ton butin."
        else
            targetLabel.Text = "Avance vers le bazar !"
            targetHint.Text = "Ton aspirateur ramasse tout ce qui est devant toi."
        end
    end
    captureFill.Size = UDim2.fromScale(math.clamp(captureProgress, 0, 1), 1)
    updateSuctionFx(captureProgress > 0)
end

-- ---------------------------------------------------------------------------
-- Effects: capture animation, blow, steal
-- ---------------------------------------------------------------------------
local activeEffects = 0
local function floatingText(position, text, color, size)
    local anchor = make("Part", { Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, Transparency = 1, Size = Vector3.new(0.2, 0.2, 0.2), Position = position }, Workspace)
    local bb = make("BillboardGui", { Size = UDim2.fromOffset(220, 60), AlwaysOnTop = true, StudsOffset = Vector3.new(0, 1, 0), MaxDistance = 90 }, anchor)
    local text = label(bb, text, size or 30, color or T.gold, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, Font = FONT_TITLE, TextStrokeTransparency = 0 })
    text.TextScaled = false
    TweenService:Create(bb, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 4.2, 0) }):Play()
    task.delay(0.5, function() TweenService:Create(text, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play() end)
    task.delay(1, function() anchor:Destroy() end)
end
local function burst(position, color, count, size)
    if reducedEffects then return end
    for _ = 1, count do
        if activeEffects >= 40 then break end
        activeEffects = activeEffects + 1
        local piece = make("Part", {
            Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false,
            Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, Color = color,
            Size = Vector3.new(size or 0.3, size or 0.3, size or 0.3), Position = position,
        }, Workspace)
        local direction = Vector3.new(math.random() - 0.5, math.random() * 0.8 + 0.2, math.random() - 0.5).Unit * (1.5 + math.random() * 2)
        TweenService:Create(piece, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = position + direction, Size = Vector3.new(0.05, 0.05, 0.05), Transparency = 1 }):Play()
        task.delay(0.5, function() piece:Destroy() activeEffects = math.max(0, activeEffects - 1) end)
    end
end
local function captureAnimation(data)
    local who = Players:GetPlayerByUserId(tonumber(data.playerId) or 0)
    local character = who and who.Character
    local hrp = character and character:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local camera = Workspace.CurrentCamera
    if camera and (camera.CFrame.Position - data.position).Magnitude > 150 then return end
    local mine = who == player
    local item = Catalog and Catalog.Items[data.itemId]
    local rare = item and rarity(item.rarityIndex) or RARITY_FALLBACK
    local color = colorFrom(rare.color)
    local library = ReplicatedStorage:FindFirstChild("AspiPreviews")
    local source = library and item and library:FindFirstChild(item.id)
    local ghost
    if source and not reducedEffects and activeEffects < 30 then
        ghost = source:Clone()
        for _, part in ipairs(ghost:GetDescendants()) do
            if part:IsA("BasePart") then part.Anchored = true part.CanCollide = false part.CanQuery = false part.CanTouch = false part.CastShadow = false end
        end
        ghost.Parent = Workspace
        local scale = math.clamp((tonumber(item.size) or 1) * (tonumber(Config.LOOT_SCALE) or 1.7) / 2, 0.3, 3)
        ghost:ScaleTo(scale)
        ghost:PivotTo(CFrame.new(data.position + Vector3.new(0, 0.6, 0)))
    else
        ghost = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, Color = color, Size = Vector3.new(0.7, 0.7, 0.7), Position = data.position + Vector3.new(0, 0.6, 0) }, Workspace)
    end
    activeEffects = activeEffects + 1
    if not reducedEffects then
        local trailPart = ghost:IsA("Model") and (ghost.PrimaryPart or ghost:FindFirstChildWhichIsA("BasePart")) or ghost
        if trailPart then
            local a0 = make("Attachment", { Position = Vector3.new(-0.25, 0, 0) }, trailPart)
            local a1 = make("Attachment", { Position = Vector3.new(0.25, 0, 0) }, trailPart)
            make("Trail", { Attachment0 = a0, Attachment1 = a1, Color = ColorSequence.new(color, Color3.new(1, 1, 1)), Lifetime = 0.35, LightEmission = 1, WidthScale = NumberSequence.new(1, 0), Transparency = NumberSequence.new(0.2, 1) }, trailPart)
        end
    end
    local assembly = character:FindFirstChild("AspiVacuum")
    local nozzle = assembly and assembly:FindFirstChild("Nozzle")
    local mouth = nozzle and (nozzle.PrimaryPart or nozzle:FindFirstChildWhichIsA("BasePart")) or hrp
    local start = ghost:IsA("Model") and ghost:GetPivot() or ghost.CFrame
    local startScale = ghost:IsA("Model") and ghost:GetScale() or 1
    local duration = 0.38
    local t0 = os.clock()
    local connection
    connection = RunService.RenderStepped:Connect(function()
        local alpha = math.clamp((os.clock() - t0) / duration, 0, 1)
        local eased = alpha * alpha
        local goal = mouth.Position + mouth.CFrame.LookVector * -0.3
        local arc = Vector3.new(0, math.sin(alpha * math.pi) * 2.2, 0)
        local position = start.Position:Lerp(goal, eased) + arc
        local spin = CFrame.Angles(alpha * 6, alpha * 9, 0)
        if ghost:IsA("Model") then
            ghost:ScaleTo(math.max(0.05, startScale * (1 - eased * 0.92)))
            ghost:PivotTo(CFrame.new(position) * spin)
        else
            ghost.CFrame = CFrame.new(position) * spin
            ghost.Size = Vector3.new(0.7, 0.7, 0.7) * (1 - eased * 0.9)
        end
        if alpha >= 1 then
            connection:Disconnect()
            ghost:Destroy()
            activeEffects = math.max(0, activeEffects - 1)
            burst(goal, color, mine and 8 or 3, 0.28)
            if mine then
                fovPunch()
                floatingText(hrp.Position + Vector3.new(0, 2.5, 0), "+" .. compact(data.value or (item and item.value) or 0) .. " $", T.gold, 34)
            end
        end
    end)
end
local function playEffect(data)
    if type(data) ~= "table" then return end
    local kind = tostring(data.kind or "")
    if kind == "Blow" and data.playerId == player.UserId then playUiSound("Blow") end
    if typeof(data.position) ~= "Vector3" then return end
    local position = data.position
    if kind == "Capture" or kind == "Collect" or kind == "Collected" or kind == "Suction" then
        captureAnimation(data)
    elseif kind == "Blow" then
        if reducedEffects then return end
        activeEffects = activeEffects + 1
        local ring = make("Part", {
            Name = "AspiBlowPulse", Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false,
            Shape = Enum.PartType.Ball, Material = Enum.Material.ForceField, Color = Color3.fromRGB(190, 230, 255),
            Size = Vector3.new(2, 2, 2), Position = position, Transparency = 0.4, CastShadow = false,
        }, Workspace)
        local direction = typeof(data.direction) == "Vector3" and data.direction or Vector3.new(0, 0, -1)
        TweenService:Create(ring, TweenInfo.new(0.45), { Size = Vector3.new(14, 5, 14), Position = position + direction * 4, Transparency = 1 }):Play()
        task.delay(0.5, function() ring:Destroy() activeEffects = math.max(0, activeEffects - 1) end)
    elseif kind == "Steal" then
        burst(position + Vector3.new(0, 2, 0), T.orange, 14, 0.35)
        burst(position + Vector3.new(0, 2, 0), T.gold, 8, 0.25)
        if data.victimId == player.UserId then
            floatingText(position + Vector3.new(0, 3, 0), "VOLÉ !", T.red, 40)
            announce("AÏE !", tostring(data.count or 3) .. " objets sont tombés de ton sac. Ramasse-les vite !", T.red, 2.2)
            local flash = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.red, BackgroundTransparency = 0.6, ZIndex = 50 }, root)
            TweenService:Create(flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
            task.delay(0.65, function() flash:Destroy() end)
        elseif data.playerId == player.UserId then
            floatingText(position + Vector3.new(0, 3, 0), "+" .. tostring(data.count or 3) .. " PAR TERRE !", T.orange, 34)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Feedback from the server
-- ---------------------------------------------------------------------------
local function showDuelInvite(data)
    if duelResultCard and duelResultCard.Parent then duelResultCard:Destroy() end
    local cardNode = card(root, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 90), Size = UDim2.fromOffset(380, 118), ZIndex = 35 }, T.pink, darker(T.pink))
    duelResultCard = cardNode
    label(cardNode, "⚔️ " .. tostring(data.fromName) .. " te défie en duel !", 19, T.white, { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 28), ZIndex = 36, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Center })
    local timer = label(cardNode, "", 13, T.white, { Position = UDim2.fromOffset(14, 36), Size = UDim2.new(1, -28, 0, 20), ZIndex = 36, TextXAlignment = Enum.TextXAlignment.Center })
    button(cardNode, "✅ ACCEPTER", function() send("DuelAccept", { userId = data.fromUserId }) cardNode:Destroy() end, { Position = UDim2.fromOffset(14, 62), Size = UDim2.new(0.5, -20, 0, 42), ZIndex = 36 }, { body = T.green })
    button(cardNode, "REFUSER", function() send("DuelDecline") cardNode:Destroy() end, { Position = UDim2.new(0.5, 6, 0, 62), Size = UDim2.new(0.5, -20, 0, 42), ZIndex = 36 }, { body = T.red })
    task.spawn(function()
        local started = os.clock()
        while cardNode.Parent do
            local left = math.max(0, math.ceil((tonumber(data.expiresAt) or 0) - serverNow()))
            timer.Text = "Réponds dans " .. left .. " s"
            if left <= 0 or (os.clock() - started > 1.5 and state and state.duel and not state.duel.invite) then break end
            task.wait(0.5)
        end
        if cardNode.Parent then cardNode:Destroy() end
    end)
end
local function showDuelResult(data)
    if data.draw then
        announce("ÉGALITÉ !", tostring(data.myScore or 0) .. " - " .. tostring(data.theirScore or 0) .. " contre " .. tostring(data.opponentName or "?"), T.gold, 3)
    elseif data.won then
        playUiSound("Upgrade")
        playCheer()
        announce("🏆 VICTOIRE !", tostring(data.myScore or 0) .. " - " .. tostring(data.theirScore or 0) .. " contre " .. tostring(data.opponentName or "?") .. "  ·  +1 trophée, +" .. tostring(data.coins or 0) .. " pièces", T.gold, 3.5)
        local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if hrp then burst(hrp.Position + Vector3.new(0, 3, 0), T.gold, 24, 0.4) end
    else
        announce("DÉFAITE…", tostring(data.myScore or 0) .. " - " .. tostring(data.theirScore or 0) .. " contre " .. tostring(data.opponentName or "?") .. "  ·  Revanche ?", T.red, 3)
    end
end

-- ---------------------------------------------------------------------------
-- Pack reveal: the 3D object pops up, spins, and a sound plays.
-- ---------------------------------------------------------------------------
playCheer = function()
    if reducedEffects then return end
    pcall(function()
        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then return end
        local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
        local animation = Instance.new("Animation")
        animation.AnimationId = "rbxassetid://507770677" -- Roblox default R15 "cheer" emote
        local track = animator:LoadAnimation(animation)
        track.Priority = Enum.AnimationPriority.Action
        track:Play(0.1)
        task.delay(2.2, function() track:Stop(0.3) animation:Destroy() end)
    end)
end
local function showReveal(data)
    local item = Catalog and Catalog.Items[data.itemId or data.id]
    if not item then return end
    local rare = rarity(item.rarityIndex)
    local color = colorFrom(rare.color)
    playUiSound(soundObjects.Obtain and "Obtain" or "Pack")
    playCheer()
    local dim = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.dim, BackgroundTransparency = 0.3, ZIndex = 55 }, root)
    local cardNode = card(dim, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(480, 420), ZIndex = 56 }, color, darker(color, 0.35))
    stroke(cardNode, T.ink, 4)
    local rays = {}
    for i = 1, 8 do
        local ray = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.42, 0), Size = UDim2.fromOffset(700, 26), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.82, BorderSizePixel = 0, Rotation = i * 22.5, ZIndex = 56 }, cardNode)
        table.insert(rays, ray)
    end
    label(cardNode, data.duplicate and "DÉJÀ DANS L'ALBUM" or "NOUVEL OBJET !", 30, T.white, { Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, 0, 0, 40), TextXAlignment = Enum.TextXAlignment.Center, Font = FONT_TITLE, ZIndex = 58, TextStrokeTransparency = 0 })
    local viewport = make("ViewportFrame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 52), Size = UDim2.fromOffset(240, 200), BackgroundTransparency = 1, Ambient = Color3.fromRGB(200, 210, 230), LightColor = Color3.fromRGB(255, 245, 225), LightDirection = Vector3.new(-1, -2, -1), ZIndex = 58 }, cardNode)
    local library = ReplicatedStorage:FindFirstChild("AspiPreviews")
    local source = library and library:FindFirstChild(item.id)
    local spin = { angle = 0, camera = nil, center = nil, distance = 4 }
    if source then
        local clone = source:Clone()
        local worldModel = make("WorldModel", {}, viewport)
        clone.Parent = worldModel
        local bounds, size = clone:GetBoundingBox()
        spin.center = bounds.Position
        spin.distance = math.max(size.X, size.Y, size.Z, 0.5) * 2.1
        spin.camera = make("Camera", { FieldOfView = 30 }, viewport)
        viewport.CurrentCamera = spin.camera
    end
    label(cardNode, item.name, 30, T.white, { Position = UDim2.fromOffset(20, 262), Size = UDim2.new(1, -40, 0, 40), TextXAlignment = Enum.TextXAlignment.Center, Font = FONT_TITLE, ZIndex = 58, TextStrokeTransparency = 0 })
    label(cardNode, string.upper(rare.name) .. "  ·  valeur " .. compact(item.value) .. " $" .. (data.duplicate and ("  ·  +" .. tostring(data.threads or 0) .. " fils") or ""), 16, T.white, { Position = UDim2.fromOffset(20, 302), Size = UDim2.new(1, -40, 0, 24), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 58 })
    label(cardNode, "Livré dans BOUTIQUE ▸ Livraisons : récupère-le dans ton sac quand tu veux.", 13, T.white, { Position = UDim2.fromOffset(20, 328), Size = UDim2.new(1, -40, 0, 30), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, ZIndex = 58 })
    button(cardNode, "SUPER ! ✨", function() dim:Destroy() end, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.fromOffset(220, 48), TextSize = 20, ZIndex = 58 }, { body = T.green })
    cardNode.Size = UDim2.fromOffset(60, 60)
    TweenService:Create(cardNode, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(480, 420) }):Play()
    task.spawn(function()
        while dim.Parent do
            spin.angle = spin.angle + 0.03
            for i, ray in ipairs(rays) do ray.Rotation = i * 22.5 + spin.angle * 30 end
            if spin.camera and spin.center then
                local offset = Vector3.new(math.cos(spin.angle), 0.7, math.sin(spin.angle)).Unit * spin.distance
                spin.camera.CFrame = CFrame.lookAt(spin.center + offset, spin.center)
            end
            task.wait()
        end
    end)
    task.delay(12, function() if dim.Parent then dim:Destroy() end end)
end

-- Coins fly from the centre of the screen into the coin counter after a sale.
local function coinShower(count)
    if reducedEffects then return end
    local targetX, targetY = 14 + 24, 12 + 40 + 22
    for i = 1, math.min(count, 14) do
        task.delay(i * 0.05, function()
            local icon = coinIcon(root, 30, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, (math.random() - 0.5) * 220, 0.55, (math.random() - 0.5) * 120), ZIndex = 45 })
            TweenService:Create(icon, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromOffset(targetX, targetY), Size = UDim2.fromOffset(14, 14) }):Play()
            task.delay(0.58, function()
                icon:Destroy()
                coinsLabel.TextSize = 30
                TweenService:Create(coinsLabel, TweenInfo.new(0.25), { TextSize = 24 }):Play()
            end)
        end)
    end
end
fovPunch = function()
    if reducedEffects then return end
    local camera = Workspace.CurrentCamera
    if not camera then return end
    camera.FieldOfView = 74
    TweenService:Create(camera, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = 70 }):Play()
end

local function handleFeedback(data)
    if type(data) ~= "table" then return end
    local kind = data.kind
    if kind == "Capture" then
        local progress = math.clamp(tonumber(data.progress) or 0, 0, 1)
        if type(data.instanceId) == "string" then
            if progress > 0 then captureMap[data.instanceId] = {progress = progress, itemId = data.itemId}
            else captureMap[data.instanceId] = nil end
        elseif progress <= 0 then
            captureMap = {}
        end
        refreshCaptureSummary()
        return
    elseif kind == "Collected" then
        playUiSound("Capture")
        local item = Catalog and Catalog.Items[data.itemId]
        if item and item.rarityIndex >= 3 then
            local rare = rarity(item.rarityIndex)
            announce(string.upper(rare.name) .. " !", item.name, colorFrom(rare.color), item.rarityIndex >= 5 and 3.2 or 1.8)
        end
        return
    elseif kind == "OpenMerchant" then
        if currentPanel ~= "merchant" then
            openPanel("merchant", "Vendre")
        else
            currentTab = "Vendre"
            renderPanel()
        end
    elseif kind == "Pack" or kind == "PackOpened" then
        cosmeticResult = data
        showReveal(data)
        renderedRevision = -1
        renderedSignature = nil
        return
    elseif kind == "PurchaseGranted" then
        playUiSound("Upgrade")
        renderedSignature = nil
    elseif kind == "DeliveryClaimed" then
        playUiSound("Capture")
        renderedSignature = nil
    elseif kind == "BlowCooldown" and tonumber(data.remaining) then
        blowReadyAt = os.clock() + data.remaining
    elseif kind == "DuelInvite" then
        playUiSound("Pack")
        showDuelInvite(data)
        return
    elseif kind == "DuelStart" then
        if duelResultCard and duelResultCard.Parent then duelResultCard:Destroy() end
        closePanel()
        announce("⚔️ DUEL !", "contre " .. tostring(data.opponentName or "?") .. " · le plus de valeur aspirée gagne", T.pink, 2.6)
        return
    elseif kind == "DuelEnd" then
        showDuelResult(data)
        return
    elseif kind == "Robbed" then
        playUiSound("Blow")
    elseif kind == "QuestClaimed" then
        playUiSound("Upgrade")
        announce("MISSION RÉUSSIE !", "+" .. compact(data.coins or 0) .. " pièces" .. ((tonumber(data.packs) or 0) > 0 and (" et +" .. data.packs .. " pack") or ""), T.green, 2.4)
        renderedSignature = nil
    elseif kind == "MarketBought" then
        playUiSound("Sell")
        local item = Catalog and Catalog.Items[data.itemId]
        announce("ACHETÉ !", (item and item.name or "Objet") .. " · " .. compact(data.price or 0) .. " pièces", T.mint, 2)
        renderedSignature = nil
    end
    if type(data.message) == "string" then notify(data.message, kind) end
end


-- ---------------------------------------------------------------------------
-- Onboarding (kids first): four big cards the first time a player arrives.
-- ---------------------------------------------------------------------------
local onboardingShown = player:GetAttribute("AspiOnboarded") == true
local function showOnboarding()
    if onboardingShown then return end
    onboardingShown = true
    player:SetAttribute("AspiOnboarded", true)
    local pages = {
        { "🌀", "ASPIRE !", "Marche sur les objets : ton aspirateur les avale tout seul. Plus il est fort, plus il aspire vite !" },
        { "💰", "VENDS !", "Quand ton sac est plein, suis la flèche jusqu'à Mado (en bas de la maison) et vends tout." },
        { "⬆️", "AMÉLIORE !", "Avec tes pièces, améliore ton aspi ET ton sac. Chaque niveau ouvre une nouvelle pièce de la maison." },
        { "⚔️", "JOUE AVEC TES AMIS !", "Duels, marché, missions du jour… et attention : un rival peut souffler sur toi pour faire tomber ton sac !" },
    }
    local dim = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.dim, BackgroundTransparency = 0.35, ZIndex = 60 }, root)
    local cardNode = card(dim, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(520, 340), ZIndex = 61 }, T.panel, T.panelBottom)
    stroke(cardNode, T.ink, 4)
    local glyph = label(cardNode, "", 84, T.white, { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 100), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 62, TextStrokeTransparency = 1 })
    local title = label(cardNode, "", 36, T.gold, { Position = UDim2.fromOffset(20, 120), Size = UDim2.new(1, -40, 0, 46), TextXAlignment = Enum.TextXAlignment.Center, Font = FONT_TITLE, ZIndex = 62, TextStrokeTransparency = 0 })
    local body = label(cardNode, "", 19, T.white, { Position = UDim2.fromOffset(28, 170), Size = UDim2.new(1, -56, 0, 90), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, ZIndex = 62, TextYAlignment = Enum.TextYAlignment.Top })
    local dots = label(cardNode, "", 18, T.white, { Position = UDim2.fromOffset(20, 262), Size = UDim2.fromOffset(120, 24), ZIndex = 62 })
    local index = 1
    local nextButton
    local function show()
        local page = pages[index]
        glyph.Text, title.Text, body.Text = page[1], page[2], page[3]
        local marks = {}
        for i = 1, #pages do marks[i] = i == index and "●" or "○" end
        dots.Text = table.concat(marks, " ")
        nextButton.Text = index == #pages and "C'EST PARTI ! 🚀" or "SUIVANT ▶"
        glyph.TextSize = 40
        TweenService:Create(glyph, TweenInfo.new(0.3, Enum.EasingStyle.Back), { TextSize = 84 }):Play()
    end
    nextButton = button(cardNode, "SUIVANT ▶", function()
        if index >= #pages then dim:Destroy() return end
        index = index + 1
        show()
    end, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -18, 1, -16), Size = UDim2.fromOffset(220, 52), TextSize = 20, ZIndex = 62 }, { body = T.green })
    button(cardNode, "Passer", function() dim:Destroy() end, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 18, 1, -16), Size = UDim2.fromOffset(110, 40), TextSize = 14, ZIndex = 62 }, { body = T.cardDark })
    show()
end

-- ---------------------------------------------------------------------------
-- Guide arrow over the head pointing to Mado, room gates, room announcements.
-- ---------------------------------------------------------------------------
local guideModel = nil
local function ensureGuide()
    if guideModel and guideModel.Parent then return guideModel end
    guideModel = Instance.new("Model")
    guideModel.Name = "AspiGuideArrow"
    local body = make("Part", { Name = "Body", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Size = Vector3.new(0.55, 0.55, 1.5), Material = Enum.Material.Neon, Color = T.gold }, guideModel)
    local head = make("WedgePart", { Name = "Head", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Size = Vector3.new(1.3, 0.55, 1.1), Material = Enum.Material.Neon, Color = T.gold }, guideModel)
    head.CFrame = body.CFrame * CFrame.new(0, 0, -1.3) * CFrame.Angles(0, 0, math.rad(90))
    local weld = make("WeldConstraint", {}, head)
    weld.Part0, weld.Part1 = body, head
    guideModel.PrimaryPart = body
    local bb = make("BillboardGui", { Size = UDim2.fromOffset(200, 40), StudsOffset = Vector3.new(0, 1.2, 0), AlwaysOnTop = true, MaxDistance = 200 }, body)
    label(bb, "MADO →", 22, T.gold, { Name = "Text", Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, Font = FONT_TITLE, TextStrokeTransparency = 0 })
    guideModel.Parent = Workspace
    return guideModel
end
local function updateGuide()
    local wantArrow = false
    if state and not (state.race and state.race.active) then
        local full = (state.bagVolume or 0) >= (state.capacity or 1)
        wantArrow = (not state.firstSale and (state.bagCount or 0) >= 3) or full
        if state.nearMerchant then wantArrow = false end
    end
    local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local merchant = state and state.merchantPosition
    if not wantArrow or not hrp or type(merchant) ~= "table" then
        if guideModel then guideModel:Destroy() guideModel = nil end
        return
    end
    local model = ensureGuide()
    local target = Vector3.new(merchant.x, hrp.Position.Y, merchant.z)
    local bob = math.sin(os.clock() * 4) * 0.25
    model:PivotTo(CFrame.lookAt(hrp.Position + Vector3.new(0, 4.6 + bob, 0), target + Vector3.new(0, 4.6 + bob, 0)))
    local text = model.PrimaryPart and model.PrimaryPart:FindFirstChildWhichIsA("BillboardGui")
    local text2 = text and text:FindFirstChild("Text")
    if text2 then text2.Text = "MADO · " .. math.floor((target - hrp.Position).Magnitude) .. " m" end
end

local gateParts = nil
local function refreshGates()
    if not state then return end
    if not gateParts then
        local world = Workspace:FindFirstChild("AspiWorld")
        local room = world and world:FindFirstChild("Room")
        if not room then return end
        gateParts = {}
        for _, child in ipairs(room:GetChildren()) do
            if child:IsA("BasePart") and child:GetAttribute("GateLevel") then table.insert(gateParts, child) end
        end
    end
    for _, gate in ipairs(gateParts) do
        if gate.Parent then
            local needed = tonumber(gate:GetAttribute("GateLevel")) or 1
            local allowed = (state.level or 1) >= needed
            if gate:GetAttribute("GateVault") then allowed = state.vaultAllowed == true end
            gate.CanCollide = not allowed
            gate.Transparency = allowed and 0.9 or 0.25
            local sign = gate:FindFirstChild("GateSign")
            local labelNode = sign and sign:FindFirstChild("GateLabel")
            if labelNode then
                if allowed then
                    labelNode.Text = "✅ OUVERT"
                    labelNode.TextColor3 = T.green
                else
                    labelNode.Text = gate:GetAttribute("GateVault") and ("🔒 CHAMBRE FORTE\nNiv. " .. needed .. " ou Pass") or ("🔒 NIVEAU " .. needed)
                    labelNode.TextColor3 = Color3.new(1, 1, 1)
                end
            end
        end
    end
end

local currentRoomId = nil
local function refreshRoom()
    if not state or not Catalog then return end
    local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local found = nil
    for _, sector in ipairs(Catalog.Sectors) do
        if math.abs(hrp.Position.X - sector.x) <= 26 and math.abs(hrp.Position.Z - sector.z) <= 26 then found = sector break end
    end
    local id = found and found.id or "none"
    if id ~= currentRoomId then
        currentRoomId = id
        if found then
            local locked = (found.vault and not state.vaultAllowed) or ((state.level or 1) < (found.minLevel or 1))
            announce((found.icon or "") .. " " .. string.upper(found.name), locked and ("Niveau " .. found.minLevel .. " conseillé · " .. (found.description or "")) or (found.description or ""), colorFrom(found.color), 1.8)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Connection
-- ---------------------------------------------------------------------------
task.spawn(function()
    local deadline = os.clock() + 30
    local shared, remotes
    repeat
        shared = ReplicatedStorage:FindFirstChild("AspiShared")
        remotes = ReplicatedStorage:FindFirstChild("AspiRemotes")
        if shared and shared:FindFirstChild("Catalog") and remotes and remotes:FindFirstChild("Request") and remotes:FindFirstChild("State") and remotes:FindFirstChild("Feedback") and remotes:FindFirstChild("Effect") then break end
        task.wait(0.25)
    until os.clock() > deadline
    if not shared or not shared:FindFirstChild("Catalog") or not remotes or not remotes:FindFirstChild("Request") or not remotes:FindFirstChild("State") or not remotes:FindFirstChild("Feedback") or not remotes:FindFirstChild("Effect") then
        coinsLabel.Text = "…"
        modeBadge.Text = "Connexion interrompue. Rejoins une nouvelle partie."
        notify("Impossible de rejoindre la partie. Réessaie dans un instant.", "Error")
        return
    end
    local ok, loaded = pcall(require, shared.Catalog)
    if not ok or type(loaded) ~= "table" then
        modeBadge.Text = "Chargement interrompu. Rejoins une nouvelle partie."
        notify("Le bazar n'a pas pu être chargé. Rejoins une nouvelle partie.", "Error")
        warn("ASPI FOLIE Catalog: " .. tostring(loaded))
        return
    end
    Catalog = loaded
    local configModule = shared:FindFirstChild("Config")
    if configModule then
        local configOk, config = pcall(require, configModule)
        if configOk and type(config) == "table" then
            Config = config
            if tonumber(config.SUCTION_CONE_DEGREES) then suctionConeDegrees = config.SUCTION_CONE_DEGREES end
            configureAudio(config.AUDIO)
            if player.Character then setupCamera(player.Character) end
        end
    end
    requestRemote = remotes.Request
    remotes.State.OnClientEvent:Connect(function(snapshot)
        if type(snapshot) ~= "table" then return end
        local previousState = state
        state = snapshot
        if previousState then
            if (state.totalSold or 0) > (previousState.totalSold or 0) then
                playUiSound("Sell")
                announce("VENDU !", "+" .. compact((state.coins or 0) - (previousState.coins or 0)) .. " pièces", T.gold, 1.6)
                coinShower(math.clamp(math.floor(((state.coins or 0) - (previousState.coins or 0)) / 5) + 4, 4, 14))
            end
            if not (state.race and state.race.active) and not (previousState.race and previousState.race.active) and (state.level or 1) > (previousState.level or 1) then
                playUiSound("Upgrade")
                announce("NIVEAU " .. tostring(state.level) .. " !", state.chassisName, T.mint, 2.2)
                if type(state.chassisName) == "string" and state.chassisName ~= previousState.chassisName then
                    local tierIndex = 1
                    for index, candidate in ipairs((Catalog and Catalog.Chassis) or {}) do
                        if candidate.name == state.chassisName then tierIndex = index end
                    end
                    local auraName, auraColor = Auras.describe(tierIndex)
                    if auraName and auraName ~= "" then
                        task.delay(2.4, function() announce("AURA " .. string.upper(auraName), "Nouvelle aura : " .. state.chassisName, auraColor or T.purple, 2.4) end)
                    end
                end
            end
        end
        if type(state.status) == "string" and state.status ~= "" and (not previousState or state.status ~= previousState.status) then notify(state.status, "Warning") end
        revision = revision + 1
        updateHud()
        updateRace()
        if not previousState and (state.totalCollected or 0) == 0 and not state.firstSale then
            task.delay(0.6, showOnboarding)
        end
    end)
    remotes.Feedback.OnClientEvent:Connect(handleFeedback)
    remotes.Effect.OnClientEvent:Connect(playEffect)
    for _ = 1, 20 do
        if state then break end
        requestRemote:FireServer("Hello")
        task.wait(1.5)
    end
    if not state then
        modeBadge.Text = "Ta progression arrive. Patiente ou reconnecte-toi."
        notify("Le chargement de ta progression prend plus de temps que prévu.", "Warning")
    end
end)

local targetTimer, uiTimer = 0, 0
local heartbeatConnection = RunService.Heartbeat:Connect(function(dt)
    if stopped then return end
    targetTimer = targetTimer + dt
    uiTimer = uiTimer + dt
    if targetTimer >= 0.12 then
        targetTimer = 0
        updateTarget()
        updateGuide()
        local remainingCooldown = math.max(0, math.ceil(blowReadyAt - os.clock()))
        blowButton.Text = remainingCooldown > 0 and ("💨 " .. remainingCooldown .. " s") or (UserInputService.TouchEnabled and "💨 SOUFFLER" or "💨 SOUFFLER [F]")
        local suction = soundObjects.Suction
        if suction then
            if captureProgress > 0 and not soundMuted then
                if not suction.IsPlaying then suction:Play() end
            elseif suction.IsPlaying then suction:Stop() end
        end
    end
    if uiTimer >= 0.25 then
        uiTimer = 0
        updateRace()
        refreshGates()
        refreshRoom()
        for _, item in ipairs(dynamicLabels) do
            if item.node and item.node.Parent then item.node.Text = item.reader() end
        end
        if currentPanel == "merchant" then panelSubtitle.Text = merchantSubtitle() end
        if currentPanel and not activeUiPress and os.clock() - lastInteraction >= 0.3 and renderedSignature ~= panelSignature() then renderPanel() end
        refreshPreviews()
        -- Slow turntable for loaded album previews.
        for _, record in ipairs(previewRecords) do
            if record.loaded and record.camera and record.center then
                record.spin = (record.spin or 0) + 0.25
                local offset = Vector3.new(math.cos(record.spin) , 0.8, math.sin(record.spin)).Unit * record.distance
                record.camera.CFrame = CFrame.lookAt(record.center + offset, record.center)
            end
        end
    end
end)

script.Destroying:Connect(function()
    stopped = true
    heartbeatConnection:Disconnect()
    targetHighlight:Destroy()
    if suctionEmitter then suctionEmitter:Destroy() end
    for _, record in pairs(lootRecords) do if record.particles then record.particles:Destroy() end end
    Auras.destroy()
    for _, sound in pairs(soundObjects) do sound:Destroy() end
    soundGroup:Destroy()
    gui:Destroy()
end)
