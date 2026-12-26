-- Both identifiers are accepted so teleports within Kontra do not silently stop startup.
if game.PlaceId ~= 87204735676240 and game.GameId ~= 10764885410 then
    warn("[Kontra] Unsupported place " .. tostring(game.PlaceId) .. " (universe " .. tostring(game.GameId) .. ")")
    return
end

local Stage = "client initialization"
local StartupMessages = {}
local function Log(message)
    message = tostring(message)
    table.insert(StartupMessages, message)
    warn("[Kontra] " .. message)
    pcall(function()
        if type(isfolder) ~= "function" or type(makefolder) ~= "function" or type(writefile) ~= "function" then return end
        if not isfolder("Shark.Hook") then makefolder("Shark.Hook") end
        writefile("Shark.Hook/kontra-startup.log", table.concat(StartupMessages, "\n\n"))
    end)
end

local function StartKontra()
    local Players = game:GetService("Players")
    local deadline = os.clock() + 20
    repeat
        if game:IsLoaded() and Players.LocalPlayer then break end
        task.wait(0.1)
    until os.clock() >= deadline
    assert(game:IsLoaded() and Players.LocalPlayer, "Roblox client initialization timed out")

    -- The original source uses this directory to exchange its local diagnostic data.
    pcall(function()
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder("Shark.Hook") then
            makefolder("Shark.Hook")
        end
    end)

    Stage = "GUI library download"
local function HttpGet(Url)
    local Ok, Body = pcall(function()
        return game:HttpGet(Url)
    end)
    if Ok and type(Body) == "string" and #Body > 0 then
        return Body
    end
    local Request = (syn and syn.request) or (fluxus and fluxus.request) or http_request or request or (http and http.request)
    if Request then
        local Sent, Response = pcall(Request, {Url = Url, Method = "GET"})
        if Sent and type(Response) == "table" and type(Response.Body) == "string" and #Response.Body > 0 then
            return Response.Body
        end
    end
    error("AstatineXploits: could not download " .. Url .. " (" .. tostring(Body) .. ")", 0)
end

local LibrarySource = HttpGet("https://raw.githubusercontent.com/amogamog70-afk/AstatineXploits/" .. tostring(getgenv().AstatineRevision or "main") .. "/Library.lua" .. ((getgenv().AstatineRevision or "main") == "main" and ("?t=" .. tostring(os.time())) or ""))
Stage = "GUI library compilation"
local LibraryChunk, CompileError = loadstring(LibrarySource, "=AstatineLibrary")
if not LibraryChunk then
    error("AstatineXploits: library failed to compile: " .. tostring(CompileError), 0)
end
Stage = "GUI library initialization"
local Library = LibraryChunk()
-- defaults and the autoload config wait until the whole menu is built (see the end of this file)
Library.HoldAutoload = true
-- A damaged configuration must not interrupt menu initialization.
local OriginalLoadConfig = Library.LoadConfig
if type(OriginalLoadConfig) == "function" then
    Library.LoadConfig = function(self, content)
        local ok, success, problem = pcall(OriginalLoadConfig, self, content)
        if not ok then
            Log("Config load failed: " .. tostring(success))
            return false, tostring(success)
        end
        if not success then Log("Config load failed: " .. tostring(problem or "invalid setting; check executor console")) end
        return success, problem
    end
end


Stage = "GUI window"
local Window = Library:Window({
    Name = "Kontra",
    SubName = "Kontra",
    Size = UDim2.new(0, 780, 0, 620)
})

Stage = "GUI tabs"
local Pages = {}
for _, Tab in ipairs({
    {"Combat", "legit"},
    {"Movement", "movement"},
    {"Player", "player"},
    {"ESP", "esp"},
    {"Chams", "chams"},
    {"Visuals", "visuals"},
    {"World", "world"},
    {"Skin Changer", "skins"},
    {"Spoofer", "spoofer"},
    {"Misc", "misc"}
}) do
    Pages[Tab[1]] = Window:Page({
        Name = Tab[1],
        Icon = Library:Asset("icon-" .. Tab[2] .. ".png", "")
    })
end



-- GUI compatibility for the original Shark.Hook controls.
local NativeButton = Library.Button
local NativeNotification = Library.Notification
local function MakeButtonRow(section)
    local row = {Buttons = {}}
    function row:Add(name, callback)
        local button = NativeButton(section, {Name = name, Callback = callback})
        table.insert(self.Buttons, button)
        return self, button
    end
    function row:SetVisibility(visible)
        for _, button in ipairs(self.Buttons) do button:SetVisibility(visible) end
    end
    return row
end

local function Attach(name, callback)
    local ok, result = xpcall(callback, debug.traceback)
    if ok then return result end
    Log("Module " .. name .. ": " .. tostring(result))
    return nil
end

Library.Button = function(self, params)
    if params == nil then return MakeButtonRow(self) end
    return NativeButton(self, params)
end
Library.Notification = function(self, params, duration, color)
    if type(params) == "string" then
        return NativeNotification(self, {Name = "Kontra", Description = params, Duration = duration or 3, Color = color})
    end
    return NativeNotification(self, params)
end

Stage = "GUI overlays"
local KeybindList = Window:KeybindList({Name = "Keybinds"})
local Watermark = Window:Watermark({Name = "Momentum", SubName = "Kontra"})

local SharkHookSkip = getgenv().SharkHookSkip or {}
local function SkipGate(name, attach)
    if not SharkHookSkip[name] then return attach end
    return function(Context)
        if type(Context) == "table" and Context.Page then
            pcall(function() Context.Page:Section({Name = name .. " off (safe start)", Side = 1}) end)
        end
        local stub = {Alive = false, Errors = 0, Settings = {Enabled = false}, TargetCount = 0, Visible = 0}
        function stub:Destroy() end
        function stub:Set() end
        return stub
    end
end
local Scene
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
    local V={Points={},Target={},Scratch={},Corners={},Bounces={},BounceTargets={},Active=false,Frames=0}
    function V:Clear()
        self.Active=false;self.Kind=nil;self.Ground=nil;self.Normal=nil
        table.clear(self.Points);table.clear(self.Target);table.clear(self.Bounces);table.clear(self.BounceTargets)
    end
    function V:Set(points,kind,bounces,ground,normal,corners,look)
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
        table.clear(self.BounceTargets)
        for i,p in ipairs(bounces)do self.BounceTargets[i]=p;if reset or not self.Bounces[i]then self.Bounces[i]=p end end
        for i=#self.Bounces,#bounces+1,-1 do self.Bounces[i]=nil end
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
        for i,p in ipairs(self.BounceTargets)do self.Bounces[i]=self.Bounces[i]:Lerp(p,alpha)end
        local ground=self.TargetGround
        self.Ground=ground and (self.Ground and (ground-self.Ground).Magnitude<8 and self.Ground:Lerp(ground,alpha)or ground)or nil
        local normal=self.TargetNormal
        if normal then
            local value=self.Normal and self.Normal:Lerp(normal,alpha)or normal
            self.Normal=value.Magnitude>.001 and value.Unit or normal
        else self.Normal=nil end
        self.Frames+=1
        return self.Points,self.Bounces,self.Ground,self.Normal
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
    local Library = Context.Library
    local Players = game:GetService("Players")
    local Run = Context.RunService or game:GetService("RunService")
    local world=Context.World or workspace
    local UIS = Context.UserInputService or game:GetService("UserInputService")
    local clock=Context.Clock or os.clock
    local RS = game:GetService("ReplicatedStorage")
    local LocalPlayer = Players.LocalPlayer
    local G = {Alive = true, Errors = 0, Settings = {
        Trajectory = false, TrajectoryRadius = true, LineThickness = 3, GrenadeColor = true, BouncePoints = true,
        LineColor = Color3.fromRGB(90, 200, 255), DotColor = Color3.fromRGB(255, 255, 255),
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
    local MeshFile = "Shark.Hook/grenade-meshes.json"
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
    holder.Name = "SharkGrenades"
    holder.Parent = Library.Holder.Instance
    local terrain = world.Terrain
    local function adorn(class, props)
        local a = Instance.new(class)
        a.Adornee, a.AlwaysOnTop, a.Visible = terrain, true, false
        for k, v in pairs(props) do a[k] = v end
        a.Parent = holder
        return a
    end
    local lines, shownLines = {}, 0
    local function line(index)
        local l = lines[index]
        if not l then l = adorn("LineHandleAdornment", {ZIndex = 5, Transparency = 0.05}); lines[index] = l end
        return l
    end
    local landing = {
        Ring = adorn("CylinderHandleAdornment", {Height = 0.05, Transparency = 0.1, ZIndex = 4}),
        Disc = adorn("CylinderHandleAdornment", {Height = 0.02, Transparency = 0.82, ZIndex = 3}),
        Dot = adorn("SphereHandleAdornment", {Radius = 0.22, Transparency = 0, ZIndex = 6}),
    }
    -- Bounce points: small dots where the grenade hits a surface, so the path reads at a glance.
    local dots, shownDots = {}, 0
    local function dot(index)
        local d = dots[index]
        if not d then d = adorn("SphereHandleAdornment", {Radius = 0.16, Transparency = 0, ZIndex = 6}); dots[index] = d end
        return d
    end
    local function hidePath()
        for i = 1, shownLines do lines[i].Visible = false end
        for i = 1, shownDots do dots[i].Visible = false end
        shownLines, shownDots = 0, 0
        for _,key in ipairs({"Ring","Disc","Dot"})do landing[key].Visible=false end
    end
    local function ring(set, position, normal, radius, color)
        local cf = CFrame.lookAlong(position + normal * 0.06, normal)
        set.Ring.CFrame, set.Ring.Radius, set.Ring.InnerRadius, set.Ring.Color3 = cf, radius, math.max(0, radius - 0.18), color
        set.Disc.CFrame, set.Disc.Radius, set.Disc.Color3 = cf, radius, color
        set.Ring.Visible, set.Disc.Visible = true, true
    end
    local function drawPath(points, kind, bounces, ground, groundNormal)
        local s = G.Settings
        local info = Types[kind] or Types.Grenade
        local to = info.Color
        local color = s.GrenadeColor and to or s.LineColor
        local used = 0
        for i = 1, #points - 1 do
            local a, b = points[i], points[i + 1]
            local length = (b - a).Magnitude
            if length > 1e-3 then
                used += 1
                local l = line(used)
                l.CFrame, l.Length, l.Thickness, l.Color3 = CFrame.lookAt(a, b), length, s.LineThickness, color
                l.Visible = true
            end
        end
        for i = used + 1, shownLines do lines[i].Visible = false end
        shownLines = used
        local bounceColor = s.GrenadeColor and to:Lerp(Color3.new(1, 1, 1), 0.55) or s.DotColor
        if not s.BouncePoints then bounces = {} end
        for i, position in ipairs(bounces) do
            local d = dot(i)
            d.CFrame, d.Color3, d.Visible = CFrame.new(position), bounceColor, true
        end
        for i = #bounces + 1, shownDots do dots[i].Visible = false end
        shownDots = #bounces
        local finish = points[#points]
        landing.Dot.CFrame, landing.Dot.Color3, landing.Dot.Visible = CFrame.new(finish), to, true
        -- Temporal smoothing is shared with the path, so marker and line cannot use different cadences.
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
        local card = {Gui = gui, Icon = icon, Text = text, Track = track, Bar = bar, Zone = zone}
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
    local connections = {}
    local function connectAll(list) for _, c in ipairs(list) do connections[#connections + 1] = c end end
    -- world.Debris is missing in the lobby: attach whenever it exists, never block the menu waiting for it.
    local function attachDebris(debris)
        connectAll(watch(debris:FindFirstChild("Grenades"), function(model)
            if not model:IsA("Model") then return end
            task.wait() -- parts arrive with the model
            if not G.Alive or not model.Parent then return end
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
        end))
        -- Areas: each Debris.Smoke / Debris.Inferno folder is one cloud / fire made of parts. The grenade that made
        -- it (nearest) is marked as gone off, and an unknown mesh learns its type (smoke / incendiary).
        local function areaWatcher(kind)
            return function(folder)
                if not folder:IsA("Folder") then return end
                local born = os.clock()
                task.wait(0.1)
                if not G.Alive or not folder.Parent then return end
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
        connectAll(watch(debris:FindFirstChild("Smoke"), areaWatcher("Smoke"), function(f) areas[f] = nil; removeCard(f) end))
        connectAll(watch(debris:FindFirstChild("Inferno"), areaWatcher("Molotov"), function(f) areas[f] = nil; removeCard(f) end))
    end
    if world:FindFirstChild("Debris") then
        task.spawn(attachDebris, world.Debris)
    else
        local waiting
        waiting = world.ChildAdded:Connect(function(child)
            if child.Name ~= "Debris" then return end
            waiting:Disconnect()
            task.defer(attachDebris, child)
        end)
        connections[#connections + 1] = waiting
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
            if not camera then hidePath();return end
            local eye = camera.CFrame
            G.Frames+=1
            if s.Trajectory then updateInputs(dt, eye.Position)end
            local now = clock()
            if s.Trajectory then
                local kind = heldGrenade()
                local liveStart
                if kind and predictionBudget:Due(now,kind,eye,strength,eyeVelocity)then
                    local started=os.clock()
                    local points,landed,bounces,ground,groundNormal,corners=predict(kind,eye)
                    trajectoryView:Set(points,kind,bounces,ground,groundNormal,corners,eye.LookVector)
                    liveStart=points[1]
                    G.LastPrediction = {Kind = kind, Finish = points[#points], Landed = landed, At = now, Strength = strength}
                    G.Predictions+=1;G.LastPredictionMs=(os.clock()-started)*1000;G.MaxPredictionMs=math.max(G.MaxPredictionMs,G.LastPredictionMs)
                    predictionBudget:Commit(now,kind,eye,strength,eyeVelocity)
                elseif not kind then hidePath();predictionBudget:Reset();trajectoryView:Clear()end
                if kind and trajectoryView.Active then
                    if not liveStart then liveStart=throwStart(eye)end
                    local points,bounces,ground,normal=trajectoryView:Step(dt,liveStart)
                    drawPath(points,kind,bounces,ground,normal)
                    G.DrawPoints=#points;G.DrawFrames=trajectoryView.Frames
                end
            elseif shownLines > 0 or landing.Dot.Visible then hidePath();trajectoryView:Clear()end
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
        local active=self.Alive and (self.Settings.Trajectory or self.Settings.ESP or self.Settings.Areas)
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
        if (key=="ESP"or key=="Areas")and value then prepareIcons()end
        if key == "Trajectory" then
            predictionBudget:Reset();trajectoryView:Clear();lastEye,lastEyeAt,lastVelocitySource=nil,nil,nil
            eyeVelocity=Vector3.zero
            if not value then hidePath()end
        end
        self:Schedule()
    end
    local page = Context.Page
    local path = page:Section({Name = "Trajectory", Side = 1})
    local trajectory = path:Toggle({Name = "Trajectory", Flag = "Grenades_Trajectory", Default = G.Settings.Trajectory,
        Callback = function(v) G:Set("Trajectory", v) end})
    trajectory:Colorpicker({Flag = "Grenades_LineColor", Default = G.Settings.LineColor,
        Callback = function(v) G:Set("LineColor", v) end})
    path:Toggle({Name = "Grenade color", Flag = "Grenades_GrenadeColor", Default = G.Settings.GrenadeColor,
        Callback = function(v) G:Set("GrenadeColor", v) end})
    local bounceToggle = path:Toggle({Name = "Bounce points", Flag = "Grenades_BouncePoints", Default = G.Settings.BouncePoints,
        Callback = function(v) G:Set("BouncePoints", v) end})
    bounceToggle:Colorpicker({Flag = "Grenades_DotColor", Default = G.Settings.DotColor,
        Callback = function(v) G:Set("DotColor", v) end})
    path:Toggle({Name = "Landing radius", Flag = "Grenades_TrajectoryRadius", Default = G.Settings.TrajectoryRadius,
        Callback = function(v) G:Set("TrajectoryRadius", v) end})
    path:Slider({Name = "Line thickness", Flag = "Grenades_LineThickness", Min = 1, Max = 6, Default = G.Settings.LineThickness,
        Decimals = 1, Suffix = "px", Callback = function(v) G:Set("LineThickness", v) end})
    local esp = page:Section({Name = "Grenade ESP", Side = 2})
    esp:Toggle({Name = "Grenade icons", Flag = "Grenades_ESP", Default = G.Settings.ESP, Callback = function(v) G:Set("ESP", v) end})
    esp:Toggle({Name = "Detonation timers", Flag = "Grenades_Timers", Default = G.Settings.Timers, Callback = function(v) G:Set("Timers", v) end})
    esp:Toggle({Name = "Smoke & fire areas", Flag = "Grenades_Areas", Default = G.Settings.Areas, Callback = function(v) G:Set("Areas", v) end})
    esp:Toggle({Name = "Area timers", Flag = "Grenades_AreaTimers", Default = G.Settings.AreaTimers, Callback = function(v) G:Set("AreaTimers", v) end})

    if Context.PublishDiagnostics~=false then getgenv().SharkHookGrenades=G end
    function G:Destroy()
        if not self.Alive then return end
        self.Alive = false
        if getgenv().SharkHookGrenades == self then getgenv().SharkHookGrenades = nil end
        self:Schedule()
        for _, c in ipairs(connections) do c:Disconnect() end
        for key in pairs(cards) do removeCard(key) end
        holder:Destroy()
    end
    local exit = Library.Exit
    Library.Exit = function(self, ...) G:Destroy(); return exit(self, ...) end
    G:Schedule()
    return G
end
end)()
local AttachGrenades = SkipGate("Grenades",function(context)
    context.LocalRoot=function()
        local model=Scene and Scene.LocalModel or game:GetService("Players").LocalPlayer.Character
        return model and (model.PrimaryPart or model:FindFirstChild("HumanoidRootPart"))
    end
    return RawAttachGrenades(context,NewPredictionBudget,NewTrajectoryView)
end)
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
    Gui.Name = "SharkHookESP"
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
    local Binding = "SharkHookESP_" .. game:GetService("HttpService"):GenerateGUID(false)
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
local CreateStandardESPProvider = (function()
-- Standard Roblox characters (R6/R15). Other games can supply their own provider.
-- ResolveItem(tool) -> name, icon (optional): lets a game adapter supply real weapon names and icons.
return function(ResolveTeam, ResolveItem)
    local Players = game:GetService("Players")
    local LocalPlayer = Players.LocalPlayer
    -- Team: the Roblox team, or a "Team" attribute on the character (games with their own team system).
    ResolveTeam = ResolveTeam or function(player)
        if player.Team then return player.Team end
        local model = player.Character
        return model and model:GetAttribute("Team") or nil
    end
    local Provider = {Targets = {}}
    function Provider:Read()
        local seen = {}
        for _, player in ipairs(Players:GetPlayers()) do
            if player == LocalPlayer then continue end
            local model = player.Character
            -- Standard rigs use HumanoidRootPart; custom characters (no Humanoid) fall back to the
            -- PrimaryPart or the first BasePart. Without a Humanoid the health is unknown and hidden.
            -- Rig parts may be nested in a visual sub-model (e.g. Penablox's VisualSkin), so search deep.
            local root = model and (model:FindFirstChild("HumanoidRootPart", true) or model.PrimaryPart
                or model:FindFirstChildWhichIsA("BasePart", true))
            local humanoid = model and (model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildWhichIsA("Humanoid", true))
            if not root or not root:IsA("BasePart") or (humanoid and humanoid.Health <= 0)
                or not model:IsDescendantOf(workspace) then continue end
            local id = player.UserId
            seen[id] = true
            local target = self.Targets[id] or {}
            local tool = model:FindFirstChildOfClass("Tool") or model:FindFirstChildWhichIsA("Tool", true)
            target.Id, target.Root, target.Model = id, root, model
            target.Name, target.Team = player.Name, ResolveTeam(player)
            target.Health, target.MaxHealth = humanoid and humanoid.Health, humanoid and humanoid.MaxHealth
            -- Item name: a weapon id attribute when the game sets one (generic tool names like "EquippedWeapon").
            target.Item = tool and (tool:GetAttribute("WeaponId") or tool:GetAttribute("WeaponName") or tool.Name) or nil
            target.ItemIcon = tool and tool.TextureId ~= "" and tool.TextureId or nil
            if tool and ResolveItem then
                local ok, name, icon = pcall(ResolveItem, tool)
                if ok then target.Item, target.ItemIcon = name or target.Item, icon or target.ItemIcon end
            end
            self.Targets[id] = target
        end
        for id in pairs(self.Targets) do
            if not seen[id] then self.Targets[id] = nil end
        end
        return self.Targets
    end
    function Provider:Origin()
        local character = LocalPlayer.Character
        local root = character and (character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
            or character:FindFirstChildWhichIsA("BasePart", true))
        return root and root.Position
    end
    function Provider:LocalTeam()
        return ResolveTeam(LocalPlayer)
    end
    return Provider
end
end)()
local CreateESPMenu = (function()
-- Cloude controls; created before InitWindow so native autoload sees ESP flags.
-- A control's settings only show while that control is enabled.
return function(Context, CreateRenderer, CreateProvider)
    local E = CreateRenderer(CreateProvider())
    if not Context.Managed then
        local Exit = Context.Library.Exit
        Context.Library.Exit = function(Self) E:Destroy(); return Exit(Self) end
    end
    local rules = {}
    local function update()
        for control, shown in pairs(rules) do control:SetVisibility(shown(E.Settings)) end
    end
    local function changed(key, value)
        E:Set(key, value)
        update()
        if Context.OnChanged then Context.OnChanged() end
    end
    local function when(control, shown) rules[control] = shown; return control end
    local function enabled(s) return s.Enabled end
    local Elements = Context.Page:Section({Name = "Player ESP", Side = 1})
    E.Section = Elements
    local function toggle(name, key, color)
        local control = Elements:Toggle({Name = name, Flag = "ESP_" .. key,
            Default = E.Settings[key], Callback = function(v) changed(key, v) end})
        if color then
            control:Colorpicker({Flag = "ESP_" .. color, Default = E.Settings[color],
                Callback = function(v) changed(color, v) end})
        end
        return control
    end
    toggle("Enabled", "Enabled")
    when(toggle("Team check", "TeamCheck"), enabled)
    when(toggle("Box", "Box", "BoxColor"), enabled)
    when(toggle("Skeleton", "Skeleton", "SkeletonColor"), enabled)
    when(Elements:Slider({Name = "Skeleton thickness", Flag = "ESP_SkeletonThickness",
        Default = E.Settings.SkeletonThickness, Min = 1, Max = 4, Decimals = .5, Suffix = " px",
        Callback = function(v) changed("SkeletonThickness", v) end}), function(s) return s.Enabled and s.Skeleton end)
    when(Elements:Dropdown({Name = "Box type", Flag = "ESP_BoxType", Items = {"Full", "Corner"},
        Default = E.Settings.BoxType == "Corner" and "Corner" or "Full", Callback = function(v) if v then changed("BoxType", v) end end}),
        function(s) return s.Enabled and s.Box end)
    local function filled(s) return s.Enabled and s.Box and s.FillBox end
    when(toggle("Fill box", "FillBox", "FillColor"), function(s) return s.Enabled and s.Box end)
    when(Elements:Slider({Name = "Fill transparency", Flag = "ESP_FillTransparency", Min = 0, Max = 100,
        Default = E.Settings.FillTransparency * 100, Decimals = 1, Suffix = "%",
        Callback = function(v) changed("FillTransparency", v / 100) end}), filled)
    when(toggle("Fill gradient", "FillGradient", "FillGradientColor"), filled)
    when(toggle("Health bar", "Health", "HealthColor"), enabled)
    when(Elements:Dropdown({Name="Health bar position",Flag="ESP_HealthPosition",Items={"Left","Right","Up","Down"},
        Default=E.Settings.HealthPosition,Callback=function(v) if v then changed("HealthPosition",v)end end}),
        function(s)return s.Enabled and s.Health end)
    when(toggle("Health number", "HealthNumber"), function(s) return s.Enabled and s.Health end)
    when(toggle("Name", "Name", "NameColor"), enabled)
    when(toggle("Distance", "Distance", "DistanceColor"), enabled)
    when(toggle("Held item", "Item", "ItemColor"), enabled)
    when(toggle("Item icon", "ItemIcon"), enabled)
    when(toggle("Movement speed", "Speed", "SpeedColor"), enabled)
    when(Elements:Slider({Name = "Max distance", Flag = "ESP_MaxDistance",
        Default = E.Settings.MaxDistance, Min = 100, Max = 5000, Decimals = 50, Suffix = " st",
        Callback = function(v) changed("MaxDistance", v) end}), enabled)
    update()
    return E
end

end)()
local CreateKontraScene = (function()
-- Reads rendered models and an optional verified identity snapshot. No game-module
-- require, hooks, remote requests or remembered-position substitutes.
return function(Options)
    Options = Options or {}
    local Identity, Snapshots = Options.Identity, Options.Snapshots
    local Players = game:GetService("Players")
    local LocalPlayer = Players.LocalPlayer
    local GuiService = game:GetService("GuiService")
    local S = {Alive = true, References = 0, Targets = {}, Records = {}, Identity = Identity, LastScan = -math.huge,
        Snapshots = Snapshots, ESPTargets = {}, ESPRecords = {},
        Stats = {Available = 0, Parked = 0, Gated = 0, ViewBody = 0, UnknownHealth = 0, Named = 0}}
    S.Disconnected = GuiService:GetErrorMessage() ~= ""
    S.ErrorConnection = GuiService.ErrorMessageChanged:Connect(function(message)
        S.Disconnected = message ~= ""
        S.LastScan = -math.huge
        if S.Disconnected then table.clear(S.Targets) end
    end)
    local function plain(text)
        return tostring(text or ""):gsub("<[^>]->", ""):match("^%s*(.-)%s*$")
    end
    local function scalar(container, keys)
        if not container then return nil end
        for _, key in ipairs(keys) do
            local value = container:GetAttribute(key)
            if value ~= nil then return value end
        end
        return nil
    end
    local function label(tag, name)
        local object = tag and tag:FindFirstChild(name, true)
        return object and object:IsA("TextLabel") and object or nil
    end
    function S:Scan()
        if not self.Alive then return self.Targets end
        local now = os.clock()
        if now - self.LastScan < 0.1 then return self.Targets end
        self.LastScan = now
        table.clear(self.Targets)
        self.LocalModel = nil
        local stats = {Available = 0, Parked = 0, Gated = 0, ViewBody = 0, UnknownHealth = 0, Named = 0}
        if self.Disconnected then
            stats.Disconnected = true
            self.Stats = stats
            if self.OnStatus then self.OnStatus(stats) end
            return self.Targets
        end
        local folder = workspace:FindFirstChild("Characters")
        local camera = workspace.CurrentCamera
        if not folder or not camera then self.Stats = stats; return self.Targets end
        local cameraPosition = camera.CFrame.Position
        local names, ambiguous = {}, {}
        for _, player in ipairs(Players:GetPlayers()) do
            names[player.Name] = player
            if names[player.DisplayName] and names[player.DisplayName] ~= player then ambiguous[player.DisplayName] = true
            else names[player.DisplayName] = player end
        end
        local seen = {}
        for _, model in ipairs(folder:GetChildren()) do
            if not model:IsA("Model") then continue end
            local root, head = model:FindFirstChild("HumanoidRootPart"), model:FindFirstChild("Head")
            if not root or not root:IsA("BasePart") or not head or not head:IsA("BasePart") then continue end
            seen[model] = true
            local record = self.Records[model]
            if not record then record = {}; self.Records[model] = record end
            if record.Identifier ~= model.Name then record.Player, record.Name = nil, nil end
            record.Identifier = model.Name
            -- Inactive / fog-hidden models can be parked ~1,000,000 studs away.
            -- Never move them back or draw their previous position as current.
            local distance = (root.Position - cameraPosition).Magnitude
            if distance ~= distance or distance > 50000 then
                stats.Parked += 1
                record.Player, record.Name = nil, nil
                continue
            end
            local tag = model:FindFirstChild("NameTag")
            local nameLabel = label(tag, "PlayerName")
            local suppliedName = nameLabel and plain(nameLabel.Text) or ""
            if suppliedName ~= "" then
                local player = not ambiguous[suppliedName] and names[suppliedName] or nil
                record.Player, record.Name = player, player and player.Name or suppliedName
            end
            local metadata
            if Identity then
                local verified
                verified, metadata = Identity:Resolve(model)
                if verified then
                    record.Player, record.Name = verified, verified.Name
                    record.IdentityMapped = true
                elseif record.IdentityMapped then
                    record.Player, record.Name, record.IdentityMapped = nil, nil, nil
                end
            end
            local player = record.Player
            local viewBody = (head.Position - cameraPosition).Magnitude < 2
                and (head.Transparency >= 0.99 or head.LocalTransparencyModifier >= 0.99)
            if player == LocalPlayer or viewBody then
                self.LocalModel = model
                stats.ViewBody += 1
                continue
            end
            if metadata and metadata.Available == false or Identity and Identity.Ready and not metadata then
                stats.Gated += 1
                continue
            end
            local maxHealth = player and tonumber(player:GetAttribute("MaxHealth")) or 100
            maxHealth = math.max(1, maxHealth or 100)
            local health = metadata and metadata.Health or tonumber(scalar(model, {"Health", "HP"}))
            local healthLabel = label(tag, "Health")
            if not health and healthLabel and healthLabel.Visible then
                local text = plain(healthLabel.Text)
                local value = tonumber(text:match("^(%d+%.?%d*)%%?$"))
                if value then health = text:find("%%") and value * maxHealth / 100 or value end
            end
            if health and health <= 0 then continue end
            if health then health = math.clamp(health, 0, maxHealth) else stats.UnknownHealth += 1 end
            local weapon = model:FindFirstChild("CurrentWeapon") or model:FindFirstChild("CharacterModel")
            local item = metadata and metadata.Item or scalar(weapon, {"WeaponName", "ItemName"})
                or scalar(model, {"WeaponName", "CurrentWeapon"})
            if type(item) ~= "string" then item = "" end
            local target = record.Target or {}
            record.Target = target
            target.Id, target.Root, target.Anchor, target.Head = model, root, root, head
            target.Model, target.Name = model, record.Name or ("Player #" .. model.Name)
            target.UserId, target.Identifier = player and player.UserId or nil, model.Name
            target.Health, target.MaxHealth, target.Item = health, maxHealth, item
            target.Team = player and player:GetAttribute("Team") or scalar(model, {"Team"})
            self.Targets[model] = target
            stats.Available += 1
            if record.Name then stats.Named += 1 end
        end
        for model in pairs(self.Records) do if not seen[model] then self.Records[model] = nil end end
        self.Stats = stats
        if self.OnStatus then self.OnStatus(stats) end
        return self.Targets
    end
    -- Native chams continue to use Scan(). ESP can use the newest received pose
    -- while the physical model is still waiting for its interpolation/cull update.
    function S:ReadESP()
        if not Snapshots or not Snapshots.Ready then return self:Scan() end
        table.clear(self.ESPTargets)
        if not self.Alive or self.Disconnected or not Snapshots.Enabled then return self.ESPTargets end
        local camera = workspace.CurrentCamera
        if not camera then return self.ESPTargets end
        local cameraPosition, seen = camera.CFrame.Position, {}
        for _, row in pairs(Snapshots.Entries) do
            local model, root = row.Model, row.Root
            if typeof(model) ~= "Instance" or not model.Parent or typeof(root) ~= "Instance"
                or root.Parent ~= model then continue end
            local player = Players:GetPlayerByUserId(row.UserId)
            local head = model:FindFirstChild("Head")
            if player == LocalPlayer then
                if (root.Position-cameraPosition).Magnitude < 50000 and (row.Health or 1) > 0 then
                    self.LocalModel = model
                elseif self.LocalModel == model then self.LocalModel = nil end
                continue
            end
            local position = Snapshots:GetPosition(model)
            if not position or not player or not head or not head:IsA("BasePart") then continue end
            if (head.Position-cameraPosition).Magnitude < 2
                and (head.Transparency >= 0.99 or head.LocalTransparencyModifier >= 0.99) then
                self.LocalModel = model
                continue
            end
            if row.Health and row.Health <= 0 then continue end
            seen[model] = true
            local target = self.ESPRecords[model] or {}
            self.ESPRecords[model] = target
            local maxHealth = tonumber(player:GetAttribute("MaxHealth")) or 100
            if maxHealth ~= maxHealth or maxHealth == math.huge then maxHealth = 100 end
            maxHealth = math.max(1,maxHealth)
            target.Id, target.Model, target.Root, target.Anchor, target.Head = model, model, root, root, head
            target.Name, target.UserId, target.Identifier = player.Name, player.UserId, model.Name
            target.Health = row.Health and math.clamp(row.Health,0,maxHealth) or nil
            target.MaxHealth, target.Item, target.Team = maxHealth, row.Item, player:GetAttribute("Team")
            self.ESPTargets[model] = target
        end
        for model in pairs(self.ESPRecords) do if not seen[model] then self.ESPRecords[model] = nil end end
        return self.ESPTargets
    end
    if Snapshots then
        Snapshots.OnChanged = function()
            if S.Alive and S.OnESPTargetsChanged then S.OnESPTargetsChanged() end
        end
    end
    function S:Destroy()
        if not self.Alive then return end
        self.Alive = false
        self.ErrorConnection:Disconnect()
        if Identity then Identity:Destroy() end
        if Snapshots then Snapshots:Destroy() end
        self.OnStatus, self.OnESPTargetsChanged, self.LocalModel = nil, nil, nil
        table.clear(self.Targets)
        table.clear(self.Records)
        table.clear(self.ESPTargets)
        table.clear(self.ESPRecords)
    end
    function S:Provider(role)
        self.References += 1
        local released = false
        local P = {}
        function P:Read() return role == "ESP" and S:ReadESP() or S:Scan() end
        if role == "ESP" and Snapshots then
            function P:Position(model)
                if not S.Alive or S.Disconnected then return nil end
                if Snapshots.Ready then return Snapshots:GetPosition(model) end
                local root = model.Parent and model:FindFirstChild("HumanoidRootPart")
                if not root then return nil end
            local position, camera = root.Position, workspace.CurrentCamera
            if camera and (position-camera.CFrame.Position).Magnitude > 50000 then return nil end
            return position
            end
        end
        function P:Origin()
            local root = S.LocalModel and S.LocalModel:FindFirstChild("HumanoidRootPart")
            return root and root.Position
        end
        function P:LocalCharacter() return S.LocalModel end
        function P:LocalTeam() return LocalPlayer:GetAttribute("Team") end
        function P:Destroy()
            if released then return end
            released = true
            S.References -= 1
            if S.References <= 0 then S:Destroy() end
        end
        return P
    end
    return S
end

end)()
local CreateKontraIdentity = (function()
-- Reads the existing entity registry in its owning Actor. No game-module require,
-- gameplay remote calls, callback replacement or integrity-check changes.
-- The small local snapshot is written only when supplied metadata changes.
return function()
    local Http = game:GetService("HttpService")
    local Players = game:GetService("Players")
    local token = Http:GenerateGUID(false)
    local path = "Shark.Hook/identity-" .. token .. ".json"
    local B = {Alive = true, Ready = false, Entries = {}, LastRead = -math.huge}
    local state
    local source = [[
local path, token = __PATH__, __TOKEN__
local Env = getgenv()
local previous = Env.SharkHookIdentityBridge
if previous and previous.Destroy then previous:Destroy() end
local bridge = {Alive = true, Token = token}
Env.SharkHookIdentityBridge = bridge
function bridge:Destroy()
    self.Alive = false
    if self.Connection then self.Connection:Disconnect(); self.Connection = nil end
    if Env.SharkHookIdentityBridge == self then Env.SharkHookIdentityBridge = nil end
end
local Http = game:GetService("HttpService")
local registry
for _, value in ipairs(getgc(true)) do
    if type(value) == "table" and type(rawget(value, "GetAllCategoryEntities")) == "function"
        and type(rawget(value, "GetCharacterByUserId")) == "function" then
        registry = value
        break
    end
end
local last
local function publish()
    if not bridge.Alive then return end
    local entries = {}
    if registry then
        for _, entity in pairs(registry.GetAllCategoryEntities("Character")) do
            local model, userId, identifier = entity.Model, entity.UserId, entity.Identifier
            if typeof(model) == "Instance" and model:IsA("Model") and model.Parent
                and type(userId) == "number" and userId > 0 and type(identifier) == "number" then
                local newest = entity.Snapshots and entity.Snapshots:Newest()
                local fog = newest and newest.FogCulled == true or not newest and entity.PendingFogCulled == true
                local health = entity.Health
                if type(health) ~= "number" or health ~= health or math.abs(health) == math.huge then health = nil end
                local weapon = entity.CharacterCurrentWeapon
                local item = type(weapon) == "table" and weapon.Name or nil
                if type(item) ~= "string" then item = nil end
                entries[tostring(identifier)] = {UserId = userId, ModelName = model.Name,
                    Available = newest ~= nil and not fog and not entity.InterpolationFailed and not entity.DecodeGap,
                    Health = health, Item = item and item:sub(1, 80)}
            end
        end
    end
    local text = Http:JSONEncode({Token = token, Ready = registry ~= nil, Entries = entries})
    if text ~= last then writefile(path, text); last = text end
end
local function update()
    local ok, err = pcall(publish)
    if not ok then bridge.LastError = tostring(err) end
end
update()
if registry then
    local elapsed = 0
    bridge.Connection = game:GetService("RunService").Heartbeat:Connect(function(dt)
        elapsed += dt
        if elapsed < 0.25 then return end
        elapsed = 0
        update()
    end)
end
]]
    source = source:gsub("__PATH__", function() return string.format("%q", path) end)
        :gsub("__TOKEN__", function() return string.format("%q", token) end)
    local ok, err = pcall(function()
        assert(type(getluastate) == "function", "Actor inspection unavailable")
        local actor = game:GetService("ReplicatedStorage"):FindFirstChild("Handler")
        assert(actor and actor:IsA("Actor"), "Entity Actor unavailable")
        state = getluastate(actor)
        assert(state, "Entity state unavailable")
        state:Execute(source)
    end)
    if not ok then B.LastError = tostring(err) end
    function B:Resolve(model)
        if not self.Alive then return nil end
        local now = os.clock()
        if now - self.LastRead >= 0.25 then
            self.LastRead = now
            local readOK, data = pcall(function()
                if not isfile(path) then return nil end
                return Http:JSONDecode(readfile(path))
            end)
            if readOK and type(data) == "table" and data.Token == token and type(data.Entries) == "table" then
                self.Entries, self.Ready = data.Entries, data.Ready == true
            end
        end
        local entry = self.Entries[model.Name]
        if type(entry) ~= "table" or entry.ModelName ~= model.Name or type(entry.UserId) ~= "number" then return nil end
        return Players:GetPlayerByUserId(entry.UserId), entry
    end
    function B:Destroy()
        if not self.Alive then return end
        self.Alive = false
        table.clear(self.Entries)
        if state then
            pcall(function()
                state:Execute(string.format([[local b = getgenv().SharkHookIdentityBridge
if b and b.Token == %q then b:Destroy() end]], token))
            end)
        end
        if type(delfile) == "function" then pcall(delfile, path) end
    end
    return B
end

end)()
local SnapshotRules = (function()
-- Freshness/selection only. Never predicts or retains a hidden position.
local R = {}
local function finite(n) return type(n) == "number" and n == n and math.abs(n) < math.huge end
function R.ValidPoint(p)
    return p ~= nil and finite(p.X) and finite(p.Y) and finite(p.Z)
        and math.max(math.abs(p.X), math.abs(p.Y), math.abs(p.Z)) < 50000
end
function R.Select(row, root, now, lastAdvance)
    if not row or row.Available ~= true or not finite(now) or not finite(lastAdvance)
        or now < lastAdvance or now - lastAdvance > 0.25 then return nil end
    if row.UseRoot and R.ValidPoint(root) and R.ValidPoint(row.Pose) then
        local dx, dy, dz = root.X-row.Pose.X, root.Y-row.Pose.Y, root.Z-row.Pose.Z
        if dx*dx + dy*dy + dz*dz < 25 then return "Root" end
    end
    if R.ValidPoint(row.Position) then return "Snapshot" end
    return nil
end
return R

end)()
local CreateKontraSnapshots = (function()
-- Fast, private Actor-to-ESP channel. No game hooks, remotes, disk position log,
-- model movement, radar/audio inputs or last-position fallback.
return function(Rules)
    local token = game:GetService("HttpService"):GenerateGUID(false)
    local signal = Instance.new("BindableEvent")
    signal.Name = "SharkHookSnapshot_" .. token
    local B = {Alive = true, Ready = false, Entries = {}, Active = {}, LastAdvance = -math.huge,
        LastTick = nil, Enabled = true, Frames = 0}
    local state
    local source = [[
local signal, token = ...
local Env = getgenv()
local previous = Env.SharkHookPoseBridge
if previous and previous.Destroy then previous:Destroy() end
local bridge = {Alive = true, Token = token, Enabled = true}
Env.SharkHookPoseBridge = bridge
function bridge:Destroy()
    if not self.Alive then return end
    self.Alive = false
    if self.Connection then self.Connection:Disconnect(); self.Connection = nil end
    if Env.SharkHookPoseBridge == self then Env.SharkHookPoseBridge = nil end
end
local registry
for _, value in ipairs(getgc(true)) do
    if type(value) == "table" and type(rawget(value,"GetAllCategoryEntities")) == "function"
        and type(rawget(value,"GetLatestSnapshotTick")) == "function" then registry = value; break end
end
local function vector3(value)
    if typeof(value) ~= "Vector3" and typeof(value) ~= "vector" then return nil end
    if value.X ~= value.X or value.Y ~= value.Y or value.Z ~= value.Z
        or math.max(math.abs(value.X),math.abs(value.Y),math.abs(value.Z)) >= 50000 then return nil end
    return Vector3.new(value.X,value.Y,value.Z)
end
local lastTick, lastAdvance, progressed = registry and registry.GetLatestSnapshotTick(), os.clock(), false
local function publish()
    if not bridge.Alive or not bridge.Enabled then return end
    if not registry then signal:Fire(token,{Ready=false,Entries={}}); return end
    local now = os.clock()
    local latest = registry.GetLatestSnapshotTick()
    if latest ~= lastTick then lastTick, lastAdvance, progressed = latest, now, true end
    local healthy = progressed and now-lastAdvance <= 0.25
    local entries = {}
    for _, entity in pairs(registry.GetAllCategoryEntities("Character")) do
        local model = entity.Model
        local root = model and model:FindFirstChild("HumanoidRootPart")
        if not model or not root or type(entity.UserId) ~= "number" then continue end
        local newest = entity.Snapshots and entity.Snapshots:Newest()
        local position = newest and vector3(newest.Snapshot.Position)
        local current = vector3(entity.Position)
        local pose = typeof(entity.CFrame) == "CFrame" and vector3(entity.CFrame.Position)
        local offset = pose and current and (pose-current) or Vector3.new(0,0.45,0)
        if offset.Magnitude > 5 then offset = Vector3.new(0,0.45,0) end
        local available = healthy and newest ~= nil and newest.FogCulled ~= true
            and latest-newest.Tick <= 16 and not entity.DecodeGap and not entity.InterpolationFailed
            and position ~= nil
        local weapon = entity.CharacterCurrentWeapon
        local item = type(weapon) == "table" and weapon.Name or nil
        local health = entity.Health
        if type(health) ~= "number" or health ~= health or math.abs(health) == math.huge then health = nil end
        entries[model.Name] = {Model=model,Root=root,ModelName=model.Name,UserId=entity.UserId,
            Available=available,Position=position and position+offset,Pose=pose,
            UseRoot=entity.FogCulled~=true and entity.Culled~=true and pose~=nil
                and (root.Position-pose).Magnitude<0.05,
            Health=health,Item=type(item)=="string" and item:sub(1,80) or "",
            Velocity=vector3(entity.SmoothedVelocity or entity.Velocity),
            Pvs=entity.PvsOccludedValue==true,InFrustum=entity.InFrustum==true}
    end
    signal:Fire(token,{Ready=true,Entries=entries,Tick=latest,Healthy=healthy})
end
local elapsed = 0
bridge.Connection = game:GetService("RunService").Heartbeat:Connect(function(dt)
    if not bridge.Alive or not bridge.Enabled then elapsed = 0; return end
    elapsed += dt
    if elapsed < 0.05 then return end
    elapsed = 0
    local ok,err = pcall(publish)
    if not ok then bridge.LastError = tostring(err) end
end)
]]
    B.Connection = signal.Event:Connect(function(receivedToken, data)
        if not B.Alive or receivedToken ~= token or type(data) ~= "table" or type(data.Entries) ~= "table" then return end
        local now = os.clock()
        if data.Tick ~= B.LastTick then B.LastTick, B.LastAdvance = data.Tick, now end
        local active, changed = {}, B.Ready ~= (data.Ready == true)
        for name, row in pairs(data.Entries) do
            if row.Available and typeof(row.Model) == "Instance" and row.Model.Parent
                and row.Model.Name == name and (row.Health or 1) > 0 then
                active[row.Model] = name .. ":" .. tostring(row.UserId)
            end
        end
        for model, id in pairs(active) do if B.Active[model] ~= id then changed = true; break end end
        if not changed then
            for model in pairs(B.Active) do if not active[model] then changed = true; break end end
        end
        B.Ready, B.Entries, B.Active, B.Frames = data.Ready == true, data.Entries, active, B.Frames+1
        if changed and B.OnChanged then B.OnChanged() end
    end)
    local ok, err = pcall(function()
        local actor = game:GetService("ReplicatedStorage"):FindFirstChild("Handler")
        assert(actor and type(getluastate) == "function", "Snapshot Actor unavailable")
        state = getluastate(actor)
        assert(state, "Snapshot state unavailable")
        state:Execute(source, signal, token)
    end)
    if not ok then B.LastError = tostring(err) end
    function B:GetPosition(model)
        if not self.Alive or not self.Enabled or not self.Ready then return nil end
        local row = self.Entries[model.Name]
        if not row or row.Model ~= model or row.ModelName ~= model.Name or not model.Parent
            or typeof(row.Root) ~= "Instance" or row.Root.Parent ~= model then return nil end
        local selected = Rules.Select(row,row.Root.Position,os.clock(),self.LastAdvance)
        if selected == "Root" then return row.Root.Position, selected end
        if selected == "Snapshot" then return row.Position, selected end
        return nil
    end
    function B:SetEnabled(value)
        value = value == true
        if value == self.Enabled then return end
        self.Enabled = value
        if not value then self.Entries, self.Active = {}, {} end
        if state then pcall(function()
            state:Execute(string.format([[local b=getgenv().SharkHookPoseBridge
if b and b.Token==%q then b.Enabled=%s end]],token,tostring(value)))
        end) end
    end
    function B:Destroy()
        if not self.Alive then return end
        self.Alive = false
        self.Connection:Disconnect()
        signal:Destroy()
        self.OnChanged = nil
        table.clear(self.Entries)
        table.clear(self.Active)
        if state then pcall(function()
            state:Execute(string.format([[local b=getgenv().SharkHookPoseBridge
if b and b.Token==%q then b:Destroy() end]],token))
        end) end
    end
    return B
end

end)()
Stage = "module initialization"
Scene = not SharkHookSkip.Scene and game.GameId == 10764885410 and Attach("Scene adapter", function()
    return CreateKontraScene({Identity = CreateKontraIdentity(), Snapshots = CreateKontraSnapshots(SnapshotRules)})
end) or nil
local KontraWeaponIcons
local function KontraWeaponIcon(name)
    if not KontraWeaponIcons then
        KontraWeaponIcons = {}
        local shared = game:GetService("ReplicatedStorage"):FindFirstChild("Shared")
        local managers = shared and shared:FindFirstChild("Managers")
        local weapons = managers and managers:FindFirstChild("WeaponManager")
        for _, module in ipairs(weapons and weapons:GetDescendants() or {}) do
            if module:IsA("ModuleScript") then
                local ok, data = pcall(require, module)
                local gui = ok and type(data) == "table" and data.GuiInformation
                local id = type(gui) == "table" and (gui.IconHorizontal or gui.Icon)
                if id then
                    local image = "rbxassetid://" .. tostring(id)
                    KontraWeaponIcons[module.Name] = image
                    if type(data.DisplayName) == "string" then KontraWeaponIcons[data.DisplayName] = image end
                end
            end
        end
    end
    return name and KontraWeaponIcons[name] or nil
end
local function CreateProvider()
    local provider = Scene and Scene:Provider("ESP") or CreateStandardESPProvider()
    if Scene then
        local read = provider.Read
        provider.Read = function(self, ...)
            local targets = read(self, ...)
            for _, target in pairs(targets) do target.ItemIcon = KontraWeaponIcon(target.Item) end
            return targets
        end
    end
    return provider
end
local function CreateKontraRenderer(provider, options)
    options = table.clone(options or {})
    options.Parent = Library.Holder.Instance.Parent
    options.RenderPriority = 1000005 -- after the render-only third-person camera write (1000000)
    local ok, controller = pcall(CreateRenderer, provider, options)
    if not ok then provider:Destroy(); error(controller) end
    local set = controller.Set
    controller.Set = function(Self, key, value)
        if key == "Enabled" and Scene.Snapshots then Scene.Snapshots:SetEnabled(value) end
        return set(Self, key, value)
    end
    Scene.OnESPTargetsChanged = function()
        if not controller.Alive or not controller.Settings.Enabled then return end
        local refreshed, refreshError = pcall(controller.Refresh, controller)
        if not refreshed then controller.Errors += 1; controller.LastError = tostring(refreshError) end
    end
    if Scene.Snapshots then Scene.Snapshots:SetEnabled(controller.Settings.Enabled) end
    local destroy = controller.Destroy
    controller.Destroy = function(Self)
        local alive = Self.Alive
        destroy(Self)
        if alive then
            Scene.OnESPTargetsChanged = nil
            if Scene.Snapshots then Scene.Snapshots:SetEnabled(false) end
            provider:Destroy()
        end
    end
    return controller
end
local function AttachESP(Context)
    return CreateESPMenu(Context, Scene and CreateKontraRenderer or CreateRenderer, CreateProvider)
end

local CreateStandardChamsProvider = (function()
-- Covers the complete Character Model, independent of R6/R15 part names.
return function(ResolveTeam)
    local Players = game:GetService("Players")
    local LocalPlayer = Players.LocalPlayer
    -- Team: the Roblox team, or a "Team" attribute on the character (games with their own team system).
    ResolveTeam = ResolveTeam or function(player)
        if player.Team then return player.Team end
        local model = player.Character
        return model and model:GetAttribute("Team") or nil
    end
    local P = {Players = {}, Targets = {}, Connections = {}}
    local function add(player)
        if player ~= LocalPlayer then P.Players[player.UserId] = player end
    end
    for _, player in ipairs(Players:GetPlayers()) do add(player) end
    P.Connections[1] = Players.PlayerAdded:Connect(add)
    P.Connections[2] = Players.PlayerRemoving:Connect(function(player)
        P.Players[player.UserId], P.Targets[player.UserId] = nil, nil
    end)
    function P:Read()
        for id, player in pairs(self.Players) do
            local model = player.Character
            local humanoid = model and model:FindFirstChildOfClass("Humanoid")
            if not model or not model:IsDescendantOf(workspace) or (humanoid and humanoid.Health <= 0) then
                self.Targets[id] = nil
                continue
            end
            local t = self.Targets[id] or {}
            if t.Model ~= model or not t.Anchor or not t.Anchor.Parent then
                t.Anchor = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
                    or model:FindFirstChildWhichIsA("BasePart", true)
                t.Head = model:FindFirstChild("Head", true)
                if t.Head and not t.Head:IsA("BasePart") then t.Head = nil end
            end
            t.Model, t.Team, t.Name = model, ResolveTeam(player), player.Name
            self.Targets[id] = t
        end
        return self.Targets
    end
    function P:LocalCharacter() return LocalPlayer.Character end
    function P:LocalTeam() return ResolveTeam(LocalPlayer) end
    function P:Destroy()
        for _, c in ipairs(self.Connections) do c:Disconnect() end
        table.clear(self.Connections)
        table.clear(self.Players)
        table.clear(self.Targets)
    end
    return P
end
end)()
local ChamsBodyParts = {}
for _, name in ipairs({"Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand",
    "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg",
    "RightLowerLeg", "RightFoot", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg"}) do ChamsBodyParts[name] = true end
local function CreateChamsProvider()
    local provider = Scene and Scene:Provider() or CreateStandardChamsProvider()
    provider.IsBody = function(part, model) return part.Parent == model and ChamsBodyParts[part.Name] == true end
    return provider
end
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
    Container.Name, Container.Parent = "SharkHookChams", Options.Parent or workspace
    C.Container = Container
    -- Material blocks are real local parts: they must live in the world, under the camera (never replicated).
    local SolidRoot = Instance.new("Folder")
    SolidRoot.Name = "SharkHookBoxes"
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
local CreateChamsMenu = (function()
-- Cloude controls. A control's settings only show while that control is enabled.
return function(Context, CreateRenderer, CreateProvider, Styles)
    local C = CreateRenderer(CreateProvider())
    if not Context.Managed then
    local LoadConfig = Context.Library.LoadConfig
    Context.Library.LoadConfig = function(Self, json)
        local Http = game:GetService("HttpService")
        local ok, data = pcall(Http.JSONDecode, Http, json)
        if ok and type(data) == "table" then json = Http:JSONEncode(Styles.Migrate(data)) end
        return LoadConfig(Self, json)
    end
    local Exit = Context.Library.Exit
    Context.Library.Exit = function(Self) C:Destroy(); return Exit(Self) end
    end
    local rules = {}
    local function updateControls()
        for control, shown in pairs(rules) do control:SetVisibility(shown(C.Settings)) end
    end
    local function changed(key, value)
        C:Set(key, value)
        updateControls()
        if Context.OnChanged then Context.OnChanged() end
    end
    local function when(control, shown) rules[control] = shown; return control end
    local function enabled(s) return s.Enabled end
    local function usesBox(s)
        return s.Enabled and (s.Mode == "Box" or (s.VisibleModeEnabled and s.VisibleMode == "Box"))
    end
    local function usesGeometry(s)
        return usesBox(s) or s.Enabled and (s.Mode=="Wireframe"or(s.VisibleModeEnabled and s.VisibleMode=="Wireframe"))
    end
    local Main = Context.Page:Section({Name = "Chams", Side = 1})
    C.ModeChoices = Styles.Modes
    local function toggle(section, name, key, color, tooltip)
        local row = section:Toggle({Name = name, Flag = "Chams_" .. key, Tooltip = tooltip or "",
            Default = C.Settings[key], Callback = function(v) changed(key, v) end})
        if color then row:Colorpicker({Flag = "Chams_" .. color, Default = C.Settings[color],
            Callback = function(v) changed(color, v) end}) end
        return row
    end
    toggle(Main, "Enabled", "Enabled", "Color", "Main fill color. Works through walls.")
    when(Main:Dropdown({Name = "Style", Flag = "Chams_Mode", Items = Styles.Modes, Default = C.Settings.Mode,
        Tooltip = "Box: blocks. Simple: fill. Glow: soft fill with a bright edge. Outline: silhouette. Wireframe: triangulated body surfaces.",
        Callback = function(v) if v then changed("Mode", v) end end}), enabled)
    when(Main:Slider({Name = "Transparency", Flag = "Chams_Transparency", Min = 0, Max = 100,
        Default = C.Settings.Transparency * 100, Decimals = 1, Suffix = "%",
        Callback = function(v) changed("Transparency", v / 100) end}), enabled)
    when(Main:Dropdown({Name = "Material", Flag = "Chams_BoxMaterial", Items = C.BoxMaterialChoices or Styles.BoxMaterials,
        Default = C.Settings.BoxMaterial, Tooltip = "Flat: drawn blocks. Other materials build real local blocks; raise Transparency to see the material.",
        Callback = function(v) if v then changed("BoxMaterial", v) end end}), function(s)return not C.FlatOnly and usesBox(s)end)
    when(toggle(Main, "Outline", "OutlineEnabled", "OutlineColor", "Draws an outline in this color around the chams."), enabled)
    when(toggle(Main, "Hide original", "HideOriginal", nil,
        "Hides the original character while the Box or Wireframe style is active."), usesGeometry)
    when(toggle(Main, "Head color", "HeadEnabled", "HeadColor", "Paints the head in its own color."), enabled)
    when(toggle(Main, "Visible color", "VisibleColorEnabled", "VisibleColor",
        "Color used while the character is in line of sight."), enabled)
    when(toggle(Main, "Visible style", "VisibleModeEnabled", nil,
        "Style used while the character is in line of sight."), enabled)
    when(Main:Dropdown({Name = "Visible style type", Flag = "Chams_VisibleMode", Items = Styles.Modes,
        Default = C.Settings.VisibleMode, Callback = function(v) if v then changed("VisibleMode", v) end end}),
        function(s) return s.Enabled and s.VisibleModeEnabled end)
    when(toggle(Main, "Team check", "TeamCheck"), enabled)
    when(Main:Slider({Name = "Max distance", Flag = "Chams_MaxDistance", Min = 100, Max = 5000,
        Default = C.Settings.MaxDistance, Decimals = 50, Suffix = " st",
        Callback = function(v) changed("MaxDistance", v) end}), enabled)
    when(toggle(Main, "Lightweight scope", "OptimizeScope", nil, "Glow turns into Simple while scoped, for more FPS."), enabled)
    updateControls()
    return C
end
end)()
local function CreateKontraChamsRenderer(provider, options)
    options = table.clone(options or {})
    options.Parent = Library.Holder.Instance
    options.Settings = table.clone(options.Settings or {}); options.Settings.Enabled = false
    options.FlatOnly = true
    return CreateChamsRenderer(provider, options)
end
local function AttachChams(Context)
    return CreateChamsMenu(Context, Scene and CreateKontraChamsRenderer or CreateChamsRenderer,
        CreateChamsProvider, ChamsStyles)
end

local CreateOverrides = (function()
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
local CreatePartOutlines = (function()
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
            local box=Instance.new("SelectionBox");box.Name="SharkHookPartOutline"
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
local CreateCharacterController = (function()
-- Cosmetic attachments follow the existing local body; no pose or physics writes.
return function(D, NewOverrides, Styles)
    D = D or {}
    local Run = D.RunService or game:GetService("RunService")
    local player = D.Player or game:GetService("Players").LocalPlayer
    local C = {Alive=true, Errors=0, Paints=0, AnimationTicks=0, Settings={
        HatEnabled=false, HatColor=Color3.fromRGB(80,165,255), HatRainbow=false,
        HatRadius=1.45, HatHeight=.55, HatTransparency=.2,HatMaterial="Neon",
        HatOutlineWidth=.015,
        TrailEnabled=false, TrailColor=Color3.fromRGB(80,165,255), TrailRainbow=false,
        TrailMode="Single", TrailStyle="Neon",TrailTexture="Soft glow", TrailWidth=1, TrailLifetime=.65, TrailTransparency=.15,
        ChamsEnabled=false, ChamsColor=Color3.fromRGB(80,165,255), ChamsRainbow=false,
        ChamsMode="Material", ChamsMaterial="Neon", ChamsTransparency=.1,
        ChamsOutlineWidth=.02,
    }, Connections={}, ModelConnections={}, Parts={}, Detached={},Trails={},Attachments={}}
    local owned=NewOverrides()
    local outlines=D.Outlines
    local holder=Instance.new("Folder");holder.Name="SharkHookCharacterEffects";holder.Parent=D.Parent
    local phase,elapsed,queued=0,0,false
    local textures={Solid=true,["Soft glow"]=true,Dotted=true,Lightning=true,Plasma=true}
    local materials={SmoothPlastic=true,Plastic=true,Neon=true,ForceField=true,Glass=true,Metal=true,Hitboxsonaiser=true}
    local modes={Material=true,Simple=true,Glow=true,Outline=true}
    local limits={HatRadius={.5,3},HatHeight={.1,1.5},HatTransparency={0,1},
        TrailWidth={.1,3},TrailLifetime={.15,1.5},TrailTransparency={0,1},ChamsTransparency={0,1},
        HatOutlineWidth={.002,.06},ChamsOutlineWidth={.002,.06}}
    local function disconnect(list)for _,connection in ipairs(list)do connection:Disconnect()end;table.clear(list)end
    local function destroy(key)if C[key]then C[key]:Destroy();C[key]=nil end end
    local function color(group)return C.Settings[group.."Rainbow"] and Color3.fromHSV(phase,.8,1)or C.Settings[group.."Color"]end
    local function resolveMaterial(group)
        local s=C.Settings
        local material=s[group.."Material"]
        return material=="Hitboxsonaiser"and Enum.Material.SmoothPlastic or Enum.Material[material],nil
    end
    local function hatVisible(value)
        if C.Hat then C.Hat.LocalTransparencyModifier=value and C.Settings.HatMaterial~="Hitboxsonaiser"and 0 or 1 end
        if outlines then outlines:SetVisible("Hat",value)end
    end
    local function restoreMaterial()
        owned:ReleaseAll()
        if outlines then outlines:Clear("Chams")end
        -- A destroyed body may leave a detached surface whose original parent is gone.
        for surface in pairs(C.Detached)do if not surface.Parent then surface:Destroy()end end
        table.clear(C.Parts);table.clear(C.Detached)
    end
    local function clearTrail()
        for _,trail in ipairs(C.Trails)do trail.Enabled=false;trail:Clear();trail:Destroy()end
        for _,attachment in ipairs(C.Attachments)do attachment:Destroy()end
        table.clear(C.Trails);table.clear(C.Attachments)
        C.Trail,C.Attachment0,C.Attachment1,C.TrailAnchors,C.TextureName=nil,nil,nil,nil,nil
    end
    function C:IsActive()
        local s=self.Settings
        return s.HatEnabled or s.TrailEnabled or s.ChamsEnabled
    end
    function C:PrepareAssets()
        local s=self.Settings
        if s.HatEnabled and not self.HatMeshAsset then
            local ok,asset=pcall(D.ResolveHatMesh or function()return"rbxassetid://1033714"end)
            self.HatMeshAsset=ok and asset or"rbxassetid://1033714"
            self.HatAssetError=not ok and tostring(asset)or nil
        end
        if s.TrailEnabled and self.PreparedTextureName~=s.TrailTexture then
            self.PreparedTextureName=s.TrailTexture
            local ok,path=pcall(D.ResolveTexture or function()return""end,s.TrailTexture)
            self.TrailAsset=ok and path or"";self.TextureError=not ok and tostring(path)or nil
        end
    end
    local function resolve()
        if D.Resolve then return D.Resolve()end
        if C.VisualModel then
            local model=C.VisualModel
            return model,model:FindFirstChild("Head",true),model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
        end
        if D.VisualStage then return end
        local camera=workspace.CurrentCamera
        local model=camera and camera:FindFirstChild("SharkHookLocalAvatar")or player.Character
        if model and model:IsA("Model")then
            return model,model:FindFirstChild("Head",true),model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
        end
    end
    local function isVisible()
        if not C.Model or not C.Model.Parent or not C.Root or not C.Root.Parent then return false end
        if D.IsVisible then return D.IsVisible(C.Model,C.Root,C.Head)==true end
        if C.Model:GetAttribute("SharkHookLocalVisual")then
            local shown=C.Model:GetAttribute("SharkHookBodyVisible")
            return type(shown)=="boolean"and shown or shown==nil and C.Root.LocalTransparencyModifier<.99
        end
        local camera=workspace.CurrentCamera
        return camera~=nil and C.Head~=nil and owned:GetOriginal(C.Head,"LocalTransparencyModifier")<.99
            and (camera.CFrame.Position-C.Head.Position).Magnitude>2
    end
    local function animate(dt)
        elapsed+=dt
        if elapsed<.05 then return end
        phase=(phase+elapsed/8)%1;elapsed=0;C.AnimationTicks+=1
        local s=C.Settings
        if s.HatEnabled and s.HatRainbow and C.Hat then
            local value=color("Hat");C.Hat.Color=value
            if s.HatMaterial=="Hitboxsonaiser"then outlines:SetColor("Hat",value)end
        end
        if s.TrailEnabled and s.TrailRainbow and C.Trail then
            local value=ColorSequence.new(color("Trail"))
            for _,trail in ipairs(C.Trails)do trail.Color=value end
        end
        if s.ChamsEnabled and s.ChamsRainbow then
            local value=color("Chams")
            if s.ChamsMode=="Material"then
                if s.ChamsMaterial=="Hitboxsonaiser"then outlines:SetColor("Chams",value)
                else for part in pairs(C.Parts)do owned:Set(part,"Color",value)end end
            elseif C.Highlight then Styles.Apply(C.Highlight,s.ChamsMode,value,s.ChamsTransparency)end
        end
    end
    function C:ScheduleAnimation()
        local s=self.Settings
        local active=self.Alive and self.Visible and (s.HatEnabled and s.HatRainbow or s.TrailEnabled and s.TrailRainbow
            or s.ChamsEnabled and s.ChamsRainbow)
        if active and not self.Animation then self.Animation=Run.Heartbeat:Connect(animate)
        elseif not active and self.Animation then self.Animation:Disconnect();self.Animation=nil;elapsed=0 end
    end
    function C:RefreshVisibility()
        local shown=self:IsActive()and isVisible()
        if self.Visible~=shown then
            self.Visible=shown
            hatVisible(shown and self.Settings.HatEnabled)
            if outlines then outlines:SetVisible("Chams",shown)end
            for _,trail in ipairs(self.Trails)do trail.Enabled=shown and self.Settings.TrailEnabled;if not shown then trail:Clear()end end
            if self.Highlight then self.Highlight.Enabled=shown and self.Settings.ChamsEnabled and self.Settings.ChamsMode~="Material"end
            if shown then self:Paint()end
        end
        self:ScheduleAnimation()
    end
    local function bodyNode(node)
        local parent=node
        while parent and parent~=C.Model do
            if parent:GetAttribute("SharkHookCosmetic")==true then return false end
            if(parent.Name=="CurrentWeapon"or parent:IsA("Tool"))and C.Settings.ChamsMaterial~="Hitboxsonaiser"then return false end
            parent=parent.Parent
        end
        return parent==C.Model
    end
    local function material()
        local s=C.Settings
        local tint=color("Chams")
        local wire=s.ChamsMaterial=="Hitboxsonaiser"
        if C.BodyWireframe~=wire then restoreMaterial();C.BodyWireframe=wire end
        local base,variant=resolveMaterial("Chams")
        for _,node in ipairs(C.Model:GetDescendants())do
            if not bodyNode(node)then continue end
            if node:IsA("BasePart")and(node.Transparency<1 or C.Parts[node])then
                C.Parts[node]=true
                if wire then
                    owned:Set(node,"LocalTransparencyModifier",1)
                    assert(outlines,"Part outline module unavailable"):Set(node,"Chams",tint,s.ChamsOutlineWidth,C.Visible)
                else
                    owned:Set(node,"Color",tint);owned:SetMaterial(node,base,variant)
                    owned:Set(node,"Reflectance",0)
                    local alpha=s.ChamsTransparency
                    owned:Set(node,"Transparency",function(original)return 1-(1-original)*(1-alpha)end)
                    if node:IsA("MeshPart")then owned:Set(node,"TextureID","")end
                end
            elseif node:IsA("SpecialMesh")then owned:Set(node,"TextureId","")
            elseif node:IsA("SurfaceAppearance")then
                if not wire then C.Detached[node]=true;owned:Set(node,"Parent",nil)end
            elseif node:IsA("Decal")or node:IsA("Texture")then owned:Set(node,"Transparency",1)
            elseif node:IsA("Shirt")then owned:Set(node,"ShirtTemplate","")
            elseif node:IsA("Pants")then owned:Set(node,"PantsTemplate","")end
        end
        if outlines then outlines:SetVisible("Chams",C.Visible)end
    end
    local function foot(side)
        for _,name in ipairs({side.."Foot",side.." Leg",side.."LowerLeg",side.."Leg"})do
            local node=C.Model:FindFirstChild(name,true)
            if node and node:IsA("BasePart")then return node end
        end
        return C.Root
    end
    local function paintTrail()
        local s=C.Settings
        local feet=s.TrailMode=="Feet"
        local anchors=feet and{foot("Left"),foot("Right")}or{C.Root}
        local rebuild=C.LastTrailMode~=s.TrailMode or #C.Trails~=#anchors
        for i,anchor in ipairs(anchors)do if not C.TrailAnchors or C.TrailAnchors[i]~=anchor then rebuild=true end end
        if rebuild then
            clearTrail();C.LastTrailMode=s.TrailMode;C.TrailAnchors=anchors
            for i,anchor in ipairs(anchors)do
                local a,b=Instance.new("Attachment"),Instance.new("Attachment")
                local prefix=feet and("SharkHookFootTrail"..i.."_")or"SharkHookTrail"
                a.Name,b.Name=prefix.."0",prefix.."1";a.Parent,b.Parent=anchor,anchor
                C.Attachments[#C.Attachments+1]=a;C.Attachments[#C.Attachments+1]=b
                local trail=Instance.new("Trail");trail.Name=feet and("SharkHookFootTrail"..i)or"SharkHookTrail"
                trail:SetAttribute("SharkHookCosmetic",true);trail.Attachment0,trail.Attachment1=a,b
                trail.FaceCamera=true;trail.MinLength=.12;trail.MaxLength=28
                trail.TextureMode=Enum.TextureMode.Wrap;trail.TextureLength=2
                trail.LightEmission=.65;trail.LightInfluence=0
                trail.WidthScale=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(1,0)})
                trail.Parent=C.Root;C.Trails[i]=trail
            end
            C.Trail,C.Attachment0,C.Attachment1=C.Trails[1],C.Attachments[1],C.Attachments[2]
        end
        local colors=ColorSequence.new(color("Trail"))
        local alpha=NumberSequence.new({NumberSequenceKeypoint.new(0,s.TrailTransparency),NumberSequenceKeypoint.new(1,1)})
        for i,trail in ipairs(C.Trails)do
            local anchor=anchors[i]
            local width=feet and s.TrailWidth*.4 or s.TrailWidth
            local x=feet and anchor==C.Root and(i==1 and -.55 or .55)or 0
            local y=anchor==C.Root and -2.35 or -anchor.Size.Y*.5+.05
            trail.Attachment0.Position=Vector3.new(x-width*.5,y,.35)
            trail.Attachment1.Position=Vector3.new(x+width*.5,y,.35)
            trail.Texture=C.TrailAsset;trail.Color=colors;trail.Lifetime=s.TrailLifetime
            trail.Transparency=alpha;trail.Enabled=C.Visible==true
            trail.LightEmission=s.TrailStyle=="Neon"and .85 or s.TrailStyle=="Soft"and .25 or 0
            trail.LightInfluence=s.TrailStyle=="Flat"and 1 or 0
            trail.Brightness=s.TrailStyle=="Soft"and .65 or 1
        end
    end
    function C:Paint()
        if not self.Alive or not self.Model then return end
        local s=self.Settings
        self:PrepareAssets()
        self.Paints+=1
        if s.HatEnabled and self.Head then
            if not self.Hat then
                self.Hat=Instance.new("Part");self.Hat.Name="ChinaHat"
                self.Hat:SetAttribute("SharkHookCosmetic",true)
                self.Hat.CanCollide,self.Hat.CanQuery,self.Hat.CanTouch=false,false,false
                self.Hat.Anchored,self.Hat.Massless,self.Hat.CastShadow=false,true,false
                self.Hat.RootPriority=-127
                self.Hat.CFrame=self.Head.CFrame*CFrame.new(0,self.Head.Size.Y*.5+.12+s.HatHeight*.5,0)
                local mesh=Instance.new("SpecialMesh");mesh.MeshType=Enum.MeshType.FileMesh
                mesh.MeshId=self.HatMeshAsset
                mesh.Name="ConeMesh";mesh.Parent=self.Hat
                local mount=Instance.new("Weld");mount.Name="SharkHookHatMount"
                mount.Part0=self.Head;mount.Part1=self.Hat;mount.Parent=self.Hat
                self.Hat.Parent=self.Head
            end
            local offset=CFrame.new(0,self.Head.Size.Y*.5+.12+s.HatHeight*.5,0)
            self.Hat.Size=Vector3.new(s.HatRadius*2,s.HatHeight,s.HatRadius*2)
            self.Hat.ConeMesh.Scale=Vector3.new(s.HatRadius*2/2.00932,s.HatHeight/.75,s.HatRadius*2/2.00932)
            self.Hat.SharkHookHatMount.C0=offset
            local base,variant=resolveMaterial("Hat")
            self.Hat.Color=color("Hat");self.Hat.Material=base;self.Hat.MaterialVariant=variant or""
            self.Hat.Transparency=s.HatMaterial=="Hitboxsonaiser"and 0 or s.HatTransparency;hatVisible(self.Visible==true)
            if s.HatMaterial=="Hitboxsonaiser"then
                assert(outlines,"Part outline module unavailable"):Set(self.Hat,"Hat",color("Hat"),s.HatOutlineWidth,self.Visible)
            elseif outlines then outlines:Clear("Hat")end
        else if outlines then outlines:Clear("Hat")end;destroy("Hat")end
        if s.TrailEnabled then paintTrail()else clearTrail()end
        if not s.ChamsEnabled or s.ChamsMode~="Material"then restoreMaterial()end
        if s.ChamsEnabled and self.Visible then
            if s.ChamsMode=="Material"then material();destroy("Highlight")
            else
                if not self.Highlight then
                    self.Highlight=Instance.new("Highlight");self.Highlight.Name="LocalCharacterChams"
                    self.Highlight.DepthMode=Enum.HighlightDepthMode.Occluded;self.Highlight.Parent=holder
                end
                self.Highlight.Adornee=self.Model;Styles.Apply(self.Highlight,s.ChamsMode,color("Chams"),s.ChamsTransparency)
                self.Highlight.Enabled=true
            end
        elseif self.Highlight then self.Highlight.Enabled=false end
        self:ScheduleAnimation()
    end
    local function queueRefresh()
        if queued or not C.Alive or not C:IsActive()then return end
        queued=true
        task.defer(function()
            queued=false;if not C.Alive or not C:IsActive()then return end
            local ok,err=pcall(C.RefreshModel,C)
            if not ok then C.Errors+=1;C.LastError=tostring(err)end
        end)
    end
    function C:BindModel(model,head,root)
        disconnect(self.ModelConnections);restoreMaterial();clearTrail();destroy("Hat");destroy("Highlight")
        self.TextureName=nil;self.Model,self.Head,self.Root=model,head,root;self.Visible=false
        if outlines then outlines:Clear("Hat")end
        if not model then self:ScheduleAnimation();return end
        local function geometry(node)
            if node:GetAttribute("SharkHookCosmetic")==true then return end
            if node:IsA("BasePart")or node:IsA("Accessory")or node:IsA("Shirt")or node:IsA("Pants")then queueRefresh()end
        end
        self.ModelConnections={model.DescendantAdded:Connect(geometry),model.DescendantRemoving:Connect(function(node)
            if self.Parts[node]then self.Parts[node]=nil;owned:ReleaseObject(node)end
            geometry(node)
        end),model.AncestryChanged:Connect(queueRefresh)}
        if model:GetAttribute("SharkHookBodyVisible")~=nil then
            self.ModelConnections[#self.ModelConnections+1]=model:GetAttributeChangedSignal("SharkHookBodyVisible"):Connect(function()self:RefreshVisibility()end)
        else
            self.ModelConnections[#self.ModelConnections+1]=root:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(function()self:RefreshVisibility()end)
            if head then self.ModelConnections[#self.ModelConnections+1]=head:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(function()self:RefreshVisibility()end)end
            local camera=workspace.CurrentCamera
            if camera then self.ModelConnections[#self.ModelConnections+1]=camera:GetPropertyChangedSignal("CFrame"):Connect(function()self:RefreshVisibility()end)end
        end
    end
    function C:RefreshModel()
        if not self.Alive or not self:IsActive()then return end
        local model,head,root=resolve()
        if not model or not model.Parent or not root or not root.Parent or not root:IsA("BasePart")then model,head,root=nil,nil,nil end
        if head and not head:IsA("BasePart")then head=nil end
        if self.Model~=model or self.Root~=root or self.Head~=head then self:BindModel(model,head,root)end
        local shown=isVisible();self.Visible=shown;self:Paint()
    end
    function C:SetVisual(model,world)
        if self.VisualModel==model and self.VisualWorld==world then return end
        self.VisualModel,self.VisualWorld=model,world
        if self:IsActive()then self:RefreshModel()end
    end
    function C:Watch()
        if self.Watching or D.Manual then return end
        self.Watching=true
        local function watchCamera()
            if self.CameraAdded then self.CameraAdded:Disconnect();self.CameraRemoved:Disconnect()end
            local camera=workspace.CurrentCamera
            if camera then
                self.CameraAdded=camera.ChildAdded:Connect(queueRefresh)
                self.CameraRemoved=camera.ChildRemoved:Connect(queueRefresh)
            end
            queueRefresh()
        end
        self.Connections={workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera),
            player.CharacterAdded:Connect(queueRefresh),player.CharacterRemoving:Connect(queueRefresh)}
        watchCamera()
    end
    function C:Set(key,value)
        local old=self.Settings[key]
        if old==nil then return end
        if (value=="Grid"or value=="Wireframe")and(key=="ChamsMaterial"or key=="HatMaterial")then value="Hitboxsonaiser"end
        if typeof(old)=="Color3"then if typeof(value)~="Color3"then return end
        elseif type(old)=="boolean"then value=value==true
        elseif limits[key]then
            if type(value)~="number"or value~=value or math.abs(value)==math.huge then return end
            value=math.clamp(value,limits[key][1],limits[key][2])
        elseif key=="ChamsMode"and not modes[value]or(key=="ChamsMaterial"or key=="HatMaterial")and not materials[value]
            or key=="TrailTexture"and not textures[value]or key=="TrailMode"and value~="Single"and value~="Feet"
            or key=="TrailStyle"and value~="Neon"and value~="Soft"and value~="Flat"then return end
        if old==value then return end
        self.Settings[key]=value
        self:PrepareAssets()
        if not self:IsActive()then
            disconnect(self.Connections);self.Watching=false
            if self.CameraAdded then self.CameraAdded:Disconnect();self.CameraRemoved:Disconnect();self.CameraAdded,self.CameraRemoved=nil,nil end
            self:BindModel(nil,nil,nil);self:ScheduleAnimation();return
        end
        self:Watch();self:RefreshModel()
    end
    function C:Stats()
        return{model=self.Model~=nil,visible=self.Visible==true,animated=self.Animation~=nil,
            paints=self.Paints,animationTicks=self.AnimationTicks,properties=owned.Count,
            outlines=outlines and outlines:Stats().boxes or 0,
            hat=self.Hat~=nil,trail=self.Trail~=nil,trailCount=#self.Trails,highlight=self.Highlight~=nil}
    end
    function C:Destroy()
        if not self.Alive then return end
        self.Alive=false;disconnect(self.Connections);self:BindModel(nil,nil,nil)
        if self.CameraAdded then self.CameraAdded:Disconnect();self.CameraRemoved:Disconnect()end
        self:ScheduleAnimation();owned:Destroy();holder:Destroy()
        if outlines then outlines:Destroy()end
    end
    return C
end

end)()
local CreateCharacterMenu = (function()
return function(Context,Create)
    local C=Create()
    -- These two features have been removed from the menu and cannot be re-enabled by saved profiles.
    C:Set("TrailEnabled",false)
    C:Set("ChamsEnabled",false)
    local load=Context.Library.LoadConfig
    Context.Library.LoadConfig=function(self,json)
        local http=game:GetService("HttpService")
        local ok,data=pcall(http.JSONDecode,http,json)
        if ok and type(data)=="table"then
            for key,value in pairs(data)do
                if type(key)=="string"and key:sub(1,10)=="Character_"then
                    if key:sub(-8)=="Material"and (value=="Grid"or value=="Wireframe")then data[key]="Hitboxsonaiser"end
                    if key:match("GridPattern$")or key:match("GridSize$")or key:match("GridThickness$")then data[key]=nil end
                end
            end
            json=http:JSONEncode(data)
        end
        return load(self,json)
    end
    local exit=Context.Library.Exit
    Context.Library.Exit=function(self)C:Destroy();return exit(self)end
    local hat=Context.Page:Section({Name="China Hat",Side=1})
    local controls={}
    local function visibility()
        local s=C.Settings
        for key,control in pairs(controls)do
            local group=key:match("^(Hat)")or key:match("^(Trail)")or"Chams"
            if key~=group.."Enabled"then
                local visible=s[group.."Enabled"]and(key~="ChamsMaterial"or s.ChamsMode=="Material")
                local wire=s[group.."Material"]=="Hitboxsonaiser"and(group~="Chams"or s.ChamsMode=="Material")
                if key==group.."OutlineWidth"then visible=visible and wire end
                if key==group.."Transparency"and group~="Trail"then visible=visible and not wire end
                control:SetVisibility(visible)
            end
        end
    end
    local function toggle(section,name,key,tooltip,color)
        local row=section:Toggle({Name=name,Flag="Character_"..key,Default=C.Settings[key],Tooltip=tooltip or"",
            Callback=function(value)C:Set(key,value);visibility()end})
        if color then row:Colorpicker({Flag="Character_"..color,Default=C.Settings[color],Callback=function(value)C:Set(color,value)end})end
        controls[key]=row;return row
    end
    local function slider(section,name,key,min,max,step,suffix,scale)
        scale=scale or 1
        controls[key]=section:Slider({Name=name,Flag="Character_"..key,Min=min,Max=max,Decimals=step,
            Suffix=suffix,Default=C.Settings[key]*scale,Callback=function(value)C:Set(key,value/scale)end})
    end
    local function dropdown(section,name,key,items)
        controls[key]=section:Dropdown({Name=name,Flag="Character_"..key,Items=items,Default=C.Settings[key],
            Callback=function(value)if value then C:Set(key,value);visibility()end end})
    end
    toggle(hat,"Enabled","HatEnabled","Local cosmetic hat, visible in third person.","HatColor")
    toggle(hat,"Rainbow","HatRainbow")
    dropdown(hat,"Material","HatMaterial",{"SmoothPlastic","Plastic","Neon","ForceField","Glass","Metal","Hitboxsonaiser"})
    slider(hat,"Line thickness","HatOutlineWidth",.002,.06,.001," st")
    slider(hat,"Transparency","HatTransparency",0,100,1,"%",100)
    visibility();C.Controls=controls
    return C
end

end)()
local TrailAssets, HatMeshData = (function()
-- Embedded character trail textures and China Hat mesh.
return {["Soft glow"]={File="soft-glow.png",Data="\137\080\078\071\013\010\026\010\000\000\000\013\073\072\068\082\000\000\002\000\000\000\000\064\008\006\000\000\000\108\191\207\191\000\000\001\150\073\068\065\084\120\156\237\221\045\110\002\081\000\133\081\254\067\072\072\072\016\008\012\006\131\194\160\080\184\250\174\161\043\233\126\186\162\238\164\130\230\110\226\141\184\071\156\209\087\126\201\204\188\055\123\191\223\051\000\160\203\228\003\000\128\241\038\031\000\000\140\055\249\000\000\096\188\060\230\000\064\023\001\000\000\133\018\000\011\000\160\075\002\096\009\000\116\073\000\172\000\128\046\009\128\053\000\208\037\001\176\001\000\186\036\000\182\000\064\151\004\192\014\000\232\146\000\216\003\000\093\018\000\007\000\160\075\002\224\008\000\116\073\000\156\000\128\046\009\128\051\000\208\037\001\112\001\000\186\036\000\174\000\064\151\004\192\013\000\232\146\000\184\003\000\093\018\000\015\000\160\075\002\224\009\000\116\073\000\188\000\128\046\009\128\015\000\160\075\002\224\019\000\232\146\000\248\002\000\186\036\000\190\001\128\046\009\128\031\000\160\075\002\224\023\000\232\146\000\248\003\000\186\008\000\000\040\228\021\000\000\020\242\017\032\000\020\242\027\032\000\020\114\016\016\000\020\114\020\048\000\020\114\025\016\000\020\114\029\048\000\020\074\000\060\001\128\046\009\128\007\000\208\037\001\112\007\000\186\036\000\110\000\064\151\004\192\021\000\232\146\000\184\000\000\093\018\000\103\000\160\075\002\224\004\000\116\073\000\028\001\128\046\009\128\003\000\208\037\001\176\007\000\186\036\000\118\000\064\151\004\192\022\000\232\146\000\216\000\000\093\018\000\107\000\160\075\002\096\005\000\116\073\000\044\001\128\046\009\128\005\000\208\037\001\048\007\000\186\008\000\000\040\148\000\000\000\202\076\062\000\000\024\111\242\001\000\192\120\147\015\000\000\198\251\007\211\227\031\203\135\211\119\153\000\000\000\000\073\069\078\068\174\066\096\130"},["Dotted"]={File="dotted.png",Data="\137\080\078\071\013\010\026\010\000\000\000\013\073\072\068\082\000\000\002\000\000\000\000\064\008\006\000\000\000\108\191\207\191\000\000\017\223\073\068\065\084\120\156\237\157\121\144\092\101\021\197\089\051\073\102\178\016\039\201\144\117\178\066\050\201\100\135\036\012\033\001\012\217\008\132\036\178\201\018\032\134\032\155\001\021\004\100\017\034\145\066\017\065\101\083\144\162\176\080\113\065\017\081\017\081\140\107\161\082\104\185\148\059\008\005\090\110\224\094\215\247\172\223\167\159\159\239\189\238\126\211\253\222\116\056\127\028\042\197\244\116\159\119\238\061\231\222\111\122\219\205\204\118\019\004\065\016\004\225\229\133\210\009\008\130\032\008\130\080\060\074\039\032\008\130\032\008\066\241\040\157\128\032\008\130\032\008\197\163\116\002\130\032\008\130\032\020\143\210\009\008\130\032\008\130\080\060\074\039\032\008\130\032\008\066\241\040\157\128\032\008\130\032\008\197\163\116\002\130\032\008\130\032\020\143\210\009\008\130\032\008\130\080\060\074\039\032\008\130\032\008\066\241\040\157\128\032\008\130\032\008\197\163\116\002\130\032\008\130\032\020\143\210\009\008\130\032\008\130\080\060\074\039\032\008\130\032\008\066\241\040\157\128\032\008\130\032\008\197\163\116\002\130\032\008\130\032\020\143\210\009\008\130\032\008\130\080\060\074\039\032\008\130\032\008\066\241\136\255\179\187\135\210\009\165\096\247\038\229\217\076\092\203\230\179\043\112\085\253\165\105\051\240\108\038\174\170\127\003\121\166\009\092\214\069\084\226\178\171\112\109\022\158\226\170\250\055\011\215\102\225\041\174\170\127\159\225\026\223\096\207\004\236\001\138\034\238\063\198\030\030\146\184\037\241\044\138\107\248\024\245\224\042\077\155\083\211\221\107\224\089\180\167\026\161\105\209\092\251\154\166\242\148\052\109\070\077\051\061\021\223\184\197\067\063\176\183\153\237\149\097\178\122\019\013\009\238\005\135\126\001\191\144\171\227\217\104\174\105\098\058\158\089\092\147\052\221\179\000\077\119\207\208\052\139\235\222\005\213\095\154\022\171\169\060\245\242\174\191\052\045\223\083\105\139\107\163\052\013\235\255\127\154\198\191\052\004\012\054\179\065\102\214\106\102\003\205\172\127\202\050\080\015\129\211\072\058\114\003\224\208\006\167\193\009\060\219\224\058\192\019\058\173\025\234\033\106\146\152\253\121\252\086\143\103\026\087\167\105\075\131\053\077\226\218\194\099\103\105\058\056\208\212\175\127\035\053\117\092\247\014\234\223\010\159\074\154\014\232\003\154\182\038\104\218\023\061\213\218\007\060\149\165\105\191\156\154\150\085\255\074\057\021\122\170\165\036\079\245\175\209\083\125\061\167\006\165\228\084\018\215\122\107\154\199\083\003\251\170\167\226\095\030\099\102\163\205\108\148\153\117\152\217\112\051\027\198\013\218\018\002\182\183\164\147\136\250\036\099\130\067\205\236\021\102\054\194\204\246\133\223\024\143\107\252\255\070\154\089\187\153\237\195\005\181\122\205\080\143\070\072\018\213\055\126\027\026\013\067\179\145\104\232\115\117\154\142\224\122\134\114\125\003\043\024\172\209\154\118\192\109\076\080\255\036\077\007\036\132\086\222\032\072\211\180\159\103\166\193\060\126\059\124\210\234\159\164\105\035\234\239\250\221\015\169\129\009\245\239\008\234\095\173\167\234\017\004\089\245\175\069\211\162\060\021\014\169\052\079\213\162\105\232\169\190\156\083\101\123\170\150\156\106\084\253\195\193\095\107\078\085\227\169\222\044\044\245\242\084\153\057\085\209\083\241\029\204\006\051\205\108\154\153\077\049\179\078\110\052\028\226\109\094\211\246\134\116\218\064\029\136\160\195\016\051\022\112\162\153\237\103\102\093\102\214\237\241\156\101\102\051\204\108\127\051\155\100\102\099\185\168\087\004\161\229\007\065\111\121\250\197\111\067\147\118\010\060\222\204\038\163\221\076\248\057\174\049\239\233\102\054\021\077\071\211\016\251\208\012\174\105\027\165\233\032\030\107\004\154\078\128\203\244\012\077\227\107\025\199\181\181\211\060\225\032\200\019\174\097\080\185\070\117\134\026\066\013\059\120\252\073\240\153\145\160\105\023\215\049\129\235\026\073\239\132\203\085\189\052\221\203\011\212\054\052\029\078\061\059\241\204\116\234\239\107\234\060\053\153\062\041\195\083\078\211\177\129\167\102\005\092\187\248\217\196\004\079\021\161\233\080\180\025\085\193\083\051\209\122\138\231\169\225\212\164\008\077\007\005\057\229\060\085\041\167\198\121\154\014\169\144\083\181\122\202\015\255\126\129\167\092\078\141\067\211\052\079\077\015\060\229\231\084\163\234\239\134\148\159\083\206\083\105\057\021\122\202\229\148\243\084\061\134\107\086\078\133\158\170\148\083\206\083\126\078\149\225\041\151\083\211\252\156\138\239\100\173\153\173\049\179\021\102\118\152\153\029\100\102\243\016\127\034\191\220\030\144\206\035\110\146\169\252\129\058\002\065\167\032\222\001\102\182\196\204\094\105\102\171\204\236\072\176\218\204\150\155\217\082\051\091\136\232\083\105\240\145\094\016\132\003\043\047\079\095\212\065\020\127\095\004\141\197\156\099\102\139\205\108\025\026\174\241\184\174\052\179\195\205\172\199\204\230\211\016\147\188\208\114\065\144\183\017\210\130\202\153\127\056\141\055\153\006\093\096\102\007\195\041\212\244\008\174\097\017\205\177\063\215\216\225\013\215\001\057\053\077\050\149\175\233\048\030\103\060\134\153\077\109\151\194\107\181\199\117\021\061\177\132\030\153\201\245\141\165\135\134\006\225\090\047\077\007\122\129\058\026\111\116\225\149\030\188\179\210\171\191\243\212\161\244\199\092\250\101\002\253\227\015\215\188\129\149\229\169\125\240\195\056\252\017\123\234\064\051\059\004\255\172\078\240\212\033\220\166\059\195\083\245\208\212\213\223\095\082\246\069\155\105\104\181\024\237\086\004\154\174\068\235\030\180\239\162\022\163\189\133\181\055\225\154\166\105\107\144\083\147\233\189\172\156\058\194\203\169\217\244\246\248\130\061\213\137\151\103\227\237\101\041\158\058\156\108\088\064\086\076\038\059\138\202\169\209\100\099\023\089\217\003\167\149\030\079\231\169\101\244\199\028\250\165\211\243\084\168\105\111\184\134\007\191\208\083\179\188\156\010\061\021\230\084\055\179\205\207\169\122\123\202\095\252\219\153\221\019\153\229\243\152\237\135\121\158\090\027\223\209\005\102\246\058\051\123\173\153\157\110\102\199\113\033\075\048\226\126\144\030\238\153\171\214\134\173\020\084\029\152\191\139\000\138\011\127\180\153\189\218\204\182\152\217\185\102\182\013\174\231\153\217\153\102\118\178\153\029\131\240\139\048\227\068\026\097\088\047\196\077\051\213\096\047\252\167\096\168\030\026\244\085\102\182\201\204\206\050\179\243\225\025\243\061\199\204\206\048\179\227\105\138\165\052\247\254\052\145\063\176\106\093\172\178\076\053\148\070\029\143\065\022\096\154\120\217\059\193\204\054\195\205\105\026\115\222\106\102\167\154\217\006\026\228\032\026\124\050\215\156\100\174\188\245\015\023\170\081\152\191\027\099\199\001\181\222\204\078\129\215\121\158\166\113\047\188\198\204\078\052\179\163\104\232\003\104\242\078\111\096\229\013\172\052\083\013\161\094\227\168\223\060\006\230\026\060\019\123\231\108\188\228\123\234\052\051\059\150\064\056\152\208\154\074\184\182\039\044\001\245\240\212\048\124\048\145\048\095\072\024\173\051\179\147\240\212\121\232\185\141\127\111\225\103\235\184\237\066\126\183\081\158\242\131\106\012\154\204\065\163\085\104\118\026\026\250\154\158\237\229\212\026\106\048\047\240\212\144\140\195\074\222\065\229\194\191\147\094\059\128\222\059\138\094\124\077\066\078\109\165\135\215\211\211\139\233\241\073\244\124\232\169\122\228\148\243\212\104\188\059\011\047\175\192\219\167\194\043\204\169\205\100\195\090\178\098\001\217\049\158\235\030\154\211\083\105\131\202\095\168\156\167\230\147\145\071\146\153\103\036\228\212\089\100\237\171\200\222\030\178\120\138\183\004\014\174\083\078\165\121\106\038\051\103\057\051\232\100\102\082\152\083\091\152\097\071\051\211\014\100\198\077\096\230\245\102\177\078\243\148\091\168\198\050\187\231\050\203\087\123\057\245\031\079\197\119\116\071\036\220\109\081\211\188\043\042\204\091\205\236\034\136\111\132\244\002\138\051\054\065\220\090\155\032\169\001\070\034\200\076\026\117\053\065\020\011\120\121\212\208\215\071\183\121\015\060\099\188\055\186\200\119\068\247\119\037\023\113\042\077\187\132\102\159\068\161\178\134\064\173\013\224\155\106\042\129\115\040\197\143\155\244\245\209\109\175\137\030\243\157\145\177\111\133\231\237\081\033\110\142\180\218\097\102\151\208\184\199\017\004\007\018\034\227\122\177\088\101\053\192\008\140\219\069\163\174\192\220\113\225\047\141\110\247\054\184\221\014\215\091\162\090\220\016\221\207\213\102\118\033\193\187\014\051\206\193\092\163\114\014\129\074\166\026\069\080\205\038\204\143\198\224\177\137\174\130\215\045\158\166\239\142\234\122\157\153\093\070\056\156\200\192\088\204\192\234\244\002\203\031\002\121\053\117\203\223\112\234\053\141\240\095\206\144\138\141\127\113\116\077\215\070\254\184\009\047\221\065\031\220\024\221\199\118\051\123\035\001\187\129\161\049\031\115\142\009\134\064\173\193\154\020\170\110\161\158\200\176\233\033\080\079\038\064\175\136\174\231\237\248\200\247\212\219\249\217\249\220\246\072\126\183\155\251\234\008\060\085\237\096\077\170\191\063\168\198\160\197\124\180\217\128\086\111\068\187\027\061\079\221\134\198\215\162\249\153\212\096\057\053\153\230\121\042\207\016\008\235\239\150\191\161\222\240\159\065\175\173\162\247\206\161\023\175\163\055\067\079\093\069\047\111\162\183\015\161\215\039\055\216\083\083\240\238\082\188\124\026\222\190\058\193\083\055\147\009\151\146\017\039\144\025\139\200\144\241\193\098\085\175\156\114\158\154\078\038\030\065\070\158\069\102\238\008\114\234\086\050\246\026\050\247\012\050\248\080\050\121\106\112\088\169\117\176\102\045\127\251\050\091\102\049\107\214\050\123\094\199\044\122\071\224\169\247\048\187\046\103\150\157\196\108\059\136\089\055\033\097\177\114\158\170\117\169\010\015\169\099\153\217\011\152\225\027\153\233\023\049\227\223\229\114\042\190\179\157\209\141\190\028\053\245\195\081\177\063\196\069\092\197\166\125\044\166\156\075\195\134\131\181\026\194\089\001\208\238\053\192\034\004\058\133\226\198\134\186\051\122\236\079\068\166\249\066\100\242\175\192\245\139\209\133\125\042\042\198\221\136\126\049\091\205\090\002\107\134\215\176\181\046\043\089\001\224\066\117\054\166\090\079\000\093\078\040\125\048\058\053\061\020\233\245\037\120\062\030\241\249\092\020\160\247\035\246\118\194\245\004\002\107\129\215\176\089\033\144\103\081\025\067\003\028\128\145\095\077\008\093\075\115\126\052\058\105\125\030\142\049\215\199\034\003\126\058\010\226\123\105\142\203\104\152\117\004\086\119\208\176\181\132\064\165\069\165\019\067\028\076\064\110\198\252\177\209\239\137\174\225\065\106\190\147\030\120\036\010\182\143\071\053\126\063\161\117\001\003\107\037\167\214\105\222\178\090\107\008\036\005\064\024\170\243\057\033\031\135\177\175\038\152\062\018\153\251\179\158\166\113\031\124\038\234\237\251\024\012\087\016\108\027\009\172\057\041\203\106\173\154\134\001\048\220\091\254\022\051\200\055\049\080\227\064\250\064\020\150\015\068\061\252\040\060\119\242\239\007\248\217\245\220\118\019\191\187\216\027\002\225\096\205\235\169\048\084\231\160\201\070\052\186\002\205\238\067\067\223\083\159\069\235\091\209\254\092\106\241\074\106\019\046\171\213\030\000\178\060\229\066\117\026\061\182\146\158\187\128\030\124\063\061\249\072\144\083\015\210\195\239\164\167\055\211\227\007\211\243\157\057\007\107\154\167\252\003\085\055\222\093\135\151\047\195\219\247\226\245\199\060\077\063\079\038\220\065\070\108\035\051\086\144\033\251\007\203\106\111\060\229\047\042\238\064\181\128\076\060\129\140\220\078\102\222\079\134\250\158\122\136\172\189\137\236\061\147\044\094\074\054\187\101\181\214\003\064\150\167\220\129\106\006\051\102\045\051\231\098\102\208\221\204\036\063\167\190\192\236\186\147\089\246\122\102\219\106\102\157\059\000\182\231\056\000\164\029\168\157\167\038\051\179\015\099\134\159\205\076\127\047\051\254\097\102\254\206\248\206\158\139\026\243\233\072\252\031\070\005\255\042\164\227\237\240\205\052\236\081\108\045\093\001\225\106\155\032\171\089\059\188\000\056\012\035\159\207\230\119\055\197\255\118\180\105\253\044\042\244\179\112\253\069\084\240\039\017\248\094\078\046\023\210\176\203\189\016\200\027\172\073\205\234\015\213\133\020\049\014\200\055\209\136\247\211\164\223\143\182\210\095\193\243\215\017\167\031\155\217\055\009\130\216\092\111\225\207\111\199\176\069\250\033\080\075\176\166\053\171\027\170\126\000\108\096\171\191\134\160\138\013\244\173\040\192\126\002\199\152\235\047\205\236\123\024\236\195\156\186\046\162\097\087\018\002\251\005\203\074\158\005\208\111\086\055\084\093\000\172\096\075\126\003\039\148\251\048\212\083\212\252\057\122\224\167\081\079\062\065\019\223\197\070\123\046\127\018\092\230\133\192\200\026\131\053\109\081\245\135\170\011\128\163\009\213\043\009\170\079\070\039\194\175\071\039\194\031\153\217\051\158\167\126\064\032\124\140\129\118\041\193\113\036\033\224\150\149\172\096\173\117\081\245\003\224\112\066\117\027\033\116\015\097\255\221\168\127\127\142\158\207\242\239\239\242\179\123\184\237\054\126\247\240\224\000\144\039\088\211\022\085\055\084\023\161\201\233\104\244\110\052\219\137\134\079\163\233\051\104\252\117\052\191\141\026\108\161\038\254\001\192\095\086\122\147\083\067\232\037\183\252\047\163\215\206\165\247\238\162\023\159\160\055\253\156\122\138\030\190\143\158\126\003\061\190\194\059\000\184\101\037\207\002\232\015\000\127\168\238\135\103\087\226\225\139\240\244\135\241\248\247\240\188\203\169\159\144\009\015\145\017\215\144\025\027\130\003\128\091\086\122\155\083\110\168\186\229\127\009\153\184\149\140\188\131\204\252\038\025\234\114\234\087\100\236\227\100\238\077\100\240\038\050\121\097\176\172\228\061\084\037\013\085\183\252\047\103\214\092\200\236\185\151\089\244\100\144\083\063\099\118\125\142\089\182\131\217\118\028\179\206\029\000\058\106\060\084\085\090\084\199\049\171\015\098\118\111\102\150\223\194\108\255\042\179\254\223\158\138\239\240\159\081\131\252\037\218\018\094\192\108\143\018\002\059\104\242\141\108\087\221\009\195\042\143\177\124\097\195\001\112\010\091\213\205\108\212\223\032\156\254\016\109\208\127\143\194\225\031\145\240\127\130\252\019\108\093\183\176\221\158\206\115\130\174\009\242\014\171\074\194\246\176\085\111\229\004\114\039\069\126\138\226\255\025\158\127\139\244\251\045\013\252\056\033\112\061\193\122\188\215\004\189\029\086\105\075\213\092\078\069\039\210\172\055\016\000\059\049\252\239\224\024\115\125\137\166\125\146\048\123\031\027\227\022\111\001\156\094\197\201\058\207\082\229\015\128\205\156\254\110\231\148\242\029\066\255\069\120\198\061\240\123\204\245\053\066\224\070\078\172\039\097\206\121\193\176\106\205\105\044\127\169\114\167\170\089\012\128\099\049\243\117\004\192\099\152\234\055\081\255\254\021\174\177\167\158\039\176\030\033\004\182\019\172\235\189\005\176\030\195\202\095\170\252\001\176\138\112\188\132\063\073\062\064\208\199\225\255\071\244\252\059\255\254\037\063\123\128\219\094\194\239\174\074\088\000\171\029\086\213\044\085\110\000\172\071\155\237\104\245\008\218\061\143\150\255\064\219\223\160\245\099\104\127\029\181\056\150\218\204\242\254\090\149\119\088\057\079\181\006\075\213\060\122\236\036\122\238\070\122\240\107\244\228\239\189\156\122\145\222\253\014\189\124\059\189\189\057\088\000\243\014\171\172\191\084\076\247\006\192\022\188\252\062\188\253\036\094\127\201\203\169\223\145\009\059\201\136\027\200\140\019\201\144\185\117\024\086\105\075\149\059\252\029\079\054\094\079\086\062\078\118\254\214\203\169\063\147\177\079\145\185\119\146\193\091\201\228\158\042\015\170\121\150\042\119\248\091\195\172\185\140\217\243\041\102\209\211\204\038\151\083\127\096\118\125\131\089\118\051\179\237\148\132\005\176\150\131\106\150\167\220\082\213\205\204\222\200\012\223\193\076\127\148\025\255\002\158\250\167\022\000\045\000\090\000\180\000\104\001\208\002\160\005\224\101\186\000\232\041\128\234\135\149\158\002\208\083\000\122\010\064\079\001\232\041\000\061\005\176\203\060\005\160\023\001\086\023\172\122\017\160\094\004\168\023\001\234\069\128\122\017\160\094\004\184\075\189\008\080\111\003\172\126\176\234\109\128\122\027\160\222\006\168\183\001\234\109\128\122\027\224\046\243\054\064\125\016\080\245\067\064\031\004\164\015\002\210\007\001\233\131\128\244\065\064\249\115\074\031\004\212\199\062\008\072\031\005\092\185\097\245\081\192\250\040\096\125\020\176\062\010\088\031\005\172\143\002\222\229\062\010\088\095\006\084\125\096\233\203\128\254\171\105\222\176\242\205\229\135\171\190\012\168\049\158\210\151\001\213\223\083\250\050\160\250\212\095\095\006\084\156\167\082\191\012\072\095\007\092\221\192\242\131\064\095\007\156\143\107\154\166\174\105\155\229\107\054\245\117\192\245\209\180\146\167\244\117\192\141\241\148\190\014\184\056\079\245\249\175\003\030\002\006\067\176\053\032\153\054\164\242\144\205\010\002\039\176\035\238\066\118\016\220\066\158\109\158\153\090\018\004\237\141\168\213\052\173\107\006\103\050\199\051\141\171\211\052\107\240\215\067\211\052\131\245\175\160\233\224\064\211\254\009\033\213\008\077\195\208\106\241\052\109\171\066\211\112\065\045\067\211\214\004\077\251\162\167\090\251\128\167\178\052\237\151\083\211\178\234\095\041\167\066\079\181\148\228\169\254\053\122\170\175\231\212\160\148\156\170\199\064\109\132\167\006\246\085\079\237\006\169\022\143\092\146\152\245\042\126\053\002\135\228\091\082\224\243\108\052\215\080\224\080\228\044\174\073\154\214\211\080\213\052\067\168\105\022\215\189\011\170\191\052\045\086\083\121\234\229\093\127\105\090\190\167\246\076\225\218\040\077\147\150\129\255\225\186\155\071\106\207\012\130\245\038\090\013\241\061\082\184\037\241\044\138\107\248\024\245\224\042\077\155\083\211\164\197\181\026\174\205\170\105\209\092\251\154\166\242\148\052\109\070\077\051\061\149\116\227\162\204\084\013\241\090\209\044\092\155\133\167\184\170\254\205\194\181\089\120\138\171\234\223\103\184\134\055\040\146\088\111\046\162\108\062\181\136\093\054\167\102\215\180\153\184\170\254\210\180\025\120\054\019\087\213\191\129\060\203\038\034\008\130\032\008\066\009\040\157\128\032\008\130\032\008\197\163\116\002\130\032\008\130\032\020\143\210\009\008\130\032\008\130\080\060\074\039\032\008\130\032\008\066\241\040\157\128\032\008\130\032\008\197\163\116\002\130\032\008\130\032\020\143\210\009\008\130\032\008\130\080\060\074\039\032\008\130\032\008\066\241\040\157\128\032\008\130\032\008\197\163\116\002\130\032\008\130\032\020\143\210\009\008\130\032\008\130\080\060\074\039\032\008\130\032\008\066\241\040\157\128\032\008\130\032\008\197\163\116\002\130\032\008\130\032\020\143\210\009\008\130\032\008\130\080\060\074\039\032\008\130\032\008\066\241\040\157\128\032\008\130\032\008\197\163\116\002\130\032\008\130\032\020\143\127\001\006\010\072\069\056\137\028\068\000\000\000\000\073\069\078\068\174\066\096\130"},["Lightning"]={File="lightning.png",Data="\137\080\078\071\013\010\026\010\000\000\000\013\073\072\068\082\000\000\002\000\000\000\000\064\008\006\000\000\000\108\191\207\191\000\000\046\050\073\068\065\084\120\156\237\157\009\152\157\069\149\254\027\066\200\214\073\186\211\089\058\077\186\059\123\210\157\125\035\132\132\132\064\032\004\016\008\001\007\100\011\187\138\162\040\040\127\069\081\113\001\023\100\132\065\024\096\068\029\112\070\064\112\004\070\103\064\054\005\020\080\020\005\196\081\080\100\083\096\144\205\036\036\169\185\215\255\175\124\094\015\085\223\253\110\247\237\123\233\166\120\158\243\132\238\164\111\127\117\190\247\156\243\158\165\170\234\156\115\117\073\146\036\073\146\036\073\146\055\151\212\252\001\146\036\073\146\036\073\146\036\213\151\154\063\064\146\036\073\146\036\073\146\164\250\082\243\007\072\146\036\073\146\036\073\146\084\095\106\254\000\073\146\036\073\146\036\073\146\234\075\205\031\032\073\146\036\073\146\036\073\082\125\169\249\003\036\073\146\036\073\146\036\073\170\047\053\127\128\036\073\146\036\073\146\036\073\245\165\230\015\144\036\073\146\036\073\146\036\169\190\212\252\001\146\036\073\146\036\073\146\036\213\151\154\063\064\146\036\073\146\036\073\146\164\250\082\243\007\168\144\108\099\164\214\207\147\164\119\072\194\077\146\174\074\194\077\146\174\200\027\010\055\053\127\128\010\042\051\036\181\126\190\222\040\111\006\253\037\220\244\188\062\107\253\076\213\092\107\095\095\115\053\117\089\235\103\170\230\090\107\190\230\090\043\165\018\010\221\054\034\111\008\005\247\018\121\051\005\196\109\074\096\167\175\174\187\022\184\233\075\058\076\184\073\184\233\115\184\169\181\114\042\161\208\126\200\118\136\255\218\042\184\214\207\253\070\020\107\116\111\056\128\246\208\122\019\110\018\110\186\138\027\139\157\132\155\174\225\038\150\184\245\037\029\198\112\211\047\003\055\085\093\119\173\021\212\029\133\122\003\236\239\156\219\222\072\127\049\206\190\004\168\186\128\243\237\202\186\098\014\060\015\064\107\189\254\158\196\078\012\055\189\121\221\033\029\084\010\123\033\034\101\131\098\111\215\095\041\220\244\127\019\224\166\082\058\140\145\040\139\157\190\224\115\098\184\177\082\211\053\215\090\073\221\085\104\209\000\007\058\231\006\025\025\040\198\217\087\140\050\079\217\172\212\250\074\057\240\254\226\220\178\028\091\173\117\209\021\221\089\220\012\008\096\103\160\033\002\125\201\017\117\167\228\154\007\055\125\145\128\235\122\253\058\243\224\166\183\175\059\047\118\202\253\249\080\048\236\139\201\155\093\111\255\128\207\025\152\003\055\061\190\238\090\043\170\059\010\029\128\034\135\056\231\134\058\231\134\033\197\255\175\119\206\013\022\005\247\102\064\149\091\054\203\035\214\129\135\002\162\005\104\111\214\159\013\254\030\055\245\130\157\188\184\233\109\107\207\194\078\057\152\177\217\091\041\034\053\032\226\216\106\173\147\114\117\183\173\073\054\006\011\110\134\246\016\110\186\018\108\123\010\055\022\059\229\098\038\011\055\030\047\131\145\082\201\091\173\049\081\046\110\066\177\074\177\051\196\224\038\150\176\118\133\108\229\250\217\186\094\160\216\144\066\007\162\188\162\227\110\116\206\141\112\206\141\068\154\248\222\048\254\205\160\018\070\153\181\254\238\050\224\074\174\061\079\185\053\203\080\067\159\161\134\024\114\108\022\160\219\245\050\131\012\025\226\096\214\214\000\110\154\144\017\130\155\122\116\050\192\024\101\041\236\148\227\020\171\129\155\208\123\143\181\120\098\206\125\219\018\014\220\018\041\175\191\044\219\171\053\046\202\177\059\037\141\197\117\013\023\159\163\184\025\094\038\110\186\042\213\092\123\008\059\229\144\072\139\155\088\226\054\060\064\194\173\014\123\131\207\137\145\070\031\171\188\207\241\210\032\184\025\156\065\154\123\012\059\117\111\112\197\198\130\127\061\202\043\026\224\024\231\220\088\231\092\011\050\150\239\141\228\223\012\141\000\170\171\025\080\181\140\210\174\061\086\054\211\082\253\118\017\099\237\103\002\127\200\016\213\177\041\064\053\032\246\022\018\016\194\205\000\214\058\156\181\141\118\206\053\011\118\020\055\141\001\220\116\197\040\243\100\221\061\185\246\060\253\199\024\102\066\132\049\011\055\077\134\076\089\219\243\191\231\141\140\027\171\191\237\012\105\108\004\031\222\231\140\005\067\138\027\159\120\132\170\001\121\176\147\183\202\087\045\159\099\177\147\007\051\121\112\211\096\018\183\080\242\054\048\064\002\106\141\143\188\184\081\210\232\099\149\247\057\205\021\198\077\022\102\050\113\083\215\003\206\188\082\204\213\130\081\021\218\136\050\139\142\187\213\057\055\222\057\055\001\041\254\127\027\127\055\026\144\149\082\174\085\082\022\160\179\126\174\167\012\177\191\176\201\208\188\131\047\185\134\008\129\026\177\150\108\109\038\060\010\064\054\139\099\027\109\002\098\079\146\128\158\194\141\086\140\026\088\079\113\125\227\156\115\237\130\029\143\155\029\208\067\019\193\045\132\155\152\211\139\225\165\090\083\191\049\210\056\064\112\050\176\012\204\168\243\015\225\166\009\220\088\034\213\204\247\213\246\148\128\247\052\110\042\161\063\013\254\195\036\217\216\001\156\120\236\180\227\131\044\110\108\053\032\228\115\074\097\038\022\104\123\018\055\219\006\252\133\149\082\152\177\062\039\132\027\031\012\091\208\221\014\129\228\173\062\066\002\042\177\246\158\196\141\143\085\067\003\177\170\093\068\113\163\107\014\225\166\020\209\010\013\084\150\028\200\173\171\160\098\203\205\166\243\124\078\072\161\035\080\216\056\028\247\100\231\220\052\231\092\007\082\252\255\041\252\093\043\160\202\163\220\126\025\070\168\128\238\233\137\213\208\218\189\001\197\230\029\134\152\030\090\200\104\007\074\169\127\168\100\194\163\208\081\204\177\181\160\111\239\204\007\087\152\004\084\002\051\033\220\132\130\255\040\214\089\092\219\036\231\220\084\231\220\116\196\227\102\034\122\024\203\191\111\016\242\051\032\035\011\010\097\038\107\234\183\167\028\154\173\122\104\123\071\197\098\070\009\193\246\198\249\235\103\104\005\197\019\169\054\067\164\218\249\126\051\182\055\092\072\064\165\042\001\149\194\077\072\119\026\252\135\011\105\108\003\031\083\192\075\008\055\045\224\070\171\072\118\216\203\098\039\068\184\098\085\190\158\198\141\029\174\246\126\103\136\096\198\250\026\059\200\103\019\141\024\110\218\193\204\068\196\038\111\141\021\038\001\149\196\076\222\088\213\140\031\245\177\106\042\152\153\202\215\019\075\036\172\214\231\100\145\244\208\123\200\220\105\080\087\001\197\150\202\156\243\246\139\066\159\019\083\104\027\014\188\024\240\231\058\231\118\118\206\173\068\138\255\063\207\057\215\137\130\199\231\048\074\171\096\171\208\044\022\092\073\163\244\063\223\207\172\189\222\204\059\132\202\173\195\003\132\096\176\024\112\125\032\240\055\139\033\122\199\102\001\170\068\170\169\066\036\032\246\190\187\139\155\080\240\247\037\184\209\172\117\034\235\155\229\156\091\228\156\219\197\057\183\220\057\183\068\112\051\005\220\236\016\048\202\065\129\044\168\127\006\102\108\198\157\213\082\168\132\019\223\078\214\062\216\148\233\027\165\103\221\096\122\175\022\051\131\013\233\180\132\113\028\058\082\034\213\193\159\083\249\126\059\058\244\068\042\070\002\186\226\112\075\225\166\220\132\036\043\248\183\176\214\034\046\102\056\231\230\131\151\165\206\185\197\006\055\019\208\077\168\026\048\048\016\212\045\102\006\074\240\181\067\149\149\222\161\146\069\026\135\072\127\190\065\196\246\235\149\072\014\050\164\065\103\038\212\223\140\151\096\216\129\238\058\193\142\213\225\136\010\144\128\238\226\038\207\231\217\088\213\036\164\113\050\235\156\141\207\217\201\057\183\035\177\171\211\036\172\205\252\108\131\204\006\196\136\150\077\238\006\025\219\045\053\144\187\077\093\055\020\027\082\104\172\020\145\119\232\104\091\099\136\161\224\223\142\194\138\014\124\087\231\220\209\133\127\251\201\130\178\047\070\062\229\156\059\206\057\183\059\010\158\022\000\212\240\128\114\099\025\115\140\005\087\122\187\161\013\254\177\222\099\168\220\058\026\003\107\050\206\093\165\209\148\108\199\073\038\092\212\209\076\028\217\098\156\155\005\104\059\191\115\036\014\032\214\014\200\090\119\214\251\182\184\201\139\153\144\003\215\224\239\075\112\173\172\181\019\003\060\200\057\247\129\130\126\191\080\248\055\255\088\248\249\079\128\155\061\208\195\116\200\066\171\100\178\013\018\044\007\153\224\062\048\146\053\197\178\238\001\021\114\230\049\039\084\111\130\246\024\211\123\084\204\140\048\206\125\152\113\254\033\194\056\073\136\212\066\231\220\050\236\113\023\156\220\044\099\123\163\035\036\032\207\186\075\225\166\095\009\220\228\073\054\052\000\250\224\239\043\070\019\192\067\049\240\175\113\206\157\088\120\174\143\021\222\247\217\206\185\143\056\231\142\117\206\237\201\223\119\160\027\173\034\233\112\169\173\186\132\130\102\104\151\193\016\227\115\186\075\032\099\193\127\176\012\172\121\127\049\090\100\020\182\160\195\143\090\145\028\102\006\222\070\074\235\196\227\102\058\193\112\049\073\219\106\236\110\025\182\215\065\208\108\003\115\165\072\064\108\237\121\112\019\107\209\229\033\145\177\088\229\131\127\059\036\167\184\214\021\206\185\183\057\231\222\007\102\138\190\103\061\184\089\032\107\110\151\132\085\099\085\041\162\053\212\216\173\029\200\013\198\170\186\028\138\205\107\060\121\075\017\165\006\213\236\208\136\015\254\170\208\249\056\240\127\114\206\061\224\156\123\201\057\183\025\121\217\057\247\080\225\223\126\005\005\047\193\233\171\081\142\052\070\169\129\125\072\064\169\033\022\028\154\088\237\138\051\207\202\064\134\073\203\067\123\072\182\220\218\106\122\104\222\080\085\198\152\210\155\058\240\098\064\124\139\115\238\004\231\220\135\010\207\243\113\231\220\233\232\111\149\033\082\089\036\032\047\118\242\226\038\086\054\143\245\193\180\124\233\131\255\024\244\051\153\181\022\013\238\204\130\227\185\205\057\247\076\097\157\027\010\107\222\084\048\204\023\157\115\015\023\244\242\117\244\176\140\108\079\141\114\180\024\229\048\019\216\235\035\152\105\020\081\236\116\119\155\106\169\012\068\179\174\029\208\129\111\241\180\241\245\056\214\213\108\156\187\023\239\252\155\141\003\247\184\041\086\219\014\116\206\189\183\176\158\207\098\143\231\058\231\078\043\216\229\058\028\188\183\189\188\036\160\187\184\137\013\171\197\050\062\235\115\134\152\224\063\145\053\020\241\240\206\002\038\174\114\206\253\218\057\247\231\130\019\127\213\057\247\191\206\185\007\011\126\233\074\254\126\087\116\163\085\164\049\066\206\135\155\224\062\212\096\070\007\113\155\228\255\237\064\110\119\166\228\067\193\127\160\172\093\135\171\061\118\090\003\152\025\035\152\209\170\228\072\131\155\054\169\188\205\070\151\255\128\175\185\168\064\008\254\173\096\103\255\090\088\219\231\177\189\221\248\119\062\241\200\034\001\121\003\117\057\184\041\133\153\172\068\213\007\255\241\172\119\033\107\061\191\064\030\127\084\088\223\147\096\230\025\098\087\017\055\239\150\053\079\021\210\220\044\100\171\193\144\115\235\099\070\136\238\237\080\165\250\156\191\195\077\093\023\021\027\082\104\214\222\206\080\025\043\107\080\109\160\004\064\101\083\211\200\046\078\196\129\191\086\112\054\175\016\240\239\064\030\132\016\108\045\056\167\159\019\204\086\069\140\114\164\201\126\134\007\148\058\082\130\168\006\214\208\196\106\057\123\128\099\076\050\212\123\108\053\243\014\211\069\180\151\052\222\056\119\063\092\163\125\090\095\178\157\073\224\095\071\054\243\029\231\220\175\010\096\124\142\096\248\039\244\119\185\115\238\024\254\109\071\009\018\144\133\157\152\211\141\237\037\015\245\024\179\122\097\074\026\067\193\127\014\107\045\026\220\011\005\022\190\165\144\241\255\193\057\247\019\231\220\143\089\187\199\205\035\056\163\125\248\057\107\148\250\254\027\077\160\111\050\193\115\140\200\104\193\092\214\182\177\188\153\077\086\171\076\179\174\137\082\114\157\042\152\153\196\186\218\013\102\090\100\056\171\085\062\067\113\115\112\225\119\126\186\144\241\223\140\030\095\197\030\055\224\220\110\033\211\217\131\159\137\145\128\082\062\167\187\184\201\154\217\176\062\039\020\252\103\224\063\138\004\231\183\238\255\255\247\002\036\224\001\190\247\050\223\127\020\018\116\032\073\202\116\211\227\029\035\142\121\132\009\244\035\077\165\102\172\217\105\096\007\114\179\182\202\229\201\136\099\173\178\081\226\115\198\011\118\038\103\096\166\197\060\111\139\105\045\078\069\143\069\220\188\021\093\254\016\095\179\025\221\021\237\238\047\216\222\037\004\205\249\252\172\039\001\058\019\144\229\115\098\201\065\022\110\180\018\108\219\187\033\081\159\099\099\213\120\222\125\049\249\124\079\033\233\184\147\036\163\040\079\057\231\126\035\054\083\252\239\247\005\125\093\090\072\064\014\033\190\117\152\022\154\190\255\016\209\026\035\003\149\058\084\217\098\006\114\095\055\212\092\151\083\177\089\172\057\107\072\045\052\172\150\103\080\173\222\004\064\207\166\138\025\197\169\024\223\022\020\123\054\165\219\131\145\099\105\009\220\140\130\139\076\253\171\056\255\121\124\142\026\101\179\123\125\198\060\090\024\112\139\004\209\113\226\036\067\219\013\187\178\007\216\150\224\212\009\105\239\177\147\076\124\039\233\091\047\005\048\115\048\176\233\198\185\251\225\154\073\050\184\052\147\242\254\126\005\163\251\104\225\115\190\143\142\028\129\255\049\130\225\239\209\095\209\048\127\009\073\088\097\072\128\206\004\232\186\067\216\137\057\221\088\025\043\107\192\049\107\224\072\003\160\239\191\021\245\118\056\065\201\129\159\075\200\092\143\160\052\119\124\225\249\206\042\232\247\187\232\161\232\140\174\043\056\248\035\209\151\026\229\056\179\005\108\116\160\061\051\078\178\238\054\033\102\059\136\081\054\070\244\087\014\110\124\240\087\039\212\108\178\174\025\232\096\033\120\089\192\215\051\089\151\197\204\004\025\206\154\044\159\177\136\074\081\177\130\114\059\129\111\011\001\255\103\216\099\145\080\061\193\247\139\153\206\215\156\115\007\144\221\076\070\047\163\140\051\202\202\188\066\014\055\132\155\172\146\185\037\145\253\003\073\075\189\025\020\245\193\127\013\036\184\104\011\207\023\124\200\183\089\255\137\084\200\222\065\219\241\070\254\254\053\124\207\059\176\207\025\166\199\187\131\096\167\089\048\179\131\096\198\087\249\198\071\006\114\237\014\149\088\245\049\043\121\179\237\034\223\042\211\030\253\116\048\050\027\031\051\091\048\227\135\031\039\073\053\114\188\084\039\125\162\209\009\222\246\129\016\222\129\109\189\134\175\041\126\125\061\118\247\083\124\209\022\008\194\219\193\108\136\004\012\202\017\168\109\114\144\133\155\044\095\019\155\245\209\061\254\054\248\047\197\103\254\129\181\222\093\240\075\095\042\036\025\239\007\027\239\037\118\221\072\178\085\092\243\093\196\055\095\069\154\010\014\219\003\228\188\197\036\119\090\025\182\067\149\227\076\027\243\111\250\171\043\083\177\177\076\189\222\244\125\154\076\025\194\246\139\178\006\213\134\073\249\178\069\130\127\049\240\125\184\000\138\167\097\224\255\012\075\092\074\096\159\133\204\147\210\228\057\048\202\173\004\186\019\096\101\106\148\202\100\199\025\199\173\083\170\147\140\147\028\047\070\169\131\098\177\189\227\089\012\053\086\126\156\192\218\231\145\133\028\141\017\157\011\152\206\166\220\090\012\082\123\083\090\091\032\134\058\003\081\189\236\079\121\255\070\201\132\139\001\241\223\169\150\188\011\061\157\140\254\110\194\209\023\013\243\002\074\085\089\036\096\251\028\089\122\022\110\074\013\056\218\202\146\029\056\210\000\056\133\064\087\116\212\247\177\214\027\112\222\187\225\092\188\099\155\007\054\246\071\015\247\067\022\138\127\126\144\094\165\239\107\079\050\142\185\053\096\132\030\047\083\068\038\027\131\110\014\056\243\082\213\020\075\194\067\025\072\187\012\172\237\132\243\045\098\231\020\240\082\124\183\071\065\002\119\133\224\204\001\051\157\050\152\053\131\239\047\230\051\078\197\089\191\064\230\086\036\134\255\194\103\030\069\006\115\056\191\231\050\178\227\162\237\253\023\153\223\108\169\004\232\096\096\104\074\222\250\154\024\110\236\096\108\150\175\177\189\247\193\226\192\053\000\250\224\191\015\037\255\173\016\156\051\248\222\078\100\167\115\249\115\103\116\121\006\036\104\043\107\255\012\118\169\125\237\137\130\157\246\000\102\116\016\119\122\198\064\238\040\235\204\203\196\077\168\098\212\042\061\250\185\036\026\069\194\119\040\068\249\016\190\222\013\029\204\019\204\104\085\178\083\134\108\087\131\183\235\032\132\155\209\229\133\248\154\131\249\204\253\241\099\069\219\187\149\160\249\063\244\204\023\161\131\054\158\179\209\036\092\022\059\033\130\151\133\027\123\048\207\208\008\025\208\033\205\193\038\081\109\145\224\191\012\223\092\244\153\127\164\042\116\040\073\219\034\048\179\144\216\181\031\254\248\022\214\092\140\111\095\038\097\093\004\014\167\026\114\062\222\196\037\221\149\210\105\134\042\237\064\238\104\213\095\157\040\214\247\089\108\127\114\251\128\066\173\033\054\154\190\079\139\145\177\210\047\178\142\221\150\221\117\191\237\004\041\165\156\009\195\126\146\255\247\061\147\233\194\068\085\025\179\080\112\049\152\253\055\206\255\017\134\189\246\226\037\116\154\236\103\146\113\220\126\123\161\015\162\179\249\115\134\153\088\109\205\225\204\099\012\085\153\164\207\064\188\019\234\192\185\028\075\022\242\000\070\180\145\114\210\043\000\166\024\164\174\045\124\198\231\048\182\183\001\172\053\056\160\003\169\146\020\051\149\255\132\113\058\074\081\151\017\016\247\066\207\011\048\236\005\232\111\045\165\222\095\003\208\203\024\176\180\237\128\225\146\117\149\202\210\117\058\088\113\099\015\116\210\210\151\117\236\182\119\170\019\234\062\000\206\035\240\253\028\157\093\138\094\230\155\204\119\178\169\144\044\193\025\093\077\182\242\071\122\149\007\019\012\103\137\113\077\145\159\159\042\152\153\073\240\156\143\046\231\075\165\102\154\204\164\180\068\156\121\040\043\206\042\063\170\019\154\202\218\247\133\048\022\179\214\095\144\153\063\067\117\231\103\144\192\011\025\072\058\018\221\236\129\109\237\078\176\059\156\207\184\014\172\057\028\243\197\180\134\118\199\081\205\149\076\113\033\223\047\246\196\191\071\064\252\001\132\125\086\160\029\160\062\103\064\000\051\118\027\098\008\055\246\096\030\059\020\171\085\037\173\054\233\129\098\062\000\250\224\127\045\235\189\009\130\179\088\222\223\148\000\110\022\019\036\191\130\157\022\237\243\026\108\111\133\012\213\078\151\086\204\052\019\052\231\162\079\191\203\096\009\095\207\022\018\049\062\228\204\051\246\142\151\154\175\106\150\106\217\076\002\255\122\006\100\191\067\246\250\019\050\212\027\072\190\252\240\227\001\036\039\190\034\185\011\095\031\068\182\123\037\120\243\254\230\034\116\185\043\118\049\139\223\233\237\101\009\063\123\033\068\243\073\136\231\194\064\172\026\150\081\085\246\184\177\007\086\105\217\060\214\102\137\237\172\178\187\169\108\162\234\131\255\103\169\024\253\026\219\218\085\098\213\084\241\021\211\165\034\187\142\004\235\009\072\210\173\016\235\189\100\168\086\137\086\135\096\198\015\111\047\071\247\126\168\114\057\122\155\041\213\132\086\221\214\093\103\216\149\006\049\059\177\058\040\192\164\116\058\093\135\212\038\024\209\082\068\104\232\072\007\213\090\164\124\217\001\168\062\001\024\030\037\187\216\201\024\067\155\201\222\199\011\147\157\071\016\187\012\070\086\044\239\126\147\160\183\074\074\232\030\132\179\248\122\001\096\092\137\051\088\135\003\091\071\096\181\019\171\237\017\103\158\197\080\109\249\209\103\032\222\009\237\078\089\250\065\156\232\043\024\209\125\244\173\031\000\048\127\193\192\254\130\177\253\024\231\094\012\096\223\162\036\249\016\153\252\086\254\205\021\148\216\118\023\050\052\077\178\085\015\080\063\236\117\034\142\096\011\186\092\025\032\001\013\001\246\172\153\150\053\196\216\112\099\214\128\163\029\058\242\248\209\045\070\126\080\244\088\002\095\209\024\191\072\096\155\041\196\173\205\100\240\030\055\211\192\192\026\102\001\030\199\040\239\192\241\173\197\209\045\004\003\115\249\115\033\186\218\157\140\230\112\116\252\110\254\060\012\131\094\044\070\025\114\230\131\035\184\137\245\172\125\240\247\132\121\049\065\231\063\008\068\014\236\060\003\094\254\036\253\199\215\032\056\247\131\153\175\211\030\249\010\065\255\062\249\140\162\051\254\006\107\089\201\186\045\145\210\237\093\243\009\016\095\067\127\119\066\162\044\009\024\081\162\050\168\219\016\045\110\218\002\229\114\235\107\116\114\125\132\100\127\062\024\180\152\000\184\047\107\119\252\185\086\006\097\039\202\239\008\225\102\054\239\255\035\096\207\049\092\122\062\100\116\181\108\031\220\145\063\151\225\176\015\132\084\157\138\207\059\027\251\127\031\025\164\215\249\244\144\051\207\056\115\032\054\095\101\119\086\205\129\004\126\001\223\178\129\231\223\196\255\191\198\215\091\100\248\241\123\036\039\095\164\098\120\046\095\223\074\191\219\129\183\171\041\125\043\110\166\072\102\059\073\218\077\126\135\215\071\249\140\167\209\193\002\126\166\205\148\180\109\144\030\018\168\046\142\146\228\212\086\236\098\190\102\164\033\145\118\054\204\251\156\009\038\248\255\005\253\157\040\237\195\201\082\113\110\115\175\159\201\154\005\073\060\005\178\236\091\107\223\004\015\007\131\145\021\004\246\093\241\037\007\209\190\044\086\199\207\163\221\253\111\216\220\121\124\222\254\050\144\171\187\043\154\234\096\105\218\103\177\083\242\177\073\085\221\222\209\022\056\148\167\083\202\137\182\095\100\135\142\180\151\049\129\127\059\019\176\156\067\208\046\102\029\039\241\172\211\076\057\204\247\097\149\217\249\096\224\063\107\119\122\050\015\075\031\248\114\148\123\056\142\106\063\140\253\048\126\215\199\200\116\174\165\068\243\067\128\125\013\217\246\177\060\163\014\138\197\246\142\135\024\170\110\243\211\224\063\147\204\253\050\006\211\094\038\011\057\027\035\058\156\044\223\151\117\063\199\051\221\143\177\109\114\127\255\223\022\062\231\065\166\109\079\054\219\150\166\152\158\145\005\232\052\254\237\033\232\097\011\122\089\001\240\237\186\067\019\171\013\198\112\044\110\116\047\121\135\123\253\128\099\108\232\072\007\142\060\233\091\132\158\030\034\240\157\067\192\238\048\153\119\115\006\110\038\067\194\150\049\200\115\007\065\236\127\121\023\231\162\251\099\201\150\142\231\235\079\081\022\255\046\089\083\017\183\191\227\207\123\048\232\015\131\181\133\025\206\188\020\110\180\103\173\193\127\041\211\213\030\231\191\165\140\253\025\050\138\083\040\057\126\022\018\120\039\125\074\079\034\183\242\126\183\242\245\006\062\227\106\156\240\106\131\155\009\166\021\210\026\176\227\061\040\107\190\198\236\192\129\066\002\116\155\101\163\084\004\099\219\016\067\184\209\193\088\235\107\218\012\102\180\247\174\039\137\078\033\120\239\015\113\114\172\121\031\158\117\178\148\081\189\207\025\099\112\211\206\191\243\091\077\143\198\119\188\132\077\254\002\231\124\014\239\232\003\180\013\062\143\195\190\025\027\125\026\159\247\042\063\251\036\019\228\023\241\153\075\101\135\074\040\113\043\149\017\015\055\237\034\079\152\143\036\195\223\192\239\254\009\173\193\243\033\005\023\064\000\111\035\017\241\009\197\086\042\108\175\242\179\030\067\079\241\121\167\067\166\231\155\096\216\038\049\192\038\111\029\232\240\084\072\235\147\248\173\005\018\171\124\251\213\110\127\214\106\178\221\141\096\113\051\205\180\089\180\189\107\119\086\233\172\143\255\060\191\181\120\057\126\248\085\170\107\235\101\136\209\199\042\221\061\209\108\112\227\215\188\144\118\217\165\172\219\129\135\219\032\231\231\019\216\191\012\150\110\149\225\237\141\098\183\254\157\060\129\047\250\016\182\171\187\043\090\234\120\073\239\017\018\096\167\228\181\071\210\036\153\186\110\239\240\067\106\190\095\184\130\236\122\021\076\101\009\202\136\013\029\105\047\163\131\108\234\045\000\254\085\022\248\246\028\047\095\095\188\047\007\235\161\065\075\112\212\223\166\162\176\021\229\222\071\159\242\006\156\251\061\084\027\254\044\083\170\091\112\096\091\036\219\126\144\064\120\152\048\189\137\166\037\016\099\168\154\213\104\249\113\038\193\225\026\126\215\067\004\149\181\024\254\124\233\091\207\149\061\216\123\099\192\167\051\031\112\037\217\203\053\004\164\179\100\191\242\002\115\000\069\091\009\199\166\014\114\029\243\020\155\113\008\043\204\186\199\006\038\086\099\219\130\252\251\158\067\208\246\123\201\087\176\086\223\163\247\213\009\157\066\014\013\028\249\242\229\105\056\168\151\008\124\075\133\168\140\019\108\135\152\189\078\065\079\228\231\188\081\094\036\125\237\013\024\215\131\180\024\030\230\235\151\037\128\110\000\103\207\242\231\070\176\243\028\217\246\123\112\028\234\204\199\070\050\155\208\156\204\104\105\149\117\160\183\115\248\252\151\112\222\239\192\249\250\129\209\133\096\117\025\088\248\007\158\227\115\096\230\187\056\149\155\009\128\231\082\202\095\195\207\218\131\075\044\145\210\054\160\058\200\093\041\235\110\230\179\215\006\002\171\086\120\116\039\133\058\074\197\205\108\169\186\044\051\007\243\168\175\153\100\170\074\058\223\227\135\221\022\064\112\191\043\193\127\013\239\070\137\202\040\169\034\088\127\163\167\190\077\195\062\247\198\246\238\134\140\058\124\218\179\084\094\158\199\151\248\064\250\050\193\238\087\100\145\015\227\163\055\161\187\095\144\008\172\177\206\060\112\230\128\086\083\124\233\186\193\180\139\252\206\170\119\050\132\231\008\252\103\211\247\223\011\092\237\194\159\171\201\058\253\240\227\215\104\177\222\139\029\220\199\215\151\144\092\238\007\222\236\048\100\139\004\214\081\129\119\061\065\158\237\020\252\244\227\084\211\052\009\028\103\130\180\014\113\135\118\035\120\220\044\128\096\236\076\092\088\104\090\116\161\157\085\173\082\173\156\040\153\251\042\206\018\249\011\193\255\040\222\253\148\064\172\242\216\009\157\203\050\065\206\013\216\141\117\255\007\120\216\012\062\054\225\071\052\046\189\072\188\186\007\221\095\079\101\230\094\244\182\021\159\112\037\149\164\005\172\113\188\039\000\143\227\004\022\153\041\121\059\177\218\034\153\186\006\254\005\040\225\072\178\155\243\201\174\047\103\000\226\099\004\240\181\056\002\045\187\235\160\218\124\254\254\004\122\079\155\001\213\241\252\221\020\083\165\008\005\087\237\209\248\222\158\002\202\247\070\207\068\089\079\070\152\211\243\084\009\238\032\136\094\134\003\187\020\086\127\063\198\186\025\197\159\206\179\135\246\142\055\153\236\166\193\004\027\095\126\156\133\142\110\228\089\110\161\148\187\179\244\157\167\004\202\173\211\101\096\107\071\130\202\158\100\047\123\083\253\208\019\018\167\202\059\214\237\073\010\206\016\145\242\207\184\014\189\188\198\187\094\041\235\030\095\034\075\247\134\227\113\179\027\213\140\211\100\047\249\005\004\238\247\065\174\246\196\072\117\114\093\123\097\126\224\200\151\047\159\033\083\255\164\004\127\123\034\164\061\003\194\158\148\232\131\235\120\049\202\149\056\202\203\113\146\079\131\001\159\169\061\013\033\248\062\149\150\115\193\217\255\163\156\121\030\006\253\024\239\247\113\190\183\119\192\153\199\112\211\104\202\143\126\159\250\074\136\223\171\124\254\089\050\235\050\067\178\156\169\130\153\078\009\162\158\016\236\143\131\063\144\032\179\139\124\070\022\110\026\012\153\026\105\108\175\003\251\184\024\167\117\019\191\103\174\100\073\109\129\170\096\171\041\149\206\016\220\028\194\052\245\089\100\209\231\224\127\078\192\142\086\072\159\185\195\232\096\154\004\131\229\084\252\238\194\254\191\041\193\127\162\105\085\216\190\112\008\055\045\082\013\152\001\118\015\005\211\223\193\167\253\142\202\203\111\241\037\223\163\237\242\041\112\127\060\089\228\113\004\210\047\097\115\175\240\142\175\102\253\243\003\137\155\197\205\112\147\017\235\128\241\098\062\255\081\002\216\055\008\252\075\133\124\119\004\250\206\126\248\113\015\169\154\174\167\058\185\150\247\179\200\244\159\219\050\178\118\245\139\170\195\169\224\243\084\170\155\191\203\217\006\182\021\204\025\050\155\114\008\213\132\051\153\111\250\056\058\063\130\247\190\068\230\053\166\025\159\059\069\252\215\066\214\122\057\049\227\126\009\254\182\058\163\231\056\212\007\112\051\074\214\172\213\128\125\121\182\127\134\156\222\077\096\255\001\088\186\132\118\209\073\188\131\181\036\207\007\240\245\105\084\014\188\207\249\017\195\151\069\253\077\247\045\128\063\226\140\078\227\165\118\154\178\176\078\171\234\246\142\249\056\141\119\001\222\159\194\052\054\009\163\125\141\076\250\127\008\184\255\196\203\060\002\103\179\006\057\016\086\249\101\134\245\028\128\063\138\192\165\189\159\172\050\169\029\254\176\131\026\058\029\189\022\048\125\145\222\201\149\188\204\243\112\036\039\210\123\089\003\112\118\005\216\251\064\118\062\069\073\115\035\224\188\144\023\102\247\142\107\255\218\030\174\050\094\250\111\007\161\035\071\239\094\183\046\078\138\176\081\015\244\137\134\016\116\010\185\210\054\140\146\187\049\166\244\058\052\002\080\059\036\053\011\189\220\197\187\190\024\029\205\145\103\141\101\233\222\129\175\006\180\151\050\179\240\140\108\015\242\231\059\060\009\185\186\018\018\121\180\076\033\239\130\236\006\118\078\131\056\249\204\252\163\096\121\026\207\224\073\099\236\020\072\139\027\189\056\072\171\072\243\033\187\135\243\059\063\073\224\057\139\175\143\229\121\246\224\249\252\177\159\059\017\104\246\101\221\087\096\119\027\121\215\222\153\135\218\091\246\064\039\205\174\253\062\245\139\121\023\063\199\030\117\183\203\196\064\246\027\195\140\159\131\177\195\174\019\077\166\030\059\076\043\180\155\071\171\020\043\169\072\109\165\172\121\020\250\233\148\210\189\086\005\125\091\113\038\001\101\013\089\224\165\224\239\009\200\215\006\217\170\247\008\118\116\062\142\126\029\056\089\034\085\016\127\010\221\219\176\247\199\192\221\215\033\078\062\248\235\081\198\067\003\187\009\236\029\027\013\066\208\124\021\201\207\006\044\005\191\071\241\142\222\011\161\060\018\135\237\137\186\157\045\089\004\153\121\043\036\226\001\124\196\221\036\086\139\035\103\014\132\014\002\211\202\214\206\148\134\159\066\111\159\199\046\231\240\247\062\011\206\154\060\239\148\185\169\185\146\216\105\245\197\226\166\033\082\165\080\219\179\045\138\069\236\198\121\150\119\254\017\222\095\104\016\220\007\106\063\195\180\024\187\123\047\137\220\093\204\065\189\032\059\156\158\036\126\093\141\045\175\007\007\059\227\175\230\200\026\119\036\238\189\007\034\187\021\031\118\164\004\255\172\150\094\012\055\077\129\106\128\039\046\043\137\151\135\018\216\223\042\190\112\137\060\227\076\051\084\185\008\095\244\046\042\220\155\192\122\209\063\046\175\019\197\254\017\039\252\105\064\048\079\024\144\246\217\102\242\203\246\000\188\087\240\129\254\032\135\071\001\230\127\035\119\098\144\047\008\033\120\154\012\234\063\233\079\094\067\214\244\027\050\234\023\233\111\028\044\165\148\054\081\104\214\160\084\104\127\111\232\066\015\239\084\022\202\228\234\106\153\104\093\044\219\011\103\072\111\186\067\178\237\157\121\198\243\000\212\107\180\023\014\227\115\059\036\112\183\026\134\218\046\207\049\159\159\185\013\029\093\073\086\168\135\023\217\082\151\221\123\174\135\182\232\094\080\053\096\123\251\084\214\017\165\033\034\165\115\010\179\008\090\119\243\206\174\098\013\075\048\074\157\088\245\078\098\071\028\248\201\100\026\143\145\013\110\194\168\253\094\242\187\041\117\062\037\101\243\063\243\189\235\097\189\095\064\046\165\164\252\140\148\047\125\134\160\193\191\041\050\040\021\219\023\174\189\082\053\074\109\119\045\002\003\058\173\237\049\211\041\061\105\181\031\079\128\246\196\238\238\225\185\239\130\000\239\100\238\177\208\089\025\157\147\241\085\137\189\033\175\155\097\247\235\165\196\023\171\228\089\204\040\137\212\221\048\090\002\245\231\023\132\112\099\239\058\136\109\147\242\036\096\119\136\246\022\222\249\007\240\039\011\068\119\158\140\204\069\183\111\033\113\184\154\044\208\183\228\158\161\077\246\083\200\143\111\221\249\114\233\227\248\150\075\200\244\222\015\062\206\128\052\253\024\140\061\071\229\105\143\064\240\015\237\112\201\194\141\158\224\233\073\190\018\153\185\172\117\161\180\244\102\026\127\107\119\151\076\023\018\177\158\246\222\038\124\230\135\164\149\052\037\080\077\209\074\138\175\074\044\039\208\061\135\157\157\065\021\200\098\111\007\169\230\217\189\231\118\203\107\232\176\032\061\060\171\177\196\124\075\072\135\205\066\002\118\164\154\230\043\124\023\069\182\130\251\018\255\114\146\170\051\168\188\253\065\112\243\039\146\210\095\018\159\158\150\161\199\151\192\210\191\067\240\079\146\243\066\142\225\025\174\004\091\091\137\115\111\011\004\255\216\118\197\208\174\058\093\179\014\166\106\235\162\212\153\012\218\086\159\036\228\222\087\091\247\163\146\244\028\250\251\098\157\040\246\131\056\225\087\008\190\039\224\164\118\150\105\213\229\124\200\201\048\229\071\165\167\121\019\012\242\036\088\202\090\228\016\062\235\076\028\213\157\176\173\013\082\118\119\050\089\250\067\012\117\181\244\008\117\255\103\057\135\064\216\195\026\236\009\105\147\076\246\211\105\028\183\102\036\186\171\065\015\072\153\133\094\078\102\109\142\018\205\041\176\246\217\230\179\244\197\248\242\224\219\009\004\091\112\140\123\074\239\081\207\020\015\205\059\104\169\062\116\197\166\026\112\044\240\199\014\189\136\029\148\226\073\192\108\222\245\237\172\251\030\222\221\091\113\242\187\008\185\058\024\140\093\133\225\120\220\220\066\255\236\020\217\075\126\008\217\254\169\144\171\027\104\199\188\034\088\217\128\248\126\251\019\024\229\017\210\035\012\005\255\208\086\169\016\110\236\093\012\106\148\161\001\052\117\220\147\002\213\051\205\186\061\137\216\017\210\244\045\156\210\111\176\147\085\146\133\217\073\105\223\255\094\128\158\191\197\250\111\231\093\204\021\210\024\154\229\177\199\134\142\054\132\032\235\192\171\208\061\026\229\028\148\162\036\096\021\101\077\191\205\242\107\100\041\107\177\253\061\009\250\235\041\113\222\032\219\016\159\101\078\225\002\170\046\199\241\222\215\203\240\238\087\033\146\254\144\149\045\016\131\167\192\202\243\144\166\077\224\246\195\216\107\103\036\248\135\014\044\202\058\025\078\171\143\161\147\245\166\152\064\031\154\083\176\231\145\232\030\253\125\088\255\011\216\209\121\124\111\094\004\055\147\229\103\215\016\008\094\130\132\191\207\084\017\098\179\060\246\244\057\123\128\081\232\184\096\123\166\189\189\067\037\118\230\067\232\014\024\031\171\078\147\100\241\135\230\048\184\003\009\198\239\070\039\183\241\174\029\056\251\062\085\232\211\241\187\199\016\159\078\037\126\093\199\220\133\223\037\243\018\113\238\167\224\228\151\224\207\127\222\087\192\236\028\009\254\126\123\107\125\096\173\089\007\021\169\159\213\097\233\246\000\209\178\231\002\216\019\096\109\162\233\007\114\087\064\024\139\250\219\088\103\020\123\010\011\116\176\162\043\096\064\167\195\162\188\051\254\061\078\231\121\202\174\031\066\009\122\016\205\044\097\044\243\200\108\086\193\216\078\033\123\251\087\050\230\107\041\011\126\004\167\166\231\247\183\154\224\159\247\024\200\060\070\105\239\132\159\024\048\194\216\009\076\118\187\225\002\214\246\077\153\190\060\159\245\044\197\240\102\073\105\102\071\012\246\019\048\209\141\100\041\171\196\009\217\091\197\098\219\093\134\154\030\154\110\143\179\151\119\216\192\159\069\164\182\011\016\041\037\001\147\121\191\007\099\056\027\169\222\252\000\195\248\130\180\087\238\192\096\028\078\249\122\156\238\058\217\175\234\247\146\251\001\199\069\066\058\079\164\252\233\167\144\127\130\081\222\202\239\058\133\160\225\219\047\237\018\252\135\010\105\204\115\202\101\191\012\163\012\109\093\180\091\137\052\120\142\149\000\235\177\163\204\126\014\089\252\005\016\224\023\032\129\135\203\086\211\153\050\039\179\000\114\117\050\122\118\100\032\007\203\105\123\246\206\011\219\222\209\093\061\058\200\166\131\119\186\221\178\049\035\240\231\013\136\150\004\116\082\190\252\044\153\217\086\130\209\077\188\227\043\240\053\063\007\083\142\196\225\058\050\176\131\112\102\190\234\050\071\050\235\037\216\209\161\144\206\203\192\204\035\016\128\103\232\189\223\014\249\060\140\000\216\033\193\223\183\139\098\167\052\102\225\038\116\033\211\232\064\213\165\205\056\110\221\169\160\195\184\058\127\165\089\252\010\074\185\143\097\123\215\210\130\090\097\112\227\171\014\203\032\217\087\065\124\030\134\116\045\018\194\236\119\243\052\073\127\062\118\254\188\197\076\232\194\160\208\221\023\089\103\021\216\131\138\234\003\036\192\239\242\241\115\072\175\178\150\219\169\006\254\136\042\209\070\136\223\163\248\229\015\224\111\086\224\127\231\155\054\203\046\248\228\227\104\235\125\135\234\210\243\036\027\027\105\025\252\142\184\247\065\112\054\051\016\252\067\164\049\239\061\038\067\076\011\077\223\127\171\241\049\045\166\050\108\079\180\181\059\022\252\054\225\162\254\238\173\051\138\093\008\035\186\094\140\238\037\028\246\243\082\142\253\019\067\043\103\224\156\023\007\134\212\066\135\234\232\208\209\046\050\168\182\015\078\109\039\201\152\117\248\038\118\047\116\185\199\165\134\110\073\179\206\185\069\216\235\152\128\051\012\077\039\235\148\252\094\016\165\167\049\178\031\016\184\142\129\157\030\000\067\061\029\103\246\034\078\255\060\028\162\205\064\124\025\041\054\239\096\079\053\211\237\154\186\165\106\104\009\007\158\055\032\122\018\224\111\216\243\131\129\251\176\134\071\100\098\117\131\012\088\110\038\243\255\054\134\243\150\192\161\058\147\141\232\097\025\243\033\082\126\010\249\008\100\029\216\089\040\229\075\029\190\137\005\255\114\112\099\141\050\207\033\052\177\051\223\071\153\042\148\117\230\191\070\095\247\146\145\248\195\086\246\101\173\039\017\208\252\217\004\223\050\019\245\218\123\012\157\231\017\194\140\146\200\225\102\048\171\020\097\044\231\178\148\097\129\118\192\050\122\179\223\035\147\213\170\160\147\093\064\223\032\083\221\007\231\061\075\250\204\118\072\075\125\205\142\224\227\032\050\189\247\147\065\190\019\210\180\092\102\087\038\068\130\127\087\112\211\095\090\033\218\227\213\041\245\152\143\177\187\012\060\118\070\155\062\190\223\042\247\046\105\037\061\068\226\113\060\184\217\027\031\125\052\120\250\153\012\131\029\103\118\086\217\225\234\188\055\208\197\174\012\182\021\198\024\110\178\078\043\028\024\033\001\243\121\127\023\154\011\225\124\075\241\089\116\114\009\239\122\175\008\110\236\185\039\051\032\004\075\177\185\227\072\084\062\015\089\252\052\213\133\253\100\118\101\082\070\240\207\019\171\098\009\171\198\170\082\068\043\116\011\172\189\145\081\103\011\254\218\118\174\011\040\118\046\206\249\227\176\156\135\112\054\126\155\193\055\008\094\007\200\129\038\161\033\181\216\177\186\165\006\213\038\025\038\218\016\009\254\093\185\104\103\123\099\148\195\077\198\028\058\190\056\139\005\123\163\212\131\068\124\127\237\084\233\143\191\066\101\229\102\028\221\061\114\026\223\175\040\251\046\151\131\117\116\240\040\116\160\080\172\119\109\157\123\232\110\232\152\003\047\247\190\002\037\001\147\100\221\039\208\155\187\153\044\253\094\182\088\094\196\208\140\119\224\138\027\123\040\079\171\201\176\099\067\071\115\164\103\172\039\093\233\169\150\089\215\022\091\236\196\206\076\183\213\128\208\241\197\035\012\102\244\078\131\216\057\026\205\001\103\126\034\089\240\070\217\106\250\095\244\048\111\193\014\183\128\159\139\112\240\051\141\019\106\052\089\087\172\189\019\058\109\047\118\237\117\169\227\173\243\018\112\075\002\252\054\203\003\168\036\094\078\230\127\035\190\230\028\130\217\106\254\157\030\141\058\193\148\203\091\077\111\090\015\037\154\037\153\158\063\142\117\150\012\187\233\117\215\121\130\127\158\171\209\251\155\190\246\080\147\065\219\091\034\237\105\133\122\203\164\061\181\080\039\249\023\080\197\184\090\206\028\248\021\190\230\026\116\249\011\240\228\239\184\056\084\134\171\219\133\048\219\121\135\172\083\061\067\152\081\236\116\021\055\177\203\138\098\087\194\175\103\158\225\098\042\201\095\162\074\116\024\073\213\252\018\184\177\131\177\083\012\025\240\135\053\045\151\161\064\191\187\033\116\221\117\169\219\117\067\087\021\103\197\170\250\018\068\203\086\134\237\173\182\246\120\253\191\029\252\084\103\020\219\038\189\130\037\176\156\099\041\055\190\019\133\174\014\056\112\189\032\037\180\183\083\047\214\105\053\202\214\065\053\253\156\145\057\020\090\238\149\169\033\163\172\055\129\061\118\025\205\096\019\088\237\196\170\103\088\126\194\118\017\070\118\017\198\167\251\195\055\210\070\185\010\231\182\147\236\083\183\071\235\106\203\035\207\165\023\214\185\135\110\211\203\050\196\172\187\180\253\239\178\036\064\215\061\143\137\213\003\201\208\253\033\075\043\003\014\188\221\244\011\149\221\218\210\167\029\084\179\003\071\109\066\026\027\075\004\255\174\224\198\026\101\236\066\017\123\246\124\214\073\154\186\221\112\130\012\132\174\165\117\114\191\028\182\226\103\031\158\135\008\124\080\182\095\218\163\117\237\045\131\089\237\157\024\102\098\055\163\149\194\077\012\059\246\210\034\123\116\177\063\074\119\021\009\200\126\114\106\158\221\190\106\113\019\058\008\204\158\076\170\231\236\235\172\134\061\202\123\152\009\254\121\110\217\203\131\155\001\129\012\186\062\224\184\109\165\038\052\144\219\016\114\230\244\246\063\073\118\255\162\169\166\188\002\158\062\007\009\247\219\078\067\199\192\199\078\161\012\245\235\183\055\021\201\114\112\083\238\141\133\246\232\098\191\051\103\174\156\218\186\059\129\218\223\111\161\007\157\133\112\163\109\150\177\082\046\087\050\016\059\104\202\158\254\218\213\088\085\170\026\048\048\066\180\108\114\023\187\096\079\171\009\122\087\202\228\186\128\098\117\235\202\076\057\023\126\190\236\011\181\014\220\094\145\106\247\118\218\163\055\085\217\246\234\066\221\111\219\157\224\159\117\255\245\118\017\038\027\187\194\216\178\096\187\109\204\030\204\098\247\142\031\067\233\232\095\024\118\250\071\072\213\026\217\230\055\062\146\129\100\221\176\151\213\079\178\098\063\035\175\083\139\233\207\146\000\221\210\216\097\178\116\221\022\100\047\195\009\013\055\218\210\231\168\140\161\035\053\232\215\221\118\213\003\184\041\117\165\104\232\198\194\080\198\061\056\195\153\207\162\069\230\183\154\126\149\030\230\165\050\055\161\007\079\133\050\144\060\243\014\165\048\179\093\023\028\120\150\014\067\036\064\183\089\078\149\233\127\189\100\198\110\067\244\126\194\086\234\098\190\070\073\100\187\100\127\030\059\161\203\188\202\037\141\089\215\053\247\139\084\234\236\238\137\208\141\133\121\118\168\104\245\113\103\018\143\079\224\107\174\101\158\226\051\224\105\153\057\120\106\076\160\090\150\183\111\029\034\146\253\123\000\055\033\018\160\037\109\061\129\214\158\034\170\201\129\250\027\123\230\073\204\215\216\035\131\067\055\236\085\042\086\133\112\099\125\078\136\160\111\031\208\189\037\247\246\008\232\191\110\235\174\051\138\109\148\242\210\120\195\154\099\183\153\233\148\103\104\072\205\246\139\074\013\170\053\024\038\218\221\224\159\087\185\086\066\010\205\154\088\213\065\049\061\008\196\051\084\127\070\188\191\164\097\129\108\219\209\242\163\117\066\121\122\143\118\109\089\082\174\033\134\116\024\034\001\163\164\021\018\154\088\013\025\162\030\027\028\026\110\172\055\101\115\157\066\182\125\176\198\064\213\164\167\113\099\177\019\194\076\204\089\218\243\252\155\076\102\051\093\182\154\174\162\135\185\155\204\077\076\013\180\139\202\237\061\134\048\211\047\064\022\043\133\155\016\009\208\109\150\154\173\199\182\033\134\112\019\058\208\201\030\063\173\085\037\173\026\232\105\157\093\173\024\101\173\121\027\163\087\027\044\067\065\051\171\202\023\117\230\230\204\129\037\248\154\189\153\181\090\042\059\075\244\232\105\187\179\042\111\169\062\134\153\238\036\026\121\073\128\094\095\172\199\057\235\078\045\123\133\242\072\131\027\123\230\137\189\228\071\201\128\206\137\233\217\028\186\199\063\020\171\042\129\155\109\003\190\035\203\199\244\011\188\019\219\198\252\219\206\166\186\136\098\117\074\062\235\062\115\013\252\089\123\059\067\067\071\090\118\215\094\198\144\008\024\187\170\208\188\070\025\203\152\075\177\096\059\040\166\206\188\053\192\080\245\054\048\191\079\219\110\085\203\026\088\203\090\083\094\169\132\014\181\157\162\235\030\019\153\088\013\109\011\178\184\201\026\112\180\187\029\084\116\224\168\146\164\177\148\081\042\006\098\014\048\134\157\208\148\188\102\054\186\119\188\051\048\039\163\229\199\225\025\078\168\210\210\093\029\090\018\160\059\115\052\091\207\218\134\024\195\077\214\080\172\086\007\236\172\134\245\057\149\194\141\093\119\086\192\044\167\194\023\116\230\129\051\007\060\110\058\101\214\193\094\062\165\243\085\219\201\239\042\023\023\049\178\088\073\220\216\088\165\237\087\189\073\084\171\201\118\039\076\232\064\158\044\095\099\175\155\110\050\159\023\243\057\149\142\085\033\220\148\074\240\066\062\071\007\043\027\234\034\138\213\041\121\237\147\140\014\024\226\096\233\055\134\178\160\082\067\071\182\244\062\160\135\130\127\041\229\230\201\152\179\216\089\200\153\199\024\170\102\053\246\054\175\216\192\090\087\214\086\201\192\095\138\004\012\150\086\072\147\153\088\181\089\122\022\110\178\006\028\099\067\071\118\066\189\146\193\191\043\184\201\235\044\099\206\220\238\029\159\016\152\147\177\229\199\238\016\159\158\036\140\049\103\030\219\153\099\171\130\177\109\136\165\134\098\109\187\197\246\221\235\037\024\012\048\001\176\039\113\019\195\078\057\065\182\095\064\127\013\025\184\209\011\110\198\074\197\168\220\225\234\114\113\083\041\029\198\072\192\144\064\165\071\135\184\109\114\144\007\055\214\215\216\109\179\161\221\084\061\021\171\186\066\180\178\176\163\177\234\175\250\171\139\040\118\176\097\064\118\090\117\104\196\120\178\074\088\177\210\105\158\161\145\074\041\180\092\240\150\171\092\059\045\174\123\199\237\086\067\061\148\167\210\229\199\106\136\005\149\157\146\215\076\189\212\182\160\060\165\207\114\007\213\122\082\127\149\198\077\040\024\234\182\175\022\051\039\051\042\210\179\174\198\218\043\165\187\109\003\213\179\208\022\086\235\112\203\193\077\108\151\140\157\213\232\073\210\216\085\220\100\253\220\182\017\253\089\220\232\140\149\063\216\167\201\180\202\170\181\246\074\226\198\250\090\197\206\048\083\077\046\007\055\161\246\174\157\243\201\218\021\083\075\220\228\253\217\191\211\095\041\197\014\014\048\230\216\246\142\088\207\048\171\116\158\053\168\086\045\048\118\135\189\102\057\115\187\119\188\201\048\084\205\106\122\091\240\215\245\135\214\061\040\144\165\199\012\167\156\210\103\086\047\044\212\119\172\005\118\202\253\217\152\051\215\109\095\186\069\117\132\233\089\135\130\127\173\113\081\206\218\109\127\050\239\246\213\114\112\019\026\084\011\097\167\218\118\215\149\223\149\149\120\232\096\169\086\083\070\154\089\135\158\106\149\085\019\055\033\159\019\154\138\239\042\110\098\021\236\106\039\027\061\169\191\254\165\020\107\089\115\150\066\203\201\122\242\150\221\107\173\176\174\040\054\228\212\234\003\012\053\084\070\234\237\107\207\154\088\237\202\249\003\049\220\196\122\097\093\009\196\111\004\221\229\201\108\236\156\140\045\063\246\166\117\091\220\244\139\096\167\156\237\171\229\098\038\134\157\090\235\165\171\250\203\139\155\065\189\052\248\231\193\077\108\032\183\018\184\137\205\134\245\038\221\189\078\127\177\191\176\202\181\172\057\043\240\151\250\197\121\165\214\138\170\004\056\251\231\096\168\189\213\016\179\214\093\078\150\158\245\206\243\024\105\095\196\141\018\240\208\022\213\158\238\089\215\106\221\089\149\193\074\224\038\150\104\244\021\253\229\193\077\108\192\184\214\107\233\234\186\099\216\201\074\014\066\107\206\139\153\222\154\108\004\245\023\251\011\107\148\165\178\173\114\149\208\215\002\127\012\156\165\024\106\111\055\196\216\186\243\102\233\149\196\077\111\214\093\030\220\212\098\214\161\154\235\014\101\094\149\008\214\125\053\217\008\225\198\038\030\219\071\042\041\170\211\090\063\127\037\215\094\042\080\087\026\055\189\094\127\121\022\223\215\088\115\085\020\155\147\161\246\214\242\099\030\220\108\147\129\153\190\176\214\158\214\095\158\204\166\175\232\050\175\179\173\196\090\251\138\206\098\235\202\170\166\244\053\220\228\197\078\165\127\071\173\215\092\049\233\142\098\107\254\240\111\112\201\034\081\125\161\140\212\085\236\212\250\217\122\131\036\220\244\221\053\214\018\055\125\045\248\151\194\078\173\159\233\013\047\229\040\183\230\015\219\075\037\017\169\036\093\145\190\094\126\076\210\051\146\112\147\036\183\212\252\001\222\068\146\012\049\073\087\036\225\038\073\087\036\225\038\073\073\169\249\003\036\073\146\036\073\146\036\073\170\047\053\127\128\036\073\146\036\073\146\036\073\245\165\230\015\144\036\073\146\036\073\146\036\169\190\212\252\001\146\036\073\146\036\073\146\036\213\151\154\063\064\146\036\073\146\036\073\146\164\250\082\243\007\072\146\036\073\146\036\073\146\084\095\106\254\000\073\146\036\073\146\036\073\146\234\075\205\031\032\073\146\036\073\146\036\073\082\125\169\249\003\036\073\146\036\073\146\036\073\170\047\053\127\128\036\073\146\036\073\146\036\073\245\165\230\015\144\036\073\146\036\073\146\036\169\190\252\031\027\088\009\092\170\157\147\087\000\000\000\000\073\069\078\068\174\066\096\130"},["Plasma"]={File="plasma.png",Data="\137\080\078\071\013\010\026\010\000\000\000\013\073\072\068\082\000\000\002\000\000\000\000\064\008\006\000\000\000\108\191\207\191\000\000\027\024\073\068\065\084\120\156\237\157\121\248\158\227\149\199\223\110\218\018\075\035\146\008\009\153\014\149\084\101\035\177\149\177\069\016\212\018\013\137\157\068\133\038\034\082\009\173\061\042\141\125\167\180\165\008\049\004\145\086\106\087\181\086\169\090\219\048\237\140\233\116\116\076\059\083\053\102\254\248\206\243\186\206\237\058\061\206\125\063\247\179\191\191\223\123\254\248\094\023\249\189\239\243\222\223\243\156\243\185\207\115\063\091\011\064\203\100\050\153\076\038\083\119\169\241\001\152\076\038\147\201\100\170\095\141\015\192\100\050\153\076\038\083\253\106\124\000\038\147\201\100\050\153\234\087\227\003\048\153\076\038\147\201\084\191\026\031\128\201\100\050\153\076\166\250\213\248\000\076\038\147\201\100\050\213\175\198\007\096\050\153\076\038\147\169\126\053\241\163\031\235\000\053\029\120\243\111\254\205\191\197\192\252\155\255\070\253\251\006\210\233\131\239\132\228\104\122\140\077\199\160\233\241\153\127\243\111\254\155\243\111\049\104\126\124\133\213\180\137\143\231\084\227\129\107\056\006\077\143\217\252\055\235\191\055\197\192\252\119\183\255\188\049\104\122\204\189\194\127\025\013\064\222\004\174\090\157\188\243\204\127\239\137\065\211\030\205\191\213\128\249\055\255\185\098\208\042\225\007\062\209\160\154\014\110\211\254\059\033\006\221\238\191\233\024\052\237\221\252\155\255\110\103\064\143\245\175\053\000\105\063\246\201\008\125\170\128\210\182\093\117\066\196\108\191\073\255\049\049\232\118\255\069\098\080\134\255\034\049\232\118\255\061\129\001\077\251\055\006\244\238\026\168\205\127\043\167\129\085\002\250\116\164\066\219\088\037\071\096\098\002\146\117\103\086\233\063\045\006\089\147\195\252\151\239\223\023\131\180\220\109\194\127\145\024\116\162\127\099\128\249\239\004\006\244\106\255\045\143\025\057\200\207\040\250\108\065\105\219\076\011\078\145\142\041\203\206\236\173\254\179\000\061\045\006\189\201\127\167\228\064\012\028\122\179\127\099\128\249\055\006\214\232\191\165\024\089\149\105\053\161\062\005\036\183\197\127\199\023\148\172\071\012\089\186\050\223\142\172\202\191\140\065\140\127\025\131\034\254\101\012\066\201\236\139\065\153\254\187\049\007\204\191\249\239\105\254\171\100\128\252\157\152\024\024\003\075\204\129\022\013\106\117\210\026\076\107\050\173\149\067\252\251\124\187\238\183\066\009\145\181\075\138\233\080\067\059\179\073\255\125\106\246\191\106\192\255\234\021\249\095\083\241\175\229\064\108\083\164\197\160\074\255\101\230\064\085\254\243\212\064\159\014\169\129\110\103\064\183\251\055\006\054\196\192\118\003\208\151\180\054\169\031\211\058\145\226\223\089\155\169\189\221\207\145\100\080\210\138\065\118\135\105\138\073\106\190\051\221\184\202\240\239\139\065\095\037\006\177\254\179\198\160\044\255\107\087\236\127\173\138\252\135\138\090\243\047\099\160\249\047\090\003\077\249\247\197\032\228\191\010\006\132\252\175\153\097\050\040\187\006\234\242\047\099\096\012\236\044\006\174\213\005\012\236\019\242\223\110\000\214\037\013\098\090\047\069\252\179\238\251\003\001\012\032\245\023\065\145\013\065\090\033\072\032\104\071\042\089\118\042\223\145\253\217\056\007\150\236\127\032\243\223\063\224\063\173\016\098\253\135\192\038\253\247\243\248\207\019\131\172\254\251\149\232\063\038\007\228\196\046\253\247\175\216\255\128\128\127\173\006\052\255\069\106\064\107\108\202\244\191\094\006\255\235\068\248\175\146\001\210\127\213\012\232\137\012\212\098\208\219\025\088\053\003\122\004\003\219\013\192\080\166\191\083\196\255\190\033\105\003\210\016\000\131\001\172\175\064\097\096\010\008\101\071\164\045\153\200\165\023\173\099\213\018\123\032\219\153\235\209\248\006\147\134\176\241\059\063\161\024\196\250\231\049\136\241\031\058\050\074\139\065\218\228\174\249\095\191\066\255\050\007\164\127\009\002\159\255\172\057\160\077\110\210\191\204\129\033\044\006\049\254\067\049\024\226\169\001\223\100\016\002\097\217\254\125\053\080\151\127\095\013\148\233\095\050\064\130\061\150\001\101\050\048\015\003\210\252\167\173\090\196\050\176\074\006\196\048\048\134\001\085\049\080\214\064\022\255\090\012\122\010\003\131\012\104\055\000\195\060\218\132\244\005\210\198\000\054\002\240\247\000\062\207\130\178\097\160\025\008\037\129\092\042\211\020\059\185\013\022\080\115\059\241\243\052\222\141\104\252\206\139\243\230\243\174\197\192\249\151\049\168\219\191\022\131\186\252\135\114\032\198\191\006\194\044\254\099\114\032\228\127\227\002\254\099\107\032\182\017\200\234\063\107\013\072\255\027\213\228\063\166\006\234\240\095\102\013\116\034\003\121\012\154\102\224\208\026\253\135\114\032\198\127\145\026\072\099\224\006\021\051\048\182\006\162\253\183\027\128\209\000\070\049\141\004\048\002\192\102\164\047\001\248\034\128\225\044\032\060\008\049\001\144\032\228\193\240\045\071\197\194\141\027\026\070\099\221\148\198\189\025\121\025\073\114\030\071\043\146\254\071\048\255\155\210\118\057\016\120\018\132\038\001\109\034\240\249\015\117\110\050\185\249\142\229\254\135\043\254\071\008\255\090\012\184\255\145\030\255\195\069\049\100\109\132\124\049\136\241\063\088\041\110\158\216\220\191\047\007\202\240\063\076\192\048\011\004\099\253\167\213\000\047\110\014\246\052\255\161\026\240\049\064\243\031\098\064\029\254\067\012\040\211\191\140\193\240\072\006\020\097\160\111\005\171\040\003\101\013\148\193\192\052\006\148\205\064\201\128\222\204\192\216\009\190\016\003\219\013\192\086\164\045\001\140\003\048\022\192\230\000\198\080\080\092\032\120\017\200\002\072\235\132\067\010\117\175\114\231\058\099\206\148\051\052\134\198\188\005\121\216\146\212\246\181\053\105\027\033\247\239\154\255\045\082\252\015\083\018\192\231\063\045\006\218\210\164\006\120\094\220\033\255\099\089\012\066\254\101\012\164\255\205\089\081\184\066\224\016\136\045\128\024\255\177\128\231\112\115\073\237\010\185\010\255\099\024\016\120\051\044\039\065\095\019\016\083\003\062\255\067\061\254\057\220\092\081\143\166\177\106\254\099\107\096\075\022\131\052\255\077\051\192\231\127\243\002\254\139\050\176\012\006\132\252\111\156\129\129\101\213\192\024\015\003\058\129\129\155\010\255\085\049\032\196\064\141\001\117\048\112\184\135\129\062\006\120\253\183\027\128\237\001\108\007\224\203\244\143\046\016\099\089\000\120\001\104\230\057\000\228\057\018\174\013\003\203\019\190\002\031\197\140\057\083\109\051\219\210\152\219\227\255\007\000\059\000\216\017\192\078\000\118\102\218\133\196\255\109\039\250\236\014\244\093\238\127\107\230\127\011\006\193\017\041\000\212\150\131\124\049\240\045\207\200\002\031\033\138\123\044\243\191\013\141\121\059\197\255\078\138\255\093\002\254\183\167\109\109\203\252\143\083\252\111\150\002\064\238\063\148\003\067\051\054\057\163\133\255\173\132\255\237\075\240\191\029\249\119\053\048\078\105\004\211\000\024\235\095\203\001\095\147\051\082\192\109\028\243\191\045\243\239\171\001\159\127\030\003\159\127\201\128\216\038\040\143\255\141\082\000\055\070\248\143\101\064\140\255\016\003\228\036\208\052\003\199\042\012\212\024\144\149\129\026\003\124\012\044\155\001\218\081\172\100\160\100\064\213\012\148\012\024\085\049\003\228\074\094\136\129\033\006\100\242\223\162\255\217\145\021\129\076\000\223\004\192\011\128\023\129\148\060\255\168\029\197\104\005\190\045\219\177\059\210\056\199\003\216\021\192\110\000\118\007\048\017\192\158\000\246\002\176\055\211\087\072\238\255\247\162\207\181\063\191\007\125\119\002\109\207\005\099\007\143\127\009\064\223\082\088\172\255\208\036\047\001\255\101\054\185\237\068\059\144\251\223\131\249\223\043\135\255\093\105\155\059\177\137\128\055\130\049\019\064\154\127\121\254\049\118\146\015\249\159\192\252\107\057\160\249\119\049\112\254\119\139\240\175\053\065\090\019\040\207\141\198\250\215\038\121\009\120\173\006\038\208\248\099\253\203\028\224\254\199\123\024\016\242\175\001\048\198\191\092\166\244\077\242\069\253\199\212\192\110\130\001\033\006\106\012\144\167\003\170\096\224\054\138\127\201\128\137\005\025\048\222\083\003\157\206\192\009\053\049\112\092\224\064\184\014\006\104\254\199\023\100\224\135\012\104\177\036\144\147\096\168\003\146\231\068\184\190\040\206\063\140\136\052\231\138\219\021\246\094\100\096\095\000\251\003\056\000\192\100\000\007\002\056\008\192\020\000\083\001\028\172\104\042\253\253\032\250\252\100\250\254\254\180\189\175\208\246\029\008\028\004\092\002\112\000\104\071\129\220\191\047\006\155\122\150\233\092\130\115\192\185\157\235\118\172\075\106\233\255\171\025\252\187\024\132\252\079\100\019\129\131\096\026\000\070\228\240\031\003\056\151\220\046\177\247\164\196\221\007\192\126\000\038\101\240\047\115\096\050\125\119\018\109\107\031\230\127\119\006\001\055\009\248\154\032\217\008\135\106\096\083\207\050\157\171\001\014\056\007\120\007\055\007\118\205\255\228\028\254\015\084\252\239\077\049\118\032\116\016\116\147\096\168\009\170\130\001\110\130\115\147\219\196\020\006\076\097\121\030\235\159\215\192\222\172\033\244\049\112\235\146\024\152\214\228\117\058\003\203\096\128\198\192\173\034\024\184\055\243\159\133\001\062\006\186\026\136\097\224\054\029\202\192\060\012\208\024\184\119\139\037\193\132\000\004\183\020\231\069\198\008\201\115\047\178\123\227\197\189\059\155\220\246\163\157\114\032\013\246\080\000\071\000\056\010\192\116\000\095\003\048\003\192\241\000\190\014\096\038\128\089\000\078\080\052\139\254\222\254\236\113\000\142\005\112\012\128\163\001\028\009\224\048\010\202\020\010\198\036\054\017\072\008\248\142\004\156\127\025\003\205\191\086\220\105\254\015\001\112\056\249\159\070\227\063\150\252\196\250\255\186\240\063\141\252\031\078\219\231\254\029\008\039\050\008\248\086\067\198\165\248\151\215\096\248\026\156\221\216\228\182\047\141\099\050\141\203\249\063\178\004\255\051\040\127\166\081\060\015\167\252\154\074\241\062\128\129\096\079\214\008\236\028\056\018\136\173\001\237\008\150\023\183\131\251\062\004\182\175\082\145\030\076\121\122\036\229\045\247\127\124\006\255\199\051\255\211\201\255\017\145\254\119\081\032\152\213\191\100\000\111\112\210\252\059\006\028\157\145\001\179\072\154\255\163\105\155\142\001\007\209\111\238\175\048\192\215\008\245\100\006\078\099\012\140\101\128\198\192\024\006\140\085\024\160\053\056\105\012\040\155\129\071\101\096\160\175\017\170\139\129\135\121\024\152\133\001\199\197\048\160\229\001\129\092\030\231\231\074\118\080\206\053\201\174\149\023\246\020\150\212\211\200\076\123\128\179\001\156\004\096\030\128\083\001\156\014\224\044\000\231\000\248\054\128\133\000\022\001\056\031\192\005\000\046\020\186\128\254\246\029\250\236\185\244\221\051\001\156\070\219\156\071\191\113\002\253\230\177\052\134\035\088\034\248\064\160\249\223\033\224\127\130\082\216\014\108\135\048\168\125\141\118\228\009\052\182\147\105\172\167\209\216\207\033\047\231\145\183\052\255\139\200\127\059\102\011\040\134\237\088\126\147\252\207\165\088\207\164\132\152\078\201\117\040\043\004\233\095\046\143\115\255\050\007\118\246\116\173\028\108\007\083\241\185\073\237\056\074\214\057\000\190\001\224\020\000\223\002\112\006\128\179\133\255\069\057\252\159\065\219\155\079\219\063\145\249\063\134\138\225\048\086\008\026\008\098\253\203\083\051\178\176\029\216\015\163\223\117\254\103\210\184\190\065\227\228\254\023\100\168\129\069\020\167\243\040\110\103\051\255\167\208\246\231\080\188\143\099\077\241\225\180\095\120\051\160\173\010\236\156\209\191\100\192\100\198\128\035\041\255\102\144\255\217\148\159\243\040\095\029\003\178\248\063\095\248\151\012\056\153\049\224\120\170\191\163\025\003\092\051\016\203\192\052\006\248\024\120\136\194\192\019\004\003\037\003\022\230\096\128\243\127\186\096\224\108\133\129\135\230\100\160\118\189\129\143\129\007\048\006\030\174\048\112\014\237\163\083\152\127\201\128\034\012\156\079\057\118\162\135\129\083\149\003\194\172\012\216\217\179\122\183\175\194\192\163\034\025\184\032\146\129\146\001\011\004\003\056\003\057\003\062\096\096\075\116\069\007\138\101\146\253\200\132\251\111\190\012\117\144\199\148\075\234\249\180\067\207\166\129\181\007\122\009\128\043\001\124\023\192\247\001\252\016\192\098\000\075\000\220\001\224\174\164\155\186\039\233\162\238\077\058\201\229\073\039\245\035\166\229\244\239\203\000\220\013\224\078\000\183\003\184\021\192\205\000\110\000\112\061\128\171\001\092\014\224\034\010\202\002\010\198\169\044\016\090\033\076\021\075\165\251\051\255\251\006\252\031\038\192\230\118\234\060\218\001\103\081\098\182\019\245\098\000\087\000\184\022\192\247\000\220\008\224\022\000\183\001\248\071\000\075\201\219\178\008\255\075\233\059\183\145\255\027\201\255\053\244\027\023\083\098\156\075\069\245\077\042\180\057\129\066\056\040\194\063\095\134\155\202\192\238\192\230\038\182\147\233\055\207\164\049\044\162\125\114\057\141\241\122\218\103\055\123\252\251\114\096\025\229\200\082\202\153\037\020\195\027\041\166\215\082\142\093\066\049\255\054\237\131\111\049\024\126\164\016\216\145\033\095\042\077\243\239\003\251\108\202\181\083\041\247\022\080\046\182\139\246\050\202\209\235\000\252\000\192\077\148\195\183\083\078\199\212\192\061\244\057\231\127\049\213\210\247\169\182\218\254\047\165\154\059\143\106\240\052\006\067\055\025\242\102\128\031\025\113\255\146\001\147\088\013\076\009\128\125\046\065\237\116\154\148\028\003\218\227\186\170\032\003\156\127\206\128\155\040\158\215\209\246\047\163\120\047\164\223\063\157\049\192\077\134\178\025\152\162\156\046\137\097\160\108\238\102\041\012\116\012\112\012\188\150\249\191\133\249\095\074\254\098\024\112\039\213\077\044\003\029\003\220\100\152\151\129\147\216\193\205\084\133\129\051\005\003\057\003\028\003\175\137\100\224\114\225\127\185\135\129\156\001\062\006\058\006\104\012\148\171\067\089\025\120\068\128\129\156\001\142\129\087\011\006\222\074\094\238\044\192\064\199\000\141\129\156\001\031\050\176\069\009\235\150\009\166\081\065\056\201\037\136\089\236\168\069\194\237\098\250\209\235\104\071\220\074\102\218\038\086\036\093\211\195\073\151\244\120\210\033\061\157\116\089\207\037\001\253\101\082\072\047\039\065\124\045\009\226\111\146\002\124\035\009\228\155\201\142\248\039\166\246\255\175\076\010\243\215\244\185\151\233\123\207\209\118\030\167\237\174\160\223\185\147\126\247\070\026\199\149\052\046\095\035\048\083\089\042\146\254\221\050\220\113\226\168\133\195\109\033\237\216\043\008\108\055\016\212\238\160\157\117\031\128\135\146\078\241\167\073\103\249\084\210\033\255\156\124\188\148\128\228\085\242\183\210\227\255\013\138\143\243\255\098\210\093\254\034\233\210\159\073\186\238\159\037\093\232\035\000\126\066\137\177\148\138\225\135\148\092\087\081\018\248\026\129\089\004\236\024\255\051\216\228\054\087\105\240\220\228\118\013\037\225\205\004\231\118\050\255\024\192\131\073\039\253\088\114\148\240\100\210\033\063\155\116\219\047\036\197\244\043\225\255\141\128\255\215\147\162\123\133\190\243\060\109\227\137\164\003\127\020\192\003\084\028\119\081\049\220\068\032\184\154\077\132\090\035\224\086\134\220\202\128\172\001\231\255\024\230\159\031\181\201\006\239\082\250\205\239\209\024\150\208\152\218\099\187\159\198\250\004\141\253\121\242\242\010\121\139\169\129\087\041\103\094\160\028\122\146\098\250\032\197\248\110\130\200\045\052\025\094\075\176\185\208\211\008\204\102\254\099\024\112\060\107\112\181\006\239\018\202\185\235\041\007\111\163\156\092\078\057\250\008\229\236\051\148\195\047\102\100\128\243\239\024\240\020\213\212\067\084\099\203\168\230\022\083\013\126\151\106\242\034\209\008\156\162\048\032\150\129\051\005\003\079\143\096\224\178\008\006\102\097\128\198\192\159\164\048\112\145\135\129\089\024\160\049\208\049\096\033\155\220\174\165\252\187\133\242\241\030\218\063\015\010\006\190\144\145\129\142\001\026\003\239\015\048\240\082\170\207\024\006\078\143\096\032\063\200\117\012\112\013\110\136\129\015\008\006\062\207\024\248\122\010\003\087\070\050\240\110\250\205\155\105\012\215\208\152\084\006\182\104\103\186\115\008\179\041\041\078\018\075\147\161\034\095\194\012\062\068\059\228\089\218\073\175\209\224\255\037\009\238\191\037\129\254\143\228\119\254\156\004\254\047\201\246\223\075\006\241\126\242\027\255\155\036\210\255\049\181\255\255\127\146\049\188\155\140\231\191\146\132\251\207\100\231\252\123\178\035\254\053\057\210\248\045\037\202\075\148\000\079\145\121\151\252\119\048\248\093\195\142\002\028\252\248\178\216\092\074\000\205\255\028\230\095\118\112\023\179\137\222\021\249\082\010\190\075\240\103\040\185\095\161\029\247\187\036\137\126\159\020\208\031\147\132\251\083\242\027\255\157\252\254\095\201\167\207\255\095\233\115\109\255\111\211\247\127\071\133\240\010\037\192\211\244\123\015\080\242\187\226\247\193\239\012\113\106\064\250\119\049\152\195\150\102\079\021\141\206\133\162\200\023\179\070\239\126\074\240\167\104\124\047\211\120\127\075\251\239\109\242\147\230\255\125\250\251\095\040\094\127\164\252\249\103\202\167\087\009\130\207\018\000\221\004\120\023\043\126\013\126\103\138\101\177\147\104\127\203\028\112\254\079\102\254\207\246\020\185\131\220\050\054\201\061\073\249\249\018\229\107\187\144\223\162\060\126\135\242\250\093\242\255\190\199\255\123\228\255\207\084\055\127\160\058\122\147\234\234\069\130\232\207\104\002\184\143\021\255\077\162\001\148\043\033\167\176\165\113\205\255\137\236\244\148\131\124\168\209\185\157\065\254\097\130\210\207\025\003\222\164\177\255\033\146\001\206\191\099\192\059\020\187\183\040\150\175\019\004\159\163\088\063\066\019\236\050\218\023\026\252\120\003\228\078\013\204\077\241\239\099\032\159\232\093\163\115\023\099\224\227\148\155\191\164\092\125\131\114\215\049\240\079\057\024\248\054\099\224\111\168\182\158\167\090\123\140\106\239\094\214\000\201\006\080\174\132\132\024\192\025\056\207\115\020\203\015\118\110\101\141\222\003\196\164\167\075\100\160\099\128\099\224\074\218\238\011\196\218\159\178\009\112\041\107\128\056\003\229\074\200\124\118\122\236\196\018\024\120\007\099\224\163\180\095\126\065\251\233\215\010\003\057\003\124\012\148\012\008\049\240\033\198\192\037\172\001\186\210\179\018\242\129\255\086\142\130\191\153\117\117\043\168\248\158\160\098\252\021\021\167\015\120\239\165\000\239\093\050\251\014\193\226\045\130\007\047\248\039\088\193\223\195\186\029\126\196\199\129\119\090\006\224\241\115\049\049\077\207\125\041\077\079\044\240\242\054\061\203\060\077\207\005\021\052\061\252\200\230\054\209\244\060\174\052\061\014\120\101\053\061\047\179\166\231\049\209\244\240\035\190\203\075\104\122\156\127\173\224\111\096\077\207\114\214\244\060\173\052\061\191\047\169\233\089\201\010\254\025\214\244\252\136\053\061\190\085\047\217\244\204\169\160\233\121\180\225\166\103\137\167\233\057\183\134\166\103\133\104\122\028\003\121\211\243\078\141\077\143\092\245\058\059\007\003\067\077\015\103\096\150\166\039\015\003\223\022\012\124\089\048\176\170\166\071\099\224\069\129\003\191\007\042\056\240\011\053\061\242\192\111\169\231\192\079\054\061\243\100\211\211\010\044\235\156\019\185\172\035\151\182\235\090\214\185\196\150\117\162\150\182\125\075\155\124\105\155\095\148\056\143\045\237\102\093\218\126\166\162\165\237\123\106\094\218\230\167\183\066\075\219\247\210\004\248\048\229\236\211\057\151\182\095\011\044\109\175\072\089\218\254\078\202\210\118\104\105\215\183\180\205\079\111\105\071\124\252\244\214\010\193\128\034\075\219\142\001\177\075\219\151\040\075\219\121\078\111\073\006\206\023\075\219\242\136\079\091\218\118\012\040\202\192\231\061\012\244\157\222\114\007\059\103\050\200\207\097\215\121\204\200\193\064\121\122\043\196\064\055\001\134\078\111\173\244\212\000\103\224\171\130\129\079\178\070\255\199\041\012\060\143\049\112\126\014\006\166\157\222\058\159\093\187\162\157\222\186\223\115\122\171\008\003\029\003\030\164\028\243\049\208\029\236\240\070\143\095\248\029\060\189\213\082\046\224\241\157\227\118\231\120\175\018\023\048\045\206\121\001\147\187\128\103\177\114\001\207\165\074\007\199\141\241\171\121\181\011\152\098\046\224\153\146\227\034\198\075\043\190\136\241\058\042\236\203\186\240\034\198\027\216\069\140\151\055\116\017\227\140\154\046\098\188\059\229\034\198\043\106\188\136\209\119\135\078\079\185\136\081\187\189\171\138\139\024\023\042\023\049\254\160\230\139\024\093\131\151\118\017\099\214\011\185\123\226\069\140\069\024\200\047\098\212\024\040\047\098\060\171\135\092\196\152\153\129\045\187\077\163\179\111\211\096\183\106\201\091\213\248\125\219\089\111\213\210\238\065\229\183\170\077\023\147\225\092\182\044\086\198\173\090\242\086\053\121\212\198\155\059\055\177\165\221\174\026\227\223\119\187\170\118\171\218\177\226\162\071\121\171\090\158\219\085\099\111\085\147\183\171\106\183\170\021\185\093\117\143\148\219\085\167\177\163\162\042\110\087\061\039\112\187\170\003\123\236\237\170\227\051\048\032\237\086\181\131\021\006\206\018\012\244\221\174\090\005\003\249\237\170\190\251\214\203\096\224\036\198\064\173\025\008\221\174\042\025\024\115\187\170\100\160\239\118\213\163\148\219\085\203\100\160\099\000\103\160\118\187\106\085\012\060\083\156\158\225\043\055\242\000\055\134\129\177\183\236\127\120\187\106\043\229\129\036\161\007\114\184\007\111\084\249\064\142\110\122\040\209\190\010\216\234\120\040\209\196\014\126\040\145\123\032\071\167\061\148\040\239\003\057\122\242\067\137\166\231\244\239\099\064\055\063\148\072\187\237\172\039\061\148\040\011\003\202\120\040\081\153\012\232\077\015\037\026\155\147\129\142\001\227\091\248\232\099\023\247\081\150\010\237\177\139\037\060\118\145\117\173\085\062\122\117\179\192\163\087\211\030\061\187\151\240\127\128\226\063\203\163\087\181\071\207\134\030\189\218\228\163\103\099\030\189\090\228\209\179\252\200\189\236\199\079\251\030\061\235\123\252\180\239\209\179\221\240\248\233\143\064\176\194\199\079\031\032\106\160\140\199\079\231\241\191\121\074\035\084\197\227\167\125\012\108\250\241\211\190\070\072\062\126\090\050\048\239\227\167\039\177\026\200\203\192\178\031\193\255\033\003\090\098\089\032\230\005\027\190\023\140\244\228\023\108\084\241\146\033\249\130\009\123\201\144\255\005\027\190\087\205\246\164\151\012\201\151\236\216\075\134\252\012\040\243\037\067\218\187\208\067\111\018\012\249\223\053\146\129\157\250\146\161\172\012\232\134\151\012\241\026\200\250\146\161\188\047\026\139\101\096\147\012\248\192\127\139\005\161\055\189\070\209\103\062\237\053\138\177\175\018\141\121\149\108\090\130\243\157\091\230\171\100\135\043\254\125\175\082\045\243\085\178\246\058\105\253\085\178\189\229\117\210\089\095\037\219\173\175\147\214\024\216\155\095\039\157\149\129\095\106\128\129\246\058\105\207\235\164\091\044\024\014\010\092\091\179\132\222\074\057\247\048\198\179\076\231\043\112\110\108\008\128\193\000\214\039\173\023\208\250\244\217\033\010\004\067\000\148\009\032\207\141\109\153\226\095\198\128\251\231\197\237\123\093\178\044\240\162\254\121\012\210\000\040\011\096\116\005\254\067\203\148\190\247\197\231\245\175\229\064\012\000\229\155\248\202\246\175\045\211\133\252\187\028\024\194\246\105\094\255\067\083\000\040\143\130\198\120\252\231\097\192\022\001\006\248\154\028\217\224\012\137\244\031\203\128\180\163\192\049\098\034\044\226\095\050\064\099\224\176\010\024\232\098\224\059\016\242\053\065\157\194\192\170\024\016\098\096\213\012\024\173\028\232\166\049\096\131\154\024\032\253\255\013\003\090\244\143\092\163\152\153\145\129\243\047\114\137\194\103\206\025\027\004\096\093\000\003\073\003\152\250\147\248\191\185\207\173\075\223\149\016\240\053\001\060\000\218\121\177\145\172\032\070\021\240\159\214\193\086\237\223\215\004\072\008\230\245\063\074\248\151\203\244\161\014\214\021\184\230\127\221\128\255\254\025\253\251\154\000\009\129\044\254\101\014\140\240\228\192\176\200\038\151\251\031\148\193\255\000\230\095\198\192\007\128\141\132\255\225\138\255\017\194\127\145\026\216\036\003\224\243\214\128\230\127\112\196\129\064\026\003\202\240\031\098\064\029\012\012\049\160\012\006\074\006\104\254\067\012\168\195\127\136\001\101\250\151\049\144\167\106\124\012\040\194\192\001\194\191\139\065\105\012\108\209\135\134\009\051\242\220\139\182\060\025\218\185\206\208\058\164\126\164\181\083\228\062\183\014\011\132\076\130\208\145\128\092\018\253\002\011\198\038\194\171\166\077\148\198\070\139\065\093\254\251\043\073\224\155\004\052\255\027\023\244\159\150\003\105\254\251\023\240\047\115\032\166\017\044\211\127\150\026\208\252\015\168\201\127\076\013\084\237\063\182\006\210\252\175\093\145\255\162\012\112\254\067\071\240\085\050\080\139\065\093\254\067\057\208\052\003\181\070\176\110\006\202\038\191\009\006\202\070\208\119\125\196\071\252\183\148\115\046\218\178\068\026\220\218\003\239\075\250\028\105\045\166\053\021\241\191\187\239\244\085\064\032\003\224\011\002\047\006\126\158\208\005\070\138\255\093\250\247\037\182\150\220\124\167\150\225\191\175\199\127\040\009\036\012\138\248\247\045\205\250\138\187\159\200\129\178\253\199\020\001\247\031\027\131\088\255\089\038\055\095\013\104\254\181\024\072\255\190\026\024\196\246\139\004\065\145\028\144\254\179\052\120\117\050\096\080\131\012\008\049\176\172\026\008\249\015\077\004\189\153\129\121\024\208\020\003\251\070\250\095\179\036\006\230\101\192\208\086\032\169\125\059\086\026\090\131\180\058\083\031\143\248\103\220\247\180\064\164\005\065\022\131\132\066\072\131\152\120\066\135\192\166\037\118\081\255\050\006\062\016\132\058\098\205\127\090\012\178\250\247\077\238\121\252\199\228\064\026\008\139\250\151\203\241\218\146\100\108\097\115\255\101\213\064\200\191\175\033\204\235\223\183\036\153\214\220\116\018\003\202\244\095\055\003\214\008\048\032\173\025\172\147\129\077\051\160\147\024\024\098\128\228\123\199\051\176\021\056\098\145\166\220\224\087\099\090\053\163\220\247\180\096\248\064\032\139\129\039\004\007\067\154\250\137\157\025\115\196\166\249\239\083\130\255\213\060\254\067\205\064\021\254\179\130\189\046\255\090\033\020\245\159\037\007\098\253\103\141\065\086\255\218\100\224\091\042\172\162\006\234\100\064\200\127\167\049\160\012\255\190\028\232\068\255\107\244\018\006\250\150\226\139\048\176\106\006\084\202\192\086\138\161\207\050\125\070\209\167\021\105\159\227\219\009\193\192\215\025\107\075\070\177\146\075\046\190\029\234\075\234\172\049\040\195\191\150\012\121\253\203\024\132\186\245\166\253\135\138\161\172\028\208\142\216\203\244\159\037\006\049\254\203\174\129\024\255\117\049\032\006\134\117\250\215\114\160\041\006\150\201\128\052\006\118\018\003\210\252\151\153\003\085\249\239\049\012\104\165\024\089\165\128\066\001\073\075\006\045\040\089\037\183\021\179\067\205\127\179\254\125\147\066\025\049\144\191\019\019\131\034\254\101\012\178\002\177\108\255\061\037\007\186\189\006\204\127\061\012\008\077\234\117\048\160\035\024\216\110\000\062\229\209\039\051\072\251\126\090\050\164\065\049\143\098\186\051\057\174\186\252\167\021\068\025\049\200\227\223\023\131\162\254\099\114\160\108\255\105\197\156\037\007\122\139\255\058\106\160\219\253\151\201\128\222\228\191\083\114\160\219\025\232\141\065\139\006\255\137\156\042\163\032\210\154\132\024\128\023\221\153\121\253\135\098\016\155\016\121\252\167\197\192\252\103\139\129\249\055\006\152\127\171\129\174\243\223\110\000\062\158\081\069\139\034\020\152\024\197\116\099\049\099\204\234\187\076\255\069\098\208\237\254\099\098\080\165\255\152\024\052\237\063\038\006\085\250\239\009\012\232\118\255\061\153\001\221\238\191\052\006\230\105\000\138\004\165\042\149\229\193\252\247\076\255\022\131\230\189\155\127\243\223\237\012\232\113\254\219\013\192\199\050\168\233\000\135\148\197\071\094\053\237\209\252\055\235\191\147\099\096\254\187\219\127\093\049\104\218\163\249\047\209\127\214\006\160\202\000\213\085\192\157\154\036\077\143\217\252\155\255\038\253\247\166\024\116\187\255\188\049\104\122\204\093\231\191\138\006\160\105\181\082\212\244\248\204\191\249\111\210\191\197\160\249\241\153\127\243\223\164\255\015\099\208\169\193\137\049\080\165\204\191\249\055\255\221\027\131\166\189\055\237\191\019\098\096\254\107\080\211\065\054\153\076\038\147\201\212\128\026\031\128\201\100\050\153\076\166\250\213\248\000\076\038\147\201\100\050\213\175\198\007\096\050\153\076\038\147\169\126\053\062\000\147\201\100\050\153\076\245\171\241\001\152\076\038\147\201\100\170\095\141\015\192\100\050\153\076\038\083\253\106\124\000\038\147\201\100\050\153\234\215\255\003\136\098\254\133\128\211\119\105\000\000\000\000\073\069\078\068\174\066\096\130"}},
    "\118\101\114\115\105\111\110\032\049\046\048\048\013\010\057\054\013\010\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\045\048\046\053\050\048\048\053\049\093\091\048\044\045\050\044\048\093\091\048\046\049\050\053\057\048\057\044\048\046\057\053\050\053\051\049\044\048\093\091\050\046\048\048\057\051\050\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\050\044\048\093\091\048\046\049\050\056\048\057\049\044\048\046\057\051\053\057\053\053\044\048\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\045\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\049\049\057\053\049\049\044\048\046\057\054\055\057\055\055\044\045\049\046\049\057\050\048\057\101\045\048\048\055\093\091\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\045\048\046\053\050\048\048\053\049\093\091\048\044\045\050\044\048\093\091\048\046\049\050\053\057\048\057\044\048\046\057\053\050\053\051\049\044\048\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\045\049\046\052\050\048\056\093\091\048\044\045\050\044\048\093\091\048\046\049\048\057\051\051\051\044\048\046\057\056\049\050\052\050\044\045\049\046\055\056\056\049\052\101\045\048\048\055\093\091\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\045\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\049\049\057\053\049\049\044\048\046\057\054\055\057\055\055\044\045\049\046\049\057\050\048\057\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\045\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\048\057\054\048\054\056\050\044\048\046\057\057\049\052\050\044\045\049\046\055\056\056\049\052\101\045\048\048\055\093\091\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\045\049\046\052\050\048\056\093\091\048\044\045\050\044\048\093\091\048\046\049\048\057\051\051\051\044\048\046\057\056\049\050\052\050\044\045\049\046\055\056\056\049\052\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\048\046\053\050\048\048\053\049\044\045\048\046\055\053\048\048\048\049\044\045\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\048\056\048\054\050\049\055\044\048\046\057\057\055\056\049\056\044\045\050\046\051\056\052\049\057\101\045\048\048\055\093\091\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\045\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\048\057\054\048\054\056\050\044\048\046\057\057\049\052\050\044\045\049\046\055\056\056\049\052\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\049\046\053\049\055\101\045\048\048\055\044\045\048\046\055\053\048\048\048\049\044\045\050\046\048\048\057\051\050\093\091\048\044\045\050\044\048\093\091\048\046\048\054\052\048\052\053\053\044\049\044\045\050\046\051\056\052\049\057\101\045\048\048\055\093\091\048\046\053\050\048\048\053\049\044\045\048\046\055\053\048\048\048\049\044\045\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\048\056\048\054\050\049\055\044\048\046\057\057\055\056\049\056\044\045\050\046\051\056\052\049\057\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\045\048\046\053\050\048\048\053\044\045\048\046\055\053\048\048\048\049\044\045\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\048\052\055\052\054\057\051\044\048\046\057\057\055\056\049\056\044\045\050\046\051\056\052\049\057\101\045\048\048\055\093\091\049\046\053\049\055\101\045\048\048\055\044\045\048\046\055\053\048\048\048\049\044\045\050\046\048\048\057\051\050\093\091\048\044\045\050\044\048\093\091\048\046\048\054\052\048\052\053\053\044\049\044\045\050\046\051\056\052\049\057\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\045\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\045\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\048\051\050\048\050\050\055\044\048\046\057\057\049\052\050\044\045\049\046\055\056\056\049\052\101\045\048\048\055\093\091\045\048\046\053\050\048\048\053\044\045\048\046\055\053\048\048\048\049\044\045\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\048\052\055\052\054\057\051\044\048\046\057\057\055\056\049\056\044\045\050\046\051\056\052\049\057\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\045\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\045\049\046\052\050\048\056\049\093\091\048\044\045\050\044\048\093\091\048\046\048\049\056\055\053\056\053\044\048\046\057\056\049\050\052\049\044\045\049\046\055\056\056\049\052\101\045\048\048\055\093\091\045\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\045\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\048\051\050\048\050\050\055\044\048\046\057\057\049\052\050\044\045\049\046\055\056\056\049\052\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\045\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\045\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\048\048\056\053\056\048\052\057\044\048\046\057\054\055\057\055\055\044\045\049\046\049\057\050\048\057\101\045\048\048\055\093\091\045\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\045\049\046\052\050\048\056\049\093\091\048\044\045\050\044\048\093\091\048\046\048\049\056\055\053\056\053\044\048\046\057\056\049\050\052\049\044\045\049\046\055\056\056\049\052\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\045\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\045\048\046\053\050\048\048\053\049\093\091\048\044\045\050\044\048\093\091\048\046\048\048\050\049\056\050\051\049\044\048\046\057\053\050\053\051\049\044\048\093\091\045\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\045\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\048\048\056\053\056\048\052\057\044\048\046\057\054\055\057\055\055\044\045\049\046\049\057\050\048\057\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\045\050\046\048\048\057\051\050\044\045\048\046\055\053\048\048\048\049\044\045\055\046\052\057\054\055\053\101\045\048\048\055\093\091\048\044\045\050\044\048\093\091\048\044\048\046\057\051\053\057\053\053\044\048\093\091\045\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\045\048\046\053\050\048\048\053\049\093\091\048\044\045\050\044\048\093\091\048\046\048\048\050\049\056\050\051\049\044\048\046\057\053\050\053\051\049\044\048\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\045\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\048\046\053\050\048\048\053\093\091\048\044\045\050\044\048\093\091\048\046\048\048\050\049\056\050\051\049\044\048\046\057\049\057\051\055\056\044\048\093\091\045\050\046\048\048\057\051\050\044\045\048\046\055\053\048\048\048\049\044\045\055\046\052\057\054\055\053\101\045\048\048\055\093\091\048\044\045\050\044\048\093\091\048\044\048\046\057\051\053\057\053\053\044\048\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\045\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\048\048\056\053\056\048\052\052\044\048\046\057\048\051\057\051\050\044\049\046\049\057\050\048\057\101\045\048\048\055\093\091\045\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\048\046\053\050\048\048\053\093\091\048\044\045\050\044\048\093\091\048\046\048\048\050\049\056\050\051\049\044\048\046\057\049\057\051\055\056\044\048\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\045\049\046\052\050\048\056\049\044\045\048\046\055\053\048\048\048\049\044\049\046\052\050\048\056\093\091\048\044\045\050\044\048\093\091\048\046\048\049\056\055\053\056\053\044\048\046\056\057\048\054\054\056\044\049\046\055\056\056\049\052\101\045\048\048\055\093\091\045\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\048\048\056\053\056\048\052\052\044\048\046\057\048\051\057\051\050\044\049\046\049\057\050\048\057\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\045\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\048\051\050\048\050\050\055\044\048\046\056\056\048\052\057\044\050\046\048\056\054\049\054\101\045\048\048\055\093\091\045\049\046\052\050\048\056\049\044\045\048\046\055\053\048\048\048\049\044\049\046\052\050\048\056\093\091\048\044\045\050\044\048\093\091\048\046\048\049\056\055\053\056\053\044\048\046\056\057\048\054\054\056\044\049\046\055\056\056\049\052\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\045\048\046\053\050\048\048\053\049\044\045\048\046\055\053\048\048\048\049\044\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\048\052\055\052\054\057\051\044\048\046\056\055\052\048\057\049\044\050\046\051\056\052\049\057\101\045\048\048\055\093\091\045\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\048\051\050\048\050\050\055\044\048\046\056\056\048\052\057\044\050\046\048\056\054\049\054\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\045\057\046\051\052\049\053\056\101\045\048\048\055\044\045\048\046\055\053\048\048\048\049\044\050\046\048\048\057\051\050\093\091\048\044\045\050\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\056\055\049\057\048\057\044\050\046\051\056\052\049\057\101\045\048\048\055\093\091\045\048\046\053\050\048\048\053\049\044\045\048\046\055\053\048\048\048\049\044\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\048\052\055\052\054\057\051\044\048\046\056\055\052\048\057\049\044\050\046\051\056\052\049\057\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\048\046\053\050\048\048\053\044\045\048\046\055\053\048\048\048\049\044\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\048\056\048\054\050\049\055\044\048\046\056\055\052\048\057\049\044\050\046\051\056\052\049\057\101\045\048\048\055\093\091\045\057\046\051\052\049\053\056\101\045\048\048\055\044\045\048\046\055\053\048\048\048\049\044\050\046\048\048\057\051\050\093\091\048\044\045\050\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\056\055\049\057\048\057\044\050\046\051\056\052\049\057\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\048\057\054\048\054\056\050\044\048\046\056\056\048\052\056\057\044\050\046\048\056\054\049\054\101\045\048\048\055\093\091\048\046\053\050\048\048\053\044\045\048\046\055\053\048\048\048\049\044\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\048\056\048\054\050\049\055\044\048\046\056\055\052\048\057\049\044\050\046\051\056\052\049\057\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\049\046\052\050\048\056\049\093\091\048\044\045\050\044\048\093\091\048\046\049\048\057\051\051\050\044\048\046\056\057\048\054\054\055\044\049\046\055\056\056\049\052\101\045\048\048\055\093\091\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\048\057\054\048\054\056\050\044\048\046\056\056\048\052\056\057\044\050\046\048\056\054\049\054\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\049\049\057\053\049\049\044\048\046\057\048\051\057\051\050\044\049\046\049\057\050\048\057\101\045\048\048\055\093\091\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\049\046\052\050\048\056\049\093\091\048\044\045\050\044\048\093\091\048\046\049\048\057\051\051\050\044\048\046\056\057\048\054\054\055\044\049\046\055\056\056\049\052\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\048\046\053\050\048\048\053\050\093\091\048\044\045\050\044\048\093\091\048\046\049\050\053\057\048\057\044\048\046\057\049\057\051\055\056\044\048\093\091\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\049\049\057\053\049\049\044\048\046\057\048\051\057\051\050\044\049\046\049\057\050\048\057\101\045\048\048\055\093\091\048\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\049\044\048\093\091\048\046\048\054\052\048\052\053\053\044\048\046\057\051\053\057\053\053\044\048\093\091\050\046\048\048\057\051\050\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\050\044\048\093\091\048\046\049\050\056\048\057\049\044\048\046\057\051\053\057\053\053\044\048\093\091\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\048\046\053\050\048\048\053\050\093\091\048\044\045\050\044\048\093\091\048\046\049\050\053\057\048\057\044\048\046\057\049\057\051\055\056\044\048\093\091\050\046\048\048\057\051\050\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\050\044\048\093\091\048\046\049\054\050\054\056\057\044\048\046\055\053\052\055\054\053\044\048\093\091\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\045\048\046\048\051\056\056\050\050\057\093\091\049\046\056\051\052\054\051\044\050\046\051\050\054\057\055\044\045\048\046\052\048\054\050\057\056\093\091\048\046\051\057\051\057\056\054\044\048\046\052\051\056\050\049\055\044\048\093\091\048\046\049\053\044\048\046\055\052\057\057\057\057\044\048\093\091\049\046\056\055\055\050\055\044\050\046\051\050\054\057\055\044\048\046\048\056\050\051\056\050\057\093\091\048\046\051\057\057\056\050\051\044\048\046\052\052\052\048\050\051\044\048\093\091\050\046\048\048\057\051\050\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\050\044\048\093\091\048\046\049\054\050\054\056\057\044\048\046\055\053\052\055\054\053\044\048\093\091\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\045\048\046\053\050\048\048\053\049\093\091\048\044\045\050\044\048\093\091\048\046\048\056\052\053\048\054\049\044\048\046\054\055\054\057\057\054\044\048\093\091\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\045\048\046\048\051\056\056\050\050\057\093\091\049\046\056\051\052\054\051\044\050\046\051\050\054\057\055\044\045\048\046\052\048\054\050\057\056\093\091\048\046\051\057\051\057\056\054\044\048\046\052\051\056\050\049\055\044\048\093\091\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\045\048\046\053\050\048\048\053\049\093\091\048\044\045\050\044\048\093\091\048\046\048\056\052\053\048\054\049\044\048\046\054\055\054\057\057\054\044\048\093\091\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\045\048\046\048\055\053\093\091\049\046\054\054\054\057\054\044\050\046\051\050\054\057\055\044\045\048\046\056\054\055\050\057\093\091\048\046\051\056\057\056\053\049\044\048\046\052\051\049\048\057\057\044\048\093\091\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\045\048\046\048\051\056\056\050\050\057\093\091\049\046\056\051\052\054\051\044\050\046\051\050\054\057\055\044\045\048\046\052\048\054\050\057\056\093\091\048\046\051\057\051\057\056\054\044\048\046\052\051\056\050\049\055\044\048\093\091\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\045\048\046\053\050\048\048\053\049\093\091\048\044\045\050\044\048\093\091\048\046\048\056\052\053\048\054\049\044\048\046\054\055\054\057\057\054\044\048\093\091\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\045\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\048\050\057\049\049\053\057\044\048\046\053\056\049\054\052\050\044\048\093\091\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\045\048\046\048\055\053\093\091\049\046\054\054\054\057\054\044\050\046\051\050\054\057\055\044\045\048\046\056\054\055\050\057\093\091\048\046\051\056\057\056\053\049\044\048\046\052\051\049\048\057\057\044\048\093\091\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\045\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\048\050\057\049\049\053\057\044\048\046\053\056\049\054\052\050\044\048\093\091\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\045\048\046\049\048\054\048\054\054\093\091\049\046\051\056\053\054\056\044\050\046\051\050\054\057\055\044\045\049\046\050\054\057\049\056\093\091\048\046\051\056\055\055\044\048\046\052\050\051\049\053\051\044\048\093\091\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\045\048\046\048\055\053\093\091\049\046\054\054\054\057\054\044\050\046\051\050\054\057\055\044\045\048\046\056\054\055\050\057\093\091\048\046\051\056\057\056\053\049\044\048\046\052\051\049\048\057\057\044\048\093\091\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\045\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\048\050\057\049\049\053\057\044\048\046\053\056\049\054\052\050\044\048\093\091\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\045\049\046\052\050\048\056\093\091\048\044\045\050\044\048\093\091\048\046\048\048\048\050\057\050\051\057\055\044\048\046\052\055\053\050\048\049\044\048\093\091\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\045\048\046\049\048\054\048\054\054\093\091\049\046\051\056\053\054\056\044\050\046\051\050\054\057\055\044\045\049\046\050\054\057\049\056\093\091\048\046\051\056\055\055\044\048\046\052\050\051\049\053\051\044\048\093\091\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\045\049\046\052\050\048\056\093\091\048\044\045\050\044\048\093\091\048\046\048\048\048\050\057\050\051\057\055\044\048\046\052\055\053\050\048\049\044\048\093\091\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\045\048\046\049\050\057\057\048\052\093\091\049\046\048\048\057\057\056\044\050\046\051\050\054\057\055\044\045\049\046\053\056\052\053\055\093\091\048\046\051\056\055\054\055\056\044\048\046\052\049\052\057\050\044\048\093\091\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\045\048\046\049\048\054\048\054\054\093\091\049\046\051\056\053\054\056\044\050\046\051\050\054\057\055\044\045\049\046\050\054\057\049\056\093\091\048\046\051\056\055\055\044\048\046\052\050\051\049\053\051\044\048\093\091\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\045\049\046\052\050\048\056\093\091\048\044\045\050\044\048\093\091\048\046\048\048\048\050\057\050\051\057\055\044\048\046\052\055\053\050\048\049\044\048\093\091\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\045\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\044\048\046\051\054\052\057\050\055\044\048\093\091\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\045\048\046\049\050\057\057\048\052\093\091\049\046\048\048\057\057\056\044\050\046\051\050\054\057\055\044\045\049\046\053\056\052\053\055\093\091\048\046\051\056\055\054\055\056\044\048\046\052\049\052\057\050\044\048\093\091\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\045\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\044\048\046\051\054\052\057\050\055\044\048\093\091\048\046\048\051\056\056\050\050\057\044\048\046\055\052\057\057\057\057\044\045\048\046\049\052\052\056\056\057\093\091\048\046\053\054\053\052\052\057\044\050\046\051\050\054\057\055\044\045\049\046\055\057\049\057\056\093\091\048\046\051\056\057\055\056\055\044\048\046\052\048\054\057\054\051\044\048\093\091\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\045\048\046\049\050\057\057\048\052\093\091\049\046\048\048\057\057\056\044\050\046\051\050\054\057\055\044\045\049\046\053\056\052\053\055\093\091\048\046\051\056\055\054\055\056\044\048\046\052\049\052\057\050\044\048\093\091\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\045\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\044\048\046\051\054\052\057\050\055\044\048\093\091\048\046\053\050\048\048\053\049\044\045\048\046\055\053\048\048\048\049\044\045\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\048\050\056\050\053\056\054\044\048\046\050\053\056\051\051\053\044\048\093\091\048\046\048\051\056\056\050\050\057\044\048\046\055\052\057\057\057\057\044\045\048\046\049\052\052\056\056\057\093\091\048\046\053\054\053\052\052\057\044\050\046\051\050\054\057\055\044\045\049\046\055\057\049\057\056\093\091\048\046\051\056\057\055\056\055\044\048\046\052\048\054\057\054\051\044\048\093\091\048\046\053\050\048\048\053\049\044\045\048\046\055\053\048\048\048\049\044\045\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\048\050\056\050\053\056\054\044\048\046\050\053\056\051\051\053\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\045\048\046\049\053\093\091\048\046\048\056\050\051\056\050\053\044\050\046\051\050\054\057\055\044\045\049\046\056\055\055\050\055\093\091\048\046\051\057\051\056\056\053\044\048\046\051\057\057\056\050\051\044\048\093\091\048\046\048\051\056\056\050\050\057\044\048\046\055\052\057\057\057\057\044\045\048\046\049\052\052\056\056\057\093\091\048\046\053\054\053\052\052\057\044\050\046\051\050\054\057\055\044\045\049\046\055\057\049\057\056\093\091\048\046\051\056\057\055\056\055\044\048\046\052\048\054\057\054\051\044\048\093\091\048\046\053\050\048\048\053\049\044\045\048\046\055\053\048\048\048\049\044\045\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\048\050\056\050\053\056\054\044\048\046\050\053\056\051\051\053\044\048\093\091\049\046\053\049\055\101\045\048\048\055\044\045\048\046\055\053\048\048\048\049\044\045\050\046\048\048\057\051\050\093\091\048\044\045\050\044\048\093\091\048\046\048\056\051\049\052\050\052\044\048\046\049\054\050\054\056\056\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\045\048\046\049\053\093\091\048\046\048\056\050\051\056\050\053\044\050\046\051\050\054\057\055\044\045\049\046\056\055\055\050\055\093\091\048\046\051\057\051\056\056\053\044\048\046\051\057\057\056\050\051\044\048\093\091\049\046\053\049\055\101\045\048\048\055\044\045\048\046\055\053\048\048\048\049\044\045\050\046\048\048\057\051\050\093\091\048\044\045\050\044\048\093\091\048\046\048\056\051\049\052\050\052\044\048\046\049\054\050\054\056\056\044\048\093\091\045\048\046\048\051\056\056\050\050\056\044\048\046\055\052\057\057\057\057\044\045\048\046\049\052\052\056\056\057\093\091\045\048\046\052\048\054\050\057\056\044\050\046\051\050\054\057\055\044\045\049\046\056\051\052\054\051\093\091\048\046\051\057\057\054\057\044\048\046\051\057\051\057\056\054\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\045\048\046\049\053\093\091\048\046\048\056\050\051\056\050\053\044\050\046\051\050\054\057\055\044\045\049\046\056\055\055\050\055\093\091\048\046\051\057\051\056\056\053\044\048\046\051\057\057\056\050\051\044\048\093\091\049\046\053\049\055\101\045\048\048\055\044\045\048\046\055\053\048\048\048\049\044\045\050\046\048\048\057\051\050\093\091\048\044\045\050\044\048\093\091\048\046\048\056\051\049\052\050\052\044\048\046\049\054\050\054\056\056\044\048\093\091\045\048\046\053\050\048\048\053\044\045\048\046\055\053\048\048\048\049\044\045\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\049\054\048\057\049\049\044\048\046\048\056\052\053\048\054\049\044\048\093\091\045\048\046\048\051\056\056\050\050\056\044\048\046\055\052\057\057\057\057\044\045\048\046\049\052\052\056\056\057\093\091\045\048\046\052\048\054\050\057\056\044\050\046\051\050\054\057\055\044\045\049\046\056\051\052\054\051\093\091\048\046\051\057\057\054\057\044\048\046\051\057\051\057\056\054\044\048\093\091\045\048\046\053\050\048\048\053\044\045\048\046\055\053\048\048\048\049\044\045\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\049\054\048\057\049\049\044\048\046\048\056\052\053\048\054\049\044\048\093\091\045\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\045\048\046\049\050\057\057\048\052\093\091\045\048\046\056\054\055\050\057\044\050\046\051\050\054\057\055\044\045\049\046\054\054\054\057\054\093\091\048\046\052\048\054\056\048\057\044\048\046\051\056\057\056\053\049\044\048\093\091\045\048\046\048\051\056\056\050\050\056\044\048\046\055\052\057\057\057\057\044\045\048\046\049\052\052\056\056\057\093\091\045\048\046\052\048\054\050\057\056\044\050\046\051\050\054\057\055\044\045\049\046\056\051\052\054\051\093\091\048\046\051\057\057\054\057\044\048\046\051\057\051\057\056\054\044\048\093\091\045\048\046\053\050\048\048\053\044\045\048\046\055\053\048\048\048\049\044\045\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\049\054\048\057\049\049\044\048\046\048\056\052\053\048\054\049\044\048\093\091\045\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\045\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\050\053\054\050\054\053\044\048\046\048\050\057\049\049\053\056\044\048\093\091\045\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\045\048\046\049\050\057\057\048\052\093\091\045\048\046\056\054\055\050\057\044\050\046\051\050\054\057\055\044\045\049\046\054\054\054\057\054\093\091\048\046\052\048\054\056\048\057\044\048\046\051\056\057\056\053\049\044\048\093\091\045\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\045\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\050\053\054\050\054\053\044\048\046\048\050\057\049\049\053\056\044\048\093\091\045\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\045\048\046\049\048\054\048\054\054\093\091\045\049\046\050\054\057\049\056\044\050\046\051\050\054\057\055\044\045\049\046\051\056\053\054\056\093\091\048\046\052\049\052\055\053\053\044\048\046\051\056\055\055\044\048\093\091\045\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\045\048\046\049\050\057\057\048\052\093\091\045\048\046\056\054\055\050\057\044\050\046\051\050\054\057\055\044\045\049\046\054\054\054\057\054\093\091\048\046\052\048\054\056\048\057\044\048\046\051\056\057\056\053\049\044\048\093\091\045\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\045\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\050\053\054\050\054\053\044\048\046\048\050\057\049\049\053\056\044\048\093\091\045\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\045\049\046\052\050\048\056\049\093\091\048\044\045\050\044\048\093\091\048\046\051\054\050\055\048\054\044\048\046\048\048\048\050\057\050\051\050\044\048\093\091\045\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\045\048\046\049\048\054\048\054\054\093\091\045\049\046\050\054\057\049\056\044\050\046\051\050\054\057\055\044\045\049\046\051\056\053\054\056\093\091\048\046\052\049\052\055\053\053\044\048\046\051\056\055\055\044\048\093\091\045\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\045\049\046\052\050\048\056\049\093\091\048\044\045\050\044\048\093\091\048\046\051\054\050\055\048\054\044\048\046\048\048\048\050\057\050\051\050\044\048\093\091\045\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\045\048\046\048\055\053\048\048\048\049\093\091\045\049\046\053\056\052\053\055\044\050\046\051\050\054\057\055\044\045\049\046\048\048\057\057\056\093\091\048\046\052\050\050\057\056\055\044\048\046\051\056\055\054\055\056\044\048\093\091\045\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\045\048\046\049\048\054\048\054\054\093\091\045\049\046\050\054\057\049\056\044\050\046\051\050\054\057\055\044\045\049\046\051\056\053\054\056\093\091\048\046\052\049\052\055\053\053\044\048\046\051\056\055\055\044\048\093\091\045\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\045\049\046\052\050\048\056\049\093\091\048\044\045\050\044\048\093\091\048\046\051\054\050\055\048\054\044\048\046\048\048\048\050\057\050\051\050\044\048\093\091\045\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\045\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\052\055\050\057\056\044\048\044\048\093\091\045\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\045\048\046\048\055\053\048\048\048\049\093\091\045\049\046\053\056\052\053\055\044\050\046\051\050\054\057\055\044\045\049\046\048\048\057\057\056\093\091\048\046\052\050\050\057\056\055\044\048\046\051\056\055\054\055\056\044\048\093\091\045\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\045\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\052\055\050\057\056\044\048\044\048\093\091\045\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\045\048\046\048\051\056\056\050\050\057\093\091\045\049\046\055\057\049\057\056\044\050\046\051\050\054\057\055\044\045\048\046\053\054\053\052\052\057\093\091\048\046\052\051\048\057\052\052\044\048\046\051\056\057\055\056\055\044\048\093\091\045\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\045\048\046\048\055\053\048\048\048\049\093\091\045\049\046\053\056\052\053\055\044\050\046\051\050\054\057\055\044\045\049\046\048\048\057\057\056\093\091\048\046\052\050\050\057\056\055\044\048\046\051\056\055\054\055\056\044\048\093\091\045\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\045\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\052\055\050\057\056\044\048\044\048\093\091\045\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\045\048\046\053\050\048\048\053\049\093\091\048\044\045\050\044\048\093\091\048\046\053\055\057\053\055\050\044\048\046\048\050\056\050\053\056\053\044\048\093\091\045\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\045\048\046\048\051\056\056\050\050\057\093\091\045\049\046\055\057\049\057\056\044\050\046\051\050\054\057\055\044\045\048\046\053\054\053\052\052\057\093\091\048\046\052\051\048\057\052\052\044\048\046\051\056\057\055\056\055\044\048\093\091\045\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\045\048\046\053\050\048\048\053\049\093\091\048\044\045\050\044\048\093\091\048\046\053\055\057\053\055\050\044\048\046\048\050\056\050\053\056\053\044\048\093\091\045\048\046\049\053\044\048\046\055\052\057\057\057\057\044\048\093\091\045\049\046\056\055\055\050\055\044\050\046\051\050\054\057\055\044\045\048\046\048\056\050\051\056\051\050\093\091\048\046\052\051\056\048\056\052\044\048\046\051\057\051\056\056\053\044\048\093\091\045\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\045\048\046\048\051\056\056\050\050\057\093\091\045\049\046\055\057\049\057\056\044\050\046\051\050\054\057\055\044\045\048\046\053\054\053\052\052\057\093\091\048\046\052\051\048\057\052\052\044\048\046\051\056\057\055\056\055\044\048\093\091\045\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\045\048\046\053\050\048\048\053\049\093\091\048\044\045\050\044\048\093\091\048\046\053\055\057\053\055\050\044\048\046\048\050\056\050\053\056\053\044\048\093\091\045\050\046\048\048\057\051\050\044\045\048\046\055\053\048\048\048\049\044\045\055\046\052\057\054\055\053\101\045\048\048\055\093\091\048\044\045\050\044\048\093\091\048\046\054\055\053\050\049\057\044\048\046\048\056\051\049\052\050\050\044\048\093\091\045\048\046\049\053\044\048\046\055\052\057\057\057\057\044\048\093\091\045\049\046\056\055\055\050\055\044\050\046\051\050\054\057\055\044\045\048\046\048\056\050\051\056\051\050\093\091\048\046\052\051\056\048\056\052\044\048\046\051\057\051\056\056\053\044\048\093\091\045\050\046\048\048\057\051\050\044\045\048\046\055\053\048\048\048\049\044\045\055\046\052\057\054\055\053\101\045\048\048\055\093\091\048\044\045\050\044\048\093\091\048\046\054\055\053\050\049\057\044\048\046\048\056\051\049\052\050\050\044\048\093\091\045\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\048\046\048\051\056\056\050\050\056\093\091\045\049\046\056\051\052\054\051\044\050\046\051\050\054\057\055\044\048\046\052\048\054\050\057\055\093\091\048\046\052\052\051\057\050\049\044\048\046\051\057\057\054\057\044\048\093\091\045\048\046\049\053\044\048\046\055\052\057\057\057\057\044\048\093\091\045\049\046\056\055\055\050\055\044\050\046\051\050\054\057\055\044\045\048\046\048\056\050\051\056\051\050\093\091\048\046\052\051\056\048\056\052\044\048\046\051\057\051\056\056\053\044\048\093\091\045\050\046\048\048\057\051\050\044\045\048\046\055\053\048\048\048\049\044\045\055\046\052\057\054\055\053\101\045\048\048\055\093\091\048\044\045\050\044\048\093\091\048\046\054\055\053\050\049\057\044\048\046\048\056\051\049\052\050\050\044\048\093\091\045\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\048\046\053\050\048\048\053\093\091\048\044\045\050\044\048\093\091\048\046\055\053\051\052\048\049\044\048\046\049\054\048\057\049\049\044\048\093\091\045\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\048\046\048\051\056\056\050\050\056\093\091\045\049\046\056\051\052\054\051\044\050\046\051\050\054\057\055\044\048\046\052\048\054\050\057\055\093\091\048\046\052\052\051\057\050\049\044\048\046\051\057\057\054\057\044\048\093\091\045\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\048\046\053\050\048\048\053\093\091\048\044\045\050\044\048\093\091\048\046\055\053\051\052\048\049\044\048\046\049\054\048\057\049\049\044\048\093\091\045\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\048\046\048\055\052\057\057\057\057\093\091\045\049\046\054\054\054\057\054\044\050\046\051\050\054\057\055\044\048\046\056\054\055\050\056\057\093\091\048\046\052\052\056\048\053\054\044\048\046\052\048\054\056\048\057\044\048\093\091\045\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\048\046\048\051\056\056\050\050\056\093\091\045\049\046\056\051\052\054\051\044\050\046\051\050\054\057\055\044\048\046\052\048\054\050\057\055\093\091\048\046\052\052\051\057\050\049\044\048\046\051\057\057\054\057\044\048\093\091\045\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\048\046\053\050\048\048\053\093\091\048\044\045\050\044\048\093\091\048\046\055\053\051\052\048\049\044\048\046\049\054\048\057\049\049\044\048\093\091\045\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\056\048\056\055\057\049\044\048\046\050\053\054\050\054\053\044\048\093\091\045\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\048\046\048\055\052\057\057\057\057\093\091\045\049\046\054\054\054\057\054\044\050\046\051\050\054\057\055\044\048\046\056\054\055\050\056\057\093\091\048\046\052\052\056\048\053\054\044\048\046\052\048\054\056\048\057\044\048\093\091\045\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\056\048\056\055\057\049\044\048\046\050\053\054\050\054\053\044\048\093\091\045\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\048\046\049\048\054\048\054\054\093\091\045\049\046\051\056\053\054\056\044\050\046\051\050\054\057\055\044\049\046\050\054\057\049\056\093\091\048\046\052\053\048\050\048\056\044\048\046\052\049\052\055\053\053\044\048\093\091\045\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\048\046\048\055\052\057\057\057\057\093\091\045\049\046\054\054\054\057\054\044\050\046\051\050\054\057\055\044\048\046\056\054\055\050\056\057\093\091\048\046\052\052\056\048\053\054\044\048\046\052\048\054\056\048\057\044\048\093\091\045\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\056\048\056\055\057\049\044\048\046\050\053\054\050\054\053\044\048\093\091\045\049\046\052\050\048\056\049\044\045\048\046\055\053\048\048\048\049\044\049\046\052\050\048\056\093\091\048\044\045\050\044\048\093\091\048\046\056\051\055\054\049\053\044\048\046\051\054\050\055\048\054\044\048\093\091\045\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\048\046\049\048\054\048\054\054\093\091\045\049\046\051\056\053\054\056\044\050\046\051\050\054\057\055\044\049\046\050\054\057\049\056\093\091\048\046\052\053\048\050\048\056\044\048\046\052\049\052\055\053\053\044\048\093\091\045\049\046\052\050\048\056\049\044\045\048\046\055\053\048\048\048\049\044\049\046\052\050\048\056\093\091\048\044\045\050\044\048\093\091\048\046\056\051\055\054\049\053\044\048\046\051\054\050\055\048\054\044\048\093\091\045\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\048\046\049\050\057\057\048\052\093\091\045\049\046\048\048\057\057\056\044\050\046\051\050\054\057\055\044\049\046\053\056\052\053\055\093\091\048\046\052\053\048\050\050\057\044\048\046\052\050\050\057\056\055\044\048\093\091\045\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\048\046\049\048\054\048\054\054\093\091\045\049\046\051\056\053\054\056\044\050\046\051\050\054\057\055\044\049\046\050\054\057\049\056\093\091\048\046\052\053\048\050\048\056\044\048\046\052\049\052\055\053\053\044\048\093\091\045\049\046\052\050\048\056\049\044\045\048\046\055\053\048\048\048\049\044\049\046\052\050\048\056\093\091\048\044\045\050\044\048\093\091\048\046\056\051\055\054\049\053\044\048\046\051\054\050\055\048\054\044\048\093\091\045\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\056\051\055\057\048\055\044\048\046\052\055\050\057\056\044\048\093\091\045\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\048\046\049\050\057\057\048\052\093\091\045\049\046\048\048\057\057\056\044\050\046\051\050\054\057\055\044\049\046\053\056\052\053\055\093\091\048\046\052\053\048\050\050\057\044\048\046\052\050\050\057\056\055\044\048\093\091\045\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\056\051\055\057\048\055\044\048\046\052\055\050\057\056\044\048\093\091\045\048\046\048\051\056\056\050\050\057\044\048\046\055\052\057\057\057\057\044\048\046\049\052\052\056\056\057\093\091\045\048\046\053\054\053\052\053\044\050\046\051\050\054\057\055\044\049\046\055\057\049\057\056\093\091\048\046\052\052\056\049\050\044\048\046\052\051\048\057\052\052\044\048\093\091\045\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\048\046\049\050\057\057\048\052\093\091\045\049\046\048\048\057\057\056\044\050\046\051\050\054\057\055\044\049\046\053\056\052\053\055\093\091\048\046\052\053\048\050\050\057\044\048\046\052\050\050\057\056\055\044\048\093\091\045\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\056\051\055\057\048\055\044\048\046\052\055\050\057\056\044\048\093\091\045\048\046\053\050\048\048\053\049\044\045\048\046\055\053\048\048\048\049\044\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\056\048\057\054\052\057\044\048\046\053\055\057\053\055\050\044\048\093\091\045\048\046\048\051\056\056\050\050\057\044\048\046\055\052\057\057\057\057\044\048\046\049\052\052\056\056\057\093\091\045\048\046\053\054\053\052\053\044\050\046\051\050\054\057\055\044\049\046\055\057\049\057\056\093\091\048\046\052\052\056\049\050\044\048\046\052\051\048\057\052\052\044\048\093\091\045\048\046\053\050\048\048\053\049\044\045\048\046\055\053\048\048\048\049\044\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\056\048\057\054\052\057\044\048\046\053\055\057\053\055\050\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\046\049\053\093\091\045\048\046\048\056\050\051\056\051\050\044\050\046\051\050\054\057\055\044\049\046\056\055\055\050\055\093\091\048\046\052\052\052\048\050\051\044\048\046\052\051\056\048\056\052\044\048\093\091\045\048\046\048\051\056\056\050\050\057\044\048\046\055\052\057\057\057\057\044\048\046\049\052\052\056\056\057\093\091\045\048\046\053\054\053\052\053\044\050\046\051\050\054\057\055\044\049\046\055\057\049\057\056\093\091\048\046\052\052\056\049\050\044\048\046\052\051\048\057\052\052\044\048\093\091\045\048\046\053\050\048\048\053\049\044\045\048\046\055\053\048\048\048\049\044\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\056\048\057\054\052\057\044\048\046\053\055\057\053\055\050\044\048\093\091\045\057\046\051\052\049\053\056\101\045\048\048\055\044\045\048\046\055\053\048\048\048\049\044\050\046\048\048\057\051\050\093\091\048\044\045\050\044\048\093\091\048\046\055\053\052\055\054\053\044\048\046\054\055\053\050\049\057\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\046\049\053\093\091\045\048\046\048\056\050\051\056\051\050\044\050\046\051\050\054\057\055\044\049\046\056\055\055\050\055\093\091\048\046\052\052\052\048\050\051\044\048\046\052\051\056\048\056\052\044\048\093\091\045\057\046\051\052\049\053\056\101\045\048\048\055\044\045\048\046\055\053\048\048\048\049\044\050\046\048\048\057\051\050\093\091\048\044\045\050\044\048\093\091\048\046\055\053\052\055\054\053\044\048\046\054\055\053\050\049\057\044\048\093\091\048\046\048\051\056\056\050\050\056\044\048\046\055\052\057\057\057\057\044\048\046\049\052\052\056\056\057\093\091\048\046\052\048\054\050\057\055\044\050\046\051\050\054\057\055\044\049\046\056\051\052\054\051\093\091\048\046\052\051\056\050\049\055\044\048\046\052\052\051\057\050\049\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\046\049\053\093\091\045\048\046\048\056\050\051\056\051\050\044\050\046\051\050\054\057\055\044\049\046\056\055\055\050\055\093\091\048\046\052\052\052\048\050\051\044\048\046\052\051\056\048\056\052\044\048\093\091\045\057\046\051\052\049\053\056\101\045\048\048\055\044\045\048\046\055\053\048\048\048\049\044\050\046\048\048\057\051\050\093\091\048\044\045\050\044\048\093\091\048\046\055\053\052\055\054\053\044\048\046\054\055\053\050\049\057\044\048\093\091\048\046\053\050\048\048\053\044\045\048\046\055\053\048\048\048\049\044\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\054\055\054\057\057\054\044\048\046\055\053\051\052\048\049\044\048\093\091\048\046\048\051\056\056\050\050\056\044\048\046\055\052\057\057\057\057\044\048\046\049\052\052\056\056\057\093\091\048\046\052\048\054\050\057\055\044\050\046\051\050\054\057\055\044\049\046\056\051\052\054\051\093\091\048\046\052\051\056\050\049\055\044\048\046\052\052\051\057\050\049\044\048\093\091\048\046\053\050\048\048\053\044\045\048\046\055\053\048\048\048\049\044\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\054\055\054\057\057\054\044\048\046\055\053\051\052\048\049\044\048\093\091\048\046\048\055\052\057\057\057\057\044\048\046\055\052\057\057\057\057\044\048\046\049\050\057\057\048\052\093\091\048\046\056\054\055\050\056\057\044\050\046\051\050\054\057\055\044\049\046\054\054\054\057\054\093\091\048\046\052\051\049\048\057\057\044\048\046\052\052\056\048\053\054\044\048\093\091\048\046\048\051\056\056\050\050\056\044\048\046\055\052\057\057\057\057\044\048\046\049\052\052\056\056\057\093\091\048\046\052\048\054\050\057\055\044\050\046\051\050\054\057\055\044\049\046\056\051\052\054\051\093\091\048\046\052\051\056\050\049\055\044\048\046\052\052\051\057\050\049\044\048\093\091\048\046\053\050\048\048\053\044\045\048\046\055\053\048\048\048\049\044\049\046\057\052\048\056\054\093\091\048\044\045\050\044\048\093\091\048\046\054\055\054\057\057\054\044\048\046\055\053\051\052\048\049\044\048\093\091\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\053\056\049\054\052\050\044\048\046\056\048\056\055\057\049\044\048\093\091\048\046\048\055\052\057\057\057\057\044\048\046\055\052\057\057\057\057\044\048\046\049\050\057\057\048\052\093\091\048\046\056\054\055\050\056\057\044\050\046\051\050\054\057\055\044\049\046\054\054\054\057\054\093\091\048\046\052\051\049\048\057\057\044\048\046\052\052\056\048\053\054\044\048\093\091\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\053\056\049\054\052\050\044\048\046\056\048\056\055\057\049\044\048\093\091\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\048\046\049\048\054\048\054\054\093\091\049\046\050\054\057\049\056\044\050\046\051\050\054\057\055\044\049\046\051\056\053\054\056\093\091\048\046\052\050\051\049\053\051\044\048\046\052\053\048\050\048\056\044\048\093\091\048\046\048\055\052\057\057\057\057\044\048\046\055\052\057\057\057\057\044\048\046\049\050\057\057\048\052\093\091\048\046\056\054\055\050\056\057\044\050\046\051\050\054\057\055\044\049\046\054\054\054\057\054\093\091\048\046\052\051\049\048\057\057\044\048\046\052\052\056\048\053\054\044\048\093\091\049\046\048\048\052\054\054\044\045\048\046\055\053\048\048\048\049\044\049\046\055\052\048\049\050\093\091\048\044\045\050\044\048\093\091\048\046\053\056\049\054\052\050\044\048\046\056\048\056\055\057\049\044\048\093\091\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\049\046\052\050\048\056\049\093\091\048\044\045\050\044\048\093\091\048\046\052\055\053\050\048\050\044\048\046\056\051\055\054\049\053\044\048\093\091\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\048\046\049\048\054\048\054\054\093\091\049\046\050\054\057\049\056\044\050\046\051\050\054\057\055\044\049\046\051\056\053\054\056\093\091\048\046\052\050\051\049\053\051\044\048\046\052\053\048\050\048\056\044\048\093\091\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\049\046\052\050\048\056\049\093\091\048\044\045\050\044\048\093\091\048\046\052\055\053\050\048\050\044\048\046\056\051\055\054\049\053\044\048\093\091\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\048\046\048\055\053\048\048\048\049\093\091\049\046\053\056\052\053\055\044\050\046\051\050\054\057\055\044\049\046\048\048\057\057\056\093\091\048\046\052\049\052\057\050\049\044\048\046\052\053\048\050\050\057\044\048\093\091\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\048\046\049\048\054\048\054\054\093\091\049\046\050\054\057\049\056\044\050\046\051\050\054\057\055\044\049\046\051\056\053\054\056\093\091\048\046\052\050\051\049\053\051\044\048\046\052\053\048\050\048\056\044\048\093\091\049\046\052\050\048\056\044\045\048\046\055\053\048\048\048\049\044\049\046\052\050\048\056\049\093\091\048\044\045\050\044\048\093\091\048\046\052\055\053\050\048\050\044\048\046\056\051\055\054\049\053\044\048\093\091\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\051\054\052\057\050\055\044\048\046\056\051\055\057\048\055\044\048\093\091\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\048\046\048\055\053\048\048\048\049\093\091\049\046\053\056\052\053\055\044\050\046\051\050\054\057\055\044\049\046\048\048\057\057\056\093\091\048\046\052\049\052\057\050\049\044\048\046\052\053\048\050\050\057\044\048\093\091\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\051\054\052\057\050\055\044\048\046\056\051\055\057\048\055\044\048\093\091\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\048\046\048\051\056\056\050\050\057\093\091\049\046\055\057\049\057\056\044\050\046\051\050\054\057\055\044\048\046\053\054\053\052\053\093\091\048\046\052\048\054\057\054\051\044\048\046\052\052\056\049\050\044\048\093\091\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\048\046\048\055\053\048\048\048\049\093\091\049\046\053\056\052\053\055\044\050\046\051\050\054\057\055\044\049\046\048\048\057\057\056\093\091\048\046\052\049\052\057\050\049\044\048\046\052\053\048\050\050\057\044\048\093\091\049\046\055\052\048\049\050\044\045\048\046\055\053\048\048\048\049\044\049\046\048\048\052\054\054\093\091\048\044\045\050\044\049\046\050\056\057\050\050\101\045\048\048\055\093\091\048\046\051\054\052\057\050\055\044\048\046\056\051\055\057\048\055\044\048\093\091\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\048\046\053\050\048\048\053\050\093\091\048\044\045\050\044\048\093\091\048\046\050\053\056\051\051\053\044\048\046\056\048\057\054\052\057\044\048\093\091\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\048\046\048\051\056\056\050\050\057\093\091\049\046\055\057\049\057\056\044\050\046\051\050\054\057\055\044\048\046\053\054\053\052\053\093\091\048\046\052\048\054\057\054\051\044\048\046\052\052\056\049\050\044\048\093\091\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\048\046\053\050\048\048\053\050\093\091\048\044\045\050\044\048\093\091\048\046\050\053\056\051\051\053\044\048\046\056\048\057\054\052\057\044\048\093\091\048\046\049\053\044\048\046\055\052\057\057\057\057\044\048\093\091\049\046\056\055\055\050\055\044\050\046\051\050\054\057\055\044\048\046\048\056\050\051\056\050\057\093\091\048\046\051\057\057\056\050\051\044\048\046\052\052\052\048\050\051\044\048\093\091\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\048\046\048\051\056\056\050\050\057\093\091\049\046\055\057\049\057\056\044\050\046\051\050\054\057\055\044\048\046\053\054\053\052\053\093\091\048\046\052\048\054\057\054\051\044\048\046\052\052\056\049\050\044\048\093\091\049\046\057\052\048\056\054\044\045\048\046\055\053\048\048\048\049\044\048\046\053\050\048\048\053\050\093\091\048\044\045\050\044\048\093\091\048\046\050\053\056\051\051\053\044\048\046\056\048\057\054\052\057\044\048\093\091\050\046\048\048\057\051\050\044\045\048\046\055\053\048\048\048\049\044\048\093\091\048\044\045\050\044\048\093\091\048\046\049\054\050\054\056\057\044\048\046\055\053\052\055\054\053\044\048\093\091\048\046\049\053\044\048\046\055\052\057\057\057\057\044\048\093\091\049\046\056\055\055\050\055\044\050\046\051\050\054\057\055\044\048\046\048\056\050\051\056\050\057\093\091\048\046\051\057\057\056\050\051\044\048\046\052\052\052\048\050\051\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\046\049\053\044\048\046\055\052\057\057\057\057\044\048\093\091\049\046\056\055\055\050\055\044\050\046\051\050\054\057\055\044\048\046\048\056\050\051\056\050\057\093\091\048\046\056\055\049\057\048\057\044\048\046\048\051\049\057\049\052\044\048\093\091\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\045\048\046\048\051\056\056\050\050\057\093\091\049\046\056\051\052\054\051\044\050\046\051\050\054\057\055\044\045\048\046\052\048\054\050\057\056\093\091\048\046\056\055\050\057\057\055\044\048\046\048\050\051\054\053\052\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\045\048\046\048\051\056\056\050\050\057\093\091\049\046\056\051\052\054\051\044\050\046\051\050\054\057\055\044\045\048\046\052\048\054\050\057\056\093\091\048\046\056\055\050\057\057\055\044\048\046\048\050\051\054\053\052\044\048\093\091\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\045\048\046\048\055\053\093\091\049\046\054\054\054\057\054\044\050\046\051\050\054\057\055\044\045\048\046\056\054\055\050\057\093\091\048\046\056\055\054\049\056\053\044\048\046\048\049\053\057\053\054\057\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\045\048\046\048\055\053\093\091\049\046\054\054\054\057\054\044\050\046\051\050\054\057\055\044\045\048\046\056\054\055\050\057\093\091\048\046\056\055\054\049\056\053\044\048\046\048\049\053\057\053\054\057\044\048\093\091\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\045\048\046\049\048\054\048\054\054\093\091\049\046\051\056\053\054\056\044\050\046\051\050\054\057\055\044\045\049\046\050\054\057\049\056\093\091\048\046\056\056\049\050\053\055\044\048\046\048\048\057\051\052\055\051\050\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\045\048\046\049\048\054\048\054\054\093\091\049\046\051\056\053\054\056\044\050\046\051\050\054\057\055\044\045\049\046\050\054\057\049\056\093\091\048\046\056\056\049\050\053\055\044\048\046\048\048\057\051\052\055\051\050\044\048\093\091\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\045\048\046\049\050\057\057\048\052\093\091\049\046\048\048\057\057\056\044\050\046\051\050\054\057\055\044\045\049\046\053\056\052\053\055\093\091\048\046\056\056\055\056\054\054\044\048\046\048\048\052\050\055\053\054\053\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\045\048\046\049\050\057\057\048\052\093\091\049\046\048\048\057\057\056\044\050\046\051\050\054\057\055\044\045\049\046\053\056\052\053\055\093\091\048\046\056\056\055\056\054\054\044\048\046\048\048\052\050\055\053\054\053\044\048\093\091\048\046\048\051\056\056\050\050\057\044\048\046\055\052\057\057\057\057\044\045\048\046\049\052\052\056\056\057\093\091\048\046\053\054\053\052\052\057\044\050\046\051\050\054\057\055\044\045\049\046\055\057\049\057\056\093\091\048\046\056\057\053\053\054\051\044\048\046\048\048\049\048\056\055\052\052\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\046\048\051\056\056\050\050\057\044\048\046\055\052\057\057\057\057\044\045\048\046\049\052\052\056\056\057\093\091\048\046\053\054\053\052\052\057\044\050\046\051\050\054\057\055\044\045\049\046\055\057\049\057\056\093\091\048\046\056\057\053\053\054\051\044\048\046\048\048\049\048\056\055\052\052\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\045\048\046\049\053\093\091\048\046\048\056\050\051\056\050\053\044\050\046\051\050\054\057\055\044\045\049\046\056\055\055\050\055\093\091\048\046\057\048\051\056\050\051\044\048\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\045\048\046\049\053\093\091\048\046\048\056\050\051\056\050\053\044\050\046\051\050\054\057\055\044\045\049\046\056\055\055\050\055\093\091\048\046\057\048\051\056\050\051\044\048\044\048\093\091\045\048\046\048\051\056\056\050\050\056\044\048\046\055\052\057\057\057\057\044\045\048\046\049\052\052\056\056\057\093\091\045\048\046\052\048\054\050\057\056\044\050\046\051\050\054\057\055\044\045\049\046\056\051\052\054\051\093\091\048\046\057\049\050\048\056\051\044\048\046\048\048\049\048\056\055\052\052\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\045\048\046\048\051\056\056\050\050\056\044\048\046\055\052\057\057\057\057\044\045\048\046\049\052\052\056\056\057\093\091\045\048\046\052\048\054\050\057\056\044\050\046\051\050\054\057\055\044\045\049\046\056\051\052\054\051\093\091\048\046\057\049\050\048\056\051\044\048\046\048\048\049\048\056\055\052\052\044\048\093\091\045\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\045\048\046\049\050\057\057\048\052\093\091\045\048\046\056\054\055\050\057\044\050\046\051\050\054\057\055\044\045\049\046\054\054\054\057\054\093\091\048\046\057\049\057\055\056\044\048\046\048\048\052\050\055\053\054\053\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\045\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\045\048\046\049\050\057\057\048\052\093\091\045\048\046\056\054\055\050\057\044\050\046\051\050\054\057\055\044\045\049\046\054\054\054\057\054\093\091\048\046\057\049\057\055\056\044\048\046\048\048\052\050\055\053\054\053\044\048\093\091\045\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\045\048\046\049\048\054\048\054\054\093\091\045\049\046\050\054\057\049\056\044\050\046\051\050\054\057\055\044\045\049\046\051\056\053\054\056\093\091\048\046\057\050\054\051\057\044\048\046\048\048\057\051\052\055\051\050\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\045\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\045\048\046\049\048\054\048\054\054\093\091\045\049\046\050\054\057\049\056\044\050\046\051\050\054\057\055\044\045\049\046\051\056\053\054\056\093\091\048\046\057\050\054\051\057\044\048\046\048\048\057\051\052\055\051\050\044\048\093\091\045\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\045\048\046\048\055\053\048\048\048\049\093\091\045\049\046\053\056\052\053\055\044\050\046\051\050\054\057\055\044\045\049\046\048\048\057\057\056\093\091\048\046\057\051\049\052\054\050\044\048\046\048\049\053\057\053\054\057\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\045\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\045\048\046\048\055\053\048\048\048\049\093\091\045\049\046\053\056\052\053\055\044\050\046\051\050\054\057\055\044\045\049\046\048\048\057\057\056\093\091\048\046\057\051\049\052\054\050\044\048\046\048\049\053\057\053\054\057\044\048\093\091\045\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\045\048\046\048\051\056\056\050\050\057\093\091\045\049\046\055\057\049\057\056\044\050\046\051\050\054\057\055\044\045\048\046\053\054\053\052\052\057\093\091\048\046\057\051\052\054\053\044\048\046\048\050\051\054\053\052\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\045\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\045\048\046\048\051\056\056\050\050\057\093\091\045\049\046\055\057\049\057\056\044\050\046\051\050\054\057\055\044\045\048\046\053\054\053\052\052\057\093\091\048\046\057\051\052\054\053\044\048\046\048\050\051\054\053\052\044\048\093\091\045\048\046\049\053\044\048\046\055\052\057\057\057\057\044\048\093\091\045\049\046\056\055\055\050\055\044\050\046\051\050\054\057\055\044\045\048\046\048\056\050\051\056\051\050\093\091\048\046\057\051\053\055\051\055\044\048\046\048\051\049\057\049\052\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\045\048\046\049\053\044\048\046\055\052\057\057\057\057\044\048\093\091\045\049\046\056\055\055\050\055\044\050\046\051\050\054\057\055\044\045\048\046\048\056\050\051\056\051\050\093\091\048\046\057\051\053\055\051\055\044\048\046\048\051\049\057\049\052\044\048\093\091\045\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\048\046\048\051\056\056\050\050\056\093\091\045\049\046\056\051\052\054\051\044\050\046\051\050\054\057\055\044\048\046\052\048\054\050\057\055\093\091\048\046\057\051\052\054\053\044\048\046\048\052\048\049\055\052\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\045\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\048\046\048\051\056\056\050\050\056\093\091\045\049\046\056\051\052\054\051\044\050\046\051\050\054\057\055\044\048\046\052\048\054\050\057\055\093\091\048\046\057\051\052\054\053\044\048\046\048\052\048\049\055\052\044\048\093\091\045\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\048\046\048\055\052\057\057\057\057\093\091\045\049\046\054\054\054\057\054\044\050\046\051\050\054\057\055\044\048\046\056\054\055\050\056\057\093\091\048\046\057\051\049\052\054\050\044\048\046\048\052\055\056\055\049\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\045\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\048\046\048\055\052\057\057\057\057\093\091\045\049\046\054\054\054\057\054\044\050\046\051\050\054\057\055\044\048\046\056\054\055\050\056\057\093\091\048\046\057\051\049\052\054\050\044\048\046\048\052\055\056\055\049\044\048\093\091\045\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\048\046\049\048\054\048\054\054\093\091\045\049\046\051\056\053\054\056\044\050\046\051\050\054\057\055\044\049\046\050\054\057\049\056\093\091\048\046\057\050\054\051\057\044\048\046\048\053\052\052\056\048\054\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\045\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\048\046\049\048\054\048\054\054\093\091\045\049\046\051\056\053\054\056\044\050\046\051\050\054\057\055\044\049\046\050\054\057\049\056\093\091\048\046\057\050\054\051\057\044\048\046\048\053\052\052\056\048\054\044\048\093\091\045\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\048\046\049\050\057\057\048\052\093\091\045\049\046\048\048\057\057\056\044\050\046\051\050\054\057\055\044\049\046\053\056\052\053\055\093\091\048\046\057\049\057\055\056\044\048\046\048\053\057\053\053\050\051\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\045\048\046\048\055\053\044\048\046\055\052\057\057\057\057\044\048\046\049\050\057\057\048\052\093\091\045\049\046\048\048\057\057\056\044\050\046\051\050\054\057\055\044\049\046\053\056\052\053\055\093\091\048\046\057\049\057\055\056\044\048\046\048\053\057\053\053\050\051\044\048\093\091\045\048\046\048\051\056\056\050\050\057\044\048\046\055\052\057\057\057\057\044\048\046\049\052\052\056\056\057\093\091\045\048\046\053\054\053\052\053\044\050\046\051\050\054\057\055\044\049\046\055\057\049\057\056\093\091\048\046\057\049\050\048\056\051\044\048\046\048\054\050\055\052\048\053\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\045\048\046\048\051\056\056\050\050\057\044\048\046\055\052\057\057\057\057\044\048\046\049\052\052\056\056\057\093\091\045\048\046\053\054\053\052\053\044\050\046\051\050\054\057\055\044\049\046\055\057\049\057\056\093\091\048\046\057\049\050\048\056\051\044\048\046\048\054\050\055\052\048\053\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\046\049\053\093\091\045\048\046\048\056\050\051\056\051\050\044\050\046\051\050\054\057\055\044\049\046\056\055\055\050\055\093\091\048\046\057\048\051\056\050\051\044\048\046\048\054\051\056\050\056\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\046\049\053\093\091\045\048\046\048\056\050\051\056\051\050\044\050\046\051\050\054\057\055\044\049\046\056\055\055\050\055\093\091\048\046\057\048\051\056\050\051\044\048\046\048\054\051\056\050\056\044\048\093\091\048\046\048\051\056\056\050\050\056\044\048\046\055\052\057\057\057\057\044\048\046\049\052\052\056\056\057\093\091\048\046\052\048\054\050\057\055\044\050\046\051\050\054\057\055\044\049\046\056\051\052\054\051\093\091\048\046\056\057\053\053\054\051\044\048\046\048\054\050\055\052\048\053\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\046\048\051\056\056\050\050\056\044\048\046\055\052\057\057\057\057\044\048\046\049\052\052\056\056\057\093\091\048\046\052\048\054\050\057\055\044\050\046\051\050\054\057\055\044\049\046\056\051\052\054\051\093\091\048\046\056\057\053\053\054\051\044\048\046\048\054\050\055\052\048\053\044\048\093\091\048\046\048\055\052\057\057\057\057\044\048\046\055\052\057\057\057\057\044\048\046\049\050\057\057\048\052\093\091\048\046\056\054\055\050\056\057\044\050\046\051\050\054\057\055\044\049\046\054\054\054\057\054\093\091\048\046\056\056\055\056\054\054\044\048\046\048\053\057\053\053\050\051\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\046\048\055\052\057\057\057\057\044\048\046\055\052\057\057\057\057\044\048\046\049\050\057\057\048\052\093\091\048\046\056\054\055\050\056\057\044\050\046\051\050\054\057\055\044\049\046\054\054\054\057\054\093\091\048\046\056\056\055\056\054\054\044\048\046\048\053\057\053\053\050\051\044\048\093\091\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\048\046\049\048\054\048\054\054\093\091\049\046\050\054\057\049\056\044\050\046\051\050\054\057\055\044\049\046\051\056\053\054\056\093\091\048\046\056\056\049\050\053\055\044\048\046\048\053\052\052\056\048\055\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\046\049\048\054\048\054\054\044\048\046\055\052\057\057\057\057\044\048\046\049\048\054\048\054\054\093\091\049\046\050\054\057\049\056\044\050\046\051\050\054\057\055\044\049\046\051\056\053\054\056\093\091\048\046\056\056\049\050\053\055\044\048\046\048\053\052\052\056\048\055\044\048\093\091\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\048\046\048\055\053\048\048\048\049\093\091\049\046\053\056\052\053\055\044\050\046\051\050\054\057\055\044\049\046\048\048\057\057\056\093\091\048\046\056\055\054\049\056\053\044\048\046\048\052\055\056\055\049\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\046\049\050\057\057\048\052\044\048\046\055\052\057\057\057\057\044\048\046\048\055\053\048\048\048\049\093\091\049\046\053\056\052\053\055\044\050\046\051\050\054\057\055\044\049\046\048\048\057\057\056\093\091\048\046\056\055\054\049\056\053\044\048\046\048\052\055\056\055\049\044\048\093\091\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\048\046\048\051\056\056\050\050\057\093\091\049\046\055\057\049\057\056\044\050\046\051\050\054\057\055\044\048\046\053\054\053\052\053\093\091\048\046\056\055\050\057\057\055\044\048\046\048\052\048\049\055\052\044\048\093\091\048\044\048\046\055\052\057\057\057\057\044\048\093\091\048\044\049\044\048\093\091\048\046\057\048\051\056\050\051\044\048\046\048\051\049\057\049\052\044\048\093\091\048\046\049\052\052\056\056\057\044\048\046\055\052\057\057\057\057\044\048\046\048\051\056\056\050\050\057\093\091\049\046\055\057\049\057\056\044\050\046\051\050\054\057\055\044\048\046\053\054\053\052\053\093\091\048\046\056\055\050\057\057\055\044\048\046\048\052\048\049\055\052\044\048\093\091\048\046\049\053\044\048\046\055\052\057\057\057\057\044\048\093\091\049\046\056\055\055\050\055\044\050\046\051\050\054\057\055\044\048\046\048\056\050\051\056\050\057\093\091\048\046\056\055\049\057\048\057\044\048\046\048\051\049\057\049\052\044\048\093"

end)()
local HatMeshAsset
local function ResolveHatMesh()
    if HatMeshAsset then return HatMeshAsset end
    local folder=Library.Directory..Library.Folders.Assets.."/CharacterTrails"
    if not isfolder(folder)then makefolder(folder)end
    local file=folder.."/china-hat.mesh"
    if not isfile(file)then writefile(file,HatMeshData)end
    HatMeshAsset=getcustomasset(file)
    return HatMeshAsset
end
local TrailTextureCache = {Solid=""}
local function ResolveTrailTexture(name)
    if TrailTextureCache[name]~=nil then return TrailTextureCache[name]end
    local item=assert(TrailAssets[name],"Unknown trail texture")
    local folder=Library.Directory..Library.Folders.Assets.."/CharacterTrails"
    if not isfolder(folder)then makefolder(folder)end
    local file=folder.."/"..item.File
    if not isfile(file)then writefile(file,item.Data)end
    local asset=getcustomasset(file)
    TrailTextureCache[name]=asset
    return asset
end
local function AttachCharacter(Context)
    return CreateCharacterMenu(Context,function()
        return CreateCharacterController({Parent=Library.Holder.Instance,ResolveTexture=ResolveTrailTexture,ResolveHatMesh=ResolveHatMesh,
            VisualStage=Scene~=nil,
            Outlines=CreatePartOutlines({Parent=Library.Holder.Instance})},CreateOverrides,ChamsStyles)
    end)
end
local CreateRemovalsController = (function()
-- One initial scan and descendant/property events; no render/heartbeat scans.
return function(NewOverrides)
    local R={Alive=true,Errors=0,Settings={NoSmoke=false,NoFlash=false,NoBlur=false,
        NoPostEffects=false,NoParticles=false,NoBulletHoles=false,NoTracers=false,NoMuzzleFlash=false,NoBlood=false}}
    local players,lighting=game:GetService("Players"),game:GetService("Lighting")
    local owned=NewOverrides()
    local connections={}
    local tracked={}
    local active=false
    local hiddenSequence=NumberSequence.new(1)
    local effects={ScreenGui=true,SurfaceGui=true,ParticleEmitter=true,Beam=true,Trail=true,Fire=true,Smoke=true,Sparkles=true}
    local function namedAncestor(node,name,stop)
        local parent=node
        while parent and parent~=stop do
            if parent.Name==name then return true end
            parent=parent.Parent
        end
        return false
    end
    local function classify(node)
        local s=R.Settings
        local class=node.ClassName
        if node:GetAttribute("SharkHookWorldEffect")==true then return end
        if class=="Trail"and node:GetAttribute("SharkHookCosmetic")==true then return end
        if node:IsA("BasePart")or class=="Decal"or class=="Texture"then
            if namedAncestor(node,"BulletHole",workspace)then
                if s.NoBulletHoles then return "Transparency",1 end
                return "Transparency",nil
            end
            return
        end
        if not effects[class]and not node:IsA("PostEffect")and not node:IsA("Light")then return end
        if class=="ScreenGui"and node.Name=="Flashbang"then
            local gui=players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
            if not gui or not node:IsDescendantOf(gui)then return end
            if s.NoFlash then return "Enabled",false end
            return "Enabled",nil
        end
        if node:IsA("PostEffect")then
            if node:IsDescendantOf(lighting)or workspace.CurrentCamera and node:IsDescendantOf(workspace.CurrentCamera)then
                if s.NoPostEffects or s.NoBlur and node:IsA("BlurEffect")then return "Enabled",false end
            end
            return "Enabled",nil
        end
        if class=="SurfaceGui"then
            if namedAncestor(node,"SmokeOverlay",workspace)then
                if s.NoSmoke then return "Enabled",false end
                return "Enabled",nil
            end
            return
        end
        local debris=workspace:FindFirstChild("Debris")
        local smoke=debris and debris:FindFirstChild("Smoke")
        local isSmoke=smoke and node:IsDescendantOf(smoke)
        local muzzle=s.NoMuzzleFlash and(namedAncestor(node,"Muzzle",workspace)or namedAncestor(node,"MuzzleFlash",workspace))
        local blood=s.NoBlood and namedAncestor(node,"BloodSplatter",workspace)
        if node:IsA("ParticleEmitter")then
            if s.NoParticles or s.NoSmoke and isSmoke or muzzle or blood then return "Transparency",hiddenSequence end
            return "Transparency",nil
        end
        if node:IsA("Beam")or node:IsA("Trail")then
            local terrain=node:IsDescendantOf(workspace.Terrain)
            if s.NoParticles or blood or muzzle or s.NoTracers and (terrain or node.Name:lower():find("tracer",1,true))then
                return "Transparency",hiddenSequence
            end
            return "Transparency",nil
        end
        if node:IsA("Fire")or node:IsA("Smoke")or node:IsA("Sparkles")then
            if s.NoParticles or s.NoSmoke and isSmoke then return "Enabled",false end
            return "Enabled",nil
        end
        if node:IsA("Light")and namedAncestor(node,"FlashLight",workspace)then
            if s.NoFlash then return "Enabled",false end
            return "Enabled",nil
        end
        if node:IsA("Light")and(namedAncestor(node,"Muzzle",workspace)or namedAncestor(node,"MuzzleFlash",workspace))then
            if muzzle then return "Enabled",false end
            return "Enabled",nil
        end
    end
    local function apply(node)
        local key,value=classify(node)
        if not key then return end
        if not tracked[node]then
            tracked[node]=node.Destroying:Connect(function()
                local connection=tracked[node];tracked[node]=nil
                if connection then connection:Disconnect()end
            end)
        end
        if value~=nil then owned:Set(node,key,value)else owned:Release(node,key)end
    end
    local function safe(node)
        local ok,err=pcall(apply,node)
        if not ok then R.Errors+=1;R.LastError=tostring(err)end
    end
    local function stop()
        for _,connection in ipairs(connections)do connection:Disconnect()end;table.clear(connections)
        for _,connection in pairs(tracked)do connection:Disconnect()end;table.clear(tracked)
        owned:ReleaseAll();active=false
    end
    local function scan(root)
        if not root then return end
        for _,node in ipairs(root:GetDescendants())do safe(node)end
    end
    function R:Set(key,value)
        if not self.Alive or self.Settings[key]==nil then return end
        value=value==true
        if self.Settings[key]==value then return end
        self.Settings[key]=value
        local enabled=false;for _,v in pairs(self.Settings)do if v then enabled=true;break end end
        if not enabled then stop();return end
        if not active then
            active=true
            connections[#connections+1]=workspace.DescendantAdded:Connect(safe)
            connections[#connections+1]=lighting.DescendantAdded:Connect(safe)
            connections[#connections+1]=players.LocalPlayer.DescendantAdded:Connect(function(node)
                if node:IsA("ScreenGui")and node.Name=="Flashbang"then safe(node)end
            end)
            scan(workspace);scan(lighting);scan(players.LocalPlayer:FindFirstChildOfClass("PlayerGui"))
        else
            local list={};for node in pairs(tracked)do list[#list+1]=node end
            for _,node in ipairs(list)do safe(node)end
        end
    end
    function R:Stats()return{properties=owned.Count,active=active,errors=self.Errors}end
    function R:Destroy()if not self.Alive then return end;self.Alive=false;stop();owned:Destroy()end
    return R
end

end)()
local CreateRemovalsMenu = (function()
return function(Context,Create)
    local R=Create()
    local exit=Context.Library.Exit
    Context.Library.Exit=function(Self)R:Destroy();return exit(Self)end
    local visibility=Context.Page:Section({Name="Visibility",Side=1})
    local effects=Context.Page:Section({Name="Effects",Side=2})
    local function toggle(section,name,key,tooltip)
        return section:Toggle({Name=name,Flag="Removals_"..key,Default=false,Tooltip=tooltip or "",
            Callback=function(v)R:Set(key,v)end})
    end
    toggle(visibility,"No smoke","NoSmoke","Hides smoke and its screen haze.")
    toggle(visibility,"No flash","NoFlash","Hides the flashbang burst and white screen.")
    toggle(visibility,"No blur","NoBlur")
    toggle(visibility,"No post processing","NoPostEffects","Disables color grading and other screen effects.")
    toggle(effects,"No particles","NoParticles","Hides particles, fire, beams and trails, including weapon flashes.")
    toggle(effects,"No bullet holes","NoBulletHoles")
    toggle(effects,"No tracers","NoTracers")
    toggle(effects,"No muzzle flash","NoMuzzleFlash")
    toggle(effects,"No blood","NoBlood")
    return R
end

end)()
local function AttachRemovals(Context)
    return CreateRemovalsMenu(Context,function()return CreateRemovalsController(CreateOverrides)end)
end
local CameraRules = (function()
local R = {}
function R.Number(value, fallback, minimum, maximum)
    if type(value) ~= "number" or value ~= value or math.abs(value) == math.huge then return fallback end
    return math.clamp(value,minimum,maximum)
end
function R.Alpha(dt, seconds)
    if seconds <= 0 then return 1 end
    return 1-math.exp(-math.clamp(dt,0,0.1)/seconds)
end
function R.FOV(custom, native, base, preserveZoom)
    custom = R.Number(custom,90,60,120)
    native, base = R.Number(native,70,1,120), R.Number(base,70,1,120)
    if preserveZoom and native < base-0.1 then
        return math.clamp(math.deg(2*math.atan(math.tan(math.rad(custom)*0.5)
            * math.tan(math.rad(native)*0.5)/math.tan(math.rad(base)*0.5))),1,120)
    end
    return custom
end
function R.Distance(current, desired, limit, dt, seconds)
    local safe = math.max(0,math.min(desired,limit))
    if not current or safe < current then return safe end
    return current+(safe-current)*R.Alpha(dt,seconds)
end
return R

end)()
local ScopeStyles = (function()
-- Original line layouts inspired by familiar CS scope styles.
local S={Names={"Neverlose","Fatality","Gamesense","Onetap","Memesense"}}
local valid={Neverlose=true,Fatality=true,Gamesense=true,Onetap=true,Memesense=true}
function S.Normalize(value)return valid[value]and value or"Neverlose"end
function S.GradientMix(position,phase)
    return .5-.5*math.cos((position-(phase or 0))*math.pi*2)
end
function S.Layout(width,height,settings)
    local style=S.Normalize(settings.ScopeStyle)
    if style=="Memesense"then
        local lr=math.clamp(settings.ScopeLengthLR or 150,0,1000)
        local tb=math.clamp(settings.ScopeLengthTB or 100,0,1000)
        local t=math.clamp(settings.ScopeThickness or 2,1,10)
        return{{x=-lr*.5,y=0,w=lr,h=t,angle=0},{x=lr*.5,y=0,w=lr,h=t,angle=0},
            {x=0,y=-tb*.5,w=tb,h=t,angle=90},{x=0,y=tb*.5,w=tb,h=t,angle=90}}
    end
    local gap=math.max(0,settings.ScopeGap or 12)
    local length=math.max(1,math.min(settings.ScopeLength or 110,math.min(width,height)*.48-gap))
    local thickness=math.max(1,settings.ScopeThickness or 2)
    local lines={}
    local diagonal=style=="Onetap"and 45 or 0
    for i=0,3 do
        local angle=i*90+diagonal
        local r=math.rad(angle)
        local distance=gap+length*.5
        lines[#lines+1]={x=math.cos(r)*distance,y=math.sin(r)*distance,w=length,h=thickness,angle=angle,
            fade=style=="Neverlose"or style=="Onetap"}
        if style=="Fatality"then
            local tip=gap+length
            lines[#lines+1]={x=math.cos(r)*tip,y=math.sin(r)*tip,w=math.max(6,thickness*4),h=thickness,angle=angle+90,fade=false}
        end
    end
    if not settings.ScopeHideDot then
        lines[#lines+1]={x=0,y=0,w=math.max(3,thickness),h=math.max(3,thickness),angle=0,fade=false,kind="dot"}
    end
    return lines
end
return S

end)()
local CreateScopeOverlay = (function()
return function(D,Styles)
    local R={Alive=true,Active=false,Settings={},Items={},Phase=0,PreviewToken=0,Frames=0,
        LayoutPasses=0,PaintPasses=0,PaletteBuilds=0}
    local run=D.RunService or game:GetService("RunService")
    local root,sizeConnection,renderConnection,shownBefore
    local geometryDirty,paintDirty=true,true
    local geometryKeys={ScopeStyle=true,ScopeLength=true,ScopeLengthLR=true,ScopeLengthTB=true,ScopeGap=true,ScopeThickness=true,ScopeHideDot=true}
    local paletteKeys={ScopeColor=true,ScopeColor2=true,ScopeGradient=true,ScopeAnimate=true}
    local keys={"ScopeCustom","ThirdPerson","ScopeNoZoom","ScopeStyle","ScopeLength","ScopeLengthLR","ScopeLengthTB","ScopeGap","ScopeThickness","ScopeHideDot",
        "ScopeColor","ScopeColor2","ScopeGradient","ScopeAnimate","ScopeSpeed","ScopeOpacity"}
    local fade=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(.4,.03),
        NumberSequenceKeypoint.new(.7,.2),NumberSequenceKeypoint.new(.88,.6),NumberSequenceKeypoint.new(1,1)})
    local opaque=NumberSequence.new(0)
    local points,cosines,sines=table.create(9),table.create(9),table.create(9)
    for i=0,8 do local x=i/8*math.pi*2;cosines[i+1],sines[i+1]=math.cos(x),math.sin(x)end
    local cachedPalette,dotPalette
    local function make(class,properties)
        local node=Instance.new(class)
        for key,value in pairs(properties)do node[key]=value end
        return node
    end
    local function palette(force)
        if cachedPalette and not force then return cachedPalette end
        local c1=R.Settings.ScopeColor or Color3.new(1,1,1)
        if not R.Settings.ScopeGradient then cachedPalette=ColorSequence.new(c1)
        else
            local c2=R.Settings.ScopeColor2 or Color3.fromRGB(80,160,255)
            local phase=(R.Settings.ScopeAnimate and R.Phase or 0)*math.pi*2
            local cp,sp=math.cos(phase),math.sin(phase)
            for i=1,9 do
                local mix=math.clamp(.5-.5*(cosines[i]*cp+sines[i]*sp),0,1)
                points[i]=ColorSequenceKeypoint.new((i-1)/8,c1:Lerp(c2,mix))
            end
            cachedPalette=ColorSequence.new(points)
        end
        R.PaletteBuilds+=1
        return cachedPalette
    end
    local function animate(dt)
        R.Elapsed=(R.Elapsed or 0)+dt
        -- Slow frames reduce color uploads while keeping geometry completely static.
        local interval=dt>1/40 and 1/15 or 1/30
        if R.Elapsed<interval then return end
        R.Phase=(R.Phase+R.Elapsed*(R.Settings.ScopeSpeed or 60)/360)%1;R.Elapsed=0;R.Frames+=1
        local colors=palette(true)
        for _,item in ipairs(R.Items)do if item.Kind~="dot"then item.Gradient.Color=colors end end
    end
    local function schedule()
        local active=root and root.Visible and R.Settings.ScopeGradient and R.Settings.ScopeAnimate
        if active and not renderConnection then renderConnection=run.RenderStepped:Connect(animate)
        elseif not active and renderConnection then renderConnection:Disconnect();renderConnection=nil;R.Elapsed=0 end
    end
    function R:Layout()
        if not root or not(geometryDirty or paintDirty)then return end
        if geometryDirty then
            local size=root.AbsoluteSize
            if size.X<1 or size.Y<1 then size=workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1920,1080)end
            local lines=Styles.Layout(size.X,size.Y,self.Settings)
            for i,line in ipairs(lines)do
                local item=self.Items[i]
                if not item then
                    local shadow=make("Frame",{Name="ScopeLineShadow",Parent=root,AnchorPoint=Vector2.new(.5,.5),
                        BorderSizePixel=0,BackgroundColor3=Color3.new(0,0,0),ZIndex=1})
                    local frame=make("Frame",{Name="ScopeLine",Parent=root,AnchorPoint=Vector2.new(.5,.5),
                        BorderSizePixel=0,BackgroundColor3=Color3.new(1,1,1),ZIndex=1})
                    item={Frame=frame,Shadow=shadow,ShadowGradient=make("UIGradient",{Parent=shadow}),
                        Gradient=make("UIGradient",{Parent=frame})};self.Items[i]=item
                end
                item.Kind,item.Fade=line.kind or "line",line.fade
                local dot=item.Kind=="dot"
                item.Frame.Name=dot and "ScopeCenterDot"or"ScopeLine"
                item.Frame.ZIndex=dot and 3 or 1
                item.Frame.Position=UDim2.fromOffset(math.floor(size.X*.5+.5)+line.x,math.floor(size.Y*.5+.5)+line.y)
                item.Frame.Size=UDim2.fromOffset(line.w,line.h);item.Frame.Rotation=line.angle
                item.Shadow.Position=item.Frame.Position;item.Shadow.Rotation=line.angle
                item.Shadow.Size=UDim2.fromOffset(line.w+2,line.h+2);item.Shadow.ZIndex=dot and 2 or 1
            end
            for i=#self.Items,#lines+1,-1 do self.Items[i].Frame:Destroy();self.Items[i].Shadow:Destroy();self.Items[i]=nil end
            self.LayoutPasses+=1;geometryDirty=false;paintDirty=true
        end
        if paintDirty then
            local colors=palette(false)
            local primary=self.Settings.ScopeColor or Color3.new(1,1,1)
            dotPalette=dotPalette or ColorSequence.new(primary)
            local opacity=self.Settings.ScopeOpacity or 1
            for _,item in ipairs(self.Items)do
                local dot=item.Kind=="dot"
                item.Frame.BackgroundColor3=dot and primary or Color3.new(1,1,1)
                item.Frame.BackgroundTransparency=1-opacity
                item.Shadow.BackgroundTransparency=self.Settings.ScopeStyle=="Memesense"and 1 or 1-opacity*(dot and .7 or .22)
                item.ShadowGradient.Transparency=item.Fade and fade or opaque
                item.Gradient.Enabled=not dot
                item.Gradient.Color=dot and dotPalette or colors
                item.Gradient.Transparency=item.Fade and fade or opaque
                item.Gradient.Rotation=0;item.Gradient.Offset=Vector2.zero
            end
            self.PaintPasses+=1;paintDirty=false
        end
    end
    function R:Refresh()
        if not self.Alive then return end
        local custom=self.Settings.ScopeCustom or self.Settings.ThirdPerson and self.Settings.ScopeNoZoom
        local shown=(custom and self.Active or self.PreviewUntil and os.clock()<self.PreviewUntil)==true
        if shown and not root then
            root=make("Frame",{Name="SharkHookScope",Parent=assert(D.Parent,"Scope overlay parent unavailable"),
                BackgroundTransparency=1,BorderSizePixel=0,Position=UDim2.fromScale(0,0),Size=UDim2.fromScale(1,1),ZIndex=0})
            self.Root=root;geometryDirty,paintDirty=true,true
            sizeConnection=root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
                geometryDirty=true;if root.Visible then self:Layout()end
            end)
        end
        if root then
            if shownBefore~=shown then root.Visible=shown;shownBefore=shown end
            if shown and(geometryDirty or paintDirty)then self:Layout()end
        end
        schedule()
    end
    function R:SetActive(value)if self.Active==value then return end;self.Active=value;self:Refresh()end
    function R:Configure(settings)
        local changed=false
        for _,key in ipairs(keys)do
            local value=settings[key]
            if value~=nil then
                if key=="ScopeStyle"then value=Styles.Normalize(value)end
                if self.Settings[key]~=value then
                    self.Settings[key]=value;changed=true
                    if geometryKeys[key]then geometryDirty=true end
                    if paletteKeys[key]then paintDirty=true;cachedPalette=nil end
                    if key=="ScopeColor"then dotPalette=nil end
                    if key=="ScopeOpacity"then paintDirty=true end
                end
            end
        end
        if changed then self:Refresh()end
    end
    function R:Preview(seconds)
        self.PreviewToken+=1;local token=self.PreviewToken
        self.PreviewUntil=os.clock()+seconds;self:Refresh()
        task.delay(seconds,function()if self.Alive and self.PreviewToken==token then self.PreviewUntil=nil;self:Refresh()end end)
    end
    function R:Stats()
        return{visible=root~=nil and root.Visible,animated=renderConnection~=nil,lines=#self.Items,frames=self.Frames,
            layouts=self.LayoutPasses,paints=self.PaintPasses,palettes=self.PaletteBuilds}
    end
    function R:Destroy()
        if not self.Alive then return end
        self.Alive=false;self.PreviewToken+=1
        if renderConnection then renderConnection:Disconnect();renderConnection=nil end
        if sizeConnection then sizeConnection:Disconnect()end
        if root then root:Destroy();root=nil end
        table.clear(self.Items)
    end
    return R
end

end)()
local CreateCameraController = (function()
return function(Options,Rules)
    Options = Options or {}
    local Run, Players = game:GetService("RunService"),game:GetService("Players")
    local Adapter = Options.Adapter
    local C = {Alive=true,Errors=0,Frames=0,Settings={
        CustomFOV=false,FOV=90,PreserveZoom=true,NoShake=false,
        ThirdPerson=false,ThirdPersonOrbit=false,Distance=8,Height=0.5,Shoulder=0,Smoothness=0.08,Collision=true,ShowViewmodel=false,HideCrosshair=false,
        VMPositionEnabled=false,VMOffsetX=0,VMOffsetY=0,VMOffsetZ=0,VMOffsetPitch=0,VMOffsetYaw=0,VMOffsetRoll=0,
        VMChams=false,VMColor=Color3.fromRGB(90,175,255),VMMaterial="SmoothPlastic",VMTransparency=0,
        VMHidden=false,VMNoSleeves=false,VMNoGloves=false,
        VMArmsOverride=false,VMArmsColor=Color3.fromRGB(90,175,255),VMArmsMaterial="SmoothPlastic",
        VMGlovesOverride=false,VMGlovesColor=Color3.fromRGB(90,175,255),VMGlovesMaterial="SmoothPlastic",VMGlovesTextureScale=1,
        VMClothingOverride=false,VMClothingColor=Color3.fromRGB(90,175,255),VMClothingMaterial="SmoothPlastic",
        VMArmsEnabled=false,VMArmsTransparency=0,VMGlovesEnabled=false,VMGlovesTransparency=0,
        VMClothingEnabled=false,VMClothingTransparency=0,VMWeaponEnabled=false,VMWeaponTransparency=0,
        VMWeaponColor=Color3.fromRGB(90,175,255),VMWeaponMaterial="Momentum",
        VMWeaponTextureSpeed=0.7,VMWeaponTextureScale=1,
        VMKnifeEnabled=false,VMKnifeTransparency=0,VMKnifeColor=Color3.fromRGB(90,175,255),VMKnifeMaterial="Momentum",
        VMKnifeTextureSpeed=0.7,VMKnifeTextureScale=1,
        ScopeNoZoom=false,ScopeNoBlack=false,ScopeRemoveAll=false,ScopeCustomFOV=false,ScopeFOV=70,
        ScopeCustom=false,ScopeHideDot=false,ScopeStyle="Neverlose",ScopeLengthLR=150,ScopeLengthTB=100,
        ScopeColor=Color3.new(1,1,1),ScopeColor2=Color3.fromRGB(80,160,255),ScopeGradient=false,
        ScopeAnimate=false,ScopeSpeed=60,ScopeLength=110,ScopeGap=12,ScopeThickness=2,ScopeOpacity=1,
    }}
    for _,group in ipairs({"Arms","Gloves","Clothing","Weapon","Knife"})do
        C.Settings["VM"..group.."OutlineWidth"]=.006
        C.Settings["VM"..group.."Reflectance"]=0
    end
    C.ViewmodelDefaults={}
    for key,value in pairs(C.Settings)do if key:sub(1,2)=="VM"then C.ViewmodelDefaults[key]=value end end
    C.NativeFOV=Adapter~=nil and Adapter.ManagesFOV==true
    C.NativeNoShake=Adapter~=nil and Adapter.ManagesNoShake==true
    C.NativeThirdPerson=Adapter~=nil and Adapter.ManagesThirdPerson==true
    C.ThirdPersonAvailable=not Adapter or Adapter.ThirdPersonAvailable~=false
    C.ScopeOverlay=Options.ScopeOverlay
    if C.ScopeOverlay then C.ScopeOverlay:Configure(C.Settings)end
    if Adapter and C.ScopeOverlay then
        Adapter.OnScopeStatus=function(data)if C.Alive then C.ScopeOverlay:SetActive(data.Active==true)end end
        if Adapter.ScopeStatus then Adapter.OnScopeStatus(Adapter.ScopeStatus)end
    end
    C.FOVMin,C.FOVMax=C.NativeFOV and Adapter.FOVMin or 60,C.NativeFOV and Adapter.FOVMax or 120
    local binding = "SharkHookCamera_"..game:GetService("HttpService"):GenerateGUID(false)
    local params = RaycastParams.new()
    params.IgnoreWater, params.RespectCanCollide = true,true
    local tracked, connections, body, modelCamera = {},{},nil,nil
    local bodyNames={Head=true,Torso=true,UpperTorso=true,LowerTorso=true,
        ["Left Arm"]=true,["Right Arm"]=true,["Left Leg"]=true,["Right Leg"]=true,
        LeftUpperArm=true,LeftLowerArm=true,LeftHand=true,RightUpperArm=true,RightLowerArm=true,RightHand=true,
        LeftUpperLeg=true,LeftLowerLeg=true,LeftFoot=true,RightUpperLeg=true,RightLowerLeg=true,RightFoot=true}
    local filterReady,filterGeometry,filterBody,filterCamera=false,nil,nil,nil
    local offset, length, changedCamera, nativeFrame, nativeFOV, appliedFrame, appliedFOV
    local bound=false
    local function restoreParts()
        for part, values in pairs(tracked) do
            if part.Parent then
                part.LocalTransparencyModifier=values.Local
                if values.ChangeTransparency then part.Transparency=values.Transparency end
            end
        end
        table.clear(tracked)
        for _,conn in ipairs(connections) do conn:Disconnect() end
        table.clear(connections)
        body, modelCamera = nil,nil
    end
    local function track(part, hide)
        if not part:IsA("BasePart") or part.Name=="HumanoidRootPart" then return end
        local change = not hide and bodyNames[part.Name] and part.Transparency>=0.99
        tracked[part]={Local=part.LocalTransparencyModifier,Transparency=part.Transparency,
            ChangeTransparency=change,Hide=hide}
    end
    local function updateParts(newBody,camera)
        if body~=newBody or modelCamera~=camera then
            restoreParts()
            body,modelCamera=newBody,camera
            if body then
                for _,p in ipairs(body:GetDescendants()) do track(p,false) end
                connections[#connections+1]=body.DescendantAdded:Connect(function(p)track(p,false)end)
            end
            for _,p in ipairs(camera:GetDescendants()) do track(p,true) end
            connections[#connections+1]=camera.DescendantAdded:Connect(function(p)track(p,true)end)
        end
        for part,v in pairs(tracked) do
            if not part.Parent then tracked[part]=nil;continue end
            local target = v.Hide and 1 or 0
            if part.LocalTransparencyModifier~=target then part.LocalTransparencyModifier=target end
            if v.ChangeTransparency and part.Transparency~=0 then part.Transparency=0 end
        end
    end
    local function restoreCamera()
        if changedCamera and changedCamera.Parent then
            if nativeFrame and changedCamera.CFrame==appliedFrame then changedCamera.CFrame=nativeFrame end
            if not Adapter and nativeFOV and changedCamera.FieldOfView==appliedFOV then changedCamera.FieldOfView=nativeFOV end
        end
        changedCamera,nativeFrame,nativeFOV,appliedFrame,appliedFOV=nil,nil,nil,nil,nil
        offset,length=nil,nil
    end
    function C:Active()
        local s=self.Settings
        return (s.CustomFOV and not self.NativeFOV) or (s.NoShake and not self.NativeNoShake) or (s.ThirdPerson and not self.NativeThirdPerson)
    end
    function C:Set(key,value)
        if not self.Alive or self.Settings[key]==nil then return end
        if key=="ThirdPerson"and value and not self.ThirdPersonAvailable then
            self.LastError="Third person temporarily unavailable";return
        end
        local ranges={FOV={self.FOVMin,self.FOVMax},Distance={2,50},Height={-2,4},
            Shoulder={-4,4},Smoothness={0,0.3},VMOffsetX={-2,2},VMOffsetY={-2,2},VMOffsetZ={-2,2},
            VMOffsetPitch={-90,90},VMOffsetYaw={-90,90},VMOffsetRoll={-180,180},VMTransparency={0,1},
            VMArmsTransparency={0,1},VMGlovesTransparency={0,1},VMClothingTransparency={0,1},VMWeaponTransparency={0,1},VMWeaponTextureSpeed={0,3},VMWeaponTextureScale={.25,4},VMKnifeTransparency={0,1},VMKnifeTextureSpeed={0,3},VMKnifeTextureScale={.25,4},VMGlovesTextureScale={.25,4},
            ScopeSpeed={10,180},ScopeLength={20,350},ScopeLengthLR={0,1000},ScopeLengthTB={0,1000},ScopeFOV={10,100},ScopeGap={0,80},ScopeThickness={1,10},ScopeOpacity={0,1}}
        if key:match("^VM.+OutlineWidth$")then ranges[key]={.002,.06}end
        if key:match("^VM.+Reflectance$")then ranges[key]={0,1}end
        if key:match("Material$")and (value=="Grid"or value=="Wireframe")then value="Hitboxsonaiser"end
        if ranges[key] then
            value=Rules.Number(value,self.Settings[key],ranges[key][1],ranges[key][2])
        elseif type(self.Settings[key])=="boolean" then value=value==true end
        if self.Settings[key]==value then return end
        self.Settings[key]=value
        if key=="ThirdPerson"and not value then self.Settings.ThirdPersonOrbit=false end
        if key:sub(1,2)=="VM"and Adapter and Adapter.SetViewmodel then
            if Adapter.SetViewmodelPosition and(key=="VMPositionEnabled"or key:match("^VMOffset"))then
                Adapter:SetViewmodelPosition(self.Settings)
            else Adapter:SetViewmodel(self.Settings)end
        end
        if key:sub(1,5)=="Scope"or key=="ThirdPerson"then
            if Adapter and Adapter.SetScopeSettings then Adapter:SetScopeSettings(self.Settings)end
            if self.ScopeOverlay then self.ScopeOverlay:Configure(self.Settings)end
        end
        if self.NativeNoShake and key=="NoShake" then Adapter:SetNoShake(value) end
        if self.NativeFOV and (key=="CustomFOV" or key=="FOV") then
            Adapter:SetFOV(self.Settings.CustomFOV,self.Settings.FOV)
        end
        if self.NativeThirdPerson and (key=="ThirdPerson" or key=="ThirdPersonOrbit" or key=="Distance" or key=="Height"
            or key=="Shoulder" or key=="Smoothness" or key=="Collision" or key=="ShowViewmodel"or key=="HideCrosshair") then
            Adapter:SetThirdPerson(self.Settings)
        end
        if key=="ThirdPerson" and not value then restoreParts();restoreCamera() end
        if (key=="NoShake" or key=="CustomFOV") and not value then restoreCamera() end
        local active=self:Active()
        if Adapter then Adapter:SetEnabled(active) end
        if not active then restoreParts();restoreCamera() end
        self:Schedule()
    end
    function C:ResetViewmodel()
        if not self.Alive then return end
        for key,value in pairs(self.ViewmodelDefaults)do self.Settings[key]=value end
        if Adapter and Adapter.SetViewmodel then Adapter:SetViewmodel(self.Settings)end
    end
    function C:Step(dt)
        if not self:Active() then return end
        local camera=workspace.CurrentCamera
        if not camera then restoreParts();return end
        if changedCamera and changedCamera~=camera then restoreCamera();restoreParts() end
        local data = Adapter and Adapter:Read()
        if Adapter and not data then restoreParts();restoreCamera();return end
        local player=Players.LocalPlayer
        local character=player.Character
        local humanoid=character and character:FindFirstChildOfClass("Humanoid")
        if not data then data={Native=camera.CFrame,FOV=camera.FieldOfView,BaseFOV=camera.FieldOfView,
            Allowed=camera.CameraType~=Enum.CameraType.Scriptable,Playing=humanoid and humanoid.Health>0,Body=character} end
        if not data.Allowed then restoreParts();restoreCamera();return end
        local s=self.Settings
        local pose=data.Native
        if typeof(pose)~="CFrame" then return end
        nativeFrame,nativeFOV,changedCamera=data.Native,data.FOV,camera
        if s.NoShake and not self.NativeNoShake and typeof(data.Rigid)=="CFrame" and typeof(data.Shaken)=="CFrame" then
            pose=data.Rigid*data.Shaken:ToObjectSpace(data.Native)
        end
        if s.ThirdPerson and data.Playing then
            local desired=Vector3.new(s.Shoulder,s.Height,s.Distance)
            offset=offset and offset:Lerp(desired,Rules.Alpha(dt,s.Smoothness)) or desired
            local delta=pose:VectorToWorldSpace(offset)
            local maximum=delta.Magnitude
            local limit=maximum
            local map=workspace:FindFirstChild("Map")
            local geometry=map and map:FindFirstChild("Geometry")
            if not filterReady or geometry~=filterGeometry or not geometry and (data.Body~=filterBody or camera~=filterCamera) then
                filterReady,filterGeometry,filterBody,filterCamera=true,geometry,data.Body,camera
                if geometry then
                    params.RespectCanCollide=false
                    params.FilterType=Enum.RaycastFilterType.Include
                    params.FilterDescendantsInstances={geometry}
                else
                    params.RespectCanCollide=true
                    params.FilterType=Enum.RaycastFilterType.Exclude
                    params.FilterDescendantsInstances=data.Body and {data.Body,camera} or {camera}
                end
            end
            if s.Collision and maximum>0.001 then
                local hit=workspace:Spherecast(pose.Position,0.35,delta,params)
                if hit then limit=math.max(0,hit.Distance-0.08) end
            end
            length=Rules.Distance(length,maximum,limit,dt,s.Smoothness)
            pose=pose+(maximum>0.001 and delta*(length/maximum) or Vector3.zero)
            updateParts(data.Body,camera)
        else
            if modelCamera then restoreParts() end
            offset,length=nil,nil
        end
        local fov = s.CustomFOV and Rules.FOV(s.FOV,data.FOV,data.BaseFOV,s.PreserveZoom) or data.FOV
        if not Adapter and camera.FieldOfView~=fov then camera.FieldOfView=fov end
        if (s.NoShake and not self.NativeNoShake or s.ThirdPerson and data.Playing) and camera.CFrame~=pose then camera.CFrame=pose end
        appliedFrame,appliedFOV=camera.CFrame,camera.FieldOfView
        self.Frames+=1
    end
    local function before()
        if Adapter then return end
        if changedCamera and changedCamera.Parent and changedCamera.CFrame==appliedFrame and nativeFrame then changedCamera.CFrame=nativeFrame end
        if changedCamera and changedCamera.Parent and changedCamera.FieldOfView==appliedFOV and nativeFOV then changedCamera.FieldOfView=nativeFOV end
    end
    local function render(dt)
        local ok,err=pcall(C.Step,C,dt)
        if not ok then C.Errors+=1;C.LastError=tostring(err);restoreParts();restoreCamera() end
    end
    function C:Schedule()
        local active=self.Alive and self:Active()
        if active and not bound then
            if not Adapter then Run:BindToRenderStep(binding.."_Before",Enum.RenderPriority.Camera.Value-1,before) end
            Run:BindToRenderStep(binding,Enum.RenderPriority.Camera.Value+1,render)
            bound=true
        elseif not active and bound then
            Run:UnbindFromRenderStep(binding);Run:UnbindFromRenderStep(binding.."_Before");bound=false
        end
    end
    function C:Destroy()
        if not self.Alive then return end
        self.Alive=false
        self:Schedule()
        restoreParts();restoreCamera()
        if self.ScopeOverlay then self.ScopeOverlay:Destroy()end
        if Adapter then Adapter:Destroy() end
    end
    C.Adapter=Adapter
    return C
end
end)()
local CreateCameraMenu = (function()
return function(Context,CreateController,ViewmodelSettings)
    local C=CreateController({IsMenuOpen=function()return Context.Window.IsOpen end})
    if ViewmodelSettings then
        local load=Context.Library.LoadConfig
        Context.Library.LoadConfig=function(Self,json)
            local http=game:GetService("HttpService")
            local ok,data=pcall(http.JSONDecode,http,json)
            if ok and type(data)=="table"then json=http:JSONEncode(ViewmodelSettings.Migrate(data))end
            return load(Self,json)
        end
    end
    local Exit=Context.Library.Exit
    Context.Library.Exit=function(Self) C:Destroy();return Exit(Self) end
    local Main=Context.Page:Section({Name="Camera",Side=1})
    local Viewmodel=Context.Page:Section({Name="Viewmodel",Side=1})
    local chamsPage=assert(Context.ChamsPage,"Chams page missing")
    local partSections={
        Arms=chamsPage:Section({Name="Arms chams",Side=1}),
        Gloves=chamsPage:Section({Name="Gloves chams",Side=2}),
        Clothing=chamsPage:Section({Name="Clothing chams",Side=1}),
        Weapon=chamsPage:Section({Name="Gun chams",Side=2}),
        Knife=chamsPage:Section({Name="Knife chams",Side=1})}
    local materials={"SmoothPlastic","Plastic","Neon","ForceField","Glass","Metal","Hitboxsonaiser","Highlight"}
    local weaponMaterials={"Momentum","Plasma","Arc Veins","Momentum Xmas","Liquid Chrome","Frostbite","Carbon Fiber","Candy Cane","Studs","Glow"}
    local knifeMaterials=table.clone(weaponMaterials)
    table.insert(knifeMaterials,1,"Midas")
    local gloveMaterials=table.clone(materials)
    table.insert(gloveMaterials,1,"Azure")
    table.insert(gloveMaterials,2,"Crimson")
    table.insert(gloveMaterials,3,"Midas")
    local controls={}
    local resetting
    local function visibility()
        local shown={FOV=C.Settings.CustomFOV,PreserveZoom=C.Settings.CustomFOV,
            VMOffsetX=C.Settings.VMPositionEnabled,VMOffsetY=C.Settings.VMPositionEnabled,
            VMOffsetZ=C.Settings.VMPositionEnabled,VMReset=C.Settings.VMPositionEnabled,
            VMOffsetPitch=C.Settings.VMPositionEnabled,VMOffsetYaw=C.Settings.VMPositionEnabled,
            VMOffsetRoll=C.Settings.VMPositionEnabled}
        for _,group in ipairs({"Arms","Gloves","Clothing","Weapon","Knife"})do
            shown["VM"..group.."Material"]=C.Settings["VM"..group.."Enabled"]
            local wire=C.Settings["VM"..group.."Material"]=="Hitboxsonaiser"
            shown["VM"..group.."Transparency"]=C.Settings["VM"..group.."Enabled"]and not wire
            shown["VM"..group.."OutlineWidth"]=C.Settings["VM"..group.."Enabled"]and wire
        end
        for _,group in ipairs({"Weapon","Knife"})do
            local prefix="VM"..group
            local material=C.Settings[prefix.."Material"]
            local enabled=C.Settings[prefix.."Enabled"]
            local animated=material=="Plasma"or material=="Arc Veins"or material=="Liquid Chrome"
            local fixed=material=="Momentum Xmas"or material=="Frostbite"or material=="Carbon Fiber"or material=="Candy Cane"or material=="Momentum"or material=="Studs"or(group=="Knife"and material=="Midas")
            shown[prefix.."TextureSpeed"]=enabled and animated
            shown[prefix.."TextureScale"]=enabled and(animated or fixed)
            shown[prefix.."ColorPicker"]=material~="Candy Cane"and material~="Momentum"and material~="Midas"
        end
        local gloveTexture=C.Settings.VMGlovesMaterial=="Azure" or C.Settings.VMGlovesMaterial=="Crimson" or C.Settings.VMGlovesMaterial=="Midas"
        shown.VMGlovesColorPicker=not gloveTexture
        shown.VMGlovesTextureScale=C.Settings.VMGlovesEnabled and gloveTexture

        for key,value in pairs(shown) do
            if controls[key] then controls[key]:SetVisibility(value) end
        end
    end
    local function toggle(section,name,key,tooltip)
        local control=section:Toggle({Name=name,Flag="Camera_"..key,Default=C.Settings[key],Tooltip=tooltip or "",
            Callback=function(v)
                if not resetting then C:Set(key,v)end;visibility()
            end})
        controls[key]=control
        return control
    end
    local function slider(section,name,key,min,max,step,suffix)
        local control=section:Slider({Name=name,Flag="Camera_"..key,Min=min,Max=max,Decimals=step,
            Default=C.Settings[key],Suffix=suffix,Callback=function(v)if not resetting then C:Set(key,v)end end})
        controls[key]=control
        return control
    end
    local function picker(row,key)
        return row:Colorpicker({Flag="Camera_"..key,Default=C.Settings[key],Callback=function(v)if not resetting then C:Set(key,v)end end})
    end
    local function dropdown(section,name,key,items)
        controls[key]=section:Dropdown({Name=name,Flag="Camera_"..key,Items=items,Default=C.Settings[key],
            Callback=function(v)if v and not resetting then C:Set(key,v);visibility()end end})
        return controls[key]
    end
    -- A native expandable button plus texture cards. The existing material flag
    -- remains the same so saved profiles and viewmodel reset continue to work.
    local function materialPicker(section,group,items)
        local Library=Context.Library
        local flag="Camera_VM"..group.."Material"
        local key="VM"..group.."Material"
        local control={Value=C.Settings[key],Expanded=false,Visible=true,Cards={},Loading=false}
        local ordered=items
        local animatedNames={Plasma=true,["Arc Veins"]=true,["Liquid Chrome"]=true}
        local button=section:Button({Name="Material: "..control.Value,Callback=function()
            control:SetExpanded(not control.Expanded)
        end})
        local grid=Instance.new("Frame")
        grid.Name="Momentum"..group.."MaterialGrid"
        grid.BackgroundTransparency=1
        grid.BorderSizePixel=0
        grid.Size=UDim2.new(1,0,0,math.ceil(#ordered/3)*76-5)
        grid.Visible=false
        grid.Parent=section.Items.Content.Instance
        local layout=Instance.new("UIGridLayout")
        layout.CellSize=UDim2.new(1/3,-4,0,70)
        layout.CellPadding=UDim2.fromOffset(5,6)
        layout.SortOrder=Enum.SortOrder.LayoutOrder
        layout.Parent=grid
        local function round(instance,radius)
            local corner=Instance.new("UICorner")
            corner.CornerRadius=UDim.new(0,radius)
            corner.Parent=instance
        end
        local theme=Library.Theme

        local function refreshSelection()
            button:SetText("Material: "..control.Value)
            for name,card in pairs(control.Cards) do
                local selected=name==control.Value
                card.Stroke.Color=selected and Library.Theme.Accent or (Library.Theme["Inactive Text"] or Color3.fromRGB(85,85,91))
                card.Stroke.Thickness=selected and 2 or 1
                card.Stroke.Transparency=selected and 0 or .65
            end
        end
        local function loadPreviews()
            if control.Loading then return end
            control.Loading=true
            task.spawn(function()
                for _,name in ipairs(ordered) do
                    local card=control.Cards[name]
                    if not card.Button.Parent then break end
                    if Context.ViewmodelTextureFiles[name] and card.Image and card.Image.Image=="" then
                        local ok,asset=pcall(Context.ResolveViewmodelTexture,name)
                        if ok and type(asset)=="string" and asset~="" and card.Image.Parent then
                            card.Image.Image=asset
                        end
                    end
                end
                control.Loading=false
            end)
        end
        function control:SetExpanded(value)
            self.Expanded=value==true and self.Visible
            grid.Visible=self.Expanded
            refreshSelection()
            if self.Expanded then loadPreviews() end
        end
        function control:SetVisibility(value)
            self.Visible=value==true
            button:SetVisibility(self.Visible)
            if not self.Visible then self:SetExpanded(false) end
        end
        function control:Set(value)
            if type(value)~="string" or not table.find(items,value) then value=items[1] end
            self.Value=value
            Library.Flags[flag]=value
            refreshSelection()
            if not resetting then C:Set(key,value);visibility() end
        end
        for index,name in ipairs(ordered) do
            local card=Instance.new("TextButton")
            card.Name=name
            card.LayoutOrder=index
            card.Text=""
            card.AutoButtonColor=false
            card.BackgroundColor3=theme.Background or Color3.fromRGB(24,25,30)
            card.BorderSizePixel=0
            card.ClipsDescendants=true
            card.Parent=grid
            round(card,5)
            local stroke=Instance.new("UIStroke")
            stroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
            stroke.Parent=card

            local viewport=Instance.new("Frame")
            viewport.Name="PreviewArea"
            viewport.Size=UDim2.new(1,-8,1,-22)
            viewport.Position=UDim2.fromOffset(4,4)
            viewport.BorderSizePixel=0
            viewport.BackgroundColor3=Color3.fromRGB(45,46,52)
            viewport.ClipsDescendants=true
            viewport.Parent=card
            round(viewport,3)

            local preview=Instance.new("ImageLabel")
            preview.Name="Preview"
            preview.Size=UDim2.fromScale(1,1)
            preview.BorderSizePixel=0
            preview.BackgroundTransparency=1
            preview.Parent=viewport
            preview.ScaleType=Enum.ScaleType.Crop
            if not Context.ViewmodelTextureFiles[name] then
                local swatches={
                    SmoothPlastic=Color3.fromRGB(184,189,199),Plastic=Color3.fromRGB(136,142,151),
                    Neon=Color3.fromRGB(96,189,255),ForceField=Color3.fromRGB(111,146,224),
                    Glass=Color3.fromRGB(190,220,236),Metal=Color3.fromRGB(173,184,197),
                    Hitboxsonaiser=Color3.fromRGB(77,87,104),Highlight=Color3.fromRGB(167,217,255)
                }
                preview.BackgroundTransparency=0
                preview.BackgroundColor3=swatches[name] or Color3.new(1,1,1)
            end
            if name=="Glow" or name=="Highlight" then
                preview.BackgroundTransparency=0
                preview.BackgroundColor3=Color3.new(1,1,1)
                local gradient=Instance.new("UIGradient")
                gradient.Color=ColorSequence.new({
                    ColorSequenceKeypoint.new(0,Color3.fromRGB(28,66,125)),
                    ColorSequenceKeypoint.new(.5,Color3.fromRGB(145,219,255)),
                    ColorSequenceKeypoint.new(1,Color3.fromRGB(38,89,156))
                })
                gradient.Rotation=35
                gradient.Parent=preview
            end
            if animatedNames[name] then
                -- Overscan the texture once, then pan inside the fixed clip.
                -- No repeated sizing or discontinuous tile wrap.
                preview.Size=UDim2.fromScale(1.65,1.65)
                preview.Position=UDim2.fromScale(-.325,-.325)
                local tag=Instance.new("TextLabel")
                tag.Name="AnimatedTag"
                tag.Size=UDim2.fromOffset(45,12)
                tag.Position=UDim2.fromOffset(2,2)
                tag.BackgroundColor3=Color3.fromRGB(15,17,20)
                tag.BackgroundTransparency=.22
                tag.BorderSizePixel=0
                tag.Text="ANIMATED"
                tag.TextSize=8
                tag.TextColor3=Color3.fromRGB(240,245,250)
                tag.FontFace=Library.Font
                tag.ZIndex=4
                tag.Parent=viewport
                round(tag,3)
            end

            local label=Instance.new("TextLabel")
            label.BackgroundTransparency=1
            label.Size=UDim2.new(1,-4,0,16)
            label.Position=UDim2.new(0,2,1,-17)
            label.Text=name
            label.TextColor3=theme.Text or Color3.new(1,1,1)
            label.TextSize=10
            label.TextTruncate=Enum.TextTruncate.AtEnd
            label.FontFace=Library.Font
            label.Parent=card
            control.Cards[name]={Button=card,Stroke=stroke,Image=preview,Viewport=viewport,Animated=animatedNames[name]==true}
            Library:Connect(card.Activated,function()
                control:Set(name)
                control:SetExpanded(false)
            end)
        end
        -- Smooth continuous pan across an oversized preview with fixed dimensions.
        -- Sine easing avoids the jumps at the edge of a repeating tile.
        local elapsed=0
        Library:Connect(game:GetService("RunService").RenderStepped,function(dt)
            if not control.Expanded or not grid.Visible or not Context.Window.IsOpen then return end
            elapsed+=math.min(dt,.1)
            for _,card in pairs(control.Cards) do
                if card.Animated and card.Image.Image~="" then
                    local offset=.325+.24*math.sin(elapsed*.85)
                    card.Image.Position=UDim2.fromScale(-offset,-.325)
                end
            end
        end)
        Library.Flags[flag]=control.Value
        Library.SetFlags[flag]=function(value)control:Set(value)end
        refreshSelection()
        return control
    end

    local function resetViewmodel()
        C:ResetViewmodel();resetting=true
        for key,value in pairs(C.ViewmodelDefaults)do
            local setter=Context.Library.SetFlags["Camera_"..key]
            if setter then setter(value)end
        end
        resetting=false;visibility()
    end
    toggle(Main,"Custom FOV","CustomFOV",C.NativeFOV and "Uses the game's native setting (60–90°). Normal scope zoom is preserved." or "")
    slider(Main,"Field of view","FOV",C.FOVMin,C.FOVMax,1,"°")
    if not C.NativeFOV then
        toggle(Main,"Keep scope zoom","PreserveZoom","Preserves optical scope zoom.")
    else
        local status=Main:Label({Name="FOV unavailable"})
        status:SetVisibility(false)
        C.Adapter.OnFOVStatus=function(data)
            if not C.Alive then return end
            C.LastFOVError=data.Error
            status:SetVisibility(data.Error~=nil or data.Ready==false)
        end
    end
    toggle(Main,"No camera shake","NoShake","Removes camera shake; weapon recoil is preserved.")
    local third=Context.Page:Section({Name="Third person",Side=2})
    local thirdEnabled,thirdBind,thirdMode=false,nil,nil
    local input=game:GetService("UserInputService")
    local orbitBind,orbitMode
    local function syncOrbit()
        local armed=orbitBind and (orbitBind.Mode=="Always"or orbitBind.Toggled==true)
        if orbitBind and orbitBind.Mode=="Hold"then
            armed=armed and not Context.Window.IsOpen and not input:GetFocusedTextBox()
        end
        C:Set("ThirdPersonOrbit",C.Settings.ThirdPerson and armed==true)
    end
    local function syncThirdPerson()
        local mode=thirdBind and thirdBind.Mode
        local armed=thirdBind and (mode=="Always"or thirdBind.Toggled==true)
        C:Set("ThirdPerson",thirdEnabled and armed==true)
        syncOrbit()
    end
    local thirdToggle=third:Toggle({Name="Enabled",Flag="Camera_ThirdPersonEnabled",Default=false,
        Callback=function(value)
            thirdEnabled=value==true
            if thirdEnabled and thirdBind and thirdBind.Mode=="Always"then thirdBind:Press(true)end
            syncThirdPerson()
        end})
    thirdBind=thirdToggle:Keybind({Name="Third person",Flag="Camera_ThirdPersonBind",Default=Enum.KeyCode.V,Mode="Toggle",
        Callback=function()
            if thirdBind and thirdMode~=thirdBind.Mode then
                thirdMode=thirdBind.Mode
                if thirdMode~="Always"and thirdBind.Toggled then thirdBind:Release()end
            end
            syncThirdPerson()
        end})
    thirdMode=thirdBind.Mode
    orbitBind=third:Label({Name="Orbit view"}):Keybind({Name="Third person orbit",Flag="Camera_ThirdPersonOrbitBind",
        Default=Enum.KeyCode.X,Mode="Hold",Callback=function()
            if orbitBind and orbitMode~=orbitBind.Mode then
                orbitMode=orbitBind.Mode
                if orbitMode~="Always"and orbitBind.Toggled then orbitBind:Release()end
            end
            syncOrbit()
        end})
    orbitMode=orbitBind.Mode
    Context.Library:Connect(input.InputEnded,function(event)
        if orbitBind.Mode=="Hold"and (tostring(event.KeyCode)==orbitBind.Key or tostring(event.UserInputType)==orbitBind.Key)then
            orbitBind:Release()
            syncOrbit()
        end
    end)
    Context.Library:Connect(input.TextBoxFocused,function()
        if orbitBind.Mode=="Hold"then orbitBind:Release();syncOrbit()end
    end)
    Context.Library:Connect(input.WindowFocusReleased,function()
        if thirdBind.Mode=="Hold"then thirdBind:Release()end
        if orbitBind.Mode=="Hold"then orbitBind:Release();syncOrbit()end
    end)
    C.ThirdPersonToggle,C.ThirdPersonBind=thirdToggle,thirdBind
    syncThirdPerson()
    toggle(Viewmodel,"Custom position","VMPositionEnabled","Offsets the finished model without changing animations. Offsets fade out while aiming.")
    slider(Viewmodel,"Left / right","VMOffsetX",-2,2,.05," st")
    slider(Viewmodel,"Down / up","VMOffsetY",-2,2,.05," st")
    slider(Viewmodel,"Back / forward","VMOffsetZ",-2,2,.05," st")
    slider(Viewmodel,"Tilt up / down","VMOffsetPitch",-90,90,1,"°")
    slider(Viewmodel,"Turn left / right","VMOffsetYaw",-90,90,1,"°")
    slider(Viewmodel,"Roll","VMOffsetRoll",-180,180,1,"°")
    -- The reset row shows and hides together with the position sliders.
    local resetRow=Viewmodel:Button()
    local _,resetButton=resetRow:Add("Reset viewmodel",resetViewmodel)
    controls.VMReset=resetRow
    C.ViewmodelResetButton=resetButton
    toggle(Viewmodel,"Hide arms","VMHidden","Hides arms, sleeves and gloves while keeping the weapon visible.")
    toggle(Viewmodel,"Remove sleeves","VMNoSleeves")
    toggle(Viewmodel,"Remove gloves","VMNoGloves")
    for _,group in ipairs({"Arms","Gloves","Clothing","Weapon","Knife"})do
        local section=partSections[group]
        local row=toggle(section,"Enabled","VM"..group.."Enabled")
        local colorPicker=picker(row,"VM"..group.."Color")
        if group=="Weapon" or group=="Knife" or group=="Gloves" then controls["VM"..group.."ColorPicker"]=colorPicker end
        if group=="Weapon"or group=="Knife"then
            controls["VM"..group.."Material"]=materialPicker(section,group,group=="Knife"and knifeMaterials or weaponMaterials)
        elseif group=="Gloves" then
            controls.VMGlovesMaterial=materialPicker(section,group,gloveMaterials)
            slider(section,"Texture scale","VMGlovesTextureScale",.25,4,.05," st")
        elseif group=="Arms" then
            controls.VMArmsMaterial=materialPicker(section,group,materials)
        else
            dropdown(section,"Material","VM"..group.."Material",materials)
        end
        if group=="Weapon"or group=="Knife"then
            slider(section,"Texture speed","VM"..group.."TextureSpeed",0,3,.05," st/s")
            slider(section,"Texture scale","VM"..group.."TextureScale",.25,4,.05," st")
        end
        slider(section,"Line thickness","VM"..group.."OutlineWidth",.002,.06,.001," st")
        local key="VM"..group.."Transparency"
        controls[key]=section:Slider({Name="Transparency",Flag="Camera_"..key,Min=0,Max=100,
            Default=C.Settings[key]*100,Decimals=1,Suffix="%",
            Callback=function(v)if not resetting then C:Set(key,v/100)end end})
    end
    visibility()
    C.Controls=controls
    C.ViewmodelSections=partSections
    return C
end
end)()
local ViewmodelSettings = (function()
local S={Groups={"Arms","Gloves","Clothing","Weapon","Knife"}}
function S.Migrate(data)
    local out=table.clone(data)
    local p="Camera_VM"
    for key,value in pairs(out)do
        if type(key)=="string"and key:sub(1,#p)==p then
            if key:sub(-8)=="Material"and (value=="Grid"or value=="Wireframe")then out[key]="Hitboxsonaiser"end
            if key:match("GridPattern$")or key:match("GridSize$")or key:match("GridThickness$")then out[key]=nil end
        end
    end
    if data[p.."Chams"]~=nil then
        for _,group in ipairs({"Arms","Gloves","Clothing"})do
            if data[p..group.."Enabled"]==nil then
                out[p..group.."Enabled"]=data[p.."Chams"]==true
                out[p..group.."Transparency"]=data[p.."Transparency"]or 0
                if not data[p..group.."Override"]then
                    out[p..group.."Color"]=data[p.."Color"]or out[p..group.."Color"]
                    out[p..group.."Material"]=data[p.."Material"]or out[p..group.."Material"]
                end
            end
        end
    end
    -- Older profiles used Weapon for all held items; seed the new knife flags once when absent.
    if out[p.."KnifeEnabled"]==nil and out[p.."WeaponEnabled"]~=nil then
        for _,suffix in ipairs({"Enabled","Color","Material","Transparency","OutlineWidth","Reflectance","TextureSpeed","TextureScale"})do
            if out[p.."Knife"..suffix]==nil then out[p.."Knife"..suffix]=out[p.."Weapon"..suffix]end
        end
    end
    -- New independent controls replace the common master/override switches.
    for _,key in ipairs({"Chams","Color","Material","Transparency","ArmsOverride","GlovesOverride","ClothingOverride"})do out[p..key]=nil end
    return out
end
return S
end)()
-- Custom assets are stored in the project's GitHub repository and cached on demand.
local HostedAssetBase="https://raw.githubusercontent.com/lowknexx/kontra/main/assets/"
local HostedAssets={
    ["noise-perlin.png"]="c4bd4ec3",
    ["noise-ridged.png"]="0470d968",
    ["momentum-xmas-sprite.png"]="24b18b23",
    ["hitsound.mp3"]="243fd94f",
    ["liquid-chrome.png"]="98a14c2b",
    ["frostbite.png"]="31c43aa1",
    ["carbonfiber.png"]="1a45fc78",
    ["candy-cane.png"]="e91d33f8",
    ["momentum.png"]="d3e734cd",
    ["stud.png"]="b6742217",
    ["azure.png"]="328aaded",
    ["crimson.png"]="7b3dce15",
    ["midas.png"]="af13cf28",
    ["hitmarker.png"]="hitmarker-v1",
}
local HostedAssetCache={}
local function ResolveHostedAsset(filename)
    if HostedAssetCache[filename] then return HostedAssetCache[filename] end
    local revision=HostedAssets[filename]
    if not revision then return "" end
    local ok,asset=pcall(function()
        local folder="Shark.Hook/Assets"
        if not isfolder("Shark.Hook") then makefolder("Shark.Hook") end
        if not isfolder(folder) then makefolder(folder) end
        local path=folder.."/"..revision.."-"..filename
        local function valid(bytes)
            if type(bytes)~="string" or #bytes<100 then return false end
            if filename:sub(-4)==".png" then return bytes:sub(1,8)=="\137PNG\013\010\026\010" end
            local a,b=bytes:byte(1,2)
            return bytes:sub(1,3)=="ID3" or (a==255 and b>=224)
        end
        if not isfile(path) or not valid(readfile(path)) then
            local bytes=HttpGet(HostedAssetBase..filename)
            assert(valid(bytes),"Invalid hosted asset: "..filename)
            writefile(path,bytes)
        end
        return assert(getcustomasset or getsynasset,"Local asset API unavailable")(path)
    end)
    if not ok then
        Log("Asset "..filename..": "..tostring(asset))
        return ""
    end
    HostedAssetCache[filename]=asset
    return asset
end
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
local function ResolveViewmodelTexture(name)
    local filename=ViewmodelTextureFiles[name]
    return filename and ResolveHostedAsset(filename) or ""
end

local CreateKontraCamera = (function()
-- Native camera effects run in Handler. Only small status messages cross states.
return function(NativeFOVSource,TransitionSource,ThirdPersonSource,ViewmodelSource,OverridesSource,PolicySource,CrosshairSource,ScopeSource,PartOutlinesSource,Options)
    Options=Options or {}
    local http=game:GetService("HttpService")
    local token=http:GenerateGUID(false)
    local signal=Instance.new("BindableEvent")
    local B={Alive=true,Enabled=false,ManagesFOV=true,ManagesNoShake=true,ManagesThirdPerson=true,
        ThirdPersonAvailable=true,FOVMin=60,FOVMax=90,FOVReady=false,Stats={Bound=false,Frames=0}}
    local state,visualStage,uiOutlines
    local vmHighlights={}
    local function elevateUI()if type(setthreadidentity)=="function"then pcall(setthreadidentity,8)end end
    local function clearHighlight(part)
        local h=vmHighlights[part]
        if h then elevateUI();h:Destroy();vmHighlights[part]=nil end
    end
    local function finish()
        if B.Finalized then return end
        B.Finalized=true
        if B.Connection then B.Connection:Disconnect()end
        if visualStage then visualStage:Destroy()end
        if uiOutlines then uiOutlines:Destroy()end
        for part in pairs(vmHighlights)do clearHighlight(part)end
        signal:Destroy()
    end
    B.Connection=signal.Event:Connect(function(key,data)
        if key~=token or type(data)~="table"then return end
        if data.Kind=="Destroyed"then if B.PendingDestroy then finish()end;return end
        if not B.Alive then return end
        if data.Kind=="FOV"then
            B.FOVReady,B.FOVError,B.FOVValue=data.Ready,data.Error,data.Value
            if data.Min then B.FOVMin,B.FOVMax=data.Min,data.Max end
            if B.OnFOVStatus then B.OnFOVStatus(data)end
        elseif data.Kind=="State"then
            if visualStage then
                data.Body=visualStage.Model~=nil;data.VisualFrames=visualStage.Frames
                data.StageError=visualStage.LastError or data.StageError
            end
            B.Stats=data
        elseif data.Kind=="Scope"then
            B.ScopeStatus=data
            if B.OnScopeStatus then B.OnScopeStatus(data)end
        elseif data.Kind=="Visual"then
            if visualStage then visualStage:SetSource(data.Model)end
        elseif data.Kind=="Outline"and uiOutlines then
            elevateUI()
            if data.Action=="Set"then uiOutlines:Set(data.Part,data.Group,data.Color,data.Width,data.Enabled)
            elseif data.Action=="Remove"then uiOutlines:Remove(data.Part)
            elseif data.Action=="Clear"then uiOutlines:Clear(data.Group)
            elseif data.Action=="Visible"then uiOutlines:SetVisible(data.Group,data.Enabled)
            elseif data.Action=="Color"then uiOutlines:SetColor(data.Group,data.Color)end
        elseif data.Kind=="ViewmodelHighlight"then
            elevateUI()
            if not data.Enabled or not data.Part or not data.Part.Parent then clearHighlight(data.Part)
            else
                local h=vmHighlights[data.Part]
                if not h then
                    h=Instance.new("Highlight");h.Name="SharkHookViewmodelHighlight";h.Adornee=data.Part
                    h.OutlineTransparency=1;h.DepthMode=Enum.HighlightDepthMode.AlwaysOnTop
                    h.Parent=Options.Parent or gethui();vmHighlights[data.Part]=h
                end
                h.FillColor,h.FillTransparency,h.Enabled=data.Color,data.Alpha,not data.Hidden
            end
        elseif data.Error then B.LastError=data.Error end
    end)
    if Options.CreateVisualStage then
        -- Runs after the actor's last-step camera write, so the body is drawn from the third-person pose.
        visualStage=Options.CreateVisualStage({Parent=Options.Parent,RenderPriority=1000010,OnVisual=function(model,world)
            B.LocalVisual,B.LocalVisualWorld=model,world
            if B.OnVisualChanged then B.OnVisualChanged(model,world)end
        end})
    end
    function B:SetCustomCharacter(preset)
        if visualStage then visualStage:SetCustomCharacter(preset)end
    end
    if PartOutlinesSource then uiOutlines=assert(loadstring(PartOutlinesSource))()({Parent=Options.Parent,Elevate=elevateUI})end
    local source=[[
local signal,token,fovSource,transitionSource,thirdSource,viewmodelSource,overridesSource,policySource,crosshairSource,scopeSource,outlinesSource=...
local NewFOV=assert(loadstring(fovSource))()
local NewTransition=assert(loadstring(transitionSource))()
local NewThird=assert(loadstring(thirdSource))()
local NewViewmodel=assert(loadstring(viewmodelSource))()
local NewOverrides=assert(loadstring(overridesSource))()
local policy=assert(loadstring(policySource))()
local NewCrosshair=assert(loadstring(crosshairSource))()
local NewScope=assert(loadstring(scopeSource))()
local Env=getgenv()
local previous=Env.SharkHookCameraBridge
if previous and previous.Destroy then previous:Destroy()end
local Run=game:GetService("RunService")
local binding="SharkHookCameraNative_"..token
local B={Alive=true,Token=token,NoShake=false,Bound=false,Frames=0,NoShakeFrames=0,TotalCPU=0,MaxCPU=0,FOVRequest=0}
Env.SharkHookCameraBridge=B
local camera,characters,modelClass,weapons,settings,binds,config,nativeScope
for _,v in ipairs(getgc(true))do
    if type(v)~="table"then continue end
    if type(rawget(v,"GetRigidCFrame"))=="function"and type(rawget(v,"GetAppliedCFrame"))=="function"
        and type(rawget(v,"GetSettingsFieldOfView"))=="function"then camera=v end
    if type(rawget(v,"GetCharacter"))=="function"and rawget(v,"OnPostCharacterSpawn")then characters=v end
    if type(rawget(v,"Pose"))=="function"and type(rawget(v,"StepBodyYaw"))=="function"and rawget(v,"RenderOffset")then modelClass=v end
    if type(rawget(v,"GetCurrentWeapon"))=="function"and rawget(v,"OnWeaponChanged")then weapons=v end
    if type(rawget(v,"Sliders"))=="table"and type(rawget(v,"GetPlayerSettings"))=="function"then settings=v end
    if type(rawget(v,"FramePriority"))=="table"and type(rawget(v,"HasFramePriority"))=="function"then binds=v end
    if type(rawget(v,"GetConfig"))=="function"and rawget(v,"Updated")then config=v end
    if type(rawget(v,"SetWeapon"))=="function"and type(rawget(v,"LineCheck"))=="function"
        and type(rawget(v,"SetBuymenuOpen"))=="function"then nativeScope=v end
end
-- Cosmetic UI stays in the main state. The game actor sends small style events only.
local outlines={}
function outlines:Set(part,group,color,width,enabled)signal:Fire(token,{Kind="Outline",Action="Set",Part=part,Group=group,Color=color,Width=width,Enabled=enabled})end
function outlines:Remove(part)signal:Fire(token,{Kind="Outline",Action="Remove",Part=part})end
function outlines:Clear(group)signal:Fire(token,{Kind="Outline",Action="Clear",Group=group})end
function outlines:SetVisible(group,value)signal:Fire(token,{Kind="Outline",Action="Visible",Group=group,Enabled=value})end
function outlines:SetColor(group,color)signal:Fire(token,{Kind="Outline",Action="Color",Group=group,Color=color})end
function outlines:Destroy()self:Clear()end
local viewmodel=camera and weapons and NewViewmodel({Camera=camera,Weapons=weapons,Outlines=outlines,
    HighlightSink=function(part,style,hidden)
        signal:Fire(token,{Kind="ViewmodelHighlight",Part=part,Enabled=style~=nil,
            Color=style and style.Color,Alpha=style and style.Alpha,Hidden=hidden})
    end},NewOverrides)
local crosshair=NewCrosshair(NewOverrides)
-- Third person: the posing rig stays unparented in this actor; the main state renders its copy (Kind="Visual").
-- Built lazily on first use, so a disabled feature loads no posing system and builds no avatar.
local third,thirdFailed
local function ensureThird()
    if third or thirdFailed then return third end
    local ok,err=pcall(function()
        assert(camera and characters and modelClass,"Local character visual unavailable")
        local legSystem=require(game.ReplicatedStorage.Shared.LegSystem)
        local rig=game.ReplicatedStorage.Shared.Managers.AnimationManager.Rigs.Character.Character
        local characterConfig=config and config.GetConfig().Character
        local legConfig={WalkFolder=rig.Walk,CrouchFolder=rig.Crouch,ClimbFolder=rig.Climb}
        if characterConfig then
            legConfig.DuckDrop=characterConfig.StandCollisionSize.Y-characterConfig.DuckCollisionSize.Y
            legConfig.LadderReach=characterConfig.StandCollisionSize.X*.5
        end
        third=NewThird({Camera=camera,Characters=characters,Model=modelClass,Weapons=weapons,Viewmodel=viewmodel,
            LegSystem=legSystem,LegConfig=legConfig,Policy=policy,Crosshair=crosshair,
            OnVisual=function(model)signal:Fire(token,{Kind="Visual",Model=model})end})
        third.NoZoom=B.ThirdNoZoom==true
    end)
    if not ok then thirdFailed=true;signal:Fire(token,{Error=tostring(err)})end
    return third
end
local function readFOV()
    local data=settings and settings.GetPlayerSettings()
    return data and data.Game and data.Game.Gameplay and data.Game.Gameplay["Field Of View"]
end
local nativeFOV
if settings then
    local slider
    for _,row in pairs(settings.Sliders)do
        if type(row)=="table"and row.Name=="Field Of View"and type(row.Set)=="function"then
            if slider then slider=nil;break end
            slider=row
        end
    end
    if slider then nativeFOV=NewFOV(slider,readFOV)end
end
local function fovStatus(err)
    signal:Fire(token,{Kind="FOV",Ready=nativeFOV~=nil,Value=readFOV(),
        Min=nativeFOV and nativeFOV.Min,Max=nativeFOV and nativeFOV.Max,Error=err})
end
local function status()
    local value=third and third:Stats()or {}
    local vm=viewmodel and viewmodel:Stats()or {}
    signal:Fire(token,{Kind="State",Bound=B.Bound,Frames=B.Frames,Body=value.body==true,
        ThirdPersonNoZoom=value.noZoom==true,
        StageError=value.stageError,
        Builds=value.builds or 0,Mode=value.mode,Viewmodel=vm.model,ViewmodelProperties=vm.properties or 0,
        ViewmodelTracked=vm.tracked or 0,ViewmodelStylePasses=vm.stylePasses or 0,
        AverageMs=B.Frames>0 and B.TotalCPU*1000/B.Frames or 0,MaxMs=B.MaxCPU*1000})
end
-- Render-only camera writes. Kontra's anti-cheat kicks within half a second when workspace.CurrentCamera is left
-- away from the game's own pose (isolated live test, 2026-11-10). The same offset written as the very last render
-- step and put back right after the frame is drawn (PreAnimation) ran without a kick: the picture uses our pose,
-- while everything between frames reads the game's.
local applyBinding="SharkHookCameraApply_"..token
local ApplyPriority=1000000
local pending,lastApplied,lastNative
local function restore()
    local current=workspace.CurrentCamera
    if current and lastApplied and current.CFrame==lastApplied and lastNative then current.CFrame=lastNative end
    pending,lastApplied,lastNative=nil,nil,nil
end
local function apply()
    local current=workspace.CurrentCamera
    if not pending or not current then pending=nil;return end
    lastNative=current.CFrame
    if lastNative~=pending then current.CFrame=pending;lastApplied=pending else lastApplied,lastNative=nil,nil end
    pending=nil
end
local afterRender=Run.PreAnimation:Connect(restore)
local read,frame,scope
function B:Schedule()
    local active=self.Alive and(self.NoShake or self.Transition~=nil or third and (third.Enabled or third.NeedsFrame)
        or viewmodel and viewmodel:NeedsFrame()or scope and scope:NeedsFrame())
    if active and not self.Bound then
        Run:BindToRenderStep(binding,Enum.RenderPriority.Camera.Value-2,frame)
        Run:BindToRenderStep(applyBinding,ApplyPriority,apply);self.Bound=true
    elseif not active and self.Bound then
        Run:UnbindFromRenderStep(binding);Run:UnbindFromRenderStep(applyBinding);self.Bound=false;restore()
        task.defer(status) -- publish the final mode instead of a stale "leaving"
    end
end
local function transition(from,to)
    if not camera or type(camera.SetFOVAmount)~="function"or math.abs(from-to)<.001 then B.Transition=nil;B:Schedule();return end
    B.Transition=NewTransition(from,to,.3)
    camera.SetFOVAmount(from);B:Schedule()
end
function B:SetFOV(enabled,value)
    self.FOVRequest+=1
    local request=self.FOVRequest
    if not enabled then
        self.Transition=nil
        local from=camera and camera.GetFieldOfView()
        local changed=false
        local ok,err=pcall(function()if nativeFOV then changed=nativeFOV:Release()end end)
        if ok and changed and from then transition(from,camera.GetFieldOfView())end
        self:Schedule();fovStatus(not ok and tostring(err)or nil);return
    end
    if not nativeFOV then fovStatus("Native Field Of View slider unavailable");return end
    task.delay(.18,function()
        if not self.Alive or self.FOVRequest~=request then return end
        local from=camera and camera.GetFieldOfView()
        local ok,err=pcall(nativeFOV.Apply,nativeFOV,value)
        if ok and from then transition(from,camera.GetFieldOfView())end
        fovStatus(not ok and tostring(err)or nil)
    end)
end
function B:SetNoShake(value)
    self.NoShake=value==true
    if not self.NoShake then restore()end
    self:Schedule();status()
end
function B:SetThirdPerson(value)
    if not value.ThirdPerson then crosshair:SetThirdPerson(false,false)end
    if value.ThirdPerson then ensureThird()end
    if third then third:Configure(value)
    elseif value.ThirdPerson then signal:Fire(token,{Error="Local character visual unavailable"})end
    if not value.ThirdPerson and scope then scope:SetThirdPersonScope(false)end
    self:Schedule();status()
end
function B:SetViewmodel(value)
    if viewmodel then viewmodel:Configure(value)end
    self:Schedule();status()
end
function B:SetViewmodelPosition(enabled,x,y,z,pitch,yaw,roll)
    local wasBound=self.Bound
    if viewmodel then viewmodel:Configure({PositionEnabled=enabled,OffsetX=x,OffsetY=y,OffsetZ=z,
        OffsetPitch=pitch or 0,OffsetYaw=yaw or 0,OffsetRoll=roll or 0})end
    self:Schedule()
    if self.Bound~=wasBound then status()end
end
function B:SetScopeSettings(value)
    B.ThirdNoZoom=value.NoZoom==true or value.CustomFOV==true
    if third then third.NoZoom=B.ThirdNoZoom end
    if scope then scope:Configure(value)end
    self:Schedule();status()
end
local statusTime=0
read=function(dt)
    if not camera then return end
    if B.Transition then
        local value,done=B.Transition:Step(dt,camera.GetFieldOfView())
        if value then camera.SetFOVAmount(value)end
        if done then B.Transition=nil end
    end
    if not B.NoShake and not (third and (third.Enabled or third.NeedsFrame))
        and not(viewmodel and viewmodel:NeedsFrame())and not(scope and scope:NeedsFrame())then B:Schedule();return end
    local priorities=binds and binds.FramePriority or {}
    local allowed=not camera.IsLockedToScene()and not priorities.MainMenu and not priorities.MatchEnd and not priorities.RobloxMenu
    if scope then scope:Step(allowed)end
    if not B.NoShake and not(third and(third.Enabled or third.NeedsFrame))and not(viewmodel and viewmodel:NeedsFrame())then
        B:Schedule();return
    end
    local playing=camera.GetTarget()==1 and characters~=nil and not not characters.IsAlive()
    local native,rigid,shaken=camera.GetAppliedCFrame(),camera.GetRigidCFrame(),camera.GetCFrame()
    local output=native
    if B.NoShake and allowed then output=rigid*shaken:ToObjectSpace(native);B.NoShakeFrames+=1 end
    if third then output=third:Step(dt,output,rigid,playing,allowed)end
    if scope then
        local optical=third and third.Enabled and third.Mode=="scoped"and playing and allowed
            and weapons and policy.OpticalScoped(weapons.GetCurrentWeapon())
        scope:SetThirdPersonScope(optical)
    end
    if viewmodel then viewmodel:Step(allowed,playing)end
    if B.NoShake and allowed or third and (third.Enabled or third.NeedsFrame) and playing and allowed then
        pending=output -- written by apply() as the last render step, restored after the frame
    else restore()end
    statusTime+=dt
    if statusTime>=.5 then statusTime=0;status()end
    B:Schedule()
end
frame=function(dt)
    local started=os.clock()
    local ok,err=pcall(read,dt)
    local cost=os.clock()-started
    B.Frames+=1;B.TotalCPU+=cost;B.MaxCPU=math.max(B.MaxCPU,cost)
    if not ok then
        B.NoShake,B.Transition=false,nil
        restore()
        if third then third.Enabled=false;third:Suspend(true)end
        if viewmodel then viewmodel:Configure({PositionEnabled=false})end
        if scope then scope:SetThirdPersonScope(false);scope:Configure({NoZoom=false,NoBlack=false,Custom=false,CustomFOV=false})end
        B.LastError=tostring(err)
        signal:Fire(token,{Error=B.LastError})
        B:Schedule();status()
    end
end
scope=camera and NewScope({Camera=camera,NativeScope=nativeScope,OnState=function(data)
    data.Kind="Scope";signal:Fire(token,data);B:Schedule()
end},NewOverrides)
function B:Destroy()
    if not self.Alive then return end
    self.Alive=false;self.FOVRequest+=1;self.Transition=nil;self.NoShake=false
    restore();afterRender:Disconnect()
    if third then third:Destroy()end
    if viewmodel then viewmodel:Destroy()end
    crosshair:Destroy()
    if scope then scope:Destroy()end
    if nativeFOV then pcall(nativeFOV.Destroy,nativeFOV)end
    self:Schedule()
    signal:Fire(token,{Kind="Destroyed"})
    if Env.SharkHookCameraBridge==self then Env.SharkHookCameraBridge=nil end
end
fovStatus();status()
]]
    local started=false
    local function startNative()
    if started then return state~=nil end
    started=true
    local ok,err=pcall(function()
        local handler=game:GetService("ReplicatedStorage"):FindFirstChild("Handler")
        assert(handler and type(getluastate)=="function","Camera state unavailable")
        state=getluastate(handler);assert(state,"Camera state unavailable")
        state:Execute(source,signal,token,NativeFOVSource,TransitionSource,ThirdPersonSource,ViewmodelSource,OverridesSource,PolicySource,CrosshairSource,ScopeSource,PartOutlinesSource)
    end)
    if not ok then
        state=nil;B.LastError=tostring(err)
        if B.OnFOVStatus then B.OnFOVStatus({Ready=false,Error=B.LastError})end
    end
    return ok
    end
    local function send(method,args,activate)
        if not B.Alive then return end
        if not started and not activate then return end
        if not state and not startNative()then return end
        local ok,err=pcall(state.Execute,state,string.format(
            "local b=getgenv().SharkHookCameraBridge if b and b.Token==%q then b:%s(%s)end",token,method,args))
        if not ok then B.LastError=tostring(err)end
    end
    function B:SetEnabled()end -- all Kontra effects are native; no pose stream
    function B:Read()return nil end
    function B:SetFOV(enabled,value)
        enabled=enabled==true
        value=math.clamp(math.round(value),self.FOVMin,self.FOVMax)
        if self.FOVEnabled==enabled and self.FOVRequestedValue==value then return end
        self.FOVEnabled,self.FOVRequestedValue=enabled,value
        send("SetFOV",tostring(enabled)..","..tostring(value),enabled)
    end
    function B:SetNoShake(value)
        value=value==true
        if self.NoShake==value then return end
        self.NoShake=value;send("SetNoShake",tostring(value),value)
    end
    function B:SetThirdPerson(settings)
        local value={ThirdPerson=settings.ThirdPerson==true,ThirdPersonOrbit=settings.ThirdPerson==true and settings.ThirdPersonOrbit==true}
        for _,key in ipairs({"Distance","Height","Shoulder","Smoothness","Collision","ShowViewmodel","HideCrosshair"})do value[key]=settings[key]end
        local json=http:JSONEncode(value)
        if json==self.ThirdPersonJSON then return end
        self.ThirdPersonJSON=json
        send("SetThirdPerson",string.format("game:GetService('HttpService'):JSONDecode(%q)",json),value.ThirdPerson)
    end
    -- Position and rotation (degrees) for the viewmodel, as arguments of the remote SetViewmodelPosition call.
    local function positionArgs(settings)
        return string.format("%s,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g",tostring(settings.VMPositionEnabled),
            settings.VMOffsetX,settings.VMOffsetY,settings.VMOffsetZ,
            settings.VMOffsetPitch or 0,settings.VMOffsetYaw or 0,settings.VMOffsetRoll or 0)
    end
    function B:SetViewmodel(settings)
        local value={}
        for _,key in ipairs({"PositionEnabled","OffsetX","OffsetY","OffsetZ","OffsetPitch","OffsetYaw","OffsetRoll",
            "Chams","Material","Transparency","Hidden","NoSleeves","NoGloves"})do
            value[key]=settings["VM"..key]
        end
        local colors={"Color","ArmsColor","GlovesColor","ClothingColor","WeaponColor","KnifeColor"}
        for _,group in ipairs({"Arms","Gloves","Clothing","Weapon","Knife"})do
            for _,suffix in ipairs({"Enabled","Transparency","Override","Material","OutlineWidth","Reflectance"})do value[group..suffix]=settings["VM"..group..suffix]end
            value[group.."Variant"]=""
            if (value[group.."Material"]=="Grid"or value[group.."Material"]=="Wireframe")then value[group.."Material"]="Hitboxsonaiser"end
        end
        for _,group in ipairs({"Weapon","Knife"})do
            value[group.."TextureSpeed"]=settings["VM"..group.."TextureSpeed"]
            value[group.."TextureScale"]=settings["VM"..group.."TextureScale"]
            value[group.."Texture"]=settings["VM"..group.."Enabled"]and ResolveViewmodelTexture(value[group.."Material"])or ""
        end
        value.GlovesTextureScale=settings.VMGlovesTextureScale
        value.GlovesTexture=settings.VMGlovesEnabled and (value.GlovesMaterial=="Azure" or value.GlovesMaterial=="Crimson" or value.GlovesMaterial=="Midas") and ResolveViewmodelTexture(value.GlovesMaterial) or ""
        for _,key in ipairs(colors)do local c=settings["VM"..key];value[key]={c.R,c.G,c.B}end
        local json=http:JSONEncode(value)
        local args=string.format("(function()local v=game:GetService('HttpService'):JSONDecode(%q)for _,k in ipairs({'Color','ArmsColor','GlovesColor','ClothingColor','WeaponColor','KnifeColor'})do local c=v[k];v[k]=Color3.new(c[1],c[2],c[3])end return v end)()",json)
        if args==self.ViewmodelArgs then return end
        local active=settings.VMChams or settings.VMHidden or settings.VMNoSleeves or settings.VMNoGloves
        for _,group in ipairs({"Arms","Gloves","Clothing","Weapon","Knife"})do active=active or settings["VM"..group.."Enabled"]end
        active=active or settings.VMPositionEnabled
        self.ViewmodelArgs=args;send("SetViewmodel",args,active)
        self.ViewmodelPositionArgs=positionArgs(settings)
    end
    function B:SetViewmodelPosition(settings)
        local args=positionArgs(settings)
        if args==self.ViewmodelPositionArgs then return end
        self.ViewmodelPositionArgs=args;self.ViewmodelArgs=nil;send("SetViewmodelPosition",args,settings.VMPositionEnabled)
    end
    function B:SetScopeSettings(settings)
        local thirdNoZoom=settings.ThirdPerson==true and settings.ScopeNoZoom==true
        local a,b,c=settings.ScopeNoZoom==true,settings.ScopeNoBlack==true or settings.ScopeRemoveAll==true or thirdNoZoom,settings.ScopeCustom==true or settings.ScopeRemoveAll==true or thirdNoZoom
        local zoom,value=settings.ScopeCustomFOV==true,settings.ScopeFOV or 70
        if self.ScopeNoZoom==a and self.ScopeNoBlack==b and self.ScopeCustom==c and self.ScopeCustomFOV==zoom and self.ScopeFOV==value then return end
        self.ScopeNoZoom,self.ScopeNoBlack,self.ScopeCustom,self.ScopeCustomFOV,self.ScopeFOV=a,b,c,zoom,value
        send("SetScopeSettings",string.format("{NoZoom=%s,NoBlack=%s,Custom=%s,CustomFOV=%s,FOV=%.3f}",tostring(a),tostring(b),tostring(c),tostring(zoom),value),a or b or c or zoom)
    end
    function B:Destroy()
        if not self.Alive then return end
        self.PendingDestroy=true
        send("Destroy","")
        self.Alive=false;self.OnFOVStatus=nil;self.OnScopeStatus=nil;self.OnVisualChanged=nil
        self.LocalVisual,self.LocalVisualWorld=nil,nil
        if not started then finish()else task.delay(2,finish)end
    end
    return B
end
end)()
local CreateVisualStage = (function()
-- UI-state rendering of an actor-owned, unparented cosmetic rig.
-- Motor poses cross through live Instance references; the actor never reads protected UI.
return function(D)
    local S={Alive=true,Frames=0,Errors=0,Pairs={},Ordered={},Bones={},Connections={},CustomRequest=0}
    local run=D.RunService or game:GetService("RunService")
    local binding="SharkHookVisualStage_"..game:GetService("HttpService"):GenerateGUID(false)
    local function elevate()if type(setthreadidentity)=="function"then pcall(setthreadidentity,8)end end
    local function clearModel()
        if D.OnVisual then D.OnVisual(nil,nil)end
        if S.Model then S.Model:Destroy();S.Model=nil end
        table.clear(S.Pairs);table.clear(S.Ordered);table.clear(S.Bones);S.Root=nil
        S.CustomRig=nil
    end
    local function disconnect()
        for _,c in ipairs(S.Connections)do c:Disconnect()end;table.clear(S.Connections)
    end
    local function ensureGUI()
        if S.Gui then return end
        elevate()
        local gui=Instance.new("ScreenGui")
        gui.Name,gui.IgnoreGuiInset,gui.ResetOnSpawn,gui.DisplayOrder="SharkHookThirdPerson",true,false,-5
        local frame=Instance.new("ViewportFrame")
        frame.Size,frame.BackgroundTransparency,frame.BorderSizePixel,frame.Visible=UDim2.fromScale(1,1),1,0,false
        frame.Ambient,frame.LightColor,frame.LightDirection=Color3.fromRGB(150,150,155),Color3.fromRGB(235,230,220),Vector3.new(-.6,-1,-.4)
        local camera=Instance.new("Camera");camera.Parent=frame;frame.CurrentCamera=camera
        local world=Instance.new("WorldModel");world.Parent=frame;frame.Parent=gui
        S.Gui,S.Frame,S.Camera,S.World=gui,frame,camera,world
        gui.Parent=D.Parent or gethui()
    end
    local function mapTree(source,target,map)
        if source:IsA("BasePart")then map[source]=target
        elseif source:IsA("Bone")then S.Bones[#S.Bones+1]={Source=source,Target=target}end
        local targets=target:GetChildren();local used={}
        for _,child in ipairs(source:GetChildren())do
            for i,copy in ipairs(targets)do
                if not used[i]and copy.Name==child.Name and copy.ClassName==child.ClassName then
                    used[i]=true;mapTree(child,copy,map);break
                end
            end
        end
    end
    local function attachmentPart(attachment)
        local offset=CFrame.identity
        local node=attachment
        while node and node:IsA("Attachment")do
            local localFrame=node:IsA("Bone")and node.TransformedCFrame or node.CFrame
            offset=localFrame*offset
            node=node.Parent
        end
        if node and node:IsA("BasePart")then return node,offset end
    end
    local function jointRelative(j)
        local node=j.Source
        if j.Kind=="Offset"then return j.Offset end
        if not node or not node.Parent then return nil end
        if j.Kind=="Attachment"or j.Kind=="AnimationAttachment"then
            local a,af=attachmentPart(j.Attachment0)
            local b,bf=attachmentPart(j.Attachment1)
            if a~=j.A or b~=j.B then return nil end
            local transform=j.Kind=="AnimationAttachment"and node.Transform or CFrame.identity
            return af*transform*bf:Inverse()
        end
        return node.C0*(j.Kind=="Motor"and node.Transform or CFrame.identity)*node.C1:Inverse()
    end
    local function makeJoint(node,map)
        if node:IsA("RigidConstraint")or node:IsA("AnimationConstraint")then
            if not node.Enabled then return end
            local a=attachmentPart(node.Attachment0)
            local b=attachmentPart(node.Attachment1)
            if a and b and a~=b and map[a]and map[b]then
                local animated=node:IsA("AnimationConstraint")
                return {Source=node,A=a,B=b,Attachment0=node.Attachment0,Attachment1=node.Attachment1,
                    Kind=animated and "AnimationAttachment"or "Attachment",Priority=animated and 1 or 2}
            end
        elseif node:IsA("JointInstance")then
            local a,b=node.Part0,node.Part1
            if a and b and a~=b and map[a]and map[b]then
                local motor=node:IsA("Motor6D")
                return {Source=node,A=a,B=b,Kind=motor and "Motor"or "Joint",Priority=motor and 1 or 2}
            end
        elseif node:IsA("WeldConstraint")and node.Enabled then
            local a,b=node.Part0,node.Part1
            if a and b and a~=b and map[a]and map[b]then
                return {Source=node,A=a,B=b,Kind="Offset",Offset=a.CFrame:ToObjectSpace(b.CFrame),Priority=3}
            end
        end
    end
    local function orderJoints(joints,known,ordered)
        table.sort(joints,function(a,b)return a.Priority<b.Priority end)
        for _=1,#joints do
            local progressed=false
            for _,j in ipairs(joints)do
                if not j.Used and (known[j.A]==true)~=(known[j.B]==true)then
                    j.Used=true;j.Forward=known[j.A]==true;known[j.A],known[j.B]=true,true
                    ordered[#ordered+1]=j;progressed=true;break
                end
            end
            if not progressed then break end
        end
    end
    local function accessoryLinks(source,map,known,joints)
        local attachments={}
        local duplicates={}
        for _,node in ipairs(source:GetDescendants())do
            if node:IsA("Attachment")then
                local part=attachmentPart(node)
                if part and known[part]and not part:FindFirstAncestorWhichIsA("Accessory")then
                    if attachments[node.Name]then duplicates[node.Name]=true else attachments[node.Name]=node end
                end
            end
        end
        for part in pairs(map)do
            if known[part]then continue end
            local accessory=part:FindFirstAncestorWhichIsA("Accessory")
            if not accessory then continue end
            local preferred=accessory:GetAttribute("Part")
            for _,node in ipairs(part:GetDescendants())do
                if not node:IsA("Attachment")then continue end
                local a,af=attachmentPart(node)
                if a~=part then continue end
                local match=attachments[node.Name]
                if type(preferred)=="string"then
                    local body=source:FindFirstChild(preferred,true)
                    if body and map[body]and known[body]then
                        local named=body:FindFirstChild(node.Name,true)
                        if named and named:IsA("Attachment")then match=named end
                    end
                elseif duplicates[node.Name]then match=nil end
                if match then
                    local body,bf=attachmentPart(match)
                    if body and known[body]and body~=part then
                        joints[#joints+1]={A=body,B=part,Kind="Offset",Offset=bf*af:Inverse(),Priority=4}
                        break
                    end
                end
            end
        end
    end
    local function jointFrames(joint)
        if joint.Kind=="Offset"then return joint.Offset,CFrame.identity end
        if joint.Kind=="Attachment"or joint.Kind=="AnimationAttachment"then
            local _,a=attachmentPart(joint.Attachment0)
            local _,b=attachmentPart(joint.Attachment1)
            return a,b
        end
        return joint.Source.C0,joint.Source.C1
    end
    local function floorHeight(parts,pose)
        local lowest
        for _,name in ipairs({"LeftFoot","RightFoot","Left Leg","Right Leg"})do
            local part=parts[name]
            local cf=part and pose[part]
            if cf then
                local halfHeight=(math.abs(cf.RightVector.Y)*part.Size.X
                    +math.abs(cf.UpVector.Y)*part.Size.Y
                    +math.abs(cf.LookVector.Y)*part.Size.Z)*.5
                local bottom=cf.Position.Y-halfHeight
                lowest=lowest and math.min(lowest,bottom)or bottom
            end
        end
        return lowest
    end
    local function prepareCustomRig(customBody,map,root,copy)
        local customRoot=map[root]
        local rig={Root=customRoot,Body=customBody,Joints={},Pose={},Offsets={},GroundOffset=0}
        local originals,sourceNames,targetNames={}, {}, {}
        for original,target in pairs(map)do
            if customBody[target]then
                originals[target]=original
                sourceNames[original.Name]=original
                targetNames[target.Name]=target
            end
        end
        for target in pairs(customBody)do
            rig.Offsets[target]=customRoot.CFrame:ToObjectSpace(target.CFrame)
        end
        local sourceJoints,sourceRest={}, {[root]=CFrame.identity}
        for _,joint in ipairs(S.Ordered)do
            local a,b=jointFrames(joint)
            if a and b then
                sourceJoints[joint.A]=sourceJoints[joint.A]or {}
                sourceJoints[joint.B]=sourceJoints[joint.B]or {}
                sourceJoints[joint.A][joint.B]={A=a,B=b}
                sourceJoints[joint.B][joint.A]={A=b,B=a}
                local relative=a*b:Inverse()
                if joint.Forward and sourceRest[joint.A]then sourceRest[joint.B]=sourceRest[joint.A]*relative
                elseif not joint.Forward and sourceRest[joint.B]then sourceRest[joint.A]=sourceRest[joint.B]*relative:Inverse()end
            end
        end
        local joints={}
        for _,node in ipairs(copy:GetDescendants())do
            local joint=makeJoint(node,customBody)
            if joint then joints[#joints+1]=joint end
        end
        local known={[customRoot]=true}
        orderJoints(joints,known,rig.Joints)
        local targetRest={[customRoot]=CFrame.identity}
        for _,joint in ipairs(rig.Joints)do
            joint.RestA,joint.RestB=jointFrames(joint)
            joint.OriginalA,joint.OriginalB=originals[joint.A],originals[joint.B]
            local edges=joint.OriginalA and sourceJoints[joint.OriginalA]
            local edge=edges and edges[joint.OriginalB]
            if edge then joint.SourceA,joint.SourceB=edge.A,edge.B end
            local relative=joint.RestA*joint.RestB:Inverse()
            if joint.Forward and targetRest[joint.A]then targetRest[joint.B]=targetRest[joint.A]*relative
            elseif not joint.Forward and targetRest[joint.B]then targetRest[joint.A]=targetRest[joint.B]*relative:Inverse()end
        end
        local sourceFloor=floorHeight(sourceNames,sourceRest)
        local targetFloor=floorHeight(targetNames,targetRest)
        if sourceFloor and targetFloor then rig.GroundOffset=sourceFloor-targetFloor end
        rig.WeaponSource=sourceNames.RightHand or sourceNames["Right Arm"]
        rig.WeaponTarget=rig.WeaponSource and map[rig.WeaponSource]
        return rig
    end
    local function customPose(rig,sourcePose,root)
        local pose=rig.Pose;table.clear(pose)
        local visualRoot=root+Vector3.new(0,rig.GroundOffset,0)
        pose[rig.Root]=visualRoot
        for _,joint in ipairs(rig.Joints)do
            local motion=CFrame.identity
            if joint.SourceA and joint.OriginalA and joint.OriginalB then
                local a,b=sourcePose[joint.OriginalA],sourcePose[joint.OriginalB]
                if a and b then motion=(joint.SourceA:Inverse()*a:ToObjectSpace(b)*joint.SourceB).Rotation end
            end
            -- Transfer only joint rotation. The bundle's own joint offsets
            -- determine limb placement and preserve its original proportions.
            local relative=joint.RestA*motion*joint.RestB:Inverse()
            if joint.Forward and pose[joint.A]then pose[joint.B]=pose[joint.A]*relative
            elseif not joint.Forward and pose[joint.B]then pose[joint.A]=pose[joint.B]*relative:Inverse()end
        end
        for part,offset in pairs(rig.Offsets)do
            if not pose[part]then pose[part]=visualRoot*offset end
        end
        return pose
    end
    local function build()
        elevate();clearModel()
        local source=S.Source
        if not source or not source.Parent then return end
        ensureGUI()
        local root=source.PrimaryPart or source:FindFirstChild("HumanoidRootPart")
        assert(root,"Cosmetic rig has no root")
        local copy,map,customBody
        map={}
        if S.CustomTemplate then
            copy=S.CustomTemplate:Clone()
            local customRoot=copy:FindFirstChild("HumanoidRootPart")
            assert(customRoot,"Custom character has no root")
            customBody={}
            for _,part in ipairs(copy:GetDescendants())do
                if part:IsA("BasePart")then customBody[part]=part end
            end
            map[root]=customRoot
            for _,part in ipairs(copy:GetChildren())do
                if part:IsA("BasePart")and part~=customRoot then
                    local original=source:FindFirstChild(part.Name,true)
                    if original and original:IsA("BasePart")then map[original]=part end
                end
            end
            -- Preserve equipped weapon rendering in the isolated visual copy.
            local weapon=source:FindFirstChild("CurrentWeapon")
            if weapon then
                local weaponCopy=weapon:Clone()
                if weaponCopy then weaponCopy.Parent=copy;mapTree(weapon,weaponCopy,map)end
            end
        else
            local archivable=source.Archivable;source.Archivable=true
            copy=source:Clone();source.Archivable=archivable
            assert(copy,"Could not copy the cosmetic rig")
            mapTree(source,copy,map)
        end
        assert(map[root],"Cosmetic rig has no root mapping")
        S.Model,S.Root,S.RootFrame=copy,root,root.CFrame
        S.Pose={}
        local mapped={}
        for part,target in pairs(map)do
            mapped[target]=true
            target.Anchored=true;target.CanCollide=false;target.CanTouch=false;target.CanQuery=false;target.CastShadow=false
            S.Pairs[#S.Pairs+1]={Source=part,Target=target,Offset=root.CFrame:ToObjectSpace(part.CFrame)}
        end
        if S.CustomTemplate then
            local customRoot=map[root]
            for _,part in ipairs(copy:GetDescendants())do
                if part:IsA("BasePart")and not mapped[part]then
                    part.Anchored=true;part.CanCollide=false;part.CanTouch=false;part.CanQuery=false;part.CastShadow=false
                    S.Pairs[#S.Pairs+1]={Target=part,Offset=customRoot.CFrame:ToObjectSpace(part.CFrame)}
                end
            end
        end
        local joints={}
        for _,node in ipairs(source:GetDescendants())do
            local joint=makeJoint(node,map)
            if joint then joints[#joints+1]=joint end
        end
        local known={[root]=true}
        orderJoints(joints,known,S.Ordered)
        accessoryLinks(source,map,known,joints)
        orderJoints(joints,known,S.Ordered)
        if customBody then S.CustomRig=prepareCustomRig(customBody,map,root,copy)end
        -- The display copy is positioned exclusively by this solver, without joint physics.
        for _,node in ipairs(copy:GetDescendants())do
            if node:IsA("JointInstance")or node:IsA("WeldConstraint")or node:IsA("RigidConstraint")or node:IsA("AnimationConstraint")then node:Destroy()end
        end
        copy:SetAttribute("SharkHookLocalVisual",true)
        copy:SetAttribute("SharkHookBodyVisible",source:GetAttribute("SharkHookBodyVisible")==true)
        copy.Parent=S.World
        S:Step()
        if D.OnVisual then D.OnVisual(copy,S.World)end
    end
    function S:Step()
        elevate()
        if not self.Source or not self.Root or not self.Root.Parent or not self.Model then return end
        local pose=self.Pose;table.clear(pose)
        local root=self.Root.CFrame;pose[self.Root]=root
        for _,j in ipairs(self.Ordered)do
            local relative=jointRelative(j)
            if relative then
                if j.Forward and pose[j.A]then pose[j.B]=pose[j.A]*relative
                elseif not j.Forward and pose[j.B]then pose[j.A]=pose[j.B]*relative:Inverse()end
            end
        end
        for _,pair in ipairs(self.Bones)do
            if pair.Source.Parent and pair.Target.Parent then pair.Target.Transform=pair.Source.Transform end
        end
        local rig=self.CustomRig
        local replacementPose=rig and customPose(rig,pose,root)
        local sourceHand=rig and rig.WeaponSource and (pose[rig.WeaponSource]or rig.WeaponSource.CFrame)
        local targetHand=rig and rig.WeaponTarget and replacementPose[rig.WeaponTarget]
        for _,pair in ipairs(self.Pairs)do
            if pair.Target.Parent then
                local cf=(pair.Source and pose[pair.Source])or root*pair.Offset
                if replacementPose then
                    if rig.Body[pair.Target]then
                        cf=replacementPose[pair.Target]
                    elseif sourceHand and targetHand then
                        cf=targetHand*sourceHand:ToObjectSpace(cf)
                    end
                end
                if pair.Target.CFrame~=cf then pair.Target.CFrame=cf end
            end
        end
        local camera=workspace.CurrentCamera
        if camera then
            if self.Camera.CFrame~=camera.CFrame then self.Camera.CFrame=camera.CFrame end
            if self.Camera.FieldOfView~=camera.FieldOfView then self.Camera.FieldOfView=camera.FieldOfView end
        end
        self.Frames+=1
    end
    function S:Schedule()
        elevate()
        local visible=self.Alive and self.Source and self.Model and self.Source:GetAttribute("SharkHookBodyVisible")==true
        if self.Frame then self.Frame.Visible=visible==true end
        if self.Model then self.Model:SetAttribute("SharkHookBodyVisible",visible==true)end
        if visible and not self.Bound then
            run:BindToRenderStep(binding,D.RenderPriority or Enum.RenderPriority.Camera.Value+3,function()
                local ok,err=pcall(self.Step,self)
                if not ok then self.Errors+=1;self.LastError=tostring(err);self:Clear()end
            end);self.Bound=true
        elseif not visible and self.Bound then run:UnbindFromRenderStep(binding);self.Bound=false end
    end
    local function rebuild()
        if not S.Source then return end
        local ok,err=pcall(build)
        if not ok then
            S.Errors+=1;S.LastError=tostring(err)
            Log("Character visual build failed: "..S.LastError)
            if S.CustomTemplate then
                S.CustomTemplate:Destroy();S.CustomTemplate=nil
                local fallbackOK,fallbackError=pcall(build)
                if not fallbackOK then
                    S.LastError=tostring(fallbackError)
                    Log("Default character visual build failed: "..S.LastError)
                end
            end
        end
        S:Schedule()
    end
    local queued=false
    function S:SetSource(source)
        if self.Source==source then return end
        disconnect();clearModel();self.Source=source
        if source then
            local function refresh(node)
                if node:GetAttribute("SharkHookCosmetic")==true or queued then return end
                queued=true;task.defer(function()
                    queued=false;if not self.Alive or self.Source~=source then return end
                    rebuild()
                end)
            end
            self.Connections={source.DescendantAdded:Connect(refresh),source.DescendantRemoving:Connect(refresh),
                source:GetAttributeChangedSignal("SharkHookBodyVisible"):Connect(function()self:Schedule()end)}
            rebuild()
        end
        self:Schedule()
    end
    local function loadCustomTemplate(preset)
        local players=game:GetService("Players")
        local outfit=preset.Outfit
        if not outfit then
            local bundle=game:GetService("AssetService"):GetBundleDetailsAsync(preset.Bundle)
            for _,item in ipairs(bundle.Items)do
                if item.Type=="UserOutfit"then outfit=item.Id;break end
            end
        end
        assert(outfit,"Bundle has no avatar outfit")
        local description=players:GetHumanoidDescriptionFromOutfitIdAsync(outfit)
        local ok,model=pcall(function()
            description:SetAccessories({},true)
            description.Shirt=preset.Shirt or 0
            description.Pants=preset.Pants or 0
            description.GraphicTShirt=preset.GraphicTShirt or 0
            return players:CreateHumanoidModelFromDescriptionAsync(description,Enum.HumanoidRigType.R15)
        end)
        description:Destroy()
        if not ok then error(model,0)end
        assert(model and model:FindFirstChild("HumanoidRootPart"),"Avatar model generation failed")
        for _,node in ipairs(model:GetDescendants())do
            if node:IsA("LuaSourceContainer")or node:IsA("Animator")then node:Destroy()
            elseif node:IsA("BasePart")then
                node.Anchored=true;node.CanCollide=false;node.CanTouch=false;node.CanQuery=false
            elseif node:IsA("Humanoid")then node.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None end
        end
        return model
    end
    function S:SetCustomCharacter(preset)
        if not self.Alive then return end
        self.CustomRequest+=1
        local request=self.CustomRequest
        if not preset then
            if self.CustomTemplate then
                self.CustomTemplate:Destroy();self.CustomTemplate=nil
                rebuild()
            end
            return
        end
        Log("Custom character loading: "..preset.Name)
        task.spawn(function()
            local ok,model=pcall(loadCustomTemplate,preset)
            if not self.Alive or self.CustomRequest~=request then
                if ok then model:Destroy()end
                return
            end
            if not ok then
                Log("Custom character load failed: "..tostring(model))
                return
            end
            if self.CustomTemplate then self.CustomTemplate:Destroy()end
            self.CustomTemplate=model
            rebuild()
            if self.CustomTemplate then Log("Custom character ready: "..preset.Name)end
        end)
    end
    function S:Clear()self:SetSource(nil)end
    function S:Destroy()
        if not self.Alive then return end
        self.Alive=false;self.CustomRequest+=1;self:Clear();self:Schedule();disconnect()
        if self.CustomTemplate then self.CustomTemplate:Destroy();self.CustomTemplate=nil end
        if self.Gui then self.Gui:Destroy();self.Gui=nil end
    end
    return S
end
end)()
local function AttachCamera(Context)
    Context.ResolveViewmodelTexture=ResolveViewmodelTexture
    Context.ViewmodelTextureFiles=ViewmodelTextureFiles
    return CreateCameraMenu(Context, function(options)
        options.ScopeOverlay = CreateScopeOverlay({Parent=Context.Library.Holder.Instance},ScopeStyles)
        options.Adapter = Scene and CreateKontraCamera([==[
-- Delegates only to the game's existing Field Of View slider.
-- No Camera property writes, game hooks, cache edits or gameplay remotes.
return function(slider,read)
    assert(type(slider)=="table" and slider.Name=="Field Of View" and type(slider.Set)=="function","Native FOV slider unavailable")
    assert(type(slider.Min)=="number" and type(slider.Max)=="number" and slider.Min<slider.Max,"Native FOV range unavailable")
    local F={Min=slider.Min,Max=slider.Max,Owned=false,Alive=true}
    local function finite(n)return type(n)=="number" and n==n and math.abs(n)<math.huge end
    function F:Apply(value)
        assert(self.Alive,"Native FOV controller unloaded")
        assert(finite(value),"Invalid FOV value")
        local current=read()
        assert(finite(current),"Native FOV preference unavailable")
        value=math.clamp(math.round(value),self.Min,self.Max)
        if self.Owned and current~=self.LastApplied then
            -- A normal in-game settings change becomes the new restore value.
            self.Original=current
        end
        if not self.Owned then self.Original=current end
        if current~=value then slider.Set(value) end
        local applied=read()
        assert(applied==value,"Native FOV slider did not accept the value")
        self.Owned,self.LastApplied=true,applied
        return applied
    end
    function F:Release()
        if not self.Owned then return false end
        local current,original,last=read(),self.Original,self.LastApplied
        self.Owned,self.Original,self.LastApplied=false,nil,nil
        if current==last and current~=original then slider.Set(original);return true end
        return false
    end
    function F:Destroy()
        if not self.Alive then return end
        self:Release()
        self.Alive=false
    end
    return F
end

]==], [==[
-- A short native-camera transition; normal scope/camera changes cancel it.
return function(from,to,duration)
    local T={From=from,To=to,Duration=math.max(duration or 0.25,0.01),Elapsed=0,Last=from}
    function T:Step(dt,current)
        if math.abs(current-self.Last)>0.001 then return nil,true end
        self.Elapsed+=math.clamp(dt,0,0.1)
        local t=math.clamp(self.Elapsed/self.Duration,0,1)
        local eased=t*t*(3-2*t)
        self.Last=self.From+(self.To-self.From)*eased
        return self.Last,t>=1
    end
    return T
end

]==], [==[
-- A local visual of the actual player's equipped agent. It is never registered
-- as an entity, collidable, queryable or sent to the server.
return function(D)
    local closeCamera,smoothDistance=D.Policy.CloseCamera,D.Policy.SmoothDistance
    local P={Enabled=false,NoZoom=false,Alive=true,Frames=0,Builds=0,Errors=0,Settings={
        Distance=8,Height=0.5,Shoulder=0,Smoothness=0.08,Collision=true,ShowViewmodel=false,HideCrosshair=false,ThirdPersonOrbit=false}}
    local player=game:GetService("Players").LocalPlayer
    local http=game:GetService("HttpService")
    local params=RaycastParams.new()
    params.IgnoreWater,params.RespectCanCollide=true,false
    local avatar,legs,animationTime,bodyYaw
    local orbitBodyYaw,orbitYaw,orbitPitch
    local function clearOrbit()
        orbitBodyYaw,orbitYaw,orbitPitch=nil,nil,nil
    end
    local lastId,lastTeam,lastWeapon,lastSkin,lastAgent,lastGloves
    local equipmentTeam,cachedAgent,cachedGloves
    local geometry,filterReady,lastLength,offset
    local lastOutput,lastNative
    local animationState,bodyShown,near=false,nil,false
    local loadoutText,loadout
    local attributeText=player:GetAttribute("WeaponLoadout")
    local attributeTeam=player:GetAttribute("Team")
    local attributeConnections={
        player:GetAttributeChangedSignal("WeaponLoadout"):Connect(function()attributeText=player:GetAttribute("WeaponLoadout")end),
        player:GetAttributeChangedSignal("Team"):Connect(function()attributeTeam=player:GetAttribute("Team")end),
    }
    local wasPaused
    -- The actor owns an unparented posing rig. The main UI state renders its cosmetic copy.
    -- No protected GUI is created, read or parented from this actor.
    local stage,destroyAvatar
    local function dropStage(err)
        P.StageError=tostring(err)
        if avatar then pcall(destroyAvatar)end
        avatar=nil
        if stage then stage.World:Destroy();stage=nil end
    end
    local function ensureStage()
        if not stage then stage={World=Instance.new("WorldModel")}end
        return stage
    end
    local function restoreCamera()
        local current=workspace.CurrentCamera
        if current and lastOutput and current.CFrame==lastOutput and lastNative then current.CFrame=lastNative end
        lastOutput,lastNative=nil,nil
    end
    local function restoreViewmodel()
        if D.Viewmodel then D.Viewmodel:SetThirdHidden(false);D.Viewmodel:SetThirdOffset(nil)end
        if D.Crosshair then D.Crosshair:SetThirdPerson(false)end
    end
    destroyAvatar=function()
        if avatar and D.OnVisual then D.OnVisual(nil,nil)end
        if animationState then D.Model.DestroyAnimations(animationState);animationState=nil end
        if legs then legs:Destroy();legs=nil end
        if avatar then avatar:Destroy();avatar=nil end
        bodyShown=nil
        bodyYaw=nil;animationTime=0;clearOrbit()
    end
    local function equipment()
        local text=attributeText
        local changed=text~=loadoutText
        if text~=loadoutText then
            loadoutText=text;loadout=nil
            if type(text)=="string"then local ok,value=pcall(http.JSONDecode,http,text);if ok then loadout=value end end
        end
        local team=attributeTeam
        if changed or team~=equipmentTeam then
            equipmentTeam=team
            local items=loadout and loadout[team]
            local agent=items and items["15"]
            local glove=items and items["16"]
            cachedAgent=agent and agent.SkinName or (team=="CT"and"CT Agent"or"T Agent")
            cachedGloves=glove and {WeaponName=glove.WeaponName,SkinName=glove.SkinName}or nil
        end
        return team,cachedAgent,cachedGloves,text
    end
    local function animateWeapon(model,weapon)
        animationState=animationState or {Model=model}
        D.Model.InitAnimations(animationState,model,weapon and weapon.Name or nil)
        -- Native weapon clips also contain root/leg tracks. The leg solver
        -- exclusively owns those joints on this private visual rig.
        if legs and animationState.LimbMotors then
            local blocked={[legs.RootMotor]=true}
            for _,leg in ipairs(legs.Legs)do
                blocked[leg.HipMotor],blocked[leg.KneeMotor],blocked[leg.AnkleMotor]=true,true,true
            end
            local motors=table.clone(animationState.LimbMotors)
            for motor in pairs(blocked)do motors[motor]=nil;motor.Transform=CFrame.identity end
            animationState.LimbMotors=motors
        end
        animationState.CurrentWeaponModel=model:FindFirstChild("CurrentWeapon")
        animationState.CurrentAnimationName=nil
        D.Model.AdoptWeaponState(animationState,weapon)
        D.Model.PlayAnimation(animationState,"Idle")
    end
    local function bodyVisible(value)
        if not avatar or bodyShown==value then return end
        bodyShown=value
        avatar:SetAttribute("SharkHookBodyVisible",value)
    end
    local function pause(pose)
        clearOrbit()
        wasPaused=true
        bodyVisible(false);restoreViewmodel()
        lastOutput,lastNative=nil,nil
        offset,lastLength=nil,nil
        return pose
    end
    local function ensure(character,currentWeapon,currentCamera)
        local team,agent,gloves=equipment()
        local id=character.Simulation.Identifier
        local weapon=currentWeapon and currentWeapon.Name or ""
        local skin=currentWeapon and (currentWeapon.SkinName or currentWeapon.Skin)or nil
        local current=ensureStage()
        if not current then if avatar then destroyAvatar()end;return nil end
        local world=current.World
        if avatar and avatar.Parent~=world then destroyAvatar()end
        local gloveKey=gloves and (gloves.WeaponName.."/"..gloves.SkinName)or ""
        if avatar and lastId==id and lastTeam==team and lastAgent==agent and lastGloves==gloveKey then
            if lastWeapon~=weapon or lastSkin~=skin then
                local item=avatar:FindFirstChild("CurrentWeapon")
                if weapon~=""then item=D.Model.AddWeapon(avatar,weapon,skin)
                elseif item then item:Destroy();item=nil end
                if item then for _,part in ipairs(item:GetDescendants())do
                    if part:IsA("BasePart")then
                        part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
                        part.Anchored,part.Massless=false,true
                    end
                end end
                animateWeapon(avatar,currentWeapon)
                bodyShown=nil
                lastWeapon,lastSkin=weapon,skin
            end
            return avatar
        end
        destroyAvatar()
        local holder=Instance.new("Folder")
        local model
        local ok,err=pcall(function()
            model=D.Model.new({Name="SharkHookLocalAvatar",Parent=holder,Agent=agent,Gloves=gloves})
            local root=model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
            assert(root,"Local agent root unavailable")
            model.PrimaryPart=root
            local controller=model:FindFirstChildOfClass("AnimationController")
            if controller then controller:Destroy()end
            if weapon~=""then D.Model.AddWeapon(model,weapon,skin)end
            for _,object in ipairs(model:GetDescendants())do
                if object:IsA("BasePart")then
                    object.CanCollide,object.CanTouch,object.CanQuery=false,false,false
                    object.Massless=true
                    object.Anchored=object==root
                elseif object:IsA("LuaSourceContainer")then object:Destroy()end
            end
            avatar=model
            model:SetAttribute("SharkHookLocalVisual",true)
            model:SetAttribute("SharkHookBodyVisible",false)
            model.Parent=world
            legs=D.LegSystem.new(model,D.LegConfig)
            if legs then legs:Snap()end
        end)
        holder:Destroy()
        if not ok then if model then model:Destroy()end;avatar=nil;error(err)end
        lastId,lastTeam,lastWeapon,lastSkin,lastAgent,lastGloves=id,team,weapon,skin,agent,gloveKey
        animationTime=0
        animateWeapon(model,currentWeapon)
        if D.OnVisual then D.OnVisual(avatar,world)end
        P.Builds+=1
        return avatar
    end
    function P:Configure(settings)
        local enabled=settings.ThirdPerson==true
        self.NeedsFrame=not enabled and self.Enabled and lastOutput~=nil
        self.Enabled=enabled
        for key in pairs(self.Settings)do if settings[key]~=nil then self.Settings[key]=settings[key]end end
        if not self.Enabled or not self.Settings.ThirdPersonOrbit then clearOrbit()end
        if not self.Enabled and D.Crosshair then D.Crosshair:SetThirdPerson(false,false)end
        if not self.Enabled and not self.NeedsFrame then self:Suspend()end
    end
    function P:Suspend(destroy)
        clearOrbit()
        self.Mode=destroy and "dead"or"first"
        restoreCamera();restoreViewmodel();bodyVisible(false)
        if destroy then destroyAvatar()end
        wasPaused=true
        offset,lastLength=nil,nil
        near=false
        self.NeedsFrame=false
    end
    function P:Step(dt,pose,rigid,playing,allowed)
        if not playing or not self.Enabled and not self.NeedsFrame then
            if avatar or lastOutput then self:Suspend(not playing)end
            return pose
        end
        if not allowed then
            self.Mode="paused"
            if not self.Enabled then self:Suspend();return pose end
            return pause(pose)
        end
        local character=D.Characters.GetCharacter()
        local currentCamera=workspace.CurrentCamera
        if not character or not currentCamera then self:Suspend(true);return pose end
        local weapon=D.Weapons and D.Weapons.GetCurrentWeapon()
        if not D.Policy.UseThirdPerson(weapon,self.NoZoom)then
            self.Mode="scoped"
            self.NeedsFrame=false
            if not self.Enabled then self:Suspend()end
            return pause(pose)
        end
        local built,model=pcall(ensure,character,weapon,currentCamera)
        if not built then dropStage(model);model=nil end
        if not model then self.Enabled=false;self.NeedsFrame=false;self:Suspend();self.Mode="unavailable";return pose end
        self.Mode=self.NeedsFrame and "leaving"or"third"
        if wasPaused and model then
            local resumed,resumeError=pcall(function()
                if animationState then D.Model.AdoptWeaponState(animationState,weapon)end
                if legs then legs:Snap()end
            end)
            if not resumed then dropStage(resumeError);model=nil end
        end
        wasPaused=false
        local sim=character.Simulation
        local yaw,pitch=D.Camera.GetAngles()
        if model then local posed,poseError=pcall(function()
            -- Only our cosmetic rig is rendered. The simulation is read-only.
            local pos=sim.Position
            local visualYaw,visualPitch=yaw,pitch
            if self.Enabled and self.Settings.ThirdPersonOrbit then
                if orbitBodyYaw==nil then
                    orbitBodyYaw=bodyYaw or sim.BodyYaw or yaw
                    orbitYaw,orbitPitch=yaw,pitch
                end
                -- Keep the cosmetic body facing the starting direction while the
                -- third-person camera continues orbiting with mouse movement.
                bodyYaw,visualYaw,visualPitch=orbitBodyYaw,orbitYaw,orbitPitch
            else
                clearOrbit()
                bodyYaw=sim.BodyYaw or D.Model.StepBodyYaw(bodyYaw or yaw,yaw,sim.Velocity or Vector3.zero,dt)
            end
            local punch=sim._AimPunchAngle or sim.RenderAimPunchAngle or sim.AimPunchAngle or Vector3.zero
            local rootFrame=D.Model.Pose(model,bodyYaw,pos,visualYaw+math.rad(punch.Y),visualPitch-math.rad(punch.X))
            if model.PrimaryPart.CFrame~=rootFrame then model:PivotTo(rootFrame)end
            animationTime+=dt
            if animationTime>=1/60 then
                if animationState then
                    D.Model.SyncWeaponAnimation(animationState,weapon)
                    D.Model.UpdateAnimation(animationState)
                end
                if legs then
                    local duck=sim.LegDuck or ((sim.Ducking or sim.Ducked)and 1 or 0)
                    if sim.LegPhase then legs.Phase=sim.LegPhase end
                    legs:Update(animationTime,rootFrame,sim.Velocity,sim.OnGround~=false,
                        sim.Climbing and sim.LadderNormal or nil,duck,.1)
                end
                animationTime%=1/60
            end
            if legs then legs:Apply(1)end
        end) if not posed then dropStage(poseError)end end
        local s=self.Settings
        local desired=Vector3.new(s.Shoulder,s.Height,s.Distance)
        local alpha=s.Smoothness<=0 and 1 or 1-math.exp(-math.clamp(dt,0,.1)/s.Smoothness)
        offset=offset and offset:Lerp(desired,alpha)or desired
        local delta=pose:VectorToWorldSpace(offset)
        local maximum=delta.Magnitude
        local limit=maximum
        local map=workspace:FindFirstChild("Map")
        local currentGeometry=map and map:FindFirstChild("Geometry")
        if not filterReady or geometry~=currentGeometry then
            filterReady,geometry=true,currentGeometry
            params.FilterType=geometry and Enum.RaycastFilterType.Include or Enum.RaycastFilterType.Exclude
            params.RespectCanCollide=geometry==nil
            params.FilterDescendantsInstances=geometry and {geometry}or {currentCamera}
        end
        if s.Collision and maximum>0.001 then
            local hit=workspace:Spherecast(pose.Position,.35,delta,params)
            if hit then limit=math.max(0,hit.Distance-.08)end
        end
        near=closeCamera(near,limit)
        local travelAlpha=1-math.exp(-math.clamp(dt,0,.1)/math.max(s.Smoothness,.045))
        lastLength=smoothDistance(lastLength,limit,travelAlpha,self.NeedsFrame)
        if self.NeedsFrame and lastLength<.04 then self:Suspend();return pose end
        if near then
            self.Mode="obstructed"
            if not self.Enabled then self:Suspend();return pose end
            return pause(pose)
        end
        bodyVisible(lastLength>=2)
        local output=pose+(maximum>.001 and delta*(lastLength/maximum)or Vector3.zero)
        if D.Viewmodel then
            D.Viewmodel:SetThirdHidden(not s.ShowViewmodel)
            D.Viewmodel:SetThirdOffset(s.ShowViewmodel and output.Position-pose.Position or nil)
        end
        if D.Crosshair then D.Crosshair:SetThirdPerson(self.Enabled,s.HideCrosshair and lastLength>=2)end
        lastOutput,lastNative=output,pose
        self.Frames+=1
        return output
    end
    function P:Stats()
        return {body=avatar~=nil,shown=bodyShown==true,mode=self.Mode,noZoom=self.NoZoom,builds=self.Builds,frames=self.Frames,
            stageError=self.StageError}
    end
    function P:Destroy()
        if not self.Alive then return end
        self.Alive=false;self.Enabled=false;self:Suspend(true)
        for _,connection in ipairs(attributeConnections)do connection:Disconnect()end
        if stage then stage.World:Destroy();stage=nil end
    end
    return P
end
]==], [==[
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
        return "Other"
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
            h=Instance.new("Highlight");h.Name="SharkHookViewmodelHighlight"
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
    function V:Refresh()
        if not self.Alive then return end
        local current=D.Weapons and D.Weapons.GetCurrentWeapon()
        local nextModel=current and current.Viewmodel
        if nextModel and not nextModel.Parent then nextModel=nil end
        local nextGroup=heldWeaponGroup(current)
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
    local changed=D.Weapons and D.Weapons.OnWeaponChanged:Connect(function()task.defer(function()V:Refresh()end)end)
    local cameraAdded
    local function watchCamera()
        if cameraAdded then cameraAdded:Disconnect();cameraAdded=nil end
        local current=workspace.CurrentCamera
        if current then cameraAdded=current.ChildAdded:Connect(function(node)
            if node:IsA("Model")and node.Name=="Viewmodel"then task.defer(function()V:Refresh()end)end
        end)end
        task.defer(function()V:Refresh()end)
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
]==], [==[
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

]==], [==[
local P={}
function P.OpticalScoped(weapon)
    if not weapon then return false end
    if type(weapon.ZoomLevel)=="number"and weapon.ZoomLevel>0 then return true end
    local alt=weapon.Data and weapon.Data.AltFunction
    return alt~=nil and(alt.Name=="Scope"or alt.Name=="ScopeRifle")and weapon.Mode==2
end
function P.Scoped(weapon)
    if not weapon then return false end
    return P.OpticalScoped(weapon)or(weapon.IronSightAmount or weapon.IronSightAlpha or 0)>.05
end
function P.CloseCamera(previous,distance)return distance<(previous and 2 or 1.35)end
function P.UseThirdPerson(weapon,noZoom)return noZoom==true or not P.Scoped(weapon)end
function P.SmoothDistance(previous,safe,alpha,leaving)
    local current=math.min(previous or 0,safe)
    return current+((leaving and 0 or safe)-current)*alpha
end
return P

]==], [==[
-- Own only the ordinary HUD reticle. The sibling Scope frame is never touched.
return function(NewOverrides)
    local X={Alive=true,ThirdPerson=false,Hidden=false}
    local player=game:GetService("Players").LocalPlayer
    local owned=NewOverrides()
    local reticle
    function X:Refresh()
        if not self.Alive then return end
        local gui=player:FindFirstChildOfClass("PlayerGui")
        local root=gui and gui:FindFirstChild("GUI")
        local hud=root and root:FindFirstChild("HUD")
        local nextReticle=hud and hud:FindFirstChild("Crosshair")
        if nextReticle and not nextReticle:IsA("GuiObject")then nextReticle=nil end
        if reticle~=nextReticle then
            if reticle then owned:Release(reticle,"Visible")end
            reticle=nextReticle
        end
        if reticle then
            -- Only take ownership while hiding is explicitly requested.
            -- Forcing Visible=true can capture a stale native hidden state and
            -- restore it when the player returns to first person.
            if self.ThirdPerson and self.Hidden then
                owned:Set(reticle,"Visible",false)
            else
                owned:ReleaseAll()
            end
        else
            owned:ReleaseAll()
        end
    end
    function X:SetThirdPerson(active,hidden)
        active=active==true
        hidden=active and hidden==true
        if self.ThirdPerson==active and self.Hidden==hidden then
            if not hidden then owned:ReleaseAll()end
            return
        end
        self.ThirdPerson,self.Hidden=active,hidden
        self:Refresh()
    end
    local added=player.DescendantAdded:Connect(function(node)
        if node.Name=="Crosshair"or node.Name=="HUD"or node.Name=="GUI"then
            task.defer(function()X:Refresh()end)
        end
    end)
    function X:Destroy()
        if not self.Alive then return end
        self.Alive=false;added:Disconnect();owned:Destroy();reticle=nil
    end
    return X
end

]==], [==[
-- Cosmetic scope settings. Weapon zoom/mode and gameplay state stay read-only.
return function(D,NewOverrides)
    local S={Alive=true,ThirdScope=false,Settings={NoZoom=false,NoBlack=false,Custom=false,CustomFOV=false,FOV=70},Writes=0}
    local owned=NewOverrides()
    local player=game:GetService("Players").LocalPlayer
    local root,visibleConnection,addedConnection,ancestryConnection
    local thirdOwned=NewOverrides()
    local lastApplied,lastNative
    local function refreshNativeLines()
        local native=D.NativeScope
        if not native then return end
        if type(native.LineCheck)=="function"then pcall(native.LineCheck)end
        if type(native.Update)=="function"then pcall(native.Update,0)end
    end
    local function applyThirdScope()
        if not root or not S.ThirdScope then thirdOwned:ReleaseAll();return end
        thirdOwned:Set(root,"Visible",true)
        local sharp=root:FindFirstChild("Line")
        local blur=root:FindFirstChild("BlurLine")
        if S.Settings.Custom then
            if sharp then thirdOwned:ReleaseObject(sharp)end
            return
        end
        local function drawn(node)
            return node and node:IsA("GuiObject")and node.Visible
                and(not node:IsA("CanvasGroup")or node.GroupTransparency<.999)
        end
        if not drawn(sharp)and not drawn(blur)and sharp and sharp:IsA("GuiObject")then
            thirdOwned:Set(sharp,"Visible",true)
            if sharp:IsA("CanvasGroup")then thirdOwned:Set(sharp,"GroupTransparency",0)end
        end
    end
    local function releaseLens(restore)
        if lastApplied and restore and D.Camera.GetFieldOfView()==lastApplied and lastNative then
            D.Camera.SetFOVAmount(lastNative)
            -- Re-evaluate the native scope's own zoom curve, including a base
            -- FOV change made while No zoom was active.
            if D.NativeScope then
                D.NativeScope.LineCheck();D.NativeScope.Update(0)
            end
        end
        lastApplied,lastNative=nil,nil
    end
    local function notify()
        if D.OnState then D.OnState({Active=root~=nil and root.Visible,Available=root~=nil})end
    end
    local function apply()
        if not root then return end
        local center=root:FindFirstChild("Center")
        if center and center:IsA("ImageLabel")then
            if S.Settings.NoBlack then owned:Set(center,"ImageTransparency",1)else owned:Release(center,"ImageTransparency")end
            for _,node in ipairs(center:GetChildren())do if node:IsA("Frame")then
                if S.Settings.NoBlack then owned:Set(node,"BackgroundTransparency",1)else owned:Release(node,"BackgroundTransparency")end
            end end
        end
        if S.Settings.Custom then
            local sharp=root:FindFirstChild("Line")
            if sharp then thirdOwned:ReleaseObject(sharp)end
        end
        for _,name in ipairs({"Line","BlurLine"})do
            local node=root:FindFirstChild(name)
            if node and node:IsA("GuiObject")then
                if S.Settings.Custom then owned:Set(node,"Visible",false)else owned:Release(node,"Visible")end
            end
        end
        applyThirdScope()
    end
    function S:Refresh()
        if not self.Alive then return end
        local gui=player:FindFirstChildOfClass("PlayerGui")
        local main=gui and gui:FindFirstChild("GUI")
        local hud=main and main:FindFirstChild("HUD")
        local nextRoot=hud and hud:FindFirstChild("Scope")
        if nextRoot and not nextRoot:IsA("GuiObject")then nextRoot=nil end
        if root~=nextRoot then
            if visibleConnection then visibleConnection:Disconnect()end
            if addedConnection then addedConnection:Disconnect()end
            if ancestryConnection then ancestryConnection:Disconnect()end
            releaseLens(false);thirdOwned:ReleaseAll();owned:ReleaseAll();root=nextRoot
            if root then
                visibleConnection=root:GetPropertyChangedSignal("Visible"):Connect(function()
                    if not root.Visible then releaseLens(false)end
                    notify()
                end)
                addedConnection=root.DescendantAdded:Connect(function()task.defer(function()if S.Alive then apply()end end)end)
                ancestryConnection=root.AncestryChanged:Connect(function()
                    task.defer(function()if S.Alive then S:Refresh()end end)
                end)
            end
        end
        apply();notify()
    end
    function S:SetThirdPersonScope(value)
        value=value==true
        if self.ThirdScope==value then
            if value then applyThirdScope()end
            return
        end
        self.ThirdScope=value
        if value then
            self:Refresh()
            refreshNativeLines()
            applyThirdScope()
        else
            thirdOwned:ReleaseAll()
            refreshNativeLines()
        end
        notify()
    end
    function S:Configure(settings)
        for key in pairs(self.Settings)do if settings[key]~=nil then
            self.Settings[key]=key=="FOV"and math.clamp(tonumber(settings[key])or 70,10,100)or settings[key]==true
        end end
        if not self.Settings.NoZoom and not self.Settings.CustomFOV then releaseLens(root~=nil and root.Visible)end
        self:Refresh()
    end
    function S:NeedsFrame()return(self.Settings.NoZoom or self.Settings.CustomFOV)and root~=nil and root.Visible end
    function S:Step(allowed)
        if not allowed then releaseLens(false);return end
        if not self:NeedsFrame()then releaseLens(root~=nil and root.Visible);return end
        local current=D.Camera.GetFieldOfView()
        if current~=lastApplied then lastNative=current end
        local target=self.Settings.NoZoom and D.Camera.GetSettingsFieldOfView()or self.Settings.FOV
        if type(target)~="number"or target~=target then return end
        if current~=target then D.Camera.SetFOVAmount(target);self.Writes+=1 end
        lastApplied=D.Camera.GetFieldOfView()
    end
    local added=player.DescendantAdded:Connect(function(node)
        if node.Name=="Scope"and node:IsA("GuiObject")then task.defer(function()S:Refresh()end)end
    end)
    function S:Stats()return{active=root~=nil and root.Visible,owned=lastApplied~=nil,writes=self.Writes,properties=owned.Count}end
    function S:Destroy()
        if not self.Alive then return end
        self.Alive=false;added:Disconnect()
        if visibleConnection then visibleConnection:Disconnect()end
        if addedConnection then addedConnection:Disconnect()end
        if ancestryConnection then ancestryConnection:Disconnect()end
        releaseLens(root~=nil and root.Visible);thirdOwned:Destroy();owned:Destroy();root=nil
    end
    S:Refresh()
    return S
end

]==], [==[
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
            local box=Instance.new("SelectionBox");box.Name="SharkHookPartOutline"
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
]==], {Parent=Context.Library.Holder.Instance,CreateVisualStage=CreateVisualStage}) or nil
        return CreateCameraController(options, CameraRules)
    end,ViewmodelSettings)
end

local UniversalLighting = (function()
-- Universal Lighting / Shark.Hook 1.0.0
-- Night mode, time & sun, world colors, fog, atmosphere, color correction, bloom, sun rays, blur, depth of field
-- and presets. Every group restores the game's own values when turned off.
-- local Lighting = loadstring(readfile("Universal Lighting.luau"))()
-- local l = Lighting.new()                       -- or Lighting.AttachCloude({Library=Library, Page=WorldSubPage})
-- l:ApplyPreset("Night"); l:Set("NightStrength", .6); l:Destroy()

local CreateLighting = (function()
-- Universal world lighting: night mode, time & sun, colors, fog, atmosphere and post effects.
-- Every group is independent. A property we own keeps our value even if the game writes it again (one
-- change listener per owned property, no per-frame loop); turning a group off restores the game's value.
-- The game's own post effects of a type we replace are disabled while ours is on, then restored.
return function(Options)
    Options = Options or {}
    local Lighting = game:GetService("Lighting")
    local L = {Alive = true, Errors = 0, Settings = {
        -- Night mode
        Night = false, NightStrength = .75, NightTime = 0, NightTint = Color3.fromRGB(120, 140, 200),
        NightVisibility = .35, -- 0..1: ambient floor so players stay visible in the dark
        -- Time & sun
        Time = false, ClockTime = 14, Latitude = 41.7, Brightness = 2, Exposure = 0, Shadows = true, ShadowSoftness = .2,
        EnvDiffuse = 1, EnvSpecular = 1,
        -- Colors
        Ambient = false, AmbientColor = Color3.fromRGB(110, 120, 140),
        Outdoor = false, OutdoorColor = Color3.fromRGB(140, 150, 170),
        TopColor = false, TopColorValue = Color3.fromRGB(255, 240, 220),
        BottomColor = false, BottomColorValue = Color3.fromRGB(60, 70, 90),
        -- Fog
        Fog = false, FogColor = Color3.fromRGB(150, 160, 180), FogStart = 0, FogEnd = 400,
        -- Atmosphere
        Atmosphere = false, AtmoDensity = .3, AtmoOffset = .25, AtmoColor = Color3.fromRGB(199, 199, 199),
        AtmoDecay = Color3.fromRGB(106, 112, 125), AtmoGlare = 0, AtmoHaze = 1,
        -- Post effects
        Grade = false, GradeTint = Color3.new(1, 1, 1), GradeBrightness = 0, GradeContrast = .1, GradeSaturation = .1,
        Bloom = false, BloomIntensity = .5, BloomSize = 24, BloomThreshold = 1.5,
        Blur = false, BlurSize = 4,
        Rays = false, RaysIntensity = .1, RaysSpread = .6,
        DOF = false, DOFFar = .5, DOFFocus = 30, DOFRadius = 30, DOFNear = 0,
    }}
    L.Defaults = table.clone(L.Settings)
    for key, value in pairs(Options.Settings or {}) do if L.Settings[key] ~= nil then L.Settings[key] = value end end

    -- ==================== OWNED PROPERTIES ====================
    local owned = {} -- [object] = {[property] = {Original, Value, Connection, Fights, FightClock}}
    -- Properties the game keeps rewriting (e.g. Penablox resets Lighting.Brightness every frame) are
    -- re-applied at the end of each frame, right before rendering; everything else uses only the listener.
    local contested = {}
    local Run = game:GetService("RunService")
    local binding = "SharkHookLighting_" .. game:GetService("HttpService"):GenerateGUID(false)
    local bound = false
    local function enforce()
        for entry in pairs(contested) do
            local object, property = entry.Object, entry.Property
            if object[property] ~= entry.Value then object[property] = entry.Value end
        end
    end
    local function updateBinding()
        local needed = next(contested) ~= nil and L.Alive
        if needed and not bound then
            Run:BindToRenderStep(binding, Enum.RenderPriority.Last.Value + 20, function() pcall(enforce) end)
            bound = true
        elseif not needed and bound then
            Run:UnbindFromRenderStep(binding); bound = false
        end
    end
    local function own(object, property, value)
        local slot = owned[object]
        if not slot then slot = {}; owned[object] = slot end
        local entry = slot[property]
        if not entry then
            entry = {Original = object[property], Object = object, Property = property, Fights = 0, FightClock = os.clock()}
            slot[property] = entry
            -- Keep our value if the game writes the property again; a property rewritten more than 5 times a
            -- second becomes contested and is enforced every frame.
            entry.Connection = object:GetPropertyChangedSignal(property):Connect(function()
                if entry.Value == nil or object[property] == entry.Value then return end
                local now = os.clock()
                if now - entry.FightClock > 1 then entry.FightClock, entry.Fights = now, 0 end
                entry.Fights += 1
                if entry.Fights > 5 and not contested[entry] then contested[entry] = true; updateBinding() end
                object[property] = entry.Value
            end)
        end
        entry.Value = value
        if object[property] ~= value then object[property] = value end
    end
    local function release(object, property)
        local slot = owned[object]
        local entry = slot and slot[property]
        if not entry then return end
        entry.Connection:Disconnect()
        slot[property] = nil
        if contested[entry] then contested[entry] = nil; updateBinding() end
        if object.Parent ~= nil or object == Lighting then pcall(function() object[property] = entry.Original end) end
    end

    -- ==================== EFFECTS ====================
    local ours = {}       -- [class] = our effect instance
    local disabled = {}   -- game effects we switched off
    local function effect(class, enabled, values)
        local node = ours[class]
        if not enabled then
            if node then node:Destroy(); ours[class] = nil end
            for native in pairs(disabled) do
                if native.ClassName == class then release(native, "Enabled"); disabled[native] = nil end
            end
            return
        end
        -- Switch off the game's own effect of this type (Lighting and camera) so ours is the only one.
        for _, root in ipairs({Lighting, workspace.CurrentCamera}) do
            if root then
                for _, native in ipairs(root:GetChildren()) do
                    if native.ClassName == class and native ~= node and not native:GetAttribute("SharkHookLighting") then
                        disabled[native] = true; own(native, "Enabled", false)
                    end
                end
            end
        end
        if not node then
            node = Instance.new(class)
            node.Name = "SharkHook" .. class
            node:SetAttribute("SharkHookLighting", true)
            ours[class] = node
            node.Parent = Lighting
        end
        for property, value in pairs(values) do if node[property] ~= value then node[property] = value end end
    end
    local function atmosphere(enabled, values)
        local native = Lighting:FindFirstChildOfClass("Atmosphere")
        if native and native:GetAttribute("SharkHookLighting") then native = nil end
        if native then
            -- Reuse the game's Atmosphere (only one may exist).
            for property, value in pairs(values) do
                if enabled then own(native, property, value) else release(native, property) end
            end
            if ours.Atmosphere then ours.Atmosphere:Destroy(); ours.Atmosphere = nil end
        else
            effect("Atmosphere", enabled, values)
        end
    end

    -- ==================== APPLY ====================
    local function lerp(a, b, t) return a + (b - a) * t end
    function L:Apply()
        if not self.Alive then return end
        local s = self.Settings
        -- Lighting properties: night mode wins over the plain time/colors when both are on.
        local night = s.Night
        local k = s.NightStrength
        local floor = s.NightTint:Lerp(Color3.new(1, 1, 1), .15)
        local visible = Color3.new(0, 0, 0):Lerp(floor, s.NightVisibility)
        local props = {}
        if s.Time then
            props.ClockTime, props.GeographicLatitude = s.ClockTime, s.Latitude
            props.Brightness, props.ExposureCompensation = s.Brightness, s.Exposure
            props.GlobalShadows, props.ShadowSoftness = s.Shadows, s.ShadowSoftness
            props.EnvironmentDiffuseScale, props.EnvironmentSpecularScale = s.EnvDiffuse, s.EnvSpecular
        end
        if s.Ambient then props.Ambient = s.AmbientColor end
        if s.Outdoor then props.OutdoorAmbient = s.OutdoorColor end
        if s.TopColor then props.ColorShift_Top = s.TopColorValue end
        if s.BottomColor then props.ColorShift_Bottom = s.BottomColorValue end
        if s.Fog then props.FogColor, props.FogStart, props.FogEnd = s.FogColor, s.FogStart, math.max(s.FogStart + 1, s.FogEnd) end
        if night then
            props.ClockTime = s.NightTime
            props.Brightness = lerp(s.Time and s.Brightness or 2, .15, k)
            props.ExposureCompensation = lerp(s.Time and s.Exposure or 0, -.6, k)
            props.Ambient = visible
            props.OutdoorAmbient = visible:Lerp(s.NightTint, .35)
            props.ColorShift_Top = s.NightTint
            props.EnvironmentSpecularScale = lerp(1, .3, k)
        end
        local all = {"ClockTime", "GeographicLatitude", "Brightness", "ExposureCompensation", "GlobalShadows", "ShadowSoftness",
            "EnvironmentDiffuseScale", "EnvironmentSpecularScale", "Ambient", "OutdoorAmbient", "ColorShift_Top",
            "ColorShift_Bottom", "FogColor", "FogStart", "FogEnd"}
        for _, property in ipairs(all) do
            if props[property] ~= nil then pcall(own, Lighting, property, props[property]) else release(Lighting, property) end
        end
        -- Atmosphere (night darkens its color when both are on).
        local atmoColor, atmoDecay = s.AtmoColor, s.AtmoDecay
        if night then atmoColor, atmoDecay = atmoColor:Lerp(s.NightTint, k * .6):Lerp(Color3.new(0, 0, 0), k * .5), atmoDecay:Lerp(Color3.new(0, 0, 0), k * .6) end
        atmosphere(s.Atmosphere, {Density = s.AtmoDensity, Offset = s.AtmoOffset, Color = atmoColor, Decay = atmoDecay,
            Glare = s.AtmoGlare, Haze = s.AtmoHaze})
        -- Post effects.
        local gradeTint, gradeBrightness = s.GradeTint, s.GradeBrightness
        effect("ColorCorrectionEffect", s.Grade or night, {Enabled = true,
            TintColor = night and (s.Grade and gradeTint or Color3.new(1, 1, 1)):Lerp(s.NightTint:Lerp(Color3.new(1, 1, 1), .5), k * .6) or gradeTint,
            Brightness = night and lerp(s.Grade and gradeBrightness or 0, -.05, k) or gradeBrightness,
            Contrast = s.Grade and s.GradeContrast or (night and .08 or 0),
            Saturation = night and lerp(s.Grade and s.GradeSaturation or 0, -.25, k) or s.GradeSaturation})
        effect("BloomEffect", s.Bloom, {Enabled = true, Intensity = s.BloomIntensity, Size = s.BloomSize, Threshold = s.BloomThreshold})
        effect("BlurEffect", s.Blur, {Enabled = true, Size = s.BlurSize})
        effect("SunRaysEffect", s.Rays, {Enabled = true, Intensity = s.RaysIntensity, Spread = s.RaysSpread})
        effect("DepthOfFieldEffect", s.DOF, {Enabled = true, FarIntensity = s.DOFFar, FocusDistance = s.DOFFocus,
            InFocusRadius = s.DOFRadius, NearIntensity = s.DOFNear})
    end

    local queued = false
    function L:Schedule()
        if queued or not self.Alive then return end
        queued = true
        task.defer(function()
            queued = false
            local ok, err = pcall(self.Apply, self)
            if not ok then self.Errors += 1; self.LastError = tostring(err) end
        end)
    end
    function L:Set(key, value)
        if not self.Alive or self.Settings[key] == nil or self.Settings[key] == value then return end
        self.Settings[key] = value
        self:Schedule()
    end
    -- Presets: complete looks; every key not listed goes back to its default.
    L.Presets = {
        Night = {Night = true, NightStrength = .8, NightTime = 0, NightTint = Color3.fromRGB(110, 130, 200), NightVisibility = .35,
            Atmosphere = true, AtmoDensity = .35, AtmoHaze = 1.2, Bloom = true, BloomIntensity = .4, BloomThreshold = 1.2},
        Moonlight = {Night = true, NightStrength = .65, NightTime = 22.5, NightTint = Color3.fromRGB(150, 175, 230), NightVisibility = .45,
            Atmosphere = true, AtmoDensity = .25, AtmoGlare = .3, AtmoHaze = .8, Bloom = true, BloomIntensity = .6, BloomThreshold = 1,
            Grade = true, GradeContrast = .12, GradeSaturation = -.1},
        ["Purple night"] = {Night = true, NightStrength = .7, NightTime = 1, NightTint = Color3.fromRGB(150, 100, 230), NightVisibility = .4,
            Atmosphere = true, AtmoDensity = .3, AtmoColor = Color3.fromRGB(150, 110, 220), AtmoHaze = 1.5,
            Bloom = true, BloomIntensity = .7, BloomThreshold = 1, Grade = true, GradeTint = Color3.fromRGB(235, 220, 255), GradeSaturation = .15},
        Sunset = {Time = true, ClockTime = 17.8, Brightness = 2.5, Shadows = true, Outdoor = true, OutdoorColor = Color3.fromRGB(200, 150, 130),
            TopColor = true, TopColorValue = Color3.fromRGB(255, 190, 140), Atmosphere = true, AtmoDensity = .3,
            AtmoColor = Color3.fromRGB(255, 200, 160), AtmoDecay = Color3.fromRGB(160, 90, 80), AtmoGlare = .6, AtmoHaze = 1.6,
            Rays = true, RaysIntensity = .12, Bloom = true, BloomIntensity = .5, Grade = true, GradeTint = Color3.fromRGB(255, 235, 215), GradeSaturation = .15},
        Foggy = {Time = true, ClockTime = 9, Brightness = 1.6, Atmosphere = true, AtmoDensity = .55, AtmoOffset = .1,
            AtmoColor = Color3.fromRGB(190, 195, 200), AtmoHaze = 3, Grade = true, GradeSaturation = -.2, GradeContrast = -.05},
        Vivid = {Time = true, ClockTime = 13, Brightness = 3, Shadows = true, Grade = true, GradeContrast = .2, GradeSaturation = .35,
            Bloom = true, BloomIntensity = .35, BloomThreshold = 1.6, Rays = true, RaysIntensity = .06},
        Cinematic = {Time = true, ClockTime = 16, Brightness = 2.2, Exposure = -.2, Grade = true, GradeTint = Color3.fromRGB(255, 240, 225),
            GradeContrast = .25, GradeSaturation = -.15, Bloom = true, BloomIntensity = .6, BloomThreshold = 1.2, BloomSize = 32,
            DOF = true, DOFFar = .25, DOFFocus = 40, DOFRadius = 40},
    }
    function L:ApplyPreset(name)
        local preset = name == "Reset" and {} or self.Presets[name]
        if not preset then return end
        for key, value in pairs(self.Defaults) do self.Settings[key] = value end
        for key, value in pairs(preset) do self.Settings[key] = value end
        self:Schedule()
    end
    function L:Destroy()
        if not self.Alive then return end
        self.Alive = false
        for _, node in pairs(ours) do node:Destroy() end
        table.clear(ours)
        for object, slot in pairs(owned) do
            for property in pairs(slot) do release(object, property) end
        end
        table.clear(owned); table.clear(disabled); table.clear(contested)
        if bound then Run:UnbindFromRenderStep(binding); bound = false end
    end
    L:Schedule()
    return L
end

end)()

local CreateMenu = (function()
-- Cloude controls for Lighting.luau. Flags: Light_<key>. Each group's details show only while it is on.
-- Context: {Library, Page, Managed?}
return function(Context, lighting)
    local Library = Context.Library
    if not Context.Managed and Library and Library.Exit then
        local Exit = Library.Exit
        Library.Exit = function(Self) lighting:Destroy(); return Exit(Self) end
    end
    local s, page = lighting.Settings, Context.Page
    local rules, scales, syncing = {}, {}, false
    local function update() for control, shown in pairs(rules) do control:SetVisibility(shown()) end end
    local function when(control, shown) rules[control] = shown; return control end
    local function set(key, value) if not syncing then lighting:Set(key, value); update() end end
    local function flag(key) return "Light_" .. key end
    local function group(key) return function() return s[key] end end

    local function toggle(section, name, key, colorKey, tooltip)
        local row = section:Toggle({Name = name, Flag = flag(key), Default = s[key], Tooltip = tooltip or "",
            Callback = function(v) set(key, v) end})
        if colorKey then
            row:Colorpicker({Flag = flag(colorKey), Default = s[colorKey], Callback = function(v) set(colorKey, v) end})
        end
        return row
    end
    local function slider(section, name, key, min, max, step, suffix, scale)
        scale = scale or 1; scales[key] = scale
        return section:Slider({Name = name, Flag = flag(key), Min = min, Max = max, Default = s[key] * scale, Decimals = step,
            Suffix = suffix or "", Callback = function(v) set(key, v / scale) end})
    end
    local function color(section, name, key)
        -- A colour row: a label toggle that is always on, carrying just the colour picker.
        local row = section:Label({Name = name})
        row:Colorpicker({Flag = flag(key), Default = s[key], Callback = function(v) set(key, v) end})
        return row
    end

    -- Presets (left top)
    local presets = page:Section({Name = "World presets", Side = 1})
    presets:Dropdown({Name = "Preset", Flag = "Light_Preset", Default = "Custom",
        Items = {"Custom", "Night", "Moonlight", "Purple night", "Sunset", "Foggy", "Vivid", "Cinematic", "Reset"},
        Tooltip = "A complete look. Reset turns every group off and gives the game its lighting back.",
        Callback = function(v)
            if not v or v == "Custom" or syncing then return end
            lighting:ApplyPreset(v)
            -- Mirror the result into the menu.
            syncing = true
            for key, value in pairs(s) do
                local setter = Library.SetFlags and Library.SetFlags[flag(key)]
                if setter then pcall(setter, type(value) == "number" and value * (scales[key] or 1) or value) end
            end
            syncing = false
            update()
        end})

    -- Night mode
    local night = page:Section({Name = "Night mode", Side = 1})
    toggle(night, "Night mode", "Night", "NightTint", "Turns the map into night. The colour is the moonlight tint.")
    when(slider(night, "Strength", "NightStrength", 0, 100, 1, "%", 100), group("Night"))
    when(slider(night, "Night time", "NightTime", 0, 24, .25, " h"), group("Night"))
    when(slider(night, "Visibility", "NightVisibility", 0, 100, 1, "%", 100), group("Night"))

    -- Time & sun
    local sun = page:Section({Name = "Time & sun", Side = 1})
    toggle(sun, "Custom time", "Time", nil, "Time of day, sun angle, brightness and shadows.")
    when(slider(sun, "Time of day", "ClockTime", 0, 24, .25, " h"), group("Time"))
    when(slider(sun, "Sun latitude", "Latitude", -90, 90, 1, "°"), group("Time"))
    when(slider(sun, "Brightness", "Brightness", 0, 10, .1), group("Time"))
    when(slider(sun, "Exposure", "Exposure", -3, 3, .05), group("Time"))
    when(toggle(sun, "Shadows", "Shadows"), group("Time"))
    when(slider(sun, "Shadow softness", "ShadowSoftness", 0, 100, 1, "%", 100), function() return s.Time and s.Shadows end)
    when(slider(sun, "Diffuse light", "EnvDiffuse", 0, 100, 1, "%", 100), group("Time"))
    when(slider(sun, "Reflections", "EnvSpecular", 0, 100, 1, "%", 100), group("Time"))

    -- Colors
    local colors = page:Section({Name = "World colors", Side = 1})
    toggle(colors, "Shadow color", "Ambient", "AmbientColor", "Ambient light (shadowed areas).")
    toggle(colors, "Outdoor color", "Outdoor", "OutdoorColor", "Ambient light outdoors.")
    toggle(colors, "Sunlight color", "TopColor", "TopColorValue", "Colour of light on top surfaces.")
    toggle(colors, "Ground bounce", "BottomColor", "BottomColorValue", "Colour of light on bottom surfaces.")

    -- Fog
    local fog = page:Section({Name = "Fog", Side = 1})
    toggle(fog, "Fog", "Fog", "FogColor", "Classic distance fog (hidden by an Atmosphere if one is on).")
    when(slider(fog, "Fog start", "FogStart", 0, 1000, 5, " st"), group("Fog"))
    when(slider(fog, "Fog end", "FogEnd", 10, 5000, 10, " st"), group("Fog"))

    -- Atmosphere
    local atmo = page:Section({Name = "Atmosphere", Side = 2})
    toggle(atmo, "Atmosphere", "Atmosphere", nil, "Physical haze and air colour. Reuses the game's Atmosphere if it has one.")
    when(slider(atmo, "Density", "AtmoDensity", 0, 100, 1, "%", 100), group("Atmosphere"))
    when(slider(atmo, "Offset", "AtmoOffset", 0, 100, 1, "%", 100), group("Atmosphere"))
    when(slider(atmo, "Haze", "AtmoHaze", 0, 10, .1), group("Atmosphere"))
    when(slider(atmo, "Glare", "AtmoGlare", 0, 10, .1), group("Atmosphere"))
    when(color(atmo, "Air color", "AtmoColor"), group("Atmosphere"))
    when(color(atmo, "Horizon color", "AtmoDecay"), group("Atmosphere"))

    -- Color correction
    local grade = page:Section({Name = "Color correction", Side = 2})
    toggle(grade, "Color correction", "Grade", "GradeTint", "Tint, brightness, contrast and saturation of the whole image.")
    when(slider(grade, "Brightness", "GradeBrightness", -50, 50, 1, "%", 100), group("Grade"))
    when(slider(grade, "Contrast", "GradeContrast", -100, 100, 1, "%", 100), group("Grade"))
    when(slider(grade, "Saturation", "GradeSaturation", -100, 100, 1, "%", 100), group("Grade"))

    -- Bloom
    local bloom = page:Section({Name = "Bloom", Side = 2})
    toggle(bloom, "Bloom", "Bloom", nil, "Glow around bright areas.")
    when(slider(bloom, "Intensity", "BloomIntensity", 0, 3, .05), group("Bloom"))
    when(slider(bloom, "Size", "BloomSize", 0, 56, 1, " px"), group("Bloom"))
    when(slider(bloom, "Threshold", "BloomThreshold", 0, 4, .05), group("Bloom"))

    -- Sun rays
    local rays = page:Section({Name = "Sun rays", Side = 2})
    toggle(rays, "Sun rays", "Rays")
    when(slider(rays, "Intensity", "RaysIntensity", 0, 100, 1, "%", 100), group("Rays"))
    when(slider(rays, "Spread", "RaysSpread", 0, 100, 1, "%", 100), group("Rays"))

    -- Blur and depth of field
    local lens = page:Section({Name = "Lens", Side = 2})
    toggle(lens, "Blur", "Blur", nil, "Blurs the whole screen.")
    when(slider(lens, "Blur size", "BlurSize", 0, 56, 1, " px"), group("Blur"))
    toggle(lens, "Depth of field", "DOF", nil, "Blurs what is far from the focus distance.")
    when(slider(lens, "Far blur", "DOFFar", 0, 100, 1, "%", 100), group("DOF"))
    when(slider(lens, "Near blur", "DOFNear", 0, 100, 1, "%", 100), group("DOF"))
    when(slider(lens, "Focus distance", "DOFFocus", 0, 200, 1, " st"), group("DOF"))
    when(slider(lens, "Focus radius", "DOFRadius", 0, 200, 1, " st"), group("DOF"))

    update()
    return lighting
end

end)()

local API = {Name = "Universal Lighting", Version = "1.0.0", CreateLighting = CreateLighting}
function API.new(options) return CreateLighting(options) end
function API.AttachCloude(context) return CreateMenu(context, CreateLighting(context.Options)) end
return API
end)()
local UniversalWeather = (function()
-- Universal Weather / Shark.Hook 1.0.0
-- Rain, snow and CS-style sparkle stars as local 3D/particle effects. No server calls.
-- local Weather = loadstring(readfile("Universal Weather.luau"))()
-- local w = Weather.new()                       -- or Weather.AttachCloude({Library=Library, Page=WorldSubPage})
-- w:Configure({Enabled=true, Kind="Stars", Amount=250, StarSize=2})
-- w:Destroy()
-- Star texture: StarTexturePath (default SharkAssets/Effects/Stars/star-sparkle.png); Roblox's sparkle if missing.

-- ==================== WEATHER ====================
local CreateWeather = (function()
-- Bounded local 3D precipitation. No simulated physics, GUI drawing or instance churn per frame.
return function(D)
    D=D or {}
    local world=D.World or workspace
    local run=D.RunService or game:GetService("RunService")
    local player=D.Player or game:GetService("Players").LocalPlayer
    local random=D.Random or Random.new()
    -- Amount (optional): exact particle count; overrides Quality x Density when set.
    local W={Alive=true,Errors=0,Frames=0,Raycasts=0,Blocked=0,Spawned=0,Pool={},Splashes={},Settings={
        Enabled=false,Kind="Rain",Quality="Low",Density=.65,Amount=false,StarSize=1.8,Radius=24,Speed=1,Wind=3,Direction=25,
        Color=Color3.fromRGB(219,235,255),Splashes=true,
        -- Look: material of rain/snow, size and opacity multipliers, rain streak length, snow shape.
        Material="SmoothPlastic",SizeScale=1,Opacity=1,RainLength=1,SnowShape="Ball",
        -- Stars: glow, spin speed (deg/s), lifetime (s), fall speed multiplier.
        StarGlow=1,StarSpin=120,StarLife=4}}
    local budgets={Low=64,Balanced=110,High=160}
    local MaxAmount=400
    -- Stars: CS-cheat style sparkles (4-point glints) drifting down around the camera. One ParticleEmitter
    -- renders them on the GPU, so hundreds cost almost nothing; the sparkle texture ships with Roblox.
    local StarTexture="rbxasset://textures/particles/sparkles_main.dds"
    local function starAmount()return W.Settings.Amount or math.floor(budgets[W.Settings.Quality]*W.Settings.Density*2.5)end
    local function stopStars()
        if W.StarSource then W.StarSource:Destroy();W.StarSource,W.StarEmitter=nil,nil end
    end
    local function configureStars()
        local s=W.Settings
        if not W.StarSource then
            local source=Instance.new("Part");source.Name="SharkHookStars"
            source.Anchored,source.CanCollide,source.CanQuery,source.CanTouch,source.CastShadow=true,false,false,false,false
            source.Transparency=1;source:SetAttribute("SharkHookCosmetic",true)
            local emitter=Instance.new("ParticleEmitter")
            -- Our own sparkle texture (assets/Effects/Stars/star-sparkle.png) when the build can resolve it,
            -- otherwise Roblox's built-in sparkle.
            local texture=StarTexture
            if D.ResolveStarTexture then
                local ok,asset=pcall(D.ResolveStarTexture)
                if ok and asset then texture=asset else W.LastAssetError=tostring(asset)end
            end
            emitter.Texture=texture;emitter.LightEmission=1;emitter.LightInfluence=0
            emitter.EmissionDirection=Enum.NormalId.Bottom;emitter.SpreadAngle=Vector2.new(25,25)
            emitter.Rotation=NumberRange.new(0,360);emitter.RotSpeed=NumberRange.new(-120,120)
            emitter.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.1,0),
                NumberSequenceKeypoint.new(.8,.1),NumberSequenceKeypoint.new(1,1)})
            emitter.Parent=source;source.Parent=W.Folder
            W.StarSource,W.StarEmitter=source,emitter
        end
        local e,lifetime=W.StarEmitter,math.clamp(s.StarLife,1,12)
        e.LightEmission=math.clamp(s.StarGlow,0,1)
        e.RotSpeed=NumberRange.new(-s.StarSpin,s.StarSpin)
        -- Twinkle: grow in, pulse twice, shrink out; StarSize scales the whole curve.
        local k=math.clamp(s.StarSize,.3,6)
        e.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(.12,.42*k,.1*k),
            NumberSequenceKeypoint.new(.35,.2*k,.06*k),NumberSequenceKeypoint.new(.6,.45*k,.1*k),NumberSequenceKeypoint.new(.85,.22*k,.06*k),
            NumberSequenceKeypoint.new(1,0)})
        e.Lifetime=NumberRange.new(lifetime*.75,lifetime*1.25)
        e.Rate=starAmount()/lifetime
        e.Speed=NumberRange.new(2.5*s.Speed,6*s.Speed)
        local wind=math.rad(s.Direction)
        e.Acceleration=Vector3.new(math.cos(wind)*s.Wind*.25,-.6,math.sin(wind)*s.Wind*.25)
        -- Mostly the chosen color with a few white and warm glints for sparkle variety.
        e.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,s.Color),ColorSequenceKeypoint.new(.5,s.Color:Lerp(Color3.new(1,1,1),.45)),
            ColorSequenceKeypoint.new(1,s.Color)})
        W.StarSource.Size=Vector3.new(s.Radius*2,1,s.Radius*2)
    end
    local params=RaycastParams.new();params.FilterType=Enum.RaycastFilterType.Exclude
    params.IgnoreWater=false;params.RespectCanCollide=false
    local parts,frames={},{}
    local camera,character,accum,average,adaptive,qualityTime=nil,nil,0,1/60,1,0
    local lastPosition
    local hidden=CFrame.new(0,-100000,0)
    -- Invisible non-colliding parts (game trigger zones, region volumes) are not roofs: once hit they join the
    -- exclusion list and the ray continues, so a zone volume above the map cannot block all precipitation.
    local ghosts,ghostList={},{}
    local function baseFilter()
        local excluded={W.Folder}
        if typeof(camera)=="Instance"then excluded[#excluded+1]=camera end
        if character then excluded[#excluded+1]=character end
        for _,part in ipairs(ghostList)do if part.Parent then excluded[#excluded+1]=part end end
        params.FilterDescendantsInstances=excluded
    end
    local function cast(origin,direction)
        W.Raycasts+=1
        for _=1,6 do
            local hit
            if D.Raycast then hit=D.Raycast(origin,direction,params)else hit=world:Raycast(origin,direction,params)end
            local part=hit and hit.Instance
            if not(part and part:IsA("BasePart")and part.Transparency>=.95 and not part.CanCollide)then return hit end
            if not ghosts[part]then ghosts[part]=true;ghostList[#ghostList+1]=part;baseFilter()end
        end
        return nil
    end
    local function getCamera()return D.Camera and D.Camera()or world.CurrentCamera end
    local function refreshFilter(current)
        local body=player and player.Character
        if current~=camera or body~=character then
            camera,character=current,body
            baseFilter()
            if W.Folder then W.Folder.Parent=D.Parent or(typeof(camera)=="Instance"and camera or world)end
        end
    end
    local function newPart(name)
        local part=Instance.new("Part");part.Name=name
        part.Anchored=true;part.CanCollide=false;part.CanQuery=false;part.CanTouch=false;part.CastShadow=false
        part.Material=Enum.Material.SmoothPlastic;part.Transparency=1;part.CFrame=hidden
        part:SetAttribute("SharkHookCosmetic",true);part.Parent=W.Folder
        return part
    end
    local function hide(record)
        if record.Active then record.Part.Transparency=1;record.Part.CFrame=hidden end
        record.Active=false
    end
    local function clear()
        for _,record in ipairs(W.Pool)do hide(record)end
        for _,record in ipairs(W.Splashes)do hide(record)end
        lastPosition=nil
    end
    local function stop()
        stopStars()
        if W.Connection then W.Connection:Disconnect();W.Connection=nil end
        if W.Folder then W.Folder:Destroy();W.Folder=nil end
        table.clear(W.Pool);table.clear(W.Splashes);table.clear(parts);table.clear(frames)
        params.FilterDescendantsInstances={};camera=nil;character=nil;lastPosition=nil;accum=0
        table.clear(ghosts);table.clear(ghostList)
    end
    local function tint(record,position)
        local alpha=record.BaseAlpha
        local fade=math.min(1,record.Age/.12,(record.Life-record.Age)/.15)
        local distance=(position-camera.CFrame.Position).Magnitude
        -- Keep the camera's immediate near plane clear and soften the outer volume.
        fade*=math.clamp((distance-1.3)/2,0,1)*math.clamp((W.Settings.Radius+9-distance)/8,0,1)
        local value=1-(1-alpha)*math.max(0,fade)
        if not record.Alpha or math.abs(record.Alpha-value)>.02 then record.Part.Transparency=value;record.Alpha=value end
    end
    local function trajectory(record,position,remaining)
        record.Life=record.Age+remaining;record.Hit=nil
        local hit=cast(position,record.Velocity*remaining)
        if hit then
            local life=math.max(0,(hit.Distance-record.Clearance)/record.Velocity.Magnitude)
            if life<remaining then
                record.Life=record.Age+life;record.Hit=hit
            end
        end
        record.CheckAt=record.Age+.3
    end
    local function spawn(record,center)
        local s=W.Settings
        local angle=random:NextNumber(0,math.pi*2)
        local radius=math.sqrt(random:NextNumber())*s.Radius
        local position=center+Vector3.new(math.cos(angle)*radius,random:NextNumber(4,18),math.sin(angle)*radius)
        -- Check each column from eye level, including a spawn point that would otherwise be inside a roof.
        -- Adjacent outdoor columns remain visible through windows and open doors.
        local coverOrigin=Vector3.new(position.X,center.Y,position.Z)
        if cast(coverOrigin,Vector3.new(0,768,0))then W.Blocked+=1;record.Retry=.22;return false end
        local wind=math.rad(s.Direction)
        local snow=s.Kind=="Snow"
        local speed=(snow and random:NextNumber(4,7)or random:NextNumber(48,66))*s.Speed
        local breeze=s.Wind*(snow and .65 or 1)
        record.Velocity=Vector3.new(math.cos(wind)*breeze+random:NextNumber(-.6,.6),-speed,math.sin(wind)*breeze+random:NextNumber(-.6,.6))
        record.Position=position;record.Age=0;record.Life=(position.Y-center.Y+14)/speed
        record.NaturalLife=record.Life
        record.Hit=nil;record.Active=true;record.Alpha=nil
        record.Clearance=snow and .12 or .65
        record.Rotation=CFrame.Angles(random:NextNumber(0,3),random:NextNumber(0,3),random:NextNumber(0,3))
        record.Tumble=random:NextNumber(-1,1)
        local scale=math.clamp(s.SizeScale,.2,5)
        record.Part.Material=Enum.Material[s.Material]or Enum.Material.SmoothPlastic
        if snow then
            local size=random:NextNumber(.08,.16)*scale
            record.Part.Size=Vector3.new(size,size,size)
            if s.SnowShape~="Ball"and not W.SnowMeshAsset then
                if record.Mesh then record.Mesh:Destroy();record.Mesh=nil end
                record.Part.Shape=Enum.PartType.Block
                if s.SnowShape=="Flake"then record.Part.Size=Vector3.new(size,size*.2,size)end
            elseif W.SnowMeshAsset then
                if not record.Mesh then
                    record.Mesh=Instance.new("SpecialMesh");record.Mesh.MeshType=Enum.MeshType.FileMesh
                    record.Mesh.MeshId=W.SnowMeshAsset;record.Mesh.Parent=record.Part
                end
                record.Mesh.Scale=Vector3.new(size,size,size)
            else record.Part.Shape=Enum.PartType.Ball end
            record.BaseAlpha=random:NextNumber(.08,.3)
        else
            if record.Mesh then record.Mesh:Destroy();record.Mesh=nil end
            record.Part.Shape=Enum.PartType.Block
            -- Varied streaks: near-thin long drops and a few heavier ones, each a slightly different shade.
            local heavy=random:NextNumber()<.2
            local width=(heavy and random:NextNumber(.04,.055)or random:NextNumber(.022,.036))*scale
            record.Part.Size=Vector3.new(width,random:NextNumber(1.1,2.4)*math.clamp(s.Speed,.6,1.6)*math.clamp(s.RainLength,.2,4),width)
            record.BaseAlpha=heavy and random:NextNumber(.3,.45)or random:NextNumber(.45,.7)
        end
        -- Opacity multiplier: 1 keeps the natural look, higher is more solid, lower more see-through.
        record.BaseAlpha=math.clamp(1-(1-record.BaseAlpha)*math.clamp(s.Opacity,0,3),0,1)
        record.Part.Color=snow and s.Color or s.Color:Lerp(Color3.new(1,1,1),random:NextNumber(0,.35))
        trajectory(record,position,record.Life)
        if record.Life<.06 then record.Active=false;record.Retry=.12;return false end
        W.Spawned+=1
        return true
    end
    local function splash(hit,center)
        if not hit or hit.Normal.Y<.65 or(hit.Position-center).Magnitude>W.Settings.Radius then return end
        for _,record in ipairs(W.Splashes)do
            if not record.Active then
                record.Active=true;record.Age=0;record.Position=hit.Position+hit.Normal*.035
                record.Frame=CFrame.lookAt(record.Position,record.Position+hit.Normal)*CFrame.Angles(math.pi/2,0,0)
                record.Part.Color=W.Settings.Color;record.Part.Size=Vector3.new(.08,.018,.08)
                record.Part.CFrame=record.Frame;return
            end
        end
    end
    function W:Step(dt)
        if not self.Alive or not self.Settings.Enabled or not self.Folder then return end
        local current=getCamera();if not current then clear();return end
        refreshFilter(current)
        if dt>.25 then clear();return end -- Resume/teleport never plays an accumulated simulation backlog.
        average=average*.96+dt*.04;qualityTime+=dt
        if qualityTime>1 then
            qualityTime=0;adaptive=average>1/27 and .5 or average>1/40 and .75 or 1
        end
        -- Motion updates every frame (a throttled step makes falling particles visibly jump); on slow
        -- frames the particle count is reduced instead (adaptive), never the update rate.
        local elapsed=math.min(dt,.1);self.Frames+=1
        local center=camera.CFrame.Position
        if lastPosition and(center-lastPosition).Magnitude>self.Settings.Radius*2 then clear()end
        lastPosition=center
        local s=self.Settings
        local stars=s.Kind=="Stars"
        if stars then
            -- Sparkle emitter hovers above the camera; particles drift down through the view.
            if not self.StarSource then configureStars()end
            self.StarSource.CFrame=CFrame.new(center+Vector3.new(0,14,0))
            self.StarEmitter.Rate=starAmount()*adaptive/4
        elseif self.StarSource then stopStars()end
        local cap=math.min(s.Amount or budgets[s.Quality],MaxAmount)
        local target=stars and 0 or math.floor(cap*(s.Amount and 1 or s.Density)*adaptive)
        local allocation=20
        while #self.Pool<target and allocation>0 do
            self.Pool[#self.Pool+1]={Part=newPart("SharkHookWeather"),Active=false,Retry=0};allocation-=1
        end
        -- The total native instance count always follows the selected cap.
        while #self.Pool>(stars and 0 or cap)do local r=table.remove(self.Pool);r.Part:Destroy()end
        local rays,spawns=math.ceil(target/5)+8,math.max(3,math.ceil(target/7))
        table.clear(parts);table.clear(frames)
        for index,record in ipairs(self.Pool)do
            if index>target then hide(record);continue end
            record.Retry=math.max(0,(record.Retry or 0)-elapsed)
            if record.Active then
                record.Age+=elapsed
                local position=record.Position+record.Velocity*elapsed
                if record.Age>=record.CheckAt and record.Age<record.Life and rays>0 then
                    -- Recheck ahead for moving/streaming roofs without a cast for every rendered step.
                    local originalAge=record.Age;record.Age-=elapsed
                    trajectory(record,record.Position,record.NaturalLife-record.Age);record.Age=originalAge;rays-=1
                end
                if record.Age>=record.Life or(position-center).Magnitude>self.Settings.Radius+18 then
                    if self.Settings.Kind=="Rain"and self.Settings.Splashes then splash(record.Hit,center)end
                    hide(record)
                else record.Position=position end
            end
            if not record.Active and record.Retry<=0 and spawns>0 then
                spawn(record,center);spawns-=1
            end
            if record.Active then
                tint(record,record.Position)
                parts[#parts+1]=record.Part
                frames[#frames+1]=self.Settings.Kind=="Snow"and CFrame.new(record.Position)*record.Rotation*CFrame.Angles(record.Age*record.Tumble,0,record.Age*.35)
                    or CFrame.lookAt(record.Position,record.Position+record.Velocity)*CFrame.Angles(math.pi/2,0,0)
            end
        end
        for _,record in ipairs(self.Splashes)do
            if record.Active then
                record.Age+=elapsed
                if record.Age>.22 or not self.Settings.Splashes then hide(record)
                else
                    local t=record.Age/.22;local width=.08+.35*t
                    record.Part.Size=Vector3.new(width,.018,width);record.Part.Transparency=.5+t*.5
                    parts[#parts+1]=record.Part;frames[#frames+1]=record.Frame
                end
            end
        end
        if #parts>0 then world:BulkMoveTo(parts,frames,Enum.BulkMoveMode.FireCFrameChanged)end
    end
    function W:Configure(settings)
        local reset=false
        for key,value in pairs(settings)do
            if self.Settings[key]~=nil and self.Settings[key]~=value then
                if key=="Kind"or key=="Speed"or key=="Wind"or key=="Direction"or key=="Material"or key=="SizeScale"
                    or key=="Opacity"or key=="RainLength"or key=="SnowShape"then reset=true end
                self.Settings[key]=value
            end
        end
        if not self.Settings.Enabled then stop();return end
        if self.Settings.Kind=="Snow"and not self.SnowMeshAsset and D.ResolveSnowMesh then
            local ok,asset=pcall(D.ResolveSnowMesh)
            if ok then self.SnowMeshAsset=asset else self.LastAssetError=tostring(asset)end
        end
        if not self.Folder then
            self.Folder=Instance.new("Folder");self.Folder.Name="SharkHookWeather3D"
            self.Folder:SetAttribute("SharkHookCosmetic",true);self.Folder.Parent=D.Parent or world
            camera=nil;refreshFilter(getCamera())
            -- RenderStepped: positions are written right before the frame is drawn, so motion is smooth.
            self.Connection=run.RenderStepped:Connect(function(dt)
                local ok,err=pcall(self.Step,self,dt)
                if not ok then self.Errors+=1;self.LastError=tostring(err);stop()end
            end)
        elseif reset then clear()end
        local splashCount=self.Settings.Kind=="Rain"and self.Settings.Splashes and 16 or 0
        while #self.Splashes<splashCount do self.Splashes[#self.Splashes+1]={Part=newPart("SharkHookRainSplash"),Active=false}end
        while #self.Splashes>splashCount do table.remove(self.Splashes).Part:Destroy()end
        if self.Settings.Kind=="Stars"then configureStars()else stopStars()end
    end
    function W:Stats()
        local count=0;for _,record in ipairs(self.Pool)do if record.Active then count+=1 end end
        return{enabled=self.Settings.Enabled,active=count,pool=#self.Pool,splashes=#self.Splashes,raycasts=self.Raycasts,
            blocked=self.Blocked,spawned=self.Spawned,frames=self.Frames,adaptive=adaptive,errors=self.Errors,connected=self.Connection~=nil,
            starRate=self.StarEmitter and self.StarEmitter.Rate or 0}
    end
    function W:Destroy()if not self.Alive then return end;self.Alive=false;stop()end
    return W
end

end)()

-- ==================== CLOUDE CONTROLS ====================
local CreateMenu = (function()
-- Cloude controls for Weather.luau (rain, snow, stars). Flags use the Weather_ prefix.
-- A control's settings only show while the weather is enabled (and type-specific ones for that type).
return function(Context, weather)
    local Library = Context.Library
    if not Context.Managed and Library and Library.Exit then
        local Exit = Library.Exit
        Library.Exit = function(Self) weather:Destroy(); return Exit(Self) end
    end
    local section = Context.Section or Context.Page:Section({Name = "Weather", Side = Context.Side or 1})
    local rules = {}
    local function update()
        for control, shown in pairs(rules) do control:SetVisibility(shown(weather.Settings)) end
    end
    local function set(key, value)
        weather:Configure({[key] = value})
        update()
        if Context.OnChanged then Context.OnChanged() end
    end
    local function when(control, shown) rules[control] = shown; return control end
    local function on(s) return s.Enabled end
    local s = weather.Settings
    section:Toggle({Name = "Enabled", Flag = "Weather_Enabled", Default = s.Enabled,
        Callback = function(v) set("Enabled", v) end}):Colorpicker({Flag = "Weather_Color",
        Default = s.Color, Callback = function(v) set("Color", v) end})
    when(section:Dropdown({Name = "Type", Flag = "Weather_Kind", Items = {"Rain", "Snow", "Stars"},
        Default = s.Kind, Callback = function(v) if v then set("Kind", v) end end}), on)
    when(section:Slider({Name = "Amount", Flag = "Weather_Amount", Min = 20, Max = 400, Default = s.Amount or 220,
        Decimals = 10, Callback = function(v) set("Amount", v) end}), on)
    when(section:Slider({Name = "Star size", Flag = "Weather_StarSize", Min = 50, Max = 400,
        Default = math.floor(s.StarSize * 100 + .5), Decimals = 10, Suffix = "%",
        Callback = function(v) set("StarSize", v / 100) end}), function(x) return x.Enabled and x.Kind == "Stars" end)
    when(section:Slider({Name = "Speed", Flag = "Weather_Speed", Min = 25, Max = 200, Default = s.Speed * 100,
        Decimals = 1, Suffix = "%", Callback = function(v) set("Speed", v / 100) end}), on)
    when(section:Slider({Name = "Wind", Flag = "Weather_Wind", Min = 0, Max = 20, Default = s.Wind,
        Decimals = 1, Callback = function(v) set("Wind", v) end}), on)
    when(section:Slider({Name = "Direction", Flag = "Weather_Direction", Min = 0, Max = 360, Default = s.Direction,
        Decimals = 1, Suffix = "°", Callback = function(v) set("Direction", v) end}), on)
    when(section:Toggle({Name = "Rain splashes", Flag = "Weather_Splashes", Default = s.Splashes,
        Callback = function(v) set("Splashes", v) end}), function(x) return x.Enabled and x.Kind == "Rain" end)

    -- Keep appearance controls within Weather and collapse them by default.
    local look = section
    local appearanceExpanded = false
    when(section:Toggle({Name = "Appearance settings", Flag = "Weather_ShowAppearance", Default = false,
        Callback = function(v) appearanceExpanded = v == true; update() end}), on)
    local function parts(x) return appearanceExpanded and x.Enabled and x.Kind ~= "Stars" end
    local function stars(x) return appearanceExpanded and x.Enabled and x.Kind == "Stars" end
    when(look:Dropdown({Name = "Material", Flag = "Weather_Material", Default = s.Material,
        Items = {"SmoothPlastic", "Plastic", "Glass", "Neon", "ForceField", "Ice", "Foil"},
        Tooltip = "Material of raindrops and snowflakes. Neon glows, Glass and Ice look wet, ForceField shimmers.",
        Callback = function(v) if v then set("Material", v) end end}), parts)
    when(look:Slider({Name = "Size", Flag = "Weather_SizeScale", Min = 20, Max = 400, Default = s.SizeScale * 100,
        Decimals = 5, Suffix = "%", Callback = function(v) set("SizeScale", v / 100) end}), parts)
    when(look:Slider({Name = "Opacity", Flag = "Weather_Opacity", Min = 0, Max = 300, Default = s.Opacity * 100,
        Decimals = 5, Suffix = "%", Callback = function(v) set("Opacity", v / 100) end}), parts)
    when(look:Slider({Name = "Rain length", Flag = "Weather_RainLength", Min = 20, Max = 400, Default = s.RainLength * 100,
        Decimals = 5, Suffix = "%", Callback = function(v) set("RainLength", v / 100) end}),
        function(x) return appearanceExpanded and x.Enabled and x.Kind == "Rain" end)
    when(look:Dropdown({Name = "Snow shape", Flag = "Weather_SnowShape", Default = s.SnowShape, Items = {"Ball", "Cube", "Flake"},
        Callback = function(v) if v then set("SnowShape", v) end end}), function(x) return appearanceExpanded and x.Enabled and x.Kind == "Snow" end)
    when(look:Slider({Name = "Star glow", Flag = "Weather_StarGlow", Min = 0, Max = 100, Default = s.StarGlow * 100,
        Decimals = 1, Suffix = "%", Callback = function(v) set("StarGlow", v / 100) end}), stars)
    when(look:Slider({Name = "Star spin", Flag = "Weather_StarSpin", Min = 0, Max = 720, Default = s.StarSpin,
        Decimals = 10, Suffix = "°/s", Callback = function(v) set("StarSpin", v) end}), stars)
    when(look:Slider({Name = "Star lifetime", Flag = "Weather_StarLife", Min = 1, Max = 12, Default = s.StarLife,
        Decimals = .5, Suffix = " s", Callback = function(v) set("StarLife", v) end}), stars)
    update()
    return weather
end

end)()

local API = {Name = "Universal Weather", Version = "1.0.0", CreateWeather = CreateWeather}
function API.new(options)
    options = table.clone(options or {})
    local path = options.StarTexturePath or "SharkAssets/Effects/Stars/star-sparkle.png"
    if not options.ResolveStarTexture and type(getcustomasset) == "function" then
        options.ResolveStarTexture = function()
            if isfile and not isfile(path) then return nil end
            return getcustomasset(path)
        end
    end
    return CreateWeather(options)
end
function API.AttachCloude(context)
    return CreateMenu(context, API.new(context.Options))
end
return API
end)()
local UniversalSkySounds = (function()
-- Universal Sky & Sounds / Shark.Hook 1.0.0
-- Browse and apply our skyboxes (local PNG sets and Roblox-ID sets) and play our hit/kill sounds.
-- Assets are read from the executor workspace: <Root>/Skyboxes and <Root>/Sounds (default Root = SharkAssets).
-- local SkySounds = loadstring(readfile("Universal Sky & Sounds.luau"))()
-- local s = SkySounds.AttachCloude({Library=Library, SkyPage=WorldSubPage, SoundPage=MiscSubPage})
-- s.ApplySky(1); s.PlaySound(1); s:Destroy()   -- Destroy restores the original sky.

local Create = (function()
-- Skybox and sound browser for our local skyboxes and sounds (copied into the executor workspace, SharkAssets/).
-- Sky: Roblox-ID sets (*.txt JSON) and local PNG sets (folders with SkyboxBk..SkyboxUp files).
-- Sounds: every .wav/.mp3/.ogg under Sounds/, played locally. Everything is restored on Destroy.
return function(Context)
    local Library = Context.Library
    local Lighting = game:GetService("Lighting")
    local SoundService = game:GetService("SoundService")
    local Http = game:GetService("HttpService")
    local root = Context.Root or "SharkAssets"
    local app = {Skies = {}, Sounds = {}}
    local Faces = {"SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp"}
    local function clean(path) return (path:gsub("\\", "/")) end
    local function baseName(path) return clean(path):match("([^/]+)$") end
    local function notify(text, bad)
        if Library.Notification then Library:Notification(text, 3, bad and Color3.fromRGB(255, 90, 90) or Color3.fromRGB(110, 220, 150)) end
    end

    -- ==================== SKYBOXES ====================
    local function scanSkies(folder, prefix)
        if not isfolder(folder) then return end
        for _, path in ipairs(listfiles(folder)) do
            path = clean(path)
            local name = baseName(path)
            if isfolder(path) then
                -- A folder is a sky set when it holds all six faces (any file name ending in SkyboxXx.png).
                local faces, count = {}, 0
                for _, file in ipairs(listfiles(path)) do
                    file = clean(file)
                    for _, face in ipairs(Faces) do
                        if file:sub(-#face - 4) == face .. ".png" then faces[face] = file; count += 1 end
                    end
                end
                if count == 6 then
                    app.Skies[#app.Skies + 1] = {Name = name, Local = faces}
                else
                    scanSkies(path, name .. " / ")
                end
            elseif name:match("%.txt$") then
                local ok, data = pcall(Http.JSONDecode, Http, readfile(path))
                if ok and type(data) == "table" and data.SkyboxBk then
                    app.Skies[#app.Skies + 1] = {Name = name:gsub("%.txt$", ""), Ids = data}
                end
            end
        end
    end
    scanSkies(root .. "/Skyboxes", "")
    -- Remove duplicates: an ID set with the same name as a local HD set is the same sky (keep the local one),
    -- and local sets with identical face files (same sizes for all six faces) are the same picture.
    do
        local localNames, signatures, unique = {}, {}, {}
        for _, sky in ipairs(app.Skies) do if sky.Local then localNames[sky.Name:lower()] = true end end
        for _, sky in ipairs(app.Skies) do
            local keep = true
            if sky.Ids then
                keep = not localNames[sky.Name:lower()]
            else
                local parts = {}
                for _, face in ipairs(Faces) do parts[#parts + 1] = #readfile(sky.Local[face]) end
                local signature = table.concat(parts, ":")
                keep = not signatures[signature]
                signatures[signature] = true
            end
            if keep then unique[#unique + 1] = sky end
        end
        app.Skies = unique
    end
    table.sort(app.Skies, function(a, b) return a.Name < b.Name end)

    -- Original skies are moved out (not destroyed) and put back on restore/unload.
    local savedSkies, testSky
    local function restoreSky()
        if testSky then testSky:Destroy(); testSky = nil end
        if savedSkies then
            for _, sky in ipairs(savedSkies) do sky.Parent = Lighting end
            savedSkies = nil
        end
        app.CurrentSky = nil
    end
    local function applySky(index)
        local entry = app.Skies[index]
        if not entry then return end
        if not savedSkies then
            savedSkies = {}
            for _, child in ipairs(Lighting:GetChildren()) do
                if child:IsA("Sky") then savedSkies[#savedSkies + 1] = child; child.Parent = nil end
            end
        end
        if testSky then testSky:Destroy() end
        local sky = Instance.new("Sky")
        sky.Name = "SharkTestSky"
        local ok, err = pcall(function()
            for _, face in ipairs(Faces) do
                sky[face] = entry.Ids and entry.Ids[face] or getcustomasset(entry.Local[face])
            end
        end)
        if not ok then sky:Destroy(); notify("Sky failed: " .. tostring(err), true); return end
        sky.Parent = Lighting
        testSky, app.SkyIndex, app.CurrentSky = sky, index, entry.Name
        if app.SkyLabel then app.SkyLabel:SetText(("Sky %d/%d: %s"):format(index, #app.Skies, entry.Name)) end
    end

    -- ==================== SOUNDS ====================
    -- Kind comes from the top folder (HitSounds / KillSounds). A folder may hold audio files and/or JSON lists
    -- [{name, id}] of Roblox sound ids (e.g. HitSounds/Penablox Hit Sounds.json, the game's own hit sounds).
    -- Names drop the extension; "Brand - Name" is the same sound as "Name", so only one is kept.
    local seenSounds = {}
    local function addSound(kind, title, path, id)
        local key = kind .. ":" .. title:lower():gsub("^.- %- ", "")
        if seenSounds[key] then return end
        seenSounds[key] = true
        app.Sounds[#app.Sounds + 1] = {Name = kind .. ": " .. title, Title = title, Kind = kind, Path = path, Id = id,
            Order = #app.Sounds + 1}
    end
    local function scanSounds(folder, kind)
        if not isfolder(folder) then return end
        for _, path in ipairs(listfiles(folder)) do
            path = clean(path)
            local name = baseName(path)
            local lower = name:lower()
            if isfolder(path) then
                scanSounds(path, kind or (lower:find("kill") and "Kill" or "Hit"))
            elseif lower:match("%.json$") then
                local ok, list = pcall(Http.JSONDecode, Http, readfile(path))
                if ok and type(list) == "table" then
                    for _, item in ipairs(list) do
                        if type(item) == "table" and item.name and item.id then addSound(kind or "Hit", item.name, nil, item.id) end
                    end
                end
            elseif lower:match("%.wav$") or lower:match("%.mp3$") or lower:match("%.ogg$") then
                addSound(kind or "Hit", (name:gsub("%.%w+$", "")), path, nil)
            end
        end
    end
    if not Context.SkyOnly then scanSounds(root .. "/Sounds", nil)end
    -- HitsAsKills (alias OnlyListSounds): every hit sound (id lists and files) doubles as the kill list.
    Context.HitsAsKills = Context.HitsAsKills or Context.OnlyListSounds
    if Context.HitsAsKills then
        local hits = {}
        for _, entry in ipairs(app.Sounds) do if entry.Kind == "Hit" then hits[#hits + 1] = entry end end
        table.clear(app.Sounds)
        for _, kind in ipairs({"Hit", "Kill"}) do
            for _, entry in ipairs(hits) do
                app.Sounds[#app.Sounds + 1] = {Name = kind .. ": " .. entry.Title, Title = entry.Title, Kind = kind,
                    Id = entry.Id, Path = entry.Path, Order = entry.Order}
            end
        end
    end
    -- Id lists keep their own order (first), local files are sorted by name.
    table.sort(app.Sounds, function(a, b)
        if a.Kind ~= b.Kind then return a.Kind == "Hit" end
        if (a.Id ~= nil) ~= (b.Id ~= nil) then return a.Id ~= nil end
        if a.Id then return a.Order < b.Order end
        return a.Name < b.Name
    end)
    app.HitSounds, app.KillSounds = {}, {}
    for _, entry in ipairs(app.Sounds) do
        local list = entry.Kind == "Kill" and app.KillSounds or app.HitSounds
        list[#list + 1] = entry
    end
    -- With one list for both, the player shows each sound once.
    if Context.HitsAsKills then app.Sounds = app.HitSounds end
    local player
    if not Context.SkyOnly then
        player=Instance.new("Sound")
        player.Name,player.Volume="SharkSoundTest",1.5
        player.Parent=SoundService
    end
    app.Player = player
    local assets = {}
    local function playSound(index)
        if not player then return end
        local entry = app.Sounds[index]
        if not entry then return end
        local ok, id = pcall(function()
            if entry.Id then return entry.Id end
            assets[entry.Path] = assets[entry.Path] or getcustomasset(entry.Path)
            return assets[entry.Path]
        end)
        if not ok then notify("Sound failed: " .. tostring(id), true); return end
        player:Stop()
        player.SoundId = id
        player.TimePosition = 0
        player:Play()
        app.SoundIndex, app.CurrentSound = index, entry.Name
        if app.SoundLabel then app.SoundLabel:SetText(("Sound %d/%d: %s"):format(index, #app.Sounds, entry.Name)) end
    end

    -- ==================== MENU ====================
    local function names(list) local out = {} for i, e in ipairs(list) do out[i] = e.Name end return out end
    local function find(list, name) for i, e in ipairs(list) do if e.Name == name then return i end end end
    if Context.SkyPage and #app.Skies > 0 then
        local section = Context.SkyPage:Section({Name = ("Skybox test (%d)"):format(#app.Skies), Side = 1})
        local selected = 1
        section:Dropdown({Name = "Sky", Flag = "SkySounds_Sky", Items = names(app.Skies), Default = app.Skies[1].Name,
            Callback = function(v) selected = find(app.Skies, v) or selected end})
        section:Button():Add("Apply", function() applySky(selected) end)
        local nav = section:Button()
        nav:Add("< Previous", function() applySky(((app.SkyIndex or 1) - 2) % #app.Skies + 1) end)
        nav:Add("Next >", function() applySky((app.SkyIndex or 0) % #app.Skies + 1) end)
        section:Button():Add("Restore original", function()
            restoreSky()
            if app.SkyLabel then app.SkyLabel:SetText("Original sky") end
        end)
        app.SkyLabel = section:Label({Name = "Original sky"})
    end
    if Context.SoundPage and #app.Sounds > 0 then
        local section = Context.SoundPage:Section({Name = ("Sound test (%d)"):format(#app.Sounds), Side = 1})
        local selected = 1
        section:Dropdown({Name = "Sound", Flag = "SkySounds_Sound", Items = names(app.Sounds), Default = app.Sounds[1].Name,
            Callback = function(v) selected = find(app.Sounds, v) or selected end})
        section:Slider({Name = "Volume", Flag = "SkySounds_SoundVolume", Min = 0, Max = 300, Default = 150, Decimals = 1,
            Suffix = "%", Callback = function(v) player.Volume = v / 100 end})
        section:Button():Add("Play", function() playSound(selected) end)
        local nav = section:Button()
        nav:Add("< Previous", function() playSound(((app.SoundIndex or 1) - 2) % #app.Sounds + 1) end)
        nav:Add("Next >", function() playSound((app.SoundIndex or 0) % #app.Sounds + 1) end)
        section:Button():Add("Stop", function() player:Stop() end)
        app.SoundLabel = section:Label({Name = "Nothing played yet"})
    end

    app.ApplySky, app.RestoreSky, app.PlaySound = applySky, restoreSky, playSound
    function app:Destroy()
        restoreSky()
        if player then player:Destroy()end
    end
    return app
end

end)()

local API = {Name = "Universal Sky & Sounds", Version = "1.0.0", Create = Create}
function API.AttachCloude(context)
    local app = Create(context)
    local Library = context.Library
    if not context.Managed and Library and Library.Exit then
        local Exit = Library.Exit
        Library.Exit = function(Self) app:Destroy(); return Exit(Self) end
    end
    return app
end
API.new = API.AttachCloude
return API
end)()
-- World tab: lighting on the World subpage, weather and skyboxes on their own subpages.
-- Each block hooks Library.Exit itself (not Managed), so the menu needs no extra cleanup.
local function AttachWorld(Context)
    local function page(name) return Context.WorldPage and Context.WorldPage:SubPage({Name = name}) or Context.Page end
    local world = {Alive = true, Errors = 0, Settings = {}}
    world.Lighting = UniversalLighting.AttachCloude({Library = Context.Library, Page = Context.Page})
    world.Weather = UniversalWeather.AttachCloude({Library = Context.Library, Page = page("Weather")})
    world.Sky = UniversalSkySounds.AttachCloude({Library = Context.Library, SkyPage = page("Skybox"), SkyOnly = true})
    function world:Destroy()
        if not self.Alive then return end
        self.Alive = false
        for _, key in ipairs({"Sky", "Weather", "Lighting"}) do
            local block = self[key]
            if block and block.Destroy then pcall(block.Destroy, block) end
        end
    end
    return world
end

-- Clear crosshair uses the camera's existing native scope property ownership.
local function AttachClearCrosshair(Context)
    local Camera=assert(Context.Camera,"Camera controller unavailable")
    assert(Camera.Adapter and Camera.Adapter.SetScopeSettings,"Native scope controller unavailable")
    local C={Alive=true,Settings={Enabled=Camera.Settings.ScopeNoBlack==true}}
    function C:Set(value)
        if not self.Alive then return end
        Camera:Set("ScopeNoBlack",value==true)
        self.Settings.Enabled=Camera.Settings.ScopeNoBlack==true
    end
    local section=Context.Page:Section({Name="Clear crosshair",Side=2})
    C.Control=section:Toggle({Name="Enabled",Flag="Camera_ScopeNoBlack",Default=C.Settings.Enabled,
        Tooltip="Removes the black sniper scope mask while preserving the original scope lines.",
        Callback=function(value)C:Set(value)end})
    function C:Destroy()
        if not self.Alive then return end
        self:Set(false)
        self.Alive=false
    end
    local Exit=Context.Library.Exit
    Context.Library.Exit=function(Self) C:Destroy();return Exit(Self) end
    return C
end

-- Custom kill sound. The supplied MP3 is downloaded from the user asset repository and cached locally.
local function AttachKillSound(Context)
    local Players=game:GetService("Players")
    local SoundService=game:GetService("SoundService")
    local player=Players.LocalPlayer
    local gui=player:WaitForChild("PlayerGui")
    local K={Enabled=false,Volume=1,Alive=true,Rows={},Connections={},FeedConnections={}}
    local sound=Instance.new("Sound")
    sound.Name="MomentumCustomKillSound"
    sound.Volume=K.Volume
    sound.Parent=SoundService
    local function resolve()
        if sound.SoundId~="" then return true end
        local asset=ResolveHostedAsset("hitsound.mp3")
        if asset=="" then return false end
        sound.SoundId=asset
        return true
    end
    local function play()
        if not K.Alive or not resolve() then return end
        sound:Stop()
        sound.TimePosition=0
        sound.Volume=K.Volume
        sound:Play()
    end
    -- Suppress only identified local kill-feedback audio. Both legacy Sounds and
    -- pooled AudioPlayers may be used by the game. Preserve the game's own volume.
    -- Verified in the local kill observer: both are attacker-only death feedback.
    local nativeIds={
        ["133162529686384"]=true,
        ["74828886573145"]=true,
    }
    local nativeTracks={}
    local nativeOverrides=CreateOverrides()
    local function assetKey(value)
        local text=tostring(value or "")
        return text:match("^rbxassetid://(%d+)$") or text:match("[?&]id=(%d+)") or text
    end
    local function soundProperty(node)
        if node:IsA("Sound") then return "SoundId" end
        if node:IsA("AudioPlayer") then return "Asset" end
    end
    local function isNamedKillCue(node)
        if not node:IsA("Sound") or not node.Parent then return false end
        local name=node.Name:lower()
        local parent=node.Parent.Name:lower()
        -- Covers the confirmed DeathBodyArmor attacker feedback and other
        -- death-only variants without suppressing ordinary hit feedback.
        return (name=="attackerfeedback" or name=="attackerfeedbackflesh")
            and parent:sub(1,5)=="death"
            and node:IsDescendantOf(workspace.CurrentCamera or workspace)
    end
    local function restoreNative(node)
        nativeOverrides:Release(node,"Volume")
    end
    local function updateNative(node)
        local property=soundProperty(node)
        if not property or node==sound or not node.Parent then return end
        local id=assetKey(node[property])
        if isNamedKillCue(node) and id~="" and id~=assetKey(sound.SoundId) then nativeIds[id]=true end
        if id~="" and nativeIds[id] and isNamedKillCue(node) and id~=assetKey(sound.SoundId) then
            nativeOverrides:Set(node,"Volume",0)
        else
            restoreNative(node)
        end
    end
    local function trackNative(node)
        if nativeTracks[node] or node==sound then return end
        local property=soundProperty(node)
        if not property then return end
        nativeTracks[node]={
            node:GetPropertyChangedSignal(property):Connect(function()updateNative(node)end),
            node:GetPropertyChangedSignal("Name"):Connect(function()updateNative(node)end),
            node.Destroying:Connect(function()
                local connections=nativeTracks[node]
                nativeTracks[node]=nil
                for _,connection in ipairs(connections or {}) do connection:Disconnect() end
                nativeOverrides:Forget(node)
            end)
        }
        updateNative(node)
    end
    local function startNative()
        local descendants=game:GetDescendants()
        -- Discover explicitly named assets before tracking pooled audio instances.
        for _,node in ipairs(descendants) do
            local property=soundProperty(node)
            if property and node~=sound and isNamedKillCue(node) then
                local id=assetKey(node[property])
                if id~="" then nativeIds[id]=true end
            end
        end
        for _,node in ipairs(descendants) do trackNative(node) end
        table.insert(K.Connections,game.DescendantAdded:Connect(trackNative))
    end
    local function stopNative()
        for _,connections in pairs(nativeTracks) do
            for _,connection in ipairs(connections) do connection:Disconnect() end
        end
        table.clear(nativeTracks)
        nativeOverrides:ReleaseAll()
    end
    local function plain(text)
        return tostring(text or ""):gsub("<[^>]+>",""):match("^%s*(.-)%s*$")
    end
    local function isSelf(name)
        if name==player.Name then return true end
        if name~=player.DisplayName then return false end
        for _,other in ipairs(Players:GetPlayers()) do
            if other~=player and other.DisplayName==name then return false end
        end
        return true
    end
    local function visible(row)
        local node=row
        while node and node~=gui do
            if node:IsA("GuiObject") and not node.Visible then return false end
            if node:IsA("ScreenGui") and not node.Enabled then return false end
            node=node.Parent
        end
        return node==gui
    end
    local function rowFor(node)
        while node and node~=gui do
            if node.Name:lower()=="killframe" and node:IsA("GuiObject") then return node end
            node=node.Parent
        end
    end
    local function inspect(row,record,baseline)
        if not K.Alive or not row:IsDescendantOf(gui) then return end
        local killer=row:FindFirstChild("Killer",true)
        local victim=row:FindFirstChild("Victim",true)
        if not killer or not victim or not (killer:IsA("TextLabel") or killer:IsA("TextButton")) or not (victim:IsA("TextLabel") or victim:IsA("TextButton")) then return end
        local killerText,victimText=plain(killer.Text),plain(victim.Text)
        if killerText=="" or victimText=="" then return end
        local signature=killerText.."|"..victimText
        if baseline then record.Signature=signature;return end
        if not visible(row) then return end
        if record.Signature==signature then return end
        record.Signature=signature
        -- The primary killer is shown first when an assister is present.
        local primary=plain(killerText:match("^(.-)%s+%+") or killerText)
        if isSelf(primary) and not isSelf(victimText) then
            if K.Enabled then play()end
            if K.OnKill then
                local headshot=row:FindFirstChild("Headshot",true)
                K.OnKill(victimText,headshot and headshot:IsA("GuiObject")and visible(headshot)or false)
            end
        end
    end
    local function release(row)
        local record=K.Rows[row]
        if not record then return end
        K.Rows[row]=nil
        for _,connection in ipairs(record.Connections) do connection:Disconnect() end
    end
    local function watch(row,baseline)
        if K.Rows[row] then return end
        local record={Connections={},Pending=false,Watched={}}
        K.Rows[row]=record
        local function queue()
            if record.Pending then return end
            record.Pending=true
            task.delay(.12,function()
                record.Pending=false
                if K.Rows[row]==record then inspect(row,record,false) end
            end)
        end
        local function watchLabel(node)
            if record.Watched[node] then return end
            if (node:IsA("TextLabel") or node:IsA("TextButton")) and (node.Name=="Killer" or node.Name=="Victim") then
                record.Watched[node]=true
                table.insert(record.Connections,node:GetPropertyChangedSignal("Text"):Connect(queue))
            end
        end
        for _,node in ipairs(row:GetDescendants()) do watchLabel(node) end
        table.insert(record.Connections,row.DescendantAdded:Connect(function(node)watchLabel(node);queue()end))
        table.insert(record.Connections,row:GetPropertyChangedSignal("Visible"):Connect(queue))
        table.insert(record.Connections,row.AncestryChanged:Connect(function()
            if not row:IsDescendantOf(gui) then release(row) end
        end))
        table.insert(record.Connections,row.Destroying:Connect(function()release(row)end))
        if baseline then inspect(row,record,true) else queue() end
    end
    local function syncFeed()
        local needed=K.Alive and (K.Enabled or K.OnKill~=nil)
        if needed and #K.FeedConnections==0 then
            for _,node in ipairs(gui:GetDescendants()) do
                local row=rowFor(node)
                if row then watch(row,true) end
            end
            table.insert(K.FeedConnections,gui.DescendantAdded:Connect(function(node)
                local row=rowFor(node)
                if row then watch(row,false) end
            end))
        elseif not needed then
            for _,connection in ipairs(K.FeedConnections)do connection:Disconnect()end
            table.clear(K.FeedConnections)
            for row in pairs(K.Rows) do release(row) end
        end
    end
    function K:SetKillListener(callback)
        self.OnKill=callback
        syncFeed()
    end
    local function start()
        startNative()
        syncFeed()
    end
    local function stop()
        for _,connection in ipairs(K.Connections) do connection:Disconnect() end
        table.clear(K.Connections)
        stopNative()
        sound:Stop()
        syncFeed()
    end
    local section=Context.Page:Section({Name="Kill sound",Side=2})
    section:Toggle({Name="Custom kill sound",Flag="KillSound_Enabled",Default=false,
        Callback=function(value)
            if K.Enabled==value then return end
            K.Enabled=value
            if value then
                if resolve() then start() else K.Enabled=false end
            else stop() end
        end})
    section:Slider({Name="Volume",Flag="KillSound_Volume",Min=0,Max=200,Default=100,Decimals=5,Suffix="%",
        Callback=function(value)K.Volume=value/100;sound.Volume=K.Volume end})
    section:Button({Name="Preview",Callback=play})
    function K:Destroy()
        if not self.Alive then return end
        self.Alive=false;self.Enabled=false;self.OnKill=nil
        stop();nativeOverrides:Destroy();sound:Destroy()
    end
    local exit=Context.Library.Exit
    Context.Library.Exit=function(self,...)K:Destroy();return exit(self,...)end
    return K
end

-- Visual hit and kill notifications. The kill feed is shared with the existing sound module.
local function AttachHitNotifications(Context)
    local Players=game:GetService("Players")
    local Http=game:GetService("HttpService")
    local Tween=game:GetService("TweenService")
    local source=assert(Context.KillSound,"Kill feed unavailable")
    local N={Alive=true,Settings={Hits=false,Kills=false,Duration=3,Height=76},Rows={},Errors=0}
    local signal=Instance.new("BindableEvent")
    local token=Http:GenerateGUID(false)
    local state,active
    local holder=Instance.new("Frame")
    holder.Name="MomentumHitNotifications"
    holder.AnchorPoint=Vector2.new(.5,0)
    holder.Position=UDim2.new(.5,0,.5,N.Settings.Height)
    holder.Size=UDim2.new(.9,0,0,160)
    holder.BackgroundTransparency=1
    holder.Parent=Context.Library.Holder.Instance
    local layout=Instance.new("UIListLayout")
    layout.HorizontalAlignment=Enum.HorizontalAlignment.Center
    layout.SortOrder=Enum.SortOrder.LayoutOrder
    layout.Padding=UDim.new(0,5)
    layout.Parent=holder
    local serial=0
    local function remove(row)
        local index=table.find(N.Rows,row)
        if index then table.remove(N.Rows,index)end
        row:Destroy()
    end
    local function show(message,isKill)
        if not N.Alive then return end
        serial+=1
        local row=Instance.new("TextLabel")
        row.Name=isKill and "Kill" or "Hit"
        row.LayoutOrder=serial
        row.Size=UDim2.new(1,0,0,22)
        row.BackgroundTransparency=1
        local prefix,rest=message:match("^(%S+)(.*)$")
        rest=rest:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;")
        row.RichText=true
        row.Text=string.format('<font color="#FF5959">%s</font>%s',prefix,rest)
        row.TextColor3=Color3.new(1,1,1)
        row.TextTransparency=1
        row.TextStrokeColor3=Color3.new(0,0,0)
        row.TextStrokeTransparency=1
        row.TextSize=15
        row.FontFace=Context.Library.Font
        row.TextTruncate=Enum.TextTruncate.AtEnd
        row.ZIndex=20
        row.Parent=holder
        table.insert(N.Rows,row)
        while #N.Rows>5 do remove(N.Rows[1])end
        local fadeIn=Tween:Create(row,TweenInfo.new(.2,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),
            {TextTransparency=0,TextStrokeTransparency=.4})
        fadeIn:Play()
        task.delay(.2+N.Settings.Duration,function()
            if not N.Alive or not row.Parent then return end
            local fade=Tween:Create(row,TweenInfo.new(.25),{TextTransparency=1,TextStrokeTransparency=1})
            fade:Play()
            task.delay(.28,function()if row.Parent then remove(row)end end)
        end)
    end
    local function username(value)
        if type(value)~="string" or value=="" then return "" end
        for _,p in ipairs(Players:GetPlayers())do
            if p.Name==value then return "@"..p.Name end
        end
        local match
        for _,p in ipairs(Players:GetPlayers())do
            if p.DisplayName==value then
                if match then return "@"..value end
                match=p
            end
        end
        return "@"..(match and match.Name or value)
    end
    local function kill(victim,headshot)
        if N.Settings.Kills then show("Killed "..username(victim)..(headshot and " with a headshot"or ""),true)end
    end
    local bridge=[==[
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
    local previous=env.MomentumHitNotificationBridge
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
        if env.MomentumHitNotificationBridge==record then env.MomentumHitNotificationBridge=nil end
    end
    env.MomentumHitNotificationBridge=record
end)
signal:Fire(token,"Status",ok and "PredictHit observer attached"or tostring(err))
]==]
    local connection=signal.Event:Connect(function(id,kind,data)
        if not N.Alive or id~=token or not(N.Settings.Hits or N.OnHit)then return end
        if kind=="Status"then N.Status=tostring(data);Log("Hit observer: "..N.Status);return end
        if kind=="Hit"and type(data)=="table"then
            if N.OnHit then N.OnHit(data)end
            if N.Settings.Hits and type(data.Name)=="string"and type(data.Damage)=="number"then
                local damage=string.format("%.1f",data.Damage):gsub("%.0$","")
                show("Hit "..username(data.Name)..(data.Part and " in the "..data.Part or "").." causing "..(data.Predicted and "~"or "")..damage.." damage",false)
            end
        end
    end)
    local function stopHits()
        if state and active then
            pcall(state.Execute,state,string.format("local b=getgenv().MomentumHitNotificationBridge if b and b.Token==%q then b.Stop()end",token))
        end
        active=false;state=nil
    end
    local function startHits()
        if active then return end
        local ok,err=pcall(function()
            local handler=assert(game:GetService("ReplicatedStorage"):FindFirstChild("Handler"),"Handler unavailable")
            assert(type(getluastate)=="function","Actor state unavailable")
            state=assert(getluastate(handler),"Actor state unavailable")
            state:Execute(bridge,signal,token)
            active=true
        end)
        if not ok then N.Errors+=1;N.Status=tostring(err);Log("Hit notifications: "..N.Status)end
    end
    local function syncHits()
        if N.Alive and(N.Settings.Hits or N.OnHit)then startHits()else stopHits()end
    end
    function N:SetHitListener(callback)
        self.OnHit=callback;syncHits()
    end
    local section=Context.Page:Section({Name="Hit / kill notifications",Side=2})
    section:Toggle({Name="Hit notifications",Flag="HitNotifications_Hits",Default=false,Callback=function(value)
        N.Settings.Hits=value==true
        syncHits()
    end})
    section:Toggle({Name="Kill notifications",Flag="HitNotifications_Kills",Default=false,Callback=function(value)
        N.Settings.Kills=value==true
        source:SetKillListener(value and kill or nil)
    end})
    section:Slider({Name="Duration",Flag="HitNotifications_Duration",Default=3,Min=1,Max=8,Decimals=.5,Suffix=" s",Callback=function(value)N.Settings.Duration=value end})
    section:Slider({Name="Height",Flag="HitNotifications_Height",Default=N.Settings.Height,Min=-1000,Max=1000,Decimals=1,Suffix=" px",
        Callback=function(value)
            N.Settings.Height=value
            holder.Position=UDim2.new(.5,0,.5,value)
        end})
    section:Button({Name="Preview",Callback=function()show("Hit @ExamplePlayer in the head causing 83 damage",false);show("Killed @ExamplePlayer with a headshot",true)end})
    function N:Destroy()
        if not self.Alive then return end
        self.Alive=false;self.OnHit=nil;source:SetKillListener(nil);stopHits();connection:Disconnect();signal:Destroy();holder:Destroy()
    end
    local Exit=Context.Library.Exit
    Context.Library.Exit=function(Self)N:Destroy();return Exit(Self)end
    return N
end

-- World-space hitmarkers projected onto the HUD from the observed bullet impact position.
local function AttachHitmarker(Context)
    local Run=game:GetService("RunService")
    local Http=game:GetService("HttpService")
    local source=assert(Context.HitNotifications,"Native hit observer unavailable")
    local H={Alive=true,Settings={Enabled=false,Duration=.65,Size=48,Color=Color3.new(1,1,1)},Rows={}}
    local holder=Instance.new("Frame")
    holder.Name="MomentumHitmarkers"
    holder.Size=UDim2.fromScale(1,1)
    holder.BackgroundTransparency=1
    holder.Active=false
    holder.Parent=Context.Library.Holder.Instance
    local asset=""
    local binding="MomentumHitmarkers_"..Http:GenerateGUID(false)
    local function resolve()
        if asset==""then asset=ResolveHostedAsset("hitmarker.png")end
        return asset~=""
    end
    local function remove(index)
        local row=table.remove(H.Rows,index)
        if row then row.Image:Destroy()end
    end
    local function unbind()
        if H.Bound then Run:UnbindFromRenderStep(binding);H.Bound=false end
    end
    local function clear()
        for i=#H.Rows,1,-1 do remove(i)end
        unbind()
    end
    local function position(row,camera)
        if not camera then row.Image.Visible=false;return end
        local point,visible=camera:WorldToViewportPoint(row.Position)
        row.Image.Visible=visible and point.Z>0
        if row.Image.Visible then row.Image.Position=UDim2.fromOffset(point.X,point.Y)end
    end
    local function step()
        local camera=workspace.CurrentCamera
        local now=os.clock()
        for i=#H.Rows,1,-1 do
            local row=H.Rows[i]
            local progress=(now-row.Started)/row.Duration
            if progress>=1 then remove(i)
            else
                row.Image.Size=UDim2.fromOffset(H.Settings.Size,H.Settings.Size)
                row.Image.ImageColor3=H.Settings.Color
                row.Image.ImageTransparency=math.clamp((progress-.65)/.35,0,1)
                position(row,camera)
            end
        end
        if #H.Rows==0 then unbind()end
    end
    local function show(point,preview)
        if not H.Alive or not(H.Settings.Enabled or preview)or typeof(point)~="Vector3"or point.X~=point.X or point.Y~=point.Y or point.Z~=point.Z then return end
        if not resolve()then return end
        if not H.Alive or not(H.Settings.Enabled or preview)then return end
        while #H.Rows>=40 do remove(1)end
        local image=Instance.new("ImageLabel")
        image.Name="Hitmarker"
        image.BackgroundTransparency=1
        image.AnchorPoint=Vector2.new(.5,.5)
        image.Size=UDim2.fromOffset(H.Settings.Size,H.Settings.Size)
        image.Image,image.ImageColor3,image.ImageTransparency=asset,H.Settings.Color,0
        image.ScaleType=Enum.ScaleType.Fit
        image.Visible=false;image.ZIndex=24
        image.Parent=holder
        local row={Image=image,Position=point,Started=os.clock(),Duration=H.Settings.Duration}
        H.Rows[#H.Rows+1]=row
        position(row,workspace.CurrentCamera)
        if not H.Bound then Run:BindToRenderStep(binding,1000020,step);H.Bound=true end
    end
    local function hit(data)
        if H.Settings.Enabled and data.DamageType=="Bullet"then show(data.Position,false)end
    end
    local section=Context.Page:Section({Name="Hitmarker",Side=2})
    local toggle=section:Toggle({Name="Enabled",Flag="Hitmarker_Enabled",Default=false,Callback=function(value)
        H.Settings.Enabled=value==true
        if H.Settings.Enabled then
            if resolve()and H.Settings.Enabled then source:SetHitListener(hit)end
        else source:SetHitListener(nil);clear()end
    end})
    toggle:Colorpicker({Flag="Hitmarker_Color",Default=H.Settings.Color,Callback=function(value)H.Settings.Color=value end})
    section:Slider({Name="Duration",Flag="Hitmarker_Duration",Default=.65,Min=.1,Max=3,Decimals=.05,Suffix=" s",Callback=function(value)H.Settings.Duration=value end})
    section:Slider({Name="Size",Flag="Hitmarker_Size",Default=48,Min=12,Max=128,Decimals=1,Suffix=" px",Callback=function(value)H.Settings.Size=value end})
    section:Button({Name="Preview",Callback=function()
        local camera=workspace.CurrentCamera
        if camera then show(camera.CFrame.Position+camera.CFrame.LookVector*12,true)end
    end})
    function H:Destroy()
        if not self.Alive then return end
        self.Alive=false;self.Settings.Enabled=false;source:SetHitListener(nil);clear();holder:Destroy()
    end
    local Exit=Context.Library.Exit
    Context.Library.Exit=function(Self)H:Destroy();return Exit(Self)end
    return H
end

-- Local bullet tracer presentation using observed native cosmetic calls.
local function AttachBulletTracers(Context)
    local Http=game:GetService("HttpService")
    local Run=game:GetService("RunService")
    local T={Alive=true,Settings={Enabled=false,Color=Color3.fromRGB(105,190,255),Duration=.8,Thickness=2},Rows={}}
    local holder=Instance.new("Folder")
    holder.Name="MomentumBulletTracers"
    holder.Parent=Context.Library.Holder.Instance
    local terrain=workspace.Terrain
    local signal=Instance.new("BindableEvent")
    local token=Http:GenerateGUID(false)
    local state,active,frame,recoilRequested
    local env=getgenv()
    local moveMouse=env.mousemoverel or mousemoverel
    T.HasMouse=type(moveMouse)=="function"
    local UIS=game:GetService("UserInputService")
    local mouseFrame
    local movements={}
    local aimMovementDuration,recoilMovementDuration=.028,.012
    local function stopMouseFrame()
        if mouseFrame then mouseFrame:Disconnect();mouseFrame=nil end
    end
    function T:CancelMouse(owner)
        if owner then
            for index=#movements,1,-1 do
                if movements[index].Owner==owner then table.remove(movements,index)end
            end
        else
            table.clear(movements)
        end
        if #movements==0 then stopMouseFrame()end
    end
    local function moveFrame()
        if not T.Alive or Context.Window.IsOpen or UIS:GetFocusedTextBox()then
            T:CancelMouse()
            return
        end
        local now=os.clock()
        local x,y=0,0
        for index=#movements,1,-1 do
            local movement=movements[index]
            local progress=math.clamp((now-movement.Started)/movement.Duration,0,1)
            local eased=progress*progress*(3-2*progress)
            local nextX=math.round(movement.X*eased)
            local nextY=math.round(movement.Y*eased)
            -- Send only the difference from the previous frame. At completion
            -- the cumulative movement is exactly the original integer request.
            x+=nextX-movement.SentX
            y+=nextY-movement.SentY
            movement.SentX,movement.SentY=nextX,nextY
            if progress>=1 then table.remove(movements,index)end
        end
        if #movements==0 then stopMouseFrame()end
        if x==0 and y==0 then return end
        local ok,err=pcall(moveMouse,x,y)
        if not ok then
            T:CancelMouse()
            if T.LastMouseError~=tostring(err)then
                T.LastMouseError=tostring(err)
                Log("Combat mouse movement failed: "..T.LastMouseError)
            end
        end
    end
    function T:QueueMouse(dx,dy,owner)
        if not self.Alive or not self.HasMouse then return false end
        if type(dx)~="number"or type(dy)~="number"or dx~=dx or dy~=dy
            or math.abs(dx)==math.huge or math.abs(dy)==math.huge then return false end
        dx,dy=math.round(dx),math.round(dy)
        if dx==0 and dy==0 then return true end
        local duration=owner=="Recoil"and recoilMovementDuration or aimMovementDuration
        movements[#movements+1]={X=dx,Y=dy,SentX=0,SentY=0,Started=os.clock(),Duration=duration,Owner=owner}
        if not mouseFrame then mouseFrame=Run.RenderStepped:Connect(moveFrame)end
        return true
    end
    local mouseFocusLost=UIS.WindowFocusReleased:Connect(function()T:CancelMouse()end)
    local function remove(index)
        local row=table.remove(T.Rows,index)
        if row then row.Line:Destroy()end
    end
    local function clear()
        for i=#T.Rows,1,-1 do remove(i)end
        if frame then frame:Disconnect();frame=nil end
    end
    local function show(origin,finish)
        if not T.Alive or not T.Settings.Enabled or typeof(origin)~="Vector3"or typeof(finish)~="Vector3"then return end
        local length=(finish-origin).Magnitude
        if length~=length or length<.01 or length>100000 then return end
        while #T.Rows>=80 do remove(1)end
        local line=Instance.new("LineHandleAdornment")
        line.Name="MomentumBulletTracer"
        line.Adornee,line.CFrame,line.Length=terrain,CFrame.lookAt(origin,finish),length
        line.Color3,line.Thickness,line.Transparency=T.Settings.Color,T.Settings.Thickness,0
        line.AlwaysOnTop=false
        line.Parent=holder
        T.Rows[#T.Rows+1]={Line=line,Started=os.clock(),Duration=T.Settings.Duration}
        if not frame then
            frame=Run.Heartbeat:Connect(function()
                local now=os.clock()
                for i=#T.Rows,1,-1 do
                    local row=T.Rows[i]
                    local progress=(now-row.Started)/row.Duration
                    if progress>=1 then remove(i)
                    else row.Line.Transparency=math.clamp((progress-.45)/.55,0,1)end
                end
                if #T.Rows==0 and frame then frame:Disconnect();frame=nil end
            end)
        end
    end
    local bridge=[==[
local signal,token,recoilEnabled=...
local env=getgenv()
local D={Alive=true,Token=token,Hooks={}}
local existing=env.KontraShotDetectorBridge
if existing and existing.Alive then signal:Fire(token,"Status","Stop the shot detector before enabling tracers");return end
local old=env.MomentumBulletTracerBridge
if old and old.Stop then old.Stop()end
local controller,shotCamera,characterController
local function currentWeapon()
    if not controller then return nil end
    local ok,weapon=pcall(controller.GetCurrentWeapon)
    return ok and weapon or nil
end
local input=game:GetService("UserInputService")
local recoilConnection,lastWeapon,lastMode,lastCharacter
local lastShotAt=-math.huge
local previousYaw,previousPitch,yawGain,pitchGain
local yawSamples,pitchSamples=0,0
local function resetRecoil()
    lastWeapon,lastMode,lastCharacter=nil,nil,nil
    lastShotAt=-math.huge
    previousYaw,previousPitch=nil,nil
    yawGain,pitchGain=nil,nil
    yawSamples,pitchSamples=0,0
end
local function recoilWeapon()
    local weapon=currentWeapon()
    local name=weapon and weapon.Name or "None"
    local mode=weapon and weapon.Mode==2 and 2 or 1
    local character=characterController and characterController.GetCharacter()
    if name~=lastWeapon or mode~=lastMode or character~=lastCharacter then
        lastWeapon,lastMode,lastCharacter=name,mode,character
        signal:Fire(token,"RecoilWeapon",name,mode)
    end
    return name,mode,character
end
local function updateGain(previous,count,angleDelta,mouseDelta)
    if math.abs(mouseDelta)<2 then return previous,count end
    -- Mouse delta and camera angles may be sampled on different frame phases.
    -- Calibrate magnitude only; screen mouse directions are fixed separately.
    local candidate=math.abs(angleDelta/mouseDelta)
    if candidate<.00005 or candidate>.06 then return previous,count end
    if previous and count>=5 and (candidate/previous<.4 or candidate/previous>2.5)then
        return previous,count
    end
    return previous and previous+(candidate-previous)*.25 or candidate,count+1
end
local function recoilSample()
    local name,mode,character=recoilWeapon()
    local simulation=character and character.Simulation
    local punch
    if simulation then
        punch=simulation._AimPunchAngle
        if typeof(punch)~="Vector3"then punch=simulation.AimPunchAngle end
    end
    if shotCamera then
        local ok,yaw,pitch=pcall(shotCamera.GetAngles)
        local mouseOK,mouse=pcall(input.GetMouseDelta,input)
        if ok and type(yaw)=="number"and type(pitch)=="number"then
            if mouseOK and typeof(mouse)=="Vector2"and previousYaw and previousPitch and os.clock()-lastShotAt>.35 then
                local yawDelta=math.atan2(math.sin(yaw-previousYaw),math.cos(yaw-previousYaw))
                yawGain,yawSamples=updateGain(yawGain,yawSamples,yawDelta,mouse.X)
                pitchGain,pitchSamples=updateGain(pitchGain,pitchSamples,pitch-previousPitch,mouse.Y)
            end
            previousYaw,previousPitch=yaw,pitch
        end
    end
    signal:Fire(token,"RecoilSample",name,mode,{
        Punch=typeof(punch)=="Vector3"and punch or nil,
        YawGain=yawSamples>=5 and yawGain or nil,
        PitchGain=pitchSamples>=5 and pitchGain or nil,
    })
end
function D.SetRecoilEnabled(value)
    value=value==true and D.Alive
    if value==D.RecoilEnabled then return end
    D.RecoilEnabled=value
    resetRecoil()
    if recoilConnection then recoilConnection:Disconnect();recoilConnection=nil end
    if not value then return end
    if not controller then signal:Fire(token,"Status","Recoil control: weapon controller unavailable")end

    local function step()
        local ok,err=pcall(recoilSample)
        if not ok and D.LastRecoilError~=tostring(err)then
            D.LastRecoilError=tostring(err)
            signal:Fire(token,"Status","Recoil sample failed: "..D.LastRecoilError)
        end
    end
    step()
    recoilConnection=game:GetService("RunService").Heartbeat:Connect(step)
end
local function localMuzzle(part)
    if typeof(part)~="Instance"then return false end
    local weapon=currentWeapon()
    local model=weapon and weapon.Viewmodel
    if typeof(model)=="Instance"and part:IsDescendantOf(model)then return true end
    local camera=workspace.CurrentCamera
    local viewmodel=camera and camera:FindFirstChild("Viewmodel")
    return viewmodel~=nil and part:IsDescendantOf(viewmodel)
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
        local shot=group();shot.Origin=origin
        if not shot.Fired then
            shot.Fired=true
            if D.RecoilEnabled then
                lastShotAt=os.clock()
                local ok,name,mode=pcall(recoilWeapon)
                if ok then pcall(signal.Fire,signal,token,"RecoilShot",name,mode)end
            end
            if shotCamera then
                local ok,pose=pcall(shotCamera.GetRigidCFrame)
                if ok and typeof(pose)=="CFrame"then pcall(signal.Fire,signal,token,"Shot",pose)end
            end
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
    D.SetRecoilEnabled(false);D.Alive=false;pending=nil
    for i=#D.Hooks,1,-1 do pcall(restorefunction,D.Hooks[i])end
    table.clear(D.Hooks)
    if env.MomentumBulletTracerBridge==D then env.MomentumBulletTracerBridge=nil end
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

        elseif type(object)=="table"and type(rawget(object,"GetCharacter"))=="function"and rawget(object,"OnPostCharacterSpawn")then
            characterController=object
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
    env.MomentumBulletTracerBridge=D
    if recoilEnabled then D.SetRecoilEnabled(true)end
end)
if not ok then D.Stop()end
signal:Fire(token,"Status",ok and (shotCamera and "Native tracer, local impact and muzzle observers attached"or "Muzzle observer attached, but local shot camera was not found")or tostring(err))
]==]
    local connection=signal.Event:Connect(function(id,kind,a,b,c)
        if id~=token or not T.Alive or not(T.Settings.Enabled or T.OnShot or T.OnRecoil)then return end
        if kind=="Status"then Log("Local shot observer: "..tostring(a))
        elseif kind=="Tracer"and T.Settings.Enabled then show(a,b)
        elseif kind=="Shot"and T.OnShot then
            local ok,err=xpcall(function()T.OnShot(a)end,debug.traceback)
            if not ok and T.LastShotError~=tostring(err)then
                T.LastShotError=tostring(err)
                Log("Local shot callback failed: "..T.LastShotError)
            end
        elseif (kind=="RecoilWeapon"or kind=="RecoilShot"or kind=="RecoilSample")and T.OnRecoil then
            local ok,err=xpcall(function()T.OnRecoil(kind,a,b,c)end,debug.traceback)
            if not ok and T.LastRecoilError~=tostring(err)then
                T.LastRecoilError=tostring(err)
                Log("Recoil control callback failed: "..T.LastRecoilError)
            end
        end
    end)
    local function stop()
        if active and state then pcall(state.Execute,state,string.format("local b=getgenv().MomentumBulletTracerBridge if b and b.Token==%q then b.Stop()end",token))end
        active=false;state=nil;recoilRequested=nil;clear()
    end
    local function start()
        if active then return end
        local ok,err=pcall(function()
            local handler=assert(game:GetService("ReplicatedStorage"):FindFirstChild("Handler"),"Handler unavailable")
            assert(type(getluastate)=="function","Actor state unavailable")
            state=assert(getluastate(handler),"Actor state unavailable")
            recoilRequested=T.OnRecoil~=nil
            state:Execute(bridge,signal,token,recoilRequested);active=true
        end)
        if not ok then Log("Bullet tracers: "..tostring(err))end
    end
    local function syncShots()
        if T.Alive and(T.Settings.Enabled or T.OnShot or T.OnRecoil)then
            start()
            local requested=T.OnRecoil~=nil
            if active and state and recoilRequested~=requested then
                local ok,err=pcall(state.Execute,state,string.format(
                    "local b=getgenv().MomentumBulletTracerBridge if b and b.Token==%q then b.SetRecoilEnabled(%s)end",token,tostring(requested)))
                if ok then recoilRequested=requested
                else Log("Recoil control observer: "..tostring(err))end
            end
        else stop()end
    end
    function T:SetShotListener(callback)
        self.OnShot=callback
        if not callback then self:CancelMouse("Aimbot")end
        syncShots()
    end
    function T:SetRecoilListener(callback)
        self.OnRecoil=callback
        if not callback then self:CancelMouse("Recoil")end
        syncShots()
    end
    local section=Context.Page:Section({Name="Bullet tracers",Side=2})
    local enabled=section:Toggle({Name="Enabled",Flag="BulletTracers_Enabled",Default=false,Callback=function(value)
        T.Settings.Enabled=value==true
        if not value then clear()end;syncShots()
    end})
    enabled:Colorpicker({Flag="BulletTracers_Color",Default=T.Settings.Color,Callback=function(value)T.Settings.Color=value end})
    section:Slider({Name="Duration",Flag="BulletTracers_Duration",Default=.8,Min=.1,Max=3,Decimals=.1,Suffix=" s",Callback=function(value)T.Settings.Duration=value end})
    section:Slider({Name="Thickness",Flag="BulletTracers_Thickness",Default=2,Min=1,Max=8,Decimals=1,Callback=function(value)T.Settings.Thickness=value end})
    function T:Destroy()
        if not self.Alive then return end
        self.Alive=false;self.Settings.Enabled=false;self.OnShot=nil;self.OnRecoil=nil
        self:CancelMouse()
        mouseFocusLost:Disconnect()
        stop();connection:Disconnect();signal:Destroy();holder:Destroy()
    end
    local Exit=Context.Library.Exit
    Context.Library.Exit=function(Self)T:Destroy();return Exit(Self)end
    return T
end

-- Small relative mouse correction after a local muzzle event.
local function AttachShotAimAssist(Context)
    local Players=game:GetService("Players")
    local UIS=game:GetService("UserInputService")
    local Run=game:GetService("RunService")
    local source=assert(Context.BulletTracers,"Local shot observer unavailable")
    local hasMouse=source.HasMouse
    local provider=Scene and Scene:Provider()or CreateStandardESPProvider()
    local A={Alive=true,Settings={Enabled=false,Strength=12,FOV=3,ShowFOV=false,TeamCheck=true}}
    local parts={"Head","Body","Left arm","Right arm","Left leg","Right leg"}
    local selectedParts={Body=true}
    local body={
        Head="Head",Torso="Body",UpperTorso="Body",LowerTorso="Body",
        ["Left Arm"]="Left arm",LeftUpperArm="Left arm",LeftLowerArm="Left arm",LeftHand="Left arm",
        ["Right Arm"]="Right arm",RightUpperArm="Right arm",RightLowerArm="Right arm",RightHand="Right arm",
        ["Left Leg"]="Left leg",LeftUpperLeg="Left leg",LeftLowerLeg="Left leg",LeftFoot="Left leg",
        ["Right Leg"]="Right leg",RightUpperLeg="Right leg",RightLowerLeg="Right leg",RightFoot="Right leg",
    }
    local circle=Instance.new("Frame")
    circle.Name="MomentumAimFOV"
    circle.AnchorPoint=Vector2.new(.5,.5)
    circle.Position=UDim2.fromScale(.5,.5)
    circle.BackgroundTransparency=1
    circle.BorderSizePixel=0
    circle.Active=false
    circle.Visible=false
    circle.Parent=Context.Library.Holder.Instance
    local corner=Instance.new("UICorner")
    corner.CornerRadius=UDim.new(.5,0)
    corner.Parent=circle
    local outline=Instance.new("UIStroke")
    outline.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
    outline.Color=Color3.new(1,1,1)
    outline.Thickness=1
    outline.Transparency=.15
    outline.Parent=circle
    local circleConnection
    local function focalLength(camera,referenceFOV)
        if not camera or camera.ViewportSize.Y<=0 then return nil end
        return camera.ViewportSize.Y/(2*math.tan(math.rad(referenceFOV or camera.FieldOfView)/2))
    end
    local function updateCircle()
        local focal=focalLength(workspace.CurrentCamera,90)
        circle.Visible=A.Alive and A.Settings.ShowFOV and focal~=nil
        if not circle.Visible then return end
        local diameter=2*focal*math.tan(math.rad(A.Settings.FOV))
        circle.Size=UDim2.fromOffset(diameter,diameter)
    end
    local function syncCircle()
        if A.Alive and A.Settings.ShowFOV then
            if not circleConnection then circleConnection=Run.RenderStepped:Connect(updateCircle)end
        elseif circleConnection then
            circleConnection:Disconnect()
            circleConnection=nil
        end
        updateCircle()
    end
    local function report(message)
        if A.LastModeError==message then return end
        A.LastModeError=message
        Log("Aimbot: "..message)
    end
    local function applyMouse(point,pose)
        if not hasMouse then return end
        local focal=focalLength(workspace.CurrentCamera)
        if not focal then return end
        local forward=pose.LookVector
        local delta=point-pose.Position
        if delta.Magnitude<.01 then return end
        local desired=delta.Unit
        local angle=math.acos(math.clamp(forward:Dot(desired),-1,1))
        if angle<.0001 or angle>math.rad(A.Settings.FOV)then return end
        local ratio=math.clamp(A.Settings.Strength/100,.01,.5)
        local adjusted=forward:Lerp(desired,ratio).Unit
        local direction=pose:VectorToObjectSpace(adjusted)
        if direction.Z>=-.0001 then return end
        local dx=math.round(direction.X/-direction.Z*focal)
        local dy=math.round(-direction.Y/-direction.Z*focal)
        if dx==0 and dy==0 then return end
        source:QueueMouse(dx,dy,"Aimbot")
    end
    local params=RaycastParams.new()
    params.IgnoreWater,params.RespectCanCollide=true,false
    local function visible(origin,point,model)
        local map=workspace:FindFirstChild("Map")
        local geometry=map and map:FindFirstChild("Geometry")
        if geometry then
            params.FilterType=Enum.RaycastFilterType.Include
            params.FilterDescendantsInstances={geometry}
        else
            params.FilterType=Enum.RaycastFilterType.Exclude
            local ignore={}
            if workspace.CurrentCamera then ignore[#ignore+1]=workspace.CurrentCamera end
            if Players.LocalPlayer.Character then ignore[#ignore+1]=Players.LocalPlayer.Character end
            params.FilterDescendantsInstances=ignore
        end
        local result=workspace:Raycast(origin,point-origin,params)
        return not result or result.Instance:IsDescendantOf(model)
    end
    local function shot(pose)
        if not A.Alive or not A.Settings.Enabled or typeof(pose)~="CFrame"or Context.Window.IsOpen or UIS:GetFocusedTextBox()then return end
        if not A.ObservedShot then
            A.ObservedShot=true
            Log("Aimbot received local shot")
        end
        local localTeam=provider:LocalTeam()
        local bestPoint,bestDot=nil,math.cos(math.rad(A.Settings.FOV))
        for _,target in pairs(provider:Read())do
            local model=target.Model
            if not model or not model.Parent or(target.Health and target.Health<=0)then continue end
            if A.Settings.TeamCheck and (localTeam==nil or target.Team==nil or target.Team==localTeam)then continue end
            for name,group in pairs(body)do
                if not selectedParts[group]then continue end
                local part=model:FindFirstChild(name,true)
                if not part or not part:IsA("BasePart")or not part.Parent or part.Transparency>=.999
                    or part.LocalTransparencyModifier>=.999 then continue end
                local point=part.Position
                local delta=point-pose.Position
                local distance=delta.Magnitude
                if distance<=.01 or distance>350 then continue end
                local dot=pose.LookVector:Dot(delta.Unit)
                if dot>bestDot and visible(pose.Position,point,model)then bestPoint,bestDot=point,dot end
            end
        end
        if bestPoint then applyMouse(bestPoint,pose)end
    end
    local section=Context.Page:Section({Name="Aimbot",Side=1})
    section:Toggle({Name="Enabled",Flag="ShotAimAssist_Enabled",Default=false,Callback=function(value)
        A.Settings.Enabled=value==true
        A.ObservedShot=false
        if A.Settings.Enabled then
            if not hasMouse then report("Mouse aim requires mousemoverel")
            else Log("Aimbot enabled; waiting for local shot observer")end
        end
        source:SetShotListener(A.Settings.Enabled and hasMouse and shot or nil)
    end})
    local targetDropdown=section:Dropdown({Name="Target parts",Flag="ShotAimAssist_TargetParts",Items=parts,Multi=true,Default={"Body"},
        Callback=function(value)
            if type(value)~="table"then return end
            table.clear(selectedParts)
            for _,group in ipairs(value)do selectedParts[group]=true end
        end})
    -- The library's multi-select setter accumulates old checkmarks on config loads.
    local setTargetParts=targetDropdown.Set
    function targetDropdown:Set(value)
        if type(value)~="table"then return end
        local valid={}
        for _,group in ipairs(value)do
            if table.find(parts,group)and not table.find(valid,group)then valid[#valid+1]=group end
        end
        for _,option in pairs(self.Options)do
            option.IsSelected=false
            option:ToggleState("Inactive")
        end
        return setTargetParts(self,valid)
    end
    section:Slider({Name="Strength",Flag="ShotAimAssist_Strength",Default=12,Min=1,Max=50,Decimals=1,Suffix="%",Callback=function(value)
        if type(value)=="number"then A.Settings.Strength=math.clamp(value,1,50)end
    end})
    section:Slider({Name="Field of view",Flag="ShotAimAssist_FOV",Default=3,Min=.5,Max=8,Decimals=.5,Suffix="°",Callback=function(value)A.Settings.FOV=value;updateCircle()end})
    section:Toggle({Name="Show FOV",Flag="ShotAimAssist_ShowFOV",Default=false,Callback=function(value)
        A.Settings.ShowFOV=value==true
        syncCircle()
    end})
    section:Toggle({Name="Team check",Flag="ShotAimAssist_TeamCheck",Default=true,Callback=function(value)A.Settings.TeamCheck=value==true end})
    function A:Destroy()
        if not self.Alive then return end
        self.Alive=false;self.Settings.Enabled=false
        source:SetShotListener(nil)
        syncCircle()
        circle:Destroy()
        if provider.Destroy then provider:Destroy()end
    end
    local Exit=Context.Library.Exit
    Context.Library.Exit=function(Self)A:Destroy();return Exit(Self)end
    return A
end

-- Mouse recoil compensation using cumulative native aim punch and exported pattern fallback.
local function AttachRecoilControl(Context)
    local UIS=game:GetService("UserInputService")
    local source=assert(Context.BulletTracers,"Local recoil observer unavailable")
    local R={Alive=true,Settings={Enabled=false,X=100,Y=100,MouseScale=100}}
    -- Angle (degrees), magnitude. Each row is one native recoil impulse.
    local patterns={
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
    local focused=true
    local latestPunch,basePunch,yawGain,pitchGain
    local lastShot,shotIndex,appliedX,appliedY=nil,0,0,0
    local fallbackX,fallbackY=0,0
    local debugShot,liveConfirmed=0,false
    -- Native simulation config: ballistic aim-punch scale 2 and a 64 Hz tick.
    local recoilScale,impulseToDegrees=2,2/64
    local function reset()
        source:CancelMouse("Recoil")
        lastShot,shotIndex,appliedX,appliedY=nil,0,0,0
        fallbackX,fallbackY,basePunch=0,0,nil
        debugShot,liveConfirmed=0,false
    end
    local function reportWeapon(name,mode)
        reset()
        latestPunch=nil
        R.Weapon,R.Mode=name,mode
        local pattern=patterns[name]and patterns[name][mode]
        Log(string.format("RCS weapon: %s | Mode: %s | %s",
            tostring(name),tostring(mode),pattern and (#pattern.." recoil entries")or "unsupported weapon"))
    end
    local function gains()
        local camera=workspace.CurrentCamera
        if not camera or camera.ViewportSize.Y<=0 then return nil end
        local focal=camera.ViewportSize.Y/(2*math.tan(math.rad(camera.FieldOfView)/2))
        return math.abs(yawGain or 1/focal),math.abs(pitchGain or yawGain or 1/focal)
    end
    local function moveTo(targetX,targetY)
        local nextX,nextY=math.round(targetX),math.round(targetY)
        local dx,dy=nextX-appliedX,nextY-appliedY
        if dx~=0 or dy~=0 then
            if source:QueueMouse(dx,dy,"Recoil")then appliedX,appliedY=nextX,nextY end
        end
        return dx,dy
    end
    local function debugCorrection(mode,method,dx,dy)
        if debugShot~=shotIndex and (shotIndex==1 or shotIndex%8==0)and (dx~=0 or dy~=0)then
            debugShot=shotIndex
            local xGain,yGain=gains()
            Log(string.format("RCS %s mode %d shot %d | %s | mouse X=%d Y=%d | total X=%d Y=%d | deg/pixel X=%.4f Y=%.4f | scale=%d%%",
                R.Weapon,mode,shotIndex,method,dx,dy,appliedX,appliedY,
                math.deg(xGain or 0),math.deg(yGain or 0),R.Settings.MouseScale))
        end
    end
    local function applyLive(mode,punch)
        if not basePunch then return false end
        local xGain,yGain=gains()
        if not xGain then return false end
        local delta=punch-basePunch
        if not liveConfirmed then
            -- Native ballistic punch pitch is positive for upward recoil.
            -- A negative opening delta is leftover recoil recovering.
            if delta.X<.01 then
                if punch.X<basePunch.X then
                    basePunch=punch
                end
                return false
            end
            liveConfirmed=true
            Log(string.format("RCS live aim-punch tracking confirmed | pitch %.4f yaw %.4f",delta.X,delta.Y))
        end
        local yaw=math.rad(delta.Y*recoilScale)
        local pitch=math.rad(math.max(0,delta.X)*recoilScale)
        local mouseScale=R.Settings.MouseScale/100
        -- Use fixed screen axes, even if an earlier burst is still recovering.
        fallbackX=yaw/xGain*(R.Settings.X/100)*mouseScale
        local measuredY=pitch/yGain*(R.Settings.Y/100)*mouseScale
        -- Keep the immediate shot prediction until the corresponding recoil
        -- reaches the rendered simulation sample. Then reconcile to live recoil.
        if lastShot and os.clock()-lastShot<.018 then
            fallbackY=math.max(fallbackY,measuredY)
        else
            fallbackY=measuredY
        end
        local dx,dy=moveTo(fallbackX,fallbackY)
        debugCorrection(mode,"live recoil",dx,dy)
        return true
    end
    local function observe(kind,name,mode,payload)
        if not R.Alive or not R.Settings.Enabled then return end
        if kind=="RecoilWeapon"then reportWeapon(name,mode);return end
        local pattern=patterns[name]and patterns[name][mode]
        if not pattern then reset();return end
        if R.Weapon~=name or R.Mode~=mode then reportWeapon(name,mode)end
        local now=os.clock()
        if kind=="RecoilSample"then
            if type(payload)~="table"then return end
            yawGain,pitchGain=payload.YawGain,payload.PitchGain
            latestPunch=typeof(payload.Punch)=="Vector3"and payload.Punch or nil
        end
        if not focused or Context.Window.IsOpen or UIS:GetFocusedTextBox()then reset();return end
        if kind=="RecoilSample"then
            if not lastShot then return end
            if now-lastShot>.22 then reset();return end
            local holding=UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
            if latestPunch and (holding or now-lastShot<=.16)then
                if not basePunch then basePunch=Vector3.zero end
                applyLive(mode,latestPunch)
            end
            return
        end
        if kind~="RecoilShot"then return end
        if not lastShot or now-lastShot>.35 then
            reset()
            basePunch=latestPunch
        end
        lastShot=now
        local point=pattern[shotIndex%#pattern+1]
        shotIndex+=1
        local xGain,yGain=gains()
        if not xGain then return end
        local angle=math.rad(point[1])
        local degrees=point[2]*impulseToDegrees
        local mouseScale=R.Settings.MouseScale/100
        fallbackX-=math.rad(math.sin(angle)*degrees)/xGain*(R.Settings.X/100)*mouseScale
        fallbackY+=math.rad(math.cos(angle)*degrees)/yGain*(R.Settings.Y/100)*mouseScale
        local dx,dy=moveTo(fallbackX,fallbackY)
        debugCorrection(mode,liveConfirmed and "pattern prediction + live"or "pattern fallback",dx,dy)
    end
    local focusLost=UIS.WindowFocusReleased:Connect(function()focused=false;reset()end)
    local focusGained=UIS.WindowFocused:Connect(function()focused=true;reset()end)
    local section=Context.Page:Section({Name="Recoil control",Side=2})
    section:Toggle({Name="Enabled",Flag="RecoilControl_Enabled",Default=false,Callback=function(value)
        R.Settings.Enabled=value==true
        reset()
        if R.Settings.Enabled and not source.HasMouse then
            Log("Recoil control requires mousemoverel")
        elseif R.Settings.Enabled then
            print("[Kontra RCS] Enabled; waiting for weapon detection")
        end
        source:SetRecoilListener(R.Settings.Enabled and source.HasMouse and observe or nil)
    end})
    section:Slider({Name="X",Flag="RecoilControl_X",Min=0,Max=100,Default=100,Decimals=1,Suffix="%",
        Callback=function(value)if type(value)=="number"then R.Settings.X=math.clamp(value,0,100)end end})
    section:Slider({Name="Y",Flag="RecoilControl_Y",Min=0,Max=100,Default=100,Decimals=1,Suffix="%",
        Callback=function(value)if type(value)=="number"then R.Settings.Y=math.clamp(value,0,100)end end})
    section:Slider({Name="Mouse scale",Flag="RecoilControl_MouseScale",Min=50,Max=300,Default=100,Decimals=10,Suffix="%",
        Callback=function(value)if type(value)=="number"then R.Settings.MouseScale=math.clamp(value,50,300)end end})
    function R:Destroy()
        if not self.Alive then return end
        self.Alive=false;self.Settings.Enabled=false
        source:SetRecoilListener(nil);reset()
        focusLost:Disconnect();focusGained:Disconnect()
    end
    local Exit=Context.Library.Exit
    Context.Library.Exit=function(Self)R:Destroy();return Exit(Self)end
    return R
end

-- Developer-authorized practice trigger for Kontra's rendered character models.
-- A deliberate hold bind is required, and the input is released on every stop.
local function AttachTriggerPractice(Context)
    local Run=game:GetService("RunService")
    local UIS=game:GetService("UserInputService")
    local GuiService=game:GetService("GuiService")
    local Players=game:GetService("Players")
    local player=Players.LocalPlayer
    local env=getgenv()
    local click=env.mouse1click or mouse1click
    local press=env.mouse1press or mouse1press
    local release=env.mouse1release or mouse1release
    local canHold=type(press)=="function" and type(release)=="function"
    local canTap=type(click)=="function" or canHold
    local provider=Scene and Scene:Provider() or CreateStandardESPProvider()
    local T={Alive=true,Enabled=false,Armed=false,Held=false,Focused=true,Disconnected=false,
        Mode="One Tap",TeamCheck=true,WallCheck=false,Delay=.025,ClickDelay=0,LastClickAt=-math.huge,BurstCount=3,TapInterval=.085,
        BurstPause=.25,MaxDistance=350,PredictionMs=0,Connections={}}
    local parts={"Head","Body","Left arm","Right arm","Left leg","Right leg"}
    local selectedParts={}
    for _,group in ipairs(parts) do selectedParts[group]=true end
    local body={
        Head="Head",Torso="Body",UpperTorso="Body",LowerTorso="Body",
        ["Left Arm"]="Left arm",LeftUpperArm="Left arm",LeftLowerArm="Left arm",LeftHand="Left arm",
        ["Right Arm"]="Right arm",RightUpperArm="Right arm",RightLowerArm="Right arm",RightHand="Right arm",
        ["Left Leg"]="Left leg",LeftUpperLeg="Left leg",LeftLowerLeg="Left leg",LeftFoot="Left leg",
        ["Right Leg"]="Right leg",RightUpperLeg="Right leg",RightLowerLeg="Right leg",RightFoot="Right leg",
    }
    local candidate, acquiredAt, fired, burstRemaining, nextShot, releaseAt
    local function releaseInput()
        if not T.Held then return end
        T.Held=false
        pcall(release)
    end
    local function clear()
        releaseInput()
        candidate,acquiredAt,fired,burstRemaining,nextShot,releaseAt=nil,nil,false,0,0,0
    end
    local function startInput()
        if T.Disconnected then return false end
        if T.Held then return true end
        local now=os.clock()
        if now-T.LastClickAt<T.ClickDelay then return false end
        if not canHold then return false end
        local ok=pcall(press)
        T.Held=ok
        if ok then T.LastClickAt=now end
        return ok
    end
    local function tapInput(now)
        if T.Disconnected or now-T.LastClickAt<T.ClickDelay then return false end
        if type(click)=="function" then
            local ok,err=pcall(click)
            if ok then T.LastClickAt=now;return true end
            if T.LastInputError~=tostring(err) then
                T.LastInputError=tostring(err)
                Log("Trigger practice LMB: "..T.LastInputError)
            end
        end
        if startInput() then
            releaseAt=now+.045
            return true
        end
        return false
    end
    local function connect(signal,callback)
        local connection=signal:Connect(callback)
        table.insert(T.Connections,connection)
        return connection
    end
    local function intersectPart(origin,direction,part,maxDistance)
        local cf=part.CFrame
        local o=cf:PointToObjectSpace(origin)
        local d=cf:VectorToObjectSpace(direction)
        local h=part.Size*.5
        local lo,hi=0,maxDistance
        for axis=1,3 do
            local p=axis==1 and o.X or axis==2 and o.Y or o.Z
            local v=axis==1 and d.X or axis==2 and d.Y or d.Z
            local half=axis==1 and h.X or axis==2 and h.Y or h.Z
            if math.abs(v)<.00001 then
                if math.abs(p)>half then return nil end
            else
                local near,far=(-half-p)/v,(half-p)/v
                if near>far then near,far=far,near end
                lo,hi=math.max(lo,near),math.min(hi,far)
                if lo>hi then return nil end
            end
        end
        return hi>=0 and lo or nil
    end
    -- Estimate short-term movement from the rendered root. A prediction of zero
    -- keeps selection exactly on the current model position.
    local movement=setmetatable({},{__mode="k"})
    local function predictedOffset(model,root,now)
        if not root or not root.Parent then return Vector3.zero end
        local position=root.Position
        local sample=movement[model]
        if not sample or sample.Root~=root or now-sample.At>.3 then
            movement[model]={Root=root,Position=position,At=now,Velocity=Vector3.zero}
            return Vector3.zero
        end
        local elapsed=now-sample.At
        if elapsed>=.04 then
            local velocity=(position-sample.Position)/elapsed
            if velocity.Magnitude>250 then
                sample.Velocity=Vector3.zero
            else
                sample.Velocity=sample.Velocity:Lerp(velocity,1-math.exp(-elapsed/.08))
            end
            sample.Position,sample.At=position,now
        end
        return sample.Velocity*(T.PredictionMs/1000)
    end
    -- The map survey confirmed that the physical map geometry uses
    -- CanQuery=true even when CanCollide is false.
    local wallParams=RaycastParams.new()
    wallParams.FilterType=Enum.RaycastFilterType.Include
    wallParams.RespectCanCollide=false
    wallParams.IgnoreWater=true
    local function blockedByMap(origin,direction,distance)
        local map=workspace:FindFirstChild("Map")
        local geometry=map and map:FindFirstChild("Geometry")
        if not geometry then return true end
        wallParams.FilterDescendantsInstances={geometry}
        return workspace:Raycast(origin,direction*math.max(0,distance-.02),wallParams)~=nil
    end
    local function findTarget()
        local camera=workspace.CurrentCamera
        if not camera then return nil end
        local targets=provider:Read()
        local center=camera.ViewportSize*.5
        local ray=camera:ViewportPointToRay(center.X,center.Y)
        local direction=ray.Direction.Unit
        local team=provider:LocalTeam() or player.Team
        local best,bestGroup,bestTeam,bestDistance=nil,nil,nil,T.MaxDistance
        local now=os.clock()
        for _,target in pairs(targets) do
            local model=target.Model
            local id=target.UserId or (type(target.Id)=="number" and target.Id)
            if not model or not model.Parent or not id or id==player.UserId
                or (target.Health and target.Health<=0) then continue end
            local other=Players:GetPlayerByUserId(id)
            local targetTeam=target.Team or (other and other.Team)
            local offset=predictedOffset(model,target.Root or target.Anchor,now)
            -- Find the first intersected body surface before applying the
            -- selected-part and team filters.
            for name,group in pairs(body) do
                local part=model:FindFirstChild(name,true)
                if not part or not part:IsA("BasePart") or part.Transparency>=.999
                    or part.LocalTransparencyModifier>=.999 then continue end
                local distance=intersectPart(ray.Origin-offset,direction,part,bestDistance)
                if distance and distance<bestDistance then
                    best,bestGroup,bestTeam,bestDistance=model,group,targetTeam,distance
                end
            end
        end
        if not best or not selectedParts[bestGroup] then return nil end
        if T.TeamCheck and (team==nil or bestTeam==nil or bestTeam==team) then return nil end
        if T.WallCheck and blockedByMap(ray.Origin,direction,bestDistance) then return nil end
        return best
    end
    local function step()
        if not T.Alive or T.Disconnected or not T.Enabled or not T.Armed or not T.Focused
            or Context.Window.IsOpen or UIS:GetFocusedTextBox() then
            clear()
            return
        end
        local target=findTarget()
        if not target then clear();return end
        local now=os.clock()
        if target~=candidate then
            clear()
            candidate=target
            acquiredAt=now
            burstRemaining=T.BurstCount
        end
        if now-acquiredAt<T.Delay then return end

        if T.Mode=="Spray" then
            if canHold then startInput()
            elseif now>=nextShot and tapInput(now) then nextShot=now+T.TapInterval end
            return
        end
        if T.Held and now>=releaseAt then releaseInput() end
        if T.Held then return end
        if T.Mode=="One Tap" then
            if not fired and tapInput(now) then fired=true end
            return
        end
        if now<nextShot then return end
        if burstRemaining<=0 then burstRemaining=T.BurstCount end
        if tapInput(now) then
            burstRemaining-=1
            nextShot=now+(burstRemaining>0 and T.TapInterval or T.BurstPause)
        end
    end
    local frameConnection
    local function schedule()
        if T.Enabled and not frameConnection then
            frameConnection=Run.Heartbeat:Connect(function()
                local ok,err=pcall(step)
                if not ok then
                    clear()
                    if T.LastError~=tostring(err) then
                        T.LastError=tostring(err)
                        Log("Trigger practice: "..T.LastError)
                    end
                end
            end)
        elseif not T.Enabled and frameConnection then
            frameConnection:Disconnect()
            frameConnection=nil
            clear()
        end
    end
    connect(UIS.WindowFocusReleased,function() T.Focused=false;clear() end)
    connect(UIS.WindowFocused,function() T.Focused=true end)
    local section=Context.Page:Section({Name="Triggerbot",Side=1})
    local enabled=section:Toggle({Name="Enabled",Flag="Trigger_Enabled",Default=false,
        Callback=function(value)
            if value and not canTap then
                Log("Trigger practice: this runtime does not provide mouse1click or LMB press/release")
                return
            end
            T.Enabled=value
            if not value then T.Armed=false end
            schedule()
        end})
    enabled:Keybind({Name="Triggerbot",Flag="Trigger_Bind",Default=Enum.KeyCode.LeftAlt,Mode="Hold",
        Callback=function(value)
            T.Armed=value==true
            if not T.Armed then clear() end
        end})

    connect(GuiService.ErrorMessageChanged,function(message)
        if type(message)=="string" and message~="" then
            T.Disconnected=true
            T.Enabled=false
            T.Armed=false
            schedule()
            clear()
            Log("Trigger practice stopped: "..message)
        end
    end)
    local customControls={}
    local function visibility()
        for _,control in ipairs(customControls)do control:SetVisibility(T.Mode=="Custom")end
    end
    section:Dropdown({Name="Mode",Flag="Trigger_Mode",Items={"One Tap","Spray","Custom"},Default="One Tap",
        Callback=function(value)if value then T.Mode=value;clear();visibility() end end})
    section:Toggle({Name="Team check",Flag="Trigger_TeamCheck",Default=true,
        Callback=function(value)T.TeamCheck=value;clear()end})
    section:Toggle({Name="Wall check",Flag="Trigger_WallCheck",Default=false,
        Callback=function(value)T.WallCheck=value;clear()end})

    section:Dropdown({Name="Target parts",Flag="Trigger_TargetParts",Items=parts,Multi=true,Default=table.clone(parts),
        Callback=function(value)
            if type(value)~="table" then return end
            table.clear(selectedParts)
            for _,group in ipairs(value) do selectedParts[group]=true end
            clear()
        end})
    section:Slider({Name="Reaction delay",Flag="Trigger_Delay",Min=0,Max=300,Default=25,Decimals=5,Suffix=" ms",
        Callback=function(value)T.Delay=value/1000;clear()end})
    section:Slider({Name="Click delay",Flag="Trigger_ClickDelay",Min=0,Max=500,Default=0,Decimals=5,Suffix=" ms",
        Callback=function(value)T.ClickDelay=value/1000 end})
    section:Slider({Name="Prediction",Flag="Trigger_Prediction",Min=0,Max=200,Default=0,Decimals=5,Suffix=" ms",
        Callback=function(value)T.PredictionMs=value;clear()end})
    section:Slider({Name="Max distance",Flag="Trigger_Distance",Min=50,Max=1000,Default=350,Decimals=10,Suffix=" st",
        Callback=function(value)T.MaxDistance=value end})
    customControls[1]=section:Slider({Name="Burst shots",Flag="Trigger_BurstCount",Min=1,Max=10,Default=3,Decimals=1,
        Callback=function(value)T.BurstCount=math.floor(value);clear()end})
    customControls[2]=section:Slider({Name="Shot interval",Flag="Trigger_Interval",Min=50,Max=500,Default=85,Decimals=5,Suffix=" ms",
        Callback=function(value)T.TapInterval=value/1000;clear()end})
    customControls[3]=section:Slider({Name="Burst pause",Flag="Trigger_Pause",Min=100,Max=1500,Default=250,Decimals=10,Suffix=" ms",
        Callback=function(value)T.BurstPause=value/1000;clear()end})
    visibility()
    function T:Destroy()
        if not self.Alive then return end
        self.Alive=false;self.Enabled=false;self.Armed=false
        schedule();clear()
        for _,connection in ipairs(self.Connections)do connection:Disconnect()end
        if provider.Destroy then provider:Destroy()end
    end
    local exit=Context.Library.Exit
    Context.Library.Exit=function(self,...)T:Destroy();return exit(self,...)end
    return T
end

local App = {Library = Library, Window = Window, Pages = Pages, Watermark = Watermark, KeybindList = KeybindList}
local function context(page)
    return {Library = Library, Window = Window, Page = page}
end

App.ESP = Attach("ESP", function() return SkipGate("ESP", AttachESP)(context(Pages.ESP)) end)
App.TriggerPractice = Attach("Triggerbot", function() return AttachTriggerPractice(context(Pages.Combat)) end)
App.Chams = Attach("Chams", function() return SkipGate("Chams", AttachChams)(context(Pages.Chams)) end)
App.Character = Attach("Character", function() return SkipGate("Character", AttachCharacter)(context(Pages.Player)) end)
App.Camera = Attach("Camera", function() return SkipGate("Camera", AttachCamera)({Library = Library, Window = Window, Page = Pages.Visuals, ChamsPage = Pages.Chams}) end)
App.CustomCharacter = Attach("Custom Character", function()
    local adapter=App.Camera and App.Camera.Adapter
    local presets={
        ["Triple T"]={Name="Triple T",Bundle=273752406577044,Outfit=4654413537634547},
        ["Kowalski"]={Name="Kowalski",Bundle=41730920958453,Outfit=341772907853530},
        ["Skeleton"]={Name="Skeleton",Bundle=15021396217542,Outfit=1099083012667746},
        ["Bucktooth"]={Name="Bucktooth",Bundle=31151830034539,Outfit=4180622296139728},
    }
    local section=Pages.Player:Section({Name="Custom Character",Side=2})
    return section:Dropdown({Name="Character",Flag="CustomCharacter_Preset",Items={"Default","Triple T","Kowalski","Skeleton","Bucktooth"},Default="Default",
        Callback=function(value)
            if not adapter or type(adapter.SetCustomCharacter)~="function"then
                if value~="Default"then Log("Custom character requires the Kontra visual stage")end
                return
            end
            adapter:SetCustomCharacter(presets[value])
        end})
end)
App.Grenades = Attach("Grenades", function() return AttachGrenades(context(Pages.Visuals)) end)
App.BulletTracers = Attach("Bullet tracers", function() return AttachBulletTracers(context(Pages.Visuals)) end)
App.ShotAimAssist = Attach("Aimbot", function() return AttachShotAimAssist({Library = Library, Window = Window, Page = Pages.Combat, BulletTracers = App.BulletTracers}) end)
App.RecoilControl = Attach("Recoil control", function() return AttachRecoilControl({Library = Library, Window = Window, Page = Pages.Combat, BulletTracers = App.BulletTracers}) end)
App.Removals = Attach("Removals", function() return SkipGate("Removals", AttachRemovals)(context(Pages.World)) end)
App.World = Attach("World lighting, weather and sky", function()
    return SkipGate("World", AttachWorld)(context(Pages.World))
end)
App.ClearCrosshair = Attach("Clear crosshair", function() return SkipGate("ClearCrosshair", AttachClearCrosshair)({Library = Library, Window = Window, Page = Pages.Visuals, Camera = App.Camera}) end)
App.KillSound = Attach("Custom kill sound", function() return AttachKillSound(context(Pages.Visuals)) end)
App.HitNotifications = Attach("Hit / kill notifications", function() return AttachHitNotifications({Library = Library, Window = Window, Page = Pages.Visuals, KillSound = App.KillSound}) end)
App.Hitmarker = Attach("Hitmarker", function() return AttachHitmarker({Library = Library, Window = Window, Page = Pages.Visuals, HitNotifications = App.HitNotifications}) end)
App.Sounds = Attach("Sound browser", function()
    return UniversalSkySounds.AttachCloude({Library = Library, SoundPage = Pages.Misc})
end)

-- Retain the original camera/character and camera/chams integration.
if App.Camera and App.Camera.Adapter then
    local adapter = App.Camera.Adapter
    if App.Character and App.Character.SetVisual then
        adapter.OnVisualChanged = function(model, world) App.Character:SetVisual(model, world) end
        App.Character:SetVisual(adapter.LocalVisual, adapter.LocalVisualWorld)
    end
    if App.Chams and App.Chams.SetScoped then
        local scopeStatus = adapter.OnScopeStatus
        adapter.OnScopeStatus = function(data)
            if scopeStatus then scopeStatus(data) end
            App.Chams:SetScoped(data.Active == true)
        end
        if adapter.ScopeStatus then App.Chams:SetScoped(adapter.ScopeStatus.Active == true) end
    end
end

if not SharkHookSkip.Cursor then
    local UIS = game:GetService("UserInputService")
    local Run = game:GetService("RunService")
    local binding = "SharkHookCursor_" .. game:GetService("HttpService"):GenerateGUID(false)
    local modal = Instance.new("TextButton")
    modal.Name, modal.Text, modal.BackgroundTransparency, modal.Modal = "SharkMenuModal", "", 1, true
    modal.Size, modal.Position, modal.AutoButtonColor, modal.Visible = UDim2.fromOffset(1, 1), UDim2.fromOffset(-10, -10), false, false
    modal.Parent = Library.Holder.Instance
    -- The game sets its mouse mode only on its own events: remember it when the menu opens and put it
    -- back when the menu closes, otherwise the camera stays unlocked and stops turning.
    local forced, savedBehavior = false, nil
    local function release()
        forced = false
        UIS.OverrideMouseIconBehavior = Enum.OverrideMouseIconBehavior.None
        if savedBehavior then UIS.MouseBehavior = savedBehavior; savedBehavior = nil end
    end
    Run:BindToRenderStep(binding, Enum.RenderPriority.Last.Value, function()
        local open = App.Window and App.Window.IsOpen
        if modal.Visible ~= (open == true) then modal.Visible = open == true end
        if open then
            if not forced then savedBehavior = UIS.MouseBehavior; forced = true end
            if UIS.OverrideMouseIconBehavior ~= Enum.OverrideMouseIconBehavior.ForceShow then
                UIS.OverrideMouseIconBehavior = Enum.OverrideMouseIconBehavior.ForceShow
            end
            if UIS.MouseBehavior ~= Enum.MouseBehavior.Default then UIS.MouseBehavior = Enum.MouseBehavior.Default end
        elseif forced then
            release()
        end
    end)
    Library.Holder.Instance.Destroying:Connect(function()
        Run:UnbindFromRenderStep(binding)
        if forced then release() end
    end)
end
App.SceneAdapter = Scene
App.GameAdapter = Scene and "Kontra" or "Standard"
Stage = "configuration settings"
Window:Init()
if Library.FinishLoading then
    local configOK, configError = pcall(Library.FinishLoading)
    if not configOK then
        Log("Autoload initialization failed: " .. tostring(configError))
    end
else
    Library.HoldAutoload = false
end

return App
end

local ok, result = xpcall(StartKontra, function(problem)
    return debug.traceback(tostring(problem), 2)
end)
if not ok then
    Log("Startup failed at " .. Stage .. ": " .. tostring(result))
    return nil
end
Log("GUI startup completed.")
return result
