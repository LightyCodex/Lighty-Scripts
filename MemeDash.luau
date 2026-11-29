-- MovementSense V4.0 - MemeDash
-- Menu novo (layout do mockup), Input Capture, watermark, hotkeys e otimizacoes.

local cloneref = cloneref or function(x) return x end
local Players = cloneref(game:GetService("Players"))
local RunService = cloneref(game:GetService("RunService"))
local UserInputService = cloneref(game:GetService("UserInputService"))
local VirtualUser = cloneref(game:GetService("VirtualUser"))
local Lighting = cloneref(game:GetService("Lighting"))
local Stats = cloneref(game:GetService("Stats"))
local CoreGui = cloneref(game:GetService("CoreGui"))
local TweenService = cloneref(game:GetService("TweenService"))
local LocalPlayer = Players.LocalPlayer

-- Re-executar: limpa a instancia anterior (conexoes, objetos, GUI)
if getgenv().BaconCleanup then
    pcall(getgenv().BaconCleanup)
end

if setfpscap then pcall(setfpscap, 240) end

-- Constantes
local VERSION = "V4.0"
local METER = 0.28                  -- 1 stud = 0.28 m (usado no ESP)
local FARM_HEIGHT = 100 / METER     -- 100 m reais em studs (~357)
local SPEED_VALUE = 300
local FLY_SPEED = 100
local KORBLOX_MESH_ID = "rbxassetid://101851696"      -- mesh da perna Korblox
local KORBLOX_COLOR = Color3.fromRGB(50, 50, 50)      -- cinza escuro

-- Estado (funcoes ligadas/desligadas)
local State = {
    FlyFarm = false, Speed = false, Fly = false, Noclip = false,
    Players = false, Bots = false, LightBoost = false, AntiAFK = false,
    Headless = false, Korblox = false,
    -- configuracoes do menu
    Watermark = true, CustomCursor = false, Resizable = true,
}

local connections = {}
local function track(conn)
    table.insert(connections, conn)
    return conn
end

local function getHum()
    local c = LocalPlayer.Character
    return c and c:FindFirstChildOfClass("Humanoid")
end
local function getHrp()
    local c = LocalPlayer.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

------------------------------------------------------------------
-- NOCLIP / COLISAO (com restauracao)
------------------------------------------------------------------
local charParts = {}
local charConn
local collideOrig = {}

local function restoreCollisions()
    for part, value in pairs(collideOrig) do
        if part.Parent then
            pcall(function() part.CanCollide = value end)
        end
    end
    table.clear(collideOrig)
end

local function indexCharacter(char)
    if charConn then charConn:Disconnect() end
    table.clear(collideOrig)
    charParts = {}
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then table.insert(charParts, d) end
    end
    charConn = char.DescendantAdded:Connect(function(d)
        if d:IsA("BasePart") then table.insert(charParts, d) end
    end)
end

------------------------------------------------------------------
-- SPEED
------------------------------------------------------------------
local origSpeed = 16
local speedApplied = false

------------------------------------------------------------------
-- FLY (LinearVelocity + AlignOrientation)
------------------------------------------------------------------
local flyAtt, flyLV, flyAO
local flyActive = false

local function destroyFly()
    if flyLV then flyLV:Destroy() flyLV = nil end
    if flyAO then flyAO:Destroy() flyAO = nil end
    if flyAtt then flyAtt:Destroy() flyAtt = nil end
    if flyActive then
        local hum = getHum()
        if hum then hum.PlatformStand = false end
    end
    flyActive = false
end

local function ensureFly(hrp)
    if flyAtt and flyAtt.Parent == hrp and flyLV and flyLV.Parent and flyAO and flyAO.Parent then
        return
    end
    destroyFly()
    flyAtt = Instance.new("Attachment")
    flyAtt.Name = "BaconFlyAtt"
    flyAtt.Parent = hrp

    flyLV = Instance.new("LinearVelocity")
    flyLV.Attachment0 = flyAtt
    flyLV.RelativeTo = Enum.ActuatorRelativeTo.World
    flyLV.MaxForce = 1e9
    flyLV.VectorVelocity = Vector3.zero
    flyLV.Parent = hrp

    flyAO = Instance.new("AlignOrientation")
    flyAO.Mode = Enum.OrientationAlignmentMode.OneAttachment
    flyAO.Attachment0 = flyAtt
    flyAO.RigidityEnabled = false
    flyAO.MaxTorque = 1e7
    flyAO.Responsiveness = 50
    flyAO.Parent = hrp
end

------------------------------------------------------------------
-- AUTO FARM 100m (trava de altitude)
------------------------------------------------------------------
local farmTargetY = nil
local farmAtt, farmLV

local function destroyFarm()
    farmTargetY = nil
    if farmLV then farmLV:Destroy() farmLV = nil end
    if farmAtt then farmAtt:Destroy() farmAtt = nil end
end

local function ensureFarm(hrp)
    if farmAtt and farmAtt.Parent == hrp and farmLV and farmLV.Parent then return end
    if farmLV then farmLV:Destroy() end
    if farmAtt then farmAtt:Destroy() end
    farmAtt = Instance.new("Attachment")
    farmAtt.Name = "BaconFarmAtt"
    farmAtt.Parent = hrp
    farmLV = Instance.new("LinearVelocity")
    farmLV.Attachment0 = farmAtt
    farmLV.RelativeTo = Enum.ActuatorRelativeTo.World
    farmLV.MaxForce = 1e6
    farmLV.VectorVelocity = Vector3.zero
    farmLV.Parent = hrp
end

------------------------------------------------------------------
-- LIGHT BOOST (com restauracao)
------------------------------------------------------------------
local lbOrig = {}
local lbLighting = nil
local lbToken = 0
local lbConn = nil

local function boostInstance(v)
    if lbOrig[v] then return end
    if v:IsA("Terrain") then return end
    if v:IsA("BasePart") then
        lbOrig[v] = { Material = v.Material, Reflectance = v.Reflectance }
        v.Material = Enum.Material.Plastic
        v.Reflectance = 0
    elseif v:IsA("Decal") or v:IsA("Texture") then
        lbOrig[v] = { Transparency = v.Transparency }
        v.Transparency = 1
    elseif v:IsA("ParticleEmitter") or v:IsA("Trail") then
        lbOrig[v] = { Enabled = v.Enabled }
        v.Enabled = false
    end
end

local function setLightBoost(on)
    lbToken = lbToken + 1
    local token = lbToken
    if lbConn then lbConn:Disconnect() lbConn = nil end

    if on then
        if not lbLighting then
            lbLighting = {
                GlobalShadows = Lighting.GlobalShadows,
                FogEnd = Lighting.FogEnd,
                Brightness = Lighting.Brightness,
            }
            pcall(function() lbLighting.Quality = settings().Rendering.QualityLevel end)
        end
        Lighting.GlobalShadows = false
        Lighting.FogEnd = 9e9
        Lighting.Brightness = 1
        pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)

        lbConn = workspace.DescendantAdded:Connect(function(d)
            pcall(boostInstance, d)
        end)
        task.spawn(function()
            local n = 0
            for _, d in ipairs(workspace:GetDescendants()) do
                if token ~= lbToken then return end
                pcall(boostInstance, d)
                n = n + 1
                if n % 400 == 0 then task.wait() end
            end
        end)
    else
        for inst, props in pairs(lbOrig) do
            if inst.Parent then
                for k, val in pairs(props) do
                    pcall(function() inst[k] = val end)
                end
            end
        end
        table.clear(lbOrig)
        if lbLighting then
            Lighting.GlobalShadows = lbLighting.GlobalShadows
            Lighting.FogEnd = lbLighting.FogEnd
            Lighting.Brightness = lbLighting.Brightness
            if lbLighting.Quality then
                pcall(function() settings().Rendering.QualityLevel = lbLighting.Quality end)
            end
            lbLighting = nil
        end
    end
end

------------------------------------------------------------------
-- HEADLESS / KORBLOX (visual, so voce ve; com restauracao)
------------------------------------------------------------------
local function makeCosmetic()
    local orig = {}
    local obj = {}
    function obj.set(inst, prop, value)
        if not inst then return end
        local ok, cur = pcall(function() return inst[prop] end)
        if not ok then return end
        orig[inst] = orig[inst] or {}
        if orig[inst][prop] == nil then orig[inst][prop] = cur end
        if cur ~= value then
            pcall(function() inst[prop] = value end)
        end
    end
    function obj.restore()
        for inst, props in pairs(orig) do
            if inst.Parent then
                for p, v in pairs(props) do
                    pcall(function() inst[p] = v end)
                end
            end
        end
        table.clear(orig)
    end
    function obj.clear()
        table.clear(orig)
    end
    return obj
end

local headCos = makeCosmetic()
local legCos = makeCosmetic()

-- Korblox: troca a mesh da perna direita (R6 "Right Leg" ou R15 "RightUpperLeg")
local korbLeg = nil
local korbMesh = nil
local korbHidden = {}   -- meshes originais tiradas da perna (para restaurar)

local function resetKorbloxState()
    korbLeg = nil
    korbMesh = nil
    table.clear(korbHidden)
end

local function removeKorblox()
    if korbMesh then
        pcall(function() korbMesh:Destroy() end)
    end
    for _, m in ipairs(korbHidden) do
        pcall(function() m.Parent = korbLeg end)
    end
    legCos.restore()
    resetKorbloxState()
end

local function applyCosmetics()
    if not (State.Headless or State.Korblox) then return end
    local char = LocalPlayer.Character
    if not char then return end

    if State.Headless then
        local head = char:FindFirstChild("Head")
        if head then
            headCos.set(head, "Transparency", 1)
            local face = head:FindFirstChild("face") or head:FindFirstChildOfClass("Decal")
            headCos.set(face, "Transparency", 1)
        end
    end

    if State.Korblox then
        local leg = char:FindFirstChild("Right Leg") or char:FindFirstChild("RightUpperLeg")
        if leg then
            if korbLeg ~= leg then
                removeKorblox()
                korbLeg = leg
                for _, child in ipairs(leg:GetChildren()) do
                    if child:IsA("SpecialMesh") or child:IsA("CharacterMesh") then
                        table.insert(korbHidden, child)
                        child.Parent = nil
                    end
                end
                korbMesh = Instance.new("SpecialMesh")
                korbMesh.Name = "BaconKorblox"
                korbMesh.MeshType = Enum.MeshType.FileMesh
                korbMesh.MeshId = KORBLOX_MESH_ID
                korbMesh.Scale = Vector3.new(1, 1, 1)
                korbMesh.Parent = leg
            end
            if korbMesh and korbMesh.Parent ~= leg then
                korbMesh.Parent = leg
            end
            legCos.set(leg, "Color", KORBLOX_COLOR)
        end
    end
end

------------------------------------------------------------------
-- SCREENGUI + ESP (players e bots, em qualquer pasta do workspace)
------------------------------------------------------------------
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "BaconScriptHub"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

do
    local hui = gethui and gethui()
    local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    for _, parent in ipairs({ CoreGui, hui, playerGui }) do
        if parent then
            for _, name in ipairs({ "BaconScriptHub", "MovementSenseMobile", "MS_Overlay", "MovementSense", "MovementSenseAvatar" }) do
                local old = parent:FindFirstChild(name)
                if old then pcall(function() old:Destroy() end) end
            end
        end
    end
    if syn and syn.protect_gui then pcall(syn.protect_gui, ScreenGui) end
    ScreenGui.Parent = hui or CoreGui
end

local espGuis = {}
local botSet = setmetatable({}, { __mode = "k" }) -- fraca: nao segura NPCs removidos
local wanted = {}

local function removeEsp(model)
    local e = espGuis[model]
    if e then
        e.gui:Destroy()
        espGuis[model] = nil
    end
end

local function ensureEsp(model, isBot)
    local e = espGuis[model]
    if e and e.gui.Parent then return e end
    local adornee = model:FindFirstChild("Head") or model:FindFirstChild("HumanoidRootPart")
    if not adornee then return nil end

    local bb = Instance.new("BillboardGui")
    bb.Name = "BaconEspTag"
    bb.Adornee = adornee
    bb.Size = UDim2.new(0, 150, 0, 40)
    bb.StudsOffset = Vector3.new(0, 2.5, 0)
    bb.AlwaysOnTop = true

    local txt = Instance.new("TextLabel")
    txt.Name = "EspLabel"
    txt.Size = UDim2.new(1, 0, 1, 0)
    txt.BackgroundTransparency = 1
    txt.Font = Enum.Font.SourceSansBold
    txt.TextSize = 14
    txt.TextColor3 = isBot and Color3.fromRGB(255, 80, 80) or Color3.fromRGB(80, 220, 255)
    txt.TextStrokeTransparency = 0
    txt.Parent = bb

    bb.Parent = ScreenGui
    e = { gui = bb, label = txt, adornee = adornee, isBot = isBot }
    espGuis[model] = e
    return e
end

local function registerBotFromDescendant(d)
    if d:IsA("Humanoid") then
        local m = d.Parent
        if m and m:IsA("Model") then botSet[m] = true end
    end
end

local function scanBots()
    task.spawn(function()
        local n = 0
        for _, d in ipairs(workspace:GetDescendants()) do
            registerBotFromDescendant(d)
            n = n + 1
            if n % 400 == 0 then task.wait() end
        end
    end)
end

local function updateEsp()
    local myChar = LocalPlayer.Character
    local myHrp = getHrp()
    table.clear(wanted)

    if State.Players then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then
                local e = ensureEsp(plr.Character, false)
                if e then
                    wanted[plr.Character] = true
                    local root = plr.Character:FindFirstChild("HumanoidRootPart") or e.adornee
                    local dist = myHrp and math.floor((myHrp.Position - root.Position).Magnitude * METER) or 0
                    e.label.Text = plr.DisplayName .. " [" .. dist .. "m]"
                end
            end
        end
    end

    if State.Bots then
        for model in pairs(botSet) do
            if not model.Parent then
                botSet[model] = nil
            elseif model ~= myChar and not Players:GetPlayerFromCharacter(model) then
                local e = ensureEsp(model, true)
                if e then
                    wanted[model] = true
                    local root = model:FindFirstChild("HumanoidRootPart") or e.adornee
                    local dist = myHrp and math.floor((myHrp.Position - root.Position).Magnitude * METER) or 0
                    e.label.Text = "[BOT] " .. model.Name .. " [" .. dist .. "m]"
                end
            end
        end
    end

    for model in pairs(espGuis) do
        if not wanted[model] or not model.Parent then
            removeEsp(model)
        end
    end
end

------------------------------------------------------------------
-- GUI: tema, ajudantes, arrastar/redimensionar
------------------------------------------------------------------
local FONT, FONT_BOLD = Enum.Font.GothamMedium, Enum.Font.GothamBold
local TAB_NAMES = { "MOVE", "ESP", "WORLD", "SET", "AVATAR", "INFO" }

local THEMES = {
    Neverlose = {
        bg = Color3.fromRGB(7, 15, 30), panel = Color3.fromRGB(9, 21, 40),
        border = Color3.fromRGB(16, 34, 60), panelBorder = Color3.fromRGB(17, 38, 68),
        line = Color3.fromRGB(16, 34, 60), sidebar = Color3.fromRGB(9, 20, 38),
        sidebarBorder = Color3.fromRGB(16, 34, 60), tabActive = Color3.fromRGB(13, 52, 88),
        tabHover = Color3.fromRGB(12, 32, 58), text = Color3.fromRGB(214, 222, 235),
        muted = Color3.fromRGB(112, 128, 150), box = Color3.fromRGB(40, 48, 62),
        boxBorder = Color3.fromRGB(60, 72, 92), field = Color3.fromRGB(7, 17, 33),
        fieldBorder = Color3.fromRGB(20, 42, 72), bad = Color3.fromRGB(230, 80, 80),
    },
    Midnight = {
        bg = Color3.fromRGB(8, 8, 8), panel = Color3.fromRGB(18, 18, 18),
        border = Color3.fromRGB(37, 37, 37), panelBorder = Color3.fromRGB(37, 37, 37),
        line = Color3.fromRGB(37, 37, 37), sidebar = Color3.fromRGB(16, 16, 16),
        sidebarBorder = Color3.fromRGB(37, 37, 37), tabActive = Color3.fromRGB(15, 29, 35),
        tabHover = Color3.fromRGB(26, 26, 26), text = Color3.fromRGB(235, 235, 235),
        muted = Color3.fromRGB(125, 125, 125), box = Color3.fromRGB(45, 45, 45),
        boxBorder = Color3.fromRGB(60, 60, 60), field = Color3.fromRGB(24, 24, 24),
        fieldBorder = Color3.fromRGB(37, 37, 37), bad = Color3.fromRGB(230, 80, 80),
    },
    Classic = {
        bg = Color3.fromRGB(16, 16, 16), panel = Color3.fromRGB(21, 21, 21),
        border = Color3.fromRGB(85, 85, 85), panelBorder = Color3.fromRGB(69, 69, 69),
        line = Color3.fromRGB(41, 41, 41), sidebar = Color3.fromRGB(11, 11, 11),
        sidebarBorder = Color3.fromRGB(68, 68, 68), tabActive = Color3.fromRGB(27, 27, 27),
        tabHover = Color3.fromRGB(32, 32, 32), text = Color3.fromRGB(221, 221, 221),
        muted = Color3.fromRGB(136, 136, 136), box = Color3.fromRGB(51, 51, 51),
        boxBorder = Color3.fromRGB(85, 85, 85), field = Color3.fromRGB(25, 25, 25),
        fieldBorder = Color3.fromRGB(48, 48, 48), bad = Color3.fromRGB(230, 80, 80),
    },
    Dark = {
        bg = Color3.fromRGB(8, 8, 8), panel = Color3.fromRGB(13, 13, 13),
        border = Color3.fromRGB(50, 50, 50), panelBorder = Color3.fromRGB(40, 40, 40),
        line = Color3.fromRGB(28, 28, 28), sidebar = Color3.fromRGB(5, 5, 5),
        sidebarBorder = Color3.fromRGB(38, 38, 38), tabActive = Color3.fromRGB(20, 20, 20),
        tabHover = Color3.fromRGB(16, 16, 16), text = Color3.fromRGB(200, 200, 200),
        muted = Color3.fromRGB(110, 110, 110), box = Color3.fromRGB(30, 30, 30),
        boxBorder = Color3.fromRGB(60, 60, 60), field = Color3.fromRGB(16, 16, 16),
        fieldBorder = Color3.fromRGB(36, 36, 36), bad = Color3.fromRGB(220, 70, 70),
    },
    Minimal = {
        bg = Color3.fromRGB(32, 32, 34), panel = Color3.fromRGB(38, 38, 40),
        border = Color3.fromRGB(62, 62, 66), panelBorder = Color3.fromRGB(58, 58, 62),
        line = Color3.fromRGB(54, 54, 58), sidebar = Color3.fromRGB(27, 27, 29),
        sidebarBorder = Color3.fromRGB(58, 58, 62), tabActive = Color3.fromRGB(46, 46, 50),
        tabHover = Color3.fromRGB(42, 42, 45), text = Color3.fromRGB(236, 236, 236),
        muted = Color3.fromRGB(150, 150, 156), box = Color3.fromRGB(60, 60, 64),
        boxBorder = Color3.fromRGB(92, 92, 98), field = Color3.fromRGB(42, 42, 45),
        fieldBorder = Color3.fromRGB(70, 70, 74), bad = Color3.fromRGB(235, 90, 90),
    },
}
local THEME_NAMES = { "Neverlose", "Midnight", "Classic", "Dark", "Minimal" }

local ACCENTS = {
    { "Blue", Color3.fromRGB(0, 163, 255) },
    { "Lime", Color3.fromRGB(164, 207, 40) },
    { "Magenta", Color3.fromRGB(198, 89, 200) },
    { "Orange", Color3.fromRGB(240, 150, 40) },
    { "Red", Color3.fromRGB(230, 70, 70) },
    { "White", Color3.fromRGB(235, 235, 235) },
}

local CURSOR_STYLES = { "Classic white", "Accent", "Dark" }

local Settings = { theme = 1, scale = 100, opacity = 100, accent = 1, cursorStyle = 1, fps = 240 }
local FPS_MIN, FPS_MAX, FPS_DEFAULT = 30, 1000, 240
local FPS_PRESETS = { 60, 144, 240, 360, 500, 1000 }

local palette = {}
local bindings = {}      -- { objeto, propriedade, chave da paleta }
local paletteHooks = {}  -- funcoes chamadas quando o tema/cor muda

local function loadPalette()
    for k, v in pairs(THEMES[THEME_NAMES[Settings.theme]]) do palette[k] = v end
    palette.accent = ACCENTS[Settings.accent][2]
end
loadPalette()

local function bind(obj, prop, key)
    obj[prop] = palette[key]
    table.insert(bindings, { obj, prop, key })
end

local function applyPalette()
    loadPalette()
    for _, b in ipairs(bindings) do
        pcall(function() b[1][b[2]] = palette[b[3]] end)
    end
    for _, fn in ipairs(paletteHooks) do pcall(fn) end
end

local function accentHex()
    local c = palette.accent
    return string.format("#%02X%02X%02X",
        math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end

local function stroke(parent, key)
    local s = Instance.new("UIStroke")
    s.Thickness = 1
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    bind(s, "Color", key)
    s.Parent = parent
    return s
end

-- Rotulo de texto (cor ligada a uma chave da paleta, ou cor fixa em props.raw)
local function text(parent, str, props)
    props = props or {}
    local l = Instance.new("TextLabel")
    l.BackgroundTransparency = 1
    l.BorderSizePixel = 0
    l.Font = props.bold and FONT_BOLD or FONT
    l.TextSize = props.size or 13
    l.Text = str
    l.TextXAlignment = props.align or Enum.TextXAlignment.Left
    l.Size = props.sizeU or UDim2.new(1, 0, 1, 0)
    if props.pos then l.Position = props.pos end
    if props.raw then l.TextColor3 = props.raw else bind(l, "TextColor3", props.color or "text") end
    l.Parent = parent
    return l
end

local function dot(parent, key, pos)
    local d = new("Frame", {
        BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = pos,
        Size = UDim2.fromOffset(7, 7),
    }, parent)
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, d)
    bind(d, "BackgroundColor3", key)
    return d
end

-- Barra RGB animada: tira com 2 ciclos de cores deslizando 1 ciclo em loop.
-- Usa um Tween (nenhum custo por frame no script).
local rgbTweens = {}
local RGB_COLORS = { Color3.fromRGB(82, 199, 236), Color3.fromRGB(198, 89, 200), Color3.fromRGB(164, 207, 40) }
local function makeRgbBar(parent, pos, size)
    local clip = new("Frame", {
        BackgroundTransparency = 1, BorderSizePixel = 0, ClipsDescendants = true,
        Position = pos, Size = size,
    }, parent)
    local strip = new("Frame", {
        BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1),
        Size = UDim2.new(2, 0, 1, 0),
    }, clip)
    local keys = {}
    for i = 0, 6 do
        keys[i + 1] = ColorSequenceKeypoint.new(i / 6, RGB_COLORS[(i % 3) + 1])
    end
    new("UIGradient", { Color = ColorSequence.new(keys) }, strip)
    local tween = TweenService:Create(
        strip,
        TweenInfo.new(5, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1),
        { Position = UDim2.new(-1, 0, 0, 0) }
    )
    tween:Play()
    table.insert(rgbTweens, tween)
    return clip
end

-- Arrastar / redimensionar / sliders (um unico par de eventos globais)
local drag = nil
local function makeDraggable(target, handle)
    handle.Active = true
    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            drag = {
                kind = "move", target = target,
                startMouse = UserInputService:GetMouseLocation(), startPos = target.Position,
            }
        end
    end)
end

-- Estado do Input Capture (a logica fica no fim do script, isolada com pcall)
local capture = { active = false }

------------------------------------------------------------------
-- GUI: janela principal
------------------------------------------------------------------
local MIN_W, MIN_H, MAX_W, MAX_H = 660, 470, 1600, 1000
local cam = workspace.CurrentCamera
local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
local startW = math.clamp(math.floor(vp.X * 0.9), MIN_W, 900)
local startH = math.clamp(math.floor(vp.Y * 0.85), MIN_H, 640)

local opacityTargets = {}
local rowLayouts = {}

local MainFrame, uiScale, headingLabel, panelsHolder, sidebar, FpsLabel, resizeHandle, PingLabel

do
    MainFrame = new("Frame", {
        Name = "Menu", BorderSizePixel = 0, Active = true,
        Size = UDim2.fromOffset(startW, startH),
        Position = UDim2.fromOffset(math.floor((vp.X - startW) / 2), math.floor((vp.Y - startH) / 2)),
    }, ScreenGui)
    bind(MainFrame, "BackgroundColor3", "bg")
    stroke(MainFrame, "border")
    new("UICorner", { CornerRadius = UDim.new(0, 8) }, MainFrame)
    table.insert(opacityTargets, MainFrame)
    uiScale = new("UIScale", { Scale = 1 }, MainFrame)

    local SIDE_W = 190

    -- barra lateral
    local side = new("Frame", { BorderSizePixel = 0, Size = UDim2.new(0, SIDE_W, 1, 0) }, MainFrame)
    bind(side, "BackgroundColor3", "sidebar")
    new("UICorner", { CornerRadius = UDim.new(0, 8) }, side)
    table.insert(opacityTargets, side)
    local sideCover = new("Frame", { BorderSizePixel = 0, Position = UDim2.new(1, -10, 0, 0), Size = UDim2.new(0, 10, 1, 0) }, side)
    bind(sideCover, "BackgroundColor3", "sidebar")
    table.insert(opacityTargets, sideCover)
    local sideLine = new("Frame", { BorderSizePixel = 0, Position = UDim2.fromOffset(SIDE_W, 0), Size = UDim2.new(0, 1, 1, 0) }, MainFrame)
    bind(sideLine, "BackgroundColor3", "line")

    -- marca
    local brand = new("Frame", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -18, 0, 62),
    }, side)
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, brand)
    local brandA = text(brand, "MovementSense", { bold = true, size = 18, sizeU = UDim2.fromOffset(0, 26) })
    brandA.AutomaticSize = Enum.AutomaticSize.X
    brandA.LayoutOrder = 1
    local brandB = text(brand, ".lol", { bold = true, size = 18, color = "accent", sizeU = UDim2.fromOffset(0, 26) })
    brandB.AutomaticSize = Enum.AutomaticSize.X
    brandB.LayoutOrder = 2
    makeDraggable(MainFrame, brand)

    -- lista de abas (com secoes)
    sidebar = new("Frame", {
        BackgroundTransparency = 1, BorderSizePixel = 0,
        Position = UDim2.fromOffset(10, 66), Size = UDim2.new(1, -20, 1, -140),
    }, side)
    new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, sidebar)

    -- cartao do jogador (parte de baixo)
    local card = new("Frame", {
        BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 8, 1, -8), Size = UDim2.new(1, -16, 0, 50),
    }, side)
    bind(card, "BackgroundColor3", "bg")
    new("UICorner", { CornerRadius = UDim.new(0, 8) }, card)
    local avatar = new("ImageLabel", {
        BorderSizePixel = 0, Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(34, 34), Image = "",
    }, card)
    bind(avatar, "BackgroundColor3", "panel")
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, avatar)
    task.spawn(function()
        local ok, img = pcall(function()
            return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
        end)
        if ok and img and avatar.Parent then avatar.Image = img end
    end)
    text(card, LocalPlayer.Name, { bold = true, size = 12, pos = UDim2.fromOffset(50, 8), sizeU = UDim2.new(1, -56, 0, 16) })
    PingLabel = text(card, "Ping -- ms", { size = 11, color = "muted", pos = UDim2.fromOffset(50, 26), sizeU = UDim2.new(1, -56, 0, 14) })

    -- barra de cima
    local top = new("Frame", {
        BackgroundTransparency = 1, BorderSizePixel = 0,
        Position = UDim2.fromOffset(SIDE_W + 1, 0), Size = UDim2.new(1, -(SIDE_W + 1), 0, 52),
    }, MainFrame)
    local topLine = new("Frame", { BorderSizePixel = 0, Position = UDim2.fromOffset(0, 51), Size = UDim2.new(1, 0, 0, 1) }, top)
    bind(topLine, "BackgroundColor3", "line")
    headingLabel = text(top, "Movement", { bold = true, size = 16, pos = UDim2.fromOffset(20, 0), sizeU = UDim2.new(0.5, 0, 1, 0) })
    local versionLabel = text(top, VERSION, {
        size = 12, color = "muted", align = Enum.TextXAlignment.Right, sizeU = UDim2.fromOffset(50, 16),
    })
    versionLabel.AnchorPoint = Vector2.new(1, 0.5)
    versionLabel.Position = UDim2.new(1, -20, 0.5, 0)
    FpsLabel = text(top, "-- FPS", {
        bold = true, size = 12, color = "accent", align = Enum.TextXAlignment.Right, sizeU = UDim2.fromOffset(90, 16),
    })
    FpsLabel.AnchorPoint = Vector2.new(1, 0.5)
    FpsLabel.Position = UDim2.new(1, -76, 0.5, 0)
    makeDraggable(MainFrame, top)

    -- area das paginas
    local content = new("Frame", {
        BackgroundTransparency = 1, BorderSizePixel = 0,
        Position = UDim2.fromOffset(SIDE_W + 17, 66), Size = UDim2.new(1, -(SIDE_W + 33), 1, -82),
    }, MainFrame)
    panelsHolder = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, content)

    -- alca de redimensionar (canto inferior direito, desenhada com linhas)
    resizeHandle = new("TextButton", {
        Name = "ResizeHandle", BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
        AutoButtonColor = false, AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -5, 1, -5), Size = UDim2.fromOffset(18, 18), ZIndex = 20,
    }, MainFrame)
    for _, d in ipairs({ 3, 6, 9 }) do
        local ln = new("Frame", {
            BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Rotation = -45, ZIndex = 21,
            Position = UDim2.fromOffset(17 - d, 17 - d),
            Size = UDim2.fromOffset(math.min(math.floor(d * 2.83), 17), 1),
        }, resizeHandle)
        bind(ln, "BackgroundColor3", "accent")
    end
    resizeHandle.InputBegan:Connect(function(input)
        if State.Resizable and input.UserInputType == Enum.UserInputType.MouseButton1 then
            drag = { kind = "resize", startMouse = UserInputService:GetMouseLocation(), startSize = MainFrame.AbsoluteSize }
        end
    end)
end

-- eventos globais: arrastar janela, redimensionar e sliders
track(UserInputService.InputChanged:Connect(function(input)
    if not drag or input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
    local m = UserInputService:GetMouseLocation()
    if drag.kind == "move" then
        local d = m - drag.startMouse
        local p = drag.startPos
        drag.target.Position = UDim2.new(p.X.Scale, p.X.Offset + d.X, p.Y.Scale, p.Y.Offset + d.Y)
    elseif drag.kind == "resize" then
        local d = m - drag.startMouse
        local s = uiScale.Scale
        MainFrame.Size = UDim2.fromOffset(
            math.clamp((drag.startSize.X + d.X) / s, MIN_W, MAX_W),
            math.clamp((drag.startSize.Y + d.Y) / s, MIN_H, MAX_H)
        )
    elseif drag.kind == "slider" then
        local t = drag.track
        if t.AbsoluteSize.X > 0 then
            drag.set((m.X - t.AbsolutePosition.X) / t.AbsoluteSize.X)
        end
    end
end))
track(UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then drag = nil end
end))

------------------------------------------------------------------
-- GUI: paineis e linhas
------------------------------------------------------------------
local toggles = {}
local onChange = {}
local updateHotkeys
local setToggle
local uiRefs = {}
local avatarFx = {} -- limpeza do Copy Avatar (avatarFx.remove)
local cursorPreview -- ImageLabel da aba SET (a imagem entra quando a seta carrega)
local cursorStatus  -- rotulo da aba INFO

local function addRow(list, inst)
    inst.LayoutOrder = #list:GetChildren()
    inst.Parent = list
end

local function makePanel(parent, isLeft, title)
    local p = new("Frame", {
        BorderSizePixel = 0,
        Position = isLeft and UDim2.new(0, 0, 0, 0) or UDim2.new(0.5, 5, 0, 0),
        Size = UDim2.new(0.5, -5, 1, 0),
    }, parent)
    bind(p, "BackgroundColor3", "panel")
    new("UICorner", { CornerRadius = UDim.new(0, 6) }, p)
    stroke(p, "panelBorder")
    table.insert(opacityTargets, p)
    new("UIPadding", {
        PaddingTop = UDim.new(0, 13), PaddingBottom = UDim.new(0, 10),
        PaddingLeft = UDim.new(0, 13), PaddingRight = UDim.new(0, 13),
    }, p)
    text(p, title, { bold = true, sizeU = UDim2.new(1, 0, 0, 18) })
    local ln = new("Frame", {
        BorderSizePixel = 0, Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 1),
    }, p)
    bind(ln, "BackgroundColor3", "line")
    local list = new("ScrollingFrame", {
        BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 1, -40),
    }, p)
    bind(list, "ScrollBarImageColor3", "boxBorder")
    new("UIPadding", { PaddingRight = UDim.new(0, 8) }, list)
    local layout = new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 12) }, list)
    table.insert(rowLayouts, layout)
    return list
end

local function toggleRow(list, str, key)
    local row = new("TextButton", {
        BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false, Text = "",
        Size = UDim2.new(1, 0, 0, 26),
    })
    text(row, str, { pos = UDim2.fromOffset(2, 0), sizeU = UDim2.new(1, -50, 1, 0) })
    local box = new("Frame", {
        BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(36, 19),
    }, row)
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, box)
    local circle = new("Frame", {
        BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(235, 235, 235),
        Position = UDim2.fromOffset(3, 3), Size = UDim2.fromOffset(13, 13),
    }, box)
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, circle)
    toggles[key] = { box = box, circle = circle }
    row.MouseButton1Click:Connect(function() setToggle(key, not State[key]) end)
    addRow(list, row)
end

local function labelRow(list, str, props)
    props = props or {}
    props.sizeU = UDim2.new(1, 0, 0, props.h or 16)
    local l = text(nil, str, props)
    addRow(list, l)
    return l
end

local function noteRow(list, str)
    local l = text(nil, str, { size = 12, color = "muted", sizeU = UDim2.new(1, 0, 0, 0) })
    l.TextWrapped = true
    l.TextYAlignment = Enum.TextYAlignment.Top
    l.AutomaticSize = Enum.AutomaticSize.Y
    addRow(list, l)
    return l
end

local function hrRow(list)
    local row = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 13) })
    local ln = new("Frame", {
        BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.new(1, 0, 0, 1),
    }, row)
    bind(ln, "BackgroundColor3", "line")
    addRow(list, row)
end

-- linha "chave ........ valor"
local function kvRow(list, key, value, valueKey)
    local row = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 18) })
    text(row, key, { color = "muted", size = 12, sizeU = UDim2.new(0.5, 0, 1, 0) })
    local v = text(row, value, {
        color = valueKey or "text", size = 12, align = Enum.TextXAlignment.Right,
        pos = UDim2.new(0.5, 0, 0, 0), sizeU = UDim2.new(0.5, 0, 1, 0),
    })
    addRow(list, row)
    return v
end

local function keyRow(list, key, desc)
    local row = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 18) })
    text(row, key, { bold = true, color = "accent", sizeU = UDim2.fromOffset(30, 18) })
    text(row, desc, { pos = UDim2.fromOffset(34, 0), sizeU = UDim2.new(1, -34, 1, 0) })
    addRow(list, row)
end

local function createSlider(list, min, max, getValue, onValue, suffix)
    local holder = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 40) })
    local hit = new("TextButton", {
        BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false, Text = "",
        Size = UDim2.new(1, 0, 0, 20),
    }, holder)
    local trackF = new("Frame", {
        BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.new(1, -8, 0, 6),
    }, hit)
    bind(trackF, "BackgroundColor3", "box")
    stroke(trackF, "boxBorder")
    local fill = new("Frame", { BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0) }, trackF)
    bind(fill, "BackgroundColor3", "accent")
    local thumb = new("Frame", {
        BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 2,
        Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(8, 14),
    }, trackF)
    bind(thumb, "BackgroundColor3", "accent")
    local valueLbl = text(holder, "", {
        color = "accent", align = Enum.TextXAlignment.Center,
        pos = UDim2.fromOffset(0, 22), sizeU = UDim2.new(1, 0, 0, 16),
    })

    local function render()
        local v = getValue()
        local a = (v - min) / (max - min)
        fill.Size = UDim2.new(a, 0, 1, 0)
        thumb.Position = UDim2.new(a, 0, 0.5, 0)
        valueLbl.Text = v .. (suffix or "%")
    end
    local function setAlpha(a)
        local v = math.clamp(math.floor(min + math.clamp(a, 0, 1) * (max - min) + 0.5), min, max)
        if v ~= getValue() then
            onValue(v)
            render()
        end
    end
    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            drag = { kind = "slider", track = trackF, set = setAlpha }
            local m = UserInputService:GetMouseLocation()
            if trackF.AbsoluteSize.X > 0 then
                setAlpha((m.X - trackF.AbsolutePosition.X) / trackF.AbsoluteSize.X)
            end
        end
    end)
    addRow(list, holder)
    render()
    return render
end

-- "select": clique para ir para a proxima opcao
local function createSelect(list, options, getIndex, onPick)
    local btn = new("TextButton", {
        BorderSizePixel = 0, AutoButtonColor = false, Text = "",
        Size = UDim2.new(1, 0, 0, 28),
    })
    bind(btn, "BackgroundColor3", "field")
    stroke(btn, "fieldBorder")
    local lbl = text(btn, "", { pos = UDim2.fromOffset(8, 0), sizeU = UDim2.new(1, -30, 1, 0) })
    text(btn, "v", { color = "muted", size = 12, align = Enum.TextXAlignment.Right, sizeU = UDim2.new(1, -8, 1, 0) })
    local function render() lbl.Text = options[getIndex()] end
    btn.MouseButton1Click:Connect(function()
        onPick(getIndex() % #options + 1)
        render()
    end)
    addRow(list, btn)
    render()
    return render
end

local function createButton(list, str, onClick)
    local btn = new("TextButton", {
        BorderSizePixel = 0, AutoButtonColor = false, Font = FONT, TextSize = 13, Text = str,
        Size = UDim2.new(1, 0, 0, 34),
    })
    bind(btn, "BackgroundColor3", "field")
    bind(btn, "TextColor3", "text")
    stroke(btn, "fieldBorder")
    btn.MouseEnter:Connect(function() btn.TextColor3 = palette.accent end)
    btn.MouseLeave:Connect(function() btn.TextColor3 = palette.text end)
    btn.MouseButton1Click:Connect(onClick)
    addRow(list, btn)
    return btn
end

------------------------------------------------------------------
-- GUI: configuracoes (aplicar tema, escala, opacidade, cursor...)
------------------------------------------------------------------
local function applyOpacity()
    local t = 1 - Settings.opacity / 100
    for _, o in ipairs(opacityTargets) do o.BackgroundTransparency = t end
end

local function cursorTint()
    if Settings.cursorStyle == 2 then return palette.accent end
    if Settings.cursorStyle == 3 then return Color3.fromRGB(70, 70, 70) end
    return Color3.new(1, 1, 1)
end

local function applyCursorStyle()
    local c = cursorTint()
    if cursorPreview then cursorPreview.ImageColor3 = c end
    if capture.cursorImage then capture.cursorImage.ImageColor3 = c end
end
table.insert(paletteHooks, applyCursorStyle)

local function refreshToggle(key)
    local t = toggles[key]
    if t then
        t.box.BackgroundColor3 = State[key] and palette.accent or palette.box
        t.circle.Position = UDim2.fromOffset(State[key] and 20 or 3, 3)
    end
end
table.insert(paletteHooks, function()
    for key in pairs(toggles) do refreshToggle(key) end
end)

local function applyFpsCap(v)
    v = math.clamp(math.floor(v + 0.5), FPS_MIN, FPS_MAX)
    Settings.fps = v
    if setfpscap then pcall(setfpscap, v) end
    return v
end

local function resetSettings()
    applyFpsCap(FPS_DEFAULT)
    Settings.theme, Settings.scale, Settings.opacity = 1, 100, 100
    Settings.accent, Settings.cursorStyle = 1, 1
    setToggle("Watermark", true)
    setToggle("Resizable", true)
    uiScale.Scale = 1
    applyOpacity()
    applyPalette()
    for _, refresh in pairs(uiRefs) do pcall(refresh) end
end

------------------------------------------------------------------
-- GUI: paginas
------------------------------------------------------------------
local pages = {}
local function buildPage(leftTitle, rightTitle)
    local f = new("Frame", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Visible = false,
    }, panelsHolder)
    table.insert(pages, f)
    return makePanel(f, true, leftTitle), makePanel(f, false, rightTitle)
end

local TABS = {
    { "Main", "Movement" }, { "Visuals", "Visuals" }, { "Miscellaneous", "World" },
    { "Miscellaneous", "Settings" }, { "Miscellaneous", "Information" },
}

-- 1. MOVE
do
    local left, right = buildPage("Movement", "Hotkeys")
    toggleRow(left, "Auto Farm 100m", "FlyFarm")
    toggleRow(left, "Speed 300 (X)", "Speed")
    toggleRow(left, "Fly (E)", "Fly")
    toggleRow(left, "Noclip", "Noclip")
    keyRow(right, "B", "open / close menu")
    keyRow(right, "X", "speed 300")
    keyRow(right, "E", "fly")
    hrRow(right)
    noteRow(right, "With the menu open, the character controls are paused and the mouse is free.")
end

-- 2. ESP
do
    local left, right = buildPage("ESP", "Avatar")
    toggleRow(left, "ESP Players", "Players")
    toggleRow(left, "ESP Bots", "Bots")
    labelRow(left, "Players", { raw = Color3.fromRGB(80, 220, 255) })
    labelRow(left, "Bots", { raw = Color3.fromRGB(255, 80, 80) })
    noteRow(left, "Shows name and distance in meters.")
    toggleRow(right, "Headless", "Headless")
    toggleRow(right, "Korblox", "Korblox")
    noteRow(right, "Visual only. Only you can see these changes.")
end

-- 3. WORLD
do
    local left, right = buildPage("Performance", "Misc")
    toggleRow(left, "Fix Lag / Light Boost", "LightBoost")
    noteRow(left, "Lowers shadows, textures and particles. Everything is restored when turned off.")
    hrRow(left)
    labelRow(left, "FPS cap")
    uiRefs.fps = createSlider(left, FPS_MIN, FPS_MAX, function() return Settings.fps end, function(v)
        applyFpsCap(v)
    end, " FPS")
    local presetRow = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 26) })
    local n = #FPS_PRESETS
    for i, value in ipairs(FPS_PRESETS) do
        local b = new("TextButton", {
            BorderSizePixel = 0, AutoButtonColor = false, Font = FONT, TextSize = 11, Text = tostring(value),
            Position = UDim2.new((i - 1) / n, i > 1 and 2 or 0, 0, 0), Size = UDim2.new(1 / n, -2, 1, 0),
        }, presetRow)
        bind(b, "BackgroundColor3", "field")
        bind(b, "TextColor3", "text")
        stroke(b, "fieldBorder")
        b.MouseButton1Click:Connect(function()
            applyFpsCap(value)
            if uiRefs.fps then uiRefs.fps() end
        end)
    end
    addRow(left, presetRow)
    noteRow(left, setfpscap and "Changes the game's FPS limit (30 to 1000)." or "This executor has no setfpscap: the FPS cap cannot be changed.")
    toggleRow(right, "Anti-AFK", "AntiAFK")
    noteRow(right, "Prevents the idle kick.")
end

-- 4. SETTINGS
do
    local left, right = buildPage("General", "Customization")
    toggleRow(left, "Watermark", "Watermark")
    toggleRow(left, "Resizable menu", "Resizable")
    hrRow(left)
    labelRow(left, "Interface theme")
    uiRefs.theme = createSelect(left, THEME_NAMES, function() return Settings.theme end, function(i)
        Settings.theme = i
        applyPalette()
    end)
    labelRow(left, "Menu scale")
    uiRefs.scale = createSlider(left, 75, 150, function() return Settings.scale end, function(v)
        Settings.scale = v
        uiScale.Scale = v / 100
    end)

    labelRow(right, "Accent color")
    do
        local row = new("TextButton", {
            BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false, Text = "",
            Size = UDim2.new(1, 0, 0, 22),
        })
        local sw = new("Frame", {
            BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(35, 14),
        }, row)
        bind(sw, "BackgroundColor3", "accent")
        local hex = text(row, "", { pos = UDim2.fromOffset(43, 0), sizeU = UDim2.new(1, -43, 1, 0) })
        local function render()
            hex.Text = accentHex() .. "  " .. ACCENTS[Settings.accent][1] .. "  (click)"
        end
        row.MouseButton1Click:Connect(function()
            Settings.accent = Settings.accent % #ACCENTS + 1
            applyPalette()
        end)
        table.insert(paletteHooks, render)
        uiRefs.accent = render
        render()
        addRow(right, row)
    end
    labelRow(right, "Menu opacity")
    uiRefs.opacity = createSlider(right, 50, 100, function() return Settings.opacity end, function(v)
        Settings.opacity = v
        applyOpacity()
    end)
    createButton(right, "Reset settings", resetSettings)
end

-- 6. INFO
do
    local left, right = buildPage("About", "Executor features")
    kvRow(left, "Version", VERSION)
    kvRow(left, "Player", LocalPlayer.Name)
    local execName = "unknown"
    if identifyexecutor then
        local okE, n = pcall(identifyexecutor)
        if okE and n then execName = tostring(n) end
    end
    kvRow(left, "Executor", execName)
    kvRow(left, "Place ID", tostring(game.PlaceId))

    local function feature(name, available)
        kvRow(right, name, available and "yes" or "no", available and "accent" or "bad")
    end
    feature("writefile", writefile ~= nil)
    feature("getcustomasset", (getcustomasset or getsynasset) ~= nil)
    feature("gethui", gethui ~= nil)
end

------------------------------------------------------------------
-- GUI: abas (barra lateral)
------------------------------------------------------------------
local tabButtons = {}
local activeTab = 1

local function refreshTabs()
    for i, t in ipairs(tabButtons) do
        local on = i == activeTab
        t.btn.BackgroundTransparency = on and 0 or 1
        t.btn.BackgroundColor3 = palette.tabActive
        t.btn.TextColor3 = on and palette.accent or palette.muted
    end
end
table.insert(paletteHooks, refreshTabs)

local function selectTab(i)
    activeTab = i
    for idx, p in ipairs(pages) do p.Visible = idx == i end
    headingLabel.Text = TABS[i][2]
    refreshTabs()
end

local tabOrder, lastGroup = 0, nil
for i, info in ipairs(TABS) do
    if info[1] ~= lastGroup then
        lastGroup = info[1]
        tabOrder = tabOrder + 1
        local header = text(sidebar, "  " .. info[1], { size = 11, color = "muted", sizeU = UDim2.new(1, 0, 0, 26) })
        header.LayoutOrder = tabOrder
    end
    tabOrder = tabOrder + 1
    local btn = new("TextButton", {
        BorderSizePixel = 0, AutoButtonColor = false, LayoutOrder = tabOrder, Font = FONT, TextSize = 13,
        Text = info[2], TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36),
    }, sidebar)
    new("UICorner", { CornerRadius = UDim.new(0, 6) }, btn)
    new("UIPadding", { PaddingLeft = UDim.new(0, 36) }, btn)
    local icon = dot(btn, "accent", UDim2.new(0, -22, 0.5, 0))
    tabButtons[i] = { btn = btn }
    btn.MouseEnter:Connect(function()
        if i ~= activeTab then
            btn.BackgroundTransparency = 0
            btn.BackgroundColor3 = palette.tabHover
            btn.TextColor3 = palette.text
        end
    end)
    btn.MouseLeave:Connect(refreshTabs)
    btn.MouseButton1Click:Connect(function() selectTab(i) end)
end

------------------------------------------------------------------
-- GUI: watermark e hotkeys (estilo novo, arrastaveis)
------------------------------------------------------------------
local wmFrame, wmLabel, lastFps, refreshWatermark, hkFrame

-- linha de destaque animada no topo dos overlays
local function accentLine(frame)
    local line = new("Frame", {
        BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1),
        Position = UDim2.fromOffset(5, 0), Size = UDim2.new(1, -10, 0, 2),
    }, frame)
    local grad = new("UIGradient", { Offset = Vector2.new(-0.45, 0) }, line)
    local function paint()
        local a = palette.accent
        local dark = Color3.new(a.R * 0.35, a.G * 0.35, a.B * 0.35)
        grad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, dark), ColorSequenceKeypoint.new(0.5, a), ColorSequenceKeypoint.new(1, dark),
        })
    end
    paint()
    table.insert(paletteHooks, paint)
    local tw = TweenService:Create(grad,
        TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
        { Offset = Vector2.new(0.45, 0) })
    table.insert(rgbTweens, tw)
    tw:Play()
end

local function overlayStyle(frame)
    new("UICorner", { CornerRadius = UDim.new(0, 5) }, frame)
    stroke(frame, "border")
    accentLine(frame)
end

-- Watermark
do
    wmFrame = new("Frame", {
        Name = "Watermark", BorderSizePixel = 0, Active = true, AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -15, 0, 15), Size = UDim2.fromOffset(300, 34),
    }, ScreenGui)
    bind(wmFrame, "BackgroundColor3", "bg")
    overlayStyle(wmFrame)
    wmLabel = new("TextLabel", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Font = FONT, TextSize = 12, RichText = true,
        Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 1, 0), Text = "",
        TextXAlignment = Enum.TextXAlignment.Center,
    }, wmFrame)
    bind(wmLabel, "TextColor3", "text")
    makeDraggable(wmFrame, wmFrame)

    local pingStat
    pcall(function() pingStat = Stats.Network.ServerStatsItem["Data Ping"] end)
    lastFps = 0
    function refreshWatermark()
        local ping = 0
        if pingStat then
            pcall(function() ping = math.round(pingStat:GetValue()) end)
        end
        if PingLabel then PingLabel.Text = "Ping " .. ping .. " ms" end
        if not State.Watermark then return end
        local acc = accentHex()
        local sep = '  <font color="#444444">|</font>  '
        wmLabel.Text = '<b>MovementSense<font color="' .. acc .. '">.lol</font></b>' .. sep
            .. '<font color="' .. acc .. '">' .. LocalPlayer.Name .. '</font>' .. sep
            .. lastFps .. ' FPS' .. sep .. ping .. ' ms' .. sep .. os.date("%H:%M")
        wmFrame.Size = UDim2.fromOffset(math.max(280, wmLabel.TextBounds.X + 24), 34)
    end
    table.insert(paletteHooks, refreshWatermark)
    refreshWatermark()
end

-- Hotkeys ("Keybinds")
do
    local ROWS = {
        { "Menu", "B" }, { "Speed", "X", "Speed" }, { "Fly", "E", "Fly" },
        { "Watermark", "F6" }, { "Hotkeys", "F7" },
    }
    hkFrame = new("Frame", {
        Name = "Hotkeys", BorderSizePixel = 0, Active = true,
        Position = UDim2.new(0, 15, 0.45, 0), Size = UDim2.fromOffset(240, 44 + #ROWS * 28),
    }, ScreenGui)
    bind(hkFrame, "BackgroundColor3", "bg")
    overlayStyle(hkFrame)
    text(hkFrame, "Keybinds", { bold = true, size = 14, pos = UDim2.fromOffset(12, 0), sizeU = UDim2.new(1, -24, 0, 35) })
    text(hkFrame, "...", { bold = true, size = 16, color = "muted", align = Enum.TextXAlignment.Right, sizeU = UDim2.new(1, -12, 0, 35) })
    local hkLine = new("Frame", { BorderSizePixel = 0, Position = UDim2.fromOffset(10, 35), Size = UDim2.new(1, -20, 0, 1) }, hkFrame)
    bind(hkLine, "BackgroundColor3", "line")
    local list = new("Frame", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(10, 42), Size = UDim2.new(1, -20, 1, -48),
    }, hkFrame)
    new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, list)

    local names = {}
    for i, r in ipairs(ROWS) do
        local row = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 24) }, list)
        names[i] = text(row, r[1], { size = 12, sizeU = UDim2.new(1, -105, 1, 0) })
        local chip = new("Frame", { BorderSizePixel = 0, Position = UDim2.new(1, -100, 0, 2), Size = UDim2.fromOffset(35, 20) }, row)
        bind(chip, "BackgroundColor3", "panel")
        new("UICorner", { CornerRadius = UDim.new(0, 4) }, chip)
        text(chip, r[2], { bold = true, size = 11, color = "accent", align = Enum.TextXAlignment.Center })
        text(row, "Toggle", { size = 11, color = "muted", align = Enum.TextXAlignment.Right, pos = UDim2.new(1, -60, 0, 0), sizeU = UDim2.fromOffset(60, 24) })
    end
    makeDraggable(hkFrame, hkFrame)

    -- funcoes ligadas ficam com o nome na cor de destaque
    function updateHotkeys()
        for i, r in ipairs(ROWS) do
            names[i].TextColor3 = (r[3] and State[r[3]]) and palette.accent or palette.text
        end
    end
    table.insert(paletteHooks, updateHotkeys)
end

------------------------------------------------------------------
-- Toggles (liga/desliga) e reacoes
------------------------------------------------------------------
function setToggle(key, value)
    State[key] = value
    refreshToggle(key)
    -- Fly e Auto Farm nao rodam juntos
    if value and key == "Fly" and State.FlyFarm then setToggle("FlyFarm", false) end
    if value and key == "FlyFarm" and State.Fly then setToggle("Fly", false) end
    if onChange[key] then pcall(onChange[key], value) end
    if updateHotkeys then updateHotkeys() end
end

onChange.Watermark = function(on)
    wmFrame.Visible = on
    if on then refreshWatermark() end
end
onChange.Resizable = function(on)
    resizeHandle.Visible = on
    if not on and drag and drag.kind == "resize" then drag = nil end
end
-- (Headless, Korblox, LightBoost e Bots sao ligados mais abaixo, junto das funcoes)

for key in pairs(toggles) do refreshToggle(key) end
applyOpacity()
applyCursorStyle()
selectTab(1)
updateHotkeys()

local mobile = {}
local function setMenuVisible(visible)
    MainFrame.Visible = visible
    if capture.set then capture.set(visible) end
    if mobile.refresh then mobile.refresh() end
end

------------------------------------------------------------------
-- Botao de menu (arrastavel; clique/toque abre e fecha o menu). Sempre ativo.
------------------------------------------------------------------
do
    local button = new("TextButton", {
        Name = "MobileToggle", Size = UDim2.fromOffset(58, 58), Position = UDim2.fromOffset(20, 80),
        BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 50, Active = true,
    }, ScreenGui)
    bind(button, "BackgroundColor3", "panel")
    new("UICorner", { CornerRadius = UDim.new(0, 10) }, button)
    stroke(button, "border")
    local function lbl(str, y, h, size, key, font)
        local l = new("TextLabel", {
            BackgroundTransparency = 1, Text = str, TextSize = size, Font = font or FONT,
            Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, h), ZIndex = 51,
        }, button)
        bind(l, "TextColor3", key)
        return l
    end
    lbl("• • •", 3, 10, 10, "muted")
    lbl("MS", 12, 30, 24, "accent", FONT_BOLD)
    local label = lbl("MENU", 43, 12, 9, "text")

    local bar = new("Frame", {
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
        Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 0, 2), ZIndex = 52,
    }, button)
    local grad = new("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, RGB_COLORS[1]),
            ColorSequenceKeypoint.new(0.5, RGB_COLORS[2]),
            ColorSequenceKeypoint.new(1, RGB_COLORS[3]),
        }),
    }, bar)
    local tw = TweenService:Create(grad, TweenInfo.new(3, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
        { Rotation = 360 })
    table.insert(rgbTweens, tw)
    tw:Play()

    function mobile.refresh()
        pcall(function() label.Text = MainFrame.Visible and "CLOSE" or "MENU" end)
    end
    mobile.refresh()

    local dragging, moved, activeInput, startPos, startOff = false, false, nil, nil, nil
    button.InputBegan:Connect(function(input)
        local t = input.UserInputType
        if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
            dragging, moved, activeInput = true, false, input
            startPos = Vector2.new(input.Position.X, input.Position.Y)
            startOff = Vector2.new(button.Position.X.Offset, button.Position.Y.Offset)
        end
    end)
    track(UserInputService.InputChanged:Connect(function(input)
        if not dragging then return end
        local t = input.UserInputType
        if t == Enum.UserInputType.Touch then
            if input ~= activeInput then return end
        elseif t ~= Enum.UserInputType.MouseMovement then
            return
        end
        local delta = Vector2.new(input.Position.X, input.Position.Y) - startPos
        if delta.Magnitude > 6 then moved = true end
        if moved then
            local screen = ScreenGui.AbsoluteSize
            button.Position = UDim2.fromOffset(
                math.clamp(startOff.X + delta.X, 0, math.max(0, screen.X - 58)),
                math.clamp(startOff.Y + delta.Y, 0, math.max(0, screen.Y - 58)))
        end
    end))
    track(UserInputService.InputEnded:Connect(function(input)
        if not dragging then return end
        local t = input.UserInputType
        if t == Enum.UserInputType.Touch then
            if input ~= activeInput then return end
        elseif t ~= Enum.UserInputType.MouseButton1 then
            return
        end
        dragging, activeInput = false, nil
        if not moved then setMenuVisible(not MainFrame.Visible) end
    end))
end


------------------------------------------------------------------
-- Funcoes ligadas aos botoes
------------------------------------------------------------------
onChange.Headless = function(on)
    if not on then headCos.restore() end
end
onChange.Korblox = function(on)
    if not on then removeKorblox() end
end
onChange.LightBoost = setLightBoost
onChange.Bots = function(on)
    if on then scanBots() end
end

------------------------------------------------------------------
-- LOOPS
------------------------------------------------------------------
local fpsFrames, fpsElapsed = 0, 0
local espElapsed = 0
local ESP_INTERVAL = 1 / 15 -- o ESP atualiza ~15x por segundo (nao precisa de todo frame)

-- Visual: FPS, watermark e ESP
track(RunService.RenderStepped:Connect(function(dt)
    fpsFrames = fpsFrames + 1
    fpsElapsed = fpsElapsed + dt
    if fpsElapsed >= 0.5 then
        lastFps = math.round(fpsFrames / fpsElapsed)
        fpsFrames, fpsElapsed = 0, 0
        FpsLabel.Text = lastFps .. " FPS"
        refreshWatermark()
    end

    if State.Players or State.Bots or next(espGuis) then
        espElapsed = espElapsed + dt
        if espElapsed >= ESP_INTERVAL then
            espElapsed = 0
            updateEsp()
        end
    end
end))

-- Speed + Fly
track(RunService.RenderStepped:Connect(function()
    local hum = getHum()
    if hum then
        if hum.WalkSpeed ~= SPEED_VALUE then origSpeed = hum.WalkSpeed end
        if State.Speed then
            if hum.MoveDirection.Magnitude > 0 then
                hum.WalkSpeed = SPEED_VALUE
            else
                hum.WalkSpeed = origSpeed
            end
            speedApplied = true
        elseif speedApplied then
            hum.WalkSpeed = origSpeed
            speedApplied = false
        end
    end

    if State.Fly then
        local hrp = getHrp()
        if hrp and hum then
            ensureFly(hrp)
            flyActive = true
            hum.PlatformStand = true
            local cam = workspace.CurrentCamera
            local dir = Vector3.zero
            if not UserInputService:GetFocusedTextBox() and not capture.active then
                if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + cam.CFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - cam.CFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - cam.CFrame.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + cam.CFrame.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir = dir + Vector3.new(0, 1, 0) end
                if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then dir = dir - Vector3.new(0, 1, 0) end
            end
            if dir.Magnitude > 0 then dir = dir.Unit end
            flyLV.VectorVelocity = dir * FLY_SPEED
            flyAO.CFrame = cam.CFrame
        end
    elseif flyActive or flyAtt then
        destroyFly()
    end
end))

-- Noclip + Auto Farm (fisica)
track(RunService.Stepped:Connect(function()
    local collideOff = State.Noclip or State.FlyFarm
    if collideOff then
        for _, part in ipairs(charParts) do
            if part.Parent then
                if collideOrig[part] == nil then collideOrig[part] = part.CanCollide end
                part.CanCollide = false
            end
        end
    elseif next(collideOrig) then
        restoreCollisions()
    end

    if State.FlyFarm then
        local hrp = getHrp()
        if hrp then
            if not farmTargetY then farmTargetY = hrp.Position.Y + FARM_HEIGHT end
            ensureFarm(hrp)
            hrp.CFrame = CFrame.new(hrp.Position.X, farmTargetY, hrp.Position.Z) * hrp.CFrame.Rotation
        end
    elseif farmTargetY or farmLV then
        destroyFarm()
    end
end))

-- Headless / Korblox (reaplica todo frame, o jogo pode resetar)
track(RunService.RenderStepped:Connect(applyCosmetics))

-- Personagem (respawn)
track(LocalPlayer.CharacterAdded:Connect(function(char)
    farmTargetY = nil
    headCos.clear()
    legCos.clear()
    resetKorbloxState()
    indexCharacter(char)
end))
if LocalPlayer.Character then indexCharacter(LocalPlayer.Character) end

-- Bots: registra novos Humanoids em qualquer lugar do workspace
track(workspace.DescendantAdded:Connect(registerBotFromDescendant))

-- Anti-AFK
track(LocalPlayer.Idled:Connect(function()
    if State.AntiAFK then
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new(0, 0))
        end)
    end
end))

-- Teclas: B (menu), X (speed), E (fly)
track(UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.B then
        setMenuVisible(not MainFrame.Visible)
    elseif input.KeyCode == Enum.KeyCode.X then
        setToggle("Speed", not State.Speed)
    elseif input.KeyCode == Enum.KeyCode.E then
        setToggle("Fly", not State.Fly)
    elseif input.KeyCode == Enum.KeyCode.F6 then
        setToggle("Watermark", not State.Watermark)
    elseif input.KeyCode == Enum.KeyCode.F7 then
        if hkFrame then hkFrame.Visible = not hkFrame.Visible end
    end
end))

------------------------------------------------------------------
-- INPUT CAPTURE
-- Menu aberto: cursor livre (com a seta propria), interface interativa
-- e controles do personagem suspensos.
-- Menu fechado: cursor e controles voltam como estavam.
-- Roda isolado (task.spawn + pcall): se algo aqui falhar ou travar,
-- o resto do script (menu, B, RGB, watermark...) continua normal.
------------------------------------------------------------------
task.spawn(function()
    local ok, err = pcall(function()
        local ContextActionService = cloneref(game:GetService("ContextActionService"))

        -- Seta customizada (PNG 48x60 gerado do SVG, embutido em base64)
        local CURSOR_B64 = "iVBORw0KGgoAAAANSUhEUgAAADAAAAA8CAYAAAAgwDn8AAAGtElEQVR4AexaW0icRxQ+G2MwppFAxEjyIKQVUkPaWshDbKMWQ/UhNsX0KaW+NBBoQy9IkpI0Zm0TmtSmlyR9si8tpKUXfRCkWLxV8VJRqdqqBRVEBKvFWmlBoWi/b9iZjuu/6+6/u65Cwvn+OXP+mfnPt3M5M2O2yRb/ZxN4YitysQm8AwLVwB5gy4hNgE6X4DEM5AJbQmwCKz6P05H+CHwEbHqxCfg7+wYM/cCjwKYVm4DuAdvZx5AZAt4ENqXYBDzaw76+Pjl69KjOMv0QDw4rDi+om0dsAsarjIwM6ezslIqKCtm+fbu2c2JzgnOia1vcU5uA6YGVlRVJSEiQ8vJy6e7uloMHD2pHucRyqf0ChoeAuItNwNGZ7OxsGRwclLNnz9rvX0LmFyAHiKusS4DeJScnS1VVldTW1srevXtpIjLwaAPeAxKBuEhIBLRnxcXFMjQ0JAUFBdrE+m8h0wtkAhsudCCsj6alpUlDQ4PcvXtXdu7cqesegcKY8SrSDZWwCWjvzp8/L/39/XLkCH1XVrK5B60BSAM2RFwToHeZmZnS29srly5dkm3bTFMFeMfgV4w05mK+6vZLiYmJcvPmTWlra5MDBw7oZjjTa5H5DEgGYiYRE9Ce5eTkqAl+5swZbWL6Mh6DwKqwjnzUJGoE6FFKSorcv39fqqurhTptAKNgJ1IvkABEVaJKQHtWUlKieoO94rPR8WvQSYSEoEZHYkKArnE+cF7cunVLduzYQRPBoTQAZVVYR961hEEg/G9wZbp48aL09PQIVyxfC7uQVgGc5JzsUN1LTAlotxgrBgYGhLFD25BymeVyWwTdtWwIAXqXlJSkojejOKM5bQAD3vdIPwWSgLBlwwhoz7iP4n6K+yptQ/oKwLmRjTQs2XAC9I47Wu5sucPdtYtTglbhZvAnaJeBkP0KuSAajbrwjMG5wTOHr3Fuy29A5zad23WowSWuBOgaT3s89fH0x1MgbQAPShxSpdCDiiMBj8ecLoNWDvRyampKvF5vyLh+/bp4PB45ceKE3WQKMp8D3wJ7AEexCZhrFY8nMgIMYnV1depSgBcDoaK+vt7JyRdg/BVYxQ55JTYB4/Xy8rJ6Gcnjzp07kVT3r7sfhh8A3haasI682ARMDzCC8mUw8KDf2toasMixY8fk1KlT9nseOytgcAtePv+F+s8BRmwCIffAyMiI5Ofnq4OMaclBqaysVNczvldcJtktXuQjwXeob8QmEFIPDA8PS25urszNzUlXV5c6H5vW/BTuf86dO6etnJTckep8VFKbwLoN0vm8vDyZnZ01Za9dC+4TJ/Du3bt1+degPAxETWwCQYcQh42/8/Sio6NDGhsbqToiNTXVf6h94FjQpdEmEHAIOfzyo/je24CS9XqhrKxM9u/nQqKKP4/n00BUxCbg2AP6l5+ZmdEfHIdCB3gjNwZd2tvbpampiaojuBO9cYM7BPP6E6NFqNgE1jQ1OjqqJqw15n9DIYb535EyWJheuHLlCkyBpbS0VA4fPqwLPAll1ekfeVcSkACdP378uD1h6Tx/eTqvP/YNFF65qxWpubkZWWdhbLl3j/de5n0lNFdnANQzYhMwc2BsbEzo/PT0tC7IUE7n/9AGX8peYGBS2cuXuRNWquODsaOoqEi/46R4XWfcpjYB00ZhYaFYzvPOk3/c8Hdel/8aCgmqXggWnVFObt++zUSD4y5VZ9ykNgEziefn53VbP0N5BpgDgsm7+qVakXTGIc3KyrL/1sAAwajsUDI0k02Aw8Guxb0Lnf/TNgbQ2Qv8g4e0tLSoVSlAOWXm9tm62eaNNrcZ6l24D5uA6QE00g3wktZ0BfLrCTdbqgwPJ0oJ8Ni3b59/cHs/QNF1zTYBXZi3Z3SeOz9tCyXlwUPNBcYERuhglS5cuCDp6em6CIPbUzoTTmoT4CrUjsrPAn8DbsSM5/V6gSR5s2195GNLD1m1CbShViHg1nlUFW511Vzg/ogRmkYb4+PjcvLkSeG1yuTkpH7F9ZqHFZ0PObUJcH37J+SagQuaFcnr9ZpSi4uLcvXqVeEqxOOm78W/SPlHdE7iL6GHLTaBsCsHqGCiM2/heGaoqamRQ4cOCVefpaUlXY3HuceRKQNc93osCMAfKeeDYFA8ffq0TExMMEtwK/IilDyAd6NI3EusCHAuqBVpYWHB9o7D5REYXA0X1FsjsSLAD/0/AUT4H0WyYIxouKD+GoklAfYCDwncNufjy2rXijSqEksCdJQB8SsqsUKsCcTKb9PuAwLmp4iT8qAH4vTDm8/+BwAA///V08oOAAAABklEQVQDACBeyIiQMpG+AAAAAElFTkSuQmCC"
        local CURSOR_SIZE = Vector2.new(24, 30)
        local CURSOR_TIP = Vector2.new(2, 2) -- ponta da seta dentro da imagem

        local B64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        local function b64decode(data)
            local lookup = {}
            for i = 1, #B64_CHARS do
                lookup[string.byte(B64_CHARS, i)] = i - 1
            end
            local out, n = {}, 0
            local buffer, bits = 0, 0
            for i = 1, #data do
                local v = lookup[string.byte(data, i)]
                if v then
                    buffer = buffer * 64 + v
                    bits = bits + 6
                    if bits >= 8 then
                        bits = bits - 8
                        local byte = math.floor(buffer / 2 ^ bits)
                        buffer = buffer % 2 ^ bits
                        n = n + 1
                        out[n] = string.char(byte)
                    end
                end
            end
            return table.concat(out)
        end

        local function loadCursorAsset()
            local getAsset = getcustomasset or getsynasset
            if not (writefile and getAsset) then return nil end
            local okAsset, result = pcall(function()
                writefile("MovementSense_cursor.png", b64decode(CURSOR_B64))
                return getAsset("MovementSense_cursor.png")
            end)
            if okAsset and result and result ~= "" then return result end
            return nil
        end

        -- GUI do cursor (acima de tudo, mesma origem do GetMouseLocation)
        do
            local hui = gethui and gethui()
            for _, parent in ipairs({ CoreGui, hui }) do
                if parent then
                    local old = parent:FindFirstChild("BaconCursorGui")
                    if old then old:Destroy() end
                end
            end
        end

        local CursorGui = Instance.new("ScreenGui")
        CursorGui.Name = "BaconCursorGui"
        CursorGui.ResetOnSpawn = false
        CursorGui.IgnoreGuiInset = true
        CursorGui.DisplayOrder = 2000000000
        CursorGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        CursorGui.Enabled = false
        CursorGui.Parent = ScreenGui.Parent

        local cursorImage = Instance.new("ImageLabel")
        cursorImage.Name = "Cursor"
        cursorImage.BackgroundTransparency = 1
        cursorImage.Size = UDim2.fromOffset(CURSOR_SIZE.X, CURSOR_SIZE.Y)
        cursorImage.ZIndex = 100
        cursorImage.Visible = false
        cursorImage.Parent = CursorGui
        capture.cursorImage = cursorImage
        applyCursorStyle()

        local cursorAsset = nil -- cursor customizado removido: usa a seta padrao do sistema
        if cursorAsset then
            cursorImage.Image = cursorAsset
            if cursorPreview then cursorPreview.Image = cursorAsset end
        else
        end

        -- Botao invisivel com Modal: ajuda a soltar o mouse em jogos que travam o cursor
        local modalButton = Instance.new("TextButton")
        modalButton.Name = "MouseUnlock"
        modalButton.Size = UDim2.fromOffset(0, 0)
        modalButton.BackgroundTransparency = 1
        modalButton.Text = ""
        modalButton.Parent = MainFrame

        -- Teclas e cliques bloqueados para o jogo enquanto o menu esta aberto
        local SINK_ACTION = "MovementSenseSink"
        local sinkInputs = {
            Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
            Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right,
            Enum.KeyCode.Space, Enum.KeyCode.ButtonA,
            Enum.UserInputType.MouseButton1, Enum.UserInputType.MouseButton2,
            Enum.UserInputType.MouseWheel,
        }
        local function sinkInput()
            return Enum.ContextActionResult.Sink
        end

        local function getControls()
            local okC, controls = pcall(function()
                local scripts = LocalPlayer:FindFirstChild("PlayerScripts")
                local module = scripts and scripts:FindFirstChild("PlayerModule")
                if not module then return nil end
                return require(module):GetControls()
            end)
            if okC then return controls end
            return nil
        end

        local function customCursorShown()
            return State.CustomCursor and cursorAsset ~= nil and cursorImage.IsLoaded
        end

        -- Roda varias vezes por frame para vencer scripts do jogo que travam o mouse
        local function enforce()
            if not capture.active then return end
            UserInputService.MouseBehavior = Enum.MouseBehavior.Default
            if customCursorShown() then
                UserInputService.MouseIconEnabled = false
                local m = UserInputService:GetMouseLocation()
                cursorImage.Position = UDim2.fromOffset(m.X - CURSOR_TIP.X, m.Y - CURSOR_TIP.Y)
                cursorImage.Visible = true
            else
                -- seta customizada indisponivel: garante a seta padrao visivel
                UserInputService.MouseIconEnabled = true
                UserInputService.MouseIcon = ""
                cursorImage.Visible = false
            end
        end

        local function setCapture(on)
            if capture.active == on then return end
            capture.active = on

            if on then
                capture.prevBehavior = UserInputService.MouseBehavior
                capture.prevIconEnabled = UserInputService.MouseIconEnabled
                capture.prevMouseIcon = UserInputService.MouseIcon

                CursorGui.Enabled = true
                pcall(function() modalButton.Modal = true end)
                enforce()

                -- bloqueia teclas de movimento/pulo e cliques para o jogo
                pcall(function()
                    ContextActionService:BindActionAtPriority(
                        SINK_ACTION, sinkInput, false,
                        Enum.ContextActionPriority.High.Value,
                        table.unpack(sinkInputs)
                    )
                end)

                local hum = getHum()
                if hum then pcall(function() hum:Move(Vector3.zero) end) end

                -- suspende os controles padrao do Roblox (em outra thread: o require pode demorar)
                task.spawn(function()
                    local controls = getControls()
                    if controls and capture.active then
                        pcall(function() controls:Disable() end)
                        capture.controls = controls
                    end
                end)
            else
                CursorGui.Enabled = false
                cursorImage.Visible = false
                pcall(function() modalButton.Modal = false end)
                pcall(function() ContextActionService:UnbindAction(SINK_ACTION) end)

                if capture.controls then
                    pcall(function() capture.controls:Enable() end)
                    capture.controls = nil
                end

                -- cursor volta como o jogo tinha deixado (travado, se era o caso)
                pcall(function()
                    UserInputService.MouseBehavior = capture.prevBehavior or Enum.MouseBehavior.Default
                    UserInputService.MouseIconEnabled = capture.prevIconEnabled ~= false
                    UserInputService.MouseIcon = capture.prevMouseIcon or ""
                end)
            end
        end

        pcall(function() RunService:UnbindFromRenderStep("MovementSenseCapture") end)
        RunService:BindToRenderStep("MovementSenseCapture", Enum.RenderPriority.Last.Value, enforce)
        local conns = {
            RunService.RenderStepped:Connect(enforce),
            RunService.Heartbeat:Connect(enforce),
        }

        capture.set = setCapture
        capture.cleanup = function()
            for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
            pcall(function() modalButton:Destroy() end)
            pcall(function() CursorGui:Destroy() end)
        end

        setCapture(MainFrame.Visible) -- o menu comeca aberto

        -- mostra na aba INFO se a seta customizada carregou
        task.spawn(function()
            if not cursorAsset then
                if cursorStatus then cursorStatus.Text = "unavailable"; cursorStatus.TextColor3 = palette.bad end
                return
            end
            local t0 = os.clock()
            while not cursorImage.IsLoaded and os.clock() - t0 < 4 do task.wait(0.1) end
            if cursorStatus then
                cursorStatus.Text = cursorImage.IsLoaded and "loaded" or "not loaded"
                cursorStatus.TextColor3 = cursorImage.IsLoaded and palette.accent or palette.bad
            end
        end)
        print("[MovementSense] Input Capture pronto | seta customizada:", cursorAsset ~= nil)
    end)
    if not ok then
        warn("[MovementSense] Input Capture falhou: " .. tostring(err))
    end
end)

------------------------------------------------------------------
-- CLEANUP (chamado automaticamente ao re-executar)
------------------------------------------------------------------
local cleaned = false
local function cleanup()
    if cleaned then return end
    cleaned = true
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    for _, t in ipairs(rgbTweens) do pcall(function() t:Cancel() end) end
    if charConn then pcall(function() charConn:Disconnect() end) end
    pcall(setLightBoost, false)
    headCos.restore()
    removeKorblox()
    destroyFly()
    destroyFarm()
    restoreCollisions()
    local hum = getHum()
    if hum and speedApplied then hum.WalkSpeed = origSpeed end
    for model in pairs(espGuis) do removeEsp(model) end
    pcall(function() RunService:UnbindFromRenderStep("MovementSenseCapture") end)
    if capture.set then pcall(capture.set, false) end
    if capture.cleanup then pcall(capture.cleanup) end
    if mobile.gui then pcall(function() mobile.gui:Destroy() end) end
    if avatarFx.remove then pcall(avatarFx.remove) end
    ScreenGui:Destroy()
    getgenv().BaconCleanup = nil
end
getgenv().BaconCleanup = cleanup
