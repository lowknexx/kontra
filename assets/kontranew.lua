-- Momentum | Single-file UI preview
-- Lucide image assets: https://github.com/frappedevs/lucideblox
local lifecycleToast = {Started = os.clock(), Name = "MomentumLifecycleNotification"}
local CoreGui = game:GetService("CoreGui")
local Input = game:GetService("UserInputService")
local Tween = game:GetService("TweenService")
local Http = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Marketplace = game:GetService("MarketplaceService")
local TextService = game:GetService("TextService")

local previous = CoreGui:FindFirstChild("Momentum")
if previous then previous:Destroy() end
do
    local previousToast = CoreGui:FindFirstChild(lifecycleToast.Name)
    if previousToast then previousToast:Destroy() end
end

local theme = {
    bg = Color3.fromRGB(20, 20, 20),
    surface = Color3.fromRGB(28, 28, 28),
    control = Color3.fromRGB(24, 24, 24),
    border = Color3.fromRGB(43, 43, 43),
    text = Color3.fromRGB(239, 239, 239),
    muted = Color3.fromRGB(153, 153, 153),
    accent = Color3.fromRGB(240, 240, 240),
    dark = Color3.fromRGB(20, 20, 20),
}

local headerColor = Color3.fromRGB(36, 36, 36)
local activeColor = Color3.fromRGB(43, 43, 43)

local icons = {
    crosshair = "rbxassetid://7733765307",
    move = "rbxassetid://7743870731",
    globe = "rbxassetid://7733954760",
    activity = "rbxassetid://7733655755",
    grid = "rbxassetid://7733970390",
    sliders = "rbxassetid://7734058803",
    eye = "rbxassetid://7733774602",
    settings = "rbxassetid://7734053495",
    close = "rbxassetid://7743878857",
    minus = "rbxassetid://7734000129",
    down = "rbxassetid://7733717447",
    layers = "rbxassetid://7743868936",
    monitor = "rbxassetid://7734002839",
    palette = "rbxassetid://7734021595",
    reset = "rbxassetid://7734051052",
}

local connections = {}
local function connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(connections, connection)
    return connection
end

local function copyToClipboard(value)
    local copy = setclipboard or toclipboard or set_clipboard
    if type(copy) ~= "function" and type(getgenv) == "function" then
        local ok, environment = pcall(getgenv)
        if ok and type(environment) == "table" then
            copy = environment.setclipboard or environment.toclipboard or environment.set_clipboard
        end
    end
    if type(copy) ~= "function" then return false end
    local ok, result = pcall(copy, value)
    return ok and result ~= false
end

local function readClipboard()
    local read = getclipboard or get_clipboard or readclipboard
    if type(read) ~= "function" and type(getgenv) == "function" then
        local ok, environment = pcall(getgenv)
        if ok and type(environment) == "table" then
            read = environment.getclipboard or environment.get_clipboard or environment.readclipboard
        end
    end
    if type(read) ~= "function" then return nil end
    local ok, value = pcall(read)
    return ok and type(value) == "string" and value or nil
end

local function new(class, parent, props)
    local instance = Instance.new(class)
    for key, value in pairs(props or {}) do instance[key] = value end
    instance.Parent = parent
    return instance
end

local function corner(object, radius)
    new("UICorner", object, {CornerRadius = UDim.new(0, radius or 6)})
end

local function stroke(object, color)
    new("UIStroke", object, {Color = color or theme.border, Thickness = 1})
end

local function frame(parent, x, y, w, h, color, radius)
    local object = new("Frame", parent, {
        BackgroundColor3 = color or theme.surface,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(w, h),
    })
    if radius then corner(object, radius) end
    return object
end

local function text(parent, value, x, y, w, h, size, color, bold)
    return new("TextLabel", parent, {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(w, h),
        Text = value, TextSize = size or 12,
        TextColor3 = color or theme.text,
        Font = bold and Enum.Font.GothamBold or Enum.Font.GothamMedium,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
end

local function icon(parent, name, x, y, size, color)
    return new("ImageLabel", parent, {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(size, size),
        Image = icons[name], ImageColor3 = color or theme.muted,
        ScaleType = Enum.ScaleType.Fit,
    })
end

local function button(parent, x, y, w, h, color)
    local object = new("TextButton", parent, {
        Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
        BackgroundColor3 = color or theme.control,
        BorderSizePixel = 0, Text = "", AutoButtonColor = false,
    })
    corner(object, 6)
    return object
end

local motionEnabled = true
local function animate(object, props, duration)
    if not motionEnabled then
        for property, value in pairs(props) do object[property] = value end
        return
    end
    Tween:Create(object, TweenInfo.new(duration or 0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

function lifecycleToast.SetLogo(asset)
    lifecycleToast.LogoAsset = asset
    local toastGui = CoreGui:FindFirstChild(lifecycleToast.Name)
    local image = toastGui and toastGui:FindFirstChild("MomentumToastLogo", true)
    if image then
        image.Image = asset
        image.Visible = true
        local fallback = image.Parent:FindFirstChild("MomentumToastFallback")
        if fallback then fallback.Visible = false end
    end
end

function lifecycleToast.Show(message)
    local previousToast = CoreGui:FindFirstChild(lifecycleToast.Name)
    if previousToast then previousToast:Destroy() end

    -- This separate ScreenGui survives the main UI's destruction on unload.
    local toastGui = new("ScreenGui", CoreGui, {
        Name = lifecycleToast.Name,
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 90,
    })
    local destination = UDim2.new(1, -14, 1, -14)
    local card = new("CanvasGroup", toastGui, {
        AnchorPoint = Vector2.new(1, 1),
        Position = motionEnabled and UDim2.new(1, 24, 1, -14) or destination,
        Size = UDim2.new(1, -28, 0, 62),
        BackgroundColor3 = theme.surface,
        BorderSizePixel = 0,
        GroupTransparency = motionEnabled and 1 or 0,
    })
    new("UISizeConstraint", card, {MaxSize = Vector2.new(360, 62)})
    corner(card, 8)
    stroke(card)

    local badge = frame(card, 10, 7, 40, 40, theme.surface)
    badge.BackgroundTransparency = 1
    local fallback = text(badge, "M", 0, 0, 40, 40, 24, theme.text, true)
    fallback.Name = "MomentumToastFallback"
    fallback.TextXAlignment = Enum.TextXAlignment.Center
    fallback.Visible = lifecycleToast.LogoAsset == nil
    new("ImageLabel", badge, {
        Name = "MomentumToastLogo",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Image = lifecycleToast.LogoAsset or "",
        ImageColor3 = Color3.new(1, 1, 1),
        ScaleType = Enum.ScaleType.Fit,
        Visible = lifecycleToast.LogoAsset ~= nil,
    })

    local caption = text(card, message, 56, 8, 0, 41, 12, theme.text, true)
    caption.Size = UDim2.new(1, -68, 0, 41)
    caption.TextWrapped = true
    caption.TextTruncate = Enum.TextTruncate.None

    local track = frame(card, 0, 0, 0, 2, theme.border, 1)
    track.AnchorPoint = Vector2.new(0, 1)
    track.Position = UDim2.new(0, 12, 1, -6)
    track.Size = UDim2.new(1, -24, 0, 2)
    local progress = frame(track, 0, 0, 0, 2, theme.accent, 1)
    progress.Size = UDim2.fromScale(1, 1)

    local visibleFor = 3.5
    if motionEnabled then
        Tween:Create(card, TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
            Position = destination, GroupTransparency = 0,
        }):Play()
        Tween:Create(progress, TweenInfo.new(visibleFor, Enum.EasingStyle.Linear), {
            Size = UDim2.fromScale(0, 1),
        }):Play()
    end

    task.delay(visibleFor, function()
        if not toastGui.Parent then return end
        if not motionEnabled then
            toastGui:Destroy()
            return
        end
        local exit = Tween:Create(card, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
            Position = UDim2.new(1, 24, 1, -14), GroupTransparency = 1,
        })
        exit.Completed:Once(function()
            if toastGui.Parent then toastGui:Destroy() end
        end)
        exit:Play()
    end)
end

local gui = new("ScreenGui", CoreGui, {
    Name = "Momentum", ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 20,
})

local window = new("CanvasGroup", gui, {
    Size = UDim2.fromOffset(838, 506),
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    BackgroundColor3 = theme.bg,
    BorderSizePixel = 0,
    GroupTransparency = 1,
    Visible = false,
})
corner(window, 10)
stroke(window)
local targetPosition = window.Position
local fitScale = 1
local scale = new("UIScale", window, {Scale = 1})
local visibilityProgress = new("NumberValue", gui, {Value = 0})
local menuOpen, launching, unloading = false, true, false
local visibilityTween
local transitionVersion = 0

local function applyVisibility()
    local progress = visibilityProgress.Value
    scale.Scale = fitScale * (0.94 + 0.06 * progress)
    window.GroupTransparency = 1 - progress
end
connect(visibilityProgress.Changed, applyVisibility)
local function fit()
    local viewport = gui.AbsoluteSize
    if viewport.X > 0 and viewport.Y > 0 then
        fitScale = math.max(0.35, math.min(1, (viewport.X - 24) / 838, (viewport.Y - 24) / 506))
        applyVisibility()
    end
end
connect(gui:GetPropertyChangedSignal("AbsoluteSize"), fit)
fit()

local watermark = new("CanvasGroup", gui, {
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -14, 0, 12),
    Size = UDim2.fromOffset(270, 34),
    BackgroundColor3 = headerColor,
    BorderSizePixel = 0,
    GroupTransparency = 1,
    Visible = false,
})
corner(watermark, 7)
stroke(watermark)
watermark.Active = true
local watermarkTargetPosition = watermark.Position
local function clampWatermarkPosition(position)
    local viewport = gui.AbsoluteSize
    if viewport.X <= 0 or viewport.Y <= 0 then return position end
    local minRight = math.min(watermark.Size.X.Offset + 8, viewport.X - 8)
    local right = math.clamp(viewport.X * position.X.Scale + position.X.Offset, math.max(0, minRight), math.max(0, viewport.X - 8))
    local top = math.clamp(viewport.Y * position.Y.Scale + position.Y.Offset, 0, math.max(0, viewport.Y - watermark.Size.Y.Offset - 8))
    return UDim2.new(position.X.Scale, right - viewport.X * position.X.Scale,
        position.Y.Scale, top - viewport.Y * position.Y.Scale)
end
local watermarkAccent = frame(watermark, 6, 32, 258, 1, theme.accent, 1)
local watermarkLogo = frame(watermark, 7, 5, 24, 24, headerColor)
watermarkLogo.BackgroundTransparency = 1
local watermarkFallback = text(watermarkLogo, "M", 0, 0, 24, 24, 17, theme.text, true)
watermarkFallback.TextXAlignment = Enum.TextXAlignment.Center
local watermarkImage = new("ImageLabel", watermarkLogo, {
    BackgroundTransparency = 1,
    Size = UDim2.fromScale(1, 1),
    ScaleType = Enum.ScaleType.Fit,
    Visible = false,
})
local separator = text(watermark, "|", 37, 0, 8, 34, 12, theme.muted)
local gameLabel = text(watermark, "", 51, 0, 130, 34, 12, theme.text, true)
local statsLabel = text(watermark, "|  -- FPS  |  -- ms", 185, 0, 78, 34, 12, theme.text)
local gameName = game.Name ~= "Game" and game.Name or ("Place " .. tostring(game.PlaceId))
local fpsText, pingText = "-- FPS", "-- ms"

local function measure(value, font)
    return math.ceil(TextService:GetTextSize(value, 12, font, Vector2.new(1000, 34)).X)
end
local function refreshWatermark()
    local stats = "|  " .. fpsText .. "  |  " .. pingText
    local statsWidth = measure(stats, Enum.Font.GothamMedium)
    local viewportWidth = gui.AbsoluteSize.X
    local available = viewportWidth > 0 and math.max(60, viewportWidth - statsWidth - 92) or 270
    local nameWidth = math.min(measure(gameName, Enum.Font.GothamBold), 280, available)
    nameWidth = math.max(40, nameWidth)
    gameLabel.Text = gameName
    gameLabel.Size = UDim2.fromOffset(nameWidth, 34)
    statsLabel.Text = stats
    statsLabel.Position = UDim2.fromOffset(51 + nameWidth + 9, 0)
    statsLabel.Size = UDim2.fromOffset(statsWidth + 3, 34)
    local width = 51 + nameWidth + 9 + statsWidth + 11
    watermark.Size = UDim2.fromOffset(width, 34)
    watermarkAccent.Size = UDim2.fromOffset(width - 12, 1)
    watermarkTargetPosition = clampWatermarkPosition(watermarkTargetPosition)
end
connect(gui:GetPropertyChangedSignal("AbsoluteSize"), refreshWatermark)
refreshWatermark()

task.spawn(function()
    if game.PlaceId <= 0 then return end
    local ok, info = pcall(function()
        return Marketplace:GetProductInfoAsync(game.PlaceId, Enum.InfoType.Asset)
    end)
    if not ok then
        ok, info = pcall(function()
            return Marketplace:GetProductInfo(game.PlaceId, Enum.InfoType.Asset)
        end)
    end
    if ok and type(info) == "table" and type(info.Name) == "string" and info.Name ~= "" and gui.Parent then
        gameName = info.Name
        refreshWatermark()
    end
end)

local sampleTime, sampleFrames = 0, 0
connect(RunService.RenderStepped, function(deltaTime)
    sampleTime = sampleTime + deltaTime
    sampleFrames = sampleFrames + 1
    if sampleTime < 0.5 then return end
    fpsText = tostring(math.round(sampleFrames / sampleTime)) .. " FPS"
    sampleTime, sampleFrames = 0, 0
    local player = Players.LocalPlayer
    if player then
        local ok, seconds = pcall(function() return player:GetNetworkPing() end)
        if ok and type(seconds) == "number" and seconds >= 0 then
            pingText = tostring(math.round(seconds * 1000)) .. " ms"
        else
            pingText = "-- ms"
        end
    else
        pingText = "-- ms"
    end
    refreshWatermark()
end)

local watermarkTween
local watermarkRequested = false
local function setWatermarkVisible(show)
    if not gui.Parent or (unloading and show) or watermarkRequested == show then return end
    watermarkRequested = show
    if watermarkTween then watermarkTween:Cancel() end
    if show then watermark.Visible = true end
    local tween = Tween:Create(watermark, TweenInfo.new(show and 0.32 or 0.24,
        Enum.EasingStyle.Quart, show and Enum.EasingDirection.Out or Enum.EasingDirection.In), {
        GroupTransparency = show and 0 or 1,
    })
    watermarkTween = tween
    tween.Completed:Once(function(playbackState)
        if watermarkTween ~= tween or playbackState ~= Enum.PlaybackState.Completed or not gui.Parent then return end
        watermarkTween = nil
        if not show then watermark.Visible = false end
    end)
    tween:Play()
end

local function transitionWindow(show)
    if not gui.Parent or (unloading and show) then return end
    menuOpen = show
    transitionVersion = transitionVersion + 1
    local version = transitionVersion
    if visibilityTween then visibilityTween:Cancel() end
    if show then window.Visible = true end
    local duration = show and 0.32 or 0.24
    local target = show and 1 or 0
    visibilityTween = Tween:Create(visibilityProgress,
        TweenInfo.new(duration, Enum.EasingStyle.Quart, show and Enum.EasingDirection.Out or Enum.EasingDirection.In),
        {Value = target})
    visibilityTween.Completed:Once(function(playbackState)
        if version ~= transitionVersion or playbackState ~= Enum.PlaybackState.Completed or not gui.Parent then
            return
        end
        visibilityTween = nil
        if not show then
            window.Visible = false
            if unloading then gui:Destroy() end
        end
    end)
    visibilityTween:Play()
end

local splash = new("CanvasGroup", gui, {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(160, 160),
    BackgroundTransparency = 1,
    GroupTransparency = 0,
})
local splashLogo = frame(splash, 30, 30, 100, 100, theme.bg)
splashLogo.BackgroundTransparency = 1
splashLogo.AnchorPoint = Vector2.new(0.5, 0.5)
splashLogo.Position = UDim2.fromScale(0.5, 0.5)
local splashScale = new("UIScale", splashLogo, {Scale = 0.86})
local splashFallback = text(splashLogo, "M", 0, 0, 100, 100, 58, theme.text, true)
splashFallback.TextXAlignment = Enum.TextXAlignment.Center
local splashImage = new("ImageLabel", splashLogo, {
    BackgroundTransparency = 1,
    Size = UDim2.fromScale(1, 1),
    ScaleType = Enum.ScaleType.Fit,
    Visible = false,
})
local splashTween = Tween:Create(splashScale,
    TweenInfo.new(0.62, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
    {Scale = 1.14})
splashTween:Play()

local header = frame(window, 0, 0, 838, 58, headerColor, 10)
header.Active = true
local logo = frame(header, 14, 9, 40, 40, headerColor)
logo.BackgroundTransparency = 1
local fallback = text(logo, "M", 0, 0, 40, 40, 24, theme.text, true)
fallback.TextXAlignment = Enum.TextXAlignment.Center
local logoImage = new("ImageLabel", logo, {
    BackgroundTransparency = 1,
    Size = UDim2.fromScale(1, 1),
    ImageColor3 = Color3.new(1, 1, 1),
    ScaleType = Enum.ScaleType.Fit,
    Visible = false,
})
do
    local inviteText = "discord.gg/cwKszk9fTY"
    local inviteUrl = "https://" .. inviteText
    local invite = new("TextButton", header, {
        Name = "DiscordInvite",
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Position = UDim2.fromOffset(64, 0),
        Size = UDim2.fromOffset(230, 58),
        Text = inviteText,
        TextSize = 15,
        TextColor3 = theme.text,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    })
    local feedbackVersion = 0
    connect(invite.MouseEnter, function() invite.TextColor3 = theme.accent end)
    connect(invite.MouseLeave, function() invite.TextColor3 = theme.text end)
    connect(invite.Activated, function()
        if unloading or not menuOpen then return end
        local copied = copyToClipboard(inviteUrl)
        feedbackVersion = feedbackVersion + 1
        local version = feedbackVersion
        invite.Text = copied and "Invite copied!" or "Clipboard unavailable"
        task.delay(1.3, function()
            if invite.Parent and version == feedbackVersion then invite.Text = inviteText end
        end)
    end)
end
local logoUrl = "https://raw.githubusercontent.com/lowknexx/kontra/main/assets/logo-xmas.png"
local logoPath = "momentum_logo_xmas.png"

task.spawn(function()
    local registerAsset = getcustomasset or getsynasset
    if type(registerAsset) ~= "function" or type(writefile) ~= "function" then return end
    local ok, asset = pcall(function()
        local data = game:HttpGet(logoUrl)
        assert(data:sub(1, 8) == string.char(137, 80, 78, 71, 13, 10, 26, 10), "Invalid PNG")
        writefile(logoPath, data)
        return registerAsset(logoPath)
    end)
    if ok and type(asset) == "string" and asset ~= "" then
        lifecycleToast.SetLogo(asset)
        if not logoImage.Parent then return end
        logoImage.Image = asset
        logoImage.Visible = true
        fallback.Visible = false
        watermarkImage.Image = asset
        watermarkImage.Visible = true
        watermarkFallback.Visible = false
        if launching and splashImage.Parent then
            splashImage.Image = asset
            splashImage.Visible = true
            splashFallback.Visible = false
        end
    end
end)
frame(window, 0, 58, 838, 1, theme.accent)

local pages, pageCards = {}, {}
local activeDropdown
local sidebar = frame(window, 0, 59, 174, 380, theme.surface)
frame(sidebar, 173, 0, 1, 380, theme.border)
local sideItems = {}
local currentPage
local function chooseSection(index)
    if not currentPage then return end

    if activeDropdown then
        activeDropdown:Destroy()
        activeDropdown = nil
    end
    for i, item in ipairs(sideItems) do
        animate(item.button, {BackgroundTransparency = i == index and 0 or 1})
        animate(item.mark, {BackgroundTransparency = i == index and 0 or 1})
        animate(item.title, {TextColor3 = i == index and theme.text or theme.muted})
    end
    for i, card in ipairs(pageCards[currentPage]) do
        if currentPage == "Combat" then
            local module = ({"Legitbot", "RCS", "Aimbot"})[index]
            card.Visible = card:GetAttribute("Module") == module
        elseif currentPage == "Visuals" then
            local module = ({"ESP", "Chams", "Crosshair", "Feedback", "Viewmodel", "Grenades"})[index]
            card.Visible = card:GetAttribute("Module") == module
        elseif currentPage == "Misc" then
            card.Visible = true
        elseif currentPage == "Skins" or currentPage == "Movement" then
            card.Visible = true
            card.Position = UDim2.fromOffset((i - 1) * 320, 0)
        else
            card.Visible = i == index
            card.Position = UDim2.fromOffset(0, 0)
        end
    end
    if currentPage == "Visuals" then
        local height = 0
        for _, card in ipairs(pageCards.Visuals) do
            if card.Visible then
                height = math.max(height, card.Position.Y.Offset + card.Size.Y.Offset + 8)
            end
        end
        pages.Visuals.CanvasSize = UDim2.fromOffset(626, math.max(pages.Visuals.Size.Y.Offset, height))
        pages.Visuals.CanvasPosition = Vector2.zero
    end
end
for index = 1, 6 do
    local item = button(sidebar, 7, 12 + (index - 1) * 52, 159, 46, activeColor)
    local mark = frame(item, 0, 0, 2, 46, theme.accent)
    local title = text(item, "", 12, 2, 140, 23, 12, theme.text, true)
    local subtitle = text(item, "", 12, 24, 140, 16, 10, theme.muted)
    sideItems[index] = {button = item, title = title, subtitle = subtitle, mark = mark}
    connect(item.Activated, function() chooseSection(index) end)
end

local profileBar = frame(window, 190, 71, 632, 32, theme.control, 5)
stroke(profileBar)
local profiles = {}
local selectedProfile = 1
local profileIndexes = {}
local combatCategories = {"General", "Pistols", "Shotguns", "SMGs", "Rifles", "Sniper Rifles"}
local rcsProfiles = {
    Groups = {
        {"General"},
        {"Group default", "CZ75-Auto", "Desert Eagle", "Dual Berettas", "Five-seveN", "Glock-18", "P2000", "P250", "TEC-9", "USP-S"},
        {"Group default", "MAG-7", "Remington 870", "Sawed-Off", "XM1014"},
        {"Group default", "MAC-10", "MP5-SD", "MP7", "MP9", "P90", "PPSH-41", "UMP-45"},
        {"Group default", "AK-47", "AUG A3", "Famas F1", "Galil ACE", "M4A1-S", "M4A4", "SG 553"},
        {"Group default", "AWP", "G3SG1", "SCAR-20", "SSG-08"},
    },
    WeaponGroups = {},
    Fields = {"rcsX", "rcsY", "rcsMouseScale"},
}
for index, weapons in ipairs(rcsProfiles.Groups) do
    for weaponIndex = 2, #weapons do
        rcsProfiles.WeaponGroups[weapons[weaponIndex]] = index
    end
end

function rcsProfiles.Options(index)
    return rcsProfiles.Groups[index or profileIndexes.Combat or 1]
end

function rcsProfiles.Key(field, weapon)
    return field .. ":" .. weapon
end
local skinCategories = {"Knifes", "Gloves", "Pistols", "Shotguns", "SMGs", "Rifles", "Sniper Rifles"}
local switchProfile
for index, name in ipairs({"General", "Profile 01", "Profile 02", "Custom", "", "", ""}) do
    local item = button(profileBar, 4 + (index - 1) * 157, 3, 153, 26, theme.control)
    local caption = text(item, name, 0, 0, 153, 26, 11, theme.muted, true)
    caption.TextXAlignment = Enum.TextXAlignment.Center
    profiles[index] = {button = item, label = caption}
    connect(item.Activated, function()
        if switchProfile then switchProfile(index) end
    end)
    local divider = frame(profileBar, index * 157, 8, 1, 16, theme.border)
    profiles[index].divider = divider
    item.Visible = index <= 4
    divider.Visible = index < 4
end
profiles[1].label.TextColor3 = theme.text
profiles[1].button.BackgroundColor3 = activeColor
local function page(name)
    local object
    if name == "Visuals" then
        object = new("ScrollingFrame", window, {
            Position = UDim2.fromOffset(193, 71),
            Size = UDim2.fromOffset(626, 359),
            BackgroundColor3 = theme.bg,
            BorderSizePixel = 0,
            CanvasSize = UDim2.fromOffset(626, 0),
            ScrollBarThickness = 4,
            ScrollBarImageColor3 = theme.muted,
            ScrollingDirection = Enum.ScrollingDirection.Y,
        })
    elseif name == "Movement" or name == "World" then
        object = frame(window, 193, 71, 626, 349, theme.bg)
    else
        object = frame(window, 193, 113, 626, 307, theme.bg)
    end
    object.Visible = false
    pages[name] = object
    pageCards[name] = {}
    object.Name = name
    return object
end

local function card(parent, title, glyph, x, width, y, height, compact)
    width = width or 306
    local object = frame(parent, x, y and (y - 38) or 0, width, height or 242, theme.surface, 7)
    local headerHeight = compact and 27 or 40
    object.Name = title
    table.insert(pageCards[parent.Name], object)
    stroke(object)
    frame(object, 1, 1, width - 2, headerHeight - 1, headerColor, 6)
    text(object, title, 12, compact and 0 or 7, width - 24, 27, 12, theme.text, true)
    frame(object, 0, headerHeight, width, 1, theme.accent)
    return object
end

-- Values are independent for every page and top-bar category.
local settingsByKey, controlsByPage, savedProfiles = {}, {}, {}
local function registerSetting(parent, key, defaultValue)
    local pageName = parent.Parent.Name
    local record = {page = pageName, key = key, default = defaultValue}
    settingsByKey[key] = record
    controlsByPage[pageName] = controlsByPage[pageName] or {}
    table.insert(controlsByPage[pageName], record)
    return record
end

local function valuesFor(record, requestedIndex)
    local pageName = record.page
    local profileIndex = requestedIndex or profileIndexes[pageName] or 1
    savedProfiles[pageName] = savedProfiles[pageName] or {}
    local pageProfiles = savedProfiles[pageName]
    pageProfiles[profileIndex] = pageProfiles[profileIndex] or {}
    return pageProfiles[profileIndex]
end

local function isLegitSetting(key)
    return key:sub(1, 5) == "legit" and key ~= "legitConfig" and key ~= "legitOverride"
end

function rcsProfiles.GetValue(weapon, field)
    local groupIndex = rcsProfiles.WeaponGroups[weapon] or 1
    local record = settingsByKey[field]
    local profiles = savedProfiles.Combat or {}
    local group = profiles[groupIndex] or {}
    if weapon and groupIndex > 1 then
        local override = group[rcsProfiles.Key(field, weapon)]
        if override ~= nil then return override end
    end
    local value = group[field]
    if value == nil and groupIndex > 1 then value = (profiles[1] or {})[field] end
    if value == nil then value = record.default end
    return value
end

local state = setmetatable({}, {
    __index = function(_, key)
        local record = settingsByKey[key]
        if not record then return nil end
        local index = profileIndexes[record.page] or 1
        if key == "legitConfig" then return combatCategories[index] end
        local values = valuesFor(record)
        if key == "rcsEditWeapon" then
            local options = rcsProfiles.Options(index)
            local selected = values[key]
            return selected and table.find(options, selected) and selected or options[1]
        end
        if table.find(rcsProfiles.Fields, key) and index > 1 then
            local weapon = values.rcsEditWeapon
            if weapon and rcsProfiles.WeaponGroups[weapon] == index then
                return rcsProfiles.GetValue(weapon, key)
            end
        end
        if record.page == "Combat" and index > 1 and isLegitSetting(key)
            and values.legitOverride == false then
            local value = valuesFor(record, 1)[key]
            if value == nil then return record.default end
            return value
        end
        local value = values[key]
        if value == nil and record.page == "Combat" and index > 1 and key ~= "legitOverride" then
            value = valuesFor(record, 1)[key]
        end
        if value == nil then return record.default end
        return value
    end,
    __newindex = function(_, key, value)
        local record = settingsByKey[key]
        if not record then return end
        local index = profileIndexes[record.page] or 1
        local values = valuesFor(record)
        if key == "rcsEditWeapon" then
            if table.find(rcsProfiles.Options(index), value) then values[key] = value end
            return
        end
        if table.find(rcsProfiles.Fields, key) and index > 1 then
            local weapon = values.rcsEditWeapon
            if weapon and rcsProfiles.WeaponGroups[weapon] == index then
                values[rcsProfiles.Key(key, weapon)] = value
                return
            end
        end
        if record.page == "Combat" and index == 1 and key ~= "legitOverride" and key ~= "legitConfig" then
            for profileIndex = 1, #combatCategories do
                valuesFor(record, profileIndex)[key] = value
            end
        else
            if record.page == "Combat" and index > 1 and isLegitSetting(key) and values.legitOverride == false then
                values.legitOverride = true
                local override = settingsByKey.legitOverride
                if override and override.refresh then override.refresh() end
            end
            values[key] = value
        end
    end,
})

switchProfile = function(index)
    if not currentPage then return end
    if not profiles[index] or not profiles[index].button.Visible then return end
    if activeDropdown then
        activeDropdown:Destroy()
        activeDropdown = nil
    end
    profileIndexes[currentPage] = index
    selectedProfile = index
    for i, profile in ipairs(profiles) do
        animate(profile.label, {TextColor3 = i == index and theme.text or theme.muted})
        animate(profile.button, {BackgroundColor3 = i == index and activeColor or theme.control})
    end
    for _, record in ipairs(controlsByPage[currentPage] or {}) do
        if record.refresh then record.refresh() end
    end
end

local function toggle(parent, key, label, y, default, compact, width)
    local record = registerSetting(parent, key, default)
    local rowHeight = compact and 23 or 29
    local hit = button(parent, 13, y, width or 280, rowHeight, theme.surface)
    hit.BackgroundTransparency = 1
    local box = frame(hit, 0, math.floor((rowHeight - 15) / 2), 15, 15, theme.control, 4)
    stroke(box)
    local tick = text(box, "✓", 0, 0, 15, 15, 13, theme.dark, true)
    tick.TextXAlignment = Enum.TextXAlignment.Center
    local caption = text(hit, label, 23, 0, (width or 280) - 23, rowHeight, 12, theme.text, true)
    local function draw()
        local enabled = state[key]
        tick.Visible = enabled
        animate(box, {BackgroundColor3 = enabled and theme.accent or theme.control})
        caption.TextColor3 = enabled and theme.text or theme.muted
    end
    record.refresh = draw
    draw()
    connect(hit.Activated, function()
        state[key] = not state[key]
        record.refresh()
    end)
end

local function slider(parent, key, label, y, low, high, default, compact, formatter, step)
    local record = registerSetting(parent, key, default)
    record.validate = function(value)
        return type(value) == "number" and value == value and value >= low and value <= high
    end
    local labelHeight = compact and 16 or 22
    text(parent, label, 13, y, 218, labelHeight, 12)
    local number = text(parent, "", 244, y, 48, labelHeight, 11, theme.muted)
    number.TextXAlignment = Enum.TextXAlignment.Right
    local hit = button(parent, 13, y + labelHeight, 280, compact and 11 or 17, theme.surface)
    local track = frame(hit, 0, compact and 3 or 7, 280, 4, theme.control, 2)
    local fill = frame(track, 0, 0, 0, 4, theme.accent, 2)
    local thumb = frame(track, 0, -3, 10, 10, theme.accent, 5)
    thumb.AnchorPoint = Vector2.new(0.5, 0)
    local dragging = false
    local function draw()
        local ratio = (state[key] - low) / (high - low)
        fill.Size = UDim2.new(ratio, 0, 1, 0)
        thumb.Position = UDim2.new(ratio, 0, 0, -3)
        number.Text = formatter and formatter(state[key]) or tostring(state[key])
    end
    local function update(input)
        local ratio = math.clamp((input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local increment = step or 1
        state[key] = math.clamp(low + math.round((high - low) * ratio / increment) * increment, low, high)
        record.refresh()
    end
    connect(hit.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            update(input)
        end
    end)
    connect(Input.InputChanged, function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            update(input)
        end
    end)
    connect(Input.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    record.refresh = draw
    draw()
end

local function dropdown(parent, key, label, y, options, default, compact, inline)
    local function availableOptions(profileIndex)
        return type(options) == "function" and options(profileIndex) or options
    end
    local record = registerSetting(parent, key, default or availableOptions()[1])
    record.validate = function(value, profileIndex)
        local choices = availableOptions(profileIndex)
        return choices ~= nil and table.find(choices, value) ~= nil
    end
    local controlHeight = compact and 22 or 29
    local controlWidth = inline and 150 or 280
    text(parent, label, 13, y, inline and 126 or 280, inline and controlHeight or 18, 11)
    local control = button(parent, inline and 143 or 13, y + (inline and 0 or (compact and 16 or 21)), controlWidth, controlHeight)
    stroke(control)
    local value = text(control, state[key], 10, 0, controlWidth - 37, controlHeight, 11)
    icon(control, "down", controlWidth - 24, math.floor((controlHeight - 15) / 2), 15)
    record.refresh = function() value.Text = state[key] end
    connect(control.Activated, function()
        if activeDropdown then
            local old = activeDropdown
            activeDropdown = nil
            local wasSame = old.Name == key
            old:Destroy()
            if wasSame then return end
        end
        local point = control.AbsolutePosition - window.AbsolutePosition
        local choices = availableOptions()
        local contentHeight = #choices * 29 + 8
        local popupHeight = math.min(contentHeight, 205)
        local popup = frame(window, math.clamp(point.X / scale.Scale, 8, 550),
            math.clamp(point.Y / scale.Scale + controlHeight + 3, 62, 439 - popupHeight),
            280, popupHeight, theme.control, 6)
        popup.Name = key
        popup.ZIndex = 15
        stroke(popup)
        activeDropdown = popup
        local list = new("ScrollingFrame", popup, {
            Position = UDim2.fromOffset(0, 0), Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1, BorderSizePixel = 0,
            CanvasSize = UDim2.fromOffset(0, contentHeight),
            ScrollBarThickness = contentHeight > popupHeight and 4 or 0,
            ScrollBarImageColor3 = theme.muted,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ZIndex = 16,
        })
        for index, option in ipairs(choices) do
            local item = button(list, 4, 4 + (index - 1) * 29, 272, 27, theme.control)
            item.ZIndex = 16
            local caption = text(item, option, 9, 0, 252, 27, 11,
                option == state[key] and theme.accent or theme.text)
            caption.ZIndex = 17
            connect(item.Activated, function()
                if activeDropdown == popup then activeDropdown = nil end
                popup:Destroy()
                if key == "legitConfig" then
                    switchProfile(index)
                else
                    state[key] = option
                    record.refresh()
                end
            end)
        end
    end)
end

local overview = page("Combat")
local function combatCard(module, title, glyph, x, y, height)
    local result = card(overview, title, glyph, x, 306, y, height, true)
    result:SetAttribute("Module", module)
    return result
end

local a = combatCard("Legitbot", "Weapon Configuration", "settings", 0, 38, 101)
dropdown(a, "legitConfig", "Current Config", 30, combatCategories, "General", true)
toggle(a, "legitOverride", "Override General Config", 72, true, true)

local b = combatCard("Legitbot", "General", "sliders", 0, 147, 171)
toggle(b, "legitEnable", "Enable", 31, false, true)
dropdown(b, "legitAimKey", "Aim Key", 58, {"Key: None", "Mouse Button 1", "Mouse Button 2", "Left Alt"}, "Key: None", true, true)
dropdown(b, "legitDisable", "Disable If...", 84, {"None Selected", "Not active", "UI focused", "Input paused"}, "None Selected", true)
toggle(b, "legitVisualize", "Visualize FOV", 128, false, true, 220)
local swatchColors = {theme.accent, Color3.fromRGB(190, 190, 190), Color3.fromRGB(125, 125, 125)}
for i = 1, 2 do
    local swatch = button(b, 247 + (i - 1) * 24, 132, 19, 13, swatchColors[i])
    local key = "legitSwatch" .. i
    local record = registerSetting(b, key, i)
    record.validate = function(value)
        return type(value) == "number" and swatchColors[value] ~= nil
    end
    record.refresh = function()
        animate(swatch, {BackgroundColor3 = swatchColors[state[key]]})
    end
    connect(swatch.Activated, function()
        state[key] = state[key] % #swatchColors + 1
        record.refresh()
    end)
end

local targeting = combatCard("Legitbot", "Targeting", "crosshair", 320, 38, 135)
dropdown(targeting, "legitHitbox", "Hitbox", 30, {"Head", "Torso", "Left arm", "Right arm", "Left leg", "Right leg", "Multiple"}, "Head", true)
slider(targeting, "legitFOV", "FOV", 71, 0, 30, 4, true, function(value)
    return string.format("%.2f", value)
end, 0.1)
slider(targeting, "legitVisibility", "Min. Visibility Time", 102, 0, 500, 0, true, function(value)
    return tostring(value) .. "ms"
end, 10)

local legitStrengthPanel = combatCard("Legitbot", "Legitbot", "activity", 320, 181, 119)
local function percentage(value) return tostring(value) .. "%" end
slider(legitStrengthPanel, "legitStrength", "Strength", 31, 1, 50, 12, true, percentage, 1)
toggle(legitStrengthPanel, "legitTeamCheck", "Team check", 62, true, true)
local legitStatus = text(legitStrengthPanel, "Waiting for fire input", 13, 89, 280, 20, 10, theme.muted)

do
    local general = combatCard("Aimbot", "General", "activity", 0, 38, 174)
    toggle(general, "assistEnable", "Enable", 31, false, true)
    dropdown(general, "assistAimKey", "Aim Key", 58, {"Key: None", "Mouse Button 1", "Mouse Button 2", "Left Alt"}, "Key: None", true, true)
    toggle(general, "assistVisualize", "Visualize FOV", 86, false, true)
    toggle(general, "assistTeamCheck", "Team check", 113, true, true)
    toggle(general, "assistWallCheck", "Wall check", 140, true, true)

    local lock = combatCard("Aimbot", "Target lock", "crosshair", 320, 38, 174)
    dropdown(lock, "assistHitbox", "Hitbox", 31, {"Head", "Torso", "Left arm", "Right arm", "Left leg", "Right leg"}, "Head", true)
    slider(lock, "assistStrength", "Strength", 75, 0, 100, 70, true, percentage, 1)
    slider(lock, "assistSmoothness", "Smoothness", 104, 0, 100, 25, true, percentage, 1)
    slider(lock, "assistFOV", "FOV", 133, 0, 30, 8, true, function(value)
        return string.format("%.1f\194\176", value)
    end, 0.1)
end

local function combatSetting(key)
    return state[key]
end

-- FOV display uses the selected weapon category (or General if override is disabled).
local aimVisualization = (function()
    local overlay = new("ScreenGui", gui.Parent, {
        Name = "MomentumAimVisualization",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 18,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    local circle = new("Frame", overlay, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(0, 0),
        BackgroundTransparency = 0.97,
        BorderSizePixel = 0,
        Active = false,
        Visible = false,
    })
    corner(circle, 1000)
    local border = new("UIStroke", circle, {
        Thickness = 1, Color = theme.accent, Transparency = 0.15,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    })

    connect(RunService.RenderStepped, function()
        local camera = workspace.CurrentCamera
        local assist = combatSetting("assistEnable") or (combatSetting("assistVisualize") and not combatSetting("legitEnable"))
        local visualize = assist and combatSetting("assistVisualize")
            or not assist and combatSetting("legitVisualize")
        circle.Visible = not launching and not unloading and visualize and camera ~= nil
        if not circle.Visible then return end
        local angle = math.clamp(combatSetting(assist and "assistFOV" or "legitFOV"), 0, 30)
        local focal = camera.ViewportSize.Y / (2 * math.tan(math.rad(camera.FieldOfView) / 2))
        local diameter = math.max(1, 2 * focal * math.tan(math.rad(angle)))
        circle.Size = UDim2.fromOffset(diameter, diameter)
        border.Color = assist and theme.accent or swatchColors[combatSetting("legitSwatch1")] or theme.accent
        circle.BackgroundColor3 = assist and theme.accent or swatchColors[combatSetting("legitSwatch2")] or theme.accent
    end)

    return {Destroy = function() overlay:Destroy() end}
end)()

-- Recoil pattern values are taken from the supplied source.
local recoilPatterns = {
        ["AK-47"]={
            [1]={
                {27.330322265625, 30},
                {-54.78006362915039, 30},
                {25.13536834716797, 30},
                {-1.7726364135742188, 30},
                {-29.59009552001953, 30},
                {-4.126701354980469, 30},
                {-25.235916137695312, 30},
                {37.49992370605469, 30},
                {69.7691650390625, 30},
                {4.78570556640625, 30},
                {-27.408447265625, 30},
                {59.96696472167969, 30},
                {49.635902404785156, 30},
                {1.20477294921875, 30},
                {-51.364898681640625, 30},
                {11.842117309570312, 30},
                {-7.553874969482422, 30},
                {-37.31902313232422, 30},
                {-51.28636932373047, 30},
                {59.07225036621094, 30},
                {-46.378028869628906, 30},
                {14.45611572265625, 30},
                {-0.92730712890625, 30},
                {-51.64520263671875, 30},
                {0.8183135986328125, 30},
                {29.341293334960938, 30},
                {37.362586975097656, 30},
                {63.90702819824219, 30},
                {1.143890380859375, 30},
                {-31.303958892822266, 30},
                {-45.17073059082031, 30},
                {-69.65589904785156, 30},
                {-53.747344970703125, 30},
                {3.5745086669921875, 30},
                {-40.746734619140625, 30},
                {-44.47595977783203, 30},
                {-30.86231231689453, 30},
                {56.81465148925781, 30},
                {-63.22976303100586, 30},
                {37.39091491699219, 30},
                {39.38053894042969, 30},
                {17.942054748535156, 30},
                {33.26954650878906, 30},
                {-63.6370735168457, 30},
                {-29.281692504882812, 30},
                {24.107742309570312, 30},
                {-61.91476058959961, 30},
                {-18.061786651611328, 30},
                {-37.358028411865234, 30},
                {22.917861938476562, 30},
                {55.161659240722656, 30},
                {-58.060882568359375, 30},
                {23.647544860839844, 30},
                {61.96636962890625, 30},
                {-15.764320373535156, 30},
                {-31.21487045288086, 30},
                {-38.61358642578125, 30},
                {-62.136436462402344, 30},
                {66.13681030273438, 30},
                {-2.9668960571289062, 30},
                {61.424224853515625, 30},
                {-24.609703063964844, 30},
                {-37.85818862915039, 30},
                {53.074981689453125, 30},
            },
            [2]={
                {27.330322265625, 30},
                {-54.78006362915039, 30},
                {25.13536834716797, 30},
                {-1.7726364135742188, 30},
                {-29.59009552001953, 30},
                {-4.126701354980469, 30},
                {-25.235916137695312, 30},
                {37.49992370605469, 30},
                {69.7691650390625, 30},
                {4.78570556640625, 30},
                {-27.408447265625, 30},
                {59.96696472167969, 30},
                {49.635902404785156, 30},
                {1.20477294921875, 30},
                {-51.364898681640625, 30},
                {11.842117309570312, 30},
                {-7.553874969482422, 30},
                {-37.31902313232422, 30},
                {-51.28636932373047, 30},
                {59.07225036621094, 30},
                {-46.378028869628906, 30},
                {14.45611572265625, 30},
                {-0.92730712890625, 30},
                {-51.64520263671875, 30},
                {0.8183135986328125, 30},
                {29.341293334960938, 30},
                {37.362586975097656, 30},
                {63.90702819824219, 30},
                {1.143890380859375, 30},
                {-31.303958892822266, 30},
                {-45.17073059082031, 30},
                {-69.65589904785156, 30},
                {-53.747344970703125, 30},
                {3.5745086669921875, 30},
                {-40.746734619140625, 30},
                {-44.47595977783203, 30},
                {-30.86231231689453, 30},
                {56.81465148925781, 30},
                {-63.22976303100586, 30},
                {37.39091491699219, 30},
                {39.38053894042969, 30},
                {17.942054748535156, 30},
                {33.26954650878906, 30},
                {-63.6370735168457, 30},
                {-29.281692504882812, 30},
                {24.107742309570312, 30},
                {-61.91476058959961, 30},
                {-18.061786651611328, 30},
                {-37.358028411865234, 30},
                {22.917861938476562, 30},
                {55.161659240722656, 30},
                {-58.060882568359375, 30},
                {23.647544860839844, 30},
                {61.96636962890625, 30},
                {-15.764320373535156, 30},
                {-31.21487045288086, 30},
                {-38.61358642578125, 30},
                {-62.136436462402344, 30},
                {66.13681030273438, 30},
                {-2.9668960571289062, 30},
                {61.424224853515625, 30},
                {-24.609703063964844, 30},
                {-37.85818862915039, 30},
                {53.074981689453125, 30},
            },
        },
        ["AUG A3"]={
            [1]={
                {-36.91069793701172, 24},
                {34.00358581542969, 24},
                {22.8248291015625, 24},
                {14.057754516601562, 24},
                {-27.319156646728516, 24},
                {-10.528961181640625, 24},
                {-25.885971069335938, 24},
                {-5.452384948730469, 24},
                {-33.044403076171875, 24},
                {44.731170654296875, 24},
                {-20.49755096435547, 24},
                {-40.87176513671875, 24},
                {9.745109558105469, 24},
                {41.94203186035156, 24},
                {54.46434020996094, 24},
                {41.419525146484375, 24},
                {-13.932342529296875, 24},
                {31.398338317871094, 24},
                {33.18608856201172, 24},
                {-43.166534423828125, 24},
                {-33.186370849609375, 24},
                {14.810142517089844, 24},
                {22.944229125976562, 24},
                {-46.25732421875, 24},
                {-52.57900619506836, 24},
                {-20.317440032958984, 24},
                {45.420379638671875, 24},
                {-1.2077560424804688, 24},
                {-17.329998016357422, 24},
                {-2.5437088012695312, 24},
                {-56.29804229736328, 24},
                {-22.42181396484375, 24},
                {17.655303955078125, 24},
                {-3.361541748046875, 24},
                {16.599029541015625, 24},
                {-30.750486373901367, 24},
                {6.220085144042969, 24},
                {-34.597999572753906, 24},
                {20.644271850585938, 24},
                {-3.733600616455078, 24},
                {-59.776885986328125, 24},
                {-57.64318084716797, 24},
                {48.65095520019531, 24},
                {48.19947814941406, 24},
                {43.373573303222656, 24},
                {-10.800125122070312, 24},
                {-15.346794128417969, 24},
                {-48.91286849975586, 24},
                {21.038719177246094, 24},
                {-53.57075881958008, 24},
                {-42.304443359375, 24},
                {-25.809791564941406, 24},
                {42.26972198486328, 24},
                {-0.03693389892578125, 24},
                {-55.51611328125, 24},
                {58.655670166015625, 24},
                {6.4973907470703125, 24},
                {12.689765930175781, 24},
                {40.8070068359375, 24},
                {-6.044456481933594, 24},
                {43.9481201171875, 24},
                {20.00861358642578, 24},
                {36.13426208496094, 24},
                {-57.28602600097656, 24},
            },
            [2]={
                {-36.91069793701172, 16},
                {34.00358581542969, 16},
                {22.8248291015625, 16},
                {14.057754516601562, 16},
                {-27.319156646728516, 16},
                {-10.528961181640625, 16},
                {-25.885971069335938, 16},
                {-5.452384948730469, 16},
                {-33.044403076171875, 16},
                {44.731170654296875, 16},
                {-20.49755096435547, 16},
                {-40.87176513671875, 16},
                {9.745109558105469, 16},
                {41.94203186035156, 16},
                {54.46434020996094, 16},
                {41.419525146484375, 16},
                {-13.932342529296875, 16},
                {31.398338317871094, 16},
                {33.18608856201172, 16},
                {-43.166534423828125, 16},
                {-33.186370849609375, 16},
                {14.810142517089844, 16},
                {22.944229125976562, 16},
                {-46.25732421875, 16},
                {-52.57900619506836, 16},
                {-20.317440032958984, 16},
                {45.420379638671875, 16},
                {-1.2077560424804688, 16},
                {-17.329998016357422, 16},
                {-2.5437088012695312, 16},
                {-56.29804229736328, 16},
                {-22.42181396484375, 16},
                {17.655303955078125, 16},
                {-3.361541748046875, 16},
                {16.599029541015625, 16},
                {-30.750486373901367, 16},
                {6.220085144042969, 16},
                {-34.597999572753906, 16},
                {20.644271850585938, 16},
                {-3.733600616455078, 16},
                {-59.776885986328125, 16},
                {-57.64318084716797, 16},
                {48.65095520019531, 16},
                {48.19947814941406, 16},
                {43.373573303222656, 16},
                {-10.800125122070312, 16},
                {-15.346794128417969, 16},
                {-48.91286849975586, 16},
                {21.038719177246094, 16},
                {-53.57075881958008, 16},
                {-42.304443359375, 16},
                {-25.809791564941406, 16},
                {42.26972198486328, 16},
                {-0.03693389892578125, 16},
                {-55.51611328125, 16},
                {58.655670166015625, 16},
                {6.4973907470703125, 16},
                {12.689765930175781, 16},
                {40.8070068359375, 16},
                {-6.044456481933594, 16},
                {43.9481201171875, 16},
                {20.00861358642578, 16},
                {36.13426208496094, 16},
                {-57.28602600097656, 16},
            },
        },
        ["AWP"]={
            [1]={
                {4.2850189208984375, 83.77485656738281},
                {2.5025386810302734, 86.04362487792969},
                {10.831707000732422, 69.78469848632812},
                {-17.70903968811035, 70.59841918945312},
                {-19.52149200439453, 89.65650177001953},
                {14.377239227294922, 91.7375717163086},
                {-10.365065574645996, 84.07032775878906},
                {16.305728912353516, 73.75553131103516},
                {3.8945236206054688, 76.6852035522461},
                {-3.6804752349853516, 64.68156433105469},
                {-8.030914306640625, 72.46215057373047},
                {15.257488250732422, 81.85768127441406},
                {-17.873046875, 65.33036041259766},
                {-8.680304527282715, 79.31605529785156},
                {12.169425964355469, 68.78111267089844},
                {4.180248260498047, 74.7232437133789},
                {-17.290184020996094, 68.7743911743164},
                {15.963546752929688, 64.05176544189453},
                {-7.823662757873535, 63.14607238769531},
                {-8.529473304748535, 73.32999420166016},
                {8.850812911987305, 84.37423706054688},
                {19.45660400390625, 66.45791625976562},
                {12.725135803222656, 85.36959838867188},
                {19.921600341796875, 83.00204467773438},
                {-19.833276748657227, 69.2542495727539},
                {18.572566986083984, 89.25534057617188},
                {-10.884708404541016, 66.5413589477539},
                {12.529605865478516, 66.84040069580078},
                {10.4130859375, 63.36360168457031},
                {-14.156961441040039, 78.93477630615234},
                {11.585136413574219, 74.1362533569336},
                {-17.962759017944336, 63.53432083129883},
                {-11.967351913452148, 65.97004699707031},
                {2.627534866333008, 85.7677001953125},
                {-12.25512981414795, 86.54173278808594},
                {-1.5515670776367188, 85.59650421142578},
                {-10.226052284240723, 75.66537475585938},
                {-7.450283050537109, 86.91152954101562},
                {19.164634704589844, 68.67581176757812},
                {10.739521026611328, 86.81333923339844},
                {-18.126300811767578, 67.30758666992188},
                {-15.283045768737793, 88.9044189453125},
                {8.00946044921875, 64.72725677490234},
                {12.456233978271484, 64.81140899658203},
                {-4.842900276184082, 64.06143188476562},
                {6.929046630859375, 86.3191146850586},
                {10.07094955444336, 74.21232604980469},
                {2.8289241790771484, 78.61178588867188},
                {17.851993560791016, 90.58522033691406},
                {7.180866241455078, 76.21837615966797},
                {19.9947509765625, 71.43632507324219},
                {-15.565450668334961, 81.0713882446289},
                {19.312274932861328, 68.28565216064453},
                {17.429073333740234, 76.95465087890625},
                {-2.1879539489746094, 84.54800415039062},
                {-9.586771011352539, 68.97505187988281},
                {-7.565296173095703, 88.15924835205078},
                {0.9758586883544922, 91.1469955444336},
                {15.412544250488281, 67.8755111694336},
                {-1.5574817657470703, 90.28956604003906},
                {-16.61636734008789, 82.54536437988281},
                {-10.693628311157227, 63.710208892822266},
                {-9.923758506774902, 77.70231628417969},
                {-8.629956245422363, 63.135520935058594},
            },
            [2]={
                {4.2850189208984375, 25.769981384277344},
                {2.5025386810302734, 26.07248306274414},
                {10.831707000732422, 23.904624938964844},
                {-17.70903968811035, 24.01312255859375},
                {-19.52149200439453, 26.55419921875},
                {14.377239227294922, 26.831676483154297},
                {-10.365065574645996, 25.809377670288086},
                {16.305728912353516, 24.434070587158203},
                {3.8945236206054688, 24.82469367980957},
                {-3.6804752349853516, 23.22420883178711},
                {-8.030914306640625, 24.261619567871094},
                {15.257488250732422, 25.51435661315918},
                {-17.873046875, 23.310714721679688},
                {-8.680304527282715, 25.175474166870117},
                {12.169425964355469, 23.770814895629883},
                {4.180248260498047, 24.563098907470703},
                {-17.290184020996094, 23.76991844177246},
                {15.963546752929688, 23.140235900878906},
                {-7.823662757873535, 23.01947593688965},
                {-8.529473304748535, 24.37733268737793},
                {8.850812911987305, 25.849899291992188},
                {19.45660400390625, 23.461055755615234},
                {12.725135803222656, 25.98261260986328},
                {19.921600341796875, 25.66693878173828},
                {-19.833276748657227, 23.833900451660156},
                {18.572566986083984, 26.500713348388672},
                {-10.884708404541016, 23.47218132019043},
                {12.529605865478516, 23.512054443359375},
                {10.4130859375, 23.048480987548828},
                {-14.156961441040039, 25.124637603759766},
                {11.585136413574219, 24.484832763671875},
                {-17.962759017944336, 23.071243286132812},
                {-11.967351913452148, 23.396005630493164},
                {2.627534866333008, 26.035694122314453},
                {-12.25512981414795, 26.138896942138672},
                {-1.5515670776367188, 26.012866973876953},
                {-10.226052284240723, 24.688716888427734},
                {-7.450283050537109, 26.188203811645508},
                {19.164634704589844, 23.75677490234375},
                {10.739521026611328, 26.175111770629883},
                {-18.126300811767578, 23.574344635009766},
                {-15.283045768737793, 26.453922271728516},
                {8.00946044921875, 23.230300903320312},
                {12.456233978271484, 23.24152183532715},
                {-4.842900276184082, 23.141525268554688},
                {6.929046630859375, 26.109214782714844},
                {10.07094955444336, 24.494976043701172},
                {2.8289241790771484, 25.081571578979492},
                {17.851993560791016, 26.678030014038086},
                {7.180866241455078, 24.762449264526367},
                {19.9947509765625, 24.12484359741211},
                {-15.565450668334961, 25.40951919555664},
                {19.312274932861328, 23.704753875732422},
                {17.429073333740234, 24.860620498657227},
                {-2.1879539489746094, 25.87306785583496},
                {-9.586771011352539, 23.796672821044922},
                {-7.565296173095703, 26.35456657409668},
                {0.9758586883544922, 26.752933502197266},
                {15.412544250488281, 23.650068283081055},
                {-1.5574817657470703, 26.638608932495117},
                {-16.61636734008789, 25.606048583984375},
                {-10.693628311157227, 23.094694137573242},
                {-9.923758506774902, 24.960308074951172},
                {-8.629956245422363, 23.018070220947266},
            },
        },
        ["CZ75-Auto"]={
            [1]={
                {52.40028381347656, 29.19816017150879},
                {72.4091796875, 28.38980484008789},
                {-67.13067626953125, 35.67882537841797},
                {-108.61204528808594, 28.287155151367188},
                {-25.341018676757812, 31.70563507080078},
                {96.81126403808594, 30.28744888305664},
                {18.930007934570312, 26.575702667236328},
                {61.585296630859375, 33.46590805053711},
                {-71.47164916992188, 31.99192237854004},
                {69.15669250488281, 35.1629524230957},
                {-2.6861419677734375, 28.378292083740234},
                {-104.68567657470703, 33.95003890991211},
                {-69.55887603759766, 28.116792678833008},
                {-51.56287384033203, 30.588882446289062},
                {-39.322357177734375, 28.042461395263672},
                {-114.61519622802734, 36.218910217285156},
                {-116.0130615234375, 36.800140380859375},
                {108.77287292480469, 34.288787841796875},
                {65.39463806152344, 28.741456985473633},
                {-97.54197692871094, 33.33313751220703},
                {-112.28521728515625, 31.160493850708008},
                {-93.0215072631836, 28.195629119873047},
                {101.05052185058594, 25.91993522644043},
                {62.90486145019531, 27.664390563964844},
                {-12.138648986816406, 33.59774398803711},
                {42.17637634277344, 35.46867370605469},
                {58.672271728515625, 28.03590965270996},
                {-23.2978515625, 32.1380615234375},
                {-35.347679138183594, 29.800033569335938},
                {-7.797515869140625, 29.137928009033203},
                {49.473358154296875, 31.13764190673828},
                {-44.86558532714844, 35.27137756347656},
                {56.93946838378906, 36.07596969604492},
                {113.03384399414062, 27.00987434387207},
                {64.67671203613281, 28.991689682006836},
                {-6.8241424560546875, 28.241125106811523},
                {76.73898315429688, 29.701814651489258},
                {-101.409423828125, 26.986553192138672},
                {-73.18917083740234, 25.525510787963867},
                {-101.68887329101562, 35.60472869873047},
                {-110.75619506835938, 31.973968505859375},
                {-41.06427001953125, 25.853422164916992},
                {29.2894287109375, 30.358985900878906},
                {91.79934692382812, 32.36098098754883},
                {51.40199279785156, 36.70243453979492},
                {7.235481262207031, 27.816307067871094},
                {46.49269104003906, 25.923805236816406},
                {-104.36773681640625, 29.25183868408203},
                {-88.48490905761719, 30.827409744262695},
                {-50.76789093017578, 33.41918182373047},
                {-115.98233032226562, 30.34146499633789},
                {-86.69606018066406, 25.636436462402344},
                {40.50968933105469, 28.336994171142578},
                {-55.99040222167969, 26.58307456970215},
                {-94.20231628417969, 32.20585632324219},
                {26.19732666015625, 36.16977310180664},
                {107.34141540527344, 36.948814392089844},
                {87.50425720214844, 32.33362579345703},
                {-72.18292999267578, 29.941926956176758},
                {-83.43582153320312, 34.75920486450195},
                {9.232223510742188, 30.410629272460938},
                {14.017120361328125, 28.773860931396484},
                {-95.40931701660156, 31.96490478515625},
                {-33.57740020751953, 30.582712173461914},
            },
            [2]={
                {78.60043334960938, 23.396320343017578},
                {108.61376953125, 21.779611587524414},
                {-100.6960220336914, 36.35764694213867},
                {-162.91807556152344, 21.574310302734375},
                {-38.01152038574219, 28.411270141601562},
                {145.21688842773438, 25.57489776611328},
                {28.395004272460938, 18.151405334472656},
                {92.3779296875, 31.93181610107422},
                {-107.20747375488281, 28.983844757080078},
                {103.73504638671875, 35.325904846191406},
                {-4.0292205810546875, 21.75658416748047},
                {-157.0285186767578, 32.90007781982422},
                {-104.33831787109375, 21.23358726501465},
                {-77.34430694580078, 26.177762985229492},
                {-58.98353576660156, 21.084922790527344},
                {-171.92279052734375, 37.43781661987305},
                {-174.01959228515625, 38.600276947021484},
                {163.1593017578125, 33.577571868896484},
                {98.09197998046875, 22.482913970947266},
                {-146.31297302246094, 31.666275024414062},
                {-168.42782592773438, 27.320987701416016},
                {-139.53225708007812, 21.391260147094727},
                {151.57577514648438, 16.83987045288086},
                {94.3572998046875, 20.328781127929688},
                {-18.207977294921875, 32.19548797607422},
                {63.264556884765625, 35.93735122680664},
                {88.00839233398438, 21.071819305419922},
                {-34.94677734375, 29.276123046875},
                {-53.021522521972656, 24.600067138671875},
                {-11.696273803710938, 23.275854110717773},
                {74.21002197265625, 27.27528190612793},
                {-67.29837036132812, 35.542755126953125},
                {85.40921020507812, 37.151939392089844},
                {169.55075073242188, 19.01974868774414},
                {97.01507568359375, 22.983379364013672},
                {-10.2362060546875, 21.482250213623047},
                {115.10848999023438, 24.403629302978516},
                {-152.1141357421875, 18.973106384277344},
                {-109.78375244140625, 16.051021575927734},
                {-152.53330993652344, 36.20945739746094},
                {-166.13429260253906, 28.947935104370117},
                {-61.596405029296875, 16.706844329833984},
                {43.93412780761719, 25.717971801757812},
                {137.69900512695312, 29.72196388244629},
                {77.10299682617188, 38.404869079589844},
                {10.853225708007812, 20.632612228393555},
                {69.73904418945312, 16.84760856628418},
                {-156.55160522460938, 23.503679275512695},
                {-132.7273712158203, 26.65481948852539},
                {-76.15184020996094, 31.838359832763672},
                {-173.97349548339844, 25.68292999267578},
                {-130.04409790039062, 16.272872924804688},
                {60.76454162597656, 21.673986434936523},
                {-83.98561096191406, 18.166149139404297},
                {-141.303466796875, 29.411712646484375},
                {39.295989990234375, 37.33954620361328},
                {161.01211547851562, 38.89762878417969},
                {131.25637817382812, 29.667255401611328},
                {-108.2743911743164, 24.883853912353516},
                {-125.15373229980469, 34.518409729003906},
                {13.84832763671875, 25.821260452270508},
                {21.025680541992188, 22.54772186279297},
                {-143.11398315429688, 28.929811477661133},
                {-50.36610412597656, 26.165424346923828},
            },
        },
        ["Desert Eagle"]={
            [1]={
                {-58.39164733886719, 44.28738021850586},
                {-36.65523910522461, 63.93601989746094},
                {42.14453125, 45.05007553100586},
                {12.798332214355469, 37.88584899902344},
                {15.373931884765625, 43.79008102416992},
                {-14.47391128540039, 65.73416137695312},
                {27.986083984375, 48.08827590942383},
                {12.77850341796875, 50.10993957519531},
                {43.567787170410156, 61.669857025146484},
                {-1.6372566223144531, 48.75971603393555},
                {3.7349166870117188, 67.76788330078125},
                {-36.931121826171875, 54.402652740478516},
                {-52.73612976074219, 71.86090850830078},
                {-54.78351593017578, 45.715599060058594},
                {-12.374385833740234, 59.391510009765625},
                {-47.82366943359375, 67.83319854736328},
                {22.62181854248047, 43.953857421875},
                {44.86756896972656, 68.56975555419922},
                {-32.23139953613281, 38.77190017700195},
                {51.07550048828125, 59.032745361328125},
                {-56.626102447509766, 55.730499267578125},
                {9.154670715332031, 57.43085479736328},
                {-58.31904602050781, 47.125221252441406},
                {-15.446407318115234, 51.26589584350586},
                {-32.261356353759766, 66.59603881835938},
                {-27.858154296875, 45.49419021606445},
                {58.07984161376953, 62.091068267822266},
                {22.867279052734375, 54.24936294555664},
                {9.315704345703125, 52.527862548828125},
                {26.034133911132812, 39.05878448486328},
                {-30.991533279418945, 50.542144775390625},
                {-34.589271545410156, 46.09757614135742},
                {-12.966911315917969, 58.84437561035156},
                {17.562545776367188, 56.51861572265625},
                {-15.355354309082031, 63.96564483642578},
                {25.74549102783203, 72.41575622558594},
                {-24.004432678222656, 53.935977935791016},
                {-40.14715576171875, 46.47016525268555},
                {1.0616035461425781, 39.578956604003906},
                {38.5015869140625, 39.35271453857422},
                {-37.40483474731445, 47.38533401489258},
                {-44.12425231933594, 46.09233093261719},
                {-23.762664794921875, 50.011112213134766},
                {34.81116485595703, 63.06495666503906},
                {-48.65460205078125, 56.536598205566406},
                {-49.19171905517578, 47.798179626464844},
                {-50.67743682861328, 40.359859466552734},
                {21.287376403808594, 72.58887481689453},
                {-16.210159301757812, 62.296241760253906},
                {-57.89826965332031, 49.8206672668457},
                {1.5584220886230469, 49.26529312133789},
                {-16.128448486328125, 37.645084381103516},
                {-3.9589385986328125, 42.559932708740234},
                {-14.111419677734375, 43.69941711425781},
                {-20.928409576416016, 59.91347885131836},
                {-52.78093719482422, 45.63929748535156},
                {-17.777545928955078, 51.845367431640625},
                {10.4776611328125, 57.03291320800781},
                {22.13072967529297, 64.09504699707031},
                {-37.9102668762207, 58.304622650146484},
                {54.882415771484375, 72.06808471679688},
                {14.815353393554688, 62.12537384033203},
                {32.32201385498047, 67.81144714355469},
                {-23.492462158203125, 58.13835906982422},
            },
            [2]={
                {-58.39164733886719, 44.28738021850586},
                {-36.65523910522461, 63.93601989746094},
                {42.14453125, 45.05007553100586},
                {12.798332214355469, 37.88584899902344},
                {15.373931884765625, 43.79008102416992},
                {-14.47391128540039, 65.73416137695312},
                {27.986083984375, 48.08827590942383},
                {12.77850341796875, 50.10993957519531},
                {43.567787170410156, 61.669857025146484},
                {-1.6372566223144531, 48.75971603393555},
                {3.7349166870117188, 67.76788330078125},
                {-36.931121826171875, 54.402652740478516},
                {-52.73612976074219, 71.86090850830078},
                {-54.78351593017578, 45.715599060058594},
                {-12.374385833740234, 59.391510009765625},
                {-47.82366943359375, 67.83319854736328},
                {22.62181854248047, 43.953857421875},
                {44.86756896972656, 68.56975555419922},
                {-32.23139953613281, 38.77190017700195},
                {51.07550048828125, 59.032745361328125},
                {-56.626102447509766, 55.730499267578125},
                {9.154670715332031, 57.43085479736328},
                {-58.31904602050781, 47.125221252441406},
                {-15.446407318115234, 51.26589584350586},
                {-32.261356353759766, 66.59603881835938},
                {-27.858154296875, 45.49419021606445},
                {58.07984161376953, 62.091068267822266},
                {22.867279052734375, 54.24936294555664},
                {9.315704345703125, 52.527862548828125},
                {26.034133911132812, 39.05878448486328},
                {-30.991533279418945, 50.542144775390625},
                {-34.589271545410156, 46.09757614135742},
                {-12.966911315917969, 58.84437561035156},
                {17.562545776367188, 56.51861572265625},
                {-15.355354309082031, 63.96564483642578},
                {25.74549102783203, 72.41575622558594},
                {-24.004432678222656, 53.935977935791016},
                {-40.14715576171875, 46.47016525268555},
                {1.0616035461425781, 39.578956604003906},
                {38.5015869140625, 39.35271453857422},
                {-37.40483474731445, 47.38533401489258},
                {-44.12425231933594, 46.09233093261719},
                {-23.762664794921875, 50.011112213134766},
                {34.81116485595703, 63.06495666503906},
                {-48.65460205078125, 56.536598205566406},
                {-49.19171905517578, 47.798179626464844},
                {-50.67743682861328, 40.359859466552734},
                {21.287376403808594, 72.58887481689453},
                {-16.210159301757812, 62.296241760253906},
                {-57.89826965332031, 49.8206672668457},
                {1.5584220886230469, 49.26529312133789},
                {-16.128448486328125, 37.645084381103516},
                {-3.9589385986328125, 42.559932708740234},
                {-14.111419677734375, 43.69941711425781},
                {-20.928409576416016, 59.91347885131836},
                {-52.78093719482422, 45.63929748535156},
                {-17.777545928955078, 51.845367431640625},
                {10.4776611328125, 57.03291320800781},
                {22.13072967529297, 64.09504699707031},
                {-37.9102668762207, 58.304622650146484},
                {54.882415771484375, 72.06808471679688},
                {14.815353393554688, 62.12537384033203},
                {32.32201385498047, 67.81144714355469},
                {-23.492462158203125, 58.13835906982422},
            },
        },
        ["Dual Berettas"]={
            [1]={
                {-12.209964752197266, 29.966800689697266},
                {-19.928136825561523, 29.51015281677246},
                {-19.3541202545166, 28.43499755859375},
                {13.545181274414062, 25.006013870239258},
                {14.817951202392578, 28.659393310546875},
                {-16.378084182739258, 28.68613052368164},
                {-3.550840377807617, 30.46889305114746},
                {18.46117401123047, 29.892824172973633},
                {2.9342803955078125, 24.58506965637207},
                {-4.692789077758789, 24.691768646240234},
                {15.144027709960938, 26.394777297973633},
                {1.4687347412109375, 23.26622772216797},
                {14.05203628540039, 25.611831665039062},
                {-6.217145919799805, 24.53761863708496},
                {19.756282806396484, 27.460933685302734},
                {-3.754650115966797, 28.132619857788086},
                {13.835205078125, 27.394506454467773},
                {14.734771728515625, 23.78261947631836},
                {0.04572105407714844, 25.49295997619629},
                {-11.577627182006836, 30.466175079345703},
                {5.027467727661133, 30.682083129882812},
                {16.654552459716797, 28.410768508911133},
                {13.743228912353516, 23.489593505859375},
                {15.607902526855469, 27.766908645629883},
                {8.319623947143555, 26.627315521240234},
                {18.06255340576172, 29.066770553588867},
                {-18.96604347229004, 26.066741943359375},
                {7.343273162841797, 29.034378051757812},
                {19.50149917602539, 26.9882755279541},
                {-4.10673713684082, 27.183422088623047},
                {-11.484322547912598, 27.274255752563477},
                {-12.590747833251953, 26.034648895263672},
                {-6.482304573059082, 25.460247039794922},
                {-17.007118225097656, 27.20275115966797},
                {11.902074813842773, 24.425132751464844},
                {-9.464332580566406, 27.599308013916016},
                {-14.745335578918457, 26.33837127685547},
                {7.180118560791016, 29.760488510131836},
                {-12.688068389892578, 27.21077537536621},
                {7.657920837402344, 30.994272232055664},
                {-18.96652603149414, 27.335586547851562},
                {11.899240493774414, 24.337312698364258},
                {12.618362426757812, 26.799789428710938},
                {-10.393674850463867, 28.063066482543945},
                {-6.011165618896484, 28.37677574157715},
                {-19.239912033081055, 28.669389724731445},
                {7.393339157104492, 24.21307373046875},
                {-12.609809875488281, 24.298648834228516},
                {7.898231506347656, 28.4405460357666},
                {16.281944274902344, 27.220504760742188},
                {-3.1625289916992188, 24.385147094726562},
                {-14.44076156616211, 29.132537841796875},
                {17.598682403564453, 24.465097427368164},
                {4.704103469848633, 28.471054077148438},
                {-17.39900016784668, 30.194950103759766},
                {-8.203287124633789, 26.934978485107422},
                {2.854595184326172, 24.944515228271484},
                {17.163909912109375, 29.999387741088867},
                {-5.213743209838867, 28.78908920288086},
                {-2.3071556091308594, 30.726390838623047},
                {1.4518203735351562, 28.43358612060547},
                {19.236942291259766, 30.96511459350586},
                {-2.4811573028564453, 30.05598258972168},
                {19.27501678466797, 30.83664321899414},
            },
            [2]={
                {-12.209964752197266, 29.966800689697266},
                {-19.928136825561523, 29.51015281677246},
                {-19.3541202545166, 28.43499755859375},
                {13.545181274414062, 25.006013870239258},
                {14.817951202392578, 28.659393310546875},
                {-16.378084182739258, 28.68613052368164},
                {-3.550840377807617, 30.46889305114746},
                {18.46117401123047, 29.892824172973633},
                {2.9342803955078125, 24.58506965637207},
                {-4.692789077758789, 24.691768646240234},
                {15.144027709960938, 26.394777297973633},
                {1.4687347412109375, 23.26622772216797},
                {14.05203628540039, 25.611831665039062},
                {-6.217145919799805, 24.53761863708496},
                {19.756282806396484, 27.460933685302734},
                {-3.754650115966797, 28.132619857788086},
                {13.835205078125, 27.394506454467773},
                {14.734771728515625, 23.78261947631836},
                {0.04572105407714844, 25.49295997619629},
                {-11.577627182006836, 30.466175079345703},
                {5.027467727661133, 30.682083129882812},
                {16.654552459716797, 28.410768508911133},
                {13.743228912353516, 23.489593505859375},
                {15.607902526855469, 27.766908645629883},
                {8.319623947143555, 26.627315521240234},
                {18.06255340576172, 29.066770553588867},
                {-18.96604347229004, 26.066741943359375},
                {7.343273162841797, 29.034378051757812},
                {19.50149917602539, 26.9882755279541},
                {-4.10673713684082, 27.183422088623047},
                {-11.484322547912598, 27.274255752563477},
                {-12.590747833251953, 26.034648895263672},
                {-6.482304573059082, 25.460247039794922},
                {-17.007118225097656, 27.20275115966797},
                {11.902074813842773, 24.425132751464844},
                {-9.464332580566406, 27.599308013916016},
                {-14.745335578918457, 26.33837127685547},
                {7.180118560791016, 29.760488510131836},
                {-12.688068389892578, 27.21077537536621},
                {7.657920837402344, 30.994272232055664},
                {-18.96652603149414, 27.335586547851562},
                {11.899240493774414, 24.337312698364258},
                {12.618362426757812, 26.799789428710938},
                {-10.393674850463867, 28.063066482543945},
                {-6.011165618896484, 28.37677574157715},
                {-19.239912033081055, 28.669389724731445},
                {7.393339157104492, 24.21307373046875},
                {-12.609809875488281, 24.298648834228516},
                {7.898231506347656, 28.4405460357666},
                {16.281944274902344, 27.220504760742188},
                {-3.1625289916992188, 24.385147094726562},
                {-14.44076156616211, 29.132537841796875},
                {17.598682403564453, 24.465097427368164},
                {4.704103469848633, 28.471054077148438},
                {-17.39900016784668, 30.194950103759766},
                {-8.203287124633789, 26.934978485107422},
                {2.854595184326172, 24.944515228271484},
                {17.163909912109375, 29.999387741088867},
                {-5.213743209838867, 28.78908920288086},
                {-2.3071556091308594, 30.726390838623047},
                {1.4518203735351562, 28.43358612060547},
                {19.236942291259766, 30.96511459350586},
                {-2.4811573028564453, 30.05598258972168},
                {19.27501678466797, 30.83664321899414},
            },
        },
        ["Famas F1"]={
            [1]={
                {42.08824920654297, 19.67981719970703},
                {-27.009159088134766, 20.14585304260254},
                {59.42182159423828, 20.52297592163086},
                {-22.708736419677734, 20.28453254699707},
                {-1.2027359008789062, 20.341405868530273},
                {-50.60041809082031, 19.505369186401367},
                {-33.81005096435547, 20.372852325439453},
                {38.710052490234375, 19.843528747558594},
                {50.983978271484375, 20.005632400512695},
                {22.227676391601562, 19.312549591064453},
                {32.70155334472656, 19.524869918823242},
                {-19.63372039794922, 20.94611930847168},
                {-56.071189880371094, 20.748653411865234},
                {10.798881530761719, 19.24097442626953},
                {-55.44295120239258, 20.67637825012207},
                {1.7762451171875, 20.105222702026367},
                {-57.41761016845703, 20.628299713134766},
                {2.0660324096679688, 20.728662490844727},
                {-6.742835998535156, 19.997909545898438},
                {51.49513244628906, 20.67008399963379},
                {-38.28235626220703, 19.13895606994629},
                {-40.1130256652832, 19.70455551147461},
                {-42.89801788330078, 20.249483108520508},
                {-54.38808822631836, 19.3192138671875},
                {19.72789764404297, 20.480701446533203},
                {54.24543762207031, 19.67323112487793},
                {-54.93267822265625, 20.999229431152344},
                {26.44853973388672, 20.761337280273438},
                {40.18925476074219, 20.209775924682617},
                {-9.128341674804688, 19.556533813476562},
                {-55.62295150756836, 19.887807846069336},
                {-2.6776046752929688, 19.95922088623047},
                {45.43354797363281, 20.752742767333984},
                {21.428375244140625, 20.793643951416016},
                {26.654525756835938, 19.654712677001953},
                {-26.739261627197266, 20.190847396850586},
                {-41.006622314453125, 20.039077758789062},
                {28.430641174316406, 19.555513381958008},
                {11.96484375, 19.551637649536133},
                {-3.77447509765625, 19.431591033935547},
                {16.047996520996094, 20.174026489257812},
                {-46.860740661621094, 19.525753021240234},
                {54.366058349609375, 19.779827117919922},
                {-32.274818420410156, 19.34993553161621},
                {22.94689178466797, 19.050464630126953},
                {-37.37956237792969, 19.62021827697754},
                {30.066665649414062, 20.421316146850586},
                {44.286766052246094, 19.89742088317871},
                {50.327674865722656, 20.629512786865234},
                {-38.8719596862793, 20.277191162109375},
                {-59.25849914550781, 19.462013244628906},
                {58.298126220703125, 20.386960983276367},
                {-43.67936706542969, 19.79769515991211},
                {-23.436763763427734, 20.452131271362305},
                {-43.73200225830078, 20.125402450561523},
                {42.38264465332031, 20.682065963745117},
                {-48.5316047668457, 20.08394432067871},
                {37.46073913574219, 19.620731353759766},
                {57.65101623535156, 19.41869354248047},
                {2.557689666748047, 19.806941986083984},
                {-21.023521423339844, 19.518783569335938},
                {50.312477111816406, 20.400381088256836},
                {-0.2565879821777344, 20.69330406188965},
                {-3.268505096435547, 19.01810073852539},
            },
            [2]={
                {35.07353973388672, 19.67981719970703},
                {-22.507631301879883, 20.14585304260254},
                {49.5181884765625, 20.52297592163086},
                {-18.923946380615234, 20.28453254699707},
                {-1.0022773742675781, 20.341405868530273},
                {-42.167015075683594, 19.505369186401367},
                {-28.1750431060791, 20.372852325439453},
                {32.25837707519531, 19.843528747558594},
                {42.48664855957031, 20.005632400512695},
                {18.52306365966797, 19.312549591064453},
                {27.25128936767578, 19.524869918823242},
                {-16.361434936523438, 20.94611930847168},
                {-46.72599411010742, 20.748653411865234},
                {8.999069213867188, 19.24097442626953},
                {-46.202457427978516, 20.67637825012207},
                {1.4802055358886719, 20.105222702026367},
                {-47.84800720214844, 20.628299713134766},
                {1.7216911315917969, 20.728662490844727},
                {-5.619029998779297, 19.997909545898438},
                {42.91260528564453, 20.67008399963379},
                {-31.90196418762207, 19.13895606994629},
                {-33.427520751953125, 19.70455551147461},
                {-35.748348236083984, 20.249483108520508},
                {-45.32340621948242, 19.3192138671875},
                {16.439910888671875, 20.480701446533203},
                {45.20452880859375, 19.67323112487793},
                {-45.7772331237793, 20.999229431152344},
                {22.040451049804688, 20.761337280273438},
                {33.49104309082031, 20.209775924682617},
                {-7.6069488525390625, 19.556533813476562},
                {-46.35245895385742, 19.887807846069336},
                {-2.231334686279297, 19.95922088623047},
                {37.861289978027344, 20.752742767333984},
                {17.856979370117188, 20.793643951416016},
                {22.21210479736328, 19.654712677001953},
                {-22.282716751098633, 20.190847396850586},
                {-34.172183990478516, 20.039077758789062},
                {23.69219970703125, 19.555513381958008},
                {9.970699310302734, 19.551637649536133},
                {-3.145397186279297, 19.431591033935547},
                {13.373332977294922, 20.174026489257812},
                {-39.05061721801758, 19.525753021240234},
                {45.30504608154297, 19.779827117919922},
                {-26.89568328857422, 19.34993553161621},
                {19.122406005859375, 19.050464630126953},
                {-31.149635314941406, 19.62021827697754},
                {25.05554962158203, 20.421316146850586},
                {36.9056396484375, 19.89742088317871},
                {41.939727783203125, 20.629512786865234},
                {-32.3932991027832, 20.277191162109375},
                {-49.382083892822266, 19.462013244628906},
                {48.58177185058594, 20.386960983276367},
                {-36.399471282958984, 19.79769515991211},
                {-19.530635833740234, 20.452131271362305},
                {-36.443336486816406, 20.125402450561523},
                {35.318870544433594, 20.682065963745117},
                {-40.4430046081543, 20.08394432067871},
                {31.21728515625, 19.620731353759766},
                {48.042510986328125, 19.41869354248047},
                {2.13140869140625, 19.806941986083984},
                {-17.519603729248047, 19.518783569335938},
                {41.92706298828125, 20.400381088256836},
                {-0.2138214111328125, 20.69330406188965},
                {-2.7237548828125, 19.01810073852539},
            },
        },
        ["Five-seveN"]={
            [1]={
                {-1.1987829208374023, 28.055862426757812},
                {-0.2212696075439453, 28.776865005493164},
                {0.29715633392333984, 24.446645736694336},
                {-2.191716432571411, 25.093050003051758},
                {-1.305072546005249, 24.86095428466797},
                {0.6137819290161133, 28.51612091064453},
                {4.306326866149902, 22.144512176513672},
                {3.1861343383789062, 23.52193832397461},
                {0.6071286201477051, 26.718366622924805},
                {4.185024261474609, 21.02399253845215},
                {-1.8123040199279785, 27.271045684814453},
                {-2.214045763015747, 22.630258560180664},
                {4.102936744689941, 24.20404052734375},
                {4.017148971557617, 21.978906631469727},
                {-0.6344914436340332, 21.51654815673828},
                {-3.898050308227539, 24.797805786132812},
                {-1.4760427474975586, 21.486156463623047},
                {-4.531553268432617, 28.378849029541016},
                {2.6091556549072266, 23.825817108154297},
                {4.4704132080078125, 25.586185455322266},
                {-4.279502868652344, 25.053274154663086},
                {4.701351165771484, 21.667993545532227},
                {1.4654641151428223, 21.826751708984375},
                {-0.7843117713928223, 26.71405029296875},
                {2.141310691833496, 28.821834564208984},
                {-4.919672012329102, 23.299213409423828},
                {2.056887626647949, 26.55736541748047},
                {-2.290426731109619, 28.448768615722656},
                {4.375850677490234, 26.439619064331055},
                {-2.301063060760498, 27.48787498474121},
                {1.100393295288086, 28.22987937927246},
                {-1.7564260959625244, 23.872901916503906},
                {2.8013205528259277, 28.935636520385742},
                {-1.6946136951446533, 23.609516143798828},
                {3.3901052474975586, 23.922964096069336},
                {-2.3308191299438477, 24.02880096435547},
                {2.0799808502197266, 28.839500427246094},
                {-3.24011492729187, 23.449369430541992},
                {-3.490943670272827, 24.239776611328125},
                {0.8545112609863281, 28.666637420654297},
                {-3.2030205726623535, 27.11902618408203},
                {-4.074685573577881, 21.06118392944336},
                {-1.3704702854156494, 21.104833602905273},
                {-0.24588394165039062, 23.45895004272461},
                {-1.884803295135498, 26.628742218017578},
                {1.7683048248291016, 22.467187881469727},
                {-0.9161548614501953, 25.77181053161621},
                {-0.5500164031982422, 22.762256622314453},
                {4.873213768005371, 24.918731689453125},
                {0.9479403495788574, 21.192081451416016},
                {-0.42179155349731445, 25.328859329223633},
                {1.8559021949768066, 21.3116512298584},
                {-4.629953384399414, 28.95718002319336},
                {0.8716201782226562, 28.391149520874023},
                {-2.868638277053833, 28.442975997924805},
                {1.9025869369506836, 21.94057846069336},
                {-4.522462844848633, 21.3197021484375},
                {2.283355712890625, 26.520994186401367},
                {1.4685955047607422, 25.33107566833496},
                {0.22231817245483398, 25.04688835144043},
                {-1.4132497310638428, 22.94036102294922},
                {-1.0911602973937988, 27.545331954956055},
                {-0.2692251205444336, 24.456806182861328},
                {1.7353034019470215, 22.20425796508789},
            },
            [2]={
                {-1.1987829208374023, 28.055862426757812},
                {-0.2212696075439453, 28.776865005493164},
                {0.29715633392333984, 24.446645736694336},
                {-2.191716432571411, 25.093050003051758},
                {-1.305072546005249, 24.86095428466797},
                {0.6137819290161133, 28.51612091064453},
                {4.306326866149902, 22.144512176513672},
                {3.1861343383789062, 23.52193832397461},
                {0.6071286201477051, 26.718366622924805},
                {4.185024261474609, 21.02399253845215},
                {-1.8123040199279785, 27.271045684814453},
                {-2.214045763015747, 22.630258560180664},
                {4.102936744689941, 24.20404052734375},
                {4.017148971557617, 21.978906631469727},
                {-0.6344914436340332, 21.51654815673828},
                {-3.898050308227539, 24.797805786132812},
                {-1.4760427474975586, 21.486156463623047},
                {-4.531553268432617, 28.378849029541016},
                {2.6091556549072266, 23.825817108154297},
                {4.4704132080078125, 25.586185455322266},
                {-4.279502868652344, 25.053274154663086},
                {4.701351165771484, 21.667993545532227},
                {1.4654641151428223, 21.826751708984375},
                {-0.7843117713928223, 26.71405029296875},
                {2.141310691833496, 28.821834564208984},
                {-4.919672012329102, 23.299213409423828},
                {2.056887626647949, 26.55736541748047},
                {-2.290426731109619, 28.448768615722656},
                {4.375850677490234, 26.439619064331055},
                {-2.301063060760498, 27.48787498474121},
                {1.100393295288086, 28.22987937927246},
                {-1.7564260959625244, 23.872901916503906},
                {2.8013205528259277, 28.935636520385742},
                {-1.6946136951446533, 23.609516143798828},
                {3.3901052474975586, 23.922964096069336},
                {-2.3308191299438477, 24.02880096435547},
                {2.0799808502197266, 28.839500427246094},
                {-3.24011492729187, 23.449369430541992},
                {-3.490943670272827, 24.239776611328125},
                {0.8545112609863281, 28.666637420654297},
                {-3.2030205726623535, 27.11902618408203},
                {-4.074685573577881, 21.06118392944336},
                {-1.3704702854156494, 21.104833602905273},
                {-0.24588394165039062, 23.45895004272461},
                {-1.884803295135498, 26.628742218017578},
                {1.7683048248291016, 22.467187881469727},
                {-0.9161548614501953, 25.77181053161621},
                {-0.5500164031982422, 22.762256622314453},
                {4.873213768005371, 24.918731689453125},
                {0.9479403495788574, 21.192081451416016},
                {-0.42179155349731445, 25.328859329223633},
                {1.8559021949768066, 21.3116512298584},
                {-4.629953384399414, 28.95718002319336},
                {0.8716201782226562, 28.391149520874023},
                {-2.868638277053833, 28.442975997924805},
                {1.9025869369506836, 21.94057846069336},
                {-4.522462844848633, 21.3197021484375},
                {2.283355712890625, 26.520994186401367},
                {1.4685955047607422, 25.33107566833496},
                {0.22231817245483398, 25.04688835144043},
                {-1.4132497310638428, 22.94036102294922},
                {-1.0911602973937988, 27.545331954956055},
                {-0.2692251205444336, 24.456806182861328},
                {1.7353034019470215, 22.20425796508789},
            },
        },
        ["G3SG1"]={
            [1]={
                {-23.193925857543945, 33.634307861328125},
                {17.707908630371094, 33.44464874267578},
                {16.808013916015625, 28.187057495117188},
                {19.138256072998047, 33.861454010009766},
                {-6.18565559387207, 29.2665958404541},
                {-0.84283447265625, 27.274890899658203},
                {14.22024917602539, 31.886232376098633},
                {24.826786041259766, 30.940269470214844},
                {-19.7685546875, 28.862098693847656},
                {12.52587890625, 27.898826599121094},
                {-3.351930618286133, 29.087039947509766},
                {-18.460786819458008, 30.549407958984375},
                {29.89687728881836, 27.677488327026367},
                {8.232257843017578, 26.941118240356445},
                {-23.162395477294922, 31.865501403808594},
                {23.820064544677734, 31.63884735107422},
                {-8.525503158569336, 30.767230987548828},
                {15.71346664428711, 33.11509704589844},
                {25.401782989501953, 33.17879867553711},
                {19.70754623413086, 32.566410064697266},
                {-13.344940185546875, 33.44919204711914},
                {24.70709228515625, 30.569677352905273},
                {-0.4628257751464844, 26.01302146911621},
                {2.9378433227539062, 29.511924743652344},
                {-13.755840301513672, 29.421226501464844},
                {-10.450996398925781, 27.66638946533203},
                {20.995319366455078, 30.092571258544922},
                {-0.3189411163330078, 29.076337814331055},
                {-14.397082328796387, 29.342126846313477},
                {-6.454547882080078, 30.09348487854004},
                {-28.498424530029297, 26.022192001342773},
                {-1.6405754089355469, 30.93199920654297},
                {11.103034973144531, 27.5622615814209},
                {-20.15770721435547, 26.8337459564209},
                {11.240486145019531, 26.41666030883789},
                {26.767593383789062, 28.618131637573242},
                {-1.6005325317382812, 29.39975357055664},
                {14.458698272705078, 27.182327270507812},
                {19.754104614257812, 28.878528594970703},
                {-2.8767127990722656, 32.28995895385742},
                {-8.021236419677734, 30.365713119506836},
                {7.322971343994141, 29.656597137451172},
                {19.11288833618164, 33.778446197509766},
                {21.28166961669922, 33.91909408569336},
                {7.945804595947266, 31.115360260009766},
                {28.3475341796875, 27.878726959228516},
                {-8.118864059448242, 29.0585880279541},
                {7.3297576904296875, 31.463350296020508},
                {2.6040191650390625, 31.696523666381836},
                {27.748977661132812, 33.492828369140625},
                {-10.731117248535156, 29.949867248535156},
                {-19.404441833496094, 30.573488235473633},
                {2.112995147705078, 29.336503982543945},
                {29.556331634521484, 32.16944122314453},
                {8.74395751953125, 26.933788299560547},
                {-10.44906234741211, 28.93745231628418},
                {12.153671264648438, 30.620206832885742},
                {11.330615997314453, 28.7065486907959},
                {-3.991802215576172, 30.365795135498047},
                {-6.343622207641602, 33.569271087646484},
                {-1.3906059265136719, 27.74970817565918},
                {-8.971006393432617, 28.634777069091797},
                {12.434806823730469, 27.4554443359375},
                {25.01525115966797, 33.7464714050293},
            },
            [2]={
                {-23.193925857543945, 33.634307861328125},
                {17.707908630371094, 33.44464874267578},
                {16.808013916015625, 28.187057495117188},
                {19.138256072998047, 33.861454010009766},
                {-6.18565559387207, 29.2665958404541},
                {-0.84283447265625, 27.274890899658203},
                {14.22024917602539, 31.886232376098633},
                {24.826786041259766, 30.940269470214844},
                {-19.7685546875, 28.862098693847656},
                {12.52587890625, 27.898826599121094},
                {-3.351930618286133, 29.087039947509766},
                {-18.460786819458008, 30.549407958984375},
                {29.89687728881836, 27.677488327026367},
                {8.232257843017578, 26.941118240356445},
                {-23.162395477294922, 31.865501403808594},
                {23.820064544677734, 31.63884735107422},
                {-8.525503158569336, 30.767230987548828},
                {15.71346664428711, 33.11509704589844},
                {25.401782989501953, 33.17879867553711},
                {19.70754623413086, 32.566410064697266},
                {-13.344940185546875, 33.44919204711914},
                {24.70709228515625, 30.569677352905273},
                {-0.4628257751464844, 26.01302146911621},
                {2.9378433227539062, 29.511924743652344},
                {-13.755840301513672, 29.421226501464844},
                {-10.450996398925781, 27.66638946533203},
                {20.995319366455078, 30.092571258544922},
                {-0.3189411163330078, 29.076337814331055},
                {-14.397082328796387, 29.342126846313477},
                {-6.454547882080078, 30.09348487854004},
                {-28.498424530029297, 26.022192001342773},
                {-1.6405754089355469, 30.93199920654297},
                {11.103034973144531, 27.5622615814209},
                {-20.15770721435547, 26.8337459564209},
                {11.240486145019531, 26.41666030883789},
                {26.767593383789062, 28.618131637573242},
                {-1.6005325317382812, 29.39975357055664},
                {14.458698272705078, 27.182327270507812},
                {19.754104614257812, 28.878528594970703},
                {-2.8767127990722656, 32.28995895385742},
                {-8.021236419677734, 30.365713119506836},
                {7.322971343994141, 29.656597137451172},
                {19.11288833618164, 33.778446197509766},
                {21.28166961669922, 33.91909408569336},
                {7.945804595947266, 31.115360260009766},
                {28.3475341796875, 27.878726959228516},
                {-8.118864059448242, 29.0585880279541},
                {7.3297576904296875, 31.463350296020508},
                {2.6040191650390625, 31.696523666381836},
                {27.748977661132812, 33.492828369140625},
                {-10.731117248535156, 29.949867248535156},
                {-19.404441833496094, 30.573488235473633},
                {2.112995147705078, 29.336503982543945},
                {29.556331634521484, 32.16944122314453},
                {8.74395751953125, 26.933788299560547},
                {-10.44906234741211, 28.93745231628418},
                {12.153671264648438, 30.620206832885742},
                {11.330615997314453, 28.7065486907959},
                {-3.991802215576172, 30.365795135498047},
                {-6.343622207641602, 33.569271087646484},
                {-1.3906059265136719, 27.74970817565918},
                {-8.971006393432617, 28.634777069091797},
                {12.434806823730469, 27.4554443359375},
                {25.01525115966797, 33.7464714050293},
            },
        },
        ["Galil ACE"]={
            [1]={
                {-42.727596282958984, 21.511842727661133},
                {53.56358337402344, 20.887004852294922},
                {-68.45252227783203, 20.10378646850586},
                {-46.53701400756836, 21.535507202148438},
                {29.200653076171875, 20.15570068359375},
                {-12.713912963867188, 21.54944610595703},
                {-28.572792053222656, 20.467267990112305},
                {-37.63218688964844, 20.26711082458496},
                {19.35778045654297, 21.44196128845215},
                {43.1368408203125, 21.509119033813477},
                {57.544822692871094, 21.709697723388672},
                {62.5845947265625, 21.728073120117188},
                {0.26750946044921875, 21.949203491210938},
                {50.72356414794922, 20.392711639404297},
                {32.43822479248047, 20.54386329650879},
                {25.178939819335938, 20.861156463623047},
                {9.349533081054688, 21.163837432861328},
                {-37.98584747314453, 21.340192794799805},
                {16.897918701171875, 21.04903793334961},
                {-47.53266525268555, 20.085237503051758},
                {-68.20039367675781, 21.7260684967041},
                {29.067054748535156, 20.67253303527832},
                {20.680831909179688, 21.845930099487305},
                {-65.58932495117188, 21.590835571289062},
                {-21.211193084716797, 20.846153259277344},
                {-56.778602600097656, 20.801856994628906},
                {37.183860778808594, 20.192899703979492},
                {58.9197998046875, 20.13822364807129},
                {18.784400939941406, 21.91421127319336},
                {16.1407470703125, 21.698421478271484},
                {-30.310577392578125, 21.512123107910156},
                {69.17280578613281, 20.406938552856445},
                {69.96075439453125, 21.54698371887207},
                {26.391281127929688, 21.430646896362305},
                {-62.33634567260742, 21.1312255859375},
                {-28.163711547851562, 20.316020965576172},
                {5.733406066894531, 20.60664939880371},
                {48.87297821044922, 20.255626678466797},
                {-26.410472869873047, 21.320146560668945},
                {28.674293518066406, 20.043636322021484},
                {11.051925659179688, 21.74532699584961},
                {48.97258758544922, 21.105144500732422},
                {33.93719482421875, 20.577817916870117},
                {64.79148864746094, 21.240966796875},
                {-4.7927703857421875, 21.774721145629883},
                {-64.60318756103516, 21.39154815673828},
                {28.27477264404297, 21.604068756103516},
                {-35.24031448364258, 20.8924503326416},
                {-46.701881408691406, 21.40355110168457},
                {41.16401672363281, 20.480995178222656},
                {-63.31742477416992, 21.0723876953125},
                {45.38838195800781, 21.56182098388672},
                {63.219940185546875, 20.548015594482422},
                {27.56452178955078, 21.34085464477539},
                {30.51396942138672, 21.45672607421875},
                {-17.531024932861328, 21.800378799438477},
                {61.45802307128906, 20.351627349853516},
                {-19.32386016845703, 20.842700958251953},
                {-2.9369354248046875, 20.258583068847656},
                {22.294570922851562, 21.205753326416016},
                {-36.05442428588867, 20.499711990356445},
                {-67.13967895507812, 21.772647857666016},
                {20.01891326904297, 21.542287826538086},
                {-18.028526306152344, 21.834774017333984},
            },
            [2]={
                {-42.727596282958984, 21.511842727661133},
                {53.56358337402344, 20.887004852294922},
                {-68.45252227783203, 20.10378646850586},
                {-46.53701400756836, 21.535507202148438},
                {29.200653076171875, 20.15570068359375},
                {-12.713912963867188, 21.54944610595703},
                {-28.572792053222656, 20.467267990112305},
                {-37.63218688964844, 20.26711082458496},
                {19.35778045654297, 21.44196128845215},
                {43.1368408203125, 21.509119033813477},
                {57.544822692871094, 21.709697723388672},
                {62.5845947265625, 21.728073120117188},
                {0.26750946044921875, 21.949203491210938},
                {50.72356414794922, 20.392711639404297},
                {32.43822479248047, 20.54386329650879},
                {25.178939819335938, 20.861156463623047},
                {9.349533081054688, 21.163837432861328},
                {-37.98584747314453, 21.340192794799805},
                {16.897918701171875, 21.04903793334961},
                {-47.53266525268555, 20.085237503051758},
                {-68.20039367675781, 21.7260684967041},
                {29.067054748535156, 20.67253303527832},
                {20.680831909179688, 21.845930099487305},
                {-65.58932495117188, 21.590835571289062},
                {-21.211193084716797, 20.846153259277344},
                {-56.778602600097656, 20.801856994628906},
                {37.183860778808594, 20.192899703979492},
                {58.9197998046875, 20.13822364807129},
                {18.784400939941406, 21.91421127319336},
                {16.1407470703125, 21.698421478271484},
                {-30.310577392578125, 21.512123107910156},
                {69.17280578613281, 20.406938552856445},
                {69.96075439453125, 21.54698371887207},
                {26.391281127929688, 21.430646896362305},
                {-62.33634567260742, 21.1312255859375},
                {-28.163711547851562, 20.316020965576172},
                {5.733406066894531, 20.60664939880371},
                {48.87297821044922, 20.255626678466797},
                {-26.410472869873047, 21.320146560668945},
                {28.674293518066406, 20.043636322021484},
                {11.051925659179688, 21.74532699584961},
                {48.97258758544922, 21.105144500732422},
                {33.93719482421875, 20.577817916870117},
                {64.79148864746094, 21.240966796875},
                {-4.7927703857421875, 21.774721145629883},
                {-64.60318756103516, 21.39154815673828},
                {28.27477264404297, 21.604068756103516},
                {-35.24031448364258, 20.8924503326416},
                {-46.701881408691406, 21.40355110168457},
                {41.16401672363281, 20.480995178222656},
                {-63.31742477416992, 21.0723876953125},
                {45.38838195800781, 21.56182098388672},
                {63.219940185546875, 20.548015594482422},
                {27.56452178955078, 21.34085464477539},
                {30.51396942138672, 21.45672607421875},
                {-17.531024932861328, 21.800378799438477},
                {61.45802307128906, 20.351627349853516},
                {-19.32386016845703, 20.842700958251953},
                {-2.9369354248046875, 20.258583068847656},
                {22.294570922851562, 21.205753326416016},
                {-36.05442428588867, 20.499711990356445},
                {-67.13967895507812, 21.772647857666016},
                {20.01891326904297, 21.542287826538086},
                {-18.028526306152344, 21.834774017333984},
            },
        },
        ["Glock-18"]={
            [1]={
                {3.646820068359375, 18},
                {-11.506518363952637, 18},
                {-19.146255493164062, 18},
                {8.894521713256836, 18},
                {-5.177193641662598, 18},
                {-14.454980850219727, 18},
                {8.878860473632812, 18},
                {16.93996810913086, 18},
                {-19.715621948242188, 18},
                {-13.482183456420898, 18},
                {7.840396881103516, 18},
                {-16.91030502319336, 18},
                {7.290876388549805, 18},
                {13.56894302368164, 18},
                {13.259639739990234, 18},
                {-18.05552101135254, 18},
                {-12.777575492858887, 18},
                {10.219335556030273, 18},
                {2.2963924407958984, 18},
                {18.603351593017578, 18},
                {-17.47950553894043, 18},
                {3.0633182525634766, 18},
                {-13.094922065734863, 18},
                {14.749717712402344, 18},
                {14.907432556152344, 18},
                {-15.87078857421875, 18},
                {3.003162384033203, 18},
                {-0.2643318176269531, 18},
                {10.995872497558594, 18},
                {3.8875045776367188, 18},
                {-13.969099044799805, 18},
                {-14.34078598022461, 18},
                {-5.6877593994140625, 18},
                {-4.321184158325195, 18},
                {19.491195678710938, 18},
                {8.823720932006836, 18},
                {13.505905151367188, 18},
                {-8.773598670959473, 18},
                {9.945547103881836, 18},
                {-7.993127822875977, 18},
                {17.31097412109375, 18},
                {5.178249359130859, 18},
                {-6.651707649230957, 18},
                {4.745950698852539, 18},
                {-4.097155570983887, 18},
                {-18.097436904907227, 18},
                {-9.158943176269531, 18},
                {12.968894958496094, 18},
                {-14.466232299804688, 18},
                {10.401945114135742, 18},
                {-17.873401641845703, 18},
                {2.4164657592773438, 18},
                {1.8836250305175781, 18},
                {13.43368911743164, 18},
                {2.4502830505371094, 18},
                {-9.8698148727417, 18},
                {2.765176773071289, 18},
                {-18.119705200195312, 18},
                {5.7158966064453125, 18},
                {19.725257873535156, 18},
                {-15.114627838134766, 18},
                {1.5194721221923828, 18},
                {-4.747379302978516, 18},
                {-8.784910202026367, 18},
            },
            [2]={
                {3.646820068359375, 29.8884220123291},
                {-11.506518363952637, 33.30879211425781},
                {-19.146255493164062, 26.785995483398438},
                {8.894521713256836, 29.338382720947266},
                {-5.177193641662598, 28.411161422729492},
                {-14.454980850219727, 33.022701263427734},
                {8.878860473632812, 25.26764488220215},
                {16.93996810913086, 31.233154296875},
                {-19.715621948242188, 34.441673278808594},
                {-13.482183456420898, 27.50075912475586},
                {7.840396881103516, 30.186670303344727},
                {-16.91030502319336, 32.446189880371094},
                {7.290876388549805, 27.35778045654297},
                {13.56894302368164, 29.092891693115234},
                {13.259639739990234, 33.46300506591797},
                {-18.05552101135254, 33.11636734008789},
                {-12.777575492858887, 30.70444679260254},
                {10.219335556030273, 26.756668090820312},
                {2.2963924407958984, 34.71266555786133},
                {18.603351593017578, 33.89127731323242},
                {-17.47950553894043, 30.43708038330078},
                {3.0633182525634766, 28.873132705688477},
                {-13.094922065734863, 28.54113006591797},
                {14.749717712402344, 26.706130981445312},
                {14.907432556152344, 32.4740104675293},
                {-15.87078857421875, 32.51338577270508},
                {3.003162384033203, 25.335704803466797},
                {-0.2643318176269531, 29.092370986938477},
                {10.995872497558594, 34.523719787597656},
                {3.8875045776367188, 30.439453125},
                {-13.969099044799805, 26.49234390258789},
                {-14.34078598022461, 33.60273742675781},
                {-5.6877593994140625, 27.307222366333008},
                {-4.321184158325195, 27.201387405395508},
                {19.491195678710938, 31.299516677856445},
                {8.823720932006836, 31.458349227905273},
                {13.505905151367188, 31.908531188964844},
                {-8.773598670959473, 29.64466094970703},
                {9.945547103881836, 28.442466735839844},
                {-7.993127822875977, 33.786041259765625},
                {17.31097412109375, 31.1828670501709},
                {5.178249359130859, 32.539756774902344},
                {-6.651707649230957, 34.62583923339844},
                {4.745950698852539, 29.502105712890625},
                {-4.097155570983887, 27.130346298217773},
                {-18.097436904907227, 30.53304100036621},
                {-9.158943176269531, 32.05622482299805},
                {12.968894958496094, 25.668664932250977},
                {-14.466232299804688, 31.214244842529297},
                {10.401945114135742, 30.13287925720215},
                {-17.873401641845703, 33.31147766113281},
                {2.4164657592773438, 26.024070739746094},
                {1.8836250305175781, 28.116046905517578},
                {13.43368911743164, 32.59285354614258},
                {2.4502830505371094, 34.098541259765625},
                {-9.8698148727417, 26.564224243164062},
                {2.765176773071289, 30.192808151245117},
                {-18.119705200195312, 25.53177833557129},
                {5.7158966064453125, 31.909927368164062},
                {19.725257873535156, 26.84853744506836},
                {-15.114627838134766, 26.40055274963379},
                {1.5194721221923828, 29.99239158630371},
                {-4.747379302978516, 33.472816467285156},
                {-8.784910202026367, 30.50611114501953},
            },
        },
        ["M4A1-S"]={
            [1]={
                {-11.444110870361328, 21},
                {8.412467956542969, 21},
                {34.03370666503906, 21},
                {-38.294219970703125, 21},
                {36.376426696777344, 21},
                {1.0120391845703125, 21},
                {-46.29885482788086, 21},
                {-4.02740478515625, 21},
                {-57.33810806274414, 21},
                {35.154754638671875, 21},
                {19.650802612304688, 21},
                {50.572975158691406, 21},
                {31.854217529296875, 21},
                {50.896629333496094, 21},
                {-10.235515594482422, 21},
                {4.496063232421875, 21},
                {58.898345947265625, 21},
                {40.00657653808594, 21},
                {1.2863235473632812, 21},
                {-51.702728271484375, 21},
                {30.497177124023438, 21},
                {-47.89600372314453, 21},
                {13.935394287109375, 21},
                {-23.305885314941406, 21},
                {36.97895050048828, 21},
                {-32.56644821166992, 21},
                {-0.9947280883789062, 21},
                {-8.003040313720703, 21},
                {-12.057628631591797, 21},
                {52.14356994628906, 21},
                {47.04182434082031, 21},
                {22.293663024902344, 21},
                {-36.880348205566406, 21},
                {-44.29383850097656, 21},
                {-4.931385040283203, 21},
                {42.91932678222656, 21},
                {58.807579040527344, 21},
                {45.65546417236328, 21},
                {-18.245899200439453, 21},
                {43.94782257080078, 21},
                {17.161537170410156, 21},
                {11.174972534179688, 21},
                {2.9152984619140625, 21},
                {-7.999195098876953, 21},
                {-58.939876556396484, 21},
                {57.14012145996094, 21},
                {-32.157161712646484, 21},
                {31.08985137939453, 21},
                {55.64537048339844, 21},
                {11.849571228027344, 21},
                {16.051612854003906, 21},
                {20.178504943847656, 21},
                {23.20752716064453, 21},
                {-52.15630340576172, 21},
                {-10.23037338256836, 21},
                {12.248222351074219, 21},
                {-49.34331512451172, 21},
                {-34.54219436645508, 21},
                {29.4803466796875, 21},
                {59.77734375, 21},
                {-48.813934326171875, 21},
                {-64.03873443603516, 21},
                {-43.52314758300781, 21},
                {-2.195972442626953, 21},
            },
            [2]={
                {-11.444110870361328, 27.221065521240234},
                {8.412467956542969, 22.592422485351562},
                {34.03370666503906, 26.608200073242188},
                {-38.294219970703125, 24.728660583496094},
                {36.376426696777344, 25.88074493408203},
                {1.0120391845703125, 24.74810218811035},
                {-46.29885482788086, 25.87972640991211},
                {-4.02740478515625, 27.357332229614258},
                {-57.33810806274414, 26.63036346435547},
                {35.154754638671875, 23.762083053588867},
                {19.650802612304688, 26.559513092041016},
                {50.572975158691406, 22.898975372314453},
                {31.854217529296875, 24.014503479003906},
                {50.896629333496094, 22.711315155029297},
                {-10.235515594482422, 22.431413650512695},
                {4.496063232421875, 24.849332809448242},
                {58.898345947265625, 23.852142333984375},
                {40.00657653808594, 22.795658111572266},
                {1.2863235473632812, 26.909339904785156},
                {-51.702728271484375, 25.803998947143555},
                {30.497177124023438, 26.809181213378906},
                {-47.89600372314453, 23.703405380249023},
                {13.935394287109375, 24.045969009399414},
                {-23.305885314941406, 27.92919921875},
                {36.97895050048828, 23.709880828857422},
                {-32.56644821166992, 24.88538932800293},
                {-0.9947280883789062, 23.85483741760254},
                {-8.003040313720703, 27.284849166870117},
                {-12.057628631591797, 25.796293258666992},
                {52.14356994628906, 26.363346099853516},
                {47.04182434082031, 24.775096893310547},
                {22.293663024902344, 26.744991302490234},
                {-36.880348205566406, 25.679590225219727},
                {-44.29383850097656, 24.583797454833984},
                {-4.931385040283203, 23.38033103942871},
                {42.91932678222656, 24.419357299804688},
                {58.807579040527344, 27.3797607421875},
                {45.65546417236328, 24.401580810546875},
                {-18.245899200439453, 24.489639282226562},
                {43.94782257080078, 23.338855743408203},
                {17.161537170410156, 27.685077667236328},
                {11.174972534179688, 25.06066131591797},
                {2.9152984619140625, 23.40802764892578},
                {-7.999195098876953, 23.667030334472656},
                {-58.939876556396484, 23.063232421875},
                {57.14012145996094, 27.27670669555664},
                {-32.157161712646484, 25.654521942138672},
                {31.08985137939453, 22.29644775390625},
                {55.64537048339844, 22.95069694519043},
                {11.849571228027344, 27.622026443481445},
                {16.051612854003906, 23.61958122253418},
                {20.178504943847656, 23.96306800842285},
                {23.20752716064453, 25.233901977539062},
                {-52.15630340576172, 22.12098503112793},
                {-10.23037338256836, 26.043350219726562},
                {12.248222351074219, 25.0295352935791},
                {-49.34331512451172, 23.662559509277344},
                {-34.54219436645508, 23.009624481201172},
                {29.4803466796875, 26.30656623840332},
                {59.77734375, 24.80019187927246},
                {-48.813934326171875, 25.235639572143555},
                {-64.03873443603516, 22.632583618164062},
                {-43.52314758300781, 24.03561782836914},
                {-2.195972442626953, 26.258846282958984},
            },
        },
        ["M4A4"]={
            [1]={
                {-12.32442855834961, 23},
                {9.059577941894531, 23},
                {36.65167999267578, 23},
                {-41.23992919921875, 23},
                {39.17461395263672, 23},
                {1.0898895263671875, 23},
                {-49.86030578613281, 23},
                {-4.3372039794921875, 23},
                {-61.74873352050781, 23},
                {37.858970642089844, 23},
                {21.162399291992188, 23},
                {54.46320343017578, 23},
                {34.304542541503906, 23},
                {54.81175231933594, 23},
                {-11.02286148071289, 23},
                {4.8419189453125, 23},
                {63.428985595703125, 23},
                {43.084007263183594, 23},
                {1.3852691650390625, 23},
                {-55.67986297607422, 23},
                {32.843116760253906, 23},
                {-51.58030700683594, 23},
                {15.007347106933594, 23},
                {-25.098648071289062, 23},
                {39.823486328125, 23},
                {-35.07155990600586, 23},
                {-1.0712509155273438, 23},
                {-8.618659973144531, 23},
                {-12.985137939453125, 23},
                {56.15461730957031, 23},
                {50.660430908203125, 23},
                {24.008560180664062, 23},
                {-39.7172966003418, 23},
                {-47.70105743408203, 23},
                {-5.310722351074219, 23},
                {46.22081756591797, 23},
                {63.33123779296875, 23},
                {49.16741943359375, 23},
                {-19.649433135986328, 23},
                {47.32843017578125, 23},
                {18.481658935546875, 23},
                {12.034591674804688, 23},
                {3.1395492553710938, 23},
                {-8.614517211914062, 23},
                {-63.47371292114258, 23},
                {61.53550720214844, 23},
                {-34.63079071044922, 23},
                {33.48138427734375, 23},
                {59.92578125, 23},
                {12.761070251464844, 23},
                {17.286354064941406, 23},
                {21.730697631835938, 23},
                {24.992721557617188, 23},
                {-56.16832733154297, 23},
                {-11.017326354980469, 23},
                {13.190399169921875, 23},
                {-53.138954162597656, 23},
                {-37.19928741455078, 23},
                {31.748062133789062, 23},
                {64.37559509277344, 23},
                {-52.56885528564453, 23},
                {-68.96479034423828, 23},
                {-46.8710823059082, 23},
                {-2.3648910522460938, 23},
            },
            [2]={
                {-12.32442855834961, 23},
                {9.059577941894531, 23},
                {36.65167999267578, 23},
                {-41.23992919921875, 23},
                {39.17461395263672, 23},
                {1.0898895263671875, 23},
                {-49.86030578613281, 23},
                {-4.3372039794921875, 23},
                {-61.74873352050781, 23},
                {37.858970642089844, 23},
                {21.162399291992188, 23},
                {54.46320343017578, 23},
                {34.304542541503906, 23},
                {54.81175231933594, 23},
                {-11.02286148071289, 23},
                {4.8419189453125, 23},
                {63.428985595703125, 23},
                {43.084007263183594, 23},
                {1.3852691650390625, 23},
                {-55.67986297607422, 23},
                {32.843116760253906, 23},
                {-51.58030700683594, 23},
                {15.007347106933594, 23},
                {-25.098648071289062, 23},
                {39.823486328125, 23},
                {-35.07155990600586, 23},
                {-1.0712509155273438, 23},
                {-8.618659973144531, 23},
                {-12.985137939453125, 23},
                {56.15461730957031, 23},
                {50.660430908203125, 23},
                {24.008560180664062, 23},
                {-39.7172966003418, 23},
                {-47.70105743408203, 23},
                {-5.310722351074219, 23},
                {46.22081756591797, 23},
                {63.33123779296875, 23},
                {49.16741943359375, 23},
                {-19.649433135986328, 23},
                {47.32843017578125, 23},
                {18.481658935546875, 23},
                {12.034591674804688, 23},
                {3.1395492553710938, 23},
                {-8.614517211914062, 23},
                {-63.47371292114258, 23},
                {61.53550720214844, 23},
                {-34.63079071044922, 23},
                {33.48138427734375, 23},
                {59.92578125, 23},
                {12.761070251464844, 23},
                {17.286354064941406, 23},
                {21.730697631835938, 23},
                {24.992721557617188, 23},
                {-56.16832733154297, 23},
                {-11.017326354980469, 23},
                {13.190399169921875, 23},
                {-53.138954162597656, 23},
                {-37.19928741455078, 23},
                {31.748062133789062, 23},
                {64.37559509277344, 23},
                {-52.56885528564453, 23},
                {-68.96479034423828, 23},
                {-46.8710823059082, 23},
                {-2.3648910522460938, 23},
            },
        },
        ["MAC-10"]={
            [1]={
                {56.60426330566406, 17.381088256835938},
                {6.0427703857421875, 18.47002410888672},
                {-56.01960372924805, 18.3795108795166},
                {-21.491695404052734, 18.68416404724121},
                {-44.38634490966797, 18.869089126586914},
                {-18.578170776367188, 18.86846923828125},
                {-17.425064086914062, 18.67636489868164},
                {25.614028930664062, 17.843923568725586},
                {-59.988304138183594, 18.425901412963867},
                {-2.8618545532226562, 18.042922973632812},
                {-21.65746307373047, 18.24163818359375},
                {0.63330078125, 18.34546661376953},
                {-14.156387329101562, 18.100421905517578},
                {15.890060424804688, 18.427658081054688},
                {56.405426025390625, 17.66240692138672},
                {52.39752960205078, 17.936059951782227},
                {-41.18640899658203, 18.087596893310547},
                {61.412628173828125, 17.79840087890625},
                {-37.597347259521484, 17.271142959594727},
                {55.186920166015625, 17.589468002319336},
                {45.301513671875, 17.782459259033203},
                {21.818504333496094, 18.83322525024414},
                {-53.91045379638672, 17.12441062927246},
                {8.828620910644531, 18.054529190063477},
                {-24.69573974609375, 18.19416618347168},
                {-57.914554595947266, 17.457178115844727},
                {43.69133758544922, 18.83812141418457},
                {69.16043090820312, 18.48442840576172},
                {-55.788734436035156, 17.420276641845703},
                {67.84474182128906, 17.411174774169922},
                {-61.13508605957031, 17.283363342285156},
                {20.235740661621094, 18.736417770385742},
                {-44.76325988769531, 17.928586959838867},
                {23.894081115722656, 18.553070068359375},
                {21.40441131591797, 17.459644317626953},
                {-35.19071578979492, 18.47867774963379},
                {-27.91885757446289, 17.371551513671875},
                {-10.598209381103516, 17.05179214477539},
                {-17.28165054321289, 18.510784149169922},
                {2.2590866088867188, 18.05011558532715},
                {46.29203796386719, 17.653270721435547},
                {21.345672607421875, 18.4079532623291},
                {50.1024169921875, 18.246198654174805},
                {-63.24330139160156, 18.59044647216797},
                {49.62981414794922, 18.88381004333496},
                {48.89759063720703, 17.859731674194336},
                {51.51367950439453, 18.015918731689453},
                {50.35559844970703, 18.19523811340332},
                {14.289215087890625, 18.349292755126953},
                {-8.554634094238281, 17.36954116821289},
                {-36.540042877197266, 17.13050079345703},
                {-48.159847259521484, 18.820816040039062},
                {8.369056701660156, 17.522859573364258},
                {62.5792236328125, 18.509550094604492},
                {14.138534545898438, 18.554439544677734},
                {-39.786861419677734, 18.564367294311523},
                {35.23473358154297, 18.392772674560547},
                {58.396026611328125, 17.108806610107422},
                {58.84423828125, 18.727163314819336},
                {-29.153060913085938, 17.88525390625},
                {-17.794158935546875, 18.271459579467773},
                {28.016807556152344, 18.419273376464844},
                {9.541839599609375, 17.630990982055664},
                {-38.7238655090332, 17.754793167114258},
            },
            [2]={
                {56.60426330566406, 17.381088256835938},
                {6.0427703857421875, 18.47002410888672},
                {-56.01960372924805, 18.3795108795166},
                {-21.491695404052734, 18.68416404724121},
                {-44.38634490966797, 18.869089126586914},
                {-18.578170776367188, 18.86846923828125},
                {-17.425064086914062, 18.67636489868164},
                {25.614028930664062, 17.843923568725586},
                {-59.988304138183594, 18.425901412963867},
                {-2.8618545532226562, 18.042922973632812},
                {-21.65746307373047, 18.24163818359375},
                {0.63330078125, 18.34546661376953},
                {-14.156387329101562, 18.100421905517578},
                {15.890060424804688, 18.427658081054688},
                {56.405426025390625, 17.66240692138672},
                {52.39752960205078, 17.936059951782227},
                {-41.18640899658203, 18.087596893310547},
                {61.412628173828125, 17.79840087890625},
                {-37.597347259521484, 17.271142959594727},
                {55.186920166015625, 17.589468002319336},
                {45.301513671875, 17.782459259033203},
                {21.818504333496094, 18.83322525024414},
                {-53.91045379638672, 17.12441062927246},
                {8.828620910644531, 18.054529190063477},
                {-24.69573974609375, 18.19416618347168},
                {-57.914554595947266, 17.457178115844727},
                {43.69133758544922, 18.83812141418457},
                {69.16043090820312, 18.48442840576172},
                {-55.788734436035156, 17.420276641845703},
                {67.84474182128906, 17.411174774169922},
                {-61.13508605957031, 17.283363342285156},
                {20.235740661621094, 18.736417770385742},
                {-44.76325988769531, 17.928586959838867},
                {23.894081115722656, 18.553070068359375},
                {21.40441131591797, 17.459644317626953},
                {-35.19071578979492, 18.47867774963379},
                {-27.91885757446289, 17.371551513671875},
                {-10.598209381103516, 17.05179214477539},
                {-17.28165054321289, 18.510784149169922},
                {2.2590866088867188, 18.05011558532715},
                {46.29203796386719, 17.653270721435547},
                {21.345672607421875, 18.4079532623291},
                {50.1024169921875, 18.246198654174805},
                {-63.24330139160156, 18.59044647216797},
                {49.62981414794922, 18.88381004333496},
                {48.89759063720703, 17.859731674194336},
                {51.51367950439453, 18.015918731689453},
                {50.35559844970703, 18.19523811340332},
                {14.289215087890625, 18.349292755126953},
                {-8.554634094238281, 17.36954116821289},
                {-36.540042877197266, 17.13050079345703},
                {-48.159847259521484, 18.820816040039062},
                {8.369056701660156, 17.522859573364258},
                {62.5792236328125, 18.509550094604492},
                {14.138534545898438, 18.554439544677734},
                {-39.786861419677734, 18.564367294311523},
                {35.23473358154297, 18.392772674560547},
                {58.396026611328125, 17.108806610107422},
                {58.84423828125, 18.727163314819336},
                {-29.153060913085938, 17.88525390625},
                {-17.794158935546875, 18.271459579467773},
                {28.016807556152344, 18.419273376464844},
                {9.541839599609375, 17.630990982055664},
                {-38.7238655090332, 17.754793167114258},
            },
        },
        ["MAG-7"]={
            [1]={
                {-4.153757095336914, 177.87850952148438},
                {11.480806350708008, 151.6373748779297},
                {-4.537012100219727, 168.22413635253906},
                {-19.16746711730957, 155.4739990234375},
                {-2.6892013549804688, 150.8251190185547},
                {-13.568696975708008, 153.6515655517578},
                {-12.197568893432617, 189.0814666748047},
                {-2.7036685943603516, 189.8988037109375},
                {-8.839561462402344, 163.01803588867188},
                {-16.22248649597168, 158.47964477539062},
                {-0.8020381927490234, 155.8567657470703},
                {0.154449462890625, 150.20205688476562},
                {-8.646923065185547, 179.16819763183594},
                {0.3336925506591797, 172.71788024902344},
                {9.245168685913086, 162.3994903564453},
                {-1.319345474243164, 182.5706329345703},
                {-19.03189468383789, 178.1917724609375},
                {-9.484124183654785, 183.0697479248047},
                {0.39904022216796875, 179.71890258789062},
                {3.877656936645508, 144.47140502929688},
                {9.858524322509766, 149.54617309570312},
                {11.438329696655273, 171.77670288085938},
                {-15.484760284423828, 147.21261596679688},
                {13.441707611083984, 178.68397521972656},
                {-4.8850297927856445, 184.09413146972656},
                {-17.834178924560547, 180.2996063232422},
                {-16.66158676147461, 170.84823608398438},
                {-3.1793479919433594, 156.8567352294922},
                {17.7120361328125, 164.2835693359375},
                {4.703855514526367, 167.99130249023438},
                {12.38460922241211, 140.44374084472656},
                {-13.330450057983398, 152.3117218017578},
                {8.380752563476562, 158.2947540283203},
                {-2.103605270385742, 174.57044982910156},
                {18.996883392333984, 151.2300262451172},
                {-9.333075523376465, 186.64183044433594},
                {7.160242080688477, 169.85580444335938},
                {16.391910552978516, 154.03062438964844},
                {-14.903836250305176, 142.9235076904297},
                {1.4672660827636719, 188.5583038330078},
                {18.965206146240234, 140.85171508789062},
                {-7.021345138549805, 161.3542938232422},
                {19.886775970458984, 154.72169494628906},
                {4.005702972412109, 183.17144775390625},
                {-12.517518997192383, 155.3098907470703},
                {3.935749053955078, 150.17271423339844},
                {5.275381088256836, 175.8797607421875},
                {-10.275542259216309, 150.29965209960938},
                {15.77103042602539, 146.67440795898438},
                {-11.061488151550293, 167.28851318359375},
                {7.538566589355469, 171.4230499267578},
                {-16.32384490966797, 148.01023864746094},
                {18.39673614501953, 141.5092315673828},
                {1.9601917266845703, 188.97901916503906},
                {0.8665390014648438, 187.56539916992188},
                {17.658832550048828, 176.7078857421875},
                {-7.049130439758301, 146.15350341796875},
                {4.980205535888672, 163.53155517578125},
                {-7.455442428588867, 168.0310821533203},
                {-3.9326038360595703, 147.34852600097656},
                {-3.9140453338623047, 183.38812255859375},
                {-1.8005352020263672, 178.34486389160156},
                {-11.450831413269043, 177.9122314453125},
                {-11.979178428649902, 147.44300842285156},
            },
            [2]={
                {-4.153757095336914, 177.87850952148438},
                {11.480806350708008, 151.6373748779297},
                {-4.537012100219727, 168.22413635253906},
                {-19.16746711730957, 155.4739990234375},
                {-2.6892013549804688, 150.8251190185547},
                {-13.568696975708008, 153.6515655517578},
                {-12.197568893432617, 189.0814666748047},
                {-2.7036685943603516, 189.8988037109375},
                {-8.839561462402344, 163.01803588867188},
                {-16.22248649597168, 158.47964477539062},
                {-0.8020381927490234, 155.8567657470703},
                {0.154449462890625, 150.20205688476562},
                {-8.646923065185547, 179.16819763183594},
                {0.3336925506591797, 172.71788024902344},
                {9.245168685913086, 162.3994903564453},
                {-1.319345474243164, 182.5706329345703},
                {-19.03189468383789, 178.1917724609375},
                {-9.484124183654785, 183.0697479248047},
                {0.39904022216796875, 179.71890258789062},
                {3.877656936645508, 144.47140502929688},
                {9.858524322509766, 149.54617309570312},
                {11.438329696655273, 171.77670288085938},
                {-15.484760284423828, 147.21261596679688},
                {13.441707611083984, 178.68397521972656},
                {-4.8850297927856445, 184.09413146972656},
                {-17.834178924560547, 180.2996063232422},
                {-16.66158676147461, 170.84823608398438},
                {-3.1793479919433594, 156.8567352294922},
                {17.7120361328125, 164.2835693359375},
                {4.703855514526367, 167.99130249023438},
                {12.38460922241211, 140.44374084472656},
                {-13.330450057983398, 152.3117218017578},
                {8.380752563476562, 158.2947540283203},
                {-2.103605270385742, 174.57044982910156},
                {18.996883392333984, 151.2300262451172},
                {-9.333075523376465, 186.64183044433594},
                {7.160242080688477, 169.85580444335938},
                {16.391910552978516, 154.03062438964844},
                {-14.903836250305176, 142.9235076904297},
                {1.4672660827636719, 188.5583038330078},
                {18.965206146240234, 140.85171508789062},
                {-7.021345138549805, 161.3542938232422},
                {19.886775970458984, 154.72169494628906},
                {4.005702972412109, 183.17144775390625},
                {-12.517518997192383, 155.3098907470703},
                {3.935749053955078, 150.17271423339844},
                {5.275381088256836, 175.8797607421875},
                {-10.275542259216309, 150.29965209960938},
                {15.77103042602539, 146.67440795898438},
                {-11.061488151550293, 167.28851318359375},
                {7.538566589355469, 171.4230499267578},
                {-16.32384490966797, 148.01023864746094},
                {18.39673614501953, 141.5092315673828},
                {1.9601917266845703, 188.97901916503906},
                {0.8665390014648438, 187.56539916992188},
                {17.658832550048828, 176.7078857421875},
                {-7.049130439758301, 146.15350341796875},
                {4.980205535888672, 163.53155517578125},
                {-7.455442428588867, 168.0310821533203},
                {-3.9326038360595703, 147.34852600097656},
                {-3.9140453338623047, 183.38812255859375},
                {-1.8005352020263672, 178.34486389160156},
                {-11.450831413269043, 177.9122314453125},
                {-11.979178428649902, 147.44300842285156},
            },
        },
        ["MP5-SD"]={
            [1]={
                {-1.7893524169921875, 15.68526554107666},
                {27.853965759277344, 16.170963287353516},
                {49.13220977783203, 15.36524486541748},
                {29.69439697265625, 16.267742156982422},
                {35.994110107421875, 16.400516510009766},
                {-26.63226318359375, 15.737757682800293},
                {62.20906066894531, 16.76468276977539},
                {-0.0109710693359375, 15.485189437866211},
                {65.04489135742188, 16.46359634399414},
                {26.373062133789062, 16.273122787475586},
                {-28.456253051757812, 16.37116241455078},
                {-43.19652557373047, 15.279611587524414},
                {-26.347064971923828, 15.6638765335083},
                {-29.253360748291016, 15.337305068969727},
                {20.823074340820312, 16.91697883605957},
                {15.737358093261719, 16.185678482055664},
                {-4.393898010253906, 16.264419555664062},
                {7.943290710449219, 16.64211082458496},
                {-22.95413589477539, 16.085451126098633},
                {16.892738342285156, 16.958566665649414},
                {62.177276611328125, 15.18337345123291},
                {63.00677490234375, 16.300081253051758},
                {-14.409660339355469, 15.900213241577148},
                {60.40730285644531, 16.03915023803711},
                {-2.8751144409179688, 15.004796981811523},
                {36.91961669921875, 15.653493881225586},
                {17.851669311523438, 16.134851455688477},
                {44.226837158203125, 15.9463472366333},
                {12.375930786132812, 16.122499465942383},
                {12.98492431640625, 15.57882308959961},
                {12.913101196289062, 16.3253116607666},
                {53.657325744628906, 15.65341854095459},
                {33.46363830566406, 16.540515899658203},
                {-9.160858154296875, 16.087100982666016},
                {-50.327674865722656, 15.999127388000488},
                {-18.560688018798828, 16.112123489379883},
                {-28.244056701660156, 15.505579948425293},
                {34.572792053222656, 16.894866943359375},
                {11.320846557617188, 16.27570152282715},
                {43.465728759765625, 16.712677001953125},
                {-68.32029724121094, 15.46212100982666},
                {-26.579654693603516, 15.149977684020996},
                {-38.09178924560547, 16.844799041748047},
                {59.400909423828125, 15.86121940612793},
                {32.326515197753906, 16.80014419555664},
                {31.446754455566406, 16.989776611328125},
                {-54.77592468261719, 16.07014274597168},
                {5.552482604980469, 15.1813383102417},
                {55.503273010253906, 15.174661636352539},
                {4.887641906738281, 16.758617401123047},
                {-33.30305862426758, 15.667923927307129},
                {25.601394653320312, 15.710980415344238},
                {-0.8909683227539062, 15.070981979370117},
                {-5.070686340332031, 16.01016616821289},
                {11.029472351074219, 16.83627700805664},
                {-33.43147277832031, 16.99748420715332},
                {-69.14775085449219, 15.16944408416748},
                {-4.461524963378906, 15.877532005310059},
                {43.991485595703125, 16.83439826965332},
                {-67.471435546875, 16.663166046142578},
                {-50.1323127746582, 16.601716995239258},
                {29.43743133544922, 16.460458755493164},
                {37.230377197265625, 16.02132797241211},
                {-22.282936096191406, 16.70659828186035},
            },
            [2]={
                {-1.7893524169921875, 15.68526554107666},
                {27.853965759277344, 16.170963287353516},
                {49.13220977783203, 15.36524486541748},
                {29.69439697265625, 16.267742156982422},
                {35.994110107421875, 16.400516510009766},
                {-26.63226318359375, 15.737757682800293},
                {62.20906066894531, 16.76468276977539},
                {-0.0109710693359375, 15.485189437866211},
                {65.04489135742188, 16.46359634399414},
                {26.373062133789062, 16.273122787475586},
                {-28.456253051757812, 16.37116241455078},
                {-43.19652557373047, 15.279611587524414},
                {-26.347064971923828, 15.6638765335083},
                {-29.253360748291016, 15.337305068969727},
                {20.823074340820312, 16.91697883605957},
                {15.737358093261719, 16.185678482055664},
                {-4.393898010253906, 16.264419555664062},
                {7.943290710449219, 16.64211082458496},
                {-22.95413589477539, 16.085451126098633},
                {16.892738342285156, 16.958566665649414},
                {62.177276611328125, 15.18337345123291},
                {63.00677490234375, 16.300081253051758},
                {-14.409660339355469, 15.900213241577148},
                {60.40730285644531, 16.03915023803711},
                {-2.8751144409179688, 15.004796981811523},
                {36.91961669921875, 15.653493881225586},
                {17.851669311523438, 16.134851455688477},
                {44.226837158203125, 15.9463472366333},
                {12.375930786132812, 16.122499465942383},
                {12.98492431640625, 15.57882308959961},
                {12.913101196289062, 16.3253116607666},
                {53.657325744628906, 15.65341854095459},
                {33.46363830566406, 16.540515899658203},
                {-9.160858154296875, 16.087100982666016},
                {-50.327674865722656, 15.999127388000488},
                {-18.560688018798828, 16.112123489379883},
                {-28.244056701660156, 15.505579948425293},
                {34.572792053222656, 16.894866943359375},
                {11.320846557617188, 16.27570152282715},
                {43.465728759765625, 16.712677001953125},
                {-68.32029724121094, 15.46212100982666},
                {-26.579654693603516, 15.149977684020996},
                {-38.09178924560547, 16.844799041748047},
                {59.400909423828125, 15.86121940612793},
                {32.326515197753906, 16.80014419555664},
                {31.446754455566406, 16.989776611328125},
                {-54.77592468261719, 16.07014274597168},
                {5.552482604980469, 15.1813383102417},
                {55.503273010253906, 15.174661636352539},
                {4.887641906738281, 16.758617401123047},
                {-33.30305862426758, 15.667923927307129},
                {25.601394653320312, 15.710980415344238},
                {-0.8909683227539062, 15.070981979370117},
                {-5.070686340332031, 16.01016616821289},
                {11.029472351074219, 16.83627700805664},
                {-33.43147277832031, 16.99748420715332},
                {-69.14775085449219, 15.16944408416748},
                {-4.461524963378906, 15.877532005310059},
                {43.991485595703125, 16.83439826965332},
                {-67.471435546875, 16.663166046142578},
                {-50.1323127746582, 16.601716995239258},
                {29.43743133544922, 16.460458755493164},
                {37.230377197265625, 16.02132797241211},
                {-22.282936096191406, 16.70659828186035},
            },
        },
        ["MP7"]={
            [1]={
                {-1.7893524169921875, 15.68526554107666},
                {27.853965759277344, 16.170963287353516},
                {49.13220977783203, 15.36524486541748},
                {29.69439697265625, 16.267742156982422},
                {35.994110107421875, 16.400516510009766},
                {-26.63226318359375, 15.737757682800293},
                {62.20906066894531, 16.76468276977539},
                {-0.0109710693359375, 15.485189437866211},
                {65.04489135742188, 16.46359634399414},
                {26.373062133789062, 16.273122787475586},
                {-28.456253051757812, 16.37116241455078},
                {-43.19652557373047, 15.279611587524414},
                {-26.347064971923828, 15.6638765335083},
                {-29.253360748291016, 15.337305068969727},
                {20.823074340820312, 16.91697883605957},
                {15.737358093261719, 16.185678482055664},
                {-4.393898010253906, 16.264419555664062},
                {7.943290710449219, 16.64211082458496},
                {-22.95413589477539, 16.085451126098633},
                {16.892738342285156, 16.958566665649414},
                {62.177276611328125, 15.18337345123291},
                {63.00677490234375, 16.300081253051758},
                {-14.409660339355469, 15.900213241577148},
                {60.40730285644531, 16.03915023803711},
                {-2.8751144409179688, 15.004796981811523},
                {36.91961669921875, 15.653493881225586},
                {17.851669311523438, 16.134851455688477},
                {44.226837158203125, 15.9463472366333},
                {12.375930786132812, 16.122499465942383},
                {12.98492431640625, 15.57882308959961},
                {12.913101196289062, 16.3253116607666},
                {53.657325744628906, 15.65341854095459},
                {33.46363830566406, 16.540515899658203},
                {-9.160858154296875, 16.087100982666016},
                {-50.327674865722656, 15.999127388000488},
                {-18.560688018798828, 16.112123489379883},
                {-28.244056701660156, 15.505579948425293},
                {34.572792053222656, 16.894866943359375},
                {11.320846557617188, 16.27570152282715},
                {43.465728759765625, 16.712677001953125},
                {-68.32029724121094, 15.46212100982666},
                {-26.579654693603516, 15.149977684020996},
                {-38.09178924560547, 16.844799041748047},
                {59.400909423828125, 15.86121940612793},
                {32.326515197753906, 16.80014419555664},
                {31.446754455566406, 16.989776611328125},
                {-54.77592468261719, 16.07014274597168},
                {5.552482604980469, 15.1813383102417},
                {55.503273010253906, 15.174661636352539},
                {4.887641906738281, 16.758617401123047},
                {-33.30305862426758, 15.667923927307129},
                {25.601394653320312, 15.710980415344238},
                {-0.8909683227539062, 15.070981979370117},
                {-5.070686340332031, 16.01016616821289},
                {11.029472351074219, 16.83627700805664},
                {-33.43147277832031, 16.99748420715332},
                {-69.14775085449219, 15.16944408416748},
                {-4.461524963378906, 15.877532005310059},
                {43.991485595703125, 16.83439826965332},
                {-67.471435546875, 16.663166046142578},
                {-50.1323127746582, 16.601716995239258},
                {29.43743133544922, 16.460458755493164},
                {37.230377197265625, 16.02132797241211},
                {-22.282936096191406, 16.70659828186035},
            },
            [2]={
                {-1.7893524169921875, 15.68526554107666},
                {27.853965759277344, 16.170963287353516},
                {49.13220977783203, 15.36524486541748},
                {29.69439697265625, 16.267742156982422},
                {35.994110107421875, 16.400516510009766},
                {-26.63226318359375, 15.737757682800293},
                {62.20906066894531, 16.76468276977539},
                {-0.0109710693359375, 15.485189437866211},
                {65.04489135742188, 16.46359634399414},
                {26.373062133789062, 16.273122787475586},
                {-28.456253051757812, 16.37116241455078},
                {-43.19652557373047, 15.279611587524414},
                {-26.347064971923828, 15.6638765335083},
                {-29.253360748291016, 15.337305068969727},
                {20.823074340820312, 16.91697883605957},
                {15.737358093261719, 16.185678482055664},
                {-4.393898010253906, 16.264419555664062},
                {7.943290710449219, 16.64211082458496},
                {-22.95413589477539, 16.085451126098633},
                {16.892738342285156, 16.958566665649414},
                {62.177276611328125, 15.18337345123291},
                {63.00677490234375, 16.300081253051758},
                {-14.409660339355469, 15.900213241577148},
                {60.40730285644531, 16.03915023803711},
                {-2.8751144409179688, 15.004796981811523},
                {36.91961669921875, 15.653493881225586},
                {17.851669311523438, 16.134851455688477},
                {44.226837158203125, 15.9463472366333},
                {12.375930786132812, 16.122499465942383},
                {12.98492431640625, 15.57882308959961},
                {12.913101196289062, 16.3253116607666},
                {53.657325744628906, 15.65341854095459},
                {33.46363830566406, 16.540515899658203},
                {-9.160858154296875, 16.087100982666016},
                {-50.327674865722656, 15.999127388000488},
                {-18.560688018798828, 16.112123489379883},
                {-28.244056701660156, 15.505579948425293},
                {34.572792053222656, 16.894866943359375},
                {11.320846557617188, 16.27570152282715},
                {43.465728759765625, 16.712677001953125},
                {-68.32029724121094, 15.46212100982666},
                {-26.579654693603516, 15.149977684020996},
                {-38.09178924560547, 16.844799041748047},
                {59.400909423828125, 15.86121940612793},
                {32.326515197753906, 16.80014419555664},
                {31.446754455566406, 16.989776611328125},
                {-54.77592468261719, 16.07014274597168},
                {5.552482604980469, 15.1813383102417},
                {55.503273010253906, 15.174661636352539},
                {4.887641906738281, 16.758617401123047},
                {-33.30305862426758, 15.667923927307129},
                {25.601394653320312, 15.710980415344238},
                {-0.8909683227539062, 15.070981979370117},
                {-5.070686340332031, 16.01016616821289},
                {11.029472351074219, 16.83627700805664},
                {-33.43147277832031, 16.99748420715332},
                {-69.14775085449219, 15.16944408416748},
                {-4.461524963378906, 15.877532005310059},
                {43.991485595703125, 16.83439826965332},
                {-67.471435546875, 16.663166046142578},
                {-50.1323127746582, 16.601716995239258},
                {29.43743133544922, 16.460458755493164},
                {37.230377197265625, 16.02132797241211},
                {-22.282936096191406, 16.70659828186035},
            },
        },
        ["MP9"]={
            [1]={
                {6.2097320556640625, 20.392230987548828},
                {45.82421875, 21.617189407348633},
                {-62.260215759277344, 20.671062469482422},
                {27.673179626464844, 21.04257583618164},
                {-54.188255310058594, 20.243820190429688},
                {29.98761749267578, 20.6158504486084},
                {23.157386779785156, 20.585094451904297},
                {-61.70554733276367, 20.564311981201172},
                {-48.561065673828125, 21.988115310668945},
                {-66.16796112060547, 20.530855178833008},
                {-65.01213073730469, 21.487539291381836},
                {33.194679260253906, 21.95004653930664},
                {-39.509639739990234, 21.67894172668457},
                {68.34141540527344, 20.735401153564453},
                {-37.60768127441406, 21.95583152770996},
                {40.463409423828125, 21.771556854248047},
                {-3.760589599609375, 20.40037727355957},
                {62.05534362792969, 20.071836471557617},
                {61.869842529296875, 21.744508743286133},
                {-64.25399017333984, 21.944154739379883},
                {-18.170372009277344, 20.26527214050293},
                {-41.193519592285156, 21.111068725585938},
                {41.08570861816406, 20.29405403137207},
                {63.36650085449219, 21.420820236206055},
                {49.658973693847656, 21.714012145996094},
                {-16.824298858642578, 21.310077667236328},
                {47.581390380859375, 20.48941421508789},
                {-39.64289855957031, 21.297948837280273},
                {21.352447509765625, 20.890817642211914},
                {9.794143676757812, 20.58584976196289},
                {5.645195007324219, 20.617494583129883},
                {55.072723388671875, 20.165292739868164},
                {62.655853271484375, 20.85053825378418},
                {-29.82794952392578, 21.992786407470703},
                {-21.86455535888672, 21.32027816772461},
                {34.874244689941406, 20.44414520263672},
                {14.129936218261719, 21.291996002197266},
                {69.05203247070312, 20.21198272705078},
                {1.90216064453125, 20.607807159423828},
                {39.74681854248047, 20.216093063354492},
                {48.531211853027344, 21.48597526550293},
                {-50.6956787109375, 21.86677360534668},
                {24.76445770263672, 20.99198341369629},
                {-63.697998046875, 21.412904739379883},
                {-0.175933837890625, 21.184200286865234},
                {7.483489990234375, 21.960372924804688},
                {45.85044860839844, 21.723281860351562},
                {11.500762939453125, 20.298599243164062},
                {25.613555908203125, 20.876253128051758},
                {-42.57347869873047, 21.597126007080078},
                {-7.760524749755859, 20.780414581298828},
                {-13.976238250732422, 21.474929809570312},
                {-46.65403747558594, 21.395845413208008},
                {23.59819793701172, 20.40345001220703},
                {-40.93194580078125, 20.24095344543457},
                {48.83033752441406, 21.988208770751953},
                {-21.386821746826172, 20.795917510986328},
                {11.283500671386719, 21.83725357055664},
                {-12.970111846923828, 20.48025131225586},
                {-2.2347259521484375, 20.926298141479492},
                {60.80998229980469, 21.96221160888672},
                {-11.653621673583984, 20.902109146118164},
                {37.03797149658203, 20.322216033935547},
                {-24.41586685180664, 20.39522933959961},
            },
            [2]={
                {6.2097320556640625, 20.392230987548828},
                {45.82421875, 21.617189407348633},
                {-62.260215759277344, 20.671062469482422},
                {27.673179626464844, 21.04257583618164},
                {-54.188255310058594, 20.243820190429688},
                {29.98761749267578, 20.6158504486084},
                {23.157386779785156, 20.585094451904297},
                {-61.70554733276367, 20.564311981201172},
                {-48.561065673828125, 21.988115310668945},
                {-66.16796112060547, 20.530855178833008},
                {-65.01213073730469, 21.487539291381836},
                {33.194679260253906, 21.95004653930664},
                {-39.509639739990234, 21.67894172668457},
                {68.34141540527344, 20.735401153564453},
                {-37.60768127441406, 21.95583152770996},
                {40.463409423828125, 21.771556854248047},
                {-3.760589599609375, 20.40037727355957},
                {62.05534362792969, 20.071836471557617},
                {61.869842529296875, 21.744508743286133},
                {-64.25399017333984, 21.944154739379883},
                {-18.170372009277344, 20.26527214050293},
                {-41.193519592285156, 21.111068725585938},
                {41.08570861816406, 20.29405403137207},
                {63.36650085449219, 21.420820236206055},
                {49.658973693847656, 21.714012145996094},
                {-16.824298858642578, 21.310077667236328},
                {47.581390380859375, 20.48941421508789},
                {-39.64289855957031, 21.297948837280273},
                {21.352447509765625, 20.890817642211914},
                {9.794143676757812, 20.58584976196289},
                {5.645195007324219, 20.617494583129883},
                {55.072723388671875, 20.165292739868164},
                {62.655853271484375, 20.85053825378418},
                {-29.82794952392578, 21.992786407470703},
                {-21.86455535888672, 21.32027816772461},
                {34.874244689941406, 20.44414520263672},
                {14.129936218261719, 21.291996002197266},
                {69.05203247070312, 20.21198272705078},
                {1.90216064453125, 20.607807159423828},
                {39.74681854248047, 20.216093063354492},
                {48.531211853027344, 21.48597526550293},
                {-50.6956787109375, 21.86677360534668},
                {24.76445770263672, 20.99198341369629},
                {-63.697998046875, 21.412904739379883},
                {-0.175933837890625, 21.184200286865234},
                {7.483489990234375, 21.960372924804688},
                {45.85044860839844, 21.723281860351562},
                {11.500762939453125, 20.298599243164062},
                {25.613555908203125, 20.876253128051758},
                {-42.57347869873047, 21.597126007080078},
                {-7.760524749755859, 20.780414581298828},
                {-13.976238250732422, 21.474929809570312},
                {-46.65403747558594, 21.395845413208008},
                {23.59819793701172, 20.40345001220703},
                {-40.93194580078125, 20.24095344543457},
                {48.83033752441406, 21.988208770751953},
                {-21.386821746826172, 20.795917510986328},
                {11.283500671386719, 21.83725357055664},
                {-12.970111846923828, 20.48025131225586},
                {-2.2347259521484375, 20.926298141479492},
                {60.80998229980469, 21.96221160888672},
                {-11.653621673583984, 20.902109146118164},
                {37.03797149658203, 20.322216033935547},
                {-24.41586685180664, 20.39522933959961},
            },
        },
        ["P2000"]={
            [1]={
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
            },
            [2]={
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
                {0, 26},
            },
        },
        ["P250"]={
            [1]={
                {4.366689682006836, 25.099079132080078},
                {6.034097671508789, 24.694902420043945},
                {-5.594223499298096, 28.339412689208984},
                {-9.051004409790039, 24.643577575683594},
                {-2.1117515563964844, 26.35281753540039},
                {8.067605972290039, 25.64372444152832},
                {1.577500343322754, 23.787851333618164},
                {5.132107734680176, 27.232954025268555},
                {-5.955970764160156, 26.495960235595703},
                {5.763057708740234, 28.08147621154785},
                {-0.2238454818725586, 24.689146041870117},
                {-8.723806381225586, 27.475019454956055},
                {-5.796573162078857, 24.55839729309082},
                {-4.296905994415283, 25.79444122314453},
                {-3.2768630981445312, 24.521230697631836},
                {-9.551265716552734, 28.609455108642578},
                {-9.667755126953125, 28.900070190429688},
                {9.06440544128418, 27.644393920898438},
                {5.449553489685059, 24.8707275390625},
                {-8.128498077392578, 27.166568756103516},
                {-9.357101440429688, 26.080245971679688},
                {-7.751791954040527, 24.597814559936523},
                {8.420875549316406, 23.4599666595459},
                {5.242072105407715, 24.332195281982422},
                {-1.0115537643432617, 27.298871994018555},
                {3.514698028564453, 28.234336853027344},
                {4.889355659484863, 24.517953872680664},
                {-1.941488265991211, 26.56903076171875},
                {-2.9456400871276855, 25.40001678466797},
                {-0.6497936248779297, 25.0689640045166},
                {4.122779846191406, 26.06882095336914},
                {-3.7387986183166504, 28.13568878173828},
                {4.744955062866211, 28.53798484802246},
                {9.419486999511719, 24.00493621826172},
                {5.389726638793945, 24.995845794677734},
                {-0.5686779022216797, 24.620563507080078},
                {6.394916534423828, 25.350906372070312},
                {-8.450785636901855, 23.993276596069336},
                {-6.09909725189209, 23.26275634765625},
                {-8.474072456359863, 28.302364349365234},
                {-9.229682922363281, 26.486984252929688},
                {-3.4220223426818848, 23.42671012878418},
                {2.4407854080200195, 25.679492950439453},
                {7.649944305419922, 26.680490493774414},
                {4.283499717712402, 28.85121726989746},
                {0.6029567718505859, 24.408153533935547},
                {3.874391555786133, 23.461902618408203},
                {-8.697311401367188, 25.125919342041016},
                {-7.373743057250977, 25.91370391845703},
                {-4.230657577514648, 27.209590911865234},
                {-9.665193557739258, 25.670732498168945},
                {-7.224671840667725, 23.318218231201172},
                {3.375807762145996, 24.66849708557129},
                {-4.665866851806641, 23.79153823852539},
                {-7.850193023681641, 26.602928161621094},
                {2.1831111907958984, 28.58488655090332},
                {8.945117950439453, 28.974407196044922},
                {7.292020797729492, 26.666812896728516},
                {-6.015244007110596, 25.470964431762695},
                {-6.9529852867126465, 27.879602432250977},
                {0.7693519592285156, 25.70531463623047},
                {1.1680936813354492, 24.886930465698242},
                {-7.950776100158691, 26.482452392578125},
                {-2.798116683959961, 25.79135513305664},
            },
            [2]={
                {4.366689682006836, 25.099079132080078},
                {6.034097671508789, 24.694902420043945},
                {-5.594223499298096, 28.339412689208984},
                {-9.051004409790039, 24.643577575683594},
                {-2.1117515563964844, 26.35281753540039},
                {8.067605972290039, 25.64372444152832},
                {1.577500343322754, 23.787851333618164},
                {5.132107734680176, 27.232954025268555},
                {-5.955970764160156, 26.495960235595703},
                {5.763057708740234, 28.08147621154785},
                {-0.2238454818725586, 24.689146041870117},
                {-8.723806381225586, 27.475019454956055},
                {-5.796573162078857, 24.55839729309082},
                {-4.296905994415283, 25.79444122314453},
                {-3.2768630981445312, 24.521230697631836},
                {-9.551265716552734, 28.609455108642578},
                {-9.667755126953125, 28.900070190429688},
                {9.06440544128418, 27.644393920898438},
                {5.449553489685059, 24.8707275390625},
                {-8.128498077392578, 27.166568756103516},
                {-9.357101440429688, 26.080245971679688},
                {-7.751791954040527, 24.597814559936523},
                {8.420875549316406, 23.4599666595459},
                {5.242072105407715, 24.332195281982422},
                {-1.0115537643432617, 27.298871994018555},
                {3.514698028564453, 28.234336853027344},
                {4.889355659484863, 24.517953872680664},
                {-1.941488265991211, 26.56903076171875},
                {-2.9456400871276855, 25.40001678466797},
                {-0.6497936248779297, 25.0689640045166},
                {4.122779846191406, 26.06882095336914},
                {-3.7387986183166504, 28.13568878173828},
                {4.744955062866211, 28.53798484802246},
                {9.419486999511719, 24.00493621826172},
                {5.389726638793945, 24.995845794677734},
                {-0.5686779022216797, 24.620563507080078},
                {6.394916534423828, 25.350906372070312},
                {-8.450785636901855, 23.993276596069336},
                {-6.09909725189209, 23.26275634765625},
                {-8.474072456359863, 28.302364349365234},
                {-9.229682922363281, 26.486984252929688},
                {-3.4220223426818848, 23.42671012878418},
                {2.4407854080200195, 25.679492950439453},
                {7.649944305419922, 26.680490493774414},
                {4.283499717712402, 28.85121726989746},
                {0.6029567718505859, 24.408153533935547},
                {3.874391555786133, 23.461902618408203},
                {-8.697311401367188, 25.125919342041016},
                {-7.373743057250977, 25.91370391845703},
                {-4.230657577514648, 27.209590911865234},
                {-9.665193557739258, 25.670732498168945},
                {-7.224671840667725, 23.318218231201172},
                {3.375807762145996, 24.66849708557129},
                {-4.665866851806641, 23.79153823852539},
                {-7.850193023681641, 26.602928161621094},
                {2.1831111907958984, 28.58488655090332},
                {8.945117950439453, 28.974407196044922},
                {7.292020797729492, 26.666812896728516},
                {-6.015244007110596, 25.470964431762695},
                {-6.9529852867126465, 27.879602432250977},
                {0.7693519592285156, 25.70531463623047},
                {1.1680936813354492, 24.886930465698242},
                {-7.950776100158691, 26.482452392578125},
                {-2.798116683959961, 25.79135513305664},
            },
        },
        ["P90"]={
            [1]={
                {40.27735900878906, 15.314276695251465},
                {-31.255149841308594, 16.07284164428711},
                {-26.336509704589844, 16.646638870239258},
                {41.51318359375, 16.169857025146484},
                {58.640655517578125, 16.396814346313477},
                {46.03633117675781, 15.693007469177246},
                {14.560577392578125, 16.68071937561035},
                {-49.356163024902344, 15.638493537902832},
                {-0.3971405029296875, 15.469781875610352},
                {16.862953186035156, 16.99239730834961},
                {-4.400276184082031, 16.61699104309082},
                {25.954574584960938, 15.3228759765625},
                {54.46980285644531, 15.267839431762695},
                {1.293060302734375, 16.603883743286133},
                {31.07581329345703, 16.702245712280273},
                {49.36347198486328, 16.786359786987305},
                {-59.199867248535156, 16.15669822692871},
                {-21.416706085205078, 15.585112571716309},
                {13.63470458984375, 15.572334289550781},
                {-26.816558837890625, 15.576221466064453},
                {-30.68114471435547, 16.19960594177246},
                {-45.94928741455078, 15.014883995056152},
                {48.882568359375, 16.350330352783203},
                {-48.767120361328125, 16.11164665222168},
                {53.886688232421875, 16.018449783325195},
                {31.28662109375, 15.40600872039795},
                {55.58331298828125, 16.398326873779297},
                {-37.512306213378906, 16.81987190246582},
                {-10.631134033203125, 15.755732536315918},
                {41.791786193847656, 15.918569564819336},
                {14.104301452636719, 16.172056198120117},
                {-25.12201690673828, 16.465002059936523},
                {-45.144874572753906, 15.745573043823242},
                {14.2674560546875, 15.34122085571289},
                {26.787559509277344, 16.17737579345703},
                {-6.935024261474609, 15.539200782775879},
                {55.311004638671875, 16.939023971557617},
                {15.352783203125, 15.7259521484375},
                {-21.450538635253906, 16.2712345123291},
                {-29.284961700439453, 15.457773208618164},
                {-58.31938552856445, 16.09553337097168},
                {18.452308654785156, 15.986059188842773},
                {-50.60883331298828, 16.969491958618164},
                {-43.58940124511719, 16.715471267700195},
                {-20.54425048828125, 16.65032386779785},
                {-54.13570022583008, 16.166845321655273},
                {21.896224975585938, 15.325815200805664},
                {5.16082763671875, 16.273040771484375},
                {-69.4337158203125, 15.838859558105469},
                {-27.215591430664062, 15.689155578613281},
                {52.23966979980469, 16.812562942504883},
                {-33.90415954589844, 16.25889778137207},
                {54.74488067626953, 15.303943634033203},
                {-54.72173309326172, 15.481231689453125},
                {-24.78537368774414, 16.900049209594727},
                {-35.42525100708008, 15.922727584838867},
                {-50.086387634277344, 15.252479553222656},
                {-57.19285202026367, 15.032323837280273},
                {17.156936645507812, 16.18422508239746},
                {-65.55848693847656, 15.630552291870117},
                {-50.27470397949219, 15.996447563171387},
                {67.53526306152344, 15.31184196472168},
                {-60.089054107666016, 16.298538208007812},
                {-31.560455322265625, 15.93131160736084},
            },
            [2]={
                {40.27735900878906, 15.314276695251465},
                {-31.255149841308594, 16.07284164428711},
                {-26.336509704589844, 16.646638870239258},
                {41.51318359375, 16.169857025146484},
                {58.640655517578125, 16.396814346313477},
                {46.03633117675781, 15.693007469177246},
                {14.560577392578125, 16.68071937561035},
                {-49.356163024902344, 15.638493537902832},
                {-0.3971405029296875, 15.469781875610352},
                {16.862953186035156, 16.99239730834961},
                {-4.400276184082031, 16.61699104309082},
                {25.954574584960938, 15.3228759765625},
                {54.46980285644531, 15.267839431762695},
                {1.293060302734375, 16.603883743286133},
                {31.07581329345703, 16.702245712280273},
                {49.36347198486328, 16.786359786987305},
                {-59.199867248535156, 16.15669822692871},
                {-21.416706085205078, 15.585112571716309},
                {13.63470458984375, 15.572334289550781},
                {-26.816558837890625, 15.576221466064453},
                {-30.68114471435547, 16.19960594177246},
                {-45.94928741455078, 15.014883995056152},
                {48.882568359375, 16.350330352783203},
                {-48.767120361328125, 16.11164665222168},
                {53.886688232421875, 16.018449783325195},
                {31.28662109375, 15.40600872039795},
                {55.58331298828125, 16.398326873779297},
                {-37.512306213378906, 16.81987190246582},
                {-10.631134033203125, 15.755732536315918},
                {41.791786193847656, 15.918569564819336},
                {14.104301452636719, 16.172056198120117},
                {-25.12201690673828, 16.465002059936523},
                {-45.144874572753906, 15.745573043823242},
                {14.2674560546875, 15.34122085571289},
                {26.787559509277344, 16.17737579345703},
                {-6.935024261474609, 15.539200782775879},
                {55.311004638671875, 16.939023971557617},
                {15.352783203125, 15.7259521484375},
                {-21.450538635253906, 16.2712345123291},
                {-29.284961700439453, 15.457773208618164},
                {-58.31938552856445, 16.09553337097168},
                {18.452308654785156, 15.986059188842773},
                {-50.60883331298828, 16.969491958618164},
                {-43.58940124511719, 16.715471267700195},
                {-20.54425048828125, 16.65032386779785},
                {-54.13570022583008, 16.166845321655273},
                {21.896224975585938, 15.325815200805664},
                {5.16082763671875, 16.273040771484375},
                {-69.4337158203125, 15.838859558105469},
                {-27.215591430664062, 15.689155578613281},
                {52.23966979980469, 16.812562942504883},
                {-33.90415954589844, 16.25889778137207},
                {54.74488067626953, 15.303943634033203},
                {-54.72173309326172, 15.481231689453125},
                {-24.78537368774414, 16.900049209594727},
                {-35.42525100708008, 15.922727584838867},
                {-50.086387634277344, 15.252479553222656},
                {-57.19285202026367, 15.032323837280273},
                {17.156936645507812, 16.18422508239746},
                {-65.55848693847656, 15.630552291870117},
                {-50.27470397949219, 15.996447563171387},
                {67.53526306152344, 15.31184196472168},
                {-60.089054107666016, 16.298538208007812},
                {-31.560455322265625, 15.93131160736084},
            },
        },
        ["PPSH-41"]={
            [1]={
                {13.81585693359375, 17.124305725097656},
                {52.828636169433594, 17.007061004638672},
                {10.949630737304688, 17.00786018371582},
                {42.89313507080078, 17.617029190063477},
                {48.16826629638672, 17.67209815979004},
                {-38.89759063720703, 18.754161834716797},
                {-19.772541046142578, 18.93719482421875},
                {23.856643676757812, 17.690568923950195},
                {-65.072265625, 17.88800621032715},
                {-19.959793090820312, 18.816030502319336},
                {-1.3868942260742188, 17.949289321899414},
                {-59.56005096435547, 18.016704559326172},
                {40.98271179199219, 18.67657470703125},
                {66.55401611328125, 18.11663818359375},
                {-56.965492248535156, 18.303260803222656},
                {-43.610477447509766, 17.182519912719727},
                {1.06396484375, 18.8930606842041},
                {10.472282409667969, 18.642446517944336},
                {-41.97419738769531, 18.560680389404297},
                {-41.869117736816406, 17.811830520629883},
                {-49.10063552856445, 17.917572021484375},
                {-20.272769927978516, 18.508373260498047},
                {-39.27586364746094, 17.451465606689453},
                {-42.51144027709961, 17.865686416625977},
                {-24.292800903320312, 17.89096450805664},
                {-17.073524475097656, 18.576208114624023},
                {-23.85089111328125, 17.95427703857422},
                {-25.804649353027344, 17.98040771484375},
                {48.989845275878906, 18.403635025024414},
                {-54.05376434326172, 18.63913917541504},
                {-8.738811492919922, 17.52408218383789},
                {-55.990196228027344, 18.927753448486328},
                {58.5780029296875, 18.22414207458496},
                {-61.982975006103516, 17.038597106933594},
                {-29.051742553710938, 17.19512176513672},
                {43.422813415527344, 17.783660888671875},
                {-51.45446014404297, 18.33984375},
                {27.65021514892578, 18.295169830322266},
                {-37.93185806274414, 17.002803802490234},
                {-66.30823516845703, 17.303190231323242},
                {-32.93718338012695, 18.593122482299805},
                {-52.54358673095703, 18.4239444732666},
                {-28.646724700927734, 17.392183303833008},
                {9.294242858886719, 18.58046531677246},
                {-49.49280548095703, 18.730758666992188},
                {-63.33071517944336, 18.453920364379883},
                {-54.230621337890625, 18.777942657470703},
                {55.764556884765625, 18.279247283935547},
                {-5.481971740722656, 17.21857452392578},
                {-49.744773864746094, 17.62223243713379},
                {-41.22641372680664, 17.53806495666504},
                {-8.549381256103516, 17.566781997680664},
                {-30.52094268798828, 18.045135498046875},
                {-59.463401794433594, 17.350934982299805},
                {43.61481475830078, 17.51886749267578},
                {-1.4636306762695312, 17.7659969329834},
                {19.94805908203125, 17.153898239135742},
                {65.56121826171875, 17.817611694335938},
                {-31.661998748779297, 18.35769271850586},
                {-15.237022399902344, 18.765878677368164},
                {-47.342132568359375, 17.247108459472656},
                {64.35203552246094, 17.433589935302734},
                {-5.4644775390625, 18.581783294677734},
                {11.046890258789062, 18.26890754699707},
            },
            [2]={
                {13.81585693359375, 17.124305725097656},
                {52.828636169433594, 17.007061004638672},
                {10.949630737304688, 17.00786018371582},
                {42.89313507080078, 17.617029190063477},
                {48.16826629638672, 17.67209815979004},
                {-38.89759063720703, 18.754161834716797},
                {-19.772541046142578, 18.93719482421875},
                {23.856643676757812, 17.690568923950195},
                {-65.072265625, 17.88800621032715},
                {-19.959793090820312, 18.816030502319336},
                {-1.3868942260742188, 17.949289321899414},
                {-59.56005096435547, 18.016704559326172},
                {40.98271179199219, 18.67657470703125},
                {66.55401611328125, 18.11663818359375},
                {-56.965492248535156, 18.303260803222656},
                {-43.610477447509766, 17.182519912719727},
                {1.06396484375, 18.8930606842041},
                {10.472282409667969, 18.642446517944336},
                {-41.97419738769531, 18.560680389404297},
                {-41.869117736816406, 17.811830520629883},
                {-49.10063552856445, 17.917572021484375},
                {-20.272769927978516, 18.508373260498047},
                {-39.27586364746094, 17.451465606689453},
                {-42.51144027709961, 17.865686416625977},
                {-24.292800903320312, 17.89096450805664},
                {-17.073524475097656, 18.576208114624023},
                {-23.85089111328125, 17.95427703857422},
                {-25.804649353027344, 17.98040771484375},
                {48.989845275878906, 18.403635025024414},
                {-54.05376434326172, 18.63913917541504},
                {-8.738811492919922, 17.52408218383789},
                {-55.990196228027344, 18.927753448486328},
                {58.5780029296875, 18.22414207458496},
                {-61.982975006103516, 17.038597106933594},
                {-29.051742553710938, 17.19512176513672},
                {43.422813415527344, 17.783660888671875},
                {-51.45446014404297, 18.33984375},
                {27.65021514892578, 18.295169830322266},
                {-37.93185806274414, 17.002803802490234},
                {-66.30823516845703, 17.303190231323242},
                {-32.93718338012695, 18.593122482299805},
                {-52.54358673095703, 18.4239444732666},
                {-28.646724700927734, 17.392183303833008},
                {9.294242858886719, 18.58046531677246},
                {-49.49280548095703, 18.730758666992188},
                {-63.33071517944336, 18.453920364379883},
                {-54.230621337890625, 18.777942657470703},
                {55.764556884765625, 18.279247283935547},
                {-5.481971740722656, 17.21857452392578},
                {-49.744773864746094, 17.62223243713379},
                {-41.22641372680664, 17.53806495666504},
                {-8.549381256103516, 17.566781997680664},
                {-30.52094268798828, 18.045135498046875},
                {-59.463401794433594, 17.350934982299805},
                {43.61481475830078, 17.51886749267578},
                {-1.4636306762695312, 17.7659969329834},
                {19.94805908203125, 17.153898239135742},
                {65.56121826171875, 17.817611694335938},
                {-31.661998748779297, 18.35769271850586},
                {-15.237022399902344, 18.765878677368164},
                {-47.342132568359375, 17.247108459472656},
                {64.35203552246094, 17.433589935302734},
                {-5.4644775390625, 18.581783294677734},
                {11.046890258789062, 18.26890754699707},
            },
        },
        ["Remington 870"]={
            [1]={
                {-13.0718994140625, 129.96148681640625},
                {-1.3192024230957031, 145.11642456054688},
                {-10.972860336303711, 139.5939483642578},
                {16.937877655029297, 126.57160949707031},
                {-16.70810317993164, 121.64250946044922},
                {-15.035966873168945, 154.5662384033203},
                {-17.4959659576416, 158.91665649414062},
                {11.359273910522461, 121.99760437011719},
                {-8.041573524475098, 157.10671997070312},
                {-4.668239593505859, 137.4077911376953},
                {-3.879711151123047, 128.0784912109375},
                {1.5148754119873047, 153.50262451171875},
                {-14.693256378173828, 123.0887680053711},
                {-3.071043014526367, 137.7339324951172},
                {4.449275970458984, 162.51927185058594},
                {-19.16195297241211, 157.71554565429688},
                {-12.700277328491211, 163.87860107421875},
                {-4.880060195922852, 142.7303924560547},
                {11.742839813232422, 147.1974639892578},
                {0.562835693359375, 164.05438232421875},
                {-2.8393096923828125, 136.81637573242188},
                {12.878231048583984, 164.3846893310547},
                {-6.171924591064453, 128.96246337890625},
                {18.592082977294922, 164.52377319335938},
                {-11.900647163391113, 121.55841064453125},
                {-16.18019676208496, 148.79443359375},
                {15.85159683227539, 131.0890350341797},
                {-9.579626083374023, 162.50881958007812},
                {-5.066242218017578, 127.40433502197266},
                {9.640220642089844, 134.31948852539062},
                {0.2301006317138672, 125.30744171142578},
                {19.05499267578125, 155.82664489746094},
                {12.078620910644531, 135.4400177001953},
                {-6.296613693237305, 124.3289794921875},
                {-15.927948951721191, 148.70416259765625},
                {17.25482177734375, 164.18331909179688},
                {-5.681375503540039, 149.47213745117188},
                {-1.3768177032470703, 134.25926208496094},
                {-16.3695068359375, 162.10113525390625},
                {19.833961486816406, 131.314208984375},
                {12.589649200439453, 142.05413818359375},
                {13.095260620117188, 148.622802734375},
                {8.201946258544922, 154.48486328125},
                {13.717147827148438, 127.97853088378906},
                {-7.563816070556641, 133.11221313476562},
                {-5.805954933166504, 155.9829864501953},
                {10.251861572265625, 160.4563446044922},
                {1.750020980834961, 149.7197723388672},
                {5.625822067260742, 142.5439453125},
                {-8.563910484313965, 123.61457824707031},
                {-16.8076171875, 146.96043395996094},
                {-3.3373584747314453, 130.3020782470703},
                {19.443782806396484, 143.30068969726562},
                {-2.2987327575683594, 154.15452575683594},
                {-8.373703002929688, 129.96914672851562},
                {-4.101253509521484, 142.68931579589844},
                {-6.809772491455078, 147.2369842529297},
                {5.408695220947266, 134.14300537109375},
                {-6.462143898010254, 152.46609497070312},
                {-6.8200225830078125, 151.04299926757812},
                {-1.7721271514892578, 134.57215881347656},
                {6.659564971923828, 164.80506896972656},
                {-9.766294479370117, 152.17445373535156},
                {9.79771614074707, 152.1696319580078},
            },
            [2]={
                {-13.0718994140625, 129.96148681640625},
                {-1.3192024230957031, 145.11642456054688},
                {-10.972860336303711, 139.5939483642578},
                {16.937877655029297, 126.57160949707031},
                {-16.70810317993164, 121.64250946044922},
                {-15.035966873168945, 154.5662384033203},
                {-17.4959659576416, 158.91665649414062},
                {11.359273910522461, 121.99760437011719},
                {-8.041573524475098, 157.10671997070312},
                {-4.668239593505859, 137.4077911376953},
                {-3.879711151123047, 128.0784912109375},
                {1.5148754119873047, 153.50262451171875},
                {-14.693256378173828, 123.0887680053711},
                {-3.071043014526367, 137.7339324951172},
                {4.449275970458984, 162.51927185058594},
                {-19.16195297241211, 157.71554565429688},
                {-12.700277328491211, 163.87860107421875},
                {-4.880060195922852, 142.7303924560547},
                {11.742839813232422, 147.1974639892578},
                {0.562835693359375, 164.05438232421875},
                {-2.8393096923828125, 136.81637573242188},
                {12.878231048583984, 164.3846893310547},
                {-6.171924591064453, 128.96246337890625},
                {18.592082977294922, 164.52377319335938},
                {-11.900647163391113, 121.55841064453125},
                {-16.18019676208496, 148.79443359375},
                {15.85159683227539, 131.0890350341797},
                {-9.579626083374023, 162.50881958007812},
                {-5.066242218017578, 127.40433502197266},
                {9.640220642089844, 134.31948852539062},
                {0.2301006317138672, 125.30744171142578},
                {19.05499267578125, 155.82664489746094},
                {12.078620910644531, 135.4400177001953},
                {-6.296613693237305, 124.3289794921875},
                {-15.927948951721191, 148.70416259765625},
                {17.25482177734375, 164.18331909179688},
                {-5.681375503540039, 149.47213745117188},
                {-1.3768177032470703, 134.25926208496094},
                {-16.3695068359375, 162.10113525390625},
                {19.833961486816406, 131.314208984375},
                {12.589649200439453, 142.05413818359375},
                {13.095260620117188, 148.622802734375},
                {8.201946258544922, 154.48486328125},
                {13.717147827148438, 127.97853088378906},
                {-7.563816070556641, 133.11221313476562},
                {-5.805954933166504, 155.9829864501953},
                {10.251861572265625, 160.4563446044922},
                {1.750020980834961, 149.7197723388672},
                {5.625822067260742, 142.5439453125},
                {-8.563910484313965, 123.61457824707031},
                {-16.8076171875, 146.96043395996094},
                {-3.3373584747314453, 130.3020782470703},
                {19.443782806396484, 143.30068969726562},
                {-2.2987327575683594, 154.15452575683594},
                {-8.373703002929688, 129.96914672851562},
                {-4.101253509521484, 142.68931579589844},
                {-6.809772491455078, 147.2369842529297},
                {5.408695220947266, 134.14300537109375},
                {-6.462143898010254, 152.46609497070312},
                {-6.8200225830078125, 151.04299926757812},
                {-1.7721271514892578, 134.57215881347656},
                {6.659564971923828, 164.80506896972656},
                {-9.766294479370117, 152.17445373535156},
                {9.79771614074707, 152.1696319580078},
            },
        },
        ["SCAR-20"]={
            [1]={
                {18.488677978515625, 28.84880828857422},
                {-21.613842010498047, 34.42043685913086},
                {-21.9462890625, 34.859107971191406},
                {23.736160278320312, 34.82902908325195},
                {28.480880737304688, 33.04637145996094},
                {-23.127376556396484, 30.305828094482422},
                {9.658843994140625, 30.68528938293457},
                {-3.069049835205078, 33.45647430419922},
                {-23.77546501159668, 33.3831787109375},
                {25.356277465820312, 27.045452117919922},
                {-4.918804168701172, 29.113069534301758},
                {-17.829572677612305, 27.8227481842041},
                {-17.020030975341797, 33.030982971191406},
                {-5.707271575927734, 30.894287109375},
                {-19.459930419921875, 30.91690444946289},
                {0.4161720275878906, 34.77827072143555},
                {10.227542877197266, 29.368444442749023},
                {-2.846303939819336, 28.963430404663086},
                {5.760036468505859, 28.5872745513916},
                {-8.128320693969727, 30.292367935180664},
                {4.880027770996094, 32.33441925048828},
                {-20.34320831298828, 27.61673927307129},
                {-22.04100227355957, 30.915498733520508},
                {11.531013488769531, 27.54142189025879},
                {14.24755859375, 28.093385696411133},
                {-1.2753562927246094, 29.011960983276367},
                {-1.344961166381836, 31.92749786376953},
                {19.575637817382812, 30.63478660583496},
                {1.7372589111328125, 31.228435516357422},
                {-29.27865982055664, 32.61983871459961},
                {22.676273345947266, 30.750701904296875},
                {-28.081787109375, 30.583467483520508},
                {1.9224567413330078, 34.54969787597656},
                {-6.405780792236328, 34.61421203613281},
                {17.069862365722656, 34.24544143676758},
                {15.11541748046875, 31.977903366088867},
                {-10.595273971557617, 33.83736801147461},
                {18.777725219726562, 31.6954402923584},
                {4.507984161376953, 32.90645217895508},
                {-11.259288787841797, 27.228252410888672},
                {12.080162048339844, 29.833463668823242},
                {-15.549398422241211, 28.086606979370117},
                {5.137561798095703, 32.76266860961914},
                {8.62887954711914, 29.664697647094727},
                {-15.564651489257812, 29.998004913330078},
                {-24.943626403808594, 31.018951416015625},
                {-26.4204158782959, 28.10127067565918},
                {-4.050289154052734, 33.8336181640625},
                {4.900653839111328, 34.57276916503906},
                {-24.79656410217285, 30.715160369873047},
                {8.018173217773438, 32.062591552734375},
                {2.1909217834472656, 31.19005584716797},
                {-24.714387893676758, 32.816558837890625},
                {-3.4016799926757812, 33.904998779296875},
                {29.12118148803711, 30.295846939086914},
                {24.805683135986328, 33.141109466552734},
                {26.333534240722656, 29.254169464111328},
                {5.609935760498047, 33.63261032104492},
                {-14.6965970993042, 27.474103927612305},
                {5.284996032714844, 28.34356117248535},
                {-15.092863082885742, 33.68468475341797},
                {9.254634857177734, 28.71062469482422},
                {27.730377197265625, 27.787267684936523},
                {-9.728572845458984, 33.94702911376953},
            },
            [2]={
                {18.488677978515625, 28.84880828857422},
                {-21.613842010498047, 34.42043685913086},
                {-21.9462890625, 34.859107971191406},
                {23.736160278320312, 34.82902908325195},
                {28.480880737304688, 33.04637145996094},
                {-23.127376556396484, 30.305828094482422},
                {9.658843994140625, 30.68528938293457},
                {-3.069049835205078, 33.45647430419922},
                {-23.77546501159668, 33.3831787109375},
                {25.356277465820312, 27.045452117919922},
                {-4.918804168701172, 29.113069534301758},
                {-17.829572677612305, 27.8227481842041},
                {-17.020030975341797, 33.030982971191406},
                {-5.707271575927734, 30.894287109375},
                {-19.459930419921875, 30.91690444946289},
                {0.4161720275878906, 34.77827072143555},
                {10.227542877197266, 29.368444442749023},
                {-2.846303939819336, 28.963430404663086},
                {5.760036468505859, 28.5872745513916},
                {-8.128320693969727, 30.292367935180664},
                {4.880027770996094, 32.33441925048828},
                {-20.34320831298828, 27.61673927307129},
                {-22.04100227355957, 30.915498733520508},
                {11.531013488769531, 27.54142189025879},
                {14.24755859375, 28.093385696411133},
                {-1.2753562927246094, 29.011960983276367},
                {-1.344961166381836, 31.92749786376953},
                {19.575637817382812, 30.63478660583496},
                {1.7372589111328125, 31.228435516357422},
                {-29.27865982055664, 32.61983871459961},
                {22.676273345947266, 30.750701904296875},
                {-28.081787109375, 30.583467483520508},
                {1.9224567413330078, 34.54969787597656},
                {-6.405780792236328, 34.61421203613281},
                {17.069862365722656, 34.24544143676758},
                {15.11541748046875, 31.977903366088867},
                {-10.595273971557617, 33.83736801147461},
                {18.777725219726562, 31.6954402923584},
                {4.507984161376953, 32.90645217895508},
                {-11.259288787841797, 27.228252410888672},
                {12.080162048339844, 29.833463668823242},
                {-15.549398422241211, 28.086606979370117},
                {5.137561798095703, 32.76266860961914},
                {8.62887954711914, 29.664697647094727},
                {-15.564651489257812, 29.998004913330078},
                {-24.943626403808594, 31.018951416015625},
                {-26.4204158782959, 28.10127067565918},
                {-4.050289154052734, 33.8336181640625},
                {4.900653839111328, 34.57276916503906},
                {-24.79656410217285, 30.715160369873047},
                {8.018173217773438, 32.062591552734375},
                {2.1909217834472656, 31.19005584716797},
                {-24.714387893676758, 32.816558837890625},
                {-3.4016799926757812, 33.904998779296875},
                {29.12118148803711, 30.295846939086914},
                {24.805683135986328, 33.141109466552734},
                {26.333534240722656, 29.254169464111328},
                {5.609935760498047, 33.63261032104492},
                {-14.6965970993042, 27.474103927612305},
                {5.284996032714844, 28.34356117248535},
                {-15.092863082885742, 33.68468475341797},
                {9.254634857177734, 28.71062469482422},
                {27.730377197265625, 27.787267684936523},
                {-9.728572845458984, 33.94702911376953},
            },
        },
        ["SG 553"]={
            [1]={
                {24.626930236816406, 29.48440170288086},
                {59.106712341308594, 27.574615478515625},
                {-3.0167999267578125, 27.03894805908203},
                {13.767158508300781, 28.559555053710938},
                {16.47985076904297, 29.534217834472656},
                {13.462196350097656, 29.040372848510742},
                {55.00920867919922, 26.563894271850586},
                {-37.339599609375, 28.82538604736328},
                {52.49403381347656, 27.361482620239258},
                {34.90299987792969, 28.32449722290039},
                {13.558525085449219, 27.327110290527344},
                {6.290580749511719, 27.93585777282715},
                {40.308998107910156, 29.547231674194336},
                {2.7405166625976562, 29.950082778930664},
                {57.4586181640625, 28.9794921875},
                {59.784881591796875, 26.339086532592773},
                {42.736663818359375, 28.90973472595215},
                {31.034812927246094, 26.751461029052734},
                {-52.4138298034668, 26.23324966430664},
                {-44.847511291503906, 26.106399536132812},
                {-32.13880920410156, 26.766094207763672},
                {15.358978271484375, 29.584583282470703},
                {-25.67229461669922, 29.824504852294922},
                {-6.293617248535156, 27.6072998046875},
                {-53.03978729248047, 29.48162078857422},
                {-52.95285415649414, 29.565176010131836},
                {30.02776336669922, 27.57354164123535},
                {-9.871662139892578, 27.8909912109375},
                {51.824737548828125, 26.19386100769043},
                {59.95832824707031, 26.733755111694336},
                {7.437538146972656, 29.731761932373047},
                {25.537940979003906, 28.02464485168457},
                {45.711273193359375, 26.65315818786621},
                {26.752464294433594, 26.0465030670166},
                {-53.69267272949219, 27.20536994934082},
                {-43.358604431152344, 29.591135025024414},
                {58.112571716308594, 28.663110733032227},
                {9.696945190429688, 27.6380672454834},
                {-36.2562255859375, 26.980022430419922},
                {-12.739368438720703, 27.76335906982422},
                {-9.368110656738281, 29.54892349243164},
                {-12.312152862548828, 28.34356689453125},
                {26.777320861816406, 29.353261947631836},
                {58.29560852050781, 26.321758270263672},
                {18.394981384277344, 29.222408294677734},
                {5.789794921875, 27.622119903564453},
                {30.834434509277344, 27.624189376831055},
                {9.010963439941406, 26.474599838256836},
                {33.324371337890625, 28.241195678710938},
                {6.340751647949219, 28.472431182861328},
                {29.51056671142578, 26.609159469604492},
                {27.63775634765625, 27.13580322265625},
                {-36.8330078125, 28.763582229614258},
                {-29.38547706604004, 26.440950393676758},
                {28.18958282470703, 28.371814727783203},
                {-53.74021530151367, 29.540714263916016},
                {-2.0830116271972656, 28.054075241088867},
                {38.280364990234375, 28.13009262084961},
                {4.942405700683594, 29.915639877319336},
                {-45.599056243896484, 27.994735717773438},
                {-7.419330596923828, 26.31857681274414},
                {56.64404296875, 26.32050323486328},
                {-40.03410720825195, 28.596498489379883},
                {56.38075256347656, 27.558237075805664},
            },
            [2]={
                {24.626930236816406, 20.48440170288086},
                {59.106712341308594, 18.574615478515625},
                {-3.0167999267578125, 18.03894805908203},
                {13.767158508300781, 19.559555053710938},
                {16.47985076904297, 20.534217834472656},
                {13.462196350097656, 20.040372848510742},
                {55.00920867919922, 17.563894271850586},
                {-37.339599609375, 19.82538604736328},
                {52.49403381347656, 18.361482620239258},
                {34.90299987792969, 19.32449722290039},
                {13.558525085449219, 18.327110290527344},
                {6.290580749511719, 18.93585777282715},
                {40.308998107910156, 20.547231674194336},
                {2.7405166625976562, 20.950082778930664},
                {57.4586181640625, 19.9794921875},
                {59.784881591796875, 17.339086532592773},
                {42.736663818359375, 19.90973472595215},
                {31.034812927246094, 17.751461029052734},
                {-52.4138298034668, 17.23324966430664},
                {-44.847511291503906, 17.106399536132812},
                {-32.13880920410156, 17.766094207763672},
                {15.358978271484375, 20.584583282470703},
                {-25.67229461669922, 20.824504852294922},
                {-6.293617248535156, 18.6072998046875},
                {-53.03978729248047, 20.48162078857422},
                {-52.95285415649414, 20.565176010131836},
                {30.02776336669922, 18.57354164123535},
                {-9.871662139892578, 18.8909912109375},
                {51.824737548828125, 17.19386100769043},
                {59.95832824707031, 17.733755111694336},
                {7.437538146972656, 20.731761932373047},
                {25.537940979003906, 19.02464485168457},
                {45.711273193359375, 17.65315818786621},
                {26.752464294433594, 17.0465030670166},
                {-53.69267272949219, 18.20536994934082},
                {-43.358604431152344, 20.591135025024414},
                {58.112571716308594, 19.663110733032227},
                {9.696945190429688, 18.6380672454834},
                {-36.2562255859375, 17.980022430419922},
                {-12.739368438720703, 18.76335906982422},
                {-9.368110656738281, 20.54892349243164},
                {-12.312152862548828, 19.34356689453125},
                {26.777320861816406, 20.353261947631836},
                {58.29560852050781, 17.321758270263672},
                {18.394981384277344, 20.222408294677734},
                {5.789794921875, 18.622119903564453},
                {30.834434509277344, 18.624189376831055},
                {9.010963439941406, 17.474599838256836},
                {33.324371337890625, 19.241195678710938},
                {6.340751647949219, 19.472431182861328},
                {29.51056671142578, 17.609159469604492},
                {27.63775634765625, 18.13580322265625},
                {-36.8330078125, 19.763582229614258},
                {-29.38547706604004, 17.440950393676758},
                {28.18958282470703, 19.371814727783203},
                {-53.74021530151367, 20.540714263916016},
                {-2.0830116271972656, 19.054075241088867},
                {38.280364990234375, 19.13009262084961},
                {4.942405700683594, 20.915639877319336},
                {-45.599056243896484, 18.994735717773438},
                {-7.419330596923828, 17.31857681274414},
                {56.64404296875, 17.32050323486328},
                {-40.03410720825195, 19.596498489379883},
                {56.38075256347656, 18.558237075805664},
            },
        },
        ["SSG-08"]={
            [1]={
                {12.56494140625, 23.49471664428711},
                {8.505939483642578, 43.148460388183594},
                {7.970630645751953, 41.66271209716797},
                {-7.041216850280762, 21.64739227294922},
                {0.48359107971191406, 20.93520736694336},
                {0.933502197265625, 40.0132942199707},
                {9.156513214111328, 44.271785736083984},
                {8.627832412719727, 44.77675247192383},
                {-14.374258041381836, 32.50022888183594},
                {-3.948556900024414, 39.253013610839844},
                {11.848085403442383, 24.875091552734375},
                {-3.402963638305664, 33.93391036987305},
                {1.6478271484375, 39.36448669433594},
                {-14.133919715881348, 24.142026901245117},
                {6.3859405517578125, 18.156049728393555},
                {16.11284637451172, 41.07646179199219},
                {18.273883819580078, 34.12562942504883},
                {-7.911863327026367, 29.700641632080078},
                {-3.9515762329101562, 35.17143249511719},
                {7.821056365966797, 21.98040771484375},
                {18.265586853027344, 43.76072692871094},
                {18.94849395751953, 22.224199295043945},
                {18.020389556884766, 24.508501052856445},
                {-10.291542053222656, 42.633888244628906},
                {5.629541397094727, 30.731388092041016},
                {8.963951110839844, 27.92825698852539},
                {6.228412628173828, 35.858673095703125},
                {1.8830127716064453, 18.515073776245117},
                {16.146686553955078, 46.00995635986328},
                {-15.373798370361328, 35.40978240966797},
                {-11.39091682434082, 44.847877502441406},
                {-1.9761104583740234, 30.44933319091797},
                {-19.07781410217285, 37.17674255371094},
                {18.551658630371094, 34.69464111328125},
                {-13.422647476196289, 34.799766540527344},
                {-18.92411994934082, 35.245445251464844},
                {6.9792327880859375, 25.53954315185547},
                {-16.43621063232422, 38.77803039550781},
                {-7.1435699462890625, 35.92461013793945},
                {-2.273660659790039, 45.08416748046875},
                {-17.703569412231445, 34.37335968017578},
                {18.042049407958984, 25.280942916870117},
                {-16.938640594482422, 21.798744201660156},
                {4.793375015258789, 29.980161666870117},
                {-19.70675277709961, 27.54023551940918},
                {15.857437133789062, 26.569507598876953},
                {2.470571517944336, 43.00469970703125},
                {-7.713226318359375, 21.84618377685547},
                {5.309944152832031, 32.235572814941406},
                {18.718154907226562, 32.00371551513672},
                {7.441627502441406, 28.87503433227539},
                {5.887123107910156, 34.41534423828125},
                {10.418449401855469, 21.31622314453125},
                {14.972747802734375, 26.36766815185547},
                {2.2957725524902344, 37.917423248291016},
                {-19.500791549682617, 42.46582794189453},
                {-17.152345657348633, 22.483190536499023},
                {6.761579513549805, 18.930469512939453},
                {-8.816404342651367, 24.526426315307617},
                {19.93587875366211, 43.37624740600586},
                {17.620555877685547, 37.37078094482422},
                {-6.492142677307129, 35.22198486328125},
                {10.326324462890625, 30.115034103393555},
                {-12.601140975952148, 19.727764129638672},
            },
            [2]={
                {12.56494140625, 23.732629776000977},
                {8.505939483642578, 26.35312843322754},
                {7.970630645751953, 26.155029296875},
                {-7.041216850280762, 23.486318588256836},
                {0.48359107971191406, 23.391361236572266},
                {0.933502197265625, 25.93510627746582},
                {9.156513214111328, 26.502904891967773},
                {8.627832412719727, 26.570234298706055},
                {-14.374258041381836, 24.933364868164062},
                {-3.948556900024414, 25.8337345123291},
                {11.848085403442383, 23.91667938232422},
                {-3.402963638305664, 25.124521255493164},
                {1.6478271484375, 25.84859848022461},
                {-14.133919715881348, 23.818937301635742},
                {6.3859405517578125, 23.02080726623535},
                {16.11284637451172, 26.076862335205078},
                {18.273883819580078, 25.150083541870117},
                {-7.911863327026367, 24.56008529663086},
                {-3.9515762329101562, 25.28952407836914},
                {7.821056365966797, 23.53072166442871},
                {18.265586853027344, 26.434762954711914},
                {18.94849395751953, 23.5632266998291},
                {18.020389556884766, 23.867799758911133},
                {-10.291542053222656, 26.28451919555664},
                {5.629541397094727, 24.69751739501953},
                {8.963951110839844, 24.323768615722656},
                {6.228412628173828, 25.38115692138672},
                {1.8830127716064453, 23.068675994873047},
                {16.146686553955078, 26.734661102294922},
                {-15.373798370361328, 25.321304321289062},
                {-11.39091682434082, 26.5797176361084},
                {-1.9761104583740234, 24.659910202026367},
                {-19.07781410217285, 25.556900024414062},
                {18.551658630371094, 25.2259521484375},
                {-13.422647476196289, 25.23996925354004},
                {-18.92411994934082, 25.299392700195312},
                {6.9792327880859375, 24.005271911621094},
                {-16.43621063232422, 25.770404815673828},
                {-7.1435699462890625, 25.38994789123535},
                {-2.273660659790039, 26.611223220825195},
                {-17.703569412231445, 25.183115005493164},
                {18.042049407958984, 23.970792770385742},
                {-16.938640594482422, 23.506498336791992},
                {4.793375015258789, 24.597354888916016},
                {-19.70675277709961, 24.272031784057617},
                {15.857437133789062, 24.142601013183594},
                {2.470571517944336, 26.333959579467773},
                {-7.713226318359375, 23.51282501220703},
                {5.309944152832031, 24.8980770111084},
                {18.718154907226562, 24.867162704467773},
                {7.441627502441406, 24.45000457763672},
                {5.887123107910156, 25.18871307373047},
                {10.418449401855469, 23.442163467407227},
                {14.972747802734375, 24.11568832397461},
                {2.2957725524902344, 25.655656814575195},
                {-19.500791549682617, 26.26211166381836},
                {-17.152345657348633, 23.597759246826172},
                {6.761579513549805, 23.124061584472656},
                {-8.816404342651367, 23.870189666748047},
                {19.93587875366211, 26.383499145507812},
                {17.620555877685547, 25.58277130126953},
                {-6.492142677307129, 25.2962646484375},
                {10.326324462890625, 24.615337371826172},
                {-12.601140975952148, 23.230369567871094},
            },
        },
        ["Sawed-Off"]={
            [1]={
                {16.850475311279297, 148.8855438232422},
                {11.647865295410156, 130.66770935058594},
                {12.452404022216797, 138.79818725585938},
                {-15.290002822875977, 162.50961303710938},
                {15.222545623779297, 149.35488891601562},
                {19.087059020996094, 154.1665802001953},
                {13.740421295166016, 149.5572509765625},
                {8.512523651123047, 137.8662872314453},
                {14.008319854736328, 122.11524200439453},
                {14.152496337890625, 145.0986328125},
                {-4.177436828613281, 156.9669189453125},
                {-5.058035850524902, 122.02518463134766},
                {-14.895092010498047, 140.67117309570312},
                {13.01755142211914, 131.64573669433594},
                {0.14911651611328125, 131.79507446289062},
                {-15.38927173614502, 140.62677001953125},
                {13.25473403930664, 156.55738830566406},
                {-13.802938461303711, 162.3868408203125},
                {19.246150970458984, 131.99525451660156},
                {-9.19895076751709, 122.48126983642578},
                {-10.41148567199707, 133.71739196777344},
                {-6.424623489379883, 147.24851989746094},
                {5.689046859741211, 131.54074096679688},
                {0.9157600402832031, 134.76068115234375},
                {9.112920761108398, 159.79388427734375},
                {-9.919170379638672, 154.12106323242188},
                {17.454330444335938, 164.8795166015625},
                {1.6583290100097656, 128.35757446289062},
                {3.7268924713134766, 160.40127563476562},
                {17.96890640258789, 152.99546813964844},
                {6.20562744140625, 146.20240783691406},
                {-3.7965450286865234, 139.71902465820312},
                {-14.009359359741211, 155.3861541748047},
                {15.796466827392578, 133.60641479492188},
                {-8.802932739257812, 146.71685791015625},
                {10.970901489257812, 132.2466278076172},
                {13.793987274169922, 163.0003204345703},
                {-5.41054630279541, 139.78240966796875},
                {-3.9577980041503906, 129.75025939941406},
                {7.554216384887695, 135.3590087890625},
                {-3.6147918701171875, 164.4206085205078},
                {8.90765380859375, 126.45729064941406},
                {-6.768032073974609, 124.89297485351562},
                {9.240768432617188, 128.2760009765625},
                {10.238365173339844, 160.19065856933594},
                {19.82154083251953, 132.7288818359375},
                {17.672428131103516, 141.2786407470703},
                {9.683219909667969, 132.5661163330078},
                {8.595195770263672, 122.55268096923828},
                {-0.2784004211425781, 141.93272399902344},
                {13.275726318359375, 127.47654724121094},
                {1.283559799194336, 133.05242919921875},
                {-11.280624389648438, 135.04281616210938},
                {19.741466522216797, 125.04399871826172},
                {-5.193638801574707, 164.17007446289062},
                {-13.013468742370605, 164.80836486816406},
                {-6.830171585083008, 140.43617248535156},
                {-13.911505699157715, 149.29837036132812},
                {2.480571746826172, 135.8302459716797},
                {1.423604965209961, 130.47427368164062},
                {-14.122825622558594, 133.06089782714844},
                {12.770027160644531, 140.36932373046875},
                {6.5157928466796875, 144.74432373046875},
                {1.859701156616211, 141.050048828125},
            },
            [2]={
                {16.850475311279297, 148.8855438232422},
                {11.647865295410156, 130.66770935058594},
                {12.452404022216797, 138.79818725585938},
                {-15.290002822875977, 162.50961303710938},
                {15.222545623779297, 149.35488891601562},
                {19.087059020996094, 154.1665802001953},
                {13.740421295166016, 149.5572509765625},
                {8.512523651123047, 137.8662872314453},
                {14.008319854736328, 122.11524200439453},
                {14.152496337890625, 145.0986328125},
                {-4.177436828613281, 156.9669189453125},
                {-5.058035850524902, 122.02518463134766},
                {-14.895092010498047, 140.67117309570312},
                {13.01755142211914, 131.64573669433594},
                {0.14911651611328125, 131.79507446289062},
                {-15.38927173614502, 140.62677001953125},
                {13.25473403930664, 156.55738830566406},
                {-13.802938461303711, 162.3868408203125},
                {19.246150970458984, 131.99525451660156},
                {-9.19895076751709, 122.48126983642578},
                {-10.41148567199707, 133.71739196777344},
                {-6.424623489379883, 147.24851989746094},
                {5.689046859741211, 131.54074096679688},
                {0.9157600402832031, 134.76068115234375},
                {9.112920761108398, 159.79388427734375},
                {-9.919170379638672, 154.12106323242188},
                {17.454330444335938, 164.8795166015625},
                {1.6583290100097656, 128.35757446289062},
                {3.7268924713134766, 160.40127563476562},
                {17.96890640258789, 152.99546813964844},
                {6.20562744140625, 146.20240783691406},
                {-3.7965450286865234, 139.71902465820312},
                {-14.009359359741211, 155.3861541748047},
                {15.796466827392578, 133.60641479492188},
                {-8.802932739257812, 146.71685791015625},
                {10.970901489257812, 132.2466278076172},
                {13.793987274169922, 163.0003204345703},
                {-5.41054630279541, 139.78240966796875},
                {-3.9577980041503906, 129.75025939941406},
                {7.554216384887695, 135.3590087890625},
                {-3.6147918701171875, 164.4206085205078},
                {8.90765380859375, 126.45729064941406},
                {-6.768032073974609, 124.89297485351562},
                {9.240768432617188, 128.2760009765625},
                {10.238365173339844, 160.19065856933594},
                {19.82154083251953, 132.7288818359375},
                {17.672428131103516, 141.2786407470703},
                {9.683219909667969, 132.5661163330078},
                {8.595195770263672, 122.55268096923828},
                {-0.2784004211425781, 141.93272399902344},
                {13.275726318359375, 127.47654724121094},
                {1.283559799194336, 133.05242919921875},
                {-11.280624389648438, 135.04281616210938},
                {19.741466522216797, 125.04399871826172},
                {-5.193638801574707, 164.17007446289062},
                {-13.013468742370605, 164.80836486816406},
                {-6.830171585083008, 140.43617248535156},
                {-13.911505699157715, 149.29837036132812},
                {2.480571746826172, 135.8302459716797},
                {1.423604965209961, 130.47427368164062},
                {-14.122825622558594, 133.06089782714844},
                {12.770027160644531, 140.36932373046875},
                {6.5157928466796875, 144.74432373046875},
                {1.859701156616211, 141.050048828125},
            },
        },
        ["TEC-9"]={
            [1]={
                {-15.089603424072266, 21.34095573425293},
                {-50.9505615234375, 24.847240447998047},
                {-38.25239562988281, 24.61164093017578},
                {52.014305114746094, 23.49883460998535},
                {43.640403747558594, 23.789947509765625},
                {28.623046875, 23.22118377685547},
                {24.308547973632812, 20.443214416503906},
                {-12.269542694091797, 25.652366638183594},
                {-3.276611328125, 23.754058837890625},
                {31.725570678710938, 22.158756256103516},
                {-32.13890075683594, 21.074337005615234},
                {-18.100601196289062, 24.62773895263672},
                {34.23052978515625, 20.28893280029297},
                {51.41966247558594, 20.20354652404785},
                {58.56194305419922, 25.7891845703125},
                {43.46582794189453, 21.971593856811523},
                {-31.274517059326172, 20.41138458251953},
                {-4.791759490966797, 24.480833053588867},
                {51.64350891113281, 23.529523849487305},
                {-39.82034683227539, 22.126155853271484},
                {26.03887176513672, 25.408981323242188},
                {38.34210968017578, 21.664371490478516},
                {49.641685485839844, 23.097578048706055},
                {-46.27267837524414, 20.910980224609375},
                {57.216529846191406, 21.128122329711914},
                {-6.059844970703125, 22.686534881591797},
                {22.55097198486328, 25.479686737060547},
                {25.170806884765625, 25.83770751953125},
                {-49.982810974121094, 25.824161529541016},
                {-44.19264221191406, 23.4335994720459},
                {40.17034149169922, 21.147396087646484},
                {58.891090393066406, 22.947967529296875},
                {-29.902790069580078, 20.28192138671875},
                {34.319183349609375, 24.485626220703125},
                {-8.01797103881836, 23.361793518066406},
                {12.483383178710938, 22.378602981567383},
                {-15.0982666015625, 20.887100219726562},
                {29.56220245361328, 24.085548400878906},
                {1.7938117980957031, 25.286849975585938},
                {2.3539581298828125, 25.165672302246094},
                {-49.421424865722656, 25.711366653442383},
                {-53.05226516723633, 20.58871078491211},
                {-17.991985321044922, 24.751235961914062},
                {-50.47053527832031, 23.900291442871094},
                {-16.176937103271484, 20.285953521728516},
                {45.286163330078125, 25.436986923217773},
                {-3.0836143493652344, 21.710371017456055},
                {-30.823768615722656, 20.011770248413086},
                {-29.73465347290039, 20.21387481689453},
                {40.27589416503906, 21.12082290649414},
                {22.96649169921875, 22.876705169677734},
                {9.859519958496094, 25.59701919555664},
                {-13.366004943847656, 23.39993667602539},
                {46.989906311035156, 23.686172485351562},
                {-11.651813507080078, 23.10152816772461},
                {48.85315704345703, 24.96632957458496},
                {-40.89656066894531, 23.574159622192383},
                {51.32817077636719, 21.82439613342285},
                {-11.063850402832031, 21.80488395690918},
                {57.107200622558594, 24.203350067138672},
                {38.107688903808594, 22.62983512878418},
                {54.123680114746094, 22.200111389160156},
                {4.643318176269531, 24.677837371826172},
                {-4.724834442138672, 21.01327896118164},
            },
            [2]={
                {-15.089603424072266, 21.34095573425293},
                {-50.9505615234375, 24.847240447998047},
                {-38.25239562988281, 24.61164093017578},
                {52.014305114746094, 23.49883460998535},
                {43.640403747558594, 23.789947509765625},
                {28.623046875, 23.22118377685547},
                {24.308547973632812, 20.443214416503906},
                {-12.269542694091797, 25.652366638183594},
                {-3.276611328125, 23.754058837890625},
                {31.725570678710938, 22.158756256103516},
                {-32.13890075683594, 21.074337005615234},
                {-18.100601196289062, 24.62773895263672},
                {34.23052978515625, 20.28893280029297},
                {51.41966247558594, 20.20354652404785},
                {58.56194305419922, 25.7891845703125},
                {43.46582794189453, 21.971593856811523},
                {-31.274517059326172, 20.41138458251953},
                {-4.791759490966797, 24.480833053588867},
                {51.64350891113281, 23.529523849487305},
                {-39.82034683227539, 22.126155853271484},
                {26.03887176513672, 25.408981323242188},
                {38.34210968017578, 21.664371490478516},
                {49.641685485839844, 23.097578048706055},
                {-46.27267837524414, 20.910980224609375},
                {57.216529846191406, 21.128122329711914},
                {-6.059844970703125, 22.686534881591797},
                {22.55097198486328, 25.479686737060547},
                {25.170806884765625, 25.83770751953125},
                {-49.982810974121094, 25.824161529541016},
                {-44.19264221191406, 23.4335994720459},
                {40.17034149169922, 21.147396087646484},
                {58.891090393066406, 22.947967529296875},
                {-29.902790069580078, 20.28192138671875},
                {34.319183349609375, 24.485626220703125},
                {-8.01797103881836, 23.361793518066406},
                {12.483383178710938, 22.378602981567383},
                {-15.0982666015625, 20.887100219726562},
                {29.56220245361328, 24.085548400878906},
                {1.7938117980957031, 25.286849975585938},
                {2.3539581298828125, 25.165672302246094},
                {-49.421424865722656, 25.711366653442383},
                {-53.05226516723633, 20.58871078491211},
                {-17.991985321044922, 24.751235961914062},
                {-50.47053527832031, 23.900291442871094},
                {-16.176937103271484, 20.285953521728516},
                {45.286163330078125, 25.436986923217773},
                {-3.0836143493652344, 21.710371017456055},
                {-30.823768615722656, 20.011770248413086},
                {-29.73465347290039, 20.21387481689453},
                {40.27589416503906, 21.12082290649414},
                {22.96649169921875, 22.876705169677734},
                {9.859519958496094, 25.59701919555664},
                {-13.366004943847656, 23.39993667602539},
                {46.989906311035156, 23.686172485351562},
                {-11.651813507080078, 23.10152816772461},
                {48.85315704345703, 24.96632957458496},
                {-40.89656066894531, 23.574159622192383},
                {51.32817077636719, 21.82439613342285},
                {-11.063850402832031, 21.80488395690918},
                {57.107200622558594, 24.203350067138672},
                {38.107688903808594, 22.62983512878418},
                {54.123680114746094, 22.200111389160156},
                {4.643318176269531, 24.677837371826172},
                {-4.724834442138672, 21.01327896118164},
            },
        },
        ["UMP-45"]={
            [1]={
                {7.855869293212891, 23.001598358154297},
                {36.29606628417969, 22.708072662353516},
                {-12.331047058105469, 22.799928665161133},
                {19.24362564086914, 22.974653244018555},
                {28.03521728515625, 22.82811737060547},
                {-5.915435791015625, 22.74766731262207},
                {-23.986162185668945, 22.3177547454834},
                {33.57392120361328, 22.57938575744629},
                {-30.805824279785156, 23.668874740600586},
                {-32.67342758178711, 22.77081298828125},
                {-15.428104400634766, 23.988590240478516},
                {7.805576324462891, 22.498844146728516},
                {-23.99429702758789, 23.401447296142578},
                {-0.42047119140625, 22.856637954711914},
                {-38.72535705566406, 22.435670852661133},
                {-14.124576568603516, 23.802120208740234},
                {29.715782165527344, 23.519887924194336},
                {15.341167449951172, 22.206268310546875},
                {-30.38909339904785, 22.340564727783203},
                {-35.67937088012695, 23.051849365234375},
                {-36.871551513671875, 22.718835830688477},
                {22.89141845703125, 22.4429931640625},
                {31.248046875, 23.34735107421875},
                {-26.82607078552246, 22.068466186523438},
                {-36.68738555908203, 23.70553207397461},
                {-3.160633087158203, 22.69916343688965},
                {35.10542297363281, 22.495317459106445},
                {-25.066720962524414, 22.41219139099121},
                {-5.598880767822266, 22.944517135620117},
                {-10.40532112121582, 23.70638656616211},
                {-22.152301788330078, 22.888660430908203},
                {6.260978698730469, 23.870140075683594},
                {16.838191986083984, 22.345947265625},
                {28.842636108398438, 23.176895141601562},
                {12.361236572265625, 23.35568618774414},
                {-9.80207633972168, 22.04744529724121},
                {-20.28711700439453, 22.064069747924805},
                {-4.504203796386719, 22.812833786010742},
                {19.1527099609375, 22.496034622192383},
                {27.35259246826172, 22.262439727783203},
                {36.91002655029297, 23.234539031982422},
                {-13.249761581420898, 22.49047088623047},
                {6.910011291503906, 22.682260513305664},
                {-25.90236473083496, 23.71441078186035},
                {-35.63352966308594, 23.87625503540039},
                {24.205978393554688, 23.421810150146484},
                {4.690223693847656, 23.451889038085938},
                {36.166297912597656, 23.31855010986328},
                {35.016387939453125, 23.44953155517578},
                {-5.9107513427734375, 22.108638763427734},
                {22.15819549560547, 22.98139762878418},
                {-20.405853271484375, 23.474336624145508},
                {6.365398406982422, 23.18407440185547},
                {-3.50677490234375, 22.213964462280273},
                {34.412017822265625, 22.8818416595459},
                {34.149314880371094, 22.848520278930664},
                {23.282440185546875, 22.85603904724121},
                {0.061412811279296875, 23.47617530822754},
                {-39.28384017944336, 22.535234451293945},
                {6.524425506591797, 23.5412540435791},
                {23.03997039794922, 22.804330825805664},
                {-39.52749252319336, 23.391239166259766},
                {17.495800018310547, 23.239761352539062},
                {29.866966247558594, 23.892993927001953},
            },
            [2]={
                {7.855869293212891, 23.001598358154297},
                {36.29606628417969, 22.708072662353516},
                {-12.331047058105469, 22.799928665161133},
                {19.24362564086914, 22.974653244018555},
                {28.03521728515625, 22.82811737060547},
                {-5.915435791015625, 22.74766731262207},
                {-23.986162185668945, 22.3177547454834},
                {33.57392120361328, 22.57938575744629},
                {-30.805824279785156, 23.668874740600586},
                {-32.67342758178711, 22.77081298828125},
                {-15.428104400634766, 23.988590240478516},
                {7.805576324462891, 22.498844146728516},
                {-23.99429702758789, 23.401447296142578},
                {-0.42047119140625, 22.856637954711914},
                {-38.72535705566406, 22.435670852661133},
                {-14.124576568603516, 23.802120208740234},
                {29.715782165527344, 23.519887924194336},
                {15.341167449951172, 22.206268310546875},
                {-30.38909339904785, 22.340564727783203},
                {-35.67937088012695, 23.051849365234375},
                {-36.871551513671875, 22.718835830688477},
                {22.89141845703125, 22.4429931640625},
                {31.248046875, 23.34735107421875},
                {-26.82607078552246, 22.068466186523438},
                {-36.68738555908203, 23.70553207397461},
                {-3.160633087158203, 22.69916343688965},
                {35.10542297363281, 22.495317459106445},
                {-25.066720962524414, 22.41219139099121},
                {-5.598880767822266, 22.944517135620117},
                {-10.40532112121582, 23.70638656616211},
                {-22.152301788330078, 22.888660430908203},
                {6.260978698730469, 23.870140075683594},
                {16.838191986083984, 22.345947265625},
                {28.842636108398438, 23.176895141601562},
                {12.361236572265625, 23.35568618774414},
                {-9.80207633972168, 22.04744529724121},
                {-20.28711700439453, 22.064069747924805},
                {-4.504203796386719, 22.812833786010742},
                {19.1527099609375, 22.496034622192383},
                {27.35259246826172, 22.262439727783203},
                {36.91002655029297, 23.234539031982422},
                {-13.249761581420898, 22.49047088623047},
                {6.910011291503906, 22.682260513305664},
                {-25.90236473083496, 23.71441078186035},
                {-35.63352966308594, 23.87625503540039},
                {24.205978393554688, 23.421810150146484},
                {4.690223693847656, 23.451889038085938},
                {36.166297912597656, 23.31855010986328},
                {35.016387939453125, 23.44953155517578},
                {-5.9107513427734375, 22.108638763427734},
                {22.15819549560547, 22.98139762878418},
                {-20.405853271484375, 23.474336624145508},
                {6.365398406982422, 23.18407440185547},
                {-3.50677490234375, 22.213964462280273},
                {34.412017822265625, 22.8818416595459},
                {34.149314880371094, 22.848520278930664},
                {23.282440185546875, 22.85603904724121},
                {0.061412811279296875, 23.47617530822754},
                {-39.28384017944336, 22.535234451293945},
                {6.524425506591797, 23.5412540435791},
                {23.03997039794922, 22.804330825805664},
                {-39.52749252319336, 23.391239166259766},
                {17.495800018310547, 23.239761352539062},
                {29.866966247558594, 23.892993927001953},
            },
        },
        ["USP-S"]={
            [1]={
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
                {0, 23},
            },
            [2]={
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
                {0, 29},
            },
        },
        ["XM1014"]={
            [1]={
                {-13.140833854675293, 78.71258544921875},
                {0.13073348999023438, 80.48527526855469},
                {17.310775756835938, 85.14602661132812},
                {13.268367767333984, 81.27247619628906},
                {-14.508211135864258, 82.37319946289062},
                {-15.392251968383789, 86.40299224853516},
                {-0.8036384582519531, 76.04927062988281},
                {9.329626083374023, 64.63948059082031},
                {-5.314338684082031, 83.0404052734375},
                {1.7269878387451172, 83.72669982910156},
                {9.27292251586914, 88.08067321777344},
                {-4.30777645111084, 61.83662033081055},
                {15.230949401855469, 89.19369506835938},
                {-2.071634292602539, 91.31536102294922},
                {-13.473180770874023, 66.60863494873047},
                {1.980316162109375, 90.01245880126953},
                {-3.7517318725585938, 91.87932586669922},
                {-7.408699989318848, 60.022361755371094},
                {-17.998737335205078, 95.8475570678711},
                {-10.06631851196289, 64.25314331054688},
                {11.807058334350586, 83.18807983398438},
                {-0.5927333831787109, 89.35454559326172},
                {15.389541625976562, 90.70346069335938},
                {12.30875015258789, 93.35872650146484},
                {3.545225143432617, 80.11156463623047},
                {-17.80777931213379, 67.52012634277344},
                {-17.490407943725586, 95.10006713867188},
                {8.338224411010742, 62.032005310058594},
                {10.934589385986328, 60.55499267578125},
                {5.744483947753906, 88.09445190429688},
                {11.741897583007812, 67.72421264648438},
                {17.643863677978516, 73.39115905761719},
                {-17.91600227355957, 66.0846939086914},
                {-17.585308074951172, 79.27627563476562},
                {-4.972070693969727, 73.1697006225586},
                {11.44281005859375, 74.4646224975586},
                {1.2238521575927734, 87.64270782470703},
                {-1.9423770904541016, 92.04930114746094},
                {-17.924522399902344, 91.29765319824219},
                {-14.394173622131348, 76.4473876953125},
                {-2.7554397583007812, 68.06999206542969},
                {6.959205627441406, 81.91880798339844},
                {1.6833648681640625, 67.93368530273438},
                {3.0431575775146484, 87.29503631591797},
                {-13.635513305664062, 83.1916275024414},
                {6.497135162353516, 77.3634033203125},
                {12.421195983886719, 64.76868438720703},
                {-12.251243591308594, 60.106292724609375},
                {10.64090347290039, 85.50071716308594},
                {1.6372966766357422, 81.38871765136719},
                {8.081825256347656, 60.123252868652344},
                {2.461986541748047, 71.21051025390625},
                {10.706504821777344, 98.62113189697266},
                {3.3350067138671875, 74.47369384765625},
                {-17.4545955657959, 60.43140411376953},
                {16.21192169189453, 70.63555145263672},
                {17.252948760986328, 64.65687561035156},
                {-14.993449211120605, 87.30339050292969},
                {-0.677978515625, 79.67802429199219},
                {-1.1791152954101562, 62.60606002807617},
                {-2.0509872436523438, 91.55384826660156},
                {5.1826629638671875, 85.35301208496094},
                {-11.607154846191406, 85.09326171875},
                {-1.4496192932128906, 61.899513244628906},
            },
            [2]={
                {-13.140833854675293, 78.71258544921875},
                {0.13073348999023438, 80.48527526855469},
                {17.310775756835938, 85.14602661132812},
                {13.268367767333984, 81.27247619628906},
                {-14.508211135864258, 82.37319946289062},
                {-15.392251968383789, 86.40299224853516},
                {-0.8036384582519531, 76.04927062988281},
                {9.329626083374023, 64.63948059082031},
                {-5.314338684082031, 83.0404052734375},
                {1.7269878387451172, 83.72669982910156},
                {9.27292251586914, 88.08067321777344},
                {-4.30777645111084, 61.83662033081055},
                {15.230949401855469, 89.19369506835938},
                {-2.071634292602539, 91.31536102294922},
                {-13.473180770874023, 66.60863494873047},
                {1.980316162109375, 90.01245880126953},
                {-3.7517318725585938, 91.87932586669922},
                {-7.408699989318848, 60.022361755371094},
                {-17.998737335205078, 95.8475570678711},
                {-10.06631851196289, 64.25314331054688},
                {11.807058334350586, 83.18807983398438},
                {-0.5927333831787109, 89.35454559326172},
                {15.389541625976562, 90.70346069335938},
                {12.30875015258789, 93.35872650146484},
                {3.545225143432617, 80.11156463623047},
                {-17.80777931213379, 67.52012634277344},
                {-17.490407943725586, 95.10006713867188},
                {8.338224411010742, 62.032005310058594},
                {10.934589385986328, 60.55499267578125},
                {5.744483947753906, 88.09445190429688},
                {11.741897583007812, 67.72421264648438},
                {17.643863677978516, 73.39115905761719},
                {-17.91600227355957, 66.0846939086914},
                {-17.585308074951172, 79.27627563476562},
                {-4.972070693969727, 73.1697006225586},
                {11.44281005859375, 74.4646224975586},
                {1.2238521575927734, 87.64270782470703},
                {-1.9423770904541016, 92.04930114746094},
                {-17.924522399902344, 91.29765319824219},
                {-14.394173622131348, 76.4473876953125},
                {-2.7554397583007812, 68.06999206542969},
                {6.959205627441406, 81.91880798339844},
                {1.6833648681640625, 67.93368530273438},
                {3.0431575775146484, 87.29503631591797},
                {-13.635513305664062, 83.1916275024414},
                {6.497135162353516, 77.3634033203125},
                {12.421195983886719, 64.76868438720703},
                {-12.251243591308594, 60.106292724609375},
                {10.64090347290039, 85.50071716308594},
                {1.6372966766357422, 81.38871765136719},
                {8.081825256347656, 60.123252868652344},
                {2.461986541748047, 71.21051025390625},
                {10.706504821777344, 98.62113189697266},
                {3.3350067138671875, 74.47369384765625},
                {-17.4545955657959, 60.43140411376953},
                {16.21192169189453, 70.63555145263672},
                {17.252948760986328, 64.65687561035156},
                {-14.993449211120605, 87.30339050292969},
                {-0.677978515625, 79.67802429199219},
                {-1.1791152954101562, 62.60606002807617},
                {-2.0509872436523438, 91.55384826660156},
                {5.1826629638671875, 85.35301208496094},
                {-11.607154846191406, 85.09326171875},
                {-1.4496192932128906, 61.899513244628906},
            },
        },
    }


local recoilWeapons = {}
for weaponName in pairs(recoilPatterns) do table.insert(recoilWeapons, weaponName) end
table.sort(recoilWeapons)
table.insert(recoilWeapons, 1, "Auto")

local rcs = combatCard("RCS", "Recoil control", "sliders", 0, 38, 185)
toggle(rcs, "rcsEnable", "Enable", 31, false, true)
dropdown(rcs, "rcsEditWeapon", "Weapon", 58, rcsProfiles.Options, "General", true, true)
slider(rcs, "rcsX", "X", 87, 0, 100, 100, true, percentage, 1)
slider(rcs, "rcsY", "Y", 116, 0, 100, 100, true, percentage, 1)
slider(rcs, "rcsMouseScale", "Mouse scale", 145, 50, 300, 100, true, percentage, 10)

do
    for weapon, groupIndex in pairs(rcsProfiles.WeaponGroups) do
        assert(recoilPatterns[weapon], "Missing recoil pattern for " .. weapon)
        for _, field in ipairs(rcsProfiles.Fields) do
            local base = settingsByKey[field]
            local record = registerSetting(rcs, rcsProfiles.Key(field, weapon), base.default)
            record.profile = groupIndex
            record.validate = base.validate
        end
    end
    for weapon in pairs(recoilPatterns) do
        assert(rcsProfiles.WeaponGroups[weapon], "Missing RCS weapon group for " .. weapon)
    end
    local selector = settingsByKey.rcsEditWeapon
    local refreshSelector = selector.refresh
    selector.refresh = function()
        refreshSelector()
        for _, field in ipairs(rcsProfiles.Fields) do settingsByKey[field].refresh() end
    end
end

local recoilSetup = combatCard("RCS", "Weapon settings", "settings", 320, 38, 162)
dropdown(recoilSetup, "rcsWeapon", "Fallback weapon", 31, recoilWeapons, "Auto", true)
dropdown(recoilSetup, "rcsFireMode", "Fallback fire mode", 73, {"Auto", "Mode 1", "Mode 2"}, "Auto", true)
dropdown(recoilSetup, "rcsTrigger", "Shot source", 115, {"Auto", "Ammo HUD", "Mouse 1", "Game events"}, "Auto", true)

local function milliseconds(value) return tostring(value) .. " ms" end

local controls = page("Movement")
local quickstopMain = card(controls, "Quickstop", "move", 0, 306, nil, 151)
toggle(quickstopMain, "quickstopEnabled", "Enabled", 52, false)
slider(quickstopMain, "quickstopDistance", "Max enemy distance", 94, 50, 1000, 1000, false,
    function(value) return tostring(value) .. " st" end, 10)

local visualControllers = (function()
    local bodyNames = {}
    for _, name in ipairs({"Head", "UpperTorso", "LowerTorso", "Torso", "Left Arm", "Right Arm",
        "Left Leg", "Right Leg", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm",
        "RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
        "RightUpperLeg", "RightLowerLeg", "RightFoot"}) do
        bodyNames[name] = true
    end

    local supportedGame = game.PlaceId == 87204735676240 or game.GameId == 10764885410
    local scene = {
        Targets = {},
        LocalModel = nil,
        LastScan = -math.huge,
        Available = 0,
        Parked = 0,
    }
    local GuiService = game:GetService("GuiService")

    local function cleanLabel(value)
        return tostring(value or ""):gsub("<[^>]->", ""):match("^%s*(.-)%s*$")
    end

    local function tagLabel(tag, name)
        local object = tag and tag:FindFirstChild(name, true)
        return object and (object:IsA("TextLabel") or object:IsA("TextButton")) and object or nil
    end

    local function scalar(object, keys)
        if not object then return nil end
        for _, name in ipairs(keys) do
            local value = object:GetAttribute(name)
            if value ~= nil then return value end
        end
        return nil
    end

    local function resolveItem(model)
        local weapon = model:FindFirstChild("CurrentWeapon") or model:FindFirstChild("CharacterModel")
        local tool = model:FindFirstChildOfClass("Tool")
        local item = scalar(weapon, {"WeaponName", "ItemName"})
            or scalar(model, {"WeaponName", "CurrentWeapon"}) or (tool and tool.Name)
        local iconValue = scalar(weapon, {"ItemIcon", "IconHorizontal", "Icon"})
            or scalar(model, {"ItemIcon", "WeaponIcon"})
        if not iconValue and tool and tool.TextureId ~= "" then iconValue = tool.TextureId end
        if type(iconValue) == "number" then iconValue = "rbxassetid://" .. tostring(iconValue) end
        if type(iconValue) ~= "string" or iconValue == "" then iconValue = nil end
        return type(item) == "string" and item or "", iconValue
    end

    function scene:Scan()
        local now = os.clock()
        if now - self.LastScan < 0.1 then return self.Targets end
        self.LastScan = now
        table.clear(self.Targets)
        self.LocalModel = nil
        self.Available, self.Parked = 0, 0
        if not supportedGame then return self.Targets end
        local gotError, errorMessage = pcall(function() return GuiService:GetErrorMessage() end)
        if gotError and type(errorMessage) == "string" and errorMessage ~= "" then return self.Targets end
        local folder = workspace:FindFirstChild("Characters")
        local camera = workspace.CurrentCamera
        local localPlayer = Players.LocalPlayer
        if not folder or not camera or not localPlayer then return self.Targets end

        local userNames, displayNames, ambiguous, userIds = {}, {}, {}, {}
        for _, player in ipairs(Players:GetPlayers()) do
            userNames[player.Name:lower()] = player
            userIds[player.UserId] = player
            local displayName = player.DisplayName:lower()
            if displayNames[displayName] and displayNames[displayName] ~= player then
                ambiguous[displayName] = true
            else
                displayNames[displayName] = player
            end
        end

        local function matchName(value)
            if type(value) ~= "string" then return nil end
            local name = cleanLabel(value):lower()
            if name == "" then return nil end
            if name:sub(1, 1) == "@" then return userNames[name:sub(2)] end
            local user, display = userNames[name], displayNames[name]
            if ambiguous[name] or (user and display and user ~= display) then return nil end
            return user or display
        end

        local function identityValue(object, key)
            local value = object:GetAttribute(key)
            if value ~= nil then return value end
            local child = object:FindFirstChild(key)
            return child and child:IsA("ValueBase") and child.Value or nil
        end

        local function resolvePlayer(model, suppliedName)
            local player = Players:GetPlayerFromCharacter(model)
            if player then return player end

            -- Optional identity fields are accepted only when they resolve to a current player.
            local playerReference = identityValue(model, "Player")
            if typeof(playerReference) == "Instance" and playerReference:IsA("Player")
                and playerReference.Parent == Players then return playerReference end

            local userId = identityValue(model, "UserId")
            if type(userId) == "number" or type(userId) == "string" then
                local numericId = tonumber(userId)
                if numericId and userIds[numericId] then return userIds[numericId] end
            end

            local userName = identityValue(model, "Username")
            if type(userName) == "string" then
                player = userNames[cleanLabel(userName):lower():gsub("^@", "")]
                if player then return player end
            end

            player = matchName(identityValue(model, "PlayerName")) or matchName(suppliedName)
            if player then return player end
            player = userNames[model.Name:lower()]
            if player then return player end
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            return humanoid and matchName(humanoid.DisplayName) or nil
        end

        for _, model in ipairs(folder:GetChildren()) do
            if not model:IsA("Model") then continue end
            local root, head = model:FindFirstChild("HumanoidRootPart"), model:FindFirstChild("Head")
            if not root or not root:IsA("BasePart") or not head or not head:IsA("BasePart") then continue end
            local distance = (root.Position - camera.CFrame.Position).Magnitude
            if distance ~= distance or distance > 50000 then
                self.Parked = self.Parked + 1
                continue
            end
            local tag = model:FindFirstChild("NameTag") or model:FindFirstChild("NameTag", true)
            local nameLabel = tagLabel(tag, "PlayerName")
            local suppliedName = nameLabel and cleanLabel(nameLabel.Text) or ""
            local player = resolvePlayer(model, suppliedName)
            local viewBody = (head.Position - camera.CFrame.Position).Magnitude < 2
                and (head.Transparency >= 0.99 or head.LocalTransparencyModifier >= 0.99)
            if player == localPlayer or model == localPlayer.Character or viewBody then
                self.LocalModel = model
                continue
            end
            -- Do not infer identity or position for parked or unavailable models.
            local maxHealth = math.max(1, tonumber(player and player:GetAttribute("MaxHealth"))
                or tonumber(model:GetAttribute("MaxHealth")) or 100)
            local health = tonumber(scalar(model, {"Health", "HP"}))
            local healthLabel = tagLabel(tag, "Health")
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            if health == nil and healthLabel and healthLabel.Visible then
                local valueText = cleanLabel(healthLabel.Text)
                local value = tonumber(valueText:match("^(%d+%.?%d*)%%?$"))
                if value then health = valueText:find("%%") and value * maxHealth / 100 or value end
            end
            if health == nil and humanoid then health, maxHealth = humanoid.Health, humanoid.MaxHealth end
            if health and health <= 0 then continue end
            if health then health = math.clamp(health, 0, maxHealth) end
            local item, itemIcon = resolveItem(model)
            local team = player and (player:GetAttribute("Team") or (player.Team and player.Team.Name))
                or scalar(model, {"Team"})
            self.Targets[model] = {
                Model = model, Id = model, Root = root, Anchor = root, Head = head,
                Name = player and player.Name or (suppliedName ~= "" and suppliedName or ("Player #" .. model.Name)),
                UserId = player and player.UserId or nil,
                Team = team, Health = health, MaxHealth = maxHealth, Item = item, ItemIcon = itemIcon,
            }
            self.Available = self.Available + 1
        end
        return self.Targets
    end

    local function replicatedProvider()
        local provider = {}
        function provider:Read() return scene:Scan() end
        function provider:Position(model)
            local root = model and model.Parent and model:FindFirstChild("HumanoidRootPart")
            local camera = workspace.CurrentCamera
            local folder = workspace:FindFirstChild("Characters")
            if not root or not root:IsA("BasePart") or not camera or not folder
                or model.Parent ~= folder then return nil end
            local position = root.Position
            if (position - camera.CFrame.Position).Magnitude > 50000 then return nil end
            return position
        end
        function provider:Origin()
            local root = scene.LocalModel and scene.LocalModel:FindFirstChild("HumanoidRootPart")
            return root and root.Position
        end
        function provider:LocalCharacter() return scene.LocalModel end
        function provider:LocalTeam()
            local player = Players.LocalPlayer
            return player and (player:GetAttribute("Team") or (player.Team and player.Team.Name)) or nil
        end
        function provider:Destroy() end
        provider.IsBody = function(part, model)
            return part.Parent == model and bodyNames[part.Name] == true
        end
        return provider
    end

    -- Renderers ported from the supplied source.
local CreateRenderer = (function()
-- Reusable screen-space renderer. Provider: Read(), Origin(), LocalTeam().
-- Optional Position(id) resolves a current position; nil immediately hides the card.
-- Cards are allocated once per target. Metadata runs at 8 Hz; only projection
-- and positioning run after the camera. No full-world scans or remote calls.
return function(Provider, Options)
    Options = Options or {}
    local Players = game:GetService("Players")
    local Run = Options.RunService or game:GetService("RunService")
    local E = {
        Alive = true, Records = {}, Connections = {}, Errors = 0, StyleRevision = 1,
        Visible = 0, TargetCount = 0,
        Settings = {
            Enabled = true, TeamCheck = false, Box = true, BoxType = "Full", Health = true, HealthPosition = "Left",
            FillBox = false, FillColor = Color3.fromRGB(120, 150, 255), FillTransparency = 0.75,
            FillGradient = false, FillGradientColor = Color3.fromRGB(190, 120, 255),
            HealthNumber = true, Name = true, Distance = true, Item = true, ItemIcon = true, Speed = true,
            Skeleton = false, SkeletonColor = Color3.fromRGB(235,240,255), SkeletonThickness = 1.5,
            MaxDistance = 2000, WidthRatio = 0.66, Scale = 1, WorldHeight = 6,
            TextSize = 12,
            BoxColor = Color3.fromRGB(219, 226, 255),
            NameColor = Color3.fromRGB(239, 242, 249),
            DistanceColor = Color3.fromRGB(190, 201, 220),
            ItemColor = Color3.fromRGB(205, 210, 240),
            SpeedColor = Color3.fromRGB(173, 198, 229),
            HealthColor = Color3.fromRGB(108, 220, 148),
        },
    }
    for key, value in pairs(Options.Settings or {}) do E.Settings[key] = value end
    E.Settings.BoxType = E.Settings.BoxType == "Corner" and "Corner" or "Full"
    local function healthPosition(value)
        return (value=="Right" or value=="Up" or value=="Down") and value or "Left"
    end
    E.Settings.HealthPosition=healthPosition(E.Settings.HealthPosition)
    local Gui = Instance.new("ScreenGui")
    Gui.Name = "MomentumESP"
    Gui.IgnoreGuiInset, Gui.ResetOnSpawn = true, false
    Gui.DisplayOrder = 40
    Gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    Gui.Enabled=E.Settings.Enabled
    Gui.Parent = Options.Parent or Players.LocalPlayer:WaitForChild("PlayerGui")
    E.Gui = Gui
    local Black = Color3.fromRGB(7, 9, 13)
    local Red = Color3.fromRGB(239, 85, 85)
    local Yellow = Color3.fromRGB(245, 202, 100)
    local AnchorOffset=Vector3.new(0,-.25,0)
    local function show(card,value)
        if card.IsVisible~=value then card.Root.Visible=value;card.IsVisible=value end
    end
    local function frame(parent, name)
        local object = Instance.new("Frame")
        object.Name, object.Parent = name, parent
        object.BorderSizePixel, object.BackgroundTransparency = 0, 1
        return object
    end
    local function label(parent, name, alignment)
        local object = Instance.new("TextLabel")
        object.Name, object.Parent = name, parent
        object.BackgroundTransparency, object.BorderSizePixel = 1, 0
        object.Font, object.TextSize = Enum.Font.Code, 12
        object.TextStrokeColor3, object.TextStrokeTransparency = Black, 0.12
        object.TextColor3 = Color3.new(1, 1, 1)
        object.TextXAlignment = alignment or Enum.TextXAlignment.Center
        object.TextYAlignment = Enum.TextYAlignment.Center
        object.Text, object.RichText = "", false
        object.TextTruncate = Enum.TextTruncate.AtEnd
        return object
    end
    local function setText(object, text)
        if object.Text ~= text then object.Text = text end
    end
    local function stroke(object, color)
        local line = Instance.new("UIStroke")
        line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        line.LineJoinMode = Enum.LineJoinMode.Miter
        line.Thickness, line.Transparency, line.Color = 1, 0, color
        line.Parent = object
        return line
    end
    -- A colored line and its black backing are siblings: every backing (ZIndex 1) sits under every
    -- colored line (ZIndex 2), so joints between lines stay clean instead of being cut by a neighbour's outline.
    local function outlinedLine(parent, name)
        local back = frame(parent, name .. "Outline")
        back.BackgroundTransparency, back.BackgroundColor3, back.ZIndex = 0, Black, 1
        local line = frame(parent, name)
        line.BackgroundTransparency, line.ZIndex = 0, 2
        return back, line
    end
    -- Standard body links are resolved from each live rendered R6/R15 model.
    local bodyLinks = {
        {"Head","UpperTorso"},{"UpperTorso","LowerTorso"},
        {"UpperTorso","LeftUpperArm"},{"LeftUpperArm","LeftLowerArm"},{"LeftLowerArm","LeftHand"},
        {"UpperTorso","RightUpperArm"},{"RightUpperArm","RightLowerArm"},{"RightLowerArm","RightHand"},
        {"LowerTorso","LeftUpperLeg"},{"LeftUpperLeg","LeftLowerLeg"},{"LeftLowerLeg","LeftFoot"},
        {"LowerTorso","RightUpperLeg"},{"RightUpperLeg","RightLowerLeg"},{"RightLowerLeg","RightFoot"},
        {"Head","Torso"},{"Torso","Left Arm"},{"Torso","Right Arm"},
        {"Torso","Left Leg"},{"Torso","Right Leg"}
    }
    local function hideSkeleton(card)
        for _,pair in ipairs(card.SkeletonLines or {}) do
            pair[1].Visible=false
            pair[2].Visible=false
        end
    end
    local function refreshSkeleton(record)
        local model=record.Model
        local links={}
        if model then
            local parts={}
            for _,link in ipairs(bodyLinks) do
                for _,name in ipairs(link) do
                    if parts[name]==nil then
                        local part=model:FindFirstChild(name,true)
                        parts[name]=part and part:IsA("BasePart") and part or false
                    end
                end
                if parts[link[1]] and parts[link[2]] then
                    links[#links+1]={parts[link[1]],parts[link[2]]}
                end
            end
        end
        record.SkeletonLinks=links
    end
    local function drawSkeleton(record,camera,x,y,position,settings)
        local card=record.Card
        if not settings.Skeleton or not record.SkeletonLinks
            or (record.Part.Position-position).Magnitude>3 then
            hideSkeleton(card)
            return
        end
        card.SkeletonLines=card.SkeletonLines or {}
        local count=0
        for _,link in ipairs(record.SkeletonLinks) do
            local a,b=link[1],link[2]
            if not a.Parent or not b.Parent then continue end
            local p=camera:WorldToViewportPoint(a.Position)
            local q=camera:WorldToViewportPoint(b.Position)
            if p.Z<=.2 or q.Z<=.2 then continue end
            local delta=Vector2.new(q.X-p.X,q.Y-p.Y)
            local length=delta.Magnitude
            if length<1 then continue end
            count+=1
            local pair=card.SkeletonLines[count]
            if not pair then
                local back,line=outlinedLine(card.Root,"Skeleton"..count)
                back.AnchorPoint,line.AnchorPoint=Vector2.new(.5,.5),Vector2.new(.5,.5)
                back.ZIndex,line.ZIndex=4,5
                pair={back,line}
                card.SkeletonLines[count]=pair
            end
            local midpoint=UDim2.fromOffset((p.X+q.X)/2-x,(p.Y+q.Y)/2-y)
            local angle=math.deg(math.atan2(delta.Y,delta.X))
            local width=settings.SkeletonThickness
            pair[1].Position,pair[2].Position=midpoint,midpoint
            pair[1].Rotation,pair[2].Rotation=angle,angle
            pair[1].Size,pair[2].Size=UDim2.fromOffset(length+1,width+2),UDim2.fromOffset(length,width)
            pair[2].BackgroundColor3=settings.SkeletonColor
            pair[1].Visible,pair[2].Visible=true,true
        end
        for index=count+1,#card.SkeletonLines do
            local pair=card.SkeletonLines[index]
            pair[1].Visible,pair[2].Visible=false,false
        end
    end

    -- Corner box: eight scale-positioned strokes, a quarter of each side long; no per-frame layout.
    local CornerLayout = {
        {0, 0, 0, 0, .25, 0, 0, 1}, {0, 0, 0, 0, 0, 1, .25, 0},
        {.75, 0, 0, 0, .25, 0, 0, 1}, {1, -1, 0, 0, 0, 1, .25, 0},
        {0, 0, 1, -1, .25, 0, 0, 1}, {0, 0, .75, 0, 0, 1, .25, 0},
        {.75, 0, 1, -1, .25, 0, 0, 1}, {1, -1, .75, 0, 0, 1, .25, 0},
    }
    local DrawFrame = 0
    function E:CreateCard(id)
        local card = {Id = id,IsVisible=false}
        local root = frame(Gui, tostring(id))
        root.Visible, root.ClipsDescendants = false, false
        card.Root = root
        -- Fill sits under the box lines; the gradient is static, so it costs nothing per frame.
        card.Fill = frame(root, "BoxFill")
        card.Fill.Size, card.Fill.BackgroundColor3, card.Fill.ZIndex = UDim2.fromScale(1, 1), Color3.new(1, 1, 1), 0
        card.Gradient = Instance.new("UIGradient")
        card.Gradient.Rotation, card.Gradient.Parent = 90, card.Fill
        card.Outer = frame(root, "BoxOutline")
        card.Outer.Position, card.Outer.Size = UDim2.fromOffset(-1, -1), UDim2.new(1, 2, 1, 2)
        stroke(card.Outer, Black)
        card.Box = frame(root, "Box")
        card.Box.Size = UDim2.fromScale(1, 1)
        card.BoxStroke = stroke(card.Box, self.Settings.BoxColor)
        card.Inner = frame(root, "InnerOutline")
        card.Inner.Position, card.Inner.Size = UDim2.fromOffset(1, 1), UDim2.new(1, -2, 1, -2)
        stroke(card.Inner, Black)
        card.Corners = frame(root, "CornerBox")
        card.Corners.Size, card.CornerLines = UDim2.fromScale(1, 1), {}
        for index, l in ipairs(CornerLayout) do
            local back, line = outlinedLine(card.Corners, "Corner" .. index)
            line.Position, line.Size = UDim2.new(l[1], l[2], l[3], l[4]), UDim2.new(l[5], l[6], l[7], l[8])
            back.Position = UDim2.new(l[1], l[2] - 1, l[3], l[4] - 1)
            back.Size = UDim2.new(l[5], l[6] + 2, l[7], l[8] + 2)
            card.CornerLines[index] = line
        end
        -- Rounded health track and fill.
        card.HPBackground = frame(root, "HealthTrack")
        card.HPBackground.Position, card.HPBackground.Size = UDim2.fromOffset(-11, 0), UDim2.new(0, 7, 1, 0)
        card.HPBackground.BackgroundTransparency, card.HPBackground.BackgroundColor3 = 0.1, Black
        local trackCorner = Instance.new("UICorner")
        trackCorner.CornerRadius = UDim.new(0.5, 0)
        trackCorner.Parent = card.HPBackground
        card.HP = frame(card.HPBackground, "HealthFill")
        card.HP.AnchorPoint, card.HP.Position = Vector2.new(0, 1), UDim2.new(0, 1, 1, -1)
        card.HP.BackgroundTransparency = 0
        local fillCorner = Instance.new("UICorner")
        fillCorner.CornerRadius = UDim.new(0.5, 0)
        fillCorner.Parent = card.HP
        card.HPNumber = label(root, "HealthNumber", Enum.TextXAlignment.Right)
        card.HPNumber.Size = UDim2.fromOffset(36, 16)
        card.Name = label(root, "PlayerName")
        card.Name.Position, card.Name.Size = UDim2.new(0.5, -115, 0, -20), UDim2.fromOffset(230, 17)
        card.Distance = label(root, "Distance")
        card.Distance.Position, card.Distance.Size = UDim2.new(0.5, -85, 1, 3), UDim2.fromOffset(170, 15)
        card.Item = label(root, "HeldItem")
        -- Weapon icon under the item name (wide 3:1 icons fit best), tinted with the item color.
        card.Icon = Instance.new("ImageLabel")
        card.Icon.Name, card.Icon.BackgroundTransparency, card.Icon.BorderSizePixel = "HeldItemIcon", 1, 0
        card.Icon.ScaleType, card.Icon.Size, card.Icon.Visible = Enum.ScaleType.Fit, UDim2.fromOffset(72, 24), false
        card.Icon.AnchorPoint, card.Icon.Parent = Vector2.new(.5, 0), root
        card.Item.Size = UDim2.fromOffset(210, 16)
        card.Speed = label(root, "Speed", Enum.TextXAlignment.Left)
        card.Speed.Position, card.Speed.Size = UDim2.new(1, 9, 0.5, -8), UDim2.fromOffset(100, 17)
        return card
    end
    function E:Style(record)
        if record.StyleRevision==self.StyleRevision and record.StyleHealth==record.Health
            and record.StyleMaxHealth==record.MaxHealth and record.StyleKnown==record.HealthKnown then return end
        record.StyleRevision,record.StyleHealth,record.StyleMaxHealth,record.StyleKnown=
            self.StyleRevision,record.Health,record.MaxHealth,record.HealthKnown
        local s, c = self.Settings, record.Card
        c.BoxStroke.Color = s.BoxColor
        -- Old or unsupported types fall back to the full box.
        local full, corner = s.Box and s.BoxType ~= "Corner", s.Box and s.BoxType == "Corner"
        c.Box.Visible, c.Outer.Visible, c.Inner.Visible = full, full, full
        c.Corners.Visible = corner
        local fill = s.Box and s.FillBox
        c.Fill.Visible = fill
        if fill then
            local t = math.clamp(s.FillTransparency, 0, 1)
            local bottom = s.FillGradient and s.FillGradientColor or s.FillColor
            -- Gradient: first color on top to second color below, fading slightly toward the bottom.
            c.Gradient.Color = ColorSequence.new(s.FillColor, bottom)
            c.Gradient.Transparency = s.FillGradient and NumberSequence.new(t, math.min(1, t + 0.15))
                or NumberSequence.new(t)
            c.Fill.BackgroundTransparency = 0
        end
        for _, line in ipairs(c.CornerLines) do line.BackgroundColor3 = s.BoxColor end
        c.HPBackground.Visible, c.HPNumber.Visible = s.Health and record.HealthKnown, s.HealthNumber and record.HealthKnown
        local side=s.HealthPosition
        local horizontal=side=="Up" or side=="Down"
        if horizontal then
            c.HPBackground.Position=side=="Up" and UDim2.fromOffset(0,-11) or UDim2.new(0,0,1,4)
            c.HPBackground.Size=UDim2.new(1,0,0,7)
            c.HP.AnchorPoint,c.HP.Position=Vector2.zero,UDim2.fromOffset(1,1)
            c.HPNumber.TextXAlignment=Enum.TextXAlignment.Center
        else
            c.HPBackground.Position=side=="Right" and UDim2.new(1,4,0,0) or UDim2.fromOffset(-11,0)
            c.HPBackground.Size=UDim2.new(0,7,1,0)
            c.HP.AnchorPoint,c.HP.Position=Vector2.new(0,1),UDim2.new(0,1,1,-1)
            c.HPNumber.TextXAlignment=side=="Right" and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right
        end
        local healthSpace=c.HPNumber.Visible and 29 or (c.HPBackground.Visible and 11 or 0)
        local topOffset=side=="Up" and healthSpace or 0
        local bottomOffset=side=="Down" and healthSpace or 0
        local rightOffset=side=="Right" and (c.HPNumber.Visible and 45 or (c.HPBackground.Visible and 7 or 0)) or 0
        c.Name.Position=UDim2.new(.5,-115,0,-20-topOffset)
        c.Distance.Position=UDim2.new(.5,-85,1,3+bottomOffset)
        c.Speed.Position=UDim2.new(1,9+rightOffset,.5,-8)
        c.LastFill,c.LastHPPosition=nil,nil
        c.Name.Visible, c.Distance.Visible = s.Name, s.Distance
        c.Item.Visible, c.Speed.Visible = s.Item, s.Speed
        c.Name.TextColor3, c.Distance.TextColor3 = s.NameColor, s.DistanceColor
        c.Item.TextColor3, c.Speed.TextColor3 = s.ItemColor, s.SpeedColor
        c.LastTextSize = nil -- text size is set per frame from distance
        c.Item.Position = UDim2.new(0.5, -105, 1, (s.Distance and 18 or 3)+bottomOffset)
        local iconY = (s.Distance and 18 or 3) + (s.Item and 16 or 0)+bottomOffset
        c.Icon.Position, c.Icon.ImageColor3 = UDim2.new(.5, 0, 1, iconY), s.ItemColor
        c.Icon.Visible = s.ItemIcon and record.ItemIcon ~= nil
        local ratio = math.clamp(record.Health / math.max(1, record.MaxHealth), 0, 1)
        local color = ratio < 0.5 and Red:Lerp(Yellow, ratio * 2) or Yellow:Lerp(s.HealthColor, (ratio - 0.5) * 2)
        c.HP.BackgroundColor3, c.HPNumber.TextColor3 = color, color
    end
    function E:Set(key, value)
        if key == "BoxType" then value = value == "Corner" and "Corner" or "Full" end
        if key == "HealthPosition" then value=healthPosition(value) end
        if self.Settings[key] == value then return end
        self.Settings[key] = value
        self.StyleRevision += 1
        Gui.Enabled = self.Settings.Enabled
        if not self.Settings.Enabled then
            self.Visible = 0
            Gui:SetAttribute("VisibleTargets", 0)
            for _, r in pairs(self.Records) do show(r.Card,false) end
        end
        for _, r in pairs(self.Records) do self:Style(r) end
        if (key == "Enabled" or key == "Skeleton") and value then self:Refresh() end
        self:Schedule()
    end
    function E:Remove(id)
        local record = self.Records[id]
        if record then record.Card.Root:Destroy(); self.Records[id] = nil end
    end
    function E:Refresh()
        local targets, seen, now = Provider:Read(), {}, os.clock()
        local count = 0
        for id, target in pairs(targets) do
            if not target.Root or not target.Root.Parent then continue end
            local position = target.Root.Position
            if Provider.Position then position = Provider:Position(id) end
            if not position then continue end
            seen[id], count = true, count + 1
            local r = self.Records[id]
            if not r then
                r = {Card = self:CreateCard(id), Speed = 0}
                self.Records[id] = r
            end
            if r.Part == target.Root and r.SamplePosition and now > r.SampleTime then
                local delta = position - r.SamplePosition
                local dt = now - r.SampleTime
                local speed = Vector3.new(delta.X, 0, delta.Z).Magnitude / dt
                if speed <= 250 then
                    r.Speed = (r.Speed or speed) + (speed - (r.Speed or speed)) * (1 - math.exp(-dt / 0.18))
                else r.Speed = nil end -- do not display a teleport as running speed
            else r.Speed = 0 end
            r.SamplePosition, r.SampleTime, r.Part = position, now, target.Root
            r.HealthKnown = type(target.Health) == "number"
            r.Model, r.Team, r.Health, r.MaxHealth = target.Model, target.Team, target.Health or 0, target.MaxHealth or 100
            r.HealthRatio=math.clamp(r.Health/math.max(1,r.MaxHealth),0,1)
            if self.Settings.Skeleton then refreshSkeleton(r) end
            setText(r.Card.Name, target.Name or tostring(id))
            -- Empty hands show nothing (some providers still report "Unarmed").
            setText(r.Card.Item, target.Item ~= "Unarmed" and target.Item or "")
            if r.ItemIcon ~= target.ItemIcon then
                r.ItemIcon = target.ItemIcon
                r.Card.Icon.Image = target.ItemIcon or ""
                r.StyleRevision = nil -- re-run Style so the icon shows/hides
            end
            setText(r.Card.HPNumber, r.HealthKnown and tostring(math.floor(r.Health + 0.5)) or "")
            setText(r.Card.Speed, r.Speed and string.format("%.1f u/s", r.Speed) or "-- u/s")
            self:Style(r)
        end
        for id in pairs(self.Records) do if not seen[id] then self:Remove(id) end end
        self.TargetCount = count
        if self.PublishedTargets~=count then Gui:SetAttribute("Targets",count);self.PublishedTargets=count end
    end
    function E:Render()
        if not self.Settings.Enabled then return end
        local camera = workspace.CurrentCamera
        if not camera then
            for _, r in pairs(self.Records) do show(r.Card,false) end
            self.Visible = 0
            Gui:SetAttribute("VisibleTargets", 0)
            return
        end
        local viewport, cf, s = camera.ViewportSize, camera.CFrame, self.Settings
        local origin = Provider:Origin() or cf.Position
        local localTeam = Provider:LocalTeam()
        local focal = viewport.Y / (2 * math.tan(math.rad(camera.FieldOfView) * 0.5))
        local visible = 0
        DrawFrame += 1
        local now = os.clock()
        local dt = math.clamp(now - (self.LastRenderAt or now), 0, 0.1)
        self.LastRenderAt = now
        -- Frame-rate independent easing (~60 ms to settle).
        local ease = 1 - math.exp(-dt * 22)
        local maxDistanceSquared=s.MaxDistance*s.MaxDistance
        for _, r in pairs(self.Records) do
            local part, c = r.Part, r.Card
            if not part or not part.Parent or not r.Model.Parent or (r.HealthKnown and r.Health <= 0)
                or (s.TeamCheck and r.Team ~= nil and r.Team == localTeam) then
                show(c,false)
                continue
            end
            local position = part.Position
            if Provider.Position then position = Provider:Position(c.Id) end
            if not position then show(c,false);continue end
            local delta=position-origin
            local distanceSquared=delta:Dot(delta)
            if distanceSquared>maxDistanceSquared then show(c,false);continue end
            local point = camera:WorldToViewportPoint(position+AnchorOffset)
            if point.Z < 0.2 then show(c,false);continue end
            -- Constant world-space height and ratio: stable shape, perspective scaling. The size is eased
            -- (not the position, which must not lag), so walking bob and distance changes resize smoothly.
            local targetHeight = s.WorldHeight * s.Scale * focal / point.Z
            -- Eased only while the card stays on screen: beside the camera the depth nears zero and the raw
            -- height explodes, so carrying it over made the box swell for a moment after a fast turn.
            local smoothHeight = targetHeight
            if c.HeightFrame == DrawFrame - 1 and c.SmoothHeight then
                smoothHeight = c.SmoothHeight + (targetHeight - c.SmoothHeight) * ease
            end
            local height = math.floor(smoothHeight + 0.5)
            -- Text shrinks gently with distance: a bit larger up close, smaller far away, always readable.
            local textSize = math.floor(s.TextSize * math.clamp(1.2 - math.sqrt(distanceSquared) / 500, 0.8, 1.2) + 0.5)
            if c.LastTextSize ~= textSize then
                c.LastTextSize = textSize
                c.Name.TextSize, c.Distance.TextSize, c.Item.TextSize = textSize + 1, textSize, textSize
                c.Speed.TextSize, c.HPNumber.TextSize = textSize, textSize
            end
            local width = math.floor(height * s.WidthRatio + 0.5)
            local x, y = math.floor(point.X - width * 0.5 + 0.5), math.floor(point.Y - height * 0.5 + 0.5)
            if height < 5 or height > viewport.Y * 6 or x + width < 0 or x > viewport.X
                or y + height < 0 or y > viewport.Y then
                show(c,false)
                continue
            end
            c.SmoothHeight, c.HeightFrame = smoothHeight, DrawFrame
            if c.LastX~=x or c.LastY~=y then
                c.Root.Position=UDim2.fromOffset(x,y);c.LastX,c.LastY=x,y
            end
            if c.LastWidth~=width or c.LastHeight~=height then
                c.Root.Size=UDim2.fromOffset(width,height);c.LastWidth,c.LastHeight=width,height
            end
            drawSkeleton(r,camera,x,y,position,s)
            local ratio=r.HealthRatio
            local side=s.HealthPosition
            local horizontal=side=="Up" or side=="Down"
            local length=horizontal and width or height
            local fill=math.max(0,math.floor((length-2)*ratio+0.5))
            local hpY=math.clamp((height-2)*(1-ratio)-7,-7,math.max(-7,height-14))
            if c.LastFill~=fill then
                c.HP.Size=horizontal and UDim2.fromOffset(fill,5) or UDim2.fromOffset(5,fill)
                c.HP.Visible=fill>0;c.LastFill=fill
            end
            local hpPosition
            if horizontal then
                local hpX=1+fill-18
                hpPosition=side=="Up" and UDim2.fromOffset(hpX,-29) or UDim2.new(0,hpX,1,12)
            elseif side=="Right" then
                hpPosition=UDim2.new(1,14,0,hpY)
            else
                hpPosition=UDim2.fromOffset(-50,hpY)
            end
            if c.LastHPPosition~=hpPosition then c.HPNumber.Position=hpPosition;c.LastHPPosition=hpPosition end
            if s.Distance then
                local distance=math.floor(math.sqrt(distanceSquared)+.5)
                if c.LastDistance~=distance then c.Distance.Text=tostring(distance).." st";c.LastDistance=distance end
            end
            show(c,true)
            visible += 1
        end
        if self.Visible ~= visible then self.Visible = visible; Gui:SetAttribute("VisibleTargets", visible) end
    end
    local Binding = "MomentumESP_" .. game:GetService("HttpService"):GenerateGUID(false)
    local accumulated = 0
    local function heartbeat(dt)
        if not E.Alive or not E.Settings.Enabled then return end
        accumulated += dt
        if accumulated < 0.125 then return end
        accumulated = 0
        local ok, err = pcall(E.Refresh, E)
        if not ok then E.Errors += 1; E.LastError = tostring(err) end
    end
    local function render()
        if not E.Alive then return end
        local ok, err = pcall(E.Render, E)
        if not ok then E.Errors += 1; E.LastError = tostring(err) end
    end
    local bound=false
    function E:Schedule()
        local active=self.Alive and self.Settings.Enabled
        if active and not bound then
            accumulated=0;self.Connections[1]=Run.Heartbeat:Connect(heartbeat)
            -- Options.RenderPriority: games whose camera is finalized later than the Camera step (Kontra third person).
            Run:BindToRenderStep(Binding,Options.RenderPriority or Enum.RenderPriority.Camera.Value+2,render);bound=true
        elseif not active and bound then
            Run:UnbindFromRenderStep(Binding);bound=false
            self.Connections[1]:Disconnect();self.Connections[1]=nil
        end
    end
    function E:Destroy()
        if not self.Alive then return end
        self.Alive = false
        self:Schedule()
        for _, connection in ipairs(self.Connections) do connection:Disconnect() end
        Gui:Destroy()
        table.clear(self.Records)
    end
    local ok, err = pcall(function()if E.Settings.Enabled then E:Refresh()end;E:Schedule()end)
    if not ok then E:Destroy(); error(err) end
    return E
end

end)()

local ChamsStyles = (function()
-- Native Highlight styles, per-part Box style and migration of earlier settings.
local S = {Modes = {"Box", "Simple", "Glow", "Outline", "Wireframe"}}
local allowed = {Box = true, Simple = true, Glow = true, Outline = true, Wireframe = true}
function S.Normalize(value)
    if allowed[value] then return value end
    if value == "Neon" or value == "ForceField" then return "Glow" end
    return "Simple"
end
-- outline: explicit outline color, or nil to derive it from the fill color.
function S.Apply(highlight, mode, color, alpha, outline)
    highlight.FillColor = color
    if mode == "Outline" then
        highlight.OutlineColor = outline or color
        highlight.FillTransparency, highlight.OutlineTransparency = 1, alpha
    elseif mode == "Glow" then
        highlight.FillTransparency = math.min(1, alpha + 0.35)
        highlight.OutlineTransparency = alpha * 0.25
        highlight.OutlineColor = outline or color:Lerp(Color3.new(1, 1, 1), 0.2)
    else
        highlight.OutlineColor = outline or color
        highlight.FillTransparency, highlight.OutlineTransparency = alpha, outline and alpha * 0.5 or 1
    end
end
-- Held items and worn accessories are not body: no box and never hidden.
function S.IsGear(node)
    return node:FindFirstAncestorWhichIsA("Tool") ~= nil or node:FindFirstAncestorWhichIsA("Accessory") ~= nil
end
-- Standard blocky R15 dummy: one cube per part, sized for a 1.6-stud UpperTorso.
local R15 = {
    Head = Vector3.new(1.2, 1.2, 1.2),
    UpperTorso = Vector3.new(2, 1.6, 1), LowerTorso = Vector3.new(2, 0.4, 1),
    LeftUpperArm = Vector3.new(1, 1.169, 1), RightUpperArm = Vector3.new(1, 1.169, 1),
    LeftLowerArm = Vector3.new(1, 1.052, 1), RightLowerArm = Vector3.new(1, 1.052, 1),
    LeftHand = Vector3.new(1, 0.3, 1), RightHand = Vector3.new(1, 0.3, 1),
    LeftUpperLeg = Vector3.new(1, 1.217, 1), RightUpperLeg = Vector3.new(1, 1.217, 1),
    LeftLowerLeg = Vector3.new(1, 1.193, 1), RightLowerLeg = Vector3.new(1, 1.193, 1),
    LeftFoot = Vector3.new(1, 0.3, 1), RightFoot = Vector3.new(1, 0.3, 1),
}
-- Classic blocky R15 dummy skeleton (measured on a stock blocky R15 rig, scale 1): part, parent part,
-- Motor6D name, C0 and C1 positions. Parents come before children. Box chams rebuild the body from this
-- skeleton with the player's joint rotations, so every R15 body shape gets the classic dummy layout.
S.Skeleton = {
    {"LowerTorso", "HumanoidRootPart", "Root", Vector3.new(0, -1, 0), Vector3.new(0, -0.2, 0)},
    {"UpperTorso", "LowerTorso", "Waist", Vector3.new(0, 0.2, 0), Vector3.new(0, -0.8, 0)},
    {"Head", "UpperTorso", "Neck", Vector3.new(0, 0.8, 0), Vector3.new(0, -0.586, 0)},
    {"LeftUpperArm", "UpperTorso", "LeftShoulder", Vector3.new(-1, 0.563, 0), Vector3.new(0.5, 0.394, 0)},
    {"RightUpperArm", "UpperTorso", "RightShoulder", Vector3.new(1, 0.563, 0), Vector3.new(-0.5, 0.394, 0)},
    {"LeftLowerArm", "LeftUpperArm", "LeftElbow", Vector3.new(0, -0.334, 0), Vector3.new(0, 0.259, 0)},
    {"RightLowerArm", "RightUpperArm", "RightElbow", Vector3.new(0, -0.334, 0), Vector3.new(0, 0.259, 0)},
    {"LeftHand", "LeftLowerArm", "LeftWrist", Vector3.new(0, -0.501, 0), Vector3.new(0, 0.125, 0)},
    {"RightHand", "RightLowerArm", "RightWrist", Vector3.new(0, -0.501, 0), Vector3.new(0, 0.125, 0)},
    {"LeftUpperLeg", "LowerTorso", "LeftHip", Vector3.new(-0.5, -0.2, 0), Vector3.new(0, 0.421, 0)},
    {"RightUpperLeg", "LowerTorso", "RightHip", Vector3.new(0.5, -0.2, 0), Vector3.new(0, 0.421, 0)},
    {"LeftLowerLeg", "LeftUpperLeg", "LeftKnee", Vector3.new(0, -0.401, 0), Vector3.new(0, 0.379, 0)},
    {"RightLowerLeg", "RightUpperLeg", "RightKnee", Vector3.new(0, -0.401, 0), Vector3.new(0, 0.379, 0)},
    {"LeftFoot", "LeftLowerLeg", "LeftAnkle", Vector3.new(0, -0.547, 0), Vector3.new(0, 0.102, 0)},
    {"RightFoot", "RightLowerLeg", "RightAnkle", Vector3.new(0, -0.547, 0), Vector3.new(0, 0.102, 0)},
}
local function rigPart(model, name)
    local part = model:FindFirstChild(name) or model:FindFirstChild(name, true)
    return part and part:IsA("BasePart") and part or nil
end
-- Dummy scale for an R15 player: the classic dummy stands 3 studs from root center to soles, so scaling
-- by (HipHeight + half root height) / 3 keeps the block feet on the ground for any body height.
function S.RigScale(model)
    local humanoid = model:FindFirstChildOfClass("Humanoid")
    local root = rigPart(model, "HumanoidRootPart")
    if humanoid and root and humanoid.RigType == Enum.HumanoidRigType.R15 and humanoid.HipHeight > 0 then
        return math.clamp((humanoid.HipHeight + root.Size.Y * 0.5) / 3, 0.3, 3)
    end
    local torso = rigPart(model, "UpperTorso")
    return torso and math.clamp(torso.Size.Y / 1.6, 0.3, 3) or nil
end
-- R15 rig for box chams: the player's Motor6Ds paired with the dummy joint offsets. nil for R6/custom bodies.
function S.BuildRig(model)
    local root = rigPart(model, "HumanoidRootPart")
    if not root or not rigPart(model, "UpperTorso") then return nil end
    local scale = S.RigScale(model)
    local joints, parts = {}, {}
    for _, j in ipairs(S.Skeleton) do
        local part = rigPart(model, j[1])
        local motor = part and part:FindFirstChild(j[3])
        if motor and motor:IsA("Motor6D") then
            joints[#joints + 1] = {Name = j[1], Parent = j[2], Motor = motor,
                C0 = CFrame.new(j[4] * scale), C1 = CFrame.new(-j[5] * scale)}
            parts[part] = j[1]
        end
    end
    if #joints == 0 then return nil end
    return {Root = root, Joints = joints, Parts = parts, Pose = {}}
end
-- Dummy part CFrames for the current frame: dummy joint positions, the player's joint rotations
-- (C0/C1 rotation and the animated Transform), chained from the real root.
function S.PoseRig(rig)
    local pose = rig.Pose
    table.clear(pose)
    pose.HumanoidRootPart = rig.Root.CFrame
    for _, j in ipairs(rig.Joints) do
        local parent, m = pose[j.Parent], j.Motor
        if parent and m.Parent then
            pose[j.Name] = parent * j.C0 * m.C0.Rotation * m.Transform * m.C1.Rotation:Inverse() * j.C1
        end
    end
    return pose
end
-- Box groups: one block per visible body part. R15 parts carry the dummy cube size, scaled to the player.
-- isBody(part, model): optional provider filter for games whose gear is not Tools/Accessories.
function S.BoxGroups(model, isBody)
    local torso = model:FindFirstChild("UpperTorso")
    local scale = torso and torso:IsA("BasePart") and S.RigScale(model) or nil
    local groups = {}
    for _, node in ipairs(model:GetDescendants()) do
        local body = node:IsA("BasePart") and node.Name ~= "HumanoidRootPart" and node.Transparency < 1
        if isBody then body = body and isBody(node, model) else body = body and not S.IsGear(node) end
        if body then
            local cube = scale and R15[node.Name]
            groups[#groups + 1] = {Anchor = node, Parts = {node}, Size = cube and cube * scale or nil}
        end
    end
    return groups
end
-- Block for one group, as an offset from its anchor part plus a size (R6 body proportions).
-- Merged R15 limbs become one straight block hanging from the shoulder/hip/chest, like an R6 limb;
-- the block is welded to the anchor, so it moves with it and needs no per-frame update.
function S.BlockLayout(group, head)
    local anchor = group.Anchor
    if group.Size then return CFrame.new(), group.Size end
    if #group.Parts > 1 then
        local width, depth, length = 0, 0, 0
        for _, part in ipairs(group.Parts) do
            local size = part.Size
            width, depth, length = math.max(width, size.X), math.max(depth, size.Z), length + size.Y
        end
        -- R15 limb parts overlap at elbows/knees: trim so arms and legs end at the hand/foot like R6.
        if #group.Parts >= 3 then length *= 0.9 end
        return CFrame.new(0, anchor.Size.Y * 0.5 - length * 0.5, 0), Vector3.new(width, length, depth)
    end
    local size = anchor.Size
    if anchor == head then
        -- R6 heads are 2x1x1 parts with a wider mesh, R15 head meshes have wide bounds: use a cube.
        local side = math.min(size.X, size.Y, size.Z)
        -- R6 head (2x1x1 part with a mesh): same proportion as the blocky dummy head, 1.2 per stud of thickness.
        if anchor:FindFirstChildWhichIsA("SpecialMesh") then side *= 1.2 end
        size = Vector3.new(side, side, side)
    end
    return CFrame.new(), size
end
-- Outline of a flat block: the 12 edges of its cube, drawn by one WireframeHandleAdornment.
function S.DrawEdges(wire, size)
    local h = size * 0.5
    local function p(x, y, z) return Vector3.new(x * h.X, y * h.Y, z * h.Z) end
    wire:Clear()
    for _, a in ipairs({-1, 1}) do
        for _, b in ipairs({-1, 1}) do
            wire:AddLine(p(-1, a, b), p(1, a, b))
            wire:AddLine(p(a, -1, b), p(a, 1, b))
            wire:AddLine(p(a, b, -1), p(a, b, 1))
        end
    end
end
-- Flat: drawn-on-top blocks. Others: real local blocks with that material plus a Highlight.
-- Fixed draw order for flat blocks (AlwaysOnTop adornments sort by ZIndex). Without it Roblox re-sorts
-- overlapping translucent blocks as the camera moves and the overlaps flicker brighter/darker.
local Layers = {
    Torso = 2, UpperTorso = 2, LowerTorso = 2,
    ["Left Arm"] = 3, ["Right Arm"] = 3, ["Left Leg"] = 3, ["Right Leg"] = 3,
    LeftUpperArm = 3, RightUpperArm = 3, LeftUpperLeg = 3, RightUpperLeg = 3,
    LeftLowerArm = 4, RightLowerArm = 4, LeftLowerLeg = 4, RightLowerLeg = 4,
    LeftHand = 5, RightHand = 5, LeftFoot = 5, RightFoot = 5,
    Head = 6,
}
function S.BoxLayer(part) return Layers[part.Name] or 1 end
S.BoxMaterials = {"Flat", "Plastic", "SmoothPlastic", "Neon", "ForceField"}
function S.ApplySolid(part, color, material)
    part.Color = color
    part.Material = Enum.Material[material] or Enum.Material.Plastic
end
function S.HeadParts(model,head)
    local parts={}
    if not head or not head:IsA("BasePart")or not head:IsDescendantOf(model)then return parts end
    parts[head]=true
    for _,accessory in ipairs(model:GetDescendants())do
        if not accessory:IsA("Accessory")then continue end
        local partName=accessory:GetAttribute("Part")
        local attached,resolved=partName==head.Name,partName~=nil
        if not resolved then for _,node in ipairs(accessory:GetDescendants())do
            local a,b
            if node:IsA("RigidConstraint")then
                a,b=node.Attachment0,node.Attachment1
            elseif node:IsA("JointInstance")or node:IsA("WeldConstraint")then
                a,b=node.Part0,node.Part1
            end
            for _,anchor in pairs({a,b})do
                if anchor:IsDescendantOf(model)and not anchor:IsDescendantOf(accessory)then
                    resolved=true;attached=anchor==head or anchor:IsDescendantOf(head);break
                end
            end
            if resolved then break end
        end end
        if not resolved then for _,node in ipairs(accessory:GetDescendants())do
            if node:IsA("Attachment")then
                local anchor=head:FindFirstChild(node.Name,true)
                attached=anchor and anchor:IsA("Attachment")
            end
            if attached then break end
        end end
        if attached then for _,node in ipairs(accessory:GetDescendants())do
            if node:IsA("BasePart")then parts[node]=true end
        end end
    end
    return parts
end
function S.Migrate(data)
    local out = table.clone(data)
    if out.Chams_VisibleEnabled ~= nil or out.Chams_ThroughWalls ~= nil then
        out.Chams_Color = data.Chams_VisibleColor or data.Chams_Color
        out.Chams_Transparency = data.Chams_VisibleTransparency or data.Chams_Transparency
        out.Chams_Mode = data.Chams_VisibleMaterialEnabled and S.Normalize(data.Chams_VisibleMaterial) or "Simple"
        out.Chams_VisibleColorEnabled, out.Chams_VisibleModeEnabled = false, false
        out.Chams_VisibleColor = data.Chams_HiddenColor
    else
        if out.Chams_Mode == nil and out.Chams_Material ~= nil then out.Chams_Mode = S.Normalize(out.Chams_Material) end
        if out.Chams_VisibleModeEnabled == nil and out.Chams_VisibleMaterialEnabled ~= nil then
            out.Chams_VisibleModeEnabled = out.Chams_VisibleMaterialEnabled
        end
    end
    if out.Chams_VisibleMode == nil and out.Chams_VisibleMaterial ~= nil then out.Chams_VisibleMode = S.Normalize(out.Chams_VisibleMaterial) end
    if out.Chams_Mode ~= nil then out.Chams_Mode = S.Normalize(out.Chams_Mode) end
    if out.Chams_VisibleMode ~= nil then out.Chams_VisibleMode = S.Normalize(out.Chams_VisibleMode) end
    for _, key in ipairs({"Material", "MaterialThroughWalls", "VisibleMaterialEnabled", "VisibleMaterial",
        "VisibleEnabled", "VisibleTransparency", "HiddenEnabled", "HiddenColor", "HiddenTransparency",
        "HiddenMaterialEnabled", "HiddenMaterial", "ThroughWalls"}) do out["Chams_" .. key] = nil end
    return out
end
return S
end)()
local RawChamsRenderer = (function()
-- Direct full-model Highlight: no duplicate geometry or separate camera.
return function(Provider, OptionsOrLegacyFactory, LegacyOptions)
    local Options = type(OptionsOrLegacyFactory) == "table" and OptionsOrLegacyFactory or LegacyOptions or {}
    local Styles = assert(Options.Styles, "Chams styles are required")
    local Run = Options.RunService or game:GetService("RunService")
    local C = {Alive = true, Records = {}, Errors = 0, Revision = 1, Generation = 0,
        Targets = 0, Visible = 0, Hidden = 0, Refreshes=0, VisibilityChecks=0, Scoped=false, Settings = {
            Enabled = true, TeamCheck = false, MaxDistance = 2000, Mode = "Box",
            Color = Color3.fromRGB(214, 220, 236), Transparency = 0.35,
            OutlineEnabled = false, OutlineColor = Color3.fromRGB(255, 255, 255),
            GlowEnabled = false, GlowColor = Color3.fromRGB(240, 240, 240), GlowIntensity = 0.65, GlowRadius = 8,
            HideOriginal = true, BoxMaterial = "Flat",
            VisibleColorEnabled = false, VisibleColor = Color3.fromRGB(108, 220, 148),
            VisibleModeEnabled = false, VisibleMode = "Glow",
            HeadEnabled = false, HeadColor = Color3.fromRGB(255, 120, 135),
            OptimizeScope = true,
        }}
    local supplied = Options.Settings or {}
    for key, value in pairs(supplied) do if C.Settings[key] ~= nil then C.Settings[key] = value end end
    C.Settings.Mode = Styles.Normalize(supplied.Mode or supplied.Material or C.Settings.Mode)
    C.Settings.VisibleMode = Styles.Normalize(supplied.VisibleMode or supplied.VisibleMaterial or C.Settings.VisibleMode)
    if supplied.VisibleModeEnabled == nil and supplied.VisibleMaterialEnabled ~= nil then
        C.Settings.VisibleModeEnabled = supplied.VisibleMaterialEnabled
    end
    local Container = Instance.new("Folder")
    Container.Name, Container.Parent = "MomentumChams", Options.Parent or workspace
    C.Container = Container
    -- Material blocks are real local parts: they must live in the world, under the camera (never replicated).
    local SolidRoot = Instance.new("Folder")
    SolidRoot.Name = "MomentumChamsBoxes"
    C.SolidRoot = SolidRoot
    -- FlatOnly: games that watch the world for foreign instances get adornment-only blocks (nothing in workspace).
    local FlatOnly = Options.FlatOnly == true
    C.FlatOnly = FlatOnly
    C.BoxMaterialChoices = FlatOnly and {"Flat"} or Styles.BoxMaterials
    if FlatOnly then C.Settings.BoxMaterial="Flat"end
    local Params = RaycastParams.new()
    Params.FilterType, Params.IgnoreWater = Enum.RaycastFilterType.Exclude, true
    local LastCharacter, LastCamera
    local function visible(target, camera)
        local position = camera.CFrame.Position
        local function clear(point)
            local result = workspace:Raycast(position, point - position, Params)
            return not result or result.Instance:IsDescendantOf(target.Model)
        end
        if clear(target.Anchor.Position) then return true end
        return target.Head and target.Head.Parent and clear(target.Head.Position) or false
    end
    local checkVisibility = Options.IsVisible or visible
    local function clearBoxes(r)
        if r.BoxModel then r.BoxModel:Destroy();r.BoxModel,r.BoxHighlight=nil,nil end
        if r.BoxFlat then for _,box in pairs(r.Boxes)do box:Destroy()end end
        for _,wire in pairs(r.Edges)do wire:Destroy()end
        table.clear(r.Boxes);table.clear(r.Edges);r.BoxKey=nil;r.BoxDirty=true;r.Rig=nil
    end
    local meshCache={}
    local AssetService=game:GetService("AssetService")
    -- Generic triangulated surface when the experience does not permit mesh inspection.
    local fallbackPoints={}
    do
        local sectors,rings=12,6
        local function point(row,column)
            local latitude=math.pi*row/rings
            local angle=2*math.pi*column/sectors
            return Vector3.new(.5*math.sin(latitude)*math.cos(angle),.5*math.cos(latitude),.5*math.sin(latitude)*math.sin(angle))
        end
        local function edge(a,b)
            if (a-b).Magnitude>.0001 then fallbackPoints[#fallbackPoints+1]=a;fallbackPoints[#fallbackPoints+1]=b end
        end
        for row=0,rings-1 do
            for column=0,sectors-1 do
                local a,b=point(row,column),point(row,column+1)
                local c,d=point(row+1,column),point(row+1,column+1)
                edge(a,b);edge(a,c);edge(b,c)
                if row==rings-1 then edge(c,d)end
            end
        end
    end
    local function meshPoints(part)
        if not part:IsA("MeshPart")then return fallbackPoints end
        local key=part.MeshId
        if key==""then key=part end
        local entry=meshCache[key]
        if not entry then
            entry={Points=fallbackPoints};meshCache[key]=entry
            task.spawn(function()
                local mesh
                local ok,points=pcall(function()
                    mesh=AssetService:CreateEditableMeshAsync(part.MeshContent)
                    if not mesh then return nil end
                    local center,size=mesh:GetCenter(),mesh:GetSize()
                    if math.min(size.X,size.Y,size.Z)<=0 then return nil end
                    local faces=mesh:GetFaces()
                    local result,seen,vertices={},{},{}
                    local function vertex(id)
                        if not vertices[id]then vertices[id]=(mesh:GetPosition(id)-center)/size end
                        return vertices[id]
                    end
                    local function edge(a,b)
                        if a>b then a,b=b,a end
                        local key=tostring(a)..":"..tostring(b)
                        if seen[key]then return end
                        seen[key]=true
                        result[#result+1]=vertex(a);result[#result+1]=vertex(b)
                    end
                    -- Bound per-part drawing cost while spreading samples across the mesh.
                    local stride=math.max(1,math.ceil(#faces/240))
                    for i=1,#faces,stride do
                        local ids=mesh:GetFaceVertices(faces[i])
                        for n=1,#ids do edge(ids[n],ids[n%#ids+1])end
                    end
                    return #result>0 and result or nil
                end)
                if mesh then mesh:Destroy()end
                if C.Alive and ok and points then entry.Points=points end
            end)
        end
        return entry.Points
    end
    local function clearWireframe(r)
        for _,entry in pairs(r.Wires)do entry.Wire:Destroy()end
        table.clear(r.Wires)
    end
    local function poseWireframes()
        for _,r in pairs(C.Records)do
            for part,entry in pairs(r.Wires)do
                if entry.Wire.Visible and part.Parent then entry.Wire.CFrame=part.CFrame end
            end
        end
    end
    local function renderWireframe(r,target,color,alpha,outline,settings)
        if r.GeometryDirty or r.Mode~="Wireframe"then
            clearWireframe(r)
            for _,group in ipairs(Styles.BoxGroups(target.Model,Provider.IsBody))do
                local part=group.Anchor
                local wire=Instance.new("WireframeHandleAdornment")
                wire.Name,wire.AlwaysOnTop,wire.ZIndex,wire.Thickness="PlayerWireframe",true,7,1
                wire.Adornee,wire.CFrame,wire.Visible,wire.Parent=workspace.Terrain,part.CFrame,false,Container
                r.Wires[part]={Wire=wire}
            end
            r.GeometryDirty=false
        end
        for part,entry in pairs(r.Wires)do
            local wire=entry.Wire
            if part.Parent then
                local points=meshPoints(part)
                local tint=(settings.HeadEnabled and part==target.Head)and settings.HeadColor or outline or color
                -- Line properties are baked at AddLines time; redraw only on an actual change.
                if entry.Points~=points or entry.Size~=part.Size or entry.Color~=tint or entry.Alpha~=alpha then
                    entry.Points,entry.Size,entry.Color,entry.Alpha=points,part.Size,tint,alpha
                    local scaled=table.create(#points)
                    for i,point in ipairs(points)do scaled[i]=point*entry.Size end
                    wire:Clear()
                    wire.Color3,wire.Transparency=tint,alpha
                    wire:AddLines(scaled)
                end
                wire.CFrame,wire.Visible=part.CFrame,part.Transparency<1
            else
                wire:Destroy();r.Wires[part]=nil
            end
        end
    end
    -- R15 box bodies follow the classic dummy skeleton: re-posed every frame from the player's joints.
    local function poseBoxes()
        for _,r in pairs(C.Records)do
            local rig=r.Rig
            if not rig or not r.BoxesShown or not rig.Root.Parent then continue end
            local pose=Styles.PoseRig(rig)
            for part,name in pairs(rig.Parts)do
                local cf,box=pose[name],r.Boxes[part]
                if cf and box then
                    if r.BoxFlat then
                        -- Adorned to its own visible body part (adornments on the transparent root are not drawn).
                        local offset=part.CFrame:Inverse()*cf
                        box.CFrame=offset
                        local wire=r.Edges[part]
                        if wire then wire.CFrame=offset end
                    else box.CFrame=cf end
                end
            end
        end
    end
    local function showOriginal(r)
        if not next(r.Hidden)then return end
        for node,previous in pairs(r.Hidden)do if node.Parent then node.LocalTransparencyModifier=previous end end
        table.clear(r.Hidden)
    end
    -- Provider body filter: blocks are built on the body only. Hide original still hides the whole look
    -- (body, worn gear, held weapon models), so only the block body remains; Tools are left alone.
    local isBody=Provider.IsBody
    local function hideOriginal(r,model)
        for _,node in ipairs(model:GetDescendants())do
            if(node:IsA("BasePart")or node:IsA("Decal"))and r.Hidden[node]==nil and not node:FindFirstAncestorWhichIsA("Tool")then
                r.Hidden[node]=node.LocalTransparencyModifier;node.LocalTransparencyModifier=1
            end
        end
    end
    function C:Remove(id)
        local r = self.Records[id]
        if r then
            for _,connection in ipairs(r.Connections)do connection:Disconnect()end
            for _,h in pairs(r.HeadHighlights)do h:Destroy()end
            clearBoxes(r);clearWireframe(r);showOriginal(r)
            r.Highlight:Destroy(); self.Records[id] = nil
        end
    end
    function C:Resolve(seen)
        local s = self.Settings
        return seen and s.VisibleColorEnabled and s.VisibleColor or s.Color, s.Transparency,
            seen and s.VisibleModeEnabled and s.VisibleMode or s.Mode
    end
    function C:Hide(r)
        if r.Active then r.Highlight.Enabled, r.Active = false, false end
        for _,h in pairs(r.HeadHighlights)do if h.Enabled then h.Enabled=false end end
        for _,entry in pairs(r.Wires)do entry.Wire.Visible=false end
        if r.BoxesShown then
            if r.BoxModel then r.BoxModel.Parent=nil end
            if r.BoxFlat then for _,box in pairs(r.Boxes)do box.Visible=false end end
            for _,wire in pairs(r.Edges)do wire.Visible=false end
            r.BoxesShown=false;r.BoxKey=nil
        end
        showOriginal(r);r.OriginalHidden=false
    end
    function C:Refresh()
        local started=os.clock()
        local camera = Options.GetCamera and Options.GetCamera()or workspace.CurrentCamera
        if not camera then
            for _, r in pairs(self.Records) do self:Hide(r) end
            return
        end
        local character = Provider:LocalCharacter()
        if LastCharacter ~= character or LastCamera ~= camera then
            LastCharacter, LastCamera = character, camera
            local ignore = {camera}
            if character then ignore[#ignore + 1] = character end
            Params.FilterDescendantsInstances = ignore
        end
        local s, team, cameraPos = self.Settings, Provider:LocalTeam(), camera.CFrame.Position
        local needsVisibility = s.VisibleColorEnabled or s.VisibleModeEnabled
        local light=self.Scoped and s.OptimizeScope
        local now=os.clock()
        local viewport=camera.ViewportSize
        local focal=viewport.Y*.5/math.tan(math.rad(math.clamp(camera.FieldOfView,1,179))*.5)
        local limit = s.MaxDistance * s.MaxDistance
        local count, shown, hidden = 0, 0, 0
        self.Generation += 1
        local generation = self.Generation
        for id, target in pairs(Provider:Read()) do
            if not target.Model or not target.Anchor or not target.Anchor.Parent then continue end
            local r = self.Records[id]
            if r and r.Model ~= target.Model then self:Remove(id); r = nil end
            if r then r.Generation=generation end
            count+=1
            local delta=target.Anchor.Position-cameraPos
            if delta:Dot(delta)>limit or(s.TeamCheck and target.Team~=nil and target.Team==team)then
                if r then self:Hide(r)end;continue
            end
            local point=camera:WorldToViewportPoint(target.Anchor.Position)
            local radius=r and r.Radius or 7
            local margin=point.Z>0 and math.max(8,radius*focal/math.max(.05,point.Z-radius))or 8
            if point.Z<=0 or point.X < -margin or point.X>viewport.X+margin or point.Y < -margin or point.Y>viewport.Y+margin then
                if r then self:Hide(r)end;continue
            end
            if not r then
                local h = Instance.new("Highlight")
                h.Name, h.Adornee, h.Enabled = "CharacterChams", target.Model, false
                h.DepthMode, h.Parent = Enum.HighlightDepthMode.AlwaysOnTop, Container
                r = {Model = target.Model, Highlight = h, Active = false,HeadHighlights={},HeadDirty=true,GeometryDirty=true,
                    Boxes={},Edges={},Wires={},Hidden={},BoxDirty=true,Radius = target.Model:GetExtentsSize().Magnitude * 0.5}
                local record=r
                local function dirty(node)
                    if node:IsA("BasePart")or node:IsA("Accessory")or node:IsA("Decal")then
                        record.HeadDirty,record.GeometryDirty,record.BoxDirty=true,true,true
                    end
                end
                r.Connections={target.Model.DescendantAdded:Connect(dirty),target.Model.DescendantRemoving:Connect(dirty)}
                self.Records[id] = r
            end
            r.Generation = generation
            if needsVisibility and (not r.VisibilityAt or now-r.VisibilityAt>=.2)then
                r.Seen=checkVisibility(target,camera);r.VisibilityAt=now;self.VisibilityChecks+=1
            end
            local seen = needsVisibility and r.Seen or false
            r.IsVisible = needsVisibility and seen or nil
            local color, alpha, mode = self:Resolve(seen)
            if light and mode=="Glow"then mode="Simple"end
            if alpha >= 1 then self:Hide(r); continue end
            if needsVisibility then if seen then shown += 1 else hidden += 1 end end
            local outline=s.OutlineEnabled and s.OutlineColor or nil
            if mode=="Wireframe"then
                if r.Active then r.Highlight.Enabled,r.Active=false,false end
                for part,h in pairs(r.HeadHighlights)do h:Destroy();r.HeadHighlights[part]=nil end
                r.HeadHighlight,r.HeadRevision,r.HeadParts,r.HeadDirty=nil,nil,nil,true
                if next(r.Boxes)then clearBoxes(r);r.BoxesShown=false end
                renderWireframe(r,target,color,alpha,outline,s)
                if s.HideOriginal then
                    if not r.OriginalHidden or r.WireHiddenRevision~=self.Revision then
                        hideOriginal(r,target.Model);r.OriginalHidden=true;r.WireHiddenRevision=self.Revision
                    end
                else
                    showOriginal(r);r.OriginalHidden=false
                end
                r.Mode=mode
                continue
            elseif r.Mode=="Wireframe"then
                clearWireframe(r);showOriginal(r);r.OriginalHidden=false;r.GeometryDirty=true;r.Mode=nil
            end
            if mode=="Box"then
                if r.Active then r.Highlight.Enabled,r.Active=false,false end
                for part,h in pairs(r.HeadHighlights)do h:Destroy();r.HeadHighlights[part]=nil end
                r.HeadHighlight,r.HeadRevision,r.HeadParts,r.HeadDirty,r.Mode=nil,nil,nil,true,mode
                local head=s.HeadEnabled and target.Head or nil
                local material=FlatOnly and "Flat" or s.BoxMaterial
                if r.BoxMaterial~=material then r.BoxDirty=true end
                if r.BoxDirty then
                    -- One block per body part (R15 parts use the blocky dummy cube sizes).
                    -- Flat: drawn-on-top adornments, no world geometry. Material: real local parts welded
                    -- to the body, wrapped by one Highlight so the outline follows the silhouette.
                    clearBoxes(r)
                    r.BoxMaterial=material
                    r.BoxFlat=material=="Flat"
                    local holder=not r.BoxFlat and Instance.new("Model")or nil
                    if holder then holder.Name="BoxChams"end
                    -- R15: blocks sit on the classic dummy skeleton instead of the real part centers.
                    local rig=Styles.BuildRig(target.Model)
                    local pose=rig and Styles.PoseRig(rig)
                    r.Rig=rig
                    for _,group in ipairs(Styles.BoxGroups(target.Model,isBody))do
                        local part=group.Anchor
                        local offset,size=Styles.BlockLayout(group,target.Head)
                        local rigged=rig and rig.Parts[part]and pose[rig.Parts[part]]
                        if rig and not rigged then rig.Parts[part]=nil end
                        if r.BoxFlat then
                            if rigged then offset=part.CFrame:Inverse()*rigged end
                            local box=Instance.new("BoxHandleAdornment")
                            box.Name,box.AlwaysOnTop,box.ZIndex,box.Visible="BoxChams",true,Styles.BoxLayer(part),false
                            box.CFrame,box.Size,box.Adornee,box.Parent=offset,size,part,Container
                            local wire=Instance.new("WireframeHandleAdornment")
                            wire.Name,wire.AlwaysOnTop,wire.ZIndex,wire.Visible="BoxChamsEdge",true,7,false
                            wire.CFrame,wire.Adornee,wire.Parent=offset,part,Container
                            Styles.DrawEdges(wire,size)
                            r.Boxes[part],r.Edges[part]=box,wire
                            continue
                        end
                        local block=Instance.new("Part")
                        block.Name,block.Anchored,block.CanCollide,block.CanQuery,block.CanTouch=part.Name,false,false,false,false
                        -- Slightly larger than the body part: faces never coincide with the original (no z-fighting
                        -- when Hide original is off).
                        block.Massless,block.CastShadow,block.Size=true,false,size+Vector3.new(.08,.08,.08)
                        block.TopSurface,block.BottomSurface=Enum.SurfaceType.Smooth,Enum.SurfaceType.Smooth
                        if rigged then
                            -- Moved every frame by poseBoxes: anchored, no weld.
                            block.Anchored,block.CFrame=true,rigged
                        else
                            block.CFrame=part.CFrame*offset
                            local weld=Instance.new("WeldConstraint");weld.Part0,weld.Part1,weld.Parent=block,part,block
                        end
                        block.Parent=holder
                        r.Boxes[part]=block
                    end
                    if holder then
                        local glow=Instance.new("Highlight")
                        glow.Name,glow.DepthMode="BoxChamsGlow",Enum.HighlightDepthMode.AlwaysOnTop
                        glow.Adornee,glow.Parent=holder,holder
                        r.BoxModel,r.BoxHighlight=holder,glow
                    end
                    r.BoxDirty,r.BoxKey,r.OriginalHidden=false,nil,false
                end
                -- Cheap change check (no string building every refresh): revision covers every setting.
                local headColor=head and s.HeadColor or false
                local key=r.BoxKey
                local same=key and key.Color==color and key.Alpha==alpha and key.Head==headColor and key.Revision==self.Revision
                if not same then key={Color=color,Alpha=alpha,Head=headColor,Revision=self.Revision}end
                if not same and r.BoxFlat then
                    for part,box in pairs(r.Boxes)do
                        box.Color3,box.Transparency,box.Visible=part==head and s.HeadColor or color,alpha,true
                        local wire=r.Edges[part]
                        if wire then
                            wire.Visible=outline~=nil
                            if outline then wire.Color3,wire.Transparency,wire.Thickness=outline,alpha*.5,2 end
                        end
                    end
                    r.BoxKey,r.BoxesShown=key,true
                elseif not same then
                    for part,block in pairs(r.Boxes)do
                        Styles.ApplySolid(block,part==head and s.HeadColor or color,s.BoxMaterial)
                    end
                    local glow=r.BoxHighlight
                    glow.FillColor,glow.FillTransparency=color,alpha
                    glow.OutlineColor,glow.OutlineTransparency=outline or color,outline and 0 or 1
                    -- Only material blocks need world geometry: the folder enters the camera just for them.
                    if SolidRoot.Parent~=camera then SolidRoot.Parent=camera end
                    r.BoxModel.Parent=SolidRoot
                    r.BoxKey,r.BoxesShown=key,true
                end
                if s.HideOriginal then
                    if not r.OriginalHidden then hideOriginal(r,target.Model);r.OriginalHidden=true end
                else
                    showOriginal(r);r.OriginalHidden=false
                end
                continue
            elseif next(r.Boxes)then
                clearBoxes(r);showOriginal(r);r.OriginalHidden=false;r.BoxesShown=false
            end
            if r.GeometryDirty then
                -- Rebind after pooled accessories/parts change without moving any geometry.
                r.Highlight.Adornee=nil;r.Highlight.Adornee=target.Model;r.GeometryDirty=false
            end
            if not r.Active or r.Mode ~= mode or r.Revision ~= self.Revision or r.Color ~= color or r.Alpha ~= alpha then
                Styles.Apply(r.Highlight, mode, color, alpha, outline)
                r.Highlight.Enabled = true
            end
            r.Active, r.Mode, r.Revision, r.Color, r.Alpha = true, mode, self.Revision, color, alpha
            local head=target.Head
            if s.HeadEnabled and head and head:IsA("BasePart")and head:IsDescendantOf(target.Model)then
                if r.HeadDirty or r.Head~=head then
                    r.HeadParts=Styles.HeadParts(target.Model,head);r.HeadDirty=false;r.Head=head
                    for part,h in pairs(r.HeadHighlights)do if not r.HeadParts[part]then h:Destroy();r.HeadHighlights[part]=nil end end
                end
                for part in pairs(r.HeadParts)do
                    local h=r.HeadHighlights[part]
                    if not h then
                        h=Instance.new("Highlight");h.Name=part==head and "HeadChams"or"HeadAccessoryChams";h.Enabled=false
                        h.Adornee=part;h.DepthMode=Enum.HighlightDepthMode.AlwaysOnTop;h.Parent=Container
                        r.HeadHighlights[part]=h
                    end
                    if not h.Enabled or r.HeadRevision~=self.Revision or r.HeadMode~=mode then Styles.Apply(h,mode,s.HeadColor,alpha,outline)end
                    if not h.Enabled then h.Enabled=true end
                end
                r.HeadHighlight=r.HeadHighlights[head]
                r.HeadRevision,r.HeadMode=self.Revision,mode
            else
                for part,h in pairs(r.HeadHighlights)do h:Destroy();r.HeadHighlights[part]=nil end
                r.HeadHighlight,r.HeadRevision,r.HeadParts=nil,nil,nil
                r.HeadDirty=true
            end
        end
        for id, r in pairs(self.Records) do if r.Generation ~= generation then self:Remove(id) end end
        self.Targets, self.Visible, self.Hidden = count, shown, hidden
        self.Refreshes+=1;self.LastRefreshMs=(os.clock()-started)*1000
    end
    function C:SetScoped(value)
        value=value==true
        if self.Scoped==value then return end
        self.Scoped=value
        if self.Settings.Enabled and self.Settings.Transparency<1 then self:Refresh()end
    end
    local accumulated = 0
    local function tick(dt)
        accumulated += dt
        if accumulated < 0.2 then return end
        accumulated = 0
        local ok, err = pcall(C.Refresh, C)
        if not ok then C.Errors += 1; C.LastError = tostring(err) end
    end
    function C:Schedule()
        local s = self.Settings
        local active = self.Alive and s.Enabled and s.Transparency < 1
        if active and not self.Connection then
            accumulated = 0
            self.Connection = Run.Heartbeat:Connect(tick)
            self.PoseConnection = Run.RenderStepped:Connect(function()
                local ok, err = pcall(function()poseBoxes();poseWireframes()end)
                if not ok then C.Errors += 1; C.LastError = tostring(err) end
            end)
        elseif not active and self.Connection then
            self.Connection:Disconnect()
            self.Connection = nil
            if self.PoseConnection then self.PoseConnection:Disconnect(); self.PoseConnection = nil end
        end
    end
    function C:Set(key, value)
        if key=="BoxMaterial" and FlatOnly then value="Flat"end
        if key == "MaterialThroughWalls" then return end
        if key == "Material" then key = "Mode"
        elseif key == "VisibleMaterial" then key = "VisibleMode"
        elseif key == "VisibleMaterialEnabled" then key = "VisibleModeEnabled" end
        if key == "Mode" or key == "VisibleMode" then value = Styles.Normalize(value) end
        if self.Settings[key] == nil or self.Settings[key] == value then return end
        self.Settings[key] = value
        self.Revision += 1
        if self.Settings.Enabled and self.Settings.Transparency < 1 then self:Refresh() else
            for id in pairs(self.Records) do self:Remove(id) end
            self.Targets, self.Visible, self.Hidden = 0, 0, 0
        end
        self:Schedule()
    end
    function C:Destroy()
        if not self.Alive then return end
        self.Alive = false
        self:Schedule()
        for id in pairs(self.Records)do self:Remove(id)end
        Container:Destroy();SolidRoot:Destroy()
        if type(Provider.Destroy) == "function" then pcall(Provider.Destroy, Provider) end
        table.clear(self.Records)
    end
    local ok, err = pcall(function()
        if C.Settings.Enabled and C.Settings.Transparency < 1 then C:Refresh() end
        C:Schedule()
    end)
    if not ok then C:Destroy(); error(err) end
    return C
end
end)()
local function CreateChamsRenderer(provider, options)
    options = table.clone(options or {})
    options.Styles = ChamsStyles
    return RawChamsRenderer(provider, options)
end


    local esp = CreateRenderer(replicatedProvider(), {Parent = gui.Parent, RenderPriority = 1000005, Settings = {Enabled = false}})
    local chams = CreateChamsRenderer(replicatedProvider(), {Parent = gui, FlatOnly = true, Settings = {Enabled = false}})
    -- Native glow using the supplied MM2 Kill Chams approach:
    -- pooled Neon geometry, a PointLight, and an outline-free Highlight.
    -- No CPU image rasterization or editable-image updates.
    local glowRenderer = (function()
        local records = {}
        local folder
        local bloom
        local currentCamera
        local alive = true
        local status = "Native glow"
        local lastError

        local function ensureRoot(camera)
            if not folder or not folder.Parent then
                folder = Instance.new("Folder")
                folder.Name = "MomentumNativeGlow"
            end
            if folder.Parent ~= camera then folder.Parent = camera end
            if not bloom or not bloom.Parent then
                bloom = Instance.new("BloomEffect")
                bloom.Name = "MomentumChamsBloom"
                bloom.Threshold = 0.85
            end
            if bloom.Parent ~= camera then bloom.Parent = camera end
        end

        local function destroyRecord(id)
            local record = records[id]
            if not record then return end
            for _, connection in ipairs(record.Connections) do connection:Disconnect() end
            record.Model:Destroy()
            records[id] = nil
        end

        local function clear()
            for id in pairs(records) do destroyRecord(id) end
            if bloom then bloom:Destroy(); bloom = nil end
            if folder then folder:Destroy(); folder = nil end
            currentCamera = nil
        end

        local function createShape(source, block)
            local object
            if not block and source:IsA("MeshPart") then
                local ok, copy = pcall(Instance.fromExisting, source)
                if not ok or not copy then
                    local originalArchivable = source.Archivable
                    local cloned, result = pcall(function()
                        source.Archivable = true
                        return source:Clone()
                    end)
                    source.Archivable = originalArchivable
                    ok, copy = cloned, result
                end
                if ok and copy and copy:IsA("BasePart") then
                    object = copy
                    pcall(function() object.TextureID = "" end)
                    pcall(function() object.MaterialVariant = "" end)
                end
            end
            if not object then
                object = Instance.new("Part")
                if not block and source:IsA("Part") then object.Shape = source.Shape end
                if not block then
                    local originalMesh = source:FindFirstChildWhichIsA("SpecialMesh")
                    if originalMesh then
                        local mesh = originalMesh:Clone()
                        if mesh then mesh.TextureId = ""; mesh.Parent = object end
                    elseif source:IsA("MeshPart") and source.Name == "Head" then
                        local mesh = Instance.new("SpecialMesh")
                        mesh.MeshType = Enum.MeshType.Head
                        mesh.Parent = object
                    end
                end
            end
            -- Do not carry scripts, constraints, sounds, or gameplay components into the visual copy.
            for _, child in ipairs(object:GetChildren()) do
                if not child:IsA("DataModelMesh") then child:Destroy() end
            end
            object.Name = source.Name .. "_Glow"
            object.Anchored, object.Massless, object.CastShadow = true, true, false
            object.CanCollide, object.CanTouch, object.CanQuery = false, false, false
            object.Material = Enum.Material.Neon
            object.LocalTransparencyModifier = 0
            return object
        end

        local function createRecord(id, sourceModel)
            local model = Instance.new("Model")
            model.Name = "ChamsGlow"
            model.Parent = folder

            local anchor = Instance.new("Part")
            anchor.Name = "GlowLightAnchor"
            anchor.Size, anchor.Transparency = Vector3.new(0.1, 0.1, 0.1), 1
            anchor.Anchored, anchor.CastShadow = true, false
            anchor.CanCollide, anchor.CanTouch, anchor.CanQuery = false, false, false
            anchor.Parent = model

            local light = Instance.new("PointLight")
            light.Name = "ChamsGlowLight"
            light.Shadows = false
            light.Parent = anchor

            local highlight = Instance.new("Highlight")
            highlight.Name = "ChamsGlowFill"
            highlight.Adornee = model
            highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            highlight.OutlineTransparency = 1
            highlight.Parent = model

            local record = {
                Model = model, SourceModel = sourceModel, Anchor = anchor, Light = light,
                Highlight = highlight, Parts = {}, SourceParts = {},
                Dirty = true, LastScan = -math.huge, Connections = {},
            }
            local function changed()
                record.Dirty = true
            end
            record.Connections[1] = sourceModel.DescendantAdded:Connect(changed)
            record.Connections[2] = sourceModel.DescendantRemoving:Connect(changed)
            records[id] = record
            return record
        end

        -- The Kontra box renderer uses a simplified body rig and deliberately
        -- excludes gear. Glow instead follows the actual visible model surface.
        local excludedNames = {
            humanoidrootpart = true, hitbox = true, hitboxes = true, collider = true,
            collision = true, boundingbox = true, trigger = true,
        }

        local weaponContainers = {
            currentweapon = true, equippedweapon = true, weapon = true, weaponmodel = true,
            viewmodel = true, muzzle = true, silencermuzzle = true,
        }

        local function isHeldWeapon(part, model)
            local node = part
            while node and node ~= model do
                if node:IsA("Tool") then return true end
                local name = node.Name:lower()
                if weaponContainers[name] then return true end
                if name == "charactermodel" and (node:GetAttribute("WeaponName") ~= nil
                    or node:GetAttribute("ItemName") ~= nil or node:GetAttribute("WeaponId") ~= nil
                    or node:FindFirstChild("Muzzle", true) or node:FindFirstChild("SilencerMuzzle", true)) then
                    return true
                end
                node = node.Parent
            end
            return false
        end

        local function surfaceVisible(part, chamsRecord)
            if not part:IsA("BasePart") or not part.Parent
                or excludedNames[part.Name:lower()] or part.Transparency >= 0.99 then
                return false
            end
            local modifier = part.LocalTransparencyModifier
            if chamsRecord.Hidden and chamsRecord.Hidden[part] ~= nil then
                modifier = chamsRecord.Hidden[part]
            end
            return modifier < 0.99
        end

        local function visibleSurface(part, chamsRecord)
            return surfaceVisible(part, chamsRecord) and not isHeldWeapon(part, chamsRecord.Model)
        end

        local function sourceParts(record, chamsRecord)
            local now = os.clock()
            if record.Dirty or now - record.LastScan >= 0.35 then
                record.LastScan, record.Dirty = now, false
                table.clear(record.SourceParts)
                for _, node in ipairs(chamsRecord.Model:GetDescendants()) do
                    if visibleSurface(node, chamsRecord) then
                        table.insert(record.SourceParts, node)
                    end
                end
            end
            return record.SourceParts
        end

        local function recordVisible(chamsRecord)
            if chamsRecord.BoxesShown or chamsRecord.Active then return true end
            if chamsRecord.Mode == "Wireframe" then
                for _, entry in pairs(chamsRecord.Wires) do
                    if entry.Wire.Visible then return true end
                end
            end
            return false
        end

        local function actualGeometry(record, chamsRecord)
            local result = {}
            for _, source in ipairs(sourceParts(record, chamsRecord)) do
                if surfaceVisible(source, chamsRecord) then
                    result[source] = {CFrame = source.CFrame, Size = source.Size, Block = false}
                end
            end
            -- Preserve a usable halo if custom geometry is temporarily unavailable.
            if not next(result) and chamsRecord.BoxesShown then
                for part, box in pairs(chamsRecord.Boxes) do
                    if chamsRecord.BoxFlat and box.Visible and part.Parent then
                        result[part] = {CFrame = part.CFrame * box.CFrame, Size = box.Size, Block = true}
                    elseif not chamsRecord.BoxFlat and box.Parent then
                        result[part] = {CFrame = box.CFrame, Size = box.Size, Block = true}
                    end
                end
            end
            return result
        end
        local function updateRecord(id, chamsRecord, settings)
            if not chamsRecord.Model or not chamsRecord.Model.Parent or not recordVisible(chamsRecord) then
                destroyRecord(id)
                return false
            end
            local existing = records[id]
            if existing and existing.SourceModel ~= chamsRecord.Model then
                destroyRecord(id)
                existing = nil
            end
            local record = existing or createRecord(id, chamsRecord.Model)
            local geometry = actualGeometry(record, chamsRecord)
            if not next(geometry) then
                destroyRecord(id)
                return false
            end
            local strength = math.clamp(settings.GlowIntensity, 0, 1)
            local color = settings.GlowColor
            local radius = math.clamp(settings.GlowRadius, 1, 24)
            -- Absolute clearance prevents a glow shell from sitting inside thin
            -- clothing, accessory handles, and custom meshes.
            local clearance = 0.10 + radius * 0.018
            local padding = Vector3.new(clearance, clearance, clearance)
            local styleChanged = record.Color ~= color or record.Strength ~= strength or record.Radius ~= radius
            local center = Vector3.zero
            local count = 0
            local torsoPosition
            for source, geometryPart in pairs(geometry) do
                local entry = record.Parts[source]
                local newPart = not entry or entry.Block ~= geometryPart.Block
                if newPart then
                    if entry then entry.Object:Destroy() end
                    local object = createShape(source, geometryPart.Block)
                    object.Parent = record.Model
                    local mesh = object:FindFirstChildWhichIsA("SpecialMesh")
                    entry = {
                        Object = object, Block = geometryPart.Block, Mesh = mesh,
                        BaseMeshScale = mesh and mesh.Scale or nil,
                    }
                    record.Parts[source] = entry
                end
                local object = entry.Object
                local targetSize = geometryPart.Size * 1.035 + padding
                if object.Size ~= targetSize or entry.LastSourceSize ~= geometryPart.Size then
                    object.Size = targetSize
                    entry.LastSourceSize = geometryPart.Size
                    if entry.Mesh and entry.BaseMeshScale then
                        local base = geometryPart.Size
                        local ratio = Vector3.new(
                            targetSize.X / math.max(base.X, 0.01),
                            targetSize.Y / math.max(base.Y, 0.01),
                            targetSize.Z / math.max(base.Z, 0.01))
                        entry.Mesh.Scale = entry.BaseMeshScale * ratio
                    end
                end
                object.LocalTransparencyModifier = 0
                object.CFrame = geometryPart.CFrame
                if newPart or styleChanged then
                    object.Color = color
                    object.Transparency = 1 - 0.45 * strength
                    if entry.Mesh then entry.Mesh.VertexColor = Vector3.new(color.R, color.G, color.B) end
                end
                center = center + geometryPart.CFrame.Position
                count = count + 1
                if source.Name == "UpperTorso" or source.Name == "Torso" then
                    torsoPosition = geometryPart.CFrame.Position
                end
            end
            for source, entry in pairs(record.Parts) do
                if not geometry[source] then
                    entry.Object:Destroy()
                    record.Parts[source] = nil
                end
            end
            record.Anchor.CFrame = CFrame.new(torsoPosition or center / math.max(1, count))
            -- Same native illumination relationship used in the MM2 source.
            if styleChanged then
                record.Light.Color = color
                record.Light.Brightness = strength * 3
                record.Light.Range = math.clamp(radius * 1.25, 1, 30)
                record.Highlight.FillColor = color
                record.Highlight.FillTransparency = 1 - strength * 0.10
                record.Highlight.OutlineTransparency = 1
                record.Color, record.Strength, record.Radius = color, strength, radius
            end
            return true
        end

        local function draw()
            local settings = chams.Settings
            local camera = workspace.CurrentCamera
            local enabled = alive and settings.Enabled and settings.GlowEnabled
                and settings.GlowIntensity > 0 and settings.Transparency < 1 and camera ~= nil
            if not enabled then
                if folder then clear() end
                return
            end

            if currentCamera ~= camera then
                clear()
                currentCamera = camera
            end
            ensureRoot(camera)
            local seen, count = {}, 0
            for id, chamsRecord in pairs(chams.Records) do
                if updateRecord(id, chamsRecord, settings) then
                    seen[id], count = true, count + 1
                end
            end
            for id in pairs(records) do
                if not seen[id] then destroyRecord(id) end
            end

            -- Camera-local native bloom enhances emissive geometry without a CPU blur.
            bloom.Enabled = count > 0
            bloom.Intensity = settings.GlowIntensity * 0.65
            bloom.Size = math.clamp(settings.GlowRadius * 2, 2, 56)
            status = "Native glow | Actual model + accessories"
        end

        connect(RunService.RenderStepped, function()
            local ok, problem = pcall(draw)
            if not ok then
                lastError = tostring(problem)
                clear()
            else
                lastError = nil
            end
        end)

        return {
            Status = function() return lastError and ("Glow: " .. lastError) or status end,
            Destroy = function()
                alive = false
                clear()
            end,
        }
    end)()

    -- Clone Kontra's actual HUD reticle for unscoped sniper weapons.
    -- The clear-scope feature owns only existing native display properties.
    local crosshair = {Settings = {ScopeCustom = false, ScopeNoBlack = false}}
    local player = Players.LocalPlayer
    local nativeReticle, reticleCopy, cloneConnections
    local rebuildReticle = false
    local unscopedSniper = false
    local ownedProperties = {}
    local alive = true
    local lastScopeStatus = "Waiting for HUD"
    local lastSniperStatus = "Disabled"
    local black = Color3.new(0, 0, 0)

    local function releaseProperty(object, property)
        local properties = ownedProperties[object]
        local record = properties and properties[property]
        if not record then return end
        properties[property] = nil
        record.Connection:Disconnect()
        pcall(function()
            if object[property] == record.Value then object[property] = record.Original end
        end)
        if not next(properties) then ownedProperties[object] = nil end
    end

    local function ownProperty(object, property, value)
        local properties = ownedProperties[object]
        if properties and properties[property] then return end
        local ok, original = pcall(function() return object[property] end)
        if not ok then return end
        properties = properties or {}
        ownedProperties[object] = properties
        local record = {Original = original, Value = value, Updating = false}
        properties[property] = record
        record.Connection = object:GetPropertyChangedSignal(property):Connect(function()
            if record.Updating then return end
            local current = object[property]
            if current ~= record.Value then
                record.Original = current
                record.Updating = true
                pcall(function() object[property] = record.Value end)
                record.Updating = false
            end
        end)
        record.Updating = true
        pcall(function() object[property] = value end)
        record.Updating = false
    end

    local function reconcileOwned(desired)
        local releases = {}
        for object, properties in pairs(ownedProperties) do
            for property in pairs(properties) do
                if not desired[object] or desired[object][property] == nil then
                    table.insert(releases, {Object = object, Property = property})
                end
            end
        end
        for _, entry in ipairs(releases) do releaseProperty(entry.Object, entry.Property) end
        for object, properties in pairs(desired) do
            for property, value in pairs(properties) do ownProperty(object, property, value) end
        end
    end

    local function hudVisible(object, root)
        while object do
            if object:IsA("GuiObject") and not object.Visible then return false end
            if object:IsA("ScreenGui") and not object.Enabled then return false end
            if object == root then return true end
            object = object.Parent
        end
        return false
    end

    local sniperNames = {awp = true, ssg08 = true, g3sg1 = true, scar20 = true}
    local function isSniper(name)
        local clean = tostring(name or ""):gsub("<[^>]->", "")
        local normalized = clean:lower():gsub("[^%w]", "")
        if sniperNames[normalized] then return true end
        local base = clean:match("^(.-)%s*|") or clean:match("^(.-)%s+%(")
            or clean:match("^(.-)%s+%[") or clean:match("^(.-)%s+%-%s+")
        return base ~= nil and sniperNames[base:lower():gsub("[^%w]", "")] == true
    end
    local function equippedSniper(hud)
        local inventory = hud and hud:FindFirstChild("Inventory")
        local primary = inventory and inventory:FindFirstChild("Primary")
        local label = primary and primary:FindFirstChild("WeaponName", true)
        return primary and primary:IsA("GuiObject") and primary.Visible
            and label and (label:IsA("TextLabel") or label:IsA("TextButton")) and label.Visible
            and label.TextTransparency < 0.5 and isSniper(label.Text)
    end

    local presentationProperties = {
        Name = false,
        Size = true, Position = true, AnchorPoint = true, Rotation = true, Visible = true,
        BackgroundColor3 = true, BackgroundTransparency = true, BorderColor3 = true,
        BorderSizePixel = true, ZIndex = true, LayoutOrder = true, ClipsDescendants = true,
        GroupTransparency = true, GroupColor3 = true, Image = true, ImageContent = true,
        ImageColor3 = true, ImageTransparency = true, ImageRectOffset = true, ImageRectSize = true,
        ScaleType = true, SliceCenter = true, SliceScale = true, ResampleMode = true,
        Text = true, TextColor3 = true, TextTransparency = true, TextSize = true, Font = true,
        FontFace = true, TextStrokeColor3 = true, TextStrokeTransparency = true,
        TextScaled = true, TextWrapped = true, TextXAlignment = true, TextYAlignment = true,
        Color = true, Thickness = true, Transparency = true, Enabled = true,
        ApplyStrokeMode = true, LineJoinMode = true, CornerRadius = true, Scale = true,
        Offset = true, AspectRatio = true, AspectType = true, DominantAxis = true,
        Padding = true, PaddingTop = true, PaddingBottom = true, PaddingLeft = true,
        PaddingRight = true, FillDirection = true, HorizontalAlignment = true,
        VerticalAlignment = true, SortOrder = true,
    }

    local function clearClone()
        if cloneConnections then
            for _, connection in ipairs(cloneConnections) do connection:Disconnect() end
        end
        cloneConnections = {}
        if reticleCopy then reticleCopy:Destroy(); reticleCopy = nil end
    end

    local function nativeReticleShown()
        return nativeReticle and nativeReticle.Visible
            and (not nativeReticle:IsA("CanvasGroup") or nativeReticle.GroupTransparency < 0.999)
    end

    local function recreateClone()
        clearClone()
        if not nativeReticle or not nativeReticle.Parent then return end
        local oldArchivable = nativeReticle.Archivable
        local ok, clone = pcall(function()
            nativeReticle.Archivable = true
            return nativeReticle:Clone()
        end)
        nativeReticle.Archivable = oldArchivable
        if not ok or not clone then
            lastSniperStatus = "Native crosshair could not be cloned"
            return
        end
        reticleCopy = clone
        reticleCopy.Name = "MomentumSniperCrosshair"
        reticleCopy.Visible = false
        reticleCopy.Parent = nativeReticle.Parent

        local function pair(source, copy)
            if source:IsA("LuaSourceContainer") then
                copy:Destroy()
                return
            end
            if copy:IsA("GuiObject") then
                copy.Active = false
                pcall(function() copy.Interactable = false end)
            end
            table.insert(cloneConnections, source.Changed:Connect(function(property)
                if not presentationProperties[property] or not reticleCopy or not copy.Parent then return end
                -- Keep the last actual visible reticle geometry when the sniper
                -- HUD hides it. Root visibility is controlled only by this module.
                if source == nativeReticle and property == "Visible" then return end
                if unscopedSniper and not nativeReticleShown() then return end
                pcall(function() copy[property] = source[property] end)
            end))
            local originalChildren, clonedChildren = source:GetChildren(), copy:GetChildren()
            for index, child in ipairs(originalChildren) do
                local paired = clonedChildren[index]
                if paired and child.Name == paired.Name and child.ClassName == paired.ClassName then
                    pair(child, paired)
                end
            end
        end
        pair(nativeReticle, clone)
        table.insert(cloneConnections, nativeReticle.DescendantAdded:Connect(function() rebuildReticle = true end))
        table.insert(cloneConnections, nativeReticle.DescendantRemoving:Connect(function() rebuildReticle = true end))
        rebuildReticle = false
    end

    function crosshair:Set(key, value)
        if self.Settings[key] ~= nil then self.Settings[key] = value == true end
    end

    local elapsed = 0
    local function refresh()
        local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
        local root = playerGui and playerGui:FindFirstChild("GUI")
        local hud = root and root:FindFirstChild("HUD")
        local scope = hud and hud:FindFirstChild("Scope")
        if scope and not scope:IsA("GuiObject") then scope = nil end
        local scoped = supportedGame and scope ~= nil and hudVisible(scope, root)
        local desired = {}
        local function set(object, property, value)
            if not object then return end
            desired[object] = desired[object] or {}
            desired[object][property] = value
        end

        if supportedGame and scope and crosshair.Settings.ScopeNoBlack then
            local center = scope:FindFirstChild("Center")
            if center and (center:IsA("ImageLabel") or center:IsA("ImageButton")) then
                set(center, "ImageTransparency", 1)
                for _, object in ipairs(center:GetChildren()) do
                    if object:IsA("Frame") then set(object, "BackgroundTransparency", 1) end
                end
            end
            -- Preserve the native sharp/blurred scope lines, only tinting them black.
            for _, name in ipairs({"Line", "BlurLine"}) do
                local line = scope:FindFirstChild(name)
                if line then
                    local objects = {line}
                    for _, node in ipairs(line:GetDescendants()) do table.insert(objects, node) end
                    for _, node in ipairs(objects) do
                        if node:IsA("GuiObject") then set(node, "BackgroundColor3", black) end
                        if node:IsA("ImageLabel") or node:IsA("ImageButton") then set(node, "ImageColor3", black) end
                        if node:IsA("UIStroke") then set(node, "Color", black) end
                        if node:IsA("UIGradient") then
                            set(node, "Color", ColorSequence.new(black))
                        end
                    end
                end
            end
        end
        reconcileOwned(desired)

        local nextReticle = hud and hud:FindFirstChild("Crosshair")
        if nextReticle and not nextReticle:IsA("GuiObject") then nextReticle = nil end
        if nativeReticle ~= nextReticle then
            clearClone()
            nativeReticle = nextReticle
            rebuildReticle = nativeReticle ~= nil
        end
        unscopedSniper = supportedGame and hud ~= nil and hudVisible(hud, root)
            and equippedSniper(hud) and not scoped

        if not crosshair.Settings.ScopeCustom then
            if reticleCopy then reticleCopy.Visible = false end
            lastSniperStatus = "Disabled"
        elseif nativeReticle then
            if rebuildReticle or not reticleCopy then recreateClone() end
            if reticleCopy then
                reticleCopy.Visible = unscopedSniper == true and not launching and not unloading
                if reticleCopy:IsA("CanvasGroup") and reticleCopy.GroupTransparency >= 0.999 then
                    reticleCopy.GroupTransparency = 0
                end
            end
            lastSniperStatus = scoped and "Scoped | Original scope"
                or unscopedSniper and "Native crosshair overlay" or "Waiting for unscoped sniper"
        else
            lastSniperStatus = "Native crosshair unavailable"
        end
        lastScopeStatus = not crosshair.Settings.ScopeNoBlack and "Disabled"
            or not scope and "Scope HUD unavailable" or scoped and "Black scope lines | Mask hidden"
            or "Waiting for scope"
    end

    connect(RunService.Heartbeat, function(deltaTime)
        if not alive then return end
        elapsed = elapsed + deltaTime
        if elapsed < 0.05 then return end
        elapsed = 0
        local ok, problem = pcall(refresh)
        if not ok then lastScopeStatus = tostring(problem) end
    end)

    function crosshair:Destroy()
        alive = false
        reconcileOwned({})
        clearClone()
        nativeReticle = nil
    end
    function crosshair:Status() return lastScopeStatus end
    function crosshair:SniperStatus() return lastSniperStatus end
    local visuals = page("Visuals")

    local function visualCard(module, title, x, y, height)
        local result = card(visuals, title, nil, x, 306, y + 38, height, true)
        result:SetAttribute("Module", module)
        return result
    end

    local function hexColor(color)
        return string.format("#%02X%02X%02X", math.round(color.R * 255),
            math.round(color.G * 255), math.round(color.B * 255))
    end
    local function decodeColor(hex)
        return Color3.fromRGB(tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16),
            tonumber(hex:sub(6, 7), 16))
    end

    local function addColor(parent, id, y, default)
        local record = registerSetting(parent, id, hexColor(default))
        record.validate = function(value)
            return type(value) == "string" and value:match("^#%x%x%x%x%x%x$") ~= nil
        end
        local swatch = button(parent, 267, y + 5, 25, 14, default)
        stroke(swatch)
        record.refresh = function()
            swatch.BackgroundColor3 = decodeColor(state[id])
        end
        connect(swatch.Activated, function()
            if activeDropdown then
                local same = activeDropdown.Name == id
                activeDropdown:Destroy()
                activeDropdown = nil
                if same then return end
            end
            local point = swatch.AbsolutePosition - window.AbsolutePosition
            local popup = frame(window, math.clamp(point.X / scale.Scale - 166, 8, 632),
                math.clamp(point.Y / scale.Scale + 22, 65, 343), 196, 83, theme.surface, 6)
            popup.Name = id
            popup.ZIndex = 15
            stroke(popup)
            activeDropdown = popup
            local title = text(popup, "Hex color", 10, 4, 176, 21, 11, theme.text, true)
            title.ZIndex = 16
            local input = new("TextBox", popup, {
                Position = UDim2.fromOffset(10, 27), Size = UDim2.fromOffset(112, 28),
                BackgroundColor3 = theme.control, Text = state[id], TextColor3 = theme.text,
                ClearTextOnFocus = false, TextSize = 12, Font = Enum.Font.Code, ZIndex = 16,
            })
            corner(input, 4)
            local apply = button(popup, 130, 27, 56, 28, activeColor)
            apply.ZIndex = 16
            local applyText = text(apply, "Apply", 0, 0, 56, 28, 11, theme.text, true)
            applyText.TextXAlignment = Enum.TextXAlignment.Center
            applyText.ZIndex = 17
            local message = text(popup, "Example: #FFFFFF", 10, 57, 176, 20, 10, theme.muted)
            message.ZIndex = 16
            local function applyColor()
                if not popup.Parent then return end
                local value = input.Text:upper():gsub("%s", "")
                if not value:match("^#") then value = "#" .. value end
                if not record.validate(value) then message.Text = "Enter six hex digits"; return end
                state[id] = value
                record.refresh()
                if activeDropdown == popup then activeDropdown = nil end
                popup:Destroy()
            end
            connect(apply.Activated, applyColor)
            connect(input.FocusLost, function(enterPressed)
                if enterPressed then applyColor() end
            end)
        end)
        return record
    end

    local function bind(controller, key, id, transform)
        local record = settingsByKey[id]
        local refresh = record.refresh
        record.refresh = function()
            if refresh then refresh() end
            local value = state[id]
            controller:Set(key, transform and transform(value) or value)
        end
        record.refresh()
    end
    local function addToggle(controller, prefix, parent, key, name, y, colorKey)
        local id = prefix .. key
        toggle(parent, id, name, y, controller.Settings[key], true, colorKey and 242 or 280)
        bind(controller, key, id)
        if colorKey then
            local colorId = prefix .. colorKey
            addColor(parent, colorId, y, controller.Settings[colorKey])
            bind(controller, colorKey, colorId, decodeColor)
        end
    end
    local function addSlider(controller, prefix, parent, key, name, y, low, high, step, formatter, multiplier)
        local id = prefix .. key
        local default = controller.Settings[key] * (multiplier or 1)
        slider(parent, id, name, y, low, high, default, true, formatter, step)
        bind(controller, key, id, multiplier and function(value) return value / multiplier end or nil)
    end
    local function addDropdown(controller, prefix, parent, key, name, y, options)
        local id = prefix .. key
        dropdown(parent, id, name, y, options, controller.Settings[key], true)
        bind(controller, key, id)
    end
    local function percent(value) return tostring(value) .. "%" end
    local function distance(value) return tostring(value) .. " st" end
    local function pixels(value) return tostring(value) .. " px" end

    local elements = visualCard("ESP", "Elements", 0, 0, 235)
    addToggle(esp, "esp_", elements, "Enabled", "Enabled", 31)
    addToggle(esp, "esp_", elements, "TeamCheck", "Team check", 56)
    addToggle(esp, "esp_", elements, "Box", "Box", 81, "BoxColor")
    addToggle(esp, "esp_", elements, "Skeleton", "Skeleton", 106, "SkeletonColor")
    addToggle(esp, "esp_", elements, "FillBox", "Fill box", 131, "FillColor")
    addToggle(esp, "esp_", elements, "FillGradient", "Fill gradient", 156, "FillGradientColor")
    addToggle(esp, "esp_", elements, "Health", "Health bar", 181, "HealthColor")
    addToggle(esp, "esp_", elements, "HealthNumber", "Health number", 206)

    local labels = visualCard("ESP", "Labels", 316, 0, 190)
    addToggle(esp, "esp_", labels, "Name", "Name", 31, "NameColor")
    addToggle(esp, "esp_", labels, "Distance", "Distance", 56, "DistanceColor")
    addToggle(esp, "esp_", labels, "Item", "Held item", 81, "ItemColor")
    addToggle(esp, "esp_", labels, "ItemIcon", "Item icon", 106)
    addToggle(esp, "esp_", labels, "Speed", "Movement speed", 131, "SpeedColor")
    addSlider(esp, "esp_", labels, "MaxDistance", "Max distance", 157, 100, 5000, 50, distance)

    local style = visualCard("ESP", "Appearance", 0, 243, 176)
    addDropdown(esp, "esp_", style, "BoxType", "Box type", 31, {"Full", "Corner"})
    addDropdown(esp, "esp_", style, "HealthPosition", "Health bar position", 72, {"Left", "Right", "Up", "Down"})
    addSlider(esp, "esp_", style, "SkeletonThickness", "Skeleton thickness", 114, 1, 4, 0.5, pixels)
    addSlider(esp, "esp_", style, "FillTransparency", "Fill transparency", 143, 0, 100, 1, percent, 100)

    local soundEsp = (function()
        local soundPanel = visualCard("ESP", "Sound ESP", 316, 198, 120)
        toggle(soundPanel, "soundEspEnabled", "Enabled", 31, false, true)
        toggle(soundPanel, "soundEspTeamCheck", "Team check", 56, true, true)
        slider(soundPanel, "soundEspDistance", "Max distance", 83, 50, 1000, 350, true, distance, 10)

        local soundOverlay = new("ScreenGui", gui.Parent, {
            Name = "MomentumSoundRings",
            IgnoreGuiInset = true,
            ResetOnSpawn = false,
            DisplayOrder = 10,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        })
        local groundParams = RaycastParams.new()
        groundParams.FilterType = Enum.RaycastFilterType.Include
        groundParams.RespectCanCollide = false
        groundParams.IgnoreWater = true
        local soundRings = {}
        local soundFolder, soundAsset
        local folderConnections, players = {}, {}
        local assetRequested, assetFailed = false, false
        local soundRingUrl = "https://raw.githubusercontent.com/lowknexx/kontra/main/assets/sound-ring.png"
        local soundRingPath = "momentum_sound_ring.png"
        local soundAlive = true
        local playbackCount, filteredCount = 0, 0
        local previousTeamCheck = state.soundEspTeamCheck
        local ringLifetime = 0.8
        local startDiameter, endDiameter = 1.5, 9
        local maxRings = 32
        local sampleCount = 48
        local outlinePoints = {}
        -- The hosted 512px image has a ring centerline diameter of 380px.
        local imagePaddingScale = 512 / 380
        for index = 1, sampleCount do
            local angle = (index - 1) * 2 * math.pi / sampleCount
            outlinePoints[index] = Vector3.new(math.cos(angle), 0, math.sin(angle))
        end

        local function clearSoundRings()
            for _, ring in ipairs(soundRings) do ring.Gui:Destroy() end
            table.clear(soundRings)
        end

        local function untrackPlayer(player)
            local record = players[player]
            if not record then return end
            players[player] = nil
            for _, connection in ipairs(record.Connections) do connection:Disconnect() end
        end

        local function detachSoundFolder()
            for _, connection in ipairs(folderConnections) do connection:Disconnect() end
            table.clear(folderConnections)
            for player in pairs(players) do untrackPlayer(player) end
            soundFolder = nil
            clearSoundRings()
        end

        local function requestSoundRingAsset()
            if assetRequested then return end
            assetRequested = true
            task.spawn(function()
                local registerAsset = getcustomasset or getsynasset
                if type(registerAsset) ~= "function" then
                    assetFailed = true
                    return
                end
                local ok, value = pcall(function()
                    assert(type(writefile) == "function", "writefile unavailable")
                    local data = game:HttpGet(soundRingUrl)
                    assert(data:sub(1, 8) == string.char(137, 80, 78, 71, 13, 10, 26, 10), "Invalid PNG")
                    writefile(soundRingPath, data)
                    return registerAsset(soundRingPath)
                end)
                if soundAlive and (not ok or type(value) ~= "string" or value == "") then
                    ok, value = pcall(registerAsset, soundRingPath)
                end
                if not soundAlive then return end
                if ok and type(value) == "string" and value ~= "" then
                    soundAsset = value
                else
                    assetFailed = true
                end
            end)
        end

        local function matchFootstepOwner(position)
            local targets = scene:Scan()
            local localPlayer = Players.LocalPlayer
            if not localPlayer then return nil end
            local localModel = scene.LocalModel or localPlayer.Character
            local closest, secondDistance = nil, math.huge

            local function consider(model, root, team, isLocal)
                if not model or not root or not root:IsA("BasePart") or not root.Parent then return end
                local delta = root.Position - position
                local horizontal = Vector2.new(delta.X, delta.Z).Magnitude
                if horizontal > 4 or math.abs(delta.Y) > 6 then return end
                local score = delta.Magnitude
                if not closest or score < closest.Distance then
                    if closest then secondDistance = closest.Distance end
                    closest = {Distance = score, Team = team, IsLocal = isLocal}
                elseif score < secondDistance then
                    secondDistance = score
                end
            end

            if localModel then
                local localRoot = localModel:FindFirstChild("HumanoidRootPart")
                consider(localModel, localRoot, nil, true)
            end
            for _, target in pairs(targets) do
                if target.Model ~= localModel and target.UserId ~= localPlayer.UserId then
                    consider(target.Model, target.Root or target.Anchor, target.Team, false)
                end
            end
            if closest and secondDistance - closest.Distance >= 0.75 then return closest end
            return nil
        end

        local function shouldShowFootstep(position)
            local owner = matchFootstepOwner(position)
            if owner and owner.IsLocal then return false end
            if not state.soundEspTeamCheck then return true end

            local localPlayer = Players.LocalPlayer
            local localTeam = localPlayer and
                (localPlayer:GetAttribute("Team") or (localPlayer.Team and localPlayer.Team.Name))
            -- The survey contains source positions but no owner IDs. Require an unambiguous owner for team filtering.
            return owner ~= nil and owner.Team ~= nil and localTeam ~= nil and owner.Team ~= localTeam
        end

        local function findGround(position)
            local map = workspace:FindFirstChild("Map")
            local geometry = map and map:FindFirstChild("Geometry")
            if not geometry then return nil end
            groundParams.FilterDescendantsInstances = {geometry}
            local hit = workspace:Raycast(position + Vector3.new(0, 2, 0), Vector3.new(0, -16, 0), groundParams)
            if not hit or hit.Normal.Y < 0.35 then return nil end
            return hit
        end

        local function groundFrame(hit)
            local normal = hit.Normal
            local tangent = Vector3.new(1, 0, 0)
            tangent = tangent - normal * tangent:Dot(normal)
            if tangent.Magnitude < 0.01 then
                tangent = Vector3.new(0, 0, 1)
                tangent = tangent - normal * tangent:Dot(normal)
            end
            local right = tangent.Unit
            return CFrame.fromMatrix(hit.Position + normal * 0.035, right, normal, right:Cross(normal))
        end

        local function addSoundRing(source)
            if not soundAlive or not state.soundEspEnabled or not source:IsA("BasePart") then return end
            local camera = workspace.CurrentCamera
            if not camera then return end
            local position = source.Position
            local range = (position - camera.CFrame.Position).Magnitude
            if range ~= range or range > state.soundEspDistance then return end
            if not shouldShowFootstep(position) then
                filteredCount = filteredCount + 1
                return
            end
            local ground = findGround(position)
            if not ground then return end
            if #soundRings >= maxRings then
                table.remove(soundRings, 1).Gui:Destroy()
            end

            local image = new("ImageLabel", soundOverlay, {
                Name = "FootstepRing",
                AnchorPoint = Vector2.new(0.5, 0.5),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Image = soundAsset or "",
                ImageColor3 = Color3.new(1, 1, 1),
                ImageTransparency = 0.2,
                ScaleType = Enum.ScaleType.Stretch,
                Visible = false,
            })
            soundRings[#soundRings + 1] = {
                Gui = image,
                Ground = groundFrame(ground),
                Position = ground.Position,
                Created = os.clock(),
            }
        end

        local function renderFloorRing(ring, camera, progress)
            local image = ring.Gui
            local range = (ring.Position - camera.CFrame.Position).Magnitude
            if not soundAsset or range > state.soundEspDistance or range < 1 then
                image.Visible = false
                return
            end
            local viewport = camera.ViewportSize
            if viewport.X < 1 or viewport.Y < 1 then
                image.Visible = false
                return
            end

            local eased = 1 - (1 - progress) ^ 2
            local radius = (startDiameter + (endDiameter - startDiameter) * eased) * 0.5
            local minX, minY, minDiagonal = math.huge, math.huge, math.huge
            local maxX, maxY, maxDiagonal = -math.huge, -math.huge, -math.huge
            for _, direction in ipairs(outlinePoints) do
                local worldPoint = ring.Ground:PointToWorldSpace(direction * radius)
                local point = camera:WorldToViewportPoint(worldPoint)
                if point.Z <= 0.5 or point.X ~= point.X or point.Y ~= point.Y then
                    image.Visible = false
                    return
                end
                minX, maxX = math.min(minX, point.X), math.max(maxX, point.X)
                minY, maxY = math.min(minY, point.Y), math.max(maxY, point.Y)
                local diagonal = point.X + point.Y
                minDiagonal = math.min(minDiagonal, diagonal)
                maxDiagonal = math.max(maxDiagonal, diagonal)
            end

            -- A planar circle projects to an ellipse. Its extents along X, Y
            -- and the diagonal give the ellipse axes and orientation.
            local centerX, centerY = (minX + maxX) * 0.5, (minY + maxY) * 0.5
            local xx = ((maxX - minX) * 0.5) ^ 2
            local yy = ((maxY - minY) * 0.5) ^ 2
            local diagonalRadius = (maxDiagonal - minDiagonal) * 0.5
            local xy = (diagonalRadius ^ 2 - xx - yy) * 0.5
            local discriminant = math.sqrt((xx - yy) ^ 2 + 4 * xy ^ 2)
            local major = math.sqrt(math.max(0, (xx + yy + discriminant) * 0.5))
            local minor = math.sqrt(math.max(0, (xx + yy - discriminant) * 0.5))
            local width = 2 * major * imagePaddingScale
            local height = 2 * minor * imagePaddingScale
            local rotation = math.deg(0.5 * math.atan2(2 * xy, xx - yy))

            -- Reject near-plane and oversized projections before drawing.
            local limit = math.max(viewport.X, viewport.Y) * 0.9
            if width ~= width or height ~= height or width > limit or height > limit
                or width < 2 or height < 0.75
                or maxX < 0 or minX > viewport.X or maxY < 0 or minY > viewport.Y then
                image.Visible = false
                return
            end
            image.Image = soundAsset
            image.Position = UDim2.fromOffset(centerX, centerY)
            image.Size = UDim2.fromOffset(width, height)
            image.Rotation = rotation
            image.ImageTransparency = 0.2 + 0.8 * progress
            image.Visible = true
        end

        local function sourcePart(player)
            local object = player.Parent
            while object and object ~= soundFolder do
                if object.Parent == soundFolder and object:IsA("BasePart") then return object end
                object = object.Parent
            end
            return nil
        end

        local function isPlaying(player)
            if player:IsA("AudioPlayer") then return player.IsPlaying end
            return player.IsPlaying or player.Playing
        end

        local function onPlayback(player)
            local record = players[player]
            if not record or not soundAlive or not state.soundEspEnabled or not soundFolder then return end
            local source = sourcePart(player)
            if not source or not isPlaying(player) then return end

            -- The survey showed Footsteps.* playback under recycled source parts.
            local name = player.Name
            if name == "AudioPlayer" or name == "Sound" then name = source.Name end
            if name:sub(1, 10) ~= "Footsteps." then return end
            local now = os.clock()
            if now - record.LastPlayback < 0.025 then return end
            record.LastPlayback = now
            playbackCount = playbackCount + 1
            addSoundRing(source)
        end

        local function trackPlayer(player, newlyAdded)
            if players[player] or not (player:IsA("AudioPlayer") or player:IsA("Sound")) then return end
            local record = {Connections = {}, LastPlayback = -math.huge, LastPlaying = isPlaying(player)}
            players[player] = record
            local property = player:IsA("AudioPlayer") and "IsPlaying" or "Playing"
            record.Connections[#record.Connections + 1] = player:GetPropertyChangedSignal(property):Connect(function()
                local playing = isPlaying(player)
                record.LastPlaying = playing
                if playing then onPlayback(player) end
            end)
            if player:IsA("Sound") then
                record.Connections[#record.Connections + 1] = player.Played:Connect(function()
                    onPlayback(player)
                end)
            end
            if newlyAdded then
                task.defer(function()
                    if players[player] == record then onPlayback(player) end
                end)
            end
        end

        local function attachSoundFolder(folder)
            soundFolder = folder
            folderConnections[#folderConnections + 1] = folder.DescendantAdded:Connect(function(object)
                trackPlayer(object, true)
            end)
            folderConnections[#folderConnections + 1] = folder.DescendantRemoving:Connect(untrackPlayer)
            for _, object in ipairs(folder:GetDescendants()) do trackPlayer(object, false) end
        end

        local function stepSoundRings()
            if not soundAlive or not supportedGame or not state.soundEspEnabled then
                if soundFolder or #soundRings > 0 then detachSoundFolder() end
                return
            end


            requestSoundRingAsset()
            if previousTeamCheck ~= state.soundEspTeamCheck then
                clearSoundRings()
                previousTeamCheck = state.soundEspTeamCheck
            end
            local debris = workspace:FindFirstChild("Debris")
            local folder = debris and debris:FindFirstChild("SourceSounds")
            if folder ~= soundFolder then
                detachSoundFolder()
                if folder then attachSoundFolder(folder) end
            end
            if not folder then
                return
            end

            for player, record in pairs(players) do
                local playing = isPlaying(player)
                if playing and not record.LastPlaying then onPlayback(player) end
                record.LastPlaying = playing
            end

            local camera = workspace.CurrentCamera
            local now = os.clock()
            for index = #soundRings, 1, -1 do
                local ring = soundRings[index]
                local progress = (now - ring.Created) / ringLifetime
                if progress >= 1 then
                    ring.Gui:Destroy()
                    table.remove(soundRings, index)
                elseif camera then
                    renderFloorRing(ring, camera, progress)
                else
                    ring.Gui.Visible = false
                end
            end
        end

        connect(RunService.RenderStepped, stepSoundRings)

        return {Destroy = function()
            soundAlive = false
            detachSoundFolder()
            soundOverlay:Destroy()
        end}
    end)()

    local visualFeedback = (function()
        local tracerPanel = visualCard("Feedback", "Bullet tracers", 0, 0, 160)
        toggle(tracerPanel, "tracerEnabled", "Enabled", 31, false, true, 242)
        addColor(tracerPanel, "tracerColor", 31, Color3.fromRGB(105, 190, 255))
        dropdown(tracerPanel, "tracerStyle", "Style", 56, {"Straight", "Lightning"}, "Straight", true)
        slider(tracerPanel, "tracerDuration", "Duration", 98, 100, 3000, 800, true, milliseconds, 100)
        slider(tracerPanel, "tracerThickness", "Thickness", 127, 1, 8, 2, true, pixels, 1)

        local markerPanel = visualCard("Feedback", "Hitmarkers", 316, 0, 144)
        toggle(markerPanel, "hitmarkerEnabled", "Enabled", 31, false, true, 242)
        addColor(markerPanel, "hitmarkerColor", 31, Color3.new(1, 1, 1))
        slider(markerPanel, "hitmarkerDuration", "Duration", 57, 100, 3000, 650, true, milliseconds, 50)
        slider(markerPanel, "hitmarkerSize", "Size", 87, 12, 128, 48, true, pixels, 1)
        local markerPreview = button(markerPanel, 13, 116, 280, 22, theme.control)
        stroke(markerPreview)
        local markerPreviewText = text(markerPreview, "Preview", 0, 0, 280, 22, 10, theme.text)
        markerPreviewText.TextXAlignment = Enum.TextXAlignment.Center

        local audioPanel = visualCard("Feedback", "Hitsound", 0, 168, 113)
        toggle(audioPanel, "hitsoundEnabled", "Replace native hitsound", 31, false, true)
        slider(audioPanel, "hitsoundVolume", "Volume", 57, 0, 200, 100, true, percent, 5)
        local audioPreview = button(audioPanel, 13, 85, 280, 22, theme.control)
        stroke(audioPreview)
        local audioPreviewText = text(audioPreview, "Preview", 0, 0, 280, 22, 10, theme.text)
        audioPreviewText.TextXAlignment = Enum.TextXAlignment.Center

        local alive = true
        local markerRows, tracerRows = {}, {}
        local holder = new("ScreenGui", gui.Parent, {
            Name = "MomentumHitFeedback", IgnoreGuiInset = true, ResetOnSpawn = false,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 11,
        })
        local tracerHolder = new("Folder", holder, {Name = "BulletTracers"})
        local lightningOcclusion = RaycastParams.new()
        lightningOcclusion.FilterType = Enum.RaycastFilterType.Include
        lightningOcclusion.RespectCanCollide = false
        lightningOcclusion.IgnoreWater = true

        local customSound = new("Sound", game:GetService("SoundService"), {
            Name = "MomentumReplacementHitsound", Volume = 1,
        })
        local assetBase = "https://raw.githubusercontent.com/lowknexx/kontra/main/assets/"
        local assets, assetRequests, assetErrors = {}, {}, {}
        local function requestAsset(filename)
            if assets[filename] or assetRequests[filename] then return end
            assetRequests[filename] = true
            task.spawn(function()
                local register = getcustomasset or getsynasset
                local path = "momentum_" .. filename
                local ok, value = pcall(function()
                    assert(type(register) == "function" and type(writefile) == "function", "Local asset API unavailable")
                    local data = game:HttpGet(assetBase .. filename)
                    if filename:sub(-4) == ".png" then
                        assert(data:sub(1, 8) == string.char(137, 80, 78, 71, 13, 10, 26, 10), "Invalid PNG")
                    else
                        local a, b = data:byte(1, 2)
                        assert(#data > 100 and (data:sub(1, 3) == "ID3" or (a == 255 and b and b >= 224)), "Invalid MP3")
                    end
                    writefile(path, data)
                    return register(path)
                end)
                if not alive then return end
                if ok and type(value) == "string" and value ~= "" then
                    assets[filename] = value
                    if filename == "hitsound.mp3" then customSound.SoundId = value end
                else
                    assetErrors[filename] = tostring(value)
                end
            end)
        end

        local function finiteVector(value)
            return typeof(value) == "Vector3" and value.X == value.X and value.Y == value.Y and value.Z == value.Z
                and math.abs(value.X) < 1000000 and math.abs(value.Y) < 1000000 and math.abs(value.Z) < 1000000
        end
        local function clearRows(rows)
            for _, row in ipairs(rows) do row.Object:Destroy() end
            table.clear(rows)
        end
        local function removeRow(rows, index)
            table.remove(rows, index).Object:Destroy()
        end
        local function clipToViewport(a, b, viewport)
            local dx, dy = b.X - a.X, b.Y - a.Y
            local low, high = 0, 1
            local function edge(p, q)
                if math.abs(p) < 0.00001 then return q >= 0 end
                local ratio = q / p
                if p < 0 then low = math.max(low, ratio)
                else high = math.min(high, ratio) end
                return low <= high
            end
            if not edge(-dx, a.X) or not edge(dx, viewport.X - a.X)
                or not edge(-dy, a.Y) or not edge(dy, viewport.Y - a.Y) then return nil end
            return a + Vector2.new(dx, dy) * low, a + Vector2.new(dx, dy) * high
        end

        local function updateLightning(row, camera, now, transparency)
            local image = row.Object
            local texture = assets["lightning-tracer.png"]
            if not camera or not texture then
                image.Visible = false
                return
            end
            local age = math.max(0, now - row.Started)
            local head = math.clamp(age / row.TravelTime, 0, 1)
            local tail
            if age <= row.TravelTime then
                tail = math.max(0, head - 0.42)
            else
                local remaining = math.max(0.001, row.Duration - row.TravelTime)
                tail = 0.58 + 0.42 * math.clamp((age - row.TravelTime) / remaining, 0, 1)
            end
            if row.Length * (head - tail) < 0.025 then
                image.Visible = false
                return
            end

            local worldA = row.Origin + row.Direction * (row.Length * tail)
            local worldB = row.Origin + row.Direction * (row.Length * head)
            local a = camera:WorldToViewportPoint(worldA)
            local b = camera:WorldToViewportPoint(worldB)
            local near = 0.25
            if a.Z <= near and b.Z <= near then
                image.Visible = false
                return
            end
            if a.Z <= near then
                worldA = worldA:Lerp(worldB, math.clamp((near - a.Z) / (b.Z - a.Z), 0, 1))
                a = camera:WorldToViewportPoint(worldA)
            elseif b.Z <= near then
                worldB = worldB:Lerp(worldA, math.clamp((near - b.Z) / (a.Z - b.Z), 0, 1))
                b = camera:WorldToViewportPoint(worldB)
            end

            local map = workspace:FindFirstChild("Map")
            local geometry = map and map:FindFirstChild("Geometry")
            if geometry then
                lightningOcclusion.FilterDescendantsInstances = {geometry}
                local midpoint = (worldA + worldB) * 0.5
                local ray = midpoint - camera.CFrame.Position
                if ray.Magnitude > 0.08 and workspace:Raycast(camera.CFrame.Position,
                    ray.Unit * (ray.Magnitude - 0.05), lightningOcclusion) then
                    image.Visible = false
                    return
                end
            end

            local viewport = camera.ViewportSize
            local startPoint, endPoint = clipToViewport(Vector2.new(a.X, a.Y), Vector2.new(b.X, b.Y), viewport)
            if not startPoint or not endPoint then
                image.Visible = false
                return
            end
            local direction = endPoint - startPoint
            local length = direction.Magnitude
            if length ~= length or length < 1 then
                image.Visible = false
                return
            end
            local depth = math.max(near, (a.Z + b.Z) * 0.5)
            local focal = viewport.Y / (2 * math.tan(math.rad(camera.FieldOfView) * 0.5))
            local width = math.clamp(row.Width * focal / depth, 4, 42)
            local center = (startPoint + endPoint) * 0.5

            -- The PNG is horizontal, so explicitly rotate its X axis along the projected shot.
            image.Image = texture
            image.Position = UDim2.fromOffset(center.X, center.Y)
            image.Size = UDim2.fromOffset(length, width)
            image.Rotation = math.deg(math.atan2(direction.Y, direction.X))
            image.ImageTransparency = transparency
            image.Visible = true
        end

        local function showLightning(origin, finish, length)
            requestAsset("lightning-tracer.png")
            while #tracerRows >= 24 do removeRow(tracerRows, 1) end
            local texture = assets["lightning-tracer.png"]
            local object = new("ImageLabel", holder, {
                Name = "LightningTracer", AnchorPoint = Vector2.new(0.5, 0.5),
                BackgroundTransparency = 1, BorderSizePixel = 0,
                Image = texture or "", ImageColor3 = decodeColor(state.tracerColor),
                ImageTransparency = 0.02, ScaleType = Enum.ScaleType.Stretch,
                Visible = false, ZIndex = 12,
            })
            local now = os.clock()
            local duration = state.tracerDuration / 1000
            tracerRows[#tracerRows + 1] = {
                Object = object, Started = now, Duration = duration, LightningImage = true,
                Origin = origin, Direction = (finish - origin).Unit, Length = length,
                Width = state.tracerThickness * 0.35,
                TravelTime = math.min(duration * 0.65, math.clamp(length / 650, 0.07, 0.26)),
            }
        end

        local function showTracer(origin, finish)
            if not alive or not state.tracerEnabled or not finiteVector(origin) or not finiteVector(finish) then return end
            local length = (finish - origin).Magnitude
            if length < 0.01 or length > 100000 then return end
            if state.tracerStyle == "Lightning" then
                showLightning(origin, finish, length)
                return
            end
            if #tracerRows >= 80 then removeRow(tracerRows, 1) end
            local object = new("LineHandleAdornment", tracerHolder, {
                Name = "MomentumBulletTracer", Adornee = workspace.Terrain,
                CFrame = CFrame.lookAt(origin, finish), Length = length,
                Color3 = decodeColor(state.tracerColor), Thickness = state.tracerThickness,
                Transparency = 0, AlwaysOnTop = false,
            })
            tracerRows[#tracerRows + 1] = {
                Object = object, Started = os.clock(), Duration = state.tracerDuration / 1000,
            }
        end
        local function showMarker(position, preview)
            if not alive or (not state.hitmarkerEnabled and not preview) or not finiteVector(position) then return end
            local asset = assets["hitmarker.png"]
            if not asset then requestAsset("hitmarker.png"); return end
            if #markerRows >= 40 then removeRow(markerRows, 1) end
            local object = new("ImageLabel", holder, {
                Name = "Hitmarker", AnchorPoint = Vector2.new(0.5, 0.5),
                BackgroundTransparency = 1, Image = asset, ImageColor3 = decodeColor(state.hitmarkerColor),
                Size = UDim2.fromOffset(state.hitmarkerSize, state.hitmarkerSize),
                ScaleType = Enum.ScaleType.Fit, Visible = false, ZIndex = 24,
            })
            markerRows[#markerRows + 1] = {
                Object = object, Position = position, Started = os.clock(),
                Duration = state.hitmarkerDuration / 1000, Preview = preview == true,
            }
        end
        connect(markerPreview.Activated, function()
            local camera = workspace.CurrentCamera
            if camera then showMarker(camera.CFrame.Position + camera.CFrame.LookVector * 12, true) end
        end)
        connect(audioPreview.Activated, function()
            requestAsset("hitsound.mp3")
            if customSound.SoundId ~= "" then
                customSound:Stop()
                customSound.Volume = state.hitsoundVolume / 100
                customSound:Play()
            end
        end)

        -- These observers are the native cosmetic and local damage sources from the original module.
        local tracerBridge = [==[
local signal,token=...
local env=getgenv()
local D={Alive=true,Token=token,Hooks={}}
local existing=env.KontraShotDetectorBridge
if existing and existing.Alive then signal:Fire(token,"Status","Stop the shot detector before enabling tracers");return end
local legacy=env.MomentumBulletTracerBridge
if legacy and legacy.Alive then signal:Fire(token,"Status","Stop old tracer observer first");return end
local old=env.MomentumVisualTracerBridge
if old and old.Stop then old.Stop()end
local controller,shotCamera
local function currentWeapon()
    if not controller then return nil end
    local ok,weapon=pcall(controller.GetCurrentWeapon)
    return ok and weapon or nil
end
local function localMuzzle(part)
    if typeof(part)~="Instance"then return false end
    local weapon=currentWeapon()
    local model=weapon and weapon.Viewmodel
    if typeof(model)=="Instance"and part:IsDescendantOf(model)then return true end
    local camera=workspace.CurrentCamera
    if not camera then return false end
    local node=part
    while node and node.Parent~=camera do node=node.Parent end
    return node~=nil and node:IsA("Model")and node.Name=="Viewmodel"
        and (node:GetPivot().Position-camera.CFrame.Position).Magnitude<=10
end
local function position(part)
    if typeof(part)~="Instance"then return nil end
    if part:IsA("Attachment")then return part.WorldPosition end
    if part:IsA("BasePart")then return part.Position end
end
local function viewmodelOrigin()
    local weapon=currentWeapon()
    if not weapon then return nil end
    local data=weapon.Data
    local kind=type(data)=="table"and data.Type or nil
    if kind=="Melee"or kind=="Grenade"then return nil end
    local model=weapon.Viewmodel
    if typeof(model)~="Instance"then return nil end
    local muzzle=weapon.Silencer and model:FindFirstChild("SilencerMuzzle",true)or nil
    return position(muzzle or model:FindFirstChild("Muzzle",true))
end
local pending
local function send(origin,finish)
    if D.Alive and typeof(origin)=="Vector3"and typeof(finish)=="Vector3"then
        pcall(signal.Fire,signal,token,"Tracer",origin,finish)
    end
end
local function group()
    local now=os.clock()
    if pending and now-pending.At<=.025 then return pending end
    local shot={At=now,Origin=viewmodelOrigin(),Impacts={},Native=false}
    pending=shot
    task.delay(.045,function()
        if pending==shot then pending=nil end
        if not D.Alive or shot.Native or not shot.Origin or #shot.Impacts==0 then return end
        -- Penetration produces entry and exit holes within one shot. Use the farthest observed impact.
        local finish,distance
        for _,point in ipairs(shot.Impacts)do
            local length=(point-shot.Origin).Magnitude
            if not distance or length>distance then finish,distance=point,length end
        end
        if finish then send(shot.Origin,finish)end
    end)
    return shot
end
local function onImpact(data)
    if type(data)~="table"or data.Knife==true or typeof(data.Position)~="Vector3"then return end
    local shot=group()
    if #shot.Impacts<32 then shot.Impacts[#shot.Impacts+1]=data.Position end
end
local function onMuzzle(part)
    if not localMuzzle(part)then return end
    local origin=position(part)
    if origin then
        local shot=group()
        shot.Origin=origin
        if not shot.Fired then
            shot.Fired=true
            local pose
            if shotCamera then
                local ok,native=pcall(shotCamera.GetRigidCFrame)
                if ok and typeof(native)=="CFrame"then pose=native end
            end
            if not pose and workspace.CurrentCamera then pose=workspace.CurrentCamera.CFrame end
            if pose then pcall(signal.Fire,signal,token,"Shot",pose)end
        end
    end
end
local function onTracer(data)
    if type(data)~="table"or not localMuzzle(data.MuzzlePart)then return end
    if typeof(data.StartPosition)~="Vector3"or typeof(data.EndPosition)~="Vector3"then return end
    local shot=group()
    shot.Native=true
    send(data.StartPosition,data.EndPosition)
end
function D.Stop()
    if not D.Alive then return end
    D.Alive=false;pending=nil
    for i=#D.Hooks,1,-1 do pcall(restorefunction,D.Hooks[i])end
    table.clear(D.Hooks)
    if env.MomentumVisualTracerBridge==D then env.MomentumVisualTracerBridge=nil end
end
local ok,err=pcall(function()
    assert(type(getgc)=="function"and type(hookfunction)=="function"and type(restorefunction)=="function","Reversible cosmetic observer unavailable")
    local objects=getgc(true)
    local callbacks={CreateTracer=onTracer,CreateOwnBulletHole=onImpact,CreateMuzzleFlash=onMuzzle}
    local targets={}
    for _,object in ipairs(objects)do
        if type(object)=="table"and type(rawget(object,"GetCurrentWeapon"))=="function"then
            local found,source=pcall(debug.info,object.GetCurrentWeapon,"s")
            if found and type(source)=="string"and source:find("GameClient.WeaponController",1,true)then controller=object end
        elseif type(object)=="table"and type(rawget(object,"GetRigidCFrame"))=="function"and type(rawget(object,"GetAngles"))=="function"then
            local found,source=pcall(debug.info,object.GetRigidCFrame,"s")
            if found and type(source)=="string"and source:find("GameClient.CameraController",1,true)then shotCamera=object end
        elseif type(object)=="function"then
            local found,source,name=pcall(debug.info,object,"sn")
            if found and callbacks[name]and type(source)=="string"and source:find("GameClient.ParticleHandler",1,true)then targets[name]=object end
        end
    end
    assert(targets.CreateTracer,"Native CreateTracer unavailable")
    assert(targets.CreateOwnBulletHole and targets.CreateMuzzleFlash,"Local bullet impact or muzzle event unavailable")
    for name,target in pairs(targets)do
        local callback=callbacks[name]
        local original
        original=hookfunction(target,function(...)
            if not D.Alive then return original(...)end
            local result=table.pack(original(...))
            if D.Alive then pcall(callback,...)end
            return table.unpack(result,1,result.n)
        end)
        D.Hooks[#D.Hooks+1]=target
    end
    env.MomentumVisualTracerBridge=D
end)
if not ok then D.Stop()end
signal:Fire(token,"Status",ok and "Native tracer observer attached" or tostring(err))
]==]
        local markerBridge = [==[
local signal,token=...
local env=getgenv()
local players=game:GetService("Players")
local function findPredictHit()
    for _,object in ipairs(getgc(true))do
        if type(object)=="function"then
            local ok,source,name,argc=pcall(debug.info,object,"sna")
            if ok and name=="PredictHit" and argc==6 and type(source)=="string" and source:find("GameClient.DamagePrediction",1,true)then return object end
        end
    end
end
local function actorName(value)
    if typeof(value)=="Instance"then
        if value:IsA("Player")then return value.Name end
        local model=value:IsA("Model")and value or value:FindFirstAncestorOfClass("Model")
        local p=model and players:GetPlayerFromCharacter(model)
        return p and p.Name or nil
    elseif type(value)=="number"then
        local p=players:GetPlayerByUserId(value)
        return p and p.Name or nil
    elseif type(value)=="string"and #value>0 and #value<=64 then return value end
end
local function partName(value)
    if typeof(value)=="Instance"then value=value.Name end
    if type(value)~="string"then return nil end
    local name=value:lower():gsub("[^%a]","")
    if name:find("head",1,true)then return "head"end
    if name:find("left",1,true)and(name:find("arm",1,true)or name:find("hand",1,true))then return "left arm"end
    if name:find("right",1,true)and(name:find("arm",1,true)or name:find("hand",1,true))then return "right arm"end
    if name:find("left",1,true)and(name:find("leg",1,true)or name:find("foot",1,true))then return "left leg"end
    if name:find("right",1,true)and(name:find("leg",1,true)or name:find("foot",1,true))then return "right leg"end
    if name:find("torso",1,true)or name=="body"or name=="chest"or name=="stomach"then return "body"end
    return value
end
local function localWeapon(weapon)
    if type(weapon)~="table"then return false end
    local camera=workspace.CurrentCamera
    if not camera then return false end
    local source=weapon.ScopeDotSource
    local part=weapon.PrimaryPart
    return (typeof(source)=="Instance"and source:IsDescendantOf(camera))
        or (typeof(part)=="Instance"and part:IsDescendantOf(camera))
end
local function extract(victimId,victim,hit,weapon)
    if type(victim)~="table"or type(hit)~="table"or not localWeapon(weapon)then return end
    local damage=hit.Damage
    if type(damage)~="number"or damage~=damage or damage<=0 or damage>=100000 then return end
    local part=hit.Object
    if typeof(part)~="Instance"or not part:IsA("BasePart")then return end
    local animation= victim.AnimationWeapon
    local name=type(animation)=="table"and actorName(animation.OwnerName)or nil
    name=name or actorName(victim.Player)or actorName(victim.UserId)or actorName(part)
    local player=players.LocalPlayer
    if not player or name==player.Name or name==player.DisplayName then return end
    if player.Character and part:IsDescendantOf(player.Character)then return end
    return {Name=name,Damage=damage,Part=partName(part),Predicted=true,
        Position=typeof(hit.Position)=="Vector3"and hit.Position or nil,DamageType=hit.DamageType}
end
local ok,err=pcall(function()
    assert(type(hookfunction)=="function"and type(restorefunction)=="function"and type(getgc)=="function","Reversible hit observer unavailable")
    local probe=env.KontraHitProbeBridge
    assert(not probe or not probe.Alive,"Stop the hit detector before enabling notifications")
    assert(not env.MomentumHitNotificationBridge or not env.MomentumHitNotificationBridge.Alive,"Stop the old hit observer first")
    local previous=env.MomentumVisualHitBridge
    if previous then previous.Stop()end
    local target=assert(findPredictHit(),"DamagePrediction.PredictHit unavailable")
    local record={Token=token,Alive=true}
    local seenHits=setmetatable({},{__mode="k"})
    local original
    original=hookfunction(target,function(...)
        if not record.Alive then return original(...)end
        local success,hit=pcall(extract,...)
        local hitData=select(3,...)
        local results=table.pack(original(...))
        if record.Alive and success and hit and not seenHits[hitData]then
            seenHits[hitData]=true
            pcall(signal.Fire,signal,token,"Hit",hit)
        end
        return table.unpack(results,1,results.n)
    end)
    function record.Stop()
        if not record.Alive then return end
        record.Alive=false
        pcall(restorefunction,target)
        if env.MomentumVisualHitBridge==record then env.MomentumVisualHitBridge=nil end
    end
    env.MomentumVisualHitBridge=record
end)
signal:Fire(token,"Status",ok and "PredictHit observer attached"or tostring(err))
]==]

        local function observer(bridge, globalName, receive)
            local signal = Instance.new("BindableEvent")
            local token = Http:GenerateGUID(false)
            local actorState, attempted
            local status = "Disabled"
            local connection = signal.Event:Connect(function(id, kind, a, b)
                if not alive or id ~= token then return end
                if kind == "Status" then status = tostring(a)
                else receive(kind, a, b) end
            end)
            local function stop()
                if actorState then
                    local source = string.format("local b=getgenv()[%q] if b and b.Token==%q then b.Stop() end", globalName, token)
                    pcall(actorState.Execute, actorState, source)
                end
                actorState, attempted = nil, false
                status = "Disabled"
            end
            local function sync(enabled)
                if not enabled then
                    if attempted then stop() end
                    return
                end
                if not attempted then
                    attempted = true
                    status = "Connecting..."
                    local ok, err = pcall(function()
                        local handler = assert(game:GetService("ReplicatedStorage"):FindFirstChild("Handler"), "Handler unavailable")
                        assert(type(getluastate) == "function", "Actor state unavailable")
                        actorState = assert(getluastate(handler), "Actor state unavailable")
                        actorState:Execute(bridge, signal, token)
                    end)
                    if not ok then status = tostring(err) end
                end
            end
            return {Sync = sync, Status = function() return status end, Destroy = function()
                stop()
                connection:Disconnect()
                signal:Destroy()
            end}
        end
        local shotListener
        local tracers = observer(tracerBridge, "MomentumVisualTracerBridge", function(kind, origin, finish)
            if kind == "Tracer" then showTracer(origin, finish)
            elseif kind == "Shot" and shotListener then shotListener(origin) end
        end)
        local markers = observer(markerBridge, "MomentumVisualHitBridge", function(kind, data)
            if kind == "Hit" and type(data) == "table" and data.DamageType == "Bullet" then
                showMarker(data.Position, false)
            end
        end)

        -- Replace attacker-only feedback assets at their original playback source.
        local nativeTracks, nativeConnections = {}, {}
        local replacementCount, totalReplacements = 0, 0
        local nativeActive = false
        local function readProperty(node, property)
            local ok, value = pcall(function() return node[property] end)
            if ok then return value end
        end
        local function setProperty(node, property, value)
            return pcall(function() node[property] = value end)
        end
        local function nativeCue(node)
            if not node.Parent or node == customSound then return false end
            local name = node.Name:lower()
            local parent = node.Parent.Name:lower()
            local fullName = name .. "." .. parent
            local attacker = name:match("attackerfeedback$") or name:match("attackerfeedbackflesh$")
            local damage = fullName:find("damage", 1, true) or fullName:find("death", 1, true)
            if not attacker or not damage then return false end
            local camera = workspace.CurrentCamera
            local debris = workspace:FindFirstChild("Debris")
            local spatialFolder = debris and debris:FindFirstChild("SourceSounds")
            if spatialFolder and node:IsDescendantOf(spatialFolder) then return false end
            return camera and node:IsDescendantOf(camera)
                or name:match("^sfx%.player%.damage") ~= nil
                or name:match("^sfx%.player%.death") ~= nil
        end
        local function restoreNative(node, record)
            record.Updating = true
            if record.AssignedAsset ~= nil and readProperty(node, record.AssetProperty) == record.AssignedAsset then
                setProperty(node, record.AssetProperty, record.OriginalAsset)
            end
            if record.AssignedVolume ~= nil and readProperty(node, "Volume") == record.AssignedVolume then
                setProperty(node, "Volume", record.OriginalVolume)
            end
            if record.AssignedAsset ~= nil then replacementCount = math.max(0, replacementCount - 1) end
            record.AssignedAsset, record.AssignedVolume = nil, nil
            record.OriginalAsset, record.OriginalVolume = nil, nil
            record.Updating = false
        end
        local function updateNative(node, record)
            if record.Updating then return end
            local asset = assets["hitsound.mp3"]
            if not alive or not state.hitsoundEnabled or not asset or not nativeCue(node) then
                restoreNative(node, record)
                return
            end
            record.Updating = true
            local currentAsset = readProperty(node, record.AssetProperty)
            if currentAsset ~= nil and currentAsset ~= record.AssignedAsset then
                local prior = currentAsset
                local ok = setProperty(node, record.AssetProperty, asset)
                local assigned = readProperty(node, record.AssetProperty)
                if ok and assigned ~= nil and tostring(assigned) == asset then
                    if record.AssignedAsset == nil then replacementCount = replacementCount + 1 end
                    totalReplacements = totalReplacements + 1
                    record.OriginalAsset, record.AssignedAsset = prior, assigned
                elseif record.AssignedAsset ~= nil then
                    restoreNative(node, record)
                    return
                end
            end
            if record.AssignedAsset ~= nil then
                local volume = readProperty(node, "Volume")
                local desired = state.hitsoundVolume / 100
                if volume ~= nil and volume ~= record.AssignedVolume then record.OriginalVolume = volume end
                if volume ~= desired and setProperty(node, "Volume", desired) then
                    record.AssignedVolume = readProperty(node, "Volume")
                end
            end
            record.Updating = false
        end
        local function untrackNative(node)
            local record = nativeTracks[node]
            if not record then return end
            nativeTracks[node] = nil
            for _, connection in ipairs(record.Connections) do connection:Disconnect() end
            restoreNative(node, record)
        end
        local function trackNative(node)
            if nativeTracks[node] or node == customSound then return end
            local property = node:IsA("Sound") and "SoundId" or node:IsA("AudioPlayer") and "Asset"
            if not property then return end
            local record = {Connections = {}, AssetProperty = property, Updating = false}
            nativeTracks[node] = record
            for _, key in ipairs({property, "Name", "Parent", "Volume"}) do
                local ok, connection = pcall(function()
                    return node:GetPropertyChangedSignal(key):Connect(function() updateNative(node, record) end)
                end)
                if ok then record.Connections[#record.Connections + 1] = connection end
            end
            updateNative(node, record)
        end
        local function stopNative()
            for _, connection in ipairs(nativeConnections) do connection:Disconnect() end
            table.clear(nativeConnections)
            for node in pairs(nativeTracks) do untrackNative(node) end
            nativeActive = false
        end
        local function syncNative()
            if not state.hitsoundEnabled or not supportedGame then
                if nativeActive then stopNative() end
                return
            end
            requestAsset("hitsound.mp3")
            if not assets["hitsound.mp3"] then
                return
            end
            if not nativeActive then
                nativeActive = true
                nativeConnections[#nativeConnections + 1] = game.DescendantAdded:Connect(trackNative)
                nativeConnections[#nativeConnections + 1] = game.DescendantRemoving:Connect(untrackNative)
                for _, node in ipairs(game:GetDescendants()) do trackNative(node) end
            end
            for node, record in pairs(nativeTracks) do
                if record.AssignedAsset ~= nil then updateNative(node, record) end
            end
        end

        local syncElapsed = 0
        connect(RunService.Heartbeat, function(delta)
            if not alive then return end
            syncElapsed = syncElapsed + delta
            if syncElapsed >= 0.2 then
                syncElapsed = 0
                tracers.Sync(supportedGame and (state.tracerEnabled or (shotListener ~= nil and state.legitEnable)))
                if state.tracerStyle == "Lightning" then
                    requestAsset("lightning-tracer.png")
                end
                if state.hitmarkerEnabled then requestAsset("hitmarker.png") end
                markers.Sync(supportedGame and state.hitmarkerEnabled)
                syncNative()
            end
            local now = os.clock()
            for index = #tracerRows, 1, -1 do
                local row = tracerRows[index]
                local progress = (now - row.Started) / row.Duration
                if progress >= 1 or not state.tracerEnabled then
                    removeRow(tracerRows, index)
                else
                    local fade = math.clamp((progress - 0.45) / 0.55, 0, 1)
                    if not row.LightningImage then row.Object.Transparency = fade end
                end
            end
        end)
        connect(RunService.RenderStepped, function()
            local camera = workspace.CurrentCamera
            local now = os.clock()
            for _, row in ipairs(tracerRows) do
                if row.LightningImage then
                    local progress = (now - row.Started) / row.Duration
                    local fade = math.clamp((progress - 0.45) / 0.55, 0, 1)
                    updateLightning(row, camera, now, 0.02 + 0.98 * fade)
                end
            end
            for index = #markerRows, 1, -1 do
                local row = markerRows[index]
                local progress = (now - row.Started) / row.Duration
                if progress >= 1 or (not state.hitmarkerEnabled and not row.Preview) then
                    removeRow(markerRows, index)
                elseif camera then
                    local point, visible = camera:WorldToViewportPoint(row.Position)
                    row.Object.Visible = visible and point.Z > 0
                    row.Object.Position = UDim2.fromOffset(point.X, point.Y)
                    row.Object.Size = UDim2.fromOffset(state.hitmarkerSize, state.hitmarkerSize)
                    row.Object.ImageColor3 = decodeColor(state.hitmarkerColor)
                    row.Object.ImageTransparency = math.clamp((progress - 0.65) / 0.35, 0, 1)
                else
                    row.Object.Visible = false
                end
            end
        end)
        requestAsset("hitmarker.png")
        requestAsset("hitsound.mp3")

        return {
            SetShotListener = function(listener)
                shotListener = listener
            end,
            ShotSourceReady = function() return alive and tracers.Status() == "Native tracer observer attached" end,
            Destroy = function()
            alive = false
            shotListener = nil
            tracers.Destroy()
            markers.Destroy()
            stopNative()
            clearRows(tracerRows)
            clearRows(markerRows)
            customSound:Destroy()

            holder:Destroy()
        end}
    end)()

    local viewmodelVisuals, grenadeVisuals = (function()
    -- Viewmodel and grenade renderers ported from the supplied Kontra source.
    local NewViewmodelRenderer = (function()
-- Native pose remains untouched. Only active cosmetic groups own properties.
return function(D,NewOverrides)
    local blue=Color3.fromRGB(90,175,255)
    local V={Alive=true,ThirdHidden=false,ThirdOffset=nil,ActiveMask=0,StyleRevision=0,StylePasses=0,Tracked=0,Settings={
        PositionEnabled=false,OffsetX=0,OffsetY=0,OffsetZ=0,OffsetPitch=0,OffsetYaw=0,OffsetRoll=0,
        Chams=false,Color=blue,Material="SmoothPlastic",Transparency=0,
        ArmsEnabled=false,ArmsColor=blue,ArmsMaterial="SmoothPlastic",ArmsTransparency=0,ArmsOverride=false,
        GlovesEnabled=false,GlovesColor=blue,GlovesMaterial="SmoothPlastic",GlovesTransparency=0,GlovesOverride=false,
        ClothingEnabled=false,ClothingColor=blue,ClothingMaterial="SmoothPlastic",ClothingTransparency=0,ClothingOverride=false,
        WeaponEnabled=false,WeaponColor=blue,WeaponMaterial="SmoothPlastic",WeaponTransparency=0,WeaponReflectance=0,
        WeaponTexture="",WeaponTextureSpeed=.7,WeaponTextureScale=1,GlovesTexture="",GlovesTextureScale=1,
        KnifeEnabled=false,KnifeColor=blue,KnifeMaterial="SmoothPlastic",KnifeTransparency=0,KnifeReflectance=0,
        KnifeTexture="",KnifeTextureSpeed=.7,KnifeTextureScale=1,KnifeVariant="",KnifeOutlineWidth=.006,
        ArmsVariant="",GlovesVariant="",ClothingVariant="",WeaponVariant="",
        ArmsOutlineWidth=.006,GlovesOutlineWidth=.006,ClothingOutlineWidth=.006,WeaponOutlineWidth=.006,
        Hidden=false,NoSleeves=false,NoGloves=false}}
    local groups={"Arms","Gloves","Clothing","Weapon","Knife","Other"}
    local bits={Arms=1,Gloves=2,Clothing=4,Weapon=8,Knife=16,Other=32}
    local materials={Plastic=true,SmoothPlastic=true,Neon=true,ForceField=true,Glass=true,Metal=true,Highlight=true,Hitboxsonaiser=true}
    local limbNames={["Left Arm"]=true,["Right Arm"]=true,LeftUpperArm=true,LeftLowerArm=true,LeftHand=true,
        RightUpperArm=true,RightLowerArm=true,RightHand=true}
    local styles,nodes={},{}
    local owned=NewOverrides()
    local outlines=D.Outlines
    local hiddenSequence=NumberSequence.new(1)
    local model,weapon,added,lastMotor,lastOutput,lastNative
    local heldGroup="Other"
    local function heldWeaponGroup(current)
        if not current then return "Other"end
        local data=current.Data
        local kind=type(data)=="table"and data.Type or nil
        if kind=="Melee"then return "Knife"end
        if kind=="Grenade"then return "Other"end
        if kind=="Rifle"or kind=="Pistol"then return "Weapon"end
        local shared=game:GetService("ReplicatedStorage"):FindFirstChild("Shared")
        local managers=shared and shared:FindFirstChild("Managers")
        local catalog=managers and managers:FindFirstChild("WeaponManager")
        if catalog and type(current.Name)=="string"then
            for _,name in ipairs({"Knives","Rifles","Pistols","Heavy","SMG","Grenades","Misc"})do
                local folder=catalog:FindFirstChild(name)
                if folder and folder:FindFirstChild(current.Name)then
                    if name=="Knives"then return "Knife"end
                    if name=="Grenades"or name=="Misc"then return "Other"end
                    return "Weapon"
                end
            end
        end
        if type(data)=="table"and(data.Slot==1 or data.Slot==2)then return "Weapon"end
        return current.CameraFallback and "Weapon" or "Other"
    end
    local function isHeldGroup(group)return group=="Weapon"or group=="Knife"or group=="Other"end
    local trackedMask,lastPaintRevision=0,-1
    local highlights={}
    local viewmodelTextures={}
    local movingTextures={}
    local textureConnection
    local textureElapsed=0
    local function scheduleTextureAnimation()
        if next(movingTextures) and not textureConnection then
            textureElapsed=0
            textureConnection=game:GetService("RunService").Heartbeat:Connect(function(dt)
                textureElapsed+=dt
                if textureElapsed<1/30 then return end
                local delta=math.min(textureElapsed,.1)
                textureElapsed=0

                for _,row in pairs(movingTextures) do
                    local scale,speed=row.Scale,row.Speed
                    row.OffsetU=(row.OffsetU+delta*speed)%scale
                    row.OffsetV=(row.OffsetV+delta*speed*.37)%scale
                    for _,texture in ipairs(row.Textures) do
                        texture.OffsetStudsU=row.OffsetU
                        texture.OffsetStudsV=row.OffsetV
                    end
                end
            end)
        elseif not next(movingTextures) and textureConnection then
            textureConnection:Disconnect()
            textureConnection=nil
            textureElapsed=0
        end
    end
    local function updateMoving(part,row)
        if row.Animated and row.Alpha<1 and #row.Textures>0 and row.Speed>0 then
            movingTextures[part]=row
        else
            movingTextures[part]=nil
        end
        scheduleTextureAnimation()
    end
    local function removeTextures(part)
        local row=viewmodelTextures[part]
        if not row then return end
        viewmodelTextures[part]=nil
        movingTextures[part]=nil
        for _,connection in ipairs(row.Connections) do connection:Disconnect() end
        for _,texture in ipairs(row.Textures) do texture:Destroy() end
        scheduleTextureAnimation()
    end
    -- Follow original part visibility without allocating texture instances for
    -- hidden helpers or polling stationary materials every render frame.
    local function textureTransparency(part)
        if not part.Parent or not model or not part:IsDescendantOf(model) then return 1 end
        local transparency=math.clamp(part.Transparency,0,1)
        local localTransparency=math.clamp(part.LocalTransparencyModifier,0,1)
        if transparency>=.999 or localTransparency>=.999 then return 1 end
        return 1-(1-transparency)*(1-localTransparency)
    end
    local function ensureTextures(part,row)
        if #row.Textures>0 or row.Alpha>=1 then return end
        for _,face in ipairs(Enum.NormalId:GetEnumItems()) do
            local texture=Instance.new("Texture")
            texture.Name="MomentumWeaponTexture"
            texture:SetAttribute("SharkHookWeaponStyle",true)
            texture.Face=face
            texture.Texture=row.Asset
            texture.Color3=row.Color
            texture.Transparency=row.Alpha
            texture.StudsPerTileU=row.Scale
            texture.StudsPerTileV=row.Scale
            texture.OffsetStudsU=row.OffsetU
            texture.OffsetStudsV=row.OffsetV
            texture.Parent=part
            table.insert(row.Textures,texture)
        end
    end
    local function refreshTextureVisibility(part,row)
        if viewmodelTextures[part]~=row then return end
        local alpha=textureTransparency(part)
        if alpha~=row.Alpha then
            row.Alpha=alpha
            ensureTextures(part,row)
            for _,texture in ipairs(row.Textures) do
                if math.abs(texture.Transparency-alpha)>.001 then texture.Transparency=alpha end
            end
        end
        updateMoving(part,row)
    end
    local function paintTextures(part,style,hidden)
        if not style.Enabled or not style.Texture or style.Texture=="" or hidden then
            removeTextures(part)
            return
        end
        local row=viewmodelTextures[part]
        if not row then
            row={Textures={},Connections={},OffsetU=0,OffsetV=0,Alpha=1}
            viewmodelTextures[part]=row
            local function changed()refreshTextureVisibility(part,row)end
            row.Connections={
                part:GetPropertyChangedSignal("Transparency"):Connect(changed),
                part:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(changed),
                part.AncestryChanged:Connect(changed),
            }
        end
        row.Asset=style.Texture
        row.Color=style.TextureTint or style.Color
        row.Animated=style.TextureAnimated==true
        row.Scale=style.TextureScale;row.Speed=style.TextureSpeed or 0
        row.Alpha=textureTransparency(part)
        if not row.Animated then row.OffsetU,row.OffsetV=0,0 end
        ensureTextures(part,row)
        for _,texture in ipairs(row.Textures) do
            if texture.Texture~=row.Asset then texture.Texture=row.Asset end
            if texture.Color3~=row.Color then texture.Color3=row.Color end
            if math.abs(texture.Transparency-row.Alpha)>.001 then texture.Transparency=row.Alpha end
            if texture.StudsPerTileU~=row.Scale then texture.StudsPerTileU=row.Scale end
            if texture.StudsPerTileV~=row.Scale then texture.StudsPerTileV=row.Scale end
            if not row.Animated then
                if texture.OffsetStudsU~=0 then texture.OffsetStudsU=0 end
                if texture.OffsetStudsV~=0 then texture.OffsetStudsV=0 end
            end
        end
        updateMoving(part,row)
    end
    local function removeHighlight(part)
        local h=highlights[part]
        if h then
            if D.HighlightSink then D.HighlightSink(part,nil,true);highlights[part]=nil;return end
            if D.Elevate then D.Elevate()end
            h:Destroy();highlights[part]=nil
        end
    end
    local function paintHighlight(part,style,hidden)
        if not style.Enabled or not style.Highlight then removeHighlight(part);return end
        if D.HighlightSink then
            highlights[part]=true;D.HighlightSink(part,style,hidden or part.Transparency>=1);return
        end
        if D.Elevate then D.Elevate()end
        local h=highlights[part]
        if not h then
            h=Instance.new("Highlight");h.Name="MomentumViewmodelHighlight"
            h:SetAttribute("SharkHookWeaponStyle",true)
            h.Adornee=part;h.OutlineTransparency=1;h.DepthMode=Enum.HighlightDepthMode.AlwaysOnTop
            h.Parent=D.HighlightParent or model;highlights[part]=h
        end
        h.FillColor,h.FillTransparency,h.Enabled=style.Color,style.Alpha,not hidden and part.Transparency<1
    end
    local function restoreOffset()
        if lastMotor and lastMotor.Parent and lastMotor.C0==lastOutput then lastMotor.C0=lastNative end
        lastMotor,lastOutput,lastNative=nil,nil,nil
    end
    local function resolve()
        local s=V.Settings
        local mask=0
        for _,group in ipairs(groups)do
            local own=s[group.."Enabled"]
            local held=isHeldGroup(group);local legacy=s.Chams and not held
            local override=own or s[group.."Override"]
            local color=override and s[group.."Color"]or s.Color
            local material=override and s[group.."Material"]or s.Material
            if held and material=="Glow" then material="Highlight" end
            local alpha=own and s[group.."Transparency"]or s.Transparency
            local animated=held and (material=="Plasma" or material=="Arc Veins" or material=="Liquid Chrome")
            local static=held and (material=="Momentum Xmas" or material=="Frostbite" or material=="Carbon Fiber" or material=="Candy Cane" or material=="Momentum" or material=="Studs")
            local gloveTexture=group=="Gloves" and (material=="Azure" or material=="Crimson" or material=="Midas")
            local knifeMidas=group=="Knife"and material=="Midas"
            static=static or gloveTexture or knifeMidas
            local textured=animated or static
            styles[group]={Enabled=own or legacy,Color=(material=="Candy Cane" or material=="Momentum" or gloveTexture or knifeMidas) and Color3.new(1,1,1) or color,Material=animated and Enum.Material.Neon or static and Enum.Material.SmoothPlastic or (material=="Hitboxsonaiser"or material=="Highlight")and Enum.Material.SmoothPlastic or Enum.Material[material],Variant=s[group.."Variant"],Alpha=alpha,
                Texture=gloveTexture and s.GlovesTexture or (textured and s[group.."Texture"]or nil),
                TextureScale=gloveTexture and s.GlovesTextureScale or s[group.."TextureScale"]or 1,TextureSpeed=s[group.."TextureSpeed"]or 0,
                TextureAnimated=animated,TextureTint=(material=="Momentum Xmas" or material=="Candy Cane" or material=="Momentum" or gloveTexture or knifeMidas) and Color3.new(1,1,1) or color,
                Highlight=material=="Highlight",Reflectance=held and material=="Metal"and s[group.."Reflectance"]or nil,
                Wireframe=material=="Hitboxsonaiser",Width=s[group.."OutlineWidth"],
                AlphaTarget=function(original)return original+(1-original)*alpha end}
            if V.ThirdHidden or own or legacy or s.Hidden and not held
                or s.NoSleeves and group=="Clothing"or s.NoGloves and group=="Gloves"then mask+=bits[group]end
        end
        V.ActiveMask=mask
    end
    local function category(part)
        local node,arms,gloves,clothing=part,false,false,false
        while node and node~=model do
            if node.Parent==model and(node.Name=="Weapon"or node.Name=="CurrentWeapon")then return heldGroup end
            local name=node.Name:lower()
            if node.Name=="Arms"or limbNames[node.Name]then arms=true end
            if name:find("glove",1,true)then gloves=true end
            if name:find("sleeve",1,true)or name=="clothing"or name=="shirt"then clothing=true end
            node=node.Parent
        end
        return gloves and "Gloves"or clothing and "Clothing"or arms and "Arms"or heldGroup
    end
    local function needed(group)return bit32.band(V.ActiveMask,bits[group])~=0 end
    local function untrack(part)
        local record=nodes[part]
        if not record then return end
        nodes[part]=nil;V.Tracked-=1;record.Connection:Disconnect()
        removeHighlight(part)
        removeTextures(part)
        if outlines then outlines:Remove(part)end
        owned:ReleaseObject(part)
    end
    local function update(part,record)
        record.Revision=V.StyleRevision
        local group,s=record.Category,V.Settings
        local style=styles[group]
        local wire=style.Enabled and style.Wireframe
        local hide=V.ThirdHidden or s.Hidden and not isHeldGroup(group)
            or s.NoSleeves and group=="Clothing"or s.NoGloves and group=="Gloves"
        if part:IsA("BasePart")then
            paintHighlight(part,style,hide)
            -- Never pollute the game's Transparency snapshot on weapon switches.
            if hide or wire then owned:Set(part,"LocalTransparencyModifier",1)
            elseif style.Enabled and style.Alpha>0 then owned:Set(part,"LocalTransparencyModifier",style.AlphaTarget)
            else owned:Release(part,"LocalTransparencyModifier")end
            paintTextures(part,style,hide)
            if wire then
                owned:ReleaseMaterial(part)
                for _,key in ipairs({"Color","TextureID"})do owned:Release(part,key)end
                assert(outlines,"Part outline module unavailable"):Set(part,group,style.Color,style.Width,not hide)
            elseif style.Enabled and not style.Highlight then
                if outlines then outlines:Remove(part)end
                owned:Set(part,"Color",style.Color);owned:SetMaterial(part,style.Material,style.Variant)
                if part:IsA("MeshPart")then owned:Set(part,"TextureID","")end
            else
                if outlines then outlines:Remove(part)end
                owned:ReleaseMaterial(part)
                for _,key in ipairs({"Color","TextureID"})do owned:Release(part,key)end
            end
            if style.Enabled and style.Reflectance~=nil then owned:Set(part,"Reflectance",style.Reflectance)else owned:Release(part,"Reflectance")end
        elseif part:IsA("SpecialMesh")then
            if style.Enabled and not wire and not style.Highlight then owned:Set(part,"TextureId","")else owned:Release(part,"TextureId")end
        elseif part:IsA("Decal")or part:IsA("Texture")then
            if hide or style.Enabled and not style.Highlight then owned:Set(part,"Transparency",1)else owned:Release(part,"Transparency")end
        elseif part:IsA("SurfaceAppearance")then
            if style.Enabled and not wire and not style.Highlight then owned:Set(part,"Parent",nil)else owned:Release(part,"Parent")end
        elseif part:IsA("SurfaceGui")or part:IsA("BillboardGui")or part:IsA("Light")or part:IsA("Highlight")then
            if hide or wire then owned:Set(part,"Enabled",false)else owned:Release(part,"Enabled")end
        elseif part:IsA("ParticleEmitter")or part:IsA("Beam")or part:IsA("Trail")then
            if hide then owned:Set(part,"Transparency",hiddenSequence)else owned:Release(part,"Transparency")end
        end
    end
    local function track(node)
        if node:GetAttribute("SharkHookWeaponStyle")==true then return end
        local group=category(node)
        if not needed(group)then return end
        local record=nodes[node]
        if record then
            if record.Category~=group then record.Category=group;update(node,record)end
            return
        end
        if not(node:IsA("BasePart")or node:IsA("Decal")or node:IsA("Texture")or node:IsA("SurfaceAppearance")
            or node:IsA("SpecialMesh")or node:IsA("SurfaceGui")or node:IsA("BillboardGui")or node:IsA("Light")
            or node:IsA("Highlight")or node:IsA("ParticleEmitter")or node:IsA("Beam")or node:IsA("Trail"))then return end
        record={Category=group};nodes[node]=record;V.Tracked+=1
        record.Connection=node.Destroying:Connect(function()
            removeHighlight(node)
            removeTextures(node)
            if nodes[node]then nodes[node]=nil;V.Tracked-=1;record.Connection:Disconnect()end
        end)
        update(node,record)
    end
    local function clearStyle()
        for part in pairs(highlights)do removeHighlight(part)end
        for part in pairs(viewmodelTextures)do removeTextures(part)end
        if added then added:Disconnect();added=nil end
        for _,record in pairs(nodes)do record.Connection:Disconnect()end
        table.clear(nodes);V.Tracked=0;trackedMask=0;lastPaintRevision=-1
        if outlines then outlines:Clear()end
        owned:ReleaseAll()
    end
    local function clear()
        clearStyle();restoreOffset();model,weapon=nil,nil
    end
    local function sameWeaponGroup(a,b)
        if a==b then return true end
        if not a or not b then return false end
        local aData,bData=a.Data or {},b.Data or {}
        return a.Name==b.Name and aData.Type==bData.Type and aData.Slot==bData.Slot
            and a.CameraFallback==b.CameraFallback
    end
    function V:Refresh()
        if not self.Alive then return end
        local current=D.Weapons and D.Weapons.GetCurrentWeapon()
        local nextModel=current and current.Viewmodel
        if nextModel and not nextModel.Parent then nextModel=nil end
        local nextGroup=model==nextModel and sameWeaponGroup(weapon,current) and heldGroup or heldWeaponGroup(current)
        if model~=nextModel then clear();model=nextModel
        elseif heldGroup~=nextGroup then clearStyle()end
        heldGroup,weapon=nextGroup,current
        if not model or self.ActiveMask==0 then if added then clearStyle()end;return end
        local gained=bit32.band(self.ActiveMask,bit32.bnot(trackedMask))~=0
        if not added then added=model.DescendantAdded:Connect(track);gained=true end
        trackedMask=self.ActiveMask
        if gained then for _,node in ipairs(model:GetDescendants())do track(node)end end
        if lastPaintRevision~=self.StyleRevision then
            self.StylePasses+=1
            local list={};for node in pairs(nodes)do list[#list+1]=node end
            for _,node in ipairs(list)do local record=nodes[node]
                if record then
                    if not needed(record.Category)then untrack(node)
                    elseif record.Revision~=self.StyleRevision then update(node,record)end
                end
            end
            lastPaintRevision=self.StyleRevision
        end
    end
    function V:Configure(settings)
        local styleChanged=false
        for key,current in pairs(self.Settings)do
            local value=settings[key]
            if value~=nil then
                if key=="Material"or key:sub(-8)=="Material"then
                    if (value=="Grid"or value=="Wireframe")then value="Hitboxsonaiser"end
                    local custom=(key=="WeaponMaterial"or key=="KnifeMaterial")and (value=="Plasma" or value=="Arc Veins" or value=="Momentum Xmas" or value=="Liquid Chrome" or value=="Frostbite" or value=="Carbon Fiber" or value=="Candy Cane" or value=="Momentum" or value=="Studs" or value=="Glow") or key=="KnifeMaterial"and value=="Midas" or key=="GlovesMaterial" and (value=="Azure" or value=="Crimson" or value=="Midas")
                    if not materials[value] and not custom then value="SmoothPlastic"end
                end
                if key:sub(-12)=="OutlineWidth"then value=type(value)=="number"and value==value and math.clamp(value,.002,.06)or current end
                if current~=value then
                    self.Settings[key]=value
                    if key~="PositionEnabled"and key:sub(1,6)~="Offset"then styleChanged=true end
                end
            end
        end
        if styleChanged then self.StyleRevision+=1;resolve()end
        self:Refresh()
        if not self:NeedsFrame()then restoreOffset()end
    end
    function V:SetThirdHidden(value)
        if self.ThirdHidden==value then return end
        self.ThirdHidden=value;self.StyleRevision+=1;resolve();self:Refresh()
    end
    function V:SetThirdOffset(value)
        self.ThirdOffset=value
        if not self:NeedsFrame()then restoreOffset()end
    end
    function V:NeedsFrame()
        local s=self.Settings
        return self.ThirdOffset~=nil or s.PositionEnabled and(s.OffsetX~=0 or s.OffsetY~=0 or s.OffsetZ~=0
            or s.OffsetPitch~=0 or s.OffsetYaw~=0 or s.OffsetRoll~=0)
    end
    function V:Step(allowed,playing)
        if not allowed or not playing or not self:NeedsFrame()then restoreOffset();return end
        self:Refresh()
        local motor=weapon and weapon.RootMotor
        if not motor or not motor.Parent then restoreOffset();return end
        local native=motor.C0
        if motor==lastMotor and native==lastOutput then native=lastNative end
        local blend=1-math.clamp(weapon.IronSightAmount or weapon.IronSightAlpha or 0,0,1)
        if type(weapon.ZoomLevel)=="number"and weapon.ZoomLevel>0 then blend=0 end
        local s=self.Settings
        local rigid=D.Camera.GetRigidCFrame()
        local offset=s.PositionEnabled and Vector3.new(s.OffsetX,s.OffsetY,-s.OffsetZ)*blend or Vector3.zero
        local output=native+rigid:VectorToWorldSpace(offset)+(self.ThirdOffset or Vector3.zero)
        if s.PositionEnabled and(s.OffsetPitch~=0 or s.OffsetYaw~=0 or s.OffsetRoll~=0)then
            -- Rotation in the camera's axes around the model's own position (pitch up, yaw left, roll
            -- counter-clockwise), faded out while aiming like the offset.
            local turn=CFrame.fromEulerAnglesYXZ(math.rad(s.OffsetPitch*blend),math.rad(s.OffsetYaw*blend),math.rad(s.OffsetRoll*blend))
            local around=rigid.Rotation*turn*rigid.Rotation:Inverse()
            output=CFrame.new(output.Position)*around*output.Rotation
        end
        if motor.C0~=output then motor.C0=output end
        lastMotor,lastOutput,lastNative=motor,output,native
    end
    local function refreshSafely()
        local ok, err = pcall(V.Refresh, V)
        if not ok then V.LastError = tostring(err) end
    end
    local changed=D.Weapons and D.Weapons.OnWeaponChanged and D.Weapons.OnWeaponChanged:Connect(function()task.defer(refreshSafely)end)
    local cameraAdded
    local function watchCamera()
        if cameraAdded then cameraAdded:Disconnect();cameraAdded=nil end
        local current=workspace.CurrentCamera
        if current then cameraAdded=current.ChildAdded:Connect(function(node)
            if node:IsA("Model")and node.Name=="Viewmodel"then task.defer(refreshSafely)end
        end)end
        task.defer(refreshSafely)
    end
    local cameraChanged=workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
    resolve();watchCamera()
    function V:Destroy()
        if not self.Alive then return end
        self.Alive=false
        if changed then changed:Disconnect()end
        cameraChanged:Disconnect();if cameraAdded then cameraAdded:Disconnect()end;clear();owned:Destroy()
        if outlines then outlines:Destroy()end
    end
    function V:Stats()
        local count=0;for _ in pairs(highlights)do count+=1 end
        return{properties=owned.Count,model=model~=nil,tracked=self.Tracked,stylePasses=self.StylePasses,highlights=count}
    end
    return V
end
    end)()
    local NewViewmodelOverrides = (function()
-- Own only cosmetic properties, remember game updates, restore on release.
return function()
    local O={Alive=true,Objects={},Count=0}
    local function write(object,key,record)
        local value=record.Target
        if type(value)=="function"then value=value(record.Original)end
        if object[key]==record.Value and value==record.Computed then return end
        record.Computed=value
        record.Value=value
        if object[key]~=value then
            record.Busy=true
            local ok,err=pcall(function()object[key]=value end)
            record.Busy=false
            if not ok then error(err)end
        end
        -- Roblox stores several numeric properties as floats. Compare later
        -- notifications with the stored result, not an unrounded Lua number.
        record.Value=object[key]
    end
    local function track(self,object,key,target)
        local entry=self.Objects[object]
        if not entry then
            entry={Properties={}}
            self.Objects[object]=entry
            entry.Destroying=object.Destroying:Connect(function()self:Forget(object)end)
        end
        local record=entry.Properties[key]
        if not record then
            record={Original=object[key],Target=target}
            entry.Properties[key]=record;self.Count+=1
            record.Connection=object:GetPropertyChangedSignal(key):Connect(function()
                if record.Busy or record.Released or entry.Busy then return end
                local current=object[key]
                if current==record.Value then return end
                record.Original=current
                write(object,key,record)
            end)
        else record.Target=target end
        return record,entry
    end
    function O:Set(object,key,target)
        local record=track(self,object,key,target)
        write(object,key,record)
    end
    function O:GetOriginal(object,key)
        local entry=self.Objects[object]
        local record=entry and entry.Properties[key]
        if record then return record.Original end
        return object[key]
    end
    -- MaterialVariant can change Material automatically. Capture both before any
    -- write and suppress cross-property callbacks until the pair is consistent.
    function O:SetMaterial(object,material,variant)
        local base,entry=track(self,object,"Material",material)
        local custom=track(self,object,"MaterialVariant",variant or"")
        entry.Busy=true
        local ok,err=pcall(function()
            write(object,"Material",base)
            write(object,"MaterialVariant",custom)
            base.Value,custom.Value=object.Material,object.MaterialVariant
        end)
        entry.Busy=false
        if not ok then error(err)end
    end
    function O:Release(object,key)
        local entry=self.Objects[object]
        local record=entry and entry.Properties[key]
        if not record then return end
        entry.Properties[key]=nil;record.Released=true;record.Connection:Disconnect();self.Count-=1
        if object[key]==record.Value then pcall(function()object[key]=record.Original end)end
        if next(entry.Properties)==nil then entry.Destroying:Disconnect();self.Objects[object]=nil end
    end
    function O:ReleaseMaterial(object)
        local entry=self.Objects[object]
        if not entry then return end
        local restore={}
        for _,key in ipairs({"Material","MaterialVariant"})do
            local record=entry.Properties[key]
            if record then
                restore[#restore+1]={Key=key,Record=record,Owned=object[key]==record.Value}
                entry.Properties[key]=nil;record.Released=true;record.Connection:Disconnect();self.Count-=1
            end
        end
        entry.Busy=true
        for _,value in ipairs(restore)do
            if value.Owned then pcall(function()object[value.Key]=value.Record.Original end)end
        end
        entry.Busy=false
        if next(entry.Properties)==nil then entry.Destroying:Disconnect();self.Objects[object]=nil end
    end
    function O:Forget(object)
        local entry=self.Objects[object]
        if not entry then return end
        self.Objects[object]=nil;entry.Destroying:Disconnect()
        for _,record in pairs(entry.Properties)do record.Released=true;record.Connection:Disconnect();self.Count-=1 end
    end
    function O:ReleaseObject(object)
        local entry=self.Objects[object]
        if not entry then return end
        local restore={}
        for key,record in pairs(entry.Properties)do
            restore[#restore+1]={Key=key,Record=record,Owned=object[key]==record.Value}
            record.Released=true;record.Connection:Disconnect();self.Count-=1
        end
        self.Objects[object]=nil;entry.Destroying:Disconnect()
        -- Restore the base before its variant; all observers are already detached.
        table.sort(restore,function(a,b)
            if a.Key=="MaterialVariant"then return false end
            if b.Key=="MaterialVariant"then return true end
            return a.Key<b.Key
        end)
        for _,value in ipairs(restore)do
            if value.Owned then pcall(function()object[value.Key]=value.Record.Original end)end
        end
    end
    function O:ReleaseAll()
        local objects={}
        for object in pairs(self.Objects)do objects[#objects+1]=object end
        for _,object in ipairs(objects)do
            self:ReleaseObject(object)
        end
    end
    function O:Destroy()self:ReleaseAll();self.Alive=false end
    return O
end
    end)()
    local NewViewmodelOutlines = (function()
-- Native edges of each part's bounds, independent of the part's visibility.
-- Adornee follows movement and resizing; no cloned parts or frame callbacks.
return function(D)
    D=D or{}
    local R={Alive=true,Records={},Groups={},Count=0}
    local function refresh(record)
        if D.Elevate then D.Elevate()end -- callers in a game actor need a raised identity to touch D.Parent
        local part=record.Part
        local visible=record.Enabled and R.Groups[record.Group]~=false and part.Parent~=nil
            and part.Transparency<.999 and part.Name~="HumanoidRootPart"
        if visible and not record.Box then
            local box=Instance.new("SelectionBox");box.Name="MomentumViewmodelOutline"
            box:SetAttribute("SharkHookCosmetic",true)
            box.Adornee=part;box.SurfaceTransparency=1;box.Transparency=0
            box.Parent=D.Parent or part;record.Box=box;R.Count+=1
        end
        local box=record.Box
        if box then
            if box.Color3~=record.Color then box.Color3=record.Color end
            if box.LineThickness~=record.Width then box.LineThickness=record.Width end
            if box.Visible~=visible then box.Visible=visible end
        end
    end
    function R:Set(part,group,color,width,enabled)
        local record=self.Records[part]
        if not record then
            record={Part=part};self.Records[part]=record
            record.Destroying=part.Destroying:Connect(function()self:Remove(part)end)
            record.Transparency=part:GetPropertyChangedSignal("Transparency"):Connect(function()refresh(record)end)
        end
        record.Group,record.Color,record.Width,record.Enabled=group,color,width,enabled==true
        refresh(record)
    end
    function R:Remove(part)
        local record=self.Records[part]
        if not record then return end
        if D.Elevate then D.Elevate()end
        self.Records[part]=nil;record.Destroying:Disconnect();record.Transparency:Disconnect()
        if record.Box then record.Box:Destroy();self.Count-=1 end
    end
    function R:Clear(group)
        local list={}
        for part,record in pairs(self.Records)do if not group or record.Group==group then list[#list+1]=part end end
        for _,part in ipairs(list)do self:Remove(part)end
    end
    function R:SetVisible(group,value)
        if self.Groups[group]==value then return end
        self.Groups[group]=value
        for _,record in pairs(self.Records)do if record.Group==group then refresh(record)end end
    end
    function R:SetColor(group,color)
        for _,record in pairs(self.Records)do if record.Group==group then
            record.Color=color;if record.Box and record.Box.Color3~=color then record.Box.Color3=color end
        end end
    end
    function R:Stats()return{boxes=self.Count}end
    function R:Destroy()if not self.Alive then return end;self.Alive=false;self:Clear()end
    return R
end
    end)()
local ViewmodelTextureFiles={
    Momentum="momentum.png",
    Studs="stud.png",
    Azure="azure.png",
    Crimson="crimson.png",
    Midas="midas.png",
    Plasma="noise-perlin.png",
    ["Arc Veins"]="noise-ridged.png",
    ["Momentum Xmas"]="momentum-xmas-sprite.png",
    ["Liquid Chrome"]="liquid-chrome.png",
    Frostbite="frostbite.png",
    ["Carbon Fiber"]="carbonfiber.png",
    ["Candy Cane"]="candy-cane.png",
}
    local viewmodelVisuals = (function()
        -- Live Kontra client: equipped models have pivots within 0.1 st of the camera;
        -- other identically named Viewmodels are parked 34+ st away. Allow room for animation.
        local maxViewmodelDistance = 10
        local function modelDistance(model, camera)
            if not model or not camera or not model:IsA("Model") or model.Parent ~= camera then return nil end
            local distance = (model:GetPivot().Position - camera.CFrame.Position).Magnitude
            if distance ~= distance or distance > maxViewmodelDistance then return nil end
            return distance
        end
        local function cameraModel(camera)
            if not camera then return nil end
            local nearest, nearestDistance
            for _, candidate in ipairs(camera:GetChildren()) do
                if candidate.Name == "Viewmodel" then
                    local distance = modelDistance(candidate, camera)
                    if distance and (not nearestDistance or distance < nearestDistance) then
                        nearest, nearestDistance = candidate, distance
                    end
                end
            end
            return nearest
        end
        local function equippedHudWeapon()
            local player = Players.LocalPlayer
            local playerGui = player and player:FindFirstChild("PlayerGui")
            local root = playerGui and playerGui:FindFirstChild("GUI")
            local hud = root and root:FindFirstChild("HUD")
            local inventory = hud and hud:FindFirstChild("Inventory")
            if not inventory then return nil end
            for _, slotName in ipairs({"Melee", "Grenade", "Primary", "Secondary"}) do
                local slot = inventory:FindFirstChild(slotName)
                local label = slot and slot:FindFirstChild("WeaponName")
                if slot and slot:IsA("GuiObject") and slot.Visible and label and label:IsA("TextLabel")
                    and label.TextTransparency < 0.5 and label.Text ~= "" then
                    return label.Text, (slotName == "Melee" or slotName == "Grenade") and slotName or nil
                end
            end
            return nil
        end
        local alive, active = true, false
        local actorState, nativeSample, sampleAt, nextAttempt, nextLease = nil, nil, -math.huge, 0, 0
        local readerToken = Http:GenerateGUID(false)
        local readerSignal = Instance.new("BindableEvent")
        local readerBridge = [==[
local signal,token=...
local env=getgenv()
local previous=env.MomentumViewmodelReader
if previous and previous.Stop then previous.Stop() end
local run=game:GetService("RunService")
local reader={Alive=true,Token=token,Lease=os.clock()}
local connection,weaponChanged
function reader.Stop()
    if not reader.Alive then return end
    reader.Alive=false
    if connection then connection:Disconnect();connection=nil end
    if weaponChanged then weaponChanged:Disconnect();weaponChanged=nil end
    if env.MomentumViewmodelReader==reader then env.MomentumViewmodelReader=nil end
end
env.MomentumViewmodelReader=reader
local weapons
for _,object in ipairs(getgc(true))do
    if type(object)=="table" and type(rawget(object,"GetCurrentWeapon"))=="function"
        and rawget(object,"OnWeaponChanged")then weapons=object;break end
end
if not weapons then reader.Stop();return end
local lastModel,lastName,lastType,lastSlot,lastSent=nil,nil,nil,nil,-math.huge
local function sample(force)
    if not reader.Alive then return end
    local ok,current=pcall(weapons.GetCurrentWeapon)
    local model,name,kind,slot
    if ok and type(current)=="table"then
        local data=current.Data
        if typeof(current.Viewmodel)=="Instance" and current.Viewmodel:IsA("Model") and current.Viewmodel.Parent then
            model=current.Viewmodel
            name=type(current.Name)=="string"and current.Name or nil
            kind=type(data)=="table"and type(data.Type)=="string"and data.Type or nil
            slot=type(data)=="table"and type(data.Slot)=="number"and data.Slot or nil
        end
    end
    local now=os.clock()
    if force or model~=lastModel or name~=lastName or kind~=lastType or slot~=lastSlot or now-lastSent>=.2 then
        lastModel,lastName,lastType,lastSlot,lastSent=model,name,kind,slot,now
        pcall(signal.Fire,signal,token,"Sample",model,name,kind,slot)
    end
end
pcall(function()
    weaponChanged=weapons.OnWeaponChanged:Connect(function()
        sample(true)
        task.defer(sample,true)
    end)
end)
connection=run.Heartbeat:Connect(function()
    if os.clock()-reader.Lease>1.5 then reader.Stop();return end
    sample(false)
end)
sample(true)
]==]

        local refreshNow
        local readerConnection = connect(readerSignal.Event, function(token, kind, model, name, weaponType, slot)
            if not alive or not active or token ~= readerToken or kind ~= "Sample" then return end
            sampleAt = os.clock()
            local previous = nativeSample
            nativeSample = typeof(model) == "Instance" and model:IsA("Model") and model.Parent and {
                Viewmodel = model, Name = name, Data = {Type = weaponType, Slot = slot},
            } or nil
            if refreshNow and (not previous or not nativeSample or previous.Viewmodel ~= nativeSample.Viewmodel
                or previous.Name ~= name or previous.Data.Type ~= weaponType or previous.Data.Slot ~= slot) then
                refreshNow()
            end
        end)
        local function stopReader()
            if actorState then
                local source = string.format("local r=getgenv().MomentumViewmodelReader if r and r.Token==%q then r.Stop() end", readerToken)
                pcall(actorState.Execute, actorState, source)
            end
            actorState, nativeSample, sampleAt = nil, nil, -math.huge
            readerToken = Http:GenerateGUID(false)
        end
        local function syncReader(now)
            if not active or not alive then return end
            if actorState then
                if now - sampleAt > 1.5 then stopReader();nextAttempt = now + 2;return end
                if now >= nextLease then
                    nextLease = now + 0.4
                    local source = string.format("local r=getgenv().MomentumViewmodelReader if r and r.Token==%q then r.Lease=os.clock() end", readerToken)
                    pcall(actorState.Execute, actorState, source)
                end
                return
            end
            if now < nextAttempt then return end
            nextAttempt = now + 2
            local ok = pcall(function()
                local handler = assert(game:GetService("ReplicatedStorage"):FindFirstChild("Handler"))
                local getState = getluastate
                if type(getState) ~= "function" and type(getgenv) == "function" then
                    local success, environment = pcall(getgenv)
                    if success and type(environment) == "table" then getState = environment.getluastate end
                end
                assert(type(getState) == "function")
                actorState = assert(getState(handler))
                readerToken = Http:GenerateGUID(false)
                sampleAt, nextLease = now, now + 0.4
                actorState:Execute(readerBridge, readerSignal, readerToken)
            end)
            if not ok then stopReader() end
        end

        local adapter = {}
        function adapter.GetCurrentWeapon()
            if not active or not alive or not supportedGame then return nil end
            local camera = workspace.CurrentCamera
            if nativeSample and os.clock() - sampleAt <= 0.5
                and modelDistance(nativeSample.Viewmodel, camera) then return nativeSample end
            local model = cameraModel(camera)
            if not model then return nil end
            local name, weaponType = equippedHudWeapon()
            return {Viewmodel = model, Name = name, Data = {Type = weaponType}, CameraFallback = true}
        end
        local outlineRenderer = NewViewmodelOutlines({Parent = gui})
        local renderer = NewViewmodelRenderer({Weapons = adapter, Outlines = outlineRenderer, HighlightParent = gui}, NewViewmodelOverrides)
        local controller = {Settings = table.clone(renderer.Settings)}
        local renderBinding = "MomentumViewmodel_" .. Http:GenerateGUID(false)
        local renderBound = false
        refreshNow = function()
            if not alive or not active then return end
            local ok, err = pcall(renderer.Refresh, renderer)
            if not ok then controller.LastError = tostring(err) end
        end
        local function setRenderActive(value)
            if value and not renderBound then
                RunService:BindToRenderStep(renderBinding, Enum.RenderPriority.Last.Value + 1, refreshNow)
                renderBound = true
            elseif not value and renderBound then
                RunService:UnbindFromRenderStep(renderBinding)
                renderBound = false
            end
        end
        local textures, loading = {}, {}
        local textureGroups = {"Weapon", "Knife", "Gloves"}

        local function requestTexture(material)
            local filename = ViewmodelTextureFiles[material]
            if not filename or loading[filename] or textures[filename] then return end
            loading[filename] = true
            task.spawn(function()
                local ok, asset = pcall(function()
                    local register = getcustomasset or getsynasset
                    assert(type(register) == "function" and type(writefile) == "function", "Local asset API unavailable")
                    local assetPath = "momentum_viewmodel_" .. filename
                    local data = game:HttpGet("https://raw.githubusercontent.com/lowknexx/kontra/main/assets/" .. filename)
                    assert(type(data) == "string" and data:sub(1, 8) == string.char(137, 80, 78, 71, 13, 10, 26, 10), "Invalid viewmodel texture")
                    writefile(assetPath, data)
                    return register(assetPath)
                end)
                loading[filename] = nil
                if not alive or not ok or type(asset) ~= "string" or asset == "" then return end
                textures[filename] = asset
                for _, group in ipairs(textureGroups) do
                    if ViewmodelTextureFiles[controller.Settings[group .. "Material"]] == filename then
                        controller.Settings[group .. "Texture"] = asset
                        pcall(renderer.Configure, renderer, {[group .. "Texture"] = asset})
                    end
                end
            end)
        end

        function controller:Set(key, value)
            if not alive or self.Settings[key] == nil then return end
            self.Settings[key] = value
            local settings = self.Settings
            active = supportedGame and (settings.ArmsEnabled or settings.GlovesEnabled or settings.ClothingEnabled
                or settings.WeaponEnabled or settings.KnifeEnabled or settings.Hidden or settings.NoSleeves or settings.NoGloves)
            if not active and actorState then stopReader() end
            local changes = {[key] = value}
            for _, group in ipairs(textureGroups) do
                if key == group .. "Material" or key == group .. "Enabled" then
                    local material = settings[group .. "Material"]
                    local filename = ViewmodelTextureFiles[material]
                    local asset = filename and textures[filename] or ""
                    settings[group .. "Texture"] = asset
                    changes[group .. "Texture"] = asset
                    if settings[group .. "Enabled"] and filename and asset == "" then requestTexture(material) end
                end
            end
            local ok, err = pcall(renderer.Configure, renderer, changes)
            if not ok then self.LastError = tostring(err) end
            setRenderActive(active)
        end

        local elapsed = 0
        connect(RunService.Heartbeat, function(dt)
            if not active or not alive then return end
            elapsed = elapsed + dt
            if elapsed < 0.1 then return end
            elapsed = 0
            syncReader(os.clock())
        end)
        function controller:Destroy()
            if not alive then return end
            alive, active = false, false
            setRenderActive(false)
            stopReader()
            readerConnection:Disconnect()
            readerSignal:Destroy()
            renderer:Destroy()
        end
        return controller
    end)()
local NewPredictionBudget = (function()
-- Motion-sensitive 20 Hz prediction budget. Static throws refresh at 4 Hz.
-- The physical simulation keeps its original 64 Hz step; only repeated forecasts are throttled.
return function()
    local B={Last=-math.huge,Kind=nil}
    function B:Reset()self.Last=-math.huge;self.Kind=nil;self.Eye=nil end
    function B:Due(now,kind,eye,strength,velocity)
        if kind~=self.Kind or not self.Eye then return true end
        if (eye.Position-self.Eye.Position).Magnitude>6 or eye.LookVector:Dot(self.Eye.LookVector)<.5 then return true end
        local elapsed=now-self.Last
        if elapsed<.05 then return false end
        if elapsed>=.25 then return true end
        return (eye.Position-self.Eye.Position).Magnitude>.025
            or eye.LookVector:Dot(self.Eye.LookVector)<.99998
            or math.abs(strength-self.Strength)>.005
            or (velocity-self.Velocity).Magnitude>.08
    end
    function B:Commit(now,kind,eye,strength,velocity)
        self.Last,self.Kind,self.Eye,self.Strength,self.Velocity=now,kind,eye,strength,velocity
    end
    return B
end
end)()
local NewTrajectoryView = (function()
-- Cached physics, continuously rendered. No collision queries or GUI allocation here.
return function()
    local V={Points={},Target={},Scratch={},Corners={},Active=false,Frames=0}
    function V:Clear()
        self.Active=false;self.Kind=nil;self.Ground=nil;self.Normal=nil
        table.clear(self.Points);table.clear(self.Target)
    end
    function V:Set(points,kind,ground,normal,corners,look)
        local reset=not self.Active or self.Kind~=kind or not self.Target[1]
            or (points[1]-self.Target[1]).Magnitude>6
            or look and self.Look and look:Dot(self.Look)<.5
        local target=self.Target
        table.clear(target);table.clear(self.Corners)
        -- Bound draw cost while retaining every actual contact point and the exact endpoint.
        local stride=math.max(1,math.ceil((#points-1)/96))
        for i,p in ipairs(points)do
            if i==1 or i==#points or (i-1)%stride==0 or corners and corners[i]then
                target[#target+1]=p
                if corners and corners[i]then self.Corners[#target]=true end
            end
        end
        local display=self.Points
        if not reset and #display~=#target then
            local scratch=self.Scratch;table.clear(scratch)
            for i=1,#target do
                local at=(i-1)/math.max(1,#target-1)*math.max(0,#display-1)
                local index=math.floor(at)+1
                local a,b=display[index]or display[#display],display[index+1]or display[#display]
                scratch[i]=a:Lerp(b,at-math.floor(at))
            end
            self.Points,self.Scratch=scratch,display;display=scratch
        end
        for i,p in ipairs(target)do if reset or not display[i]then display[i]=p end end
        for i=#display,#target+1,-1 do display[i]=nil end
        self.TargetGround,self.TargetNormal=ground,normal
        if reset then self.Ground,self.Normal=ground,normal end
        self.Active,self.Kind=true,kind
        self.Look=look
    end
    function V:Step(dt,start)
        if not self.Active then return end
        local alpha=1-math.exp(-math.clamp(dt,0,.1)/.03)
        local shift=start and start-self.Target[1]
        if shift and shift.Magnitude>2 then shift=nil end
        for i,p in ipairs(self.Target)do
            if shift and not self.Corners[i]then p+=shift*math.max(0,1-(i-1)/math.max(1,#self.Target-1)*3)end
            self.Points[i]=i==1 and (start or p)or self.Points[i]:Lerp(p,alpha)
        end
        local ground=self.TargetGround
        self.Ground=ground and (self.Ground and (ground-self.Ground).Magnitude<8 and self.Ground:Lerp(ground,alpha)or ground)or nil
        local normal=self.TargetNormal
        if normal then
            local value=self.Normal and self.Normal:Lerp(normal,alpha)or normal
            self.Normal=value.Magnitude>.001 and value.Unit or normal
        else self.Normal=nil end
        self.Frames+=1
        return self.Points,self.Ground,self.Normal
    end
    return V
end
end)()
local RawAttachGrenades = (function()
-- Kontra grenades: trajectory prediction, grenade ESP (icon, fuse timer) and smoke / fire areas.
-- Prediction/drawing run in our own state and never call a gameplay throw API.
-- Weapon metadata for icons is loaded only when icons/areas are enabled.
--  * Held grenade: the HUD inventory slot whose name is shown (GUI.HUD.Inventory.*.WeaponName).
--  * Throw + flight: Kontra ports CS:GO's grenade code (its config converts exactly to CS:GO units), so the
--    prediction re-implements CS:GO's throw (pitch boost, strength, spawn trace, inherited velocity) and fly
--    physics (half-step gravity, reflection * elasticity, floor dampening, sleep) with Kontra's constants.
--    Collisions use Roblox Blockcast with the grenade's box size against the map.
--  * Thrown grenades / areas: world.Debris.Grenades models, Debris.Smoke voxels, Debris.Inferno flames.
-- Context: {Library, Page}
return function(Context,CreatePredictionBudget,CreateTrajectoryView)
    local parent = assert(Context.Parent, "Grenade renderer parent required")
    local Players = game:GetService("Players")
    local Run = Context.RunService or game:GetService("RunService")
    local world=Context.World or workspace
    local UIS = Context.UserInputService or game:GetService("UserInputService")
    local clock=Context.Clock or os.clock
    local RS = game:GetService("ReplicatedStorage")
    local LocalPlayer = Players.LocalPlayer
    local G = {Alive = true, Errors = 0, Settings = {
        Trajectory = false, TrajectoryRadius = true, LineThickness = 3,
        LineColor = Color3.fromRGB(90, 200, 255),
        ESP = false, Timers = true, Areas = false, AreaTimers = true,
    }}
    local predictionBudget=assert(CreatePredictionBudget,"Grenade prediction budget required")()
    local trajectoryView=assert(CreateTrajectoryView,"Grenade trajectory renderer required")()
    G.Frames,G.Predictions,G.LastPredictionMs,G.MaxPredictionMs=0,0,0,0
    -- Kontra's GameConfiguration (Grenade / GrenadeHE / ...), copied as constants.
    local K = {
        Gravity = 27.11652374267578, Elasticity = 0.45, MaxElasticity = 0.9, SleepSpeed = 1.5337400436401367,
        DampenSpeed = 23.760597229003906, MaxBounces = 20, Box = 0.2775999903678894, ThrowSpeed = 54.00682067871094,
        PitchBoost = 10, Inherit = 1.38125, SecondaryDampening = 0.3, SecondaryLower = 0.8327999711036682,
        SecondaryTransition = 1.3, SpawnReach = 1.5268000364303589, SpawnPullBack = 0.4163999855518341,
        Tick = 1 / 64, Linger = 1.5,
        RunSpeed = 17.350000381469727, MaxFall = 70, -- HitTagging.MaxWeaponSpeed, Physics.MaxFallingVelocity
    }
    -- Per type: weapon name, color, fuse (seconds from the throw), landing radius, area lifetime.
    local Types = {
        HE = {Weapon = "HE Grenade", Color = Color3.fromRGB(255, 92, 72), Fuse = 1.3574661016464233, Radius = 24.29},
        Flash = {Weapon = "Flashbang", Color = Color3.fromRGB(255, 244, 170), Fuse = 1.3574661016464233, Radius = 0},
        Smoke = {Weapon = "Smoke Grenade", Color = Color3.fromRGB(170, 190, 215), Radius = 8.8832, Area = 17.05},
        Molotov = {Weapon = "Molotov", Color = Color3.fromRGB(255, 140, 40), Timer = 1.8099547624588013, Radius = 10.41, Area = 7, Impact = true},
        Incendiary = {Weapon = "Incendiary Grenade", Color = Color3.fromRGB(255, 110, 60), Timer = 1.8099547624588013, Radius = 7.634, Area = 5.5, Impact = true},
        Decoy = {Weapon = "Decoy Grenade", Color = Color3.fromRGB(120, 230, 140), Radius = 0},
        -- Not yet learned pin grenade (HE / flash until its detonation sound teaches the mesh): HE / flash fuse.
        Grenade = {Weapon = "", Color = Color3.fromRGB(230, 230, 230), Radius = 0, Fuse = 1.3574661016464233},
    }
    local ByWeapon = {}
    for kind, info in pairs(Types) do if info.Weapon ~= "" then ByWeapon[info.Weapon] = kind end end
    local MinFloorNormal = 0.8660253882408142
    local iconsReady=false
    local function prepareIcons()
        if iconsReady or Context.NoGameModules then return end
        iconsReady=true
        local folder = RS:FindFirstChild("Shared") and RS.Shared:FindFirstChild("Managers")
        folder = folder and folder:FindFirstChild("WeaponManager") and folder.WeaponManager:FindFirstChild("Grenades")
        for _, info in pairs(Types) do
            local module = folder and info.Weapon ~= "" and folder:FindFirstChild(info.Weapon)
            local ok, data = pcall(function() return module and require(module) end)
            local gui = ok and type(data) == "table" and data.GuiInformation
            if type(gui) == "table" and (gui.Icon or gui.IconHorizontal) then info.Icon = "rbxassetid://" .. tostring(gui.Icon or gui.IconHorizontal) end
        end
        Types.Grenade.Icon = Types.HE.Icon
    end
    -- Thrown grenade type by the world model's Handle mesh. HE vs flash share a fuse; their meshes are learned
    -- from the detonation sound (Debris.SourceSounds "Weapons.<name>.Detonate") and saved for next time.
    local MeshTypes = {["517777587894"] = "Smoke"}
    local MeshFile = "momentum_grenade_meshes.json"
    pcall(function()
        if isfile(MeshFile) then
            for mesh, kind in pairs(game:GetService("HttpService"):JSONDecode(readfile(MeshFile))) do MeshTypes[mesh] = kind end
        end
    end)
    local function saveMeshes()
        pcall(function() writefile(MeshFile, game:GetService("HttpService"):JSONEncode(MeshTypes)) end)
    end

    -- ==================== DRAWING ====================
    local holder = Instance.new("Folder")
    holder.Name = "MomentumGrenades"
    holder.Parent = parent
    local terrain = world.Terrain
    local function adorn(class, props)
        local a = Instance.new(class)
        a.Adornee, a.AlwaysOnTop, a.Visible = terrain, true, false
        for k, v in pairs(props) do a[k] = v end
        a.Parent = holder
        return a
    end
    local previousTrajectory = CoreGui:FindFirstChild("MomentumGrenadeTrajectory")
    if previousTrajectory then previousTrajectory:Destroy() end
    -- Opaque screen-space strokes preserve the selected UI color independently of world lighting.
    local trajectoryGui = new("ScreenGui", CoreGui, {
        Name = "MomentumGrenadeTrajectory", ResetOnSpawn = false, IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = parent.DisplayOrder - 1,
    })
    local lines, shownLines = {}, 0
    local function line(index)
        local l = lines[index]
        if not l then
            l = new("Frame", trajectoryGui, {
                Name = "TrajectorySegment", AnchorPoint = Vector2.new(0.5, 0.5),
                BackgroundColor3 = G.Settings.LineColor, BackgroundTransparency = 0,
                BorderSizePixel = 0, Visible = false, Active = false,
            })
            lines[index] = l
        end
        return l
    end
    local landing = {
        Ring = adorn("CylinderHandleAdornment", {Height = 0.05, Transparency = 0.1, ZIndex = 4}),
        Disc = adorn("CylinderHandleAdornment", {Height = 0.02, Transparency = 0.82, ZIndex = 3}),
    }
    local function hidePath()
        for i = 1, shownLines do lines[i].Visible = false end
        shownLines = 0
        landing.Ring.Visible, landing.Disc.Visible = false, false
    end

    local function projectSegment(camera, a, b)
        local viewport = camera.ViewportSize
        if viewport.X <= 0 or viewport.Y <= 0 then return nil end
        local nearPlane = 0.05
        local depthA = -camera.CFrame:PointToObjectSpace(a).Z
        local depthB = -camera.CFrame:PointToObjectSpace(b).Z
        if depthA < nearPlane and depthB < nearPlane then return nil end
        if depthA < nearPlane then
            a = a:Lerp(b, (nearPlane - depthA) / (depthB - depthA))
        elseif depthB < nearPlane then
            b = b:Lerp(a, (nearPlane - depthB) / (depthA - depthB))
        end
        local first = camera:WorldToViewportPoint(a)
        local second = camera:WorldToViewportPoint(b)
        local origin = Vector2.new(first.X, first.Y)
        local delta = Vector2.new(second.X - first.X, second.Y - first.Y)
        local from, to = 0, 1
        for axis = 1, 2 do
            local start = axis == 1 and origin.X or origin.Y
            local change = axis == 1 and delta.X or delta.Y
            local limit = axis == 1 and viewport.X or viewport.Y
            if start ~= start or change ~= change or math.abs(start) == math.huge or math.abs(change) == math.huge then return nil end
            if math.abs(change) < 1e-6 then
                if start < 0 or start > limit then return nil end
            else
                local enter, leave = -start / change, (limit - start) / change
                if enter > leave then enter, leave = leave, enter end
                from, to = math.max(from, enter), math.min(to, leave)
                if from > to then return nil end
            end
        end
        return origin + delta * from, origin + delta * to
    end
    local function ring(set, position, normal, radius, color)
        local cf = CFrame.lookAlong(position + normal * 0.06, normal)
        set.Ring.CFrame, set.Ring.Radius, set.Ring.InnerRadius, set.Ring.Color3 = cf, radius, math.max(0, radius - 0.18), color
        set.Disc.CFrame, set.Disc.Radius, set.Disc.Color3 = cf, radius, color
        set.Ring.Visible, set.Disc.Visible = true, true
    end
    local function drawPath(camera, points, kind, ground, groundNormal)
        local s = G.Settings
        local info = Types[kind] or Types.Grenade
        local to = info.Color
        local color = s.LineColor
        local used = 0
        for i = 1, #points - 1 do
            local a, b = projectSegment(camera, points[i], points[i + 1])
            if a and b then
                local delta = b - a
                local length = delta.Magnitude
                if length > 0.1 then
                    used += 1
                    local l = line(used)
                    local center = (a + b) * 0.5
                    l.Position = UDim2.fromOffset(center.X, center.Y)
                    l.Size = UDim2.fromOffset(length + 1, s.LineThickness)
                    l.Rotation = math.deg(math.atan2(delta.Y, delta.X))
                    l.BackgroundColor3 = color
                    l.Visible = true
                end
            end
        end
        for i = used + 1, shownLines do lines[i].Visible = false end
        shownLines = used
        -- The optional area radius remains separate from the endpoint-free trajectory.
        if s.TrajectoryRadius and info.Radius > 0 and ground then
            ring(landing,ground,groundNormal or Vector3.yAxis,info.Radius,to)
        else
            landing.Ring.Visible, landing.Disc.Visible = false, false
        end
    end
    -- One billboard (icon, timer, bar) and one optional ground ring per grenade or area.
    local cards = {}
    -- Billboards are adorned to Terrain (identity CFrame) and placed with a world-space offset: nothing is created in
    -- world, where game scripts could see it.
    local function newCard(key)
        local gui = Instance.new("BillboardGui")
        gui.Adornee, gui.AlwaysOnTop, gui.Size = terrain, true, UDim2.fromOffset(90, 78)
        gui.LightInfluence, gui.ResetOnSpawn = 0, false
        gui.Parent = holder
        local icon = Instance.new("ImageLabel")
        icon.BackgroundTransparency, icon.Size, icon.Position = 1, UDim2.fromOffset(38, 38), UDim2.new(0.5, -19, 0, 0)
        icon.ScaleType, icon.Parent = Enum.ScaleType.Fit, gui
        local name = Instance.new("TextLabel")
        name.BackgroundTransparency, name.Size, name.Position = 1, UDim2.new(1, 0, 0, 36), UDim2.fromOffset(0, 0)
        name.Font, name.TextSize, name.TextWrapped = Enum.Font.GothamBold, 13, true
        name.TextStrokeTransparency, name.Parent = 0.2, gui
        local text = Instance.new("TextLabel")
        text.BackgroundTransparency, text.Size, text.Position = 1, UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 39)
        text.Font, text.TextSize, text.TextColor3 = Enum.Font.GothamBold, 19, Color3.new(1, 1, 1)
        text.TextStrokeTransparency, text.TextStrokeColor3, text.Parent = 0.15, Color3.new(0, 0, 0), gui
        local track = Instance.new("Frame")
        track.Size, track.Position, track.BorderSizePixel = UDim2.fromOffset(56, 6), UDim2.new(0.5, -28, 0, 64), 0
        track.BackgroundColor3, track.BackgroundTransparency, track.Parent = Color3.fromRGB(10, 12, 16), 0.2, gui
        local bar = Instance.new("Frame")
        bar.Size, bar.BorderSizePixel, bar.Parent = UDim2.fromScale(1, 1), 0, track
        local zone = {
            Ring = adorn("CylinderHandleAdornment", {Height = 0.05, Transparency = 0.15, ZIndex = 2}),
            Disc = adorn("CylinderHandleAdornment", {Height = 0.02, Transparency = 0.85, ZIndex = 1}),
        }
        local card = {Gui = gui, Icon = icon, Name = name, Text = text, Track = track, Bar = bar, Zone = zone}
        cards[key] = card
        return card
    end
    local function removeCard(key)
        local card = cards[key]
        if not card then return end
        card.Gui:Destroy(); card.Zone.Ring:Destroy(); card.Zone.Disc:Destroy()
        cards[key] = nil
    end
    local function showCard(key, kind, position, remaining, total, waiting, radius)
        local s = G.Settings
        local info = Types[kind] or Types.Grenade
        local card = cards[key] or newCard(key)
        local offset = position + Vector3.new(0, 1.3, 0)
        if card.Offset ~= offset then card.Offset = offset; card.Gui.StudsOffsetWorldSpace = offset end
        local wantCard = (radius and s.AreaTimers) or (not radius and s.ESP)
        card.Gui.Enabled = wantCard
        if wantCard then
            if card.Kind ~= kind then
                card.Kind = kind
                card.Icon.Image = info.Icon or ""
                card.Icon.Visible = info.Icon ~= nil and info.Icon ~= ""
                card.Name.Text = info.Weapon ~= "" and info.Weapon or kind
                card.Name.TextColor3 = info.Color
                card.Name.Visible = not card.Icon.Visible
                card.Bar.BackgroundColor3, card.Text.TextColor3 = info.Color, info.Color:Lerp(Color3.new(1, 1, 1), 0.45)
            end
            local timed = ((radius and s.AreaTimers) or (not radius and s.Timers)) and remaining and total and total > 0
            card.Text.Text = timed and string.format("%.1fs", math.max(0, remaining)) or (waiting and "..." or "")
            card.Track.Visible = timed and true or false
            if timed then card.Bar.Size = UDim2.fromScale(math.clamp(remaining / total, 0, 1), 1) end
        end
        if radius and radius > 0 then ring(card.Zone, position, Vector3.yAxis, radius, info.Color)
        else card.Zone.Ring.Visible, card.Zone.Disc.Visible = false, false end
    end

    -- ==================== TRAJECTORY ====================
    -- Kontra keeps CanCollide off on every map part (it collides with its own system) but leaves CanQuery on, so
    -- casts go against Map.Geometry only, ignoring CanCollide; Map.Zones (trigger volumes) are left out.
    local params = RaycastParams.new()
    params.FilterType, params.RespectCanCollide, params.IgnoreWater = Enum.RaycastFilterType.Include, false, true
    local function refreshFilter()
        local map = world:FindFirstChild("Map")
        local geometry = map and map:FindFirstChild("Geometry")
        params.FilterDescendantsInstances = {geometry or map or world.Terrain}
    end
    local boxSize = Vector3.new(K.Box, K.Box, K.Box)
    local function cast(origin, move)
        if move.Magnitude < 1e-4 then return nil end
        return world:Blockcast(CFrame.new(origin), boxSize, move, params)
    end
    local function heldGrenade()
        if Context.HeldGrenade then return Context.HeldGrenade()end
        local gui = LocalPlayer:FindFirstChild("PlayerGui")
        local inventory = gui and gui:FindFirstChild("GUI")
        inventory = inventory and inventory:FindFirstChild("HUD") and inventory.HUD:FindFirstChild("Inventory")
        local slot = inventory and inventory:FindFirstChild("Grenade")
        local name = slot and slot:FindFirstChild("WeaponName")
        if name and slot.Visible and name.TextTransparency < 0.5 then return ByWeapon[name.Text] end
        return nil
    end
    -- Throw strength like CS:GO: left = 1, right = 0, both = 0.5, eased over SecondaryTransition seconds.
    local strength, eyeVelocity, lastEye, lastEyeAt = 1, Vector3.zero, nil, nil
    local velocityRoot,lastVelocitySource
    local function updateInputs(dt, eye)
        if not Context.Window or not Context.Window.IsOpen then
            local left = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
            local right = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
            local target = (left and right) and 0.5 or (right and 0 or 1)
            local stepSize = dt / K.SecondaryTransition
            strength = strength + math.clamp(target - strength, -stepSize, stepSize)
        end
        local root=Context.LocalRoot and Context.LocalRoot()
        if root and (not root.Parent or (root.Position-eye).Magnitude>10)then root=nil end
        local source=root and root.Position or eye
        if velocityRoot~=root then lastVelocitySource,lastEyeAt=nil,nil;velocityRoot=root end
        -- Prefer the rendered local root: camera bob and look offsets are not player velocity.
        local now = clock()
        if lastVelocitySource and lastEyeAt and now > lastEyeAt then
            local elapsed = now - lastEyeAt
            local v = (source - lastVelocitySource) / elapsed
            if v.Magnitude > 160 then v = Vector3.zero;eyeVelocity=Vector3.zero end -- teleport / respawn
            local native=root and root.AssemblyLinearVelocity
            if native and native.Magnitude>.05 and native.Magnitude<160 then v=native end
            local flat = Vector3.new(v.X, 0, v.Z)
            if not root and flat.Magnitude > K.RunSpeed then flat = flat.Unit * K.RunSpeed end
            v = Vector3.new(flat.X, math.clamp(v.Y, -K.MaxFall, K.MaxFall), flat.Z)
            eyeVelocity = eyeVelocity:Lerp(v, 1 - math.exp(-elapsed / (root and .035 or .08)))
        end
        lastEye,lastVelocitySource,lastEyeAt=eye,source,now
    end
    local function inherited()
        local v = eyeVelocity
        local flat = Vector3.new(v.X, 0, v.Z)
        if flat.Magnitude < 0.6 then flat = Vector3.zero end
        return Vector3.new(flat.X, math.abs(v.Y) < 0.6 and 0 or v.Y, flat.Z)
    end
    local function throwStart(eye)
        local look = eye.LookVector
        local pitch = math.deg(math.asin(math.clamp(look.Y, -1, 1)))
        local yaw = math.atan2(-look.X, -look.Z)
        pitch += K.PitchBoost * (90 - math.abs(pitch)) / 90
        local forward = CFrame.fromEulerAnglesYXZ(math.rad(pitch), yaw, 0).LookVector
        local speed = K.ThrowSpeed * (K.SecondaryDampening + (1 - K.SecondaryDampening) * strength)
        local source = eye.Position + Vector3.new(0, (strength - 1) * K.SecondaryLower, 0)
        local hit = cast(source, forward * K.SpawnReach)
        local reach = hit and hit.Distance or K.SpawnReach
        return source + forward * (reach - K.SpawnPullBack), forward * speed + inherited() * K.Inherit
    end
    -- One 64 Hz tick of CS:GO-style toss physics. Returns "impact" with the hit normal on a detonating floor hit.
    local function tick(p, kind)
        local v = p.Velocity
        local newY = v.Y - K.Gravity * K.Tick
        local move = Vector3.new(v.X * K.Tick, (v.Y + newY) * 0.5 * K.Tick, v.Z * K.Tick)
        p.Velocity = Vector3.new(v.X, newY, v.Z)
        local hit = cast(p.Position, move)
        if not hit then p.Position += move; return end
        p.Position += move.Unit * hit.Distance
        local n = hit.Normal
        if (Types[kind] or Types.Grenade).Impact and n.Y >= MinFloorNormal then p.Done, p.Normal = true, n; return end
        p.Bounces += 1
        p.Hits[#p.Hits + 1] = p.Position
        local e = math.clamp(K.Elasticity, 0, K.MaxElasticity)
        local bounced = (p.Velocity - n * (p.Velocity:Dot(n) * 2)) * e
        local speed = bounced.Magnitude
        if n.Y > 0.7 then
            if speed > K.DampenSpeed then
                local along = bounced.Unit:Dot(n)
                if along > 0.5 then bounced *= (1 - along) + 0.5 end
            end
            if bounced.Magnitude < K.SleepSpeed then p.Velocity, p.Done, p.Normal = Vector3.zero, true, n; return end
            p.Velocity = bounced
            local rest = bounced * ((1 - hit.Distance / move.Magnitude) * K.Tick)
            local slide = cast(p.Position, rest)
            p.Position += slide and rest.Unit * slide.Distance or rest
        else
            p.Velocity = speed < K.SleepSpeed and Vector3.zero or bounced
        end
        if p.Bounces > K.MaxBounces then p.Velocity, p.Done, p.Normal = Vector3.zero, true, n end
    end
    local function predict(kind, eye)
        refreshFilter()
        local info = Types[kind] or Types.Grenade
        local start, velocity = throwStart(eye)
        local p = {Position = start, Velocity = velocity, Bounces = 0, Hits = {}}
        local limit = info.Fuse or info.Timer or 6
        local points,corners = {start},{}
        local steps = math.ceil(limit / K.Tick)
        for _ = 1, steps do
            local previousHits=#p.Hits
            tick(p, kind)
            for i=previousHits+1,#p.Hits do
                if (points[#points]-p.Hits[i]).Magnitude>1e-5 then points[#points+1]=p.Hits[i]end
                corners[#points]=true
            end
            points[#points + 1] = p.Position -- every 64 Hz tick: the line follows the real arc smoothly
            if p.Done then break end
        end
        -- The resting point is drawn as the landing marker, not as a bounce.
        if p.Done and #p.Hits > 0 and (p.Hits[#p.Hits] - p.Position).Magnitude < 0.3 then table.remove(p.Hits) end
        -- Ground for the radius: where it lies, or straight below an air burst.
        local ground,groundNormal
        local down=world:Raycast(p.Position+Vector3.new(0,.01,0),Vector3.new(0,-40,0),params)
        if down then ground,groundNormal=down.Position,down.Normal end
        return points,p.Done==true,p.Hits,ground,groundNormal,corners
    end
    G.Predict = predict

    -- ==================== THROWN GRENADES AND AREAS ====================
    local grenades, areas = {}, {}
    local function meshKey(model)
        local handle = model:FindFirstChild("Handle")
        return handle and handle:IsA("MeshPart") and tostring(handle.MeshId):match("(%d+)$") or nil
    end
    local function classify(model)
        if model:FindFirstChild("Fitil") then return "Molotov" end
        local key = meshKey(model)
        return key and MeshTypes[key:sub(-12)] or "Grenade"
    end
    local function watch(folder, onAdd, onRemove)
        if not folder then return {} end
        for _, child in ipairs(folder:GetChildren()) do task.spawn(onAdd, child) end
        return {folder.ChildAdded:Connect(onAdd), folder.ChildRemoved:Connect(onRemove)}
    end
    local connections, debrisConnections, watchedFolders = {}, {}, {}
    local activeDebris
    local function connectAll(list) for _, c in ipairs(list) do debrisConnections[#debrisConnections + 1] = c end end
    local function clearDebris()
        for _, connection in ipairs(debrisConnections) do connection:Disconnect() end
        table.clear(debrisConnections)
        table.clear(watchedFolders)
        table.clear(grenades)
        table.clear(areas)
        for key in pairs(cards) do removeCard(key) end
        activeDebris = nil
    end
    local function watchChild(debris, name, onAdd, onRemove)
        local folder = debris:FindFirstChild(name)
        if not folder or watchedFolders[folder] then return end
        watchedFolders[folder] = true
        connectAll(watch(folder, onAdd, onRemove))
    end
    -- Attach to the replicated Debris root when it or its feature folders become available.
    local function attachDebris(debris)
        if not G.Alive or debris.Parent ~= world then return end
        if activeDebris ~= debris then
            clearDebris()
            activeDebris = debris
            connectAll({debris.ChildAdded:Connect(function() attachDebris(debris) end)})
        end
        watchChild(debris, "Grenades", function(model)
            if not model:IsA("Model") then return end
            task.wait() -- parts arrive with the model
            if not G.Alive or activeDebris ~= debris or not model:IsDescendantOf(debris) then return end
            grenades[model] = {Model = model, Born = os.clock(), Kind = classify(model), Key = meshKey(model),
                Last = model:GetPivot().Position}
        end, function(model)
            local g = grenades[model]
            grenades[model] = nil
            removeCard(model)
            -- Learn HE vs flash from the detonation sound that appears where the grenade went off.
            if g and g.Kind == "Grenade" then
                local key = g.Key or meshKey(model)
                local sounds = debris:FindFirstChild("SourceSounds")
                if key and sounds then
                    for _, s in ipairs(sounds:GetChildren()) do
                        local name = s.Name:match("^Weapons%.(.-)%.Detonate$")
                        local kind = name and ByWeapon[name]
                        if kind and s:IsA("BasePart") and (s.Position - g.Last).Magnitude < 6 then
                            MeshTypes[key:sub(-12)] = kind; saveMeshes(); break
                        end
                    end
                end
            end
        end)
        -- Areas: each Debris.Smoke / Debris.Inferno folder is one cloud / fire made of parts. The grenade that made
        -- it (nearest) is marked as gone off, and an unknown mesh learns its type (smoke / incendiary).
        local function areaWatcher(kind)
            return function(folder)
                if not folder:IsA("Folder") then return end
                local born = os.clock()
                task.wait(0.1)
                if not G.Alive or activeDebris ~= debris or not folder:IsDescendantOf(debris) then return end
                local part = folder:FindFirstChildWhichIsA("BasePart")
                local area = {Folder = folder, Born = born, Kind = kind, Total = Types[kind].Area}
                local best, bestDistance
                if part then
                    for _, g in pairs(grenades) do
                        local d = (g.Last - part.Position).Magnitude
                        if d < 14 and (not bestDistance or d < bestDistance) then best, bestDistance = g, d end
                    end
                end
                if kind == "Molotov" and best and best.Kind ~= "Molotov" then -- no wick: incendiary, burns shorter
                    area.Kind, area.Total = "Incendiary", Types.Incendiary.Area
                end
                if best then
                    best.Area = area
                    if best.Kind ~= area.Kind and (best.Kind == "Grenade" or area.Kind == "Incendiary") then
                        best.Kind = area.Kind
                        if best.Key then MeshTypes[best.Key:sub(-12)] = area.Kind; saveMeshes() end
                    end
                end
                areas[folder] = area
            end
        end
        watchChild(debris, "Smoke", areaWatcher("Smoke"), function(f) areas[f] = nil; removeCard(f) end)
        watchChild(debris, "Inferno", areaWatcher("Molotov"), function(f) areas[f] = nil; removeCard(f) end)
    end
    if Context.Supported then
        if world:FindFirstChild("Debris") then task.spawn(attachDebris, world.Debris) end
        connections[#connections + 1] = world.ChildAdded:Connect(function(child)
            if child.Name == "Debris" then task.defer(attachDebris, child) end
        end)
        connections[#connections + 1] = world.ChildRemoved:Connect(function(child)
            if child == activeDebris then clearDebris() end
        end)
    end
    local function areaShape(folder, pad)
        local sum, count, parts = Vector3.zero, 0, {}
        for _, p in ipairs(folder:GetChildren()) do
            if p:IsA("BasePart") then sum += p.Position; count += 1; parts[#parts + 1] = p end
        end
        if count == 0 then return nil end
        local center = sum / count
        local radius = 0
        for _, p in ipairs(parts) do
            local d = Vector3.new(p.Position.X - center.X, 0, p.Position.Z - center.Z).Magnitude
            if d > radius then radius = d end
        end
        local low = math.huge
        for _, p in ipairs(parts) do low = math.min(low, p.Position.Y - p.Size.Y * 0.5) end
        return Vector3.new(center.X, low, center.Z), radius + pad
    end

    -- ==================== FRAME LOOP ====================
    local shapeAt = 0
    local loop
    local function onFrame(dt)
        if not G.Alive then return end
        local ok, err = pcall(function()
            local s = G.Settings
            local camera = world.CurrentCamera
            if not camera or (Context.Active and not Context.Active()) then
                hidePath(); predictionBudget:Reset(); trajectoryView:Clear()
                for key in pairs(cards) do removeCard(key) end
                return
            end
            for model in pairs(grenades) do
                if not activeDebris or not model:IsDescendantOf(activeDebris) then grenades[model] = nil; removeCard(model) end
            end
            for folder in pairs(areas) do
                if not activeDebris or not folder:IsDescendantOf(activeDebris) then areas[folder] = nil; removeCard(folder) end
            end
            local eye = camera.CFrame
            G.Frames+=1
            if s.Trajectory then updateInputs(dt, eye.Position)end
            local now = clock()
            if s.Trajectory then
                local kind = heldGrenade()
                local liveStart
                if kind and predictionBudget:Due(now,kind,eye,strength,eyeVelocity)then
                    local started=os.clock()
                    local points,landed,_,ground,groundNormal,corners=predict(kind,eye)
                    trajectoryView:Set(points,kind,ground,groundNormal,corners,eye.LookVector)
                    liveStart=points[1]
                    G.LastPrediction = {Kind = kind, Finish = points[#points], Landed = landed, At = now, Strength = strength}
                    G.Predictions+=1;G.LastPredictionMs=(os.clock()-started)*1000;G.MaxPredictionMs=math.max(G.MaxPredictionMs,G.LastPredictionMs)
                    predictionBudget:Commit(now,kind,eye,strength,eyeVelocity)
                elseif not kind then hidePath();predictionBudget:Reset();trajectoryView:Clear()end
                if kind and trajectoryView.Active then
                    if not liveStart then liveStart=throwStart(eye)end
                    local points,ground,normal=trajectoryView:Step(dt,liveStart)
                    drawPath(camera,points,kind,ground,normal)
                    G.DrawPoints=#points;G.DrawFrames=trajectoryView.Frames
                end
            elseif shownLines > 0 or landing.Ring.Visible then hidePath();trajectoryView:Clear()end
            local seen = {}
            if s.ESP or s.Areas then for model, g in pairs(grenades) do if model.Parent then g.Last = model:GetPivot().Position end end end
            if s.ESP then
                for model, g in pairs(grenades) do
                    local info = Types[g.Kind] or Types.Grenade
                    local limit = info.Fuse or info.Timer
                    -- Gone off: its fuse ran out, or it already made a cloud / fire. The empty model lingers; hide it.
                    local spent = g.Area ~= nil or (info.Fuse ~= nil and now - g.Born > info.Fuse)
                    if model.Parent and not spent then
                        seen[model] = true
                        if not g.DrawPosition or (g.Last-g.DrawPosition).Magnitude>16 then g.DrawPosition=g.Last
                        else g.DrawPosition=g.DrawPosition:Lerp(g.Last,1-math.exp(-math.clamp(dt,0,.1)/.025))end
                        showCard(model,g.Kind,g.DrawPosition,limit and (limit-(now-g.Born)),limit,not limit,nil)
                    end
                end
            end
            if s.Areas then
                local reshape = now - shapeAt > 0.2
                if reshape then shapeAt = now end
                for folder, a in pairs(areas) do
                    if reshape or not a.Center then
                        a.Center, a.Radius = areaShape(folder, a.Kind == "Smoke" and 1.5 or 4.164)
                    end
                    if a.Center then
                        local alpha=1-math.exp(-math.clamp(dt,0,.1)/.06)
                        a.DrawCenter=a.DrawCenter and a.DrawCenter:Lerp(a.Center,alpha)or a.Center
                        a.DrawRadius=a.DrawRadius and a.DrawRadius+(a.Radius-a.DrawRadius)*alpha or a.Radius
                        seen[folder] = true
                        showCard(folder,a.Kind,a.DrawCenter,a.Total-(now-a.Born),a.Total,false,a.DrawRadius)
                    end
                end
            end
            for key in pairs(cards) do if not seen[key] then removeCard(key) end end
        end)
        if not ok then G.Errors += 1; G.LastError = tostring(err) end
    end
    function G:Schedule()
        local active=self.Alive and Context.Supported and (self.Settings.Trajectory or self.Settings.ESP or self.Settings.Areas)
        if active and not loop then loop=Run.RenderStepped:Connect(onFrame)
        elseif not active and loop then
            loop:Disconnect();loop=nil;hidePath()
            for key in pairs(cards)do removeCard(key)end
        end
    end

    -- ==================== MENU ====================
    function G:Set(key, value)
        if self.Settings[key] == nil then return end
        if self.Settings[key] == value then return end
        self.Settings[key] = value
        if key == "LineColor" then
            for _, segment in ipairs(lines) do segment.BackgroundColor3 = value end
        end
        if Context.Supported and (key=="ESP"or key=="Areas")and value then prepareIcons()end
        if key == "Trajectory" then
            predictionBudget:Reset();trajectoryView:Clear();lastEye,lastEyeAt,lastVelocitySource=nil,nil,nil
            eyeVelocity=Vector3.zero
            if not value then hidePath()end
        end
        self:Schedule()
    end
    function G:Destroy()
        if not self.Alive then return end
        self.Alive = false
        self:Schedule()
        for _, connection in ipairs(connections) do connection:Disconnect() end
        clearDebris()
        trajectoryGui:Destroy()
        holder:Destroy()
    end
    G:Schedule()
    return G
end
end)()
    local grenadeVisuals = RawAttachGrenades({
        Parent = gui,
        Supported = supportedGame,
        Active = function() return supportedGame and not launching and not unloading end,
        Window = setmetatable({}, {__index = function(_, key) if key == "IsOpen" then return menuOpen end end}),
        LocalRoot = function()
            local model = scene.LocalModel or (Players.LocalPlayer and Players.LocalPlayer.Character)
            return model and (model.PrimaryPart or model:FindFirstChild("HumanoidRootPart"))
        end,
    }, NewPredictionBudget, NewTrajectoryView)
        return viewmodelVisuals, grenadeVisuals
    end)()
    do
        local materials = {"SmoothPlastic", "Plastic", "Neon", "ForceField", "Glass", "Metal", "Wireframe", "Highlight"}
        local weaponMaterials = table.clone(materials)
        for _, material in ipairs({"Momentum", "Plasma", "Arc Veins", "Momentum Xmas", "Liquid Chrome", "Frostbite", "Carbon Fiber", "Candy Cane", "Studs", "Glow"}) do
            table.insert(weaponMaterials, material)
        end
        local knifeMaterials = table.clone(weaponMaterials)
        table.insert(knifeMaterials, "Midas")
        local gloveMaterials = table.clone(materials)
        for _, material in ipairs({"Azure", "Crimson", "Midas"}) do table.insert(gloveMaterials, material) end

        local function lineWidth(value) return string.format("%.3f st", value / 1000) end
        local function textureScale(value) return string.format("%.2f st", value / 100) end
        local function textureSpeed(value) return string.format("%.2f st/s", value / 100) end
        local function groupPanel(group, title, x, y, options, held, gloves)
            local height = held and 260 or gloves and 199 or 168
            local panel = visualCard("Viewmodel", title, x, y, height)
            addToggle(viewmodelVisuals, "vm_", panel, group .. "Enabled", "Enabled", 31, group .. "Color")
            addDropdown(viewmodelVisuals, "vm_", panel, group .. "Material", "Material", 56, options)
            addSlider(viewmodelVisuals, "vm_", panel, group .. "Transparency", "Transparency", 99, 0, 100, 1, percent, 100)
            addSlider(viewmodelVisuals, "vm_", panel, group .. "OutlineWidth", "Wireframe thickness", 130, 2, 60, 1, lineWidth, 1000)
            if held or gloves then
                addSlider(viewmodelVisuals, "vm_", panel, group .. "TextureScale", "Texture scale", 161, 25, 400, 5, textureScale, 100)
                if held then
                    addSlider(viewmodelVisuals, "vm_", panel, group .. "TextureSpeed", "Texture speed", 192, 0, 300, 5, textureSpeed, 100)
                    addSlider(viewmodelVisuals, "vm_", panel, group .. "Reflectance", "Reflectance", 223, 0, 100, 1, percent, 100)
                end
            end
        end
        groupPanel("Weapon", "Weapon chams", 0, 0, weaponMaterials, true, false)
        groupPanel("Arms", "Arm chams", 316, 0, materials, false, false)
        groupPanel("Knife", "Knife chams", 0, 268, knifeMaterials, true, false)
        groupPanel("Gloves", "Glove chams", 316, 176, gloveMaterials, false, true)
        groupPanel("Clothing", "Sleeve chams", 0, 536, materials, false, false)
        local removal = visualCard("Viewmodel", "Viewmodel visibility", 316, 383, 114)
        addToggle(viewmodelVisuals, "vm_", removal, "Hidden", "Hide arms", 31)
        addToggle(viewmodelVisuals, "vm_", removal, "NoSleeves", "Remove sleeves", 56)
        addToggle(viewmodelVisuals, "vm_", removal, "NoGloves", "Remove gloves", 81)
    end

    local wetSurface = (function()
        local controller = {Settings = {
            Enabled = false, Wetness = 0.65, Tint = Color3.fromRGB(170, 190, 210), TintStrength = 0.35,
        }}
        local alive = true
        local geometry, added, removing
        local originals = {}
        local queue, queued, head = {}, {}, 1
        local revision, queueRevision, nextRefresh, nextGeometryCheck = 0, -1, 0, 0

        local function active()
            return alive and supportedGame and controller.Settings.Enabled and controller.Settings.Wetness > 0
        end

        local function findGeometry()
            local map = workspace:FindFirstChild("Map")
            return map and map:FindFirstChild("Geometry") or nil
        end

        local function restoreMaterial(part, record)
            if record.AppliedMaterial and part.Material == record.AppliedMaterial
                and part.MaterialVariant == record.AppliedVariant then
                part.Material = record.Material
                part.MaterialVariant = record.Variant
            end
            record.AppliedMaterial, record.AppliedVariant = nil, nil
        end

        local function restorePart(part)
            local record = originals[part]
            if not record then return end
            originals[part] = nil
            if not part.Parent then return end
            pcall(function()
                restoreMaterial(part, record)
                if record.AppliedColor and part.Color == record.AppliedColor then part.Color = record.Color end
                if record.AppliedReflectance and part.Reflectance == record.AppliedReflectance then
                    part.Reflectance = record.Reflectance
                end
            end)
        end

        local function restoreAll()
            for part in pairs(originals) do restorePart(part) end
        end


        local function paintPart(part)
            if not geometry or not part:IsDescendantOf(geometry) or part.Transparency >= 0.99 then
                restorePart(part)
                return
            end
            local record = originals[part]
            if not record then
                record = {Color = part.Color, Reflectance = part.Reflectance, Material = part.Material, Variant = part.MaterialVariant}
                originals[part] = record
            else
                if record.AppliedColor and part.Color ~= record.AppliedColor then record.Color = part.Color end
                if record.AppliedReflectance and part.Reflectance ~= record.AppliedReflectance then record.Reflectance = part.Reflectance end
                if not record.AppliedMaterial or part.Material ~= record.AppliedMaterial or part.MaterialVariant ~= record.AppliedVariant then
                    record.Material, record.Variant = part.Material, part.MaterialVariant
                end
            end
            if record.Material == Enum.Material.Glass or record.Material == Enum.Material.Neon then
                restorePart(part)
                return
            end

            local settings = controller.Settings
            local wetness = settings.Wetness
            local tint = record.Color:Lerp(Color3.new(0, 0, 0), wetness * 0.25)
                :Lerp(settings.Tint, settings.TintStrength)
            local reflectance = math.max(record.Reflectance, wetness * 0.65)

            -- Use a reflective finish on visible map geometry, including wood walls and textured objects.
            -- Keep physical collision materials intact if a map contains collidable geometry.
            if not part.CanCollide then
                if part.Material ~= Enum.Material.SmoothPlastic or part.MaterialVariant ~= "" then
                    part.Material = Enum.Material.SmoothPlastic
                    record.AppliedMaterial, record.AppliedVariant = part.Material, part.MaterialVariant
                    part.MaterialVariant = ""
                end
                record.AppliedMaterial, record.AppliedVariant = part.Material, part.MaterialVariant
            else
                restoreMaterial(part, record)
            end
            if part.Color ~= tint then part.Color = tint end
            record.AppliedColor = part.Color
            if part.Reflectance ~= reflectance then part.Reflectance = reflectance end
            record.AppliedReflectance = part.Reflectance
        end

        local function clearQueue()
            table.clear(queue)
            table.clear(queued)
            head = 1
        end

        local function enqueue(part)
            if part:IsA("BasePart") and not queued[part] then
                queued[part] = true
                queue[#queue + 1] = part
            end
        end

        local function detachGeometry()
            if added then added:Disconnect(); added = nil end
            if removing then removing:Disconnect(); removing = nil end
            geometry = nil
        end

        local function syncGeometry()
            local current = active() and findGeometry() or nil
            if current == geometry then return end
            detachGeometry()
            clearQueue()
            if active() then restoreAll() end
            geometry = current
            if geometry then
                added = geometry.DescendantAdded:Connect(enqueue)
                removing = geometry.DescendantRemoving:Connect(function(part)
                    if originals[part] then restorePart(part) end
                end)
            end
            queueRevision = -1
        end

        local function rebuildQueue()
            clearQueue()
            if active() and geometry then
                local camera = workspace.CurrentCamera
                local eye = camera and camera.CFrame.Position
                local farther = {}
                for _, part in ipairs(geometry:GetDescendants()) do
                    if part:IsA("BasePart") then
                        if eye and (part.Position - eye).Magnitude <= 100 then enqueue(part)
                        else farther[#farther + 1] = part end
                    end
                end
                for _, part in ipairs(farther) do enqueue(part) end
            else
                for part in pairs(originals) do enqueue(part) end
            end
            queueRevision = revision
            nextRefresh = os.clock() + 0.15
        end

        function controller:Set(key, value)
            if self.Settings[key] == nil or self.Settings[key] == value then return end
            local wasActive = active()
            self.Settings[key] = value
            revision = revision + 1
            if wasActive ~= active() then
                syncGeometry()
                nextRefresh = 0
            end
        end

        connect(RunService.Heartbeat, function()
            if not alive or (not active() and next(originals) == nil and head > #queue) then return end
            local now = os.clock()
            if now >= nextGeometryCheck then
                nextGeometryCheck = now + 0.25
                syncGeometry()
            end
            if queueRevision ~= revision and now >= nextRefresh then rebuildQueue() end
            local deadline = os.clock() + 0.004
            local processed = 0
            while head <= #queue and processed < 512 and os.clock() < deadline do
                local part = queue[head]
                head = head + 1
                queued[part] = nil
                if active() and geometry and part.Parent then
                    local ok = pcall(paintPart, part)
                    if not ok then restorePart(part) end
                else
                    restorePart(part)
                end
                processed = processed + 1
            end
            if head > #queue then clearQueue() end
        end)

        function controller:Destroy()
            if not alive then return end
            alive = false
            detachGeometry()
            clearQueue()
            restoreAll()
        end
        return controller
    end)()

    do
        local world = page("World")
        local panel = card(world, "Wet surface", "layers", 0, 306, 38, 158, true)
        addToggle(wetSurface, "wet_", panel, "Enabled", "Enabled", 31)
        text(panel, "Surface color", 13, 56, 218, 24, 12, theme.text)
        addColor(panel, "wet_Tint", 56, wetSurface.Settings.Tint)
        bind(wetSurface, "Tint", "wet_Tint", decodeColor)
        addSlider(wetSurface, "wet_", panel, "Wetness", "Wetness", 87, 0, 100, 1, percent, 100)
        addSlider(wetSurface, "wet_", panel, "TintStrength", "Color strength", 118, 0, 100, 1, percent, 100)
    end

    do
        local path = visualCard("Grenades", "Grenade trajectory", 0, 0, 151)
        addToggle(grenadeVisuals, "grenade_", path, "Trajectory", "Enabled", 31)
        text(path, "Line color", 13, 56, 218, 24, 12, theme.text)
        addColor(path, "grenade_LineColor", 56, grenadeVisuals.Settings.LineColor)
        bind(grenadeVisuals, "LineColor", "grenade_LineColor", decodeColor)
        addToggle(grenadeVisuals, "grenade_", path, "TrajectoryRadius", "Landing radius", 81)
        addSlider(grenadeVisuals, "grenade_", path, "LineThickness", "Line thickness", 108, 1, 6, 0.1, function(value)
            return string.format("%.1f px", value)
        end)
        local zones = visualCard("Grenades", "Grenade ESP and zones", 316, 0, 139)
        addToggle(grenadeVisuals, "grenade_", zones, "ESP", "Grenade icons", 31)
        addToggle(grenadeVisuals, "grenade_", zones, "Timers", "Detonation timers", 56)
        addToggle(grenadeVisuals, "grenade_", zones, "Areas", "Smoke and fire zones", 81)
        addToggle(grenadeVisuals, "grenade_", zones, "AreaTimers", "Zone timers", 106)
    end

    local main = visualCard("Chams", "Chams style", 0, 0, 205)
    addToggle(chams, "chams_", main, "Enabled", "Enabled", 31, "Color")
    addDropdown(chams, "chams_", main, "Mode", "Style", 56, ChamsStyles.Modes)
    addSlider(chams, "chams_", main, "Transparency", "Transparency", 99, 0, 100, 1, percent, 100)
    addDropdown(chams, "chams_", main, "BoxMaterial", "Material", 129, chams.BoxMaterialChoices)
    addToggle(chams, "chams_", main, "OutlineEnabled", "Outline", 173, "OutlineColor")

    local geometry = visualCard("Chams", "Geometry and visibility", 316, 0, 228)
    addToggle(chams, "chams_", geometry, "HideOriginal", "Hide original", 31)
    addToggle(chams, "chams_", geometry, "HeadEnabled", "Head color", 56, "HeadColor")
    addToggle(chams, "chams_", geometry, "VisibleColorEnabled", "Visible color", 81, "VisibleColor")
    addToggle(chams, "chams_", geometry, "VisibleModeEnabled", "Visible style", 106)
    addDropdown(chams, "chams_", geometry, "VisibleMode", "Visible style type", 132, ChamsStyles.Modes)
    addToggle(chams, "chams_", geometry, "TeamCheck", "Team check", 174)
    addToggle(chams, "chams_", geometry, "OptimizeScope", "Lightweight scope", 199)

    local glowPanel = visualCard("Chams", "Glow", 0, 213, 125)
    addToggle(chams, "chams_", glowPanel, "GlowEnabled", "Native glow", 31, "GlowColor")
    addSlider(chams, "chams_", glowPanel, "GlowIntensity", "Glow intensity", 58, 0, 100, 1, percent, 100)
    addSlider(chams, "chams_", glowPanel, "GlowRadius", "Glow radius", 88, 1, 24, 1, function(value)
        return tostring(value) .. " st"
    end)

    local range = visualCard("Chams", "Range", 0, 346, 71)
    addSlider(chams, "chams_", range, "MaxDistance", "Max distance", 31, 100, 5000, 50, distance)

    local sniperPanel = visualCard("Crosshair", "Sniper crosshair", 0, 0, 65)
    addToggle(crosshair, "scope_", sniperPanel, "ScopeCustom", "Enabled", 31)

    local clearPanel = visualCard("Crosshair", "Clear crosshair", 316, 0, 65)
    addToggle(crosshair, "scope_", clearPanel, "ScopeNoBlack", "Enabled", 31)

    local elapsed = 0
    connect(RunService.Heartbeat, function(deltaTime)
        elapsed = elapsed + deltaTime
        if elapsed < 0.5 then return end
        elapsed = 0
        scene:Scan()
    end)

    return {
        Supported = supportedGame,
        SetShotListener = visualFeedback.SetShotListener,
        ShotSourceReady = visualFeedback.ShotSourceReady,
        ReadTargets = function() return scene:Scan() end,
        PartVisible = function(model, part)
            local modifier = part.LocalTransparencyModifier
            local record = chams.Records[model]
            if record and record.Hidden and record.Hidden[part] ~= nil then
                modifier = record.Hidden[part]
            end
            return part.Transparency < 0.999 and modifier < 0.999
        end,
        LocalCharacter = function() return scene.LocalModel end,
        LocalTeam = function()
            local player = Players.LocalPlayer
            return player and (player:GetAttribute("Team") or (player.Team and player.Team.Name)) or nil
        end,
        Destroy = function()
            pcall(esp.Destroy, esp)
            pcall(chams.Destroy, chams)
            pcall(glowRenderer.Destroy)
            pcall(crosshair.Destroy, crosshair)
            pcall(viewmodelVisuals.Destroy, viewmodelVisuals)
            pcall(grenadeVisuals.Destroy, grenadeVisuals)
            pcall(wetSurface.Destroy, wetSurface)
            soundEsp.Destroy()
            visualFeedback.Destroy()
            table.clear(scene.Targets)
        end,
    }
end)()

local quickstopController = (function()
    local alive, focused = true, true
    local actorState, attempted = nil, false
    local signal = Instance.new("BindableEvent")
    local token = Http:GenerateGUID(false)
    local status = "Waiting for enemy"
    local nativeSpeed, nativeGround, nativeInput
    local currentTarget
    local lastVisible, nextLease, nextScan = nil, 0, 0
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Include
    rayParams.RespectCanCollide = false
    rayParams.IgnoreWater = true

    local function visibleEnemy()
        local camera = workspace.CurrentCamera
        local map = workspace:FindFirstChild("Map")
        local geometry = map and map:FindFirstChild("Geometry")
        if not camera or not geometry then return nil end
        local localTeam = visualControllers.LocalTeam()
        if localTeam == nil then return nil end
        rayParams.FilterDescendantsInstances = {geometry}
        local origin = camera.CFrame.Position
        local best, bestDistance = nil, state.quickstopDistance + 0.01
        for _, target in pairs(visualControllers.ReadTargets()) do
            local model = target.Model
            if not model or not model.Parent or model == visualControllers.LocalCharacter()
                or target.Team == nil or target.Team == localTeam or (target.Health and target.Health <= 0) then continue end
            local points = {target.Head, model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso"), target.Root}
            for index = 1, 3 do
                local part = points[index]
                if not part or not part:IsA("BasePart") or not part.Parent
                    or not visualControllers.PartVisible(model, part) then continue end
                local displacement = part.Position - origin
                local distance = displacement.Magnitude
                if distance <= 0.02 or distance >= bestDistance then continue end
                local projected, onScreen = camera:WorldToViewportPoint(part.Position)
                if projected.Z <= 0 or not onScreen then continue end
                if not workspace:Raycast(origin, displacement.Unit * (distance - 0.02), rayParams) then
                    best, bestDistance = target, distance
                    break
                end
            end
        end
        return best
    end

    local bridge = [==[
local signal, token, initialVisible = ...
local env = getgenv()
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local previous = env.MomentumQuickstopBridge
if previous and previous.Stop then previous.Stop() end
local D = {Alive = true, Token = token}
local connections = {}
local controller, managedCharacter
local visible = initialVisible == true
local focused = true
local leaseAt, nextReport = os.clock(), 0
local brakeStarted, previousVelocity
local settled = false
local stopSpeed, maxBrakeTime = 1.25, 0.22

local function report(kind, value)
    if D.Alive then pcall(signal.Fire, signal, token, kind, value) end
end
local function connect(event, callback)
    connections[#connections + 1] = event:Connect(callback)
end

local function physicalAxes()
    local right = Input:IsKeyDown(Enum.KeyCode.D) and 1 or 0
    local left = Input:IsKeyDown(Enum.KeyCode.A) and 1 or 0
    local backward = Input:IsKeyDown(Enum.KeyCode.S) and 1 or 0
    local forward = Input:IsKeyDown(Enum.KeyCode.W) and 1 or 0
    return right - left, backward - forward
end

local function restoreInput()
    local character = managedCharacter
    managedCharacter = nil
    brakeStarted, previousVelocity, settled = nil, nil, false
    if type(character) == "table" and type(character.MoveX) == "number" and type(character.MoveZ) == "number" then
        local x, z = 0, 0
        if focused and not Input:GetFocusedTextBox() then x, z = physicalAxes() end
        character.MoveX, character.MoveZ = x, z
    end
end

function D.Stop()
    if not D.Alive then return end
    D.Alive = false
    for _, connection in ipairs(connections) do connection:Disconnect() end
    table.clear(connections)
    restoreInput()
    if env.MomentumQuickstopBridge == D then env.MomentumQuickstopBridge = nil end
end

function D.SetVisibility(value)
    if not D.Alive then return end
    visible, leaseAt = value == true, os.clock()
    if not visible then restoreInput() end
end

local function discoverController()
    assert(type(getgc) == "function", "Actor object discovery unavailable")
    for _, object in ipairs(getgc(true)) do
        if type(object) == "table" and type(rawget(object, "GetCharacter")) == "function"
            and rawget(object, "OnPostCharacterSpawn") then
            local ok, source = pcall(debug.info, object.GetCharacter, "s")
            if ok and type(source) == "string" and source:find("GameClient.CharacterController", 1, true) then
                return object
            end
        end
    end
    error("CharacterController.GetCharacter unavailable")
end

local ok, result = pcall(discoverController)
if not ok then
    report("Error", tostring(result))
    D.Stop()
    return
end
controller = result
env.MomentumQuickstopBridge = D

local function axis(value)
    if math.abs(value) <= 0.7 then return 0 end
    return value > 0 and 1 or -1
end

local function update()
    if not D.Alive then return end
    local now = os.clock()
    local okCharacter, character = pcall(controller.GetCharacter)
    local simulation = okCharacter and type(character) == "table" and character.Simulation or nil
    local status, speed, ground, moveX, moveZ = "Waiting for spawn", nil, nil, nil, nil

    if managedCharacter and managedCharacter ~= character then restoreInput() end
    if type(simulation) == "table" and type(character.MoveX) == "number" and type(character.MoveZ) == "number" then
        ground = simulation.OnGround
        if type(ground) ~= "boolean" then ground = simulation.WasGround end
        local velocity = simulation.Velocity
        local planar
        if typeof(velocity) == "Vector3" then
            planar = Vector3.new(velocity.X, 0, velocity.Z)
            local magnitude = planar.Magnitude
            if magnitude == magnitude and magnitude < math.huge then speed = magnitude end
        end
        local active = focused and visible and now - leaseAt <= 0.6 and not Input:GetFocusedTextBox()
        local available = ground == true and speed ~= nil
            and simulation.SkipMovementPhysics ~= true and simulation.Frozen ~= true and simulation.Climbing ~= true
        if active and available then
            managedCharacter = character
            if not brakeStarted then brakeStarted = now end

            -- The survey confirmed D/A = positive/negative MoveX and W/S =
            -- negative/positive MoveZ. Counter the planar motion in camera space.
            if speed <= stopSpeed or now - brakeStarted >= maxBrakeTime
                or (previousVelocity and previousVelocity:Dot(planar) < 0) then
                settled = true
            end
            moveX, moveZ = 0, 0
            if not settled then
                local camera = workspace.CurrentCamera
                if camera then
                    local look = camera.CFrame.LookVector
                    local forward = Vector3.new(look.X, 0, look.Z)
                    local right = camera.CFrame.RightVector
                    right = Vector3.new(right.X, 0, right.Z)
                    if forward.Magnitude > 0.001 and right.Magnitude > 0.001 then
                        moveX = -axis(planar:Dot(right.Unit))
                        moveZ = axis(planar:Dot(forward.Unit))
                    end
                end
            end
            character.MoveX, character.MoveZ = moveX, moveZ
            previousVelocity = planar
            status = settled and "Holding stop" or "Counter-strafing"
        else
            restoreInput()
            if now - leaseAt > 0.6 then status = "Paused"
            elseif not visible then status = "Waiting for visible enemy"
            elseif ground == false then status = "Airborne"
            else status = "Movement unavailable" end
        end
    else
        restoreInput()
    end
    if now >= nextReport then
        nextReport = now + 0.15
        report("State", {Status = status, Speed = speed, Ground = ground, MoveX = moveX, MoveZ = moveZ})
    end
end

connect(Input.WindowFocusReleased, function()
    focused = false
    restoreInput()
end)
connect(Input.WindowFocused, function() focused = true end)
local function safeUpdate()
    local success, problem = pcall(update)
    if not success then
        restoreInput()
        if D.LastError ~= tostring(problem) then
            D.LastError = tostring(problem)
            report("Error", D.LastError)
        end
    end
end
connect(Run.Heartbeat, safeUpdate)
pcall(function() connect(Run.PreSimulation, safeUpdate) end)
safeUpdate()
]==]

    local signalConnection = signal.Event:Connect(function(id, kind, data)
        if not alive or id ~= token then return end
        if kind == "Error" then status = tostring(data)
        elseif kind == "State" and type(data) == "table" then
            status, nativeSpeed, nativeGround = tostring(data.Status), data.Speed, data.Ground
            nativeInput = data.MoveX ~= nil and data.MoveZ ~= nil
                and string.format("%d, %d", data.MoveX, data.MoveZ) or nil
        end
    end)

    local function stopActor()
        if attempted then
            if actorState then
                local source = string.format("local b=getgenv().MomentumQuickstopBridge if b and b.Token==%q then b.Stop() end", token)
                pcall(actorState.Execute, actorState, source)
            end
            token = Http:GenerateGUID(false)
        end
        actorState, attempted, lastVisible = nil, false, nil
        currentTarget, nativeSpeed, nativeGround, nativeInput = nil, nil, nil, nil
    end

    local function startActor(visible)
        if attempted then return end
        attempted = true
        status = "Connecting..."
        local ok, err = pcall(function()
            local handler = assert(game:GetService("ReplicatedStorage"):FindFirstChild("Handler"), "Handler unavailable")
            local getState = getluastate
            if type(getState) ~= "function" and type(getgenv) == "function" then
                local success, environment = pcall(getgenv)
                if success and type(environment) == "table" then getState = environment.getluastate end
            end
            assert(type(getState) == "function", "Actor state unavailable")
            actorState = assert(getState(handler), "Handler actor state unavailable")
            actorState:Execute(bridge, signal, token, visible)
        end)
        if not ok then status = tostring(err) end
        nextLease = 0
    end

    connect(Input.WindowFocusReleased, function()
        focused = false
        stopActor()
    end)
    connect(Input.WindowFocused, function() focused = true end)

    connect(RunService.Heartbeat, function(delta)
        if not alive then return end
        local active = visualControllers.Supported and state.quickstopEnabled and focused
            and not menuOpen and not launching and not unloading and not Input:GetFocusedTextBox()
        if active then
            local now = os.clock()
            if now >= nextScan then
                nextScan = now + 0.025
                local ok, target = pcall(visibleEnemy)
                currentTarget = ok and target or nil
            end
            local visible = currentTarget ~= nil
            startActor(visible)
            if attempted and actorState and (visible ~= lastVisible or now >= nextLease) then
                lastVisible, nextLease = visible, now + 0.2
                local source = string.format("local b=getgenv().MomentumQuickstopBridge if b and b.Token==%q then b.SetVisibility(%s) end",
                    token, tostring(visible))
                pcall(actorState.Execute, actorState, source)
            end
        else
            stopActor()
        end
    end)

    return {Destroy = function()
        alive = false
        stopActor()
        signalConnection:Disconnect()
        signal:Destroy()
    end}
end)()

local combatMouse = (function()
    local move = mousemoverel
    if type(move) ~= "function" and type(getgenv) == "function" then
        local ok, environment = pcall(getgenv)
        if ok and type(environment) == "table" then move = environment.mousemoverel end
    end
    local ready = type(move) == "function"
    local duration = 0.020
    local pending = {}
    local owners = {
        Aim = {X = 0, Y = 0},
        Assist = {X = 0, Y = 0},
        Recoil = {X = 0, Y = 0},
    }
    local assistProvider
    local focused = true
    local profile = profileIndexes.Combat or 1

    local function valid(dx, dy)
        return type(dx) == "number" and type(dy) == "number" and dx == dx and dy == dy
            and math.abs(dx) ~= math.huge and math.abs(dy) ~= math.huge
    end

    local function cancel(owner)
        for index = #pending, 1, -1 do
            if owner == nil or pending[index].Owner == owner then
                table.remove(pending, index)
            end
        end
        for name, state in pairs(owners) do
            if owner == nil or name == owner then
                state.X, state.Y = 0, 0
            end
        end
    end

    local function syncProfile()
        local current = profileIndexes.Combat or 1
        if current ~= profile then
            profile = current
            cancel()
        end
    end

    local function queue(dx, dy, owner, callback)
        if not ready then return false, "Executor mousemove unavailable" end
        if not valid(dx, dy) or not owners[owner] then return false, "Invalid mouse movement" end
        syncProfile()
        if dx == 0 and dy == 0 then return true end
        table.insert(pending, {
            X = dx, Y = dy, Started = os.clock(), Progress = 0,
            Duration = owner == "Aim" and 0.028 or duration,
            Owner = owner, Callback = callback,
        })
        return true
    end

    local function quantize(axis, aimOwner)
        local aim, recoil = owners[aimOwner], owners.Recoil
        local combined = aim[axis] + recoil[axis]
        local total = combined >= 0 and math.ceil(combined - 0.5) or math.floor(combined + 0.5)
        local aimCredit, recoilCredit = math.round(aim[axis]), math.round(recoil[axis])
        local aimRemainder, recoilRemainder = aim[axis] - aimCredit, recoil[axis] - recoilCredit
        -- Attribute the combined integer movement so each owner can clear its own fraction on reset.
        local difference = total - aimCredit - recoilCredit
        if difference ~= 0 then
            if aimRemainder * difference >= recoilRemainder * difference then
                aimCredit = aimCredit + difference
            else
                recoilCredit = recoilCredit + difference
            end
        end
        aim[axis], recoil[axis] = aim[axis] - aimCredit, recoil[axis] - recoilCredit
        return total
    end

    connect(Input.WindowFocusReleased, function()
        focused = false
        cancel()
    end)
    connect(Input.WindowFocused, function() focused = true end)

    connect(RunService.RenderStepped, function(deltaTime)
        syncProfile()
        if not focused or unloading or launching or menuOpen or Input:GetFocusedTextBox()
            or not visualControllers.Supported then
            cancel()
            if assistProvider then pcall(assistProvider, 0) end
            return
        end
        local aimKey = combatSetting("legitAimKey")
        -- Mouse button 1 authorizes an individual shot pulse; finish that pulse after a quick release.
        local aimKeyHeld = aimKey == "Key: None" or aimKey == "Mouse Button 1"
            or (aimKey == "Mouse Button 2" and Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton2))
            or (aimKey == "Left Alt" and Input:IsKeyDown(Enum.KeyCode.LeftAlt))
        local aimInputPaused = combatSetting("legitDisable") == "Input paused"
            and Input.MouseBehavior ~= Enum.MouseBehavior.LockCenter
        local assistEnabled = combatSetting("assistEnable")
        if not combatSetting("legitEnable") or not aimKeyHeld or aimInputPaused then cancel("Aim") end
        if not combatSetting("rcsEnable") then cancel("Recoil") end

        -- A shot pulse gets its short smoothing window; otherwise Aimbot can provide continuous correction.
        local legitPulse = false
        for _, movement in ipairs(pending) do
            if movement.Owner == "Aim" then legitPulse = true; break end
        end
        local useAssist = assistEnabled and not legitPulse
        local aimOwner = useAssist and "Assist" or "Aim"
        local assistMoved = false
        if useAssist and ready and assistProvider then
            local ok, dx, dy = pcall(assistProvider, deltaTime)
            if ok and valid(dx, dy) then
                local state = owners.Assist
                state.X, state.Y = state.X + dx, state.Y + dy
                assistMoved = dx ~= 0 or dy ~= 0
            else
                cancel("Assist")
            end
        else
            cancel("Assist")
            if not assistEnabled and assistProvider then pcall(assistProvider, 0) end
        end
        if #pending == 0 and not assistMoved then return end

        local now = os.clock()
        local completed = {}
        for index = #pending, 1, -1 do
            local movement = pending[index]
            local progress = math.clamp((now - movement.Started) / movement.Duration, 0, 1)
            local eased = progress * progress * (3 - 2 * progress)
            local delta = eased - movement.Progress
            local state = owners[movement.Owner]
            state.X = state.X + movement.X * delta
            state.Y = state.Y + movement.Y * delta
            movement.Progress = eased
            if progress >= 1 then
                table.insert(completed, movement)
                table.remove(pending, index)
            end
        end

        local dx, dy = quantize("X", aimOwner), quantize("Y", aimOwner)
        if dx ~= 0 or dy ~= 0 then
            local ok, result = pcall(move, dx, dy)
            if not ok or result == false then
                local reason = ok and "Executor rejected mousemove" or tostring(result)
                for _, movement in ipairs(pending) do table.insert(completed, movement) end
                cancel()
                for _, movement in ipairs(completed) do
                    if movement.Callback then movement.Callback(false, reason) end
                end
                return
            end
        end
        for _, movement in ipairs(completed) do
            if movement.Callback then movement.Callback(true, nil, movement.X, movement.Y) end
        end
    end)

    return {
        Available = ready,
        Queue = queue,
        Cancel = cancel,
        SetAssistProvider = function(provider)
            assistProvider = provider
            if not provider then cancel("Assist") end
        end,
    }
end)()

-- Owner-authorized Kontra test integration. Local shot events are preferred
-- when the experience exports one; the input fallback is a single click.
local aimController = (function()
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local hasMouse = combatMouse.Available

    local focused = true
    local alive = true
    local lastResult = "Waiting for first fire input"
    local shots, moves = 0, 0
    local previousPart
    local lastShot = -math.huge
    local lastObservedShot, lastNativeShot = -math.huge, -math.huge
    local localShotEvent, localShotConnection
    local visibilitySince = {}
    local lastProfile
    local bodyGroups = {
        Head = {"Head"},
        Torso = {"Torso", "UpperTorso", "LowerTorso"},
        ["Left arm"] = {"Left Arm", "LeftUpperArm", "LeftLowerArm", "LeftHand"},
        ["Right arm"] = {"Right Arm", "RightUpperArm", "RightLowerArm", "RightHand"},
        ["Left leg"] = {"Left Leg", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot"},
        ["Right leg"] = {"Right Leg", "RightUpperLeg", "RightLowerLeg", "RightFoot"},
    }
    local allParts = {}
    for _, names in pairs(bodyGroups) do
        for _, name in ipairs(names) do table.insert(allParts, name) end
    end

    local params = RaycastParams.new()
    params.IgnoreWater, params.RespectCanCollide = true, false

    local function keyHeld(firing)
        local key = combatSetting("legitAimKey")
        if key == "Key: None" then return true end
        if key == "Mouse Button 1" then
            return firing or Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
        end
        if key == "Mouse Button 2" then
            return Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
        end
        if key == "Left Alt" then return Input:IsKeyDown(Enum.KeyCode.LeftAlt) end
        return false
    end

    local function active(firing, ignoreKey)
        if not alive or unloading or launching then return false, "UI unavailable" end
        if not visualControllers.Supported then return false, "Unsupported experience" end
        if not hasMouse then return false, "Executor mousemove unavailable" end
        if not combatSetting("legitEnable") then return false, "Legitbot disabled" end

        if menuOpen then return false, "Menu was open" end
        if not focused then return false, "Window not focused" end
        if Input:GetFocusedTextBox() then return false, "Text box focused" end
        local condition = combatSetting("legitDisable")
        if condition == "Input paused" and Input.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
            return false, "Input is paused"
        end
        if not ignoreKey and not keyHeld(firing) then return false, "Aim key not held" end
        return true
    end
    local function visible(origin, point, model)
        local map = workspace:FindFirstChild("Map")
        local geometry = map and map:FindFirstChild("Geometry")
        if geometry then
            params.FilterType = Enum.RaycastFilterType.Include
            params.FilterDescendantsInstances = {geometry}
        else
            params.FilterType = Enum.RaycastFilterType.Exclude
            local ignore = {}
            local camera = workspace.CurrentCamera
            local character = visualControllers.LocalCharacter()
            if camera then table.insert(ignore, camera) end
            if character then table.insert(ignore, character) end
            params.FilterDescendantsInstances = ignore
        end
        local result = workspace:Raycast(origin, point - origin, params)
        return not result or result.Instance:IsDescendantOf(model)
    end

    local function candidateParts(pose, selected, fov, teamCheck, wallCheck)
        local candidates, models = {}, {}
        local counts = {models = 0, team = 0, body = 0, inFov = 0, visible = 0}
        selected = selected or combatSetting("legitHitbox")
        fov = fov or combatSetting("legitFOV")
        if teamCheck == nil then teamCheck = combatSetting("legitTeamCheck") end
        local parts = selected == "Multiple" and allParts or bodyGroups[selected] or bodyGroups.Head
        local localTeam = visualControllers.LocalTeam()
        local minimumDot = math.cos(math.rad(math.clamp(fov, 0, 30)))
        for _, target in pairs(visualControllers.ReadTargets()) do
            local model = target.Model
            if not model or not model.Parent or (target.Health and target.Health <= 0) then continue end
            counts.models = counts.models + 1
            if teamCheck and (localTeam == nil or target.Team == nil or target.Team == localTeam) then
                counts.team = counts.team + 1
                continue
            end
            for _, name in ipairs(parts) do
                local part = model:FindFirstChild(name, true)
                if not part or not part:IsA("BasePart") or not part.Parent
                    or not visualControllers.PartVisible(model, part) then continue end
                counts.body = counts.body + 1
                local offset = part.Position - pose.Position
                local distance = offset.Magnitude
                if distance <= 0.01 or distance > 350 then continue end
                local dot = pose.LookVector:Dot(offset.Unit)
                if dot >= minimumDot then
                    counts.inFov = counts.inFov + 1
                    if wallCheck == false or visible(pose.Position, part.Position, model) then
                        candidates[part], models[part], counts.visible = dot, model, counts.visible + 1
                    end
                end
            end
        end
        return candidates, counts, models
    end

    local function validPart(pose, part, model, selected, fov, teamCheck, wallCheck)
        if not part or not model or not model.Parent or not part:IsDescendantOf(model)
            or not visualControllers.PartVisible(model, part) then return false end
        local parts = selected == "Multiple" and allParts or bodyGroups[selected] or bodyGroups.Head
        if not table.find(parts, part.Name) then return false end
        local target = visualControllers.ReadTargets()[model]
        if not target or (target.Health and target.Health <= 0) then return false end
        if teamCheck then
            local localTeam = visualControllers.LocalTeam()
            if localTeam == nil or target.Team == nil or target.Team == localTeam then return false end
        end
        local offset = part.Position - pose.Position
        local distance = offset.Magnitude
        if distance ~= distance or distance <= 0.01 or distance > 350 then return false end
        local minimumDot = math.cos(math.rad(math.clamp(fov, 0, 30)))
        return pose.LookVector:Dot(offset.Unit) >= minimumDot and (wallCheck == false or visible(pose.Position, part.Position, model))
    end

    local function collectVisibility(pose)
        local now = os.clock()
        local candidates, counts = candidateParts(pose)
        for part in pairs(visibilitySince) do
            if candidates[part] == nil then visibilitySince[part] = nil end
        end
        for part in pairs(candidates) do
            visibilitySince[part] = visibilitySince[part] or now
        end
        return candidates, now, counts
    end
    local function projectCorrection(pose, desired, focal)
        local direction = pose:VectorToObjectSpace(desired)
        if direction.Z >= -0.0001 then return nil end
        return direction.X / -direction.Z * focal, -direction.Y / -direction.Z * focal
    end

    local function correction(pose, point, focal, strength, fov)
        local delta = point - pose.Position
        if delta.Magnitude < 0.01 then return nil end
        local forward, desired = pose.LookVector, delta.Unit
        local angle = math.acos(math.clamp(forward:Dot(desired), -1, 1))
        if angle < 0.0001 or angle > math.rad(fov) then return nil end
        local ratio = math.clamp(strength / 100, 0.01, 0.5)
        local adjusted = forward:Lerp(desired, ratio).Unit
        return projectCorrection(pose, adjusted, focal)
    end

    local function resetCorrection()
        combatMouse.Cancel("Aim")
        previousPart = nil
    end

    local function shot(providedPose)
        if menuOpen or launching or unloading then return end
        shots = shots + 1
        local allowed, reason = active(true)
        if not allowed then lastResult = reason; resetCorrection(); return end
        local profile = profileIndexes.Combat or 1
        if profile ~= lastProfile then
            table.clear(visibilitySince)
            lastProfile = profile
            resetCorrection()
        end
        local now = os.clock()
        if now - lastShot < 0.01 then return end
        lastShot = now
        local camera = workspace.CurrentCamera
        if not camera or camera.ViewportSize.Y <= 0 then lastResult = "Camera unavailable"; return end
        local pose = typeof(providedPose) == "CFrame" and providedPose or camera.CFrame
        local candidates, sampledAt, counts = collectVisibility(pose)
        local minimumDuration = combatSetting("legitVisibility") / 1000
        local bestPart, bestDot
        for part, dot in pairs(candidates) do
            if sampledAt - visibilitySince[part] >= minimumDuration
                and (bestDot == nil or dot > bestDot) then
                bestPart, bestDot = part, dot
            end
        end
        if not bestPart then
            resetCorrection()
            if counts.models == 0 then
                lastResult = "No replicated targets"
            elseif counts.team == counts.models then
                lastResult = "All targets filtered by team"
            elseif counts.body == 0 then
                lastResult = "No applicable hitbox"
            elseif counts.inFov == 0 then
                lastResult = "No target inside FOV/range"
            elseif counts.visible == 0 then
                lastResult = "Targets blocked by geometry"
            else
                lastResult = "Waiting for visibility time"
            end
            return
        end
        local focal = camera.ViewportSize.Y / (2 * math.tan(math.rad(camera.FieldOfView) * 0.5))
        local rawX, rawY = correction(pose, bestPart.Position, focal,
            combatSetting("legitStrength"), combatSetting("legitFOV"))
        if rawX == nil then lastResult = "Target already centered"; resetCorrection(); return end
        if previousPart ~= bestPart then resetCorrection(); previousPart = bestPart end
        if rawX == 0 and rawY == 0 then
            lastResult = "Target already centered"
            return
        end
        local ok, result = combatMouse.Queue(rawX, rawY, "Aim", function(delivered, errorMessage, requestedX, requestedY)
            if not alive then return end
            if not delivered then
                lastResult = "Mouse error: " .. tostring(errorMessage)
                resetCorrection()
                return
            end
            moves = moves + 1
            lastResult = string.format("Aim contribution processed: %.3f, %.3f", requestedX, requestedY)
        end)
        if not ok then
            lastResult = "Mouse error: " .. tostring(result)
            resetCorrection()
            return
        end
        lastResult = string.format("Aim queued: %.3f, %.3f", rawX, rawY)
    end

    local function observeShot(pose, origin)
        if not alive or not combatSetting("legitEnable") then return end
        local now = os.clock()
        if origin == "Native" or origin == "Game" then lastNativeShot = now end
        if now - lastObservedShot < 0.030 then return end
        lastObservedShot = now
        local ok, err = pcall(shot, pose)
        if not ok then
            lastResult = "Aim error: " .. tostring(err)
            resetCorrection()
        end
    end

    local function fallbackShot(origin)
        if not alive or not combatSetting("legitEnable") then return end
        local observedAt = os.clock()
        if origin == "Ammo" and observedAt - lastNativeShot < 0.080 then return end
        local profile = profileIndexes.Combat or 1
        if origin == "Click" and not localShotEvent and not visualControllers.ShotSourceReady() then
            observeShot(nil, origin)
            return
        end
        task.delay(origin == "Ammo" and 0.020 or 0.035, function()
            if not alive or profile ~= (profileIndexes.Combat or 1) then return end
            if lastNativeShot >= observedAt - 0.025 or lastObservedShot >= observedAt - 0.025 then return end
            observeShot(nil, origin)
        end)
    end

    visualControllers.SetShotListener(function(pose) observeShot(pose, "Native") end)
    local function bindShotEvent(object)
        if object.Name ~= "MomentumLocalShot" or not object:IsA("BindableEvent") then return end
        if localShotConnection then localShotConnection:Disconnect() end
        localShotEvent = object
        localShotConnection = connect(object.Event, function(pose) observeShot(pose, "Game") end)
    end

    local initialEvent = ReplicatedStorage:FindFirstChild("MomentumLocalShot")
    if initialEvent then bindShotEvent(initialEvent) end
    connect(ReplicatedStorage.ChildAdded, bindShotEvent)
    connect(ReplicatedStorage.ChildRemoved, function(object)
        if object == localShotEvent then
            if localShotConnection then localShotConnection:Disconnect() end
            localShotConnection, localShotEvent = nil, nil
        end
    end)
    connect(Input.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 and active(true) then
            fallbackShot("Click")
        end
    end)
    connect(Input.WindowFocusReleased, function()
        focused = false
        table.clear(visibilitySince)
        resetCorrection()
    end)
    connect(Input.WindowFocused, function() focused = true end)

    local elapsed = 0
    connect(RunService.Heartbeat, function(deltaTime)
        elapsed = elapsed + deltaTime
        local profile = profileIndexes.Combat or 1
        if profile ~= lastProfile then
            table.clear(visibilitySince)
            lastProfile = profile
            resetCorrection()
        end
        if elapsed < 0.05 then return end
        elapsed = 0
        legitStatus.Text = lastResult
        local camera = workspace.CurrentCamera
        if active(false, true) and camera then
            if combatSetting("legitVisibility") > 0 then
                collectVisibility(camera.CFrame)
            end
        else
            table.clear(visibilitySince)
            resetCorrection()
        end
    end)

    return {
        Candidates = candidateParts,
        ValidPart = validPart,
        Project = projectCorrection,
        ObserveAmmo = function()
            if active(true) then fallbackShot("Ammo") end
        end,
        Destroy = function()
            alive = false
            visualControllers.SetShotListener(nil)
            if localShotConnection then localShotConnection:Disconnect() end
            table.clear(visibilitySince)
            resetCorrection()
        end,
    }
end)()

local continuousAim = (function()
    local alive, focused = true, true
    local lockedPart, lockedModel, lastCamera
    local nextSearch, lastProfile, lastHitbox = 0, nil, nil

    local function keyHeld()
        local key = combatSetting("assistAimKey")
        if key == "Key: None" then return true end
        if key == "Mouse Button 1" then return Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) end
        if key == "Mouse Button 2" then return Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) end
        if key == "Left Alt" then return Input:IsKeyDown(Enum.KeyCode.LeftAlt) end
        return false
    end

    local function release()
        lockedPart, lockedModel, lastCamera = nil, nil, nil
        nextSearch = 0
        combatMouse.Cancel("Assist")
    end

    local function responseAlpha(strength, smoothness, dt)
        local weight = math.clamp(strength / 100, 0, 1)
        local seconds = math.clamp(dt, 0, 0.1)
        if weight == 0 or seconds == 0 then return 0 end
        if smoothness <= 0 then return 1 - (1 - weight) ^ (seconds * 60) end
        local responseTime = math.clamp(smoothness / 100, 0.01, 1) * 0.35
        return 1 - math.exp(-seconds * weight / responseTime)
    end

    local function update(dt)
        if not alive or not focused or unloading or launching or menuOpen or Input:GetFocusedTextBox()
            or not visualControllers.Supported or not combatMouse.Available
            or not combatSetting("assistEnable") or not keyHeld()
            or combatSetting("assistStrength") <= 0 or combatSetting("assistFOV") <= 0
            or Input.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
            release()
            return nil
        end
        local camera = workspace.CurrentCamera
        if not camera or camera.ViewportSize.Y <= 0 then release(); return nil end
        local profile = profileIndexes.Combat or 1
        local hitbox = combatSetting("assistHitbox")
        local fov = combatSetting("assistFOV")
        local teamCheck = combatSetting("assistTeamCheck")
        local wallCheck = combatSetting("assistWallCheck")
        if profile ~= lastProfile or hitbox ~= lastHitbox or (lastCamera and lastCamera ~= camera) then
            release()
            lastProfile, lastHitbox = profile, hitbox
        end
        lastCamera = camera

        local pose = camera.CFrame
        if lockedPart and not aimController.ValidPart(pose, lockedPart, lockedModel, hitbox, fov, teamCheck, wallCheck) then
            release()
            lastCamera = camera
        end
        if not lockedPart then
            local now = os.clock()
            if now < nextSearch then return nil end
            nextSearch = now + 0.05
            local candidates, _, models = aimController.Candidates(pose, hitbox, fov, teamCheck, wallCheck)
            local bestDot
            for part, dot in pairs(candidates) do
                if bestDot == nil or dot > bestDot then
                    lockedPart, lockedModel, bestDot = part, models[part], dot
                end
            end
            if not lockedPart then return nil end
        end

        local delta = lockedPart.Position - pose.Position
        if delta.Magnitude <= 0.01 then release(); return nil end
        local alpha = responseAlpha(combatSetting("assistStrength"), combatSetting("assistSmoothness"), dt)
        if alpha <= 0 then return 0, 0 end
        local desired = pose.LookVector:Lerp(delta.Unit, alpha).Unit
        local focal = camera.ViewportSize.Y / (2 * math.tan(math.rad(camera.FieldOfView) * 0.5))
        return aimController.Project(pose, desired, focal)
    end

    combatMouse.SetAssistProvider(update)
    connect(Input.WindowFocusReleased, function() focused = false; release() end)
    connect(Input.WindowFocused, function() focused = true end)
    return {Destroy = function()
        alive = false
        combatMouse.SetAssistProvider(nil)
        release()
    end}
end)()
-- Recoil events use the supplied controller's existing event contract:
-- MomentumLocalRecoil.Event(kind, weaponName, mode, payload).
-- Kinds: RecoilWeapon, RecoilShot, RecoilSample.
-- Sample payload: {Punch = Vector3, YawGain = radiansPerPixel, PitchGain = radiansPerPixel}.
-- MomentumLocalShot.Event(pose, weaponName, mode) supplies shot timing when available.
local recoilController = (function()
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local alive, focused = true, true
    local activeWeapon, activeMode
    local latestPunch, basePunch, yawGain, pitchGain
    local lastShot, shotIndex = nil, 0
    local appliedX, appliedY, predictedX, predictedY = 0, 0, 0, 0
    local liveConfirmed = false
    local lastResult, sourceName = "Waiting for fire input", "Mouse 1"
    local detectionSource = "Waiting for weapon data"
    local lastNativeWeaponAt = -math.huge
    local nativeWeaponName, nativeWeaponMode, nativeWeaponSkin
    local nativeWeaponSampleAt = -math.huge
    local nativeWeaponAvailable = false
    local nativeWeaponState, nativeWeaponActive, nativeWeaponNextAttempt = nil, false, 0
    local nativeWeaponSignal = Instance.new("BindableEvent")
    local nativeWeaponToken = Http:GenerateGUID(false)
    local totalShots, movements = 0, 0
    local shotEvent, shotConnection, recoilEvent, recoilConnection
    local ammoLabel, ammoRoot, ammoConnection
    local previousAmmo, previousAmmoWeapon, previousAmmoMode
    local ammoReady = false
    local lastFireInput, lastClickFallbackAt = -math.huge, -math.huge
    local previousProfile, previousSettings, previousSettingsWeapon
    local lastDispatchedShot = -math.huge
    local recoilScale, impulseToDegrees = 2, 2 / 64

    local aliases = {}
    local function normalize(name)
        return tostring(name or ""):gsub("<[^>]->", ""):lower():gsub("[^%w]", "")
    end
    for name in pairs(recoilPatterns) do aliases[normalize(name)] = name end

    local function normalizeWeapon(name)
        if type(name) ~= "string" then return nil end
        local plain = name:gsub("<[^>]->", ""):match("^%s*(.-)%s*$")
        plain = plain:gsub("™", ""):gsub("^%s*★%s*", "")
        if plain:lower():sub(1, 8) == "stattrak" then
            plain = plain:sub(9):match("^%s*(.-)%s*$")
        end
        local direct = recoilPatterns[plain] and plain or aliases[normalize(plain)]
        if direct then return direct end
        local base = plain:match("^(.-)%s*|") or plain:match("^(.-)%s+%(")
            or plain:match("^(.-)%s+%[") or plain:match("^(.-)%s+%-%s+")
            or plain:match("^(.-)%s*/%s*") or plain:match("^(.-)\n")
        if base then
            local known = aliases[normalize(base)]
            if known then return known end
        end
        local key = normalize(plain)
        for _, suffix in ipairs({"viewmodel", "worldmodel", "weaponmodel", "model", "weapon"}) do
            if key:sub(-#suffix) == suffix then
                local known = aliases[key:sub(1, #key - #suffix)]
                if known then return known end
            end
        end
        return nil
    end

    local function reset()
        combatMouse.Cancel("Recoil")
        lastShot, shotIndex = nil, 0
        appliedX, appliedY, predictedX, predictedY = 0, 0, 0, 0
        basePunch, liveConfirmed = nil, false
    end

    local function changeWeapon(name, mode)
        if activeWeapon == name and activeMode == mode then return end
        reset()
        latestPunch, yawGain, pitchGain = nil, nil, nil
        activeWeapon, activeMode = name, mode
    end

    local function enabled()
        return alive and focused and not unloading and not launching and not menuOpen
            and visualControllers.Supported and combatMouse.Available
            and combatSetting("rcsEnable") and not Input:GetFocusedTextBox()
    end

    local weaponKeys = {"WeaponName", "ItemName", "WeaponId", "CurrentWeapon", "EquippedWeapon", "DisplayName"}
    local modeKeys = {"Mode", "FireMode", "WeaponMode", "CurrentMode", "FireModeIndex", "ActiveMode"}
    local selectedKeys = {"Selected", "Equipped", "IsSelected", "Current", "IsEquipped"}

    local function readMode(object)
        if not object then return nil end
        for _, key in ipairs(modeKeys) do
            local value = object:GetAttribute(key)
            if value == nil then
                local child = object:FindFirstChild(key)
                if child and child:IsA("ValueBase") then value = child.Value end
            end
            if type(value) == "string" then value = tonumber(value) or tonumber(value:match("^[Mm]ode%s*(%d)$")) end
            if value == 1 or value == 2 then return value end
        end
        return nil
    end

    local function readWeaponAttributes(object)
        if not object then return nil end
        for _, key in ipairs(weaponKeys) do
            local name = normalizeWeapon(object:GetAttribute(key))
            if name then return name, readMode(object) end
            local child = object:FindFirstChild(key)
            if child and child:IsA("StringValue") then
                name = normalizeWeapon(child.Value)
                if name then return name, readMode(object) end
            elseif child and child:IsA("ObjectValue") and child.Value then
                name = normalizeWeapon(child.Value.Name)
                if name then return name, readMode(child.Value) or readMode(object) end
            end
        end
        if object:IsA("StringValue") then
            local name = normalizeWeapon(object.Value)
            if name then return name, readMode(object.Parent) end
        end
        return normalizeWeapon(object.Name), readMode(object)
    end

    local function readEquippedModel(model)
        if not model then return nil end
        local name, mode = readWeaponAttributes(model)
        if name then return name, mode end

        -- Only search the equipped container, avoiding inventory/backpack weapon lists.
        for _, child in ipairs(model:GetChildren()) do
            if child:IsA("Model") or child:IsA("Tool") or child:IsA("Folder") or child:IsA("ValueBase") then
                name, mode = readWeaponAttributes(child)
                if name then return name, mode or readMode(model) end
                for _, nested in ipairs(child:GetChildren()) do
                    if nested:IsA("Model") or nested:IsA("Tool") or nested:IsA("ValueBase") then
                        name, mode = readWeaponAttributes(nested)
                        if name then return name, mode or readMode(child) or readMode(model) end
                    end
                end
            end
        end
        return nil
    end

    local function visibleGui(object, root)
        while object do
            if object:IsA("GuiObject") and not object.Visible then return false end
            if object:IsA("CanvasGroup") and object.GroupTransparency >= 0.99 then return false end
            if object:IsA("ScreenGui") and not object.Enabled then return false end
            if object == root then return true end
            object = object.Parent
        end
        return false
    end

    local function isSelected(object)
        if not object then return false end
        for _, key in ipairs(selectedKeys) do
            if object:GetAttribute(key) == true then return true end
            local child = object:FindFirstChild(key)
            if child and child:IsA("BoolValue") and child.Value then return true end
        end
        return false
    end

    local cachedLoadout, skinAliases = nil, {}
    local function weaponFromSkin(player, text)
        local encoded = player and player:GetAttribute("WeaponLoadout")
        if type(encoded) ~= "string" then return nil end
        if encoded ~= cachedLoadout then
            cachedLoadout = encoded
            table.clear(skinAliases)
            local ok, loadout = pcall(Http.JSONDecode, Http, encoded)
            if ok and type(loadout) == "table" then
                for _, entries in pairs(loadout) do
                    if type(entries) ~= "table" then continue end
                    for _, item in pairs(entries) do
                        if type(item) ~= "table" or type(item.SkinName) ~= "string" then continue end
                        local weapon = normalizeWeapon(item.WeaponName)
                        local skin = normalize(item.SkinName)
                        if weapon and skin ~= "" and skin ~= "stock" and skin ~= "default" then
                            local prior = skinAliases[skin]
                            if prior == nil then skinAliases[skin] = weapon
                            elseif prior ~= weapon then skinAliases[skin] = false end
                        end
                    end
                end
            end
        end
        return skinAliases[normalize(text)] or nil
    end

    local function readHudWeapon(player)
        local playerGui = player and player:FindFirstChild("PlayerGui")
        local gameGui = playerGui and playerGui:FindFirstChild("GUI")
        local hud = gameGui and gameGui:FindFirstChild("HUD")
        local inventory = hud and hud:FindFirstChild("Inventory")
        if not inventory then return nil, nil, "HUD inventory unavailable" end

        local candidates = {}
        for _, label in ipairs(inventory:GetDescendants()) do
            if label.Name ~= "WeaponName" or not (label:IsA("TextLabel") or label:IsA("TextButton")) then continue end
            local slot = label
            while slot.Parent and slot.Parent ~= inventory do slot = slot.Parent end
            local selected = isSelected(slot) or isSelected(label)
            local opacity = 1 - label.TextTransparency
            if not selected and opacity <= 0.01 then continue end

            local name = normalizeWeapon(label:GetAttribute("WeaponName"))
                or normalizeWeapon(slot:GetAttribute("WeaponName"))
                or normalizeWeapon(label.Text) or weaponFromSkin(player, label.Text)
            if not name then continue end

            -- The recoil survey showed active weapon labels at alpha 0 and
            -- inactive labels at alpha 1, with intermediate fade values.
            local score = (selected and 10 or 0) + opacity
                + (visibleGui(label, gameGui) and 0.05 or 0)
            local previous = candidates[name]
            if not previous or previous.score < score then
                candidates[name] = {score = score, mode = readMode(slot) or readMode(label)}
            end
        end

        local bestName, bestScore, bestMode, tied
        for name, candidate in pairs(candidates) do
            if bestScore == nil or candidate.score > bestScore + 0.01 then
                bestName, bestScore, bestMode, tied = name, candidate.score, candidate.mode, false
            elseif math.abs(candidate.score - bestScore) <= 0.01 then
                tied = true
            end
        end
        if bestName and not tied then return bestName, bestMode, "HUD inventory" end
        return nil, nil, tied and "HUD selection ambiguous" or "HUD has no active weapon label"
    end

    -- Read-only native weapon identity. The old Kontra adapter exposes Name,
    -- Mode and SkinName separately on WeaponController.GetCurrentWeapon().
    local weaponBridge = [==[
local signal, token = ...
local env = getgenv()
local Run = game:GetService("RunService")
local previous = env.MomentumRecoilWeaponReader
if previous and previous.Stop then previous.Stop() end
local reader = {Alive = true, Token = token}
local connection, controller
function reader.Stop()
    if not reader.Alive then return end
    reader.Alive = false
    if connection then connection:Disconnect() end
    if env.MomentumRecoilWeaponReader == reader then env.MomentumRecoilWeaponReader = nil end
end
local ok, err = pcall(function()
    assert(type(getgc) == "function", "Actor object discovery unavailable")
    for _, object in ipairs(getgc(true)) do
        if type(object) == "table" and type(rawget(object, "GetCurrentWeapon")) == "function" then
            local success, source = pcall(debug.info, object.GetCurrentWeapon, "s")
            if success and type(source) == "string" and source:find("GameClient.WeaponController", 1, true) then
                controller = object
                break
            end
        end
    end
    assert(controller, "Native weapon controller unavailable")
end)
if not ok then
    pcall(signal.Fire, signal, token, "Unavailable", tostring(err))
    reader.Stop()
    return
end
env.MomentumRecoilWeaponReader = reader
local lastSample = -math.huge
local function sample()
    if not reader.Alive then return end
    local now = os.clock()
    if now - lastSample < 0.1 then return end
    lastSample = now
    local success, weapon = pcall(controller.GetCurrentWeapon)
    if not success then
        pcall(signal.Fire, signal, token, "Error", tostring(weapon))
        return
    end
    local name, mode, skin
    if type(weapon) == "table" then
        name = type(weapon.Name) == "string" and weapon.Name or nil
        mode = weapon.Mode == 2 and 2 or 1
        skin = type(weapon.SkinName) == "string" and weapon.SkinName or nil
    end
    pcall(signal.Fire, signal, token, "Weapon", {Name = name, Mode = mode, Skin = skin})
end
connection = Run.Heartbeat:Connect(sample)
sample()
]==]

    local nativeWeaponConnection = nativeWeaponSignal.Event:Connect(function(id, kind, data)
        if not alive or id ~= nativeWeaponToken then return end
        if kind == "Weapon" and type(data) == "table" then
            nativeWeaponAvailable = true
            nativeWeaponSampleAt = os.clock()
            nativeWeaponName, nativeWeaponMode, nativeWeaponSkin = data.Name, data.Mode, data.Skin
        elseif kind == "Unavailable" then
            nativeWeaponAvailable, nativeWeaponActive = false, false
            nativeWeaponState = nil
            nativeWeaponNextAttempt = os.clock() + 2
        elseif kind == "Error" then
            nativeWeaponAvailable = false
        end
    end)

    local function stopNativeWeaponReader()
        if nativeWeaponState then
            local source = string.format("local b=getgenv().MomentumRecoilWeaponReader if b and b.Token==%q then b.Stop() end", nativeWeaponToken)
            pcall(nativeWeaponState.Execute, nativeWeaponState, source)
        end
        nativeWeaponState, nativeWeaponActive, nativeWeaponAvailable = nil, false, false
        nativeWeaponToken = Http:GenerateGUID(false)
        nativeWeaponName, nativeWeaponMode, nativeWeaponSkin = nil, nil, nil
        nativeWeaponSampleAt = -math.huge
    end

    local function syncNativeWeaponReader()
        if not alive or not visualControllers.Supported or not combatSetting("rcsEnable") then
            if nativeWeaponActive or nativeWeaponState then stopNativeWeaponReader() end
            return
        end
        if nativeWeaponActive or os.clock() < nativeWeaponNextAttempt then return end
        nativeWeaponActive = true
        nativeWeaponToken = Http:GenerateGUID(false)
        local ok = pcall(function()
            local handler = assert(ReplicatedStorage:FindFirstChild("Handler"), "Handler unavailable")
            local getState = getluastate
            if type(getState) ~= "function" and type(getgenv) == "function" then
                local success, environment = pcall(getgenv)
                if success and type(environment) == "table" then getState = environment.getluastate end
            end
            assert(type(getState) == "function", "Actor state unavailable")
            nativeWeaponState = assert(getState(handler), "Handler actor state unavailable")
            nativeWeaponState:Execute(weaponBridge, nativeWeaponSignal, nativeWeaponToken)
        end)
        if not ok then
            stopNativeWeaponReader()
            nativeWeaponNextAttempt = os.clock() + 2
        end
    end

    local function detectWeapon()
        -- A manual choice is deterministic if automatic metadata is absent.
        local configured = combatSetting("rcsWeapon")
        local selectedMode = combatSetting("rcsFireMode")
        local function finish(name, mode, source)
            if selectedMode == "Mode 1" then mode = 1
            elseif selectedMode == "Mode 2" then mode = 2 end
            return name, mode == 2 and 2 or 1, source
        end
        if configured ~= "Auto" then
            return finish(normalizeWeapon(configured), nil, "Manual fallback")
        end

        if nativeWeaponAvailable and os.clock() - nativeWeaponSampleAt <= 0.5 then
            local weapon = normalizeWeapon(nativeWeaponName)
            local source = "Native weapon controller"
            if nativeWeaponSkin and nativeWeaponSkin ~= "Stock" then source = source .. " | Skin" end
            if weapon then return finish(weapon, nativeWeaponMode, source) end
            if nativeWeaponName then return finish(nil, nativeWeaponMode, "Native weapon has no recoil pattern") end
        end

        visualControllers.ReadTargets()
        local player = Players.LocalPlayer
        local character = visualControllers.LocalCharacter() or (player and player.Character)
        local camera = workspace.CurrentCamera
        local name, mode

        -- Prefer the actual equipped models over list text.
        local sources = {
            {character and character:FindFirstChild("CurrentWeapon"), "CurrentWeapon model"},
            {character and character:FindFirstChild("CharacterModel"), "CharacterModel"},
            {character and character:FindFirstChildOfClass("Tool"), "Equipped tool"},
            {camera and camera:FindFirstChild("Viewmodel"), "Camera viewmodel"},
        }
        for _, source in ipairs(sources) do
            name, mode = readEquippedModel(source[1])
            if name then return finish(name, mode, source[2]) end
        end

        name, mode = readWeaponAttributes(character)
        if name then return finish(name, mode, "Character metadata") end
        name, mode = readWeaponAttributes(player)
        if name then return finish(name, mode, "Player metadata") end

        local hudName, hudMode, hudStatus = readHudWeapon(player)
        if hudName then return finish(hudName, hudMode, hudStatus) end
        return finish(nil, nil, hudStatus)
    end
    local function gains()
        local camera = workspace.CurrentCamera
        if not camera or camera.ViewportSize.Y <= 0 then return nil end
        local focal = camera.ViewportSize.Y / (2 * math.tan(math.rad(camera.FieldOfView) * 0.5))
        return math.abs(yawGain or 1 / focal), math.abs(pitchGain or yawGain or 1 / focal)
    end

    local function moveTo(targetX, targetY, method)
        local dx, dy = targetX - appliedX, targetY - appliedY
        if dx == 0 and dy == 0 then
            lastResult = method .. " | No change"
            return
        end
        local ok, reason = combatMouse.Queue(dx, dy, "Recoil", function(delivered, errorMessage, sentX, sentY)
            if not alive then return end
            if not delivered then
                lastResult = "Mouse error: " .. tostring(errorMessage)
                reset()
                return
            end
            movements = movements + 1
            lastResult = string.format("%s | Contribution processed %.3f, %.3f", method, sentX, sentY)
        end)
        if not ok then
            lastResult = tostring(reason)
            return
        end
        appliedX, appliedY = targetX, targetY
        lastResult = string.format("%s | Queued %.3f, %.3f", method, dx, dy)
    end

    local function patternDelta(point, gainX, gainY, scaleX, scaleY, mouseScale)
        local angle = math.rad(point[1])
        local degrees = point[2] * impulseToDegrees
        return -math.rad(math.sin(angle) * degrees) / gainX * scaleX * mouseScale,
            math.rad(math.cos(angle) * degrees) / gainY * scaleY * mouseScale
    end

    local function applyLive(punch)
        if not basePunch then return false end
        local gainX, gainY = gains()
        if not gainX then return false end
        local delta = punch - basePunch
        if not liveConfirmed then
            if delta.X < 0.01 then
                if punch.X < basePunch.X then basePunch = punch end
                return false
            end
            liveConfirmed = true
        end
        local scaleX = rcsProfiles.GetValue(activeWeapon, "rcsX") / 100
        local scaleY = rcsProfiles.GetValue(activeWeapon, "rcsY") / 100
        local mouseScale = rcsProfiles.GetValue(activeWeapon, "rcsMouseScale") / 100
        predictedX = math.rad(delta.Y * recoilScale) / gainX * scaleX * mouseScale
        local measuredY = math.rad(math.max(0, delta.X) * recoilScale) / gainY * scaleY * mouseScale
        if lastShot and os.clock() - lastShot < 0.018 then
            predictedY = math.max(predictedY, measuredY)
        else
            predictedY = measuredY
        end
        moveTo(predictedX, predictedY, "Live")
        return true
    end

    local function handleShot(name, mode, origin, shotCount)
        if not enabled() then reset(); return end
        local now = os.clock()
        if origin ~= "Ammo HUD" and now - lastDispatchedShot < 0.025 then return end
        lastDispatchedShot = now
        shotCount = math.clamp(math.floor(tonumber(shotCount) or 1), 1, 16)
        totalShots = totalShots + shotCount
        sourceName = origin
        name = normalizeWeapon(name)
        mode = tonumber(mode)
        if name then
            if origin == "Game recoil event" or origin == "Game shot event" then
                detectionSource = "Native weapon event"
                lastNativeWeaponAt = os.clock()
            end
        else
            name, mode, detectionSource = detectWeapon()
        end
        mode = mode == 2 and 2 or 1
        if not name then
            lastResult = detectionSource .. "; select fallback"
            reset()
            return
        end
        changeWeapon(name, mode)
        local pattern = recoilPatterns[name] and recoilPatterns[name][mode]
        if not pattern and not latestPunch then
            lastResult = "No pattern for this fire mode"
            reset()
            return
        end
        if not lastShot or now - lastShot > 0.35 then
            reset()
            basePunch = latestPunch
        end
        lastShot = now
        if pattern then
            local gainX, gainY = gains()
            if not gainX then lastResult = "Camera unavailable"; return end
            local scaleX = rcsProfiles.GetValue(name, "rcsX") / 100
            local scaleY = rcsProfiles.GetValue(name, "rcsY") / 100
            local mouseScale = rcsProfiles.GetValue(name, "rcsMouseScale") / 100
            for _ = 1, shotCount do
                shotIndex = shotIndex + 1
                local point = pattern[(shotIndex - 1) % #pattern + 1]
                local dx, dy = patternDelta(point, gainX, gainY, scaleX, scaleY, mouseScale)
                predictedX, predictedY = predictedX + dx, predictedY + dy
            end
            local method = liveConfirmed and "Pattern + live" or "Pattern"
            if origin == "Ammo HUD" then method = method .. " x" .. tostring(shotCount) end
            moveTo(predictedX, predictedY, method)
        elseif latestPunch then
            shotIndex = shotIndex + shotCount
            if not basePunch then basePunch = latestPunch end
            applyLive(latestPunch)
        end
    end

    local function validGain(value)
        return type(value) == "number" and value == value and math.abs(value) >= 0.00005
            and math.abs(value) <= 0.06 and math.abs(value) or nil
    end

    local function observe(kind, name, mode, payload)
        if kind == "RecoilWeapon" then
            local weapon = normalizeWeapon(name)
            if weapon then
                detectionSource = "Native weapon event"
                lastNativeWeaponAt = os.clock()
                changeWeapon(weapon, tonumber(mode) == 2 and 2 or 1)
            else
                changeWeapon(nil, nil)
                detectionSource = "Native weapon not in pattern table"
            end
            return
        end
        if kind == "RecoilShot" then
            local trigger = combatSetting("rcsTrigger")
            if trigger == "Auto" or trigger == "Game events" then handleShot(name, mode, "Game recoil event") end
            return
        end
        if kind ~= "RecoilSample" or type(payload) ~= "table" then return end
        local weapon = normalizeWeapon(name)
        local fireMode = tonumber(mode) == 2 and 2 or 1
        if weapon then
            detectionSource = "Native recoil sample"
            lastNativeWeaponAt = os.clock()
            if weapon ~= activeWeapon or fireMode ~= activeMode then changeWeapon(weapon, fireMode) end
        end
        latestPunch = typeof(payload.Punch) == "Vector3" and payload.Punch or nil
        yawGain, pitchGain = validGain(payload.YawGain), validGain(payload.PitchGain)
        if not enabled() or not lastShot then return end
        local now = os.clock()
        if now - lastShot > 0.22 then reset(); return end
        if latestPunch and (Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) or now - lastShot <= 0.16) then
            if not basePunch then basePunch = Vector3.zero end
            applyLive(latestPunch)
        end
    end

    local function safeObserve(kind, name, mode, payload)
        local ok, err = pcall(observe, kind, name, mode, payload)
        if not ok then lastResult = "Recoil error: " .. tostring(err); reset() end
    end
    local function safeShot(name, mode, origin, shotCount)
        local ok, err = pcall(handleShot, name, mode, origin, shotCount)
        if not ok then lastResult = "Recoil error: " .. tostring(err); reset() end
    end

    -- Observed in the supplied Kontra diagnostic:
    -- PlayerGui.GUI.HUD.Down.Ammo.AmmoLeftText is the current magazine count.
    local function findAmmoLabel()
        local player = Players.LocalPlayer
        local playerGui = player and player:FindFirstChild("PlayerGui")
        local root = playerGui and playerGui:FindFirstChild("GUI")
        local hud = root and root:FindFirstChild("HUD")
        local down = hud and hud:FindFirstChild("Down")
        local ammo = down and down:FindFirstChild("Ammo")
        local label = ammo and ammo:FindFirstChild("AmmoLeftText")
        if label and (label:IsA("TextLabel") or label:IsA("TextButton")) then return label, root end
        return nil
    end

    local function ammoChange(oldAmmo, oldWeapon, oldMode, newAmmo, weapon, mode)
        if oldAmmo == nil or oldWeapon ~= weapon or oldMode ~= mode then return 0, "baseline" end
        if newAmmo > oldAmmo then return 0, "reload" end
        local difference = oldAmmo - newAmmo
        if difference > 16 then return 0, "large change" end
        return difference, difference > 0 and "shot" or "same"
    end

    local function useAmmoHud()
        local trigger = combatSetting("rcsTrigger")
        return trigger == "Ammo HUD" or (trigger == "Auto" and not recoilEvent and not shotEvent)
    end

    local function observeAmmo()
        local label = ammoLabel
        if not label or not label.Parent or not ammoRoot or not visibleGui(label, ammoRoot) then
            ammoReady = false
            previousAmmo, previousAmmoWeapon, previousAmmoMode = nil, nil, nil
            return
        end
        local current = tonumber(label.Text:match("^%s*(%d+)%s*$"))
        if current == nil or current < 0 or current % 1 ~= 0 then
            ammoReady = false
            previousAmmo, previousAmmoWeapon, previousAmmoMode = nil, nil, nil
            return
        end

        local weapon, mode, source = detectWeapon()
        if not weapon then
            ammoReady = false
            previousAmmo, previousAmmoWeapon, previousAmmoMode = nil, nil, nil
            return
        end
        ammoReady = true
        local count, reason = ammoChange(previousAmmo, previousAmmoWeapon, previousAmmoMode, current, weapon, mode)
        previousAmmo, previousAmmoWeapon, previousAmmoMode = current, weapon, mode

        if useAmmoHud() then
            detectionSource = source or "HUD weapon"
            if reason == "reload" or reason == "baseline" or reason == "large change" then reset() end
        end
        if count <= 0 then return end

        -- An ammo decrement must coincide with the user's own firing input.
        local now = os.clock()
        local firing = Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
            or now - lastFireInput <= 0.30
        if not firing then return end
        aimController.ObserveAmmo()
        if not useAmmoHud() or not enabled() then return end

        -- If the click fallback handled the first round before HUD became ready,
        -- omit that one round rather than applying the same impulse twice.
        if combatSetting("rcsTrigger") == "Auto" and now - lastClickFallbackAt < 0.12 then
            count = count - 1
            lastClickFallbackAt = -math.huge
        end
        if count > 0 then safeShot(weapon, mode, "Ammo HUD", count) end
    end

    local function safeObserveAmmo()
        local ok, err = pcall(observeAmmo)
        if not ok then
            ammoReady = false
            lastResult = "Ammo observation: " .. tostring(err)
        end
    end

    local function refreshAmmoBinding()
        local label, root = findAmmoLabel()
        if label ~= ammoLabel then
            if ammoConnection then ammoConnection:Disconnect() end
            ammoLabel, ammoRoot, ammoConnection = label, root, nil
            previousAmmo, previousAmmoWeapon, previousAmmoMode = nil, nil, nil
            ammoReady = false
            if label then
                ammoConnection = connect(label:GetPropertyChangedSignal("Text"), safeObserveAmmo)
            end
        end
        if label then safeObserveAmmo() end
    end

    local function bindEvent(object)
        if not object:IsA("BindableEvent") then return end
        if object.Name == "MomentumLocalRecoil" then
            if recoilConnection then recoilConnection:Disconnect() end
            recoilEvent = object
            sourceName = "Game recoil event"
            recoilConnection = connect(object.Event, safeObserve)
        elseif object.Name == "MomentumLocalShot" then
            if shotConnection then shotConnection:Disconnect() end
            shotEvent = object
            if not recoilEvent then sourceName = "Game shot event" end
            shotConnection = connect(object.Event, function(_, weapon, mode)
                local trigger = combatSetting("rcsTrigger")
                if trigger == "Auto" or trigger == "Game events" then safeShot(weapon, mode, "Game shot event") end
            end)
        end
    end
    for _, name in ipairs({"MomentumLocalRecoil", "MomentumLocalShot"}) do
        local event = ReplicatedStorage:FindFirstChild(name)
        if event then bindEvent(event) end
    end
    connect(ReplicatedStorage.ChildAdded, bindEvent)
    connect(ReplicatedStorage.ChildRemoved, function(object)
        if object == recoilEvent then
            if recoilConnection then recoilConnection:Disconnect() end
            recoilConnection, recoilEvent = nil, nil
            sourceName = shotEvent and "Game shot event" or "Mouse 1 fallback"
        elseif object == shotEvent then
            if shotConnection then shotConnection:Disconnect() end
            shotConnection, shotEvent = nil, nil
            sourceName = recoilEvent and "Game recoil event" or "Mouse 1 fallback"
        end
    end)
    connect(Input.InputBegan, function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        focused = true
        lastFireInput = os.clock()
        local trigger = combatSetting("rcsTrigger")
        if trigger == "Mouse 1" or (trigger == "Auto" and not shotEvent and not recoilEvent and not ammoReady) then
            lastClickFallbackAt = os.clock()
            safeShot(nil, nil, "Mouse 1 fallback")
        end
    end)
    connect(Input.WindowFocusReleased, function() focused = false; reset() end)
    connect(Input.WindowFocused, function() focused = true; reset() end)

    refreshAmmoBinding()
    local detectionElapsed, ammoElapsed = 0, 0
    connect(RunService.Heartbeat, function(deltaTime)
        detectionElapsed = detectionElapsed + deltaTime
        ammoElapsed = ammoElapsed + deltaTime
        local profile = profileIndexes.Combat or 1
        local settingsSignature = tostring(combatSetting("rcsEnable")) .. ":"
            .. tostring(rcsProfiles.GetValue(activeWeapon, "rcsX")) .. ":" .. tostring(rcsProfiles.GetValue(activeWeapon, "rcsY")) .. ":"
            .. tostring(rcsProfiles.GetValue(activeWeapon, "rcsMouseScale")) .. ":" .. tostring(combatSetting("rcsWeapon"))
            .. ":" .. tostring(combatSetting("rcsFireMode")) .. ":" .. tostring(combatSetting("rcsTrigger"))
        if profile ~= previousProfile or (activeWeapon == previousSettingsWeapon and settingsSignature ~= previousSettings) then
            reset()
        end
        previousProfile, previousSettings, previousSettingsWeapon = profile, settingsSignature, activeWeapon
        if not enabled() or (lastShot and os.clock() - lastShot > 0.35) then reset() end
        if ammoElapsed >= 0.1 then
            ammoElapsed = 0
            syncNativeWeaponReader()
            refreshAmmoBinding()
        end
        if detectionElapsed >= 0.25 and visualControllers.Supported and os.clock() - lastNativeWeaponAt > 0.5 then
            detectionElapsed = 0
            local ok, name, mode, source = pcall(detectWeapon)
            if ok then
                detectionSource = source or "Weapon metadata unavailable"
                changeWeapon(name, name and mode or nil)
            else
                detectionSource = "Detection error: " .. tostring(name)
            end
        end
    end)

    return {Destroy = function()
        alive = false
        if shotConnection then shotConnection:Disconnect() end
        if recoilConnection then recoilConnection:Disconnect() end
        if ammoConnection then ammoConnection:Disconnect() end
        stopNativeWeaponReader()
        nativeWeaponConnection:Disconnect()
        nativeWeaponSignal:Destroy()
        reset()
    end}
end)()

-- Developer-authorized trigger test using the shared rendered scene. Synthetic input is released whenever the module stops.
local settings = page("Misc")

local configs = card(settings, "Configs", "settings", 0, 306, 38, 213, true)
dropdown(configs, "miscConfigSlot", "Slot", 30, {"Slot 1", "Slot 2", "Slot 3", "Slot 4", "Slot 5"}, "Slot 1", true)
local configMessage = text(configs, "", 13, 188, 280, 20, 10, theme.muted)

local personalization = card(settings, "Personalization", "palette", 320, 306, 38, 107, true)
local menuKey = Enum.KeyCode.Insert
local waitingForKey = false
text(personalization, "Menu Toggle", 13, 65, 130, 24, 12, theme.text, true)
local bindButton = button(personalization, 143, 65, 150, 25, theme.control)
stroke(bindButton)
local bindText = text(bindButton, "Key: " .. menuKey.Name, 0, 0, 150, 25, 11, theme.text, true)
bindText.TextXAlignment = Enum.TextXAlignment.Center
connect(bindButton.Activated, function()
    waitingForKey = true
    bindText.Text = "Press a key..."
    animate(bindButton, {BackgroundColor3 = activeColor})
end)

local palette = {
    Color3.fromRGB(240, 240, 240),
    Color3.fromRGB(212, 212, 212),
    Color3.fromRGB(171, 171, 171),
}
local accentIndex = 1
text(personalization, "Accent Color", 13, 33, 248, 24, 12, theme.text, true)
local accentSwatch = button(personalization, 268, 38, 25, 14, theme.accent)
stroke(accentSwatch)
local function setAccent(index)
    if not palette[index] then return end
    local old = theme.accent
    accentIndex = index
    theme.accent = palette[index]
    for _, object in ipairs(window:GetDescendants()) do
        if object:IsA("GuiObject") and object.BackgroundColor3 == old then
            object.BackgroundColor3 = theme.accent
        end
        if (object:IsA("ImageLabel") or object:IsA("ImageButton")) and object.ImageColor3 == old then
            object.ImageColor3 = theme.accent
        elseif (object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox"))
            and object.TextColor3 == old then
            object.TextColor3 = theme.accent
        end
    end
    accentSwatch.BackgroundColor3 = theme.accent
    watermarkAccent.BackgroundColor3 = theme.accent
end
connect(accentSwatch.Activated, function()
    setAccent(accentIndex % #palette + 1)
end)

local windows = card(settings, "Window", "monitor", 0, 306, 259, 86, true)
toggle(windows, "hints", "Show tooltips", 31, true, true)
local center = button(windows, 13, 53, 136, 25)
stroke(center)
local centerLabel = text(center, "Center window", 0, 0, 136, 25, 11, theme.text, true)
centerLabel.TextXAlignment = Enum.TextXAlignment.Center
connect(center.Activated, function()
    targetPosition = UDim2.fromScale(0.5, 0.5)
end)
local unloadButton = button(windows, 157, 53, 136, 25)
stroke(unloadButton)
local unloadLabel = text(unloadButton, "Unload", 0, 0, 136, 25, 11, theme.text, true)
unloadLabel.TextXAlignment = Enum.TextXAlignment.Center
connect(unloadButton.MouseEnter, function() animate(unloadButton, {BackgroundColor3 = activeColor}) end)
connect(unloadButton.MouseLeave, function() animate(unloadButton, {BackgroundColor3 = theme.control}) end)
connect(unloadButton.Activated, function()
    if unloading then return end
    lifecycleToast.UnloadRequested = true
    unloading = true
    waitingForKey = false
    if activeDropdown then
        activeDropdown:Destroy()
        activeDropdown = nil
    end
    setWatermarkVisible(false)
    transitionWindow(false)
end)

local utility = card(settings, "Utility", "layers", 320, 306, 154, 144, true)
toggle(utility, "miscNotifications", "Notifications", 31, true, true)
toggle(utility, "miscUiSounds", "UI sounds", 56, false, true)
toggle(utility, "miscMotion", "Motion effects", 81, true, true)
local motionRecord = settingsByKey.miscMotion
local drawMotion = motionRecord.refresh
motionRecord.refresh = function()
    motionEnabled = state.miscMotion
    drawMotion()
end
toggle(utility, "miscWatermark", "Watermark", 106, true, true)
local watermarkRecord = settingsByKey.miscWatermark
local drawWatermark = watermarkRecord.refresh
watermarkRecord.refresh = function()
    drawWatermark()
    if not launching and not unloading then
        setWatermarkVisible(state.miscWatermark)
    end
end

local memorySlots = {}
local function configPath(slot)
    return "momentum_config_" .. slot:match("%d+") .. ".json"
end
local function validConfigSetting(pageName, profileIndex, key, value)
    if type(pageName) ~= "string" or type(key) ~= "string" or type(profileIndex) ~= "number"
        or profileIndex % 1 ~= 0 or profileIndex < 1 then return false end
    local record = settingsByKey[key]
    local profileLimit = pageName == "Combat" and #combatCategories
        or pageName == "Skins" and #skinCategories
        or (pageName == "Misc" or pageName == "World") and 1 or 4
    if not record or record.page ~= pageName or key == "miscConfigSlot" or key == "legitConfig"
        or profileIndex > profileLimit or (record.profile and record.profile ~= profileIndex)
        or type(value) ~= type(record.default) then return false end
    if not record.validate then return true end
    local ok, valid = pcall(record.validate, value, profileIndex)
    return ok and valid == true
end

local function snapshot(compact)
    local entries, grouped = {}, {}
    for pageName, pageProfiles in pairs(savedProfiles) do
        for profileIndex, values in pairs(pageProfiles) do
            for key, value in pairs(values) do
                if validConfigSetting(pageName, profileIndex, key, value) then
                    if compact then
                        local record = settingsByKey[key]
                        local inheritsGeneral = pageName == "Combat" and profileIndex > 1 and not record.profile
                            and key ~= "legitOverride" and key ~= "rcsEditWeapon"
                        local inherited = (pageProfiles[1] or {})[key]
                        if inherited == nil then inherited = record.default end
                        if not inheritsGeneral or value ~= inherited then
                            grouped[pageName] = grouped[pageName] or {}
                            local group = grouped[pageName]
                            local index = tostring(profileIndex)
                            group[index] = group[index] or {}
                            group[index][key] = value
                        end
                    else
                        table.insert(entries, {page = pageName, profile = profileIndex, key = key, value = value})
                    end
                end
            end
        end
    end
    if compact then
        return {version = 2, menuKey = menuKey.Name, accent = accentIndex, profiles = grouped}
    end
    return {version = 1, menuKey = menuKey.Name, accent = accentIndex, settings = entries}
end

local function saveConfig()
    local slot = state.miscConfigSlot
    local ok, encoded = pcall(function() return Http:JSONEncode(snapshot(false)) end)
    if not ok then
        configMessage.Text = "Could not encode config."
        return
    end
    memorySlots[slot] = encoded
    if type(writefile) == "function" then
        local written = pcall(writefile, configPath(slot), encoded)
        configMessage.Text = written and ("Saved " .. slot) or "Saved in session only."
    else
        configMessage.Text = "Saved in session only."
    end
end

local function applyConfig(encoded, successMessage)
    local slot = state.miscConfigSlot
    local ok, config = pcall(function() return Http:JSONDecode(encoded) end)
    if not ok or type(config) ~= "table" or (config.version ~= 1 and config.version ~= 2) then
        configMessage.Text = "Invalid config format."
        return false
    end

    local restored = {}
    local accepted, ignored = 0, 0
    local function profileNumber(value)
        if type(value) ~= "number" and type(value) ~= "string" then return nil end
        return tonumber(value)
    end
    local function importSetting(pageName, profileIndex, key, value)
        if not validConfigSetting(pageName, profileIndex, key, value) then
            ignored = ignored + 1
            return
        end
        restored[pageName] = restored[pageName] or {}
        local pageProfiles = restored[pageName]
        pageProfiles[profileIndex] = pageProfiles[profileIndex] or {}
        pageProfiles[profileIndex][key] = value
        accepted = accepted + 1
    end

    if config.version == 1 then
        if type(config.settings) ~= "table" then configMessage.Text = "Invalid config settings."; return false end
        local count = 0
        for index in pairs(config.settings) do
            if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > #config.settings then
                configMessage.Text = "Invalid config settings."
                return false
            end
            count = count + 1
        end
        if count ~= #config.settings then configMessage.Text = "Incomplete config settings."; return false end
        for _, entry in ipairs(config.settings) do
            if type(entry) ~= "table" then configMessage.Text = "Invalid config entry."; return false end
            importSetting(entry.page, profileNumber(entry.profile), entry.key, entry.value)
        end
    else
        if type(config.profiles) ~= "table" then configMessage.Text = "Invalid config profiles."; return false end
        for pageName, profiles in pairs(config.profiles) do
            if type(pageName) ~= "string" or type(profiles) ~= "table" then
                configMessage.Text = "Invalid config profiles."
                return false
            end
            for index, values in pairs(profiles) do
                local profileIndex = profileNumber(index)
                if not profileIndex or type(values) ~= "table" then
                    configMessage.Text = "Invalid config profile."
                    return false
                end
                for key, value in pairs(values) do importSetting(pageName, profileIndex, key, value) end
            end
        end
    end
    if accepted == 0 and ignored > 0 then
        configMessage.Text = "No compatible settings in config."
        return false
    end

    local keyOK, newKey = pcall(function() return Enum.KeyCode[config.menuKey] end)
    if keyOK and newKey and newKey ~= Enum.KeyCode.Unknown and newKey ~= Enum.KeyCode.Escape then
        menuKey = newKey
    end
    bindText.Text = "Key: " .. menuKey.Name
    waitingForKey = false
    savedProfiles = restored
    state.miscConfigSlot = slot
    if type(config.accent) == "number" and config.accent % 1 == 0 and palette[config.accent] then setAccent(config.accent) end
    local refreshErrors = 0
    for _, records in pairs(controlsByPage) do
        for _, record in ipairs(records) do
            if record.refresh then
                local refreshed = pcall(record.refresh)
                if not refreshed then refreshErrors = refreshErrors + 1 end
            end
        end
    end
    if refreshErrors > 0 then
        configMessage.Text = string.format("Loaded with %d control errors.", refreshErrors)
    elseif ignored > 0 then
        configMessage.Text = string.format("%s (%d settings skipped)", successMessage, ignored)
    else
        configMessage.Text = successMessage
    end
    return true
end
local function loadConfig()
    local slot = state.miscConfigSlot
    local encoded = memorySlots[slot]
    if not encoded and type(readfile) == "function" then
        local ok, data = pcall(readfile, configPath(slot))
        if ok and type(data) == "string" then encoded = data end
    end
    if not encoded then
        configMessage.Text = "This slot is empty."
        return
    end
    local ok = pcall(applyConfig, encoded, "Loaded " .. slot)
    if not ok then configMessage.Text = "Could not load config." end
end

local function configButton(label, y, callback, x, width)
    width = width or 280
    local object = button(configs, x or 13, y, width, 25, theme.control)
    stroke(object)
    local caption = text(object, label, 0, 0, width, 25, 11, theme.text, true)
    caption.TextXAlignment = Enum.TextXAlignment.Center
    connect(object.Activated, callback)
    connect(object.MouseEnter, function() animate(object, {BackgroundColor3 = activeColor}) end)
    connect(object.MouseLeave, function() animate(object, {BackgroundColor3 = theme.control}) end)
end
configButton("Load", 74, loadConfig)
configButton("Save", 103, saveConfig)

do
    local prefix = "MOMENTUM:"
    local maxCodeLength = 524288
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local decodeValues = {}
    for index = 1, #alphabet do
        decodeValues[alphabet:sub(index, index)] = index - 1
    end

    local function encodeBase64(value)
        local chunks = {}
        for index = 1, #value, 3 do
            local a, b, c = string.byte(value, index, index + 2)
            local first = math.floor(a / 4)
            local second = (a % 4) * 16 + math.floor((b or 0) / 16)
            local third = ((b or 0) % 16) * 4 + math.floor((c or 0) / 64)
            local fourth = (c or 0) % 64
            chunks[#chunks + 1] = alphabet:sub(first + 1, first + 1)
                .. alphabet:sub(second + 1, second + 1)
                .. (b and alphabet:sub(third + 1, third + 1) or "=")
                .. (c and alphabet:sub(fourth + 1, fourth + 1) or "=")
        end
        return table.concat(chunks)
    end

    local function decodeBase64(value)
        if #value == 0 or #value % 4 ~= 0 then return nil end
        local chunks = {}
        for index = 1, #value, 4 do
            local ca, cb, cc, cd = value:sub(index, index), value:sub(index + 1, index + 1),
                value:sub(index + 2, index + 2), value:sub(index + 3, index + 3)
            local a, b, c, d = decodeValues[ca], decodeValues[cb], decodeValues[cc], decodeValues[cd]
            if a == nil or b == nil then return nil end
            local first = a * 4 + math.floor(b / 16)
            if cc == "=" then
                if cd ~= "=" or index + 3 ~= #value or b % 16 ~= 0 then return nil end
                chunks[#chunks + 1] = string.char(first)
            elseif c ~= nil then
                local second = (b % 16) * 16 + math.floor(c / 4)
                if cd == "=" then
                    if index + 3 ~= #value or c % 4 ~= 0 then return nil end
                    chunks[#chunks + 1] = string.char(first, second)
                elseif d ~= nil then
                    chunks[#chunks + 1] = string.char(first, second, (c % 4) * 64 + d)
                else return nil end
            else return nil end
        end
        return table.concat(chunks)
    end

    local shareInput = new("TextBox", configs, {
        Name = "SharedConfigInput",
        Position = UDim2.fromOffset(13, 162),
        Size = UDim2.fromOffset(280, 25),
        BackgroundColor3 = theme.control,
        BorderSizePixel = 0,
        Text = "",
        PlaceholderText = "Paste MOMENTUM:... and press Enter",
        PlaceholderColor3 = theme.muted,
        TextColor3 = theme.text,
        TextSize = 11,
        Font = Enum.Font.GothamMedium,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        MultiLine = false,
        ClipsDescendants = true,
    })
    corner(shareInput, 6)
    stroke(shareInput)
    new("UIPadding", shareInput, {PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)})

    configButton("Copy config", 132, function()
        local ok, encoded = pcall(function() return Http:JSONEncode(snapshot(true)) end)
        if not ok then
            configMessage.Text = "Could not encode config."
            return
        end
        local code = prefix .. encodeBase64(encoded)
        if #code > maxCodeLength then
            configMessage.Text = "Shared config is too large."
            return
        end
        if copyToClipboard(code) then
            configMessage.Text = "Config copied!"
        else
            shareInput.Text = code
            configMessage.Text = "Clipboard unavailable. Copy from input."
        end
    end, 13, 136)

    local importing = false
    local function importShared(code)
        if importing or unloading then return false end
        if type(code) ~= "string" or #code > maxCodeLength then
            configMessage.Text = "Shared config is too large."
            return false
        end
        code = code:match("^%s*(.-)%s*$"):gsub("^`+", ""):gsub("`+$", "")
        code = code:gsub("%s+", "")
        if code:sub(1, #prefix) ~= prefix then
            configMessage.Text = "Expected a MOMENTUM: config code."
            return false
        end
        local decoded = decodeBase64(code:sub(#prefix + 1))
        if not decoded then
            configMessage.Text = "Invalid or incomplete config code."
            return false
        end
        importing = true
        local ok, loaded = pcall(applyConfig, decoded, "Shared config loaded!")
        importing = false
        if not ok then configMessage.Text = "Could not load config."; return false end
        if loaded then shareInput.Text = "" end
        return loaded == true
    end

    configButton("Paste / load", 132, function()
        if shareInput.Text:match("%S") then
            importShared(shareInput.Text)
            return
        end
        local code = readClipboard()
        if code and code:match("%S") then
            importShared(code)
        else
            configMessage.Text = "Paste a code, then press Enter."
            shareInput:CaptureFocus()
        end
    end, 157, 136)

    connect(shareInput.FocusLost, function(enterPressed)
        if enterPressed and shareInput.Text:match("%S") then importShared(shareInput.Text) end
    end)
end


local skins = page("Skins")
local selection = card(skins, "Skin selection", "palette", 0)
local appearance = card(skins, "Appearance", "settings", 320)

dropdown(selection, "skinPreset", "Skin", 50, {"Default", "Carbon", "Ivory", "Graphite", "Arctic"}, "Default")
dropdown(selection, "skinVariant", "Variant", 109, {"Standard", "Matte", "Gloss", "Metallic"}, "Standard")
toggle(selection, "skinPreview", "Preview enabled", 177, true)

slider(appearance, "skinWear", "Wear preview", 50, 0, 100, 10)
slider(appearance, "skinPattern", "Pattern", 105, 0, 100, 50)
dropdown(appearance, "skinFinish", "Finish", 160, {"Original", "White", "Black", "Silver"}, "Original")

local navigation = frame(window, 0, 439, 838, 67, headerColor, 10)
frame(navigation, 0, 0, 838, 1, theme.accent)
local tabs = {}
local indicator = frame(navigation, 213, 58, 30, 2, theme.accent, 1)
indicator.ZIndex = 5

-- Seasonal decoration, confined to the menu.
do
    local random = Random.new()
    local snowLayer = new("Frame", window, {
        Name = "Snowfall",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, 60),
        Size = UDim2.fromOffset(838, 379),
        ClipsDescendants = true,
        Active = false,
        ZIndex = 3,
    })

    local flakes = {}
    local function resetFlake(flake, initial)
        flake.X = random:NextNumber(2, 836)
        flake.Y = initial and random:NextNumber(0, 379) or -5
        flake.Speed = random:NextNumber(13, 30)
        flake.Phase = random:NextNumber(0, math.pi * 2)
        flake.Drift = random:NextNumber(4, 12)
        flake.Object.Position = UDim2.fromOffset(flake.X, flake.Y)
    end

    for index = 1, 32 do
        local size = random:NextInteger(2, 4)
        local dot = new("Frame", snowLayer, {
            BackgroundColor3 = Color3.new(1, 1, 1),
            BackgroundTransparency = random:NextNumber(0.02, 0.15),
            BorderSizePixel = 0,
            Size = UDim2.fromOffset(size, size),
            Active = false,
            ZIndex = 3,
        })
        corner(dot, size)
        local flake = {Object = dot}
        resetFlake(flake, true)
        flakes[index] = flake
    end

    local drifts = new("Frame", navigation, {
        Name = "SnowDrifts",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, 32),
        Size = UDim2.fromOffset(838, 35),
        ClipsDescendants = true,
        Active = false,
        ZIndex = 3,
    })

    -- Sculpt the banks from overlapping soft ridges and a continuous
    -- irregular silhouette. The banks taper out before the tab buttons.
    local function hill(x, center, width, height)
        return height * math.exp(-((x - center) / width) ^ 2)
    end

    local function snowBank(rightSide)
        local width = 174
        local stride = 2
        for distance = 0, width - stride, stride do
            local x = distance + stride * 0.5
            local taper = math.clamp((width - x) / 42, 0, 1)
            local height
            if rightSide then
                height = 3 + hill(x, 12, 24, 23)
                    + hill(x, 52, 21, 12) + hill(x, 91, 28, 8)
            else
                height = 3 + hill(x, 15, 30, 20)
                    + hill(x, 54, 18, 13) + hill(x, 106, 28, 7)
            end
            local irregularity = math.sin(x * 0.17) * 0.7
                + math.sin(x * 0.41 + (rightSide and 2 or 0)) * 0.45
            height = math.clamp((height + irregularity) * taper, 0, 35)
            if height > 0.5 then
                local left = rightSide and 838 - distance - stride or distance
                local column = new("Frame", drifts, {
                    BackgroundColor3 = Color3.new(1, 1, 1),
                    BorderSizePixel = 0,
                    Position = UDim2.fromOffset(left, 35 - height),
                    Size = UDim2.fromOffset(stride, height),
                    Active = false,
                    ZIndex = 3,
                })
                local shade = math.floor(5 * (1 + math.sin(x * 0.075)))
                new("UIGradient", column, {
                    Rotation = 90,
                    Color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
                        ColorSequenceKeypoint.new(0.35, Color3.fromRGB(250, 252, 255)),
                        ColorSequenceKeypoint.new(0.78, Color3.fromRGB(235 - shade, 241 - shade, 247 - shade)),
                        ColorSequenceKeypoint.new(1, Color3.fromRGB(211 - shade, 222 - shade, 232 - shade)),
                    }),
                })
            end
        end
    end

    snowBank(false)
    snowBank(true)

    local elapsed = 0
    connect(RunService.RenderStepped, function(deltaTime)
        local showSnow = window.Visible and motionEnabled and not unloading
        snowLayer.Visible = showSnow
        if not showSnow then return end
        local step = math.min(deltaTime, 0.05)
        elapsed = elapsed + step
        for _, flake in ipairs(flakes) do
            flake.Y = flake.Y + flake.Speed * step
            if flake.Y > 381 then resetFlake(flake, false) end
            local x = flake.X + math.sin(elapsed * 0.8 + flake.Phase) * flake.Drift
            flake.Object.Position = UDim2.fromOffset(x, flake.Y)
        end
    end)
end
local function selectTab(name)
    local previousPage = currentPage
    if waitingForKey and name ~= "Misc" then
        waitingForKey = false
        bindText.Text = "Key: " .. menuKey.Name
        animate(bindButton, {BackgroundColor3 = theme.control})
    end
    currentPage = name
    for index, item in ipairs(sideItems) do item.button.Visible = index <= 3 or name == "Visuals" end
    local cards = pageCards[name]
    profileBar.Visible = name ~= "Misc" and name ~= "Movement" and name ~= "Visuals" and name ~= "World"
    local profileNames = name == "Skins" and skinCategories
        or name == "Combat" and combatCategories
        or (name == "Misc" or name == "World") and {"General"}
        or {"General", "Profile 01", "Profile 02", "Custom"}
    local profileWidth = math.floor(628 / #profileNames)
    selectedProfile = math.min(profileIndexes[name] or 1, #profileNames)
    for index, profile in ipairs(profiles) do
        profile.button.Visible = index <= #profileNames
        profile.divider.Visible = index < #profileNames
        profile.label.Text = profileNames[index] or ""
        profile.button.Position = UDim2.fromOffset(4 + (index - 1) * profileWidth, 3)
        profile.button.Size = UDim2.fromOffset(profileWidth - 4, 26)
        profile.label.Size = UDim2.fromOffset(profileWidth - 4, 26)
        profile.divider.Position = UDim2.fromOffset(index * profileWidth, 8)
        profile.label.TextColor3 = index == selectedProfile and theme.text or theme.muted
        profile.button.BackgroundColor3 = index == selectedProfile and activeColor or theme.control
    end
    if name == "Misc" then
        sideItems[1].title.Text = "Main"
        sideItems[1].subtitle.Text = "Menu preferences"
        sideItems[2].button.Visible = false
        sideItems[3].button.Visible = false
    elseif name == "Skins" then
        sideItems[1].title.Text = "Weapon Skins"
        sideItems[1].subtitle.Text = "Cosmetic settings"
        sideItems[2].button.Visible = false
        sideItems[3].button.Visible = false
    elseif name == "Visuals" then
        sideItems[1].title.Text = "ESP"
        sideItems[1].subtitle.Text = "Overlay elements"
        sideItems[2].title.Text = "Chams"
        sideItems[2].subtitle.Text = "Model appearance"
        sideItems[3].title.Text = "Crosshair"
        sideItems[3].subtitle.Text = "Sniper scope and reticle"
        sideItems[3].button.Visible = true
        sideItems[4].title.Text = "Feedback"
        sideItems[4].subtitle.Text = "Tracers and hit effects"
        sideItems[4].button.Visible = true
        sideItems[5].title.Text = "Viewmodel"
        sideItems[5].subtitle.Text = "Weapon and arms"
        sideItems[5].button.Visible = true
        sideItems[6].title.Text = "Grenades"
        sideItems[6].subtitle.Text = "Trajectory and zones"
        sideItems[6].button.Visible = true
    elseif name == "Combat" then
        sideItems[1].title.Text = "Legitbot"
        sideItems[1].subtitle.Text = "Helps your aim"
        sideItems[2].title.Text = "RCS"
        sideItems[2].subtitle.Text = "Controls your recoil"
        sideItems[3].title.Text = "Aimbot"
        sideItems[3].subtitle.Text = "Continuous target lock"
        sideItems[3].button.Visible = true
    elseif name == "World" then
        sideItems[1].title.Text = "Wet surface"
        sideItems[1].subtitle.Text = "Rain-slick map surfaces"
        for index = 2, #sideItems do sideItems[index].button.Visible = false end
    elseif name == "Movement" then
        sideItems[1].title.Text = "Quickstop"
        sideItems[1].subtitle.Text = "Enemy visibility braking"
        sideItems[2].button.Visible = false
        sideItems[3].button.Visible = false
    else
        for index, item in ipairs(sideItems) do
            local module = cards[index]
            item.button.Visible = module ~= nil
            if module then
                item.title.Text = module.Name
                item.subtitle.Text = "Module options"
            end
        end
    end
    chooseSection(1)
    switchProfile(selectedProfile)
    if activeDropdown then
        activeDropdown:Destroy()
        activeDropdown = nil
    end
    for label, item in pairs(tabs) do
        local selected = label == name
        local content = pages[label]
        content.Visible = selected
        animate(item.button, {BackgroundTransparency = selected and 0 or 1}, 0.2)
        animate(item.icon, {ImageColor3 = selected and theme.accent or theme.muted}, 0.2)
        animate(item.text, {TextColor3 = selected and theme.text or theme.muted}, 0.2)
        if selected then
            animate(indicator, {Position = UDim2.fromOffset(item.button.Position.X.Offset + 22, 58)}, 0.25)
            if previousPage ~= name then
                local contentY = profileBar.Visible and 113 or 71
                content.Position = UDim2.fromOffset(193, contentY + 6)
                animate(content, {Position = UDim2.fromOffset(193, contentY)}, 0.2)
            end
        end
    end
end

for index, entry in ipairs({
    {"Combat", "crosshair"}, {"Movement", "move"}, {"Visuals", "eye"},
    {"World", "globe"}, {"Misc", "settings"}, {"Skins", "palette"},
}) do
    local name, glyph = entry[1], entry[2]
    local tab = button(navigation, 191 + (index - 1) * 76, 7, 74, 53, activeColor)
    local image = icon(tab, glyph, 26, 6, 22)
    local label = text(tab, name, 0, 30, 74, 18, 11, theme.muted, true)
    label.TextXAlignment = Enum.TextXAlignment.Center
    tab.BackgroundTransparency = 1
    tabs[name] = {button = tab, icon = image, text = label}
    connect(tab.MouseEnter, function()
        if currentPage ~= name then animate(tab, {BackgroundTransparency = 0.55}, 0.13) end
    end)
    connect(tab.MouseLeave, function()
        if currentPage ~= name then animate(tab, {BackgroundTransparency = 1}, 0.13) end
    end)
    connect(tab.Activated, function() selectTab(name) end)
end

local dragStart, original, dragInput
local watermarkDragStart, watermarkDragOriginal, watermarkDragInput
connect(header.InputBegan, function(input)
    if unloading or not menuOpen then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        local invite = header:FindFirstChild("DiscordInvite")
        if invite then
            local position, size = invite.AbsolutePosition, invite.AbsoluteSize
            local point = input.Position
            if point.X >= position.X and point.X <= position.X + size.X
                and point.Y >= position.Y and point.Y <= position.Y + size.Y then return end
        end
        targetPosition = window.Position
        dragStart, original, dragInput = input.Position, targetPosition, input
    end
end)
connect(watermark.InputBegan, function(input)
    if unloading or not watermarkRequested then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        watermarkTargetPosition = watermark.Position
        watermarkDragStart, watermarkDragOriginal, watermarkDragInput = input.Position, watermarkTargetPosition, input
    end
end)
connect(Input.InputChanged, function(input)
    if watermarkDragStart and watermarkRequested and not unloading
        and (input.UserInputType == Enum.UserInputType.MouseMovement or input == watermarkDragInput) then
        local delta = input.Position - watermarkDragStart
        watermarkTargetPosition = clampWatermarkPosition(UDim2.new(
            watermarkDragOriginal.X.Scale, watermarkDragOriginal.X.Offset + delta.X,
            watermarkDragOriginal.Y.Scale, watermarkDragOriginal.Y.Offset + delta.Y))
    end
    if dragStart and menuOpen and not unloading and (input.UserInputType == Enum.UserInputType.MouseMovement or input == dragInput) then
        local delta = input.Position - dragStart
        targetPosition = UDim2.new(original.X.Scale, original.X.Offset + delta.X,
            original.Y.Scale, original.Y.Offset + delta.Y)
    end
end)
connect(Input.InputEnded, function(input)
    if input == dragInput then dragStart, dragInput = nil, nil end
    if input == watermarkDragInput then watermarkDragStart, watermarkDragInput = nil, nil end
end)
local function easePosition(object, destination, deltaTime)
    local current = object.Position
    if current == destination then return end
    if not motionEnabled then
        object.Position = destination
        return
    end
    local deltaX = math.abs(current.X.Offset - destination.X.Offset)
    local deltaY = math.abs(current.Y.Offset - destination.Y.Offset)
    local scaleDifference = math.abs(current.X.Scale - destination.X.Scale)
        + math.abs(current.Y.Scale - destination.Y.Scale)
    if deltaX < 0.5 and deltaY < 0.5 and scaleDifference < 0.0001 then
        object.Position = destination
    else
        local factor = 1 - math.exp(-17 * math.min(deltaTime, 0.1))
        local nextPosition = current:Lerp(destination, factor)
        object.Position = nextPosition == current and destination or nextPosition
    end
end
connect(RunService.RenderStepped, function(deltaTime)
    easePosition(window, targetPosition, deltaTime)
    easePosition(watermark, watermarkTargetPosition, deltaTime)
end)

connect(Input.InputBegan, function(input, processed)
    if launching or unloading then return end
    if waitingForKey and input.UserInputType == Enum.UserInputType.Keyboard then
        waitingForKey = false
        if input.KeyCode ~= Enum.KeyCode.Escape and input.KeyCode ~= Enum.KeyCode.Unknown then
            menuKey = input.KeyCode
        end
        bindText.Text = "Key: " .. menuKey.Name
        animate(bindButton, {BackgroundColor3 = theme.control})
        return
    end
    if not processed and not Input:GetFocusedTextBox() and input.KeyCode == menuKey then
        if activeDropdown then
            activeDropdown:Destroy()
            activeDropdown = nil
        end
        dragStart, dragInput = nil, nil
        transitionWindow(not menuOpen)
    end
end)
gui.Destroying:Connect(function()
    unloading = true
    launching = false
    transitionVersion = transitionVersion + 1
    if visibilityTween then visibilityTween:Cancel() end
    if splashTween then splashTween:Cancel() end
    if watermarkTween then watermarkTween:Cancel() end
    for _, connection in ipairs(connections) do connection:Disconnect() end
    table.clear(connections)
    quickstopController.Destroy()
    visualControllers.Destroy()
    aimVisualization.Destroy()
    continuousAim.Destroy()
    aimController.Destroy()
    recoilController.Destroy()
    table.clear(savedProfiles)
    table.clear(settingsByKey)
    table.clear(controlsByPage)
    table.clear(pageCards)
    table.clear(pages)
    table.clear(profileIndexes)
    table.clear(memorySlots)
    table.clear(tabs)
    activeDropdown = nil
    if lifecycleToast.UnloadRequested and state.miscNotifications then
        lifecycleToast.Show("Momentum unloaded successfully")
    end
end)

selectTab("Combat")
task.delay(3, function()
    if not gui.Parent or unloading then return end
    splashTween:Cancel()
    splashTween = nil
    local fade = Tween:Create(splash,
        TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {GroupTransparency = 1})
    fade.Completed:Once(function()
        if not gui.Parent or unloading then return end
        splash:Destroy()
        launching = false
        setWatermarkVisible(state.miscWatermark)
        transitionWindow(true)
        if state.miscNotifications then
            local elapsed = math.round((os.clock() - lifecycleToast.Started) * 1000)
            lifecycleToast.Show(string.format("Momentum loaded successfully within %d ms", elapsed))
        end
    end)
    fade:Play()
end)
