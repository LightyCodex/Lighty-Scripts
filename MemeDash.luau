-- MovementSense V4.2.1 - MemeDash (Stability, Hotkeys & HUD Polish)
-- Menu estilo Neverlose, Input Capture, HUD (watermark, keybinds, botoes na tela) com posicoes salvas,
-- Movement FX, Progressao cosmetica (XP, ranks, Mastery, conquistas, titulos) e preferencias visuais.
-- Tudo o que e cosmetico e salvo por jogador em MovementSense_data/<UserId>/. Nada altera a fisica do jogo.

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
local VERSION = "V4.2.1"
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
    Headless = false, Korblox = false, Jump = false, AutoJump = false, AntiBot = false,
    -- mostrar botao na tela
    BtnSpeed = true, BtnFly = true, BtnNoclip = true, BtnJump = true, BtnAutoJump = true,
    -- configuracoes do menu
    Watermark = true, CustomCursor = false, Resizable = true,
    -- Movement FX (somente visual)
    MovementFX = true, FXSound = true, FXPoints = true, FXCombo = true,
    -- Ranked (cosmetico)
    RankAnim = true, RankSound = true, RankWatermark = true,
    AchAnim = true, AchSound = true, TitleWatermark = true,
    -- dados cosmeticos: salvar/carregar automatico (ligado por padrao)
    AutoSaveProgress = true, AutoSavePrefs = true, AutoLoadPrefs = true,
}

-- tecla do menu (personalizavel; atalhos fixos: X speed, E fly, F6 watermark, F7 painel de keybinds)
local Keybinds = {
    default = Enum.KeyCode.B, menu = Enum.KeyCode.B, capturing = false, message = "", button = false,
    reserved = {
        [Enum.KeyCode.Escape] = "cancel", [Enum.KeyCode.X] = "Speed", [Enum.KeyCode.E] = "Fly",
        [Enum.KeyCode.F6] = "Watermark", [Enum.KeyCode.F7] = "Keybinds panel",
        [Enum.KeyCode.W] = "movement", [Enum.KeyCode.A] = "movement", [Enum.KeyCode.S] = "movement",
        [Enum.KeyCode.D] = "movement", [Enum.KeyCode.Space] = "movement", [Enum.KeyCode.LeftShift] = "movement",
        [Enum.KeyCode.Slash] = "chat", [Enum.KeyCode.Tab] = "player list",
    },
    check = function() return true, "" end, set = function() end, reset = function() end,
    refresh = function() end, flash = function() end, begin = function() end,
    cancel = function() end, onKey = function() end,
}

-- valores ajustaveis pelos sliders
local Tuning = { speed = SPEED_VALUE, fly = FLY_SPEED, jump = 50, antiRange = 50, fxVolume = 60, fxDuration = 2, rankVolume = 70, achVolume = 70 }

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
    if flyLV then flyLV:Destroy(); flyLV = nil end
    if flyAO then flyAO:Destroy(); flyAO = nil end
    if flyAtt then flyAtt:Destroy(); flyAtt = nil end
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
    if farmLV then farmLV:Destroy(); farmLV = nil end
    if farmAtt then farmAtt:Destroy(); farmAtt = nil end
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
    if lbConn then lbConn:Disconnect(); lbConn = nil end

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
-- usa a tela inteira (inclusive a faixa da barra superior); so as areas reservadas do aparelho (notch) ficam de fora
if not pcall(function() ScreenGui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end) then
    ScreenGui.IgnoreGuiInset = true
end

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


local Settings = { theme = 1, scale = 100, opacity = 100, accent = 1, cursorStyle = 1, fps = 240, fxColor = 1 }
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

-- HUD: elementos arrastaveis (watermark, hotkeys, botoes na tela, botao do menu).
-- Posicoes salvas como FRACAO da tela livre (0..1), entao se adaptam a qualquer resolucao
-- e nunca ficam fora da tela.
local HUD = { items = {}, frames = {}, lastSize = Vector2.new(0, 0) }

function HUD.screen(): Vector2
    local s = ScreenGui.AbsoluteSize
    if s.X < 1 or s.Y < 1 then
        local c = workspace.CurrentCamera
        s = c and c.ViewportSize or Vector2.new(1280, 720)
    end
    return s
end
function HUD.size(frame: GuiObject, ps: Vector2): Vector2
    local z = frame.Size
    return Vector2.new(z.X.Scale * ps.X + z.X.Offset, z.Y.Scale * ps.Y + z.Y.Offset)
end
function HUD.topLeft(frame: GuiObject, ps: Vector2, size: Vector2): Vector2
    local p, a = frame.Position, frame.AnchorPoint
    return Vector2.new(p.X.Scale * ps.X + p.X.Offset - a.X * size.X, p.Y.Scale * ps.Y + p.Y.Offset - a.Y * size.Y)
end
function HUD.frac(v: number, total: number, size: number): number
    return math.clamp(v / math.max(1, total - size), 0, 1)
end

-- empurra o elemento para dentro da tela, mantendo a ancora e o tipo de posicao
function HUD.clamp(frame: GuiObject)
    local ps = HUD.screen()
    local size = HUD.size(frame, ps)
    local tl = HUD.topLeft(frame, ps, size)
    local dx = math.clamp(tl.X, 0, math.max(0, ps.X - size.X)) - tl.X
    local dy = math.clamp(tl.Y, 0, math.max(0, ps.Y - size.Y)) - tl.Y
    if dx ~= 0 or dy ~= 0 then
        local p = frame.Position
        frame.Position = UDim2.new(p.X.Scale, p.X.Offset + dx, p.Y.Scale, p.Y.Offset + dy)
    end
end

-- coloca o canto superior esquerdo em (x, y) ja limitado a tela (ancora 0,0, posicao em pixels)
function HUD.place(frame: GuiObject, x: number, y: number, ps: Vector2, size: Vector2)
    frame.AnchorPoint = Vector2.new(0, 0)
    frame.Position = UDim2.fromOffset(
        math.floor(math.clamp(x, 0, math.max(0, ps.X - size.X)) + 0.5),
        math.floor(math.clamp(y, 0, math.max(0, ps.Y - size.Y)) + 0.5))
end

function HUD.register(name: string, frame: GuiObject)
    local item = { name = name, frame = frame, pos0 = frame.Position, anchor0 = frame.AnchorPoint, custom = false }
    HUD.items[name] = item
    HUD.frames[frame] = item
    if HUD.lastSize.X < 1 then HUD.lastSize = HUD.screen() end
    HUD.clamp(frame)
end

-- marca como "movido pelo jogador" (so esses entram no arquivo)
function HUD.touch(frame: GuiObject)
    local item = HUD.frames[frame]
    if item then item.custom = true end
end

-- fim do arraste: limita a tela e guarda em pixels com ancora 0,0
function HUD.commit(frame: GuiObject)
    local item = HUD.frames[frame]
    if not item then return end
    item.custom = true
    local ps = HUD.screen()
    local size = HUD.size(frame, ps)
    local tl = HUD.topLeft(frame, ps, size)
    HUD.place(frame, tl.X, tl.Y, ps, size)
end

-- tela mudou de tamanho (rotacao, janela): mantem a posicao proporcional e dentro da tela
function HUD.relayout()
    local ps = HUD.screen()
    local old = HUD.lastSize
    for _, item in pairs(HUD.items) do
        local frame = item.frame
        local size = HUD.size(frame, ps)
        if item.custom and old.X >= 1 and old.Y >= 1 then
            local osz = HUD.size(frame, old)
            local tl = HUD.topLeft(frame, old, osz)
            HUD.place(frame, HUD.frac(tl.X, old.X, osz.X) * math.max(0, ps.X - size.X),
                HUD.frac(tl.Y, old.Y, osz.Y) * math.max(0, ps.Y - size.Y), ps, size)
        else
            HUD.clamp(frame)
        end
    end
    HUD.lastSize = ps
end

function HUD.collect()
    local out = {}
    local ps = HUD.screen()
    for name, item in pairs(HUD.items) do
        if item.custom then
            local size = HUD.size(item.frame, ps)
            local tl = HUD.topLeft(item.frame, ps, size)
            out[name] = {
                x = math.floor(HUD.frac(tl.X, ps.X, size.X) * 10000 + 0.5) / 10000,
                y = math.floor(HUD.frac(tl.Y, ps.Y, size.Y) * 10000 + 0.5) / 10000,
            }
        end
    end
    return out
end

function HUD.restore(data)
    local ps = HUD.screen()
    for name, v in pairs(data) do
        local item = HUD.items[name]
        if item and type(v) == "table" and type(v.x) == "number" and type(v.y) == "number" then
            local size = HUD.size(item.frame, ps)
            item.custom = true
            HUD.place(item.frame, v.x * math.max(0, ps.X - size.X), v.y * math.max(0, ps.Y - size.Y), ps, size)
        end
    end
    HUD.lastSize = ps
end

function HUD.reset()
    for _, item in pairs(HUD.items) do
        item.custom = false
        item.frame.AnchorPoint = item.anchor0
        item.frame.Position = item.pos0
    end
    HUD.relayout()
end

track(ScreenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() HUD.relayout() end))

-- Arrastar / redimensionar / sliders (um unico par de eventos globais)
local drag = nil

-- posicao inicial do ponteiro: mouse (botao esquerdo) ou toque. Devolve posicao e o InputObject do toque.
function HUD.pointer(input)
    local t = input.UserInputType
    if t == Enum.UserInputType.MouseButton1 then
        return UserInputService:GetMouseLocation(), nil
    elseif t == Enum.UserInputType.Touch then
        return Vector2.new(input.Position.X, input.Position.Y), input
    end
    return nil, nil
end

local function makeDraggable(target, handle)
    handle.Active = true
    handle.InputBegan:Connect(function(input)
        local pos, touch = HUD.pointer(input)
        if pos then
            drag = { kind = "move", target = target, touch = touch, startMouse = pos, startPos = target.Position }
        end
    end)
end

-- Estado do Input Capture (a logica fica no fim do script, isolada com pcall)
local capture: any = { active = false }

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
    -- telas pequenas (mobile): escala inicial para a janela caber na tela
    local fit = math.min(vp.X * 0.96 / startW, vp.Y * 0.92 / startH)
    if fit < 1 then
        Settings.scale = math.clamp(math.floor(fit * 100), 50, 100)
        uiScale.Scale = Settings.scale / 100
        MainFrame.Position = UDim2.fromOffset(math.max(8, math.floor((vp.X - startW * uiScale.Scale) / 2)),
            math.max(8, math.floor((vp.Y - startH * uiScale.Scale) / 2)))
    end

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
    sidebar = new("ScrollingFrame", {
        BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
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
        if not State.Resizable then return end
        local pos, touch = HUD.pointer(input)
        if pos then
            drag = { kind = "resize", touch = touch, startMouse = pos, startSize = MainFrame.AbsoluteSize }
        end
    end)
end

-- eventos globais: arrastar janela, redimensionar e sliders
track(UserInputService.InputChanged:Connect(function(input)
    if not drag then return end
    local ut = input.UserInputType
    local m
    if drag.touch then
        if ut ~= Enum.UserInputType.Touch or input ~= drag.touch then return end
        m = Vector2.new(input.Position.X, input.Position.Y)
    else
        if ut ~= Enum.UserInputType.MouseMovement then return end
        m = UserInputService:GetMouseLocation()
    end
    if drag.kind == "move" then
        local d = m - drag.startMouse
        local p = drag.startPos
        drag.target.Position = UDim2.new(p.X.Scale, p.X.Offset + d.X, p.Y.Scale, p.Y.Offset + d.Y)
        if HUD.frames[drag.target] then HUD.clamp(drag.target) end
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
    if not drag then return end
    local t = input.UserInputType
    if drag.touch then
        if t ~= Enum.UserInputType.Touch or input ~= drag.touch then return end
    elseif t ~= Enum.UserInputType.MouseButton1 then
        return
    end
    if drag.kind == "move" and HUD.frames[drag.target] then HUD.commit(drag.target) end
    if drag.scroller then drag.scroller.ScrollingEnabled = true end
    drag = nil
end))

------------------------------------------------------------------
-- GUI: paineis e linhas
------------------------------------------------------------------
local toggles = {}
local onChange = {}
local updateHotkeys
local refreshScreenButtons
local setToggle
local uiRefs = {}
local cursorPreview = nil
local cursorStatus = nil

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
        local m, touch = HUD.pointer(input)
        if m then
            -- no toque, a lista nao rola enquanto o slider e arrastado
            local scroller = touch and trackF:FindFirstAncestorOfClass("ScrollingFrame") or nil
            if scroller then scroller.ScrollingEnabled = false end
            drag = { kind = "slider", track = trackF, set = setAlpha, touch = touch, scroller = scroller }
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

local function createTextBox(list, placeholder)
    local box = new("TextBox", {
        BorderSizePixel = 0, Font = FONT, TextSize = 13, Text = "", PlaceholderText = placeholder,
        ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
        Size = UDim2.new(1, 0, 0, 28),
    })
    bind(box, "BackgroundColor3", "field")
    bind(box, "TextColor3", "text")
    bind(box, "PlaceholderColor3", "muted")
    stroke(box, "fieldBorder")
    new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, box)
    addRow(list, box)
    return box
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
-- STORE: arquivos por jogador (MovementSense_data/<UserId>/), com checksum,
-- backup do ultimo estado bom, copia do arquivo corrompido e status REAL do salvamento.
------------------------------------------------------------------
local Store = {}
do
    local HttpService = cloneref(game:GetService("HttpService"))
    local ROOT = "MovementSense_data"
    local SCHEMA, KEEP_BACKUPS = 1, 5
    local hasFS = (writefile and readfile and isfile) ~= nil
    Store.hasFS = hasFS

    -- Adler-32: detecta arquivo truncado ou editado
    local function checksum(str)
        local a, b = 1, 0
        for i = 1, #str do
            a = (a + str:byte(i)) % 65521
            b = (b + a) % 65521
        end
        return b * 65536 + a
    end

    local function readFile(path)
        if not isfile(path) then return nil end
        local ok, content = pcall(readfile, path)
        if ok and type(content) == "string" then return content end
        return nil
    end

    local function ensureDir(dir)
        if not (makefolder and isfolder) then return end
        if not isfolder(ROOT) then pcall(makefolder, ROOT) end
        if not isfolder(dir) then pcall(makefolder, dir) end
    end

    -- cada jogador tem a propria pasta: nada de XP, rank ou preferencias compartilhados
    function Store.playerDir() return ROOT .. "/" .. tostring(LocalPlayer.UserId) end

    -- cfg: name, blank(), sanitize(raw), delay (s), autosave() -> bool, onStatus(), newText
    function Store.new(cfg)
        local self = { data = nil, found = false, status = { kind = "new", text = cfg.newText or "New profile (nothing saved yet)" } }
        local DIR = Store.playerDir()
        local FILE = DIR .. "/" .. cfg.name .. ".json"
        local BAK = DIR .. "/" .. cfg.name .. ".bak"
        local CORRUPT = DIR .. "/" .. cfg.name .. "_corrupt.json"
        local lastGood
        local dirty, scheduled, dead = false, false, false

        local function setStatus(kind, text)
            if self.status.kind == kind and self.status.text == text then return end
            self.status.kind, self.status.text = kind, text
            if cfg.onStatus then pcall(cfg.onStatus) end
        end
        local function autosaveOn()
            return not cfg.autosave or cfg.autosave()
        end

        local function encode(data)
            local ok, payload = pcall(function() return HttpService:JSONEncode(data) end)
            if not ok then return nil end
            local ok2, content = pcall(function()
                return HttpService:JSONEncode({ v = SCHEMA, sum = checksum(payload), payload = payload })
            end)
            return ok2 and content or nil
        end

        local function decode(content)
            local ok, outer = pcall(function() return HttpService:JSONDecode(content) end)
            if not ok or type(outer) ~= "table" or type(outer.payload) ~= "string" then return nil end
            if outer.sum ~= checksum(outer.payload) then return nil end
            local ok2, inner = pcall(function() return HttpService:JSONDecode(outer.payload) end)
            if not ok2 then return nil end
            return cfg.sanitize(inner)
        end

        function self.load()
            local data
            self.found = false
            if not hasFS then
                self.status.kind, self.status.text = "memory", "Memory only: this executor cannot save files"
            else
                local main = readFile(FILE)
                local corrupt = false
                if main then
                    data = decode(main)
                    if data then
                        lastGood = main
                        self.status.kind, self.status.text = "loaded", "Loaded from file"
                    else
                        corrupt = true
                        pcall(writefile, CORRUPT, main)       -- guarda o arquivo ruim para recuperacao manual
                    end
                end
                if not data then
                    local bak = readFile(BAK)
                    if bak then
                        data = decode(bak)
                        if data then
                            lastGood = bak
                            self.status.kind, self.status.text = "recovered", "Recovered from backup (bad file kept as " .. cfg.name .. "_corrupt.json)"
                        end
                    end
                end
                if not data and corrupt then
                    self.status.kind, self.status.text = "corrupt", "File was corrupt and no backup exists: started fresh (bad file kept)"
                end
            end
            self.found = data ~= nil
            self.data = data or cfg.blank()
        end

        -- grava e CONFIRMA lendo o arquivo de volta; o status reflete o resultado real
        function self.saveNow()
            if not hasFS or not self.data then return false end
            dirty = false
            ensureDir(DIR)
            local content = encode(self.data)
            if not content then
                setStatus("error", "Save failed: could not encode the data")
                return false
            end
            if lastGood then pcall(writefile, BAK, lastGood) end   -- o estado anterior fica de backup
            local ok, err = pcall(writefile, FILE, content)
            if not ok then
                setStatus("error", "Save failed: " .. tostring(err))
                self.markDirty()                                   -- tenta de novo mais tarde
                return false
            end
            if readFile(FILE) ~= content then
                setStatus("error", "Save failed: the file did not match after writing")
                self.markDirty()
                return false
            end
            lastGood = content
            setStatus("saved", "Saved at " .. os.date("%H:%M:%S"))
            return true
        end

        function self.markDirty()
            dirty = true
            if not hasFS or dead then return end
            if not autosaveOn() then
                setStatus("pending", "Auto save is off: unsaved changes (use Save now)")
                return
            end
            if self.status.kind ~= "error" then
                setStatus("pending", "Unsaved changes (autosave in a few seconds)")
            end
            if scheduled then return end
            scheduled = true
            task.delay(cfg.delay or 10, function()
                scheduled = false
                if dirty and not dead and autosaveOn() then pcall(self.saveNow) end
            end)
        end

        -- salva agora se houver alteracao pendente e o salvamento automatico estiver ligado
        function self.flush()
            if dirty and autosaveOn() then pcall(self.saveNow) end
        end

        function self.shutdown()
            self.flush()
            dead = true
        end

        -- copia o estado atual para backups/ (guarda so os KEEP_BACKUPS mais recentes)
        function self.backup()
            if not (hasFS and self.data) then return false end
            ensureDir(DIR)
            local bdir = DIR .. "/backups"
            if makefolder and isfolder and not isfolder(bdir) then pcall(makefolder, bdir) end
            local content = encode(self.data)
            if not content then return false end
            local path = bdir .. "/" .. cfg.name .. "_" .. os.date("%Y%m%d_%H%M%S") .. ".json"
            if not pcall(writefile, path, content) then return false end
            if readFile(path) ~= content then return false end
            if listfiles and delfile then
                pcall(function()
                    local mine, prefix = {}, cfg.name .. "_"
                    for _, f in ipairs(listfiles(bdir)) do
                        local n = tostring(f):match("([^/\\]+)$")
                        if n and n:sub(1, #prefix) == prefix then table.insert(mine, tostring(f)) end
                    end
                    table.sort(mine)
                    for i = 1, #mine - KEEP_BACKUPS do pcall(delfile, mine[i]) end
                end)
            end
            return true
        end

        return self
    end
end

------------------------------------------------------------------
-- PROGRESSAO (somente visual): XP, estatisticas, recordes e ranks.
-- Os arquivos ficam em MovementSense_data/<UserId>/progress.json (um por jogador),
-- separados das preferencias visuais (preferences.json).
-- Integracao: Progress.snapshot(), Progress.subscribe(fn), Progress.rankOf(xp), Progress.getStatus().
------------------------------------------------------------------
local Progress = {}
do
    local MAX_XP, MAX_COUNT, HISTORY_MAX = 1e12, 1e9, 20
    local MAX_COMBO, MAX_BOOST = 1e6, 3

    -- multiplicador REAL de XP por combo (o contador de combo continua subindo, o bonus para em x3)
    local BOOSTS = { { 50, 3 }, { 30, 2.5 }, { 20, 2 }, { 10, 1.5 }, { 5, 1.25 } }   -- { combo minimo, bonus }
    function Progress.xpBoost(combo)
        combo = tonumber(combo) or 0
        for _, b in ipairs(BOOSTS) do
            if combo >= b[1] then return b[2] end
        end
        return 1
    end

    -- fonte unica das movimentacoes: { nome, XP base }
    local MOVES = {
        bhop = { "Bunny Hopping", 50 },
        backbhop = { "Backwards Bhopping", 100 },
        landing = { "Perfect Landing", 100 },
        surf = { "Pixel Surf", 150 },
        edge = { "Edge Hopping", 200 },
        objtrimp = { "Object Trimping", 250 },
        edgetrimp = { "Edge Trimping", 300 },
        perfect = { "Perfect Movement", 350 },
    }
    Progress.MOVES = MOVES

    -- ranks exclusivos, definidos pelo XP TOTAL: { nome, XP necessario, cor }
    local RANKS = {
        { "Rookie", 0, Color3.fromRGB(150, 152, 165) },
        { "Strider", 2500, Color3.fromRGB(88, 214, 118) },
        { "Velocity", 7500, Color3.fromRGB(110, 200, 255) },
        { "Momentum", 15000, Color3.fromRGB(45, 100, 235) },
        { "Phantom", 30000, Color3.fromRGB(160, 90, 230) },
        { "Overdrive", 60000, Color3.fromRGB(255, 150, 40) },
        { "Apex", 100000, Color3.fromRGB(235, 65, 65) },
        { "Ascendant", 250000, Color3.fromRGB(255, 200, 60) },
        { "Transcendent", 500000, Color3.fromRGB(225, 70, 200) },
        { "Movement Sovereign", 1000000, Color3.fromRGB(0, 230, 255) },
    }
    Progress.RANKS = RANKS

    ----------------------------------------------------------------
    -- Movement Mastery: nivel 1-50 por movimentacao. Independente do rank geral.
    -- Mastery XP = XP BASE da movimentacao (o combo nunca aumenta o Mastery XP).
    ----------------------------------------------------------------
    local MASTERY_MAX = 50
    local masteryCum = { 0 }                       -- masteryCum[n] = Mastery XP total para ALCANCAR o nivel n
    for n = 2, MASTERY_MAX do
        local k = n - 1
        masteryCum[n] = masteryCum[n - 1] + 150 + math.floor(60 * k * math.sqrt(k))
    end
    local MASTERY_CAP = masteryCum[MASTERY_MAX]
    Progress.MASTERY_MAX, Progress.MASTERY_CAP = MASTERY_MAX, MASTERY_CAP

    local GRAY = Color3.fromRGB(150, 152, 165)
    local GREEN = Color3.fromRGB(88, 214, 118)
    local BLUE = Color3.fromRGB(70, 140, 255)
    local PURPLE = Color3.fromRGB(160, 90, 230)
    local GOLD = Color3.fromRGB(255, 200, 60)
    local RED = Color3.fromRGB(235, 65, 65)

    local MCATS = {                                -- { nivel minimo, categoria, cor }
        { 1, "Beginner", GRAY }, { 10, "Skilled", GREEN }, { 20, "Expert", BLUE },
        { 30, "Elite", PURPLE }, { 40, "Master", GOLD }, { 50, "Grandmaster", RED },
    }
    Progress.MCATS = MCATS
    function Progress.masteryCat(level)
        local idx = 1
        for i, c in ipairs(MCATS) do
            if level >= c[1] then idx = i end
        end
        return idx
    end

    -- nivel, XP dentro do nivel e XP necessario para o proximo (0 no nivel maximo)
    local function masteryLevel(xp)
        xp = math.clamp(math.floor(tonumber(xp) or 0), 0, MASTERY_CAP)
        local lvl = 1
        for n = 2, MASTERY_MAX do
            if xp >= masteryCum[n] then lvl = n else break end
        end
        if lvl >= MASTERY_MAX then return lvl, 0, 0 end
        return lvl, xp - masteryCum[lvl], masteryCum[lvl + 1] - masteryCum[lvl]
    end
    Progress.masteryLevelOf = masteryLevel

    ----------------------------------------------------------------
    -- Conquistas permanentes. A raridade segue a dificuldade real e so afeta a aparencia.
    ----------------------------------------------------------------
    local RARITY = {
        { "Common", GRAY }, { "Uncommon", GREEN }, { "Rare", BLUE },
        { "Epic", PURPLE }, { "Legendary", GOLD }, { "Mythic", RED },
    }
    Progress.RARITY = RARITY

    local function lvlOf(d, kind) return (masteryLevel(d.mastery[kind])) end
    local function maxLevel(d)
        local m = 1
        for kind in pairs(MOVES) do m = math.max(m, lvlOf(d, kind)) end
        return m
    end
    local function countAtLeast(d, n)
        local c = 0
        for kind in pairs(MOVES) do
            if lvlOf(d, kind) >= n then c = c + 1 end
        end
        return c
    end
    local NMOVES = 0
    for _ in pairs(MOVES) do NMOVES = NMOVES + 1 end

    -- { id, categoria, nome, descricao, raridade (indice), icone (texto curto), meta, valor(d) }
    local function A(id, cat, name, desc, rar, icon, goal, val)
        return { id = id, cat = cat, name = name, desc = desc, rar = rar, icon = icon, goal = goal, val = val }
    end
    local ACH = {
        A("first_steps", "Progression", "First Steps", "Complete your first movement.", 1, "1", 1, function(d) return d.moves end),
        A("rising_star", "Progression", "Rising Star", "Reach 10,000 XP.", 2, "10K", 10000, function(d) return d.totalXP end),
        A("the_journey", "Progression", "The Journey", "Reach 100,000 XP.", 3, "100K", 100000, function(d) return d.totalXP end),
        A("halfway_there", "Progression", "Halfway There", "Reach 500,000 XP.", 5, "500K", 500000, function(d) return d.totalXP end),
        A("the_sovereign", "Progression", "The Sovereign", "Reach Movement Sovereign.", 6, "MS", RANKS[#RANKS][2], function(d) return d.totalXP end),

        A("getting_started", "Combo", "Getting Started", "Reach a x10 combo.", 1, "x10", 10, function(d) return d.best.combo end),
        A("keep_moving", "Combo", "Keep Moving", "Reach a x25 combo.", 2, "x25", 25, function(d) return d.best.combo end),
        A("unstoppable", "Combo", "Unstoppable", "Reach a x50 combo.", 3, "x50", 50, function(d) return d.best.combo end),
        A("limit_breaker", "Combo", "Limit Breaker", "Reach a x100 combo.", 4, "x100", 100, function(d) return d.best.combo end),
        A("endless_flow", "Combo", "Endless Flow", "Reach a x250 combo.", 5, "x250", 250, function(d) return d.best.combo end),

        A("bunny_rookie", "Movement", "Bunny Rookie", "Complete 100 Bunny Hops.", 1, "100", 100, function(d) return d.counts.bhop end),
        A("bunny_expert", "Movement", "Bunny Expert", "Complete 1,000 Bunny Hops.", 3, "1K", 1000, function(d) return d.counts.bhop end),
        A("bunny_legend", "Movement", "Bunny Legend", "Complete 5,000 Bunny Hops.", 4, "5K", 5000, function(d) return d.counts.bhop end),
        A("wall_surfer", "Movement", "Wall Surfer", "Complete a 5 second Pixel Surf.", 2, "5s", 5, function(d) return d.best.surf end),
        A("gravity_defier", "Movement", "Gravity Defier", "Complete a 10 second Pixel Surf.", 4, "10s", 10, function(d) return d.best.surf end),
        A("edge_specialist", "Movement", "Edge Specialist", "Complete 500 Edge Hops.", 3, "500", 500, function(d) return d.counts.edge end),
        A("perfect_flow", "Movement", "Perfect Flow", "Complete 1,000 Perfect Movements.", 4, "1K", 1000, function(d) return d.counts.perfect end),

        A("dedicated", "Mastery", "Dedicated", "Reach level 10 in any Mastery.", 2, "L10", 10, maxLevel),
        A("specialist", "Mastery", "Specialist", "Reach level 25 in any Mastery.", 3, "L25", 25, maxLevel),
        A("grandmaster", "Mastery", "Grandmaster", "Reach level 50 in any Mastery.", 5, "L50", 50, maxLevel),
        A("versatile", "Mastery", "Versatile", "Reach level 25 in every Mastery.", 4, "ALL", NMOVES, function(d) return countAtLeast(d, 25) end),
        A("absolute_master", "Mastery", "Absolute Master", "Reach level 50 in every Mastery.", 6, "MAX", NMOVES, function(d) return countAtLeast(d, 50) end),
    }
    local ACH_BY_ID = {}
    for _, a in ipairs(ACH) do ACH_BY_ID[a.id] = a end
    Progress.ACH = ACH

    -- titulos cosmeticos: cada um tem um requisito especifico (uma conquista)
    local TITLES = {
        { id = "beginner", name = "The Beginner", ach = "first_steps" },
        { id = "bunny_specialist", name = "Bunny Specialist", ach = "bunny_expert" },
        { id = "wall_surfer", name = "Wall Surfer", ach = "wall_surfer" },
        { id = "edge_master", name = "Edge Master", ach = "edge_specialist" },
        { id = "perfect_flow", name = "Perfect Flow", ach = "perfect_flow" },
        { id = "unstoppable", name = "Unstoppable", ach = "unstoppable" },
        { id = "grandmaster", name = "Grandmaster", ach = "grandmaster" },
        { id = "sovereign", name = "The Sovereign", ach = "the_sovereign" },
        { id = "absolute_master", name = "Absolute Master", ach = "absolute_master" },
    }
    local TITLE_BY_ID = {}
    for _, t in ipairs(TITLES) do
        TITLE_BY_ID[t.id] = t
        local a = ACH_BY_ID[t.ach]
        t.req = "Unlock the achievement \"" .. a.name .. "\": " .. a.desc
        t.rar = a.rar
    end
    Progress.TITLES = TITLES


    -- rank pelo XP: indice, progresso ate o proximo (0..1) e XP restante (0 no rank maximo)
    function Progress.rankOf(xp)
        xp = math.max(0, math.floor(tonumber(xp) or 0))
        local idx = 1
        for i, r in ipairs(RANKS) do
            if xp >= r[2] then idx = i end
        end
        local nextRank = RANKS[idx + 1]
        if not nextRank then return idx, 1, 0 end
        local from = RANKS[idx][2]
        return idx, (xp - from) / (nextRank[2] - from), nextRank[2] - xp
    end

    local session = { base = 0, xp = 0, moves = 0 }       -- zera a cada execucao do script
    local history, listeners = {}, {}                      -- historico limitado a HISTORY_MAX
    local data, lastKey = nil, nil

    local function fire()
        for _, fn in ipairs(listeners) do pcall(fn, Progress) end
    end

    -- todo jogador novo comeca do zero: 0 XP, Rookie, sem recordes
    local function blank()
        local counts, mastery = {}, {}
        for k in pairs(MOVES) do counts[k], mastery[k] = 0, 0 end
        return {
            v = 2, totalXP = 0, totalBase = 0, moves = 0, counts = counts,
            best = { combo = 0, award = 0, surf = 0, sessionXP = 0 },
            mastery = mastery, ach = {}, titles = {}, equipped = "", migrated = false,
        }
    end

    local function clean(v, hi)
        v = tonumber(v)
        if not v or v ~= v or v < 0 then return 0 end
        return math.floor(math.min(v, hi))
    end

    -- devolve uma copia valida e limitada, ou nil se nao for uma tabela
    local function sanitize(raw)
        if type(raw) ~= "table" then return nil end
        local d = blank()
        d.totalBase = clean(raw.totalBase, MAX_XP)
        d.totalXP = math.max(clean(raw.totalXP, MAX_XP), d.totalBase)   -- com combo nunca e menor que o base
        d.moves = clean(raw.moves, MAX_COUNT)
        if type(raw.counts) == "table" then
            for k in pairs(MOVES) do d.counts[k] = clean(raw.counts[k], MAX_COUNT) end
        end
        if type(raw.best) == "table" then
            d.best.combo = clean(raw.best.combo, MAX_COMBO)
            d.best.award = clean(raw.best.award, MAX_XP)
            d.best.surf = clean(raw.best.surf, 9999)
            d.best.sessionXP = clean(raw.best.sessionXP, MAX_XP)
        end

        -- V4.2: Mastery, conquistas e titulos (dados versionados; tudo e validado e limitado)
        local current = raw.v == 2
        local rawM = current and type(raw.mastery) == "table" and raw.mastery or nil
        for k in pairs(MOVES) do
            local v = rawM and tonumber(rawM[k])
            if v and v == v and v >= 0 then
                d.mastery[k] = math.min(math.floor(v), MASTERY_CAP)          -- valor valido: preservado
            else
                -- migracao (sem Mastery): execucoes x XP base. Pixel Surf e progressivo (150 por segundo):
                -- o recorde garante pelo menos uma corrida com esses estagios, entao eles entram uma vez.
                local est = d.counts[k] * MOVES[k][2]
                if k == "surf" and d.counts.surf > 0 then est = est + math.max(0, d.best.surf - 1) * MOVES.surf[2] end
                d.mastery[k] = math.min(est, MASTERY_CAP)
            end
        end
        local limit = os.time() + 86400
        local function stamp(v)                 -- data valida, ou nil
            v = tonumber(v)
            if not v or v ~= v or v < 0 then return nil end
            return v <= limit and math.floor(v) or 0
        end
        local rawAch = current and type(raw.ach) == "table" and raw.ach or {}
        for _, a in ipairs(ACH) do
            local ts = stamp(rawAch[a.id])
            if ts then d.ach[a.id] = ts end
        end
        for _, a in ipairs(ACH) do              -- ja cumprida mas sem registro: desbloqueia sem data (0)
            if d.ach[a.id] == nil and a.val(d) >= a.goal then d.ach[a.id] = 0 end
        end
        local rawTitles = current and type(raw.titles) == "table" and raw.titles or {}
        for _, t in ipairs(TITLES) do
            local at = d.ach[t.ach]
            if at ~= nil then d.titles[t.id] = stamp(rawTitles[t.id]) or at end
        end
        if current and type(raw.equipped) == "string" and d.titles[raw.equipped] ~= nil then d.equipped = raw.equipped end
        d.migrated = not current
        return d
    end

    local store = Store.new({
        name = "progress", blank = blank, sanitize = sanitize, delay = 10, onStatus = fire,
        autosave = function() return State.AutoSaveProgress end,
    })

    function Progress.load()
        store.load()
        data = store.data
        if data.migrated then                    -- dados antigos: grava ja no formato novo
            data.migrated = false
            store.markDirty()
        end
    end
    function Progress.getStatus() return store.status.kind, store.status.text end
    Progress.saveNow = store.saveNow
    Progress.flush = store.flush
    Progress.shutdown = store.shutdown

    function Progress.subscribe(fn)
        table.insert(listeners, fn)
        return function()
            local i = table.find(listeners, fn)
            if i then table.remove(listeners, i) end
        end
    end

    local unlockListeners = {}
    function Progress.onUnlock(fn)
        table.insert(unlockListeners, fn)
        return function()
            local i = table.find(unlockListeners, fn)
            if i then table.remove(unlockListeners, i) end
        end
    end

    -- Mastery de uma movimentacao (leitura)
    function Progress.masteryInfo(kind)
        local xp = data and data.mastery[kind] or 0
        local lvl, into, need = masteryLevel(xp)
        return {
            xp = xp, level = lvl, into = into, need = need, pct = need > 0 and into / need or 1,
            runs = data and data.counts[kind] or 0, max = lvl >= MASTERY_MAX, cat = Progress.masteryCat(lvl),
        }
    end

    -- conquista: desbloqueada, data (0 = data desconhecida), valor atual (limitado a meta), meta
    function Progress.achInfo(a)
        local ts = data and data.ach[a.id]
        return ts ~= nil, ts or 0, data and math.min(a.val(data), a.goal) or 0, a.goal
    end

    function Progress.titleInfo(t)
        local ts = data and data.titles[t.id]
        return ts ~= nil, ts or 0
    end
    function Progress.equippedTitle()
        return data and TITLE_BY_ID[data.equipped] or nil
    end
    function Progress.equip(id)
        if not data or not TITLE_BY_ID[id] or data.titles[id] == nil then return false end
        if data.equipped ~= id then
            data.equipped = id
            store.markDirty()
            fire()
        end
        return true
    end
    function Progress.unequip()
        if data and data.equipped ~= "" then
            data.equipped = ""
            store.markDirty()
            fire()
        end
    end

    -- kind: chave de MOVES | base: XP base deste evento | boost: multiplicador de XP (1 a 3, de xpBoost)
    -- opts: combo (contador atual), newMove (false nos estagios extras do Pixel Surf), key (impede contar o mesmo evento 2x),
    --       stage / seconds / runXP (Pixel Surf progressivo). Devolve o XP com bonus, ou nil.
    function Progress.record(kind, base, boost, opts)
        opts = opts or {}
        if not data or not MOVES[kind] then return nil end
        if opts.key then
            if opts.key == lastKey then return nil end
            lastKey = opts.key
        end
        base = math.max(0, math.floor(tonumber(base) or 0))
        boost = math.clamp(tonumber(boost) or 1, 1, MAX_BOOST)      -- nunca passa de x3
        local scored = math.floor(base * boost + 0.5)

        session.base = session.base + base
        session.xp = session.xp + scored
        data.totalBase = math.min(MAX_XP, data.totalBase + base)
        data.totalXP = math.min(MAX_XP, data.totalXP + scored)
        data.mastery[kind] = math.min(MASTERY_CAP, data.mastery[kind] + base)       -- sem combo
        if opts.newMove ~= false then
            session.moves = session.moves + 1
            data.moves = math.min(MAX_COUNT, data.moves + 1)
            data.counts[kind] = math.min(MAX_COUNT, data.counts[kind] + 1)
        end
        local best = data.best
        best.combo = math.max(best.combo, math.min(math.floor(tonumber(opts.combo) or 1), MAX_COMBO))
        best.award = math.max(best.award, math.min(opts.runXP or scored, MAX_XP))
        if opts.seconds then best.surf = math.max(best.surf, math.min(opts.seconds, 9999)) end
        best.sessionXP = math.max(best.sessionXP, math.min(session.xp, MAX_XP))

        -- historico curto; os estagios do Pixel Surf atualizam a mesma entrada
        local last = history[#history]
        if opts.stage and opts.stage > 1 and last and last.kind == kind then
            last.xp = last.xp + scored
            last.seconds = opts.stage
        else
            table.insert(history, { kind = kind, xp = scored, boost = boost, seconds = opts.stage, t = os.time() })
            if #history > HISTORY_MAX then table.remove(history, 1) end
        end

        -- conquistas: so verificadas aqui (orientado a eventos); cada uma desbloqueia uma unica vez
        local unlocked
        local nowT = os.time()
        for _, a in ipairs(ACH) do
            if data.ach[a.id] == nil and a.val(data) >= a.goal then
                data.ach[a.id] = nowT
                unlocked = unlocked or {}
                table.insert(unlocked, a)
                for _, t in ipairs(TITLES) do
                    if t.ach == a.id and data.titles[t.id] == nil then data.titles[t.id] = nowT end
                end
            end
        end

        store.markDirty()
        fire()
        if unlocked then
            for _, a in ipairs(unlocked) do
                for _, fn in ipairs(unlockListeners) do pcall(fn, a) end
            end
        end
        return scored
    end

    -- Reset Progression: backup -> zera XP, rank, recordes e estatisticas -> salva na hora.
    -- As preferencias visuais ficam intactas (outro arquivo). Devolve ok, mensagem.
    function Progress.resetProgress()
        if not data then return false, "Progress is not loaded" end
        if Store.hasFS and (data.totalXP > 0 or data.moves > 0) and not store.backup() then
            return false, "Reset cancelled: could not create a backup"
        end
        data = blank()
        store.data = data
        session.base, session.xp, session.moves = 0, 0, 0
        table.clear(history)
        lastKey = nil
        if Store.hasFS then
            store.saveNow()
        else
            store.markDirty()
        end
        fire()
        return true, "Progression reset"
    end

    function Progress.totalXP() return data and data.totalXP or 0 end

    -- copia somente-leitura para a interface (aba Progression)
    function Progress.snapshot()
        local counts, best = {}, {}
        for k, v in pairs(data.counts) do counts[k] = v end
        for k, v in pairs(data.best) do best[k] = v end
        return {
            session = { base = session.base, xp = session.xp, moves = session.moves },
            total = { xp = data.totalXP, base = data.totalBase, moves = data.moves },
            counts = counts, best = best, history = table.clone(history),
        }
    end

    Progress.load()
    getgenv().MovementSenseProgress = Progress
end

------------------------------------------------------------------
-- Audio gerado pelo proprio script (WAV) - usado pelo hitsound e pelo som de promocao
------------------------------------------------------------------
local WavTools = {}
do
    -- samples: lista de numeros em [-1, 1]
    function WavTools.encode(rate, samples)
        local parts = table.create(#samples)
        for i, s in ipairs(samples) do
            parts[i] = string.pack("<i2", math.floor(math.clamp(s, -1, 1) * 32767))
        end
        local data = table.concat(parts)
        local header = string.pack("<c4I4c4c4I4I2I2I4I4I2I2c4I4",
            "RIFF", 36 + #data, "WAVE", "fmt ", 16, 1, 1, rate, rate * 2, 2, 16, "data", #data)
        return header .. data
    end

    -- grava o arquivo uma vez e aponta o Sound para ele; sem suporte, fica o som de reserva
    function WavTools.load(sound, dir, file, builder)
        task.spawn(function()
            if not (writefile and isfile and getcustomasset) then return end
            pcall(function()
                local path = dir .. "/" .. file
                if makefolder and isfolder and not isfolder(dir) then makefolder(dir) end
                if not isfile(path) then writefile(path, builder()) end
                local id = getcustomasset(path)
                if id and id ~= "" then sound.SoundId = id end
            end)
        end)
    end
end

------------------------------------------------------------------
-- MOVEMENT FX (somente visual: notificacao + hitsound; nao altera o XP real do jogo)
-- Detecta movimentos reais por Humanoid.FloorMaterial / GetState, velocidade e Raycast.
------------------------------------------------------------------
local FX = {}
do
    local Workspace = cloneref(game:GetService("Workspace"))
    local FX_COLORS = {
        { "Cyan", Color3.fromRGB(0, 186, 255) },
        { "Blue", Color3.fromRGB(61, 123, 255) },
        { "Lime", Color3.fromRGB(164, 207, 40) },
        { "Magenta", Color3.fromRGB(198, 89, 200) },
        { "Orange", Color3.fromRGB(240, 150, 40) },
        { "Red", Color3.fromRGB(230, 70, 70) },
        { "White", Color3.fromRGB(235, 235, 235) },
    }
    FX.colors = FX_COLORS
    local MOVES = Progress.MOVES                              -- fonte unica: modulo Progress
    -- limites de deteccao (studs / segundos)
    local K = {                                               -- limites de deteccao (studs / segundos), agrupados para poupar variaveis locais
        MIN_HS = 14, BHOP_WINDOW = 0.2, LAND_FALL = 14,
        EDGE_AHEAD = 2.5, EDGE_DEPTH = 8, EDGE_MIN_DIST = 8,
        SURF_STEP = 1, SURF_WALL_DIST = 3, SURF_GRACE = 0.4,  -- 1 estagio por segundo de Pixel Surf
        TRIMP_GAIN = 14, TRIMP_MIN_VY = 30, TRIMP_CONTACT = 3.5,
        COMBO_RESET = 4, MAX_AIR = 4, RESOLVE_DELAY = 0.12,
        SURF_DIRS = {},                                       -- 8 direcoes horizontais (a quina de uma parede pode ficar em qualquer lado)
    }
    for i = 0, 7 do
        local ang = i * math.pi / 4
        K.SURF_DIRS[#K.SURF_DIRS + 1] = Vector3.new(math.cos(ang), 0, math.sin(ang))
    end
    local SKIP = {
        [Enum.HumanoidStateType.Climbing] = true, [Enum.HumanoidStateType.Swimming] = true,
        [Enum.HumanoidStateType.Dead] = true, [Enum.HumanoidStateType.Seated] = true,
        [Enum.HumanoidStateType.PlatformStanding] = true, [Enum.HumanoidStateType.Ragdoll] = true,
        [Enum.HumanoidStateType.FallingDown] = true, [Enum.HumanoidStateType.Flying] = true,
    }

    ----------------------------------------------------------------
    -- Notificacao (um unico objeto reutilizado)
    ----------------------------------------------------------------
    local root = new("CanvasGroup", {
        Name = "MovementFX", BackgroundTransparency = 1, BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.82),
        Size = UDim2.fromOffset(230, 60), GroupTransparency = 1, Visible = false, ZIndex = 100,
    }, ScreenGui)
    local popScale = new("UIScale", { Scale = 1 }, root)
    local card = new("Frame", {
        BorderSizePixel = 0, Position = UDim2.fromOffset(1, 1), Size = UDim2.new(1, -2, 1, -2),
        ClipsDescendants = true, ZIndex = 100,
    }, root)
    bind(card, "BackgroundColor3", "bg")
    new("UICorner", { CornerRadius = UDim.new(0, 5) }, card)
    local cardStroke = new("UIStroke", { Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
    local bar = new("Frame", { BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 2), ZIndex = 101 }, card)

    local function mkLabel(size, bold)
        return new("TextLabel", {
            BackgroundTransparency = 1, BorderSizePixel = 0, Font = bold and FONT_BOLD or FONT,
            TextSize = size, Text = "", Size = UDim2.new(1, 0, 0, size + 4), ZIndex = 101,
            TextXAlignment = Enum.TextXAlignment.Center,
        }, card)
    end
    local titleL, ptsL, comboL, boostL = mkLabel(15, true), mkLabel(13, false), mkLabel(11, true), mkLabel(11, true)
    titleL.TextTruncate = Enum.TextTruncate.AtEnd
    bind(ptsL, "TextColor3", "text")

    function FX.applyColor()
        local c = (FX_COLORS[Settings.fxColor] or FX_COLORS[1])[2]
        cardStroke.Color = c
        bar.BackgroundColor3 = c
        titleL.TextColor3 = c
        comboL.TextColor3 = c
    end

    local function fmtBoost(b)
        local t = string.format("%.2f", b)
        t = t:gsub("0+$", "")
        t = t:gsub("%.$", "")
        return t
    end

    -- telas pequenas (mobile): reduz a notificacao para nao ocupar a tela; no PC fica em 100%
    function FX.fitScale()
        local cam = Workspace.CurrentCamera
        if not cam then return 1 end
        local vs = cam.ViewportSize
        return math.clamp(math.min(vs.X / 700, vs.Y / 420), 0.7, 1)
    end

    local token, tIn, tOut, tPop = 0, nil, nil, nil
    local function hide(my)
        if my ~= token then return end
        if tIn then tIn:Cancel() end
        tOut = TweenService:Create(root, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
            GroupTransparency = 1, Position = UDim2.new(0.5, 0, 0.82, -10),
        })
        tOut.Completed:Connect(function(st)
            if my == token and st == Enum.PlaybackState.Completed then root.Visible = false end
        end)
        tOut:Play()
    end

    function FX.show(name, pts, combo, boost, sub)
        token = token + 1
        local my = token
        local newTitle = sub and (name .. "  \u{00B7}  " .. sub) or name
        if titleL.Text ~= newTitle then titleL.Text = newTitle end
        local y = 9
        titleL.Position = UDim2.fromOffset(0, y)
        y = y + 20
        ptsL.Visible = State.FXPoints
        if State.FXPoints then
            local newPts = "+" .. pts .. " XP"
            if ptsL.Text ~= newPts then ptsL.Text = newPts end
            ptsL.Position = UDim2.fromOffset(0, y)
            y = y + 18
        end
        -- contador de combo e multiplicador real de XP, em linhas separadas
        local showCombo = State.FXCombo and combo >= 2
        comboL.Visible, boostL.Visible = showCombo, showCombo
        if showCombo then
            local newCombo = "COMBO \u{00D7}" .. combo
            if comboL.Text ~= newCombo then comboL.Text = newCombo end
            comboL.Position = UDim2.fromOffset(0, y)
            y = y + 15
            local newBoost = "XP BOOST \u{00D7}" .. fmtBoost(boost) .. (boost >= 3 and "  MAX" or "")
            if boostL.Text ~= newBoost then boostL.Text = newBoost end
            boostL.TextColor3 = boost >= 3 and Color3.fromRGB(255, 200, 60) or (boost > 1 and palette.text or palette.muted)
            boostL.Position = UDim2.fromOffset(0, y)
            y = y + 15
        end
        local newSize = UDim2.fromOffset(230, y + 8)
        if root.Size ~= newSize then root.Size = newSize end

        if tOut then tOut:Cancel() end
        if tIn then tIn:Cancel() end
        if tPop then tPop:Cancel() end
        local wasVisible = root.Visible and root.GroupTransparency < 0.9
        root.Visible = true
        if not wasVisible then
            root.GroupTransparency = 1
            root.Position = UDim2.new(0.5, 0, 0.82, 14)
        end
        local base = FX.fitScale()
        popScale.Scale = base * 1.08
        tIn = TweenService:Create(root, TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
            GroupTransparency = 0, Position = UDim2.fromScale(0.5, 0.82),
        })
        tIn:Play()
        tPop = TweenService:Create(popScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = base })
        tPop:Play()
        task.delay(Tuning.fxDuration, hide, my)
    end

    ----------------------------------------------------------------
    -- Hitsound metalico (gerado do zero em WAV, tocado via getcustomasset)
    ----------------------------------------------------------------
    local sound = new("Sound", { Name = "MovementFXHit", Volume = 1 }, ScreenGui)

    local function buildWav()
        local rate, dur = 44100, 0.32
        local n = math.floor(rate * dur)
        local parts = table.create(n)
        local partials = { { 1900, 1.0, 16 }, { 2870, 0.6, 20 }, { 4210, 0.45, 28 }, { 6120, 0.3, 40 }, { 8300, 0.15, 55 } }
        local twoPi = math.pi * 2
        for i = 0, n - 1 do
            local t = i / rate
            local s = 0
            for _, p in ipairs(partials) do
                s = s + p[2] * math.sin(twoPi * p[1] * t) * math.exp(-p[3] * t)
            end
            if t < 0.004 then s = s + (math.random() * 2 - 1) * 1.4 * (1 - t / 0.004) end
            s = s * math.min(1, t / 0.0008) * 0.38
            parts[i + 1] = s
        end
        return WavTools.encode(rate, parts)
    end

    sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"   -- reserva ate o WAV ficar pronto
    WavTools.load(sound, "MovementSense_assets", "hitsound_v1.wav", buildWav)

    function FX.playHit(combo)
        if not State.FXSound then return end
        local vol = Tuning.fxVolume / 100
        if vol <= 0 then return end
        pcall(function()
            sound.Volume = vol * 2
            sound.PlaybackSpeed = 1 + math.min(math.max(combo - 1, 0), 6) * 0.04
            sound.TimePosition = 0
            sound:Play()
        end)
    end

    ----------------------------------------------------------------
    -- Pontuacao e combo (so visual)
    ----------------------------------------------------------------
    local st = {
        char = nil, grounded = true, air = nil, pend = nil, lastLandT = -100, chain = 0,
        gPos = nil, gVX = 0, gVZ = 0, prevHs = 0, ignore = 0,
        surfT = nil, surfStage = 0, surfMiss = nil, surfCheck = 0,
        prevVy = 0, trimpT = -100, dbgT = 0, dbgKey = "", surfOn = false, dbgPause = 0,
        combo = 0, comboT = -100, surfRun = 0, surfBoost = 1,
    }
    local lastType = {}
    -- depuracao opcional: getgenv().MovementFXDebug = true imprime eventos e animacoes no console
    local function dbg(...)
        if getgenv().MovementFXDebug then print("[MovementFX]", ...) end
    end

    -- combo: +1 a cada movimento valido; zera apos K.COMBO_RESET s sem movimentos
    local function bumpCombo(now)
        if not State.FXCombo then
            st.combo, st.comboT = 0, now
            return 1
        end
        if now - st.comboT > K.COMBO_RESET then st.combo = 0 end
        st.combo = st.combo + 1
        st.comboT = now
        return st.combo
    end

    -- notificacao + hitsound (unico caminho de feedback)
    local function emit(name, pts, combo, boost, sub, pitch)
        FX.show(name, pts, combo, boost, sub)
        FX.playHit(pitch)
    end

    -- toda pontuacao passa por Progress.record (nunca duplica); o Pixel Surf comeca aqui (estagio 1)
    local function award(kind)
        local now = os.clock()
        if lastType[kind] and now - lastType[kind] < 0.3 then return end   -- sem duplicar
        lastType[kind] = now
        local combo = bumpCombo(now)
        local boost = Progress.xpBoost(combo)                              -- 1 a 3, nunca mais
        local m = MOVES[kind]
        local isSurf = kind == "surf"
        if isSurf then st.surfBoost = boost end
        local scored = Progress.record(kind, m[2], boost, {
            combo = combo, newMove = true, stage = isSurf and 1 or nil, seconds = isSurf and 1 or nil,
            key = isSurf and (st.surfRun .. ":1") or nil,
        })
        if not scored then return end
        dbg("award", kind, scored, "combo", combo, "boost", boost)
        emit(m[1], scored, combo, boost, isSurf and "1s" or nil, combo)
    end

    -- estagios seguintes do Pixel Surf: soma so o DELTA (base x bonus do estagio 1, com o mesmo limite x3)
    -- e atualiza a MESMA notificacao
    local function surfProgress(stage)
        st.comboT = os.clock()                       -- mantem o combo vivo durante o surf
        local boost, base = st.surfBoost, MOVES.surf[2]
        local per = math.floor(base * boost + 0.5)
        local scored = Progress.record("surf", base, boost, {
            combo = st.combo, newMove = false, stage = stage, seconds = stage, runXP = per * stage,
            key = st.surfRun .. ":" .. stage,
        })
        if not scored then return end
        emit(MOVES.surf[1], per * stage, st.combo, boost, stage .. "s", st.combo + stage - 1)
    end

    -- demonstracao: NAO contabiliza XP (nao passa por Progress.record)
    function FX.preview()
        emit("Perfect Movement", 1050, 69, 3, nil, 7)
    end

    ----------------------------------------------------------------
    -- Deteccao
    ----------------------------------------------------------------
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.IgnoreWater = true
    pcall(function() rayParams.RespectCanCollide = true end)

    local function resetDet()
        st.grounded, st.air, st.pend, st.chain = true, nil, nil, 0
        st.lastLandT, st.gPos = -100, nil
        st.surfT, st.surfStage, st.surfMiss = nil, 0, nil
    end

    local function resolve(hsNow)
        local p = st.pend
        st.pend = nil
        if not p or p.a.trimp then return end   -- trimp ja pontuou este voo
        local a = p.a
        local perfectLand = p.fall >= K.LAND_FALL and p.preHs >= K.MIN_HS and hsNow >= p.preHs * 0.8
        local edgeOk = a.jump and a.edge and p.dist >= K.EDGE_MIN_DIST
        if perfectLand and (edgeOk or a.chain >= 2) then
            award("perfect")
        elseif perfectLand then
            award("landing")
        elseif edgeOk then
            award("edge")
        elseif a.bhop then
            award(a.back and "backbhop" or "bhop")
        end
    end

    local function takeoff(now, hum, pos, vel, hs)
        if st.pend then resolve(hs) end
        local isJump = hum:GetState() == Enum.HumanoidStateType.Jumping or vel.Y > 18
        local bhop = isJump and hs >= K.MIN_HS and (now - st.lastLandT) <= K.BHOP_WINDOW
        if bhop then
            st.chain = st.chain + 1
        elseif isJump then
            st.chain = 0
        end
        -- bhop "de costas": direcao do movimento oposta a direcao da camera
        local back = false
        if bhop then
            local cam = Workspace.CurrentCamera
            if cam then
                local look = cam.CFrame.LookVector
                local lh = math.sqrt(look.X * look.X + look.Z * look.Z)
                if lh > 0.2 then
                    back = (vel.X * look.X + vel.Z * look.Z) / (hs * lh) < -0.5
                end
            end
        end
        -- saiu de uma beirada (sem chao logo a frente)?
        local edge = false
        if hs >= K.MIN_HS and st.gPos then
            local dx, dz = st.gVX, st.gVZ
            local len = math.sqrt(dx * dx + dz * dz)
            if len > 1 then
                local origin = st.gPos + Vector3.new(dx / len, 0, dz / len) * K.EDGE_AHEAD
                edge = Workspace:Raycast(origin, Vector3.new(0, -K.EDGE_DEPTH, 0), rayParams) == nil
            end
        end
        st.air = {
            t0 = now, jump = isJump, bhop = bhop, back = back, chain = st.chain, edge = edge,
            startPos = pos, peakY = pos.Y, trimp = false,
        }
        st.prevHs, st.prevVy = hs, vel.Y
    end

    local function landed(now, pos)
        local a = st.air
        st.air = nil
        st.lastLandT = now
        if not a or now - a.t0 > K.MAX_AIR then return end
        local dx, dz = pos.X - a.startPos.X, pos.Z - a.startPos.Z
        st.pend = { t = now, a = a, fall = a.peakY - pos.Y, dist = math.sqrt(dx * dx + dz * dz), preHs = st.prevHs }
    end

    -- Trimp: impulso vertical inesperado no ar (a velocidade vertical SOBE entre frames)
    local function checkTrimp(now, root, vel, hs)
        local a = st.air
        local kind
        if a.edge then
            kind = "edgetrimp"          -- o voo comecou numa beirada
        else
            local res = Workspace:Raycast(root.Position,
                Vector3.new(vel.X / hs, 0, vel.Z / hs) * K.TRIMP_CONTACT, rayParams)
            if res then kind = "objtrimp" end   -- ha um objeto colado na direcao do movimento
        end
        if not kind then
            dbg("impulso vertical sem contexto (ignorado)", string.format("vy=%.1f hs=%.1f", vel.Y, hs))
            return
        end
        a.trimp = true
        st.trimpT = now
        award(kind)
    end

    -- Pixel Surf: no ar, colado numa parede vertical (rampas nao contam).
    -- Pontuacao progressiva: 150 XP por segundo na mesma execucao.
    local function wallNear(pos)
        for _, d in ipairs(K.SURF_DIRS) do
            local res = Workspace:Raycast(pos, d * K.SURF_WALL_DIST, rayParams)
            -- parede = superficie quase vertical (rampas, de normal bem inclinada, ficam de fora)
            if res and math.abs(res.Normal.Y) < 0.4 then return true end
        end
        return false
    end

    local function checkSurf(now, root, grounded)
        st.surfCheck = now
        local on = not grounded and wallNear(root.Position)
        if on ~= st.surfOn then
            st.surfOn = on
            dbg("parede (no ar):", on)
        end
        if on then
            st.surfMiss = nil
            if not st.surfT then
                st.surfT, st.surfStage, st.surfRun = now, 0, st.surfRun + 1
            end
            local stage = math.floor((now - st.surfT) / K.SURF_STEP)
            if stage > st.surfStage then
                st.surfStage = stage
                if stage == 1 then award("surf") else surfProgress(stage) end
            end
        else
            st.surfMiss = st.surfMiss or now
            if grounded or now - st.surfMiss > K.SURF_GRACE then
                st.surfT, st.surfStage, st.surfMiss = nil, 0, nil   -- fim: reinicia a sequencia
            end
        end
    end

    local function step()
        local char, hum, root = LocalPlayer.Character, getHum(), getHrp()
        local now = os.clock()
        if char ~= st.char then
            st.char = char
            resetDet()
            st.ignore = now + 1.5
            if char then rayParams.FilterDescendantsInstances = { char } end
        end
        if not (hum and root) or hum.Health <= 0 then return end
        -- so movimentos feitos pelo jogador: pausa com funcoes que automatizam ou alteram a fisica
        if now < st.ignore or State.Fly or State.FlyFarm or State.Noclip or State.Speed or State.Jump
            or State.AutoJump or SKIP[hum:GetState()] then
            if getgenv().MovementFXDebug and now - st.dbgPause > 2 then
                st.dbgPause = now
                dbg("pausado | estado:", tostring(hum:GetState()), "| Speed/Jump/AutoJump/Fly/Noclip:",
                    State.Speed, State.Jump, State.AutoJump, State.Fly or State.FlyFarm, State.Noclip)
            end
            resetDet()
            return
        end
        local vel, pos = root.AssemblyLinearVelocity, root.Position
        local hs = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)
        local grounded = hum.FloorMaterial ~= Enum.Material.Air
        if grounded then
            if st.air then landed(now, pos) end
            if st.pend and now - st.pend.t >= K.RESOLVE_DELAY then resolve(hs) end
            st.gPos, st.gVX, st.gVZ = pos, vel.X, vel.Z
        else
            if st.grounded then
                takeoff(now, hum, pos, vel, hs)
            elseif st.air then
                local a = st.air
                if pos.Y > a.peakY then a.peakY = pos.Y end
                if not a.trimp and now - a.t0 > 0.06 and now - st.trimpT > 0.5 and hs >= K.MIN_HS
                    and vel.Y >= K.TRIMP_MIN_VY and vel.Y - st.prevVy >= K.TRIMP_GAIN then
                    checkTrimp(now, root, vel, hs)
                end
                st.prevHs, st.prevVy = hs, vel.Y
            end
        end
        st.grounded = grounded
        if now - st.surfCheck >= 0.08 then checkSurf(now, root, grounded) end

        if getgenv().MovementFXDebug and now - st.dbgT >= 0.25 then
            st.dbgT = now
            local names = { tostring(hum:GetState()) }
            local an = hum:FindFirstChildOfClass("Animator")
            if an then
                for _, tr in ipairs(an:GetPlayingAnimationTracks()) do names[#names + 1] = tr.Name end
            end
            local key = table.concat(names, ", ")
            if key ~= st.dbgKey then
                st.dbgKey = key
                dbg("state/anims:", key)
            end
        end
    end

    local conn
    function FX.setEnabled(on)
        if on and not conn then
            resetDet()
            st.char = nil
            conn = RunService.Heartbeat:Connect(function() pcall(step) end)
        elseif not on and conn then
            conn:Disconnect()
            conn = nil
            resetDet()
            token = token + 1
            root.Visible = false
        end
    end
    function FX.cleanup()
        FX.setEnabled(false)
    end
    onChange.MovementFX = FX.setEnabled
    FX.applyColor()
    if State.MovementFX then FX.setEnabled(true) end
end

------------------------------------------------------------------
-- RANK UI: emblemas, notificacao de promocao e som (somente visual/cosmetico)
-- O rank vem SEMPRE do XP total do modulo Progress; nao existe segundo sistema de XP.
------------------------------------------------------------------
local RankUI = { idx = 1, listeners = {} }
do
    local RANKS = Progress.RANKS
    local HOLD = 3.4

    function RankUI.fmt(n)
        local s = string.format("%d", math.floor(tonumber(n) or 0))
        local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
        return (out:gsub("^,", ""))
    end
    function RankUI.hexOf(c)
        return string.format("#%02X%02X%02X",
            math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
    end
    function RankUI.name() return RANKS[RankUI.idx][1] end
    function RankUI.hex() return RankUI.hexOf(RANKS[RankUI.idx][3]) end

    ----------------------------------------------------------------
    -- Emblemas: cada rank acumula mais camadas que o anterior
    ----------------------------------------------------------------
    local built = setmetatable({}, { __mode = "k" })

    function RankUI.setEmblem(box, idx, px)
        if built[box] == idx then return end
        built[box] = idx
        box:ClearAllChildren()
        local c = RANKS[idx][3]
        local light = c:Lerp(Color3.new(1, 1, 1), 0.5)
        local u = px / 64

        local function pos(ox, oy)
            return UDim2.new(0.5, math.floor(ox * u + 0.5), 0.5, math.floor(oy * u + 0.5))
        end
        local function shape(d, ox, oy, rot, filled, thick, color, round, transp)
            local v = math.max(1, math.floor(d * u + 0.5))
            local f = new("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5), Position = pos(ox, oy), Size = UDim2.fromOffset(v, v),
                Rotation = rot, BorderSizePixel = 0, BackgroundColor3 = color,
                BackgroundTransparency = filled and (transp or 0) or 1,
            }, box)
            new("UICorner", { CornerRadius = round and UDim.new(1, 0) or UDim.new(0, math.max(1, math.floor(2 * u))) }, f)
            if not filled then
                new("UIStroke", {
                    Color = color, Thickness = math.max(1, thick * u), Transparency = transp or 0,
                    ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
                }, f)
            end
            return f
        end
        local function bar(w, h, ox, oy)
            new("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5), Position = pos(ox, oy), BorderSizePixel = 0,
                Size = UDim2.fromOffset(math.max(1, math.floor(w * u + 0.5)), math.max(1, math.floor(h * u + 0.5))),
                BackgroundColor3 = c,
            }, box)
        end

        shape(46, 0, 0, 0, false, 3, c, true)                                   -- 1: anel
        if idx >= 5 then shape(56, 0, 0, 0, false, 2, c, true, 0.35) end        -- 5: anel externo
        if idx >= 8 then shape(62, 0, 0, 0, false, 4, c, true, 0.75) end        -- 8: brilho
        if idx >= 2 then shape(28, 0, 0, 45, false, 2.5, c) end                 -- 2: losango
        if idx >= 6 then shape(30, 0, 0, 0, false, 2, c) end                    -- 6: estrela de 8 pontas
        if idx >= 9 then shape(32, 0, 0, 22.5, false, 2, c) end                 -- 9: estrela de 16 pontas
        if idx >= 7 then
            shape(40, 0, 0, 45, false, 2, c)                                    -- 7: losango externo
            shape(22, 0, 0, 45, false, 2, light)
        end
        if idx >= 3 then                                                        -- 3: nucleo
            local core = shape(14, 0, 0, 45, true, 0, idx >= 8 and light or c)
            if idx >= 7 then
                new("UIGradient", { Color = ColorSequence.new(light, c), Rotation = 90 }, core)
            end
        else
            shape(10, 0, 0, 0, true, 0, c, true)
        end
        if idx >= 4 then                                                        -- 4: asas
            bar(8, 3, -27, 0)
            bar(8, 3, 27, 0)
        end
        if idx >= 5 then                                                        -- 5: pontos
            for _, p in ipairs({ { -20, -20 }, { 20, -20 }, { -20, 20 }, { 20, 20 } }) do
                shape(5, p[1], p[2], 0, true, 0, c, true)
            end
        end
        if idx >= 6 then                                                        -- 6: barras verticais
            bar(3, 8, 0, -27)
            bar(3, 8, 0, 27)
        end
        if idx >= 10 then                                                       -- 10: coroa
            shape(8, -12, -29, 45, true, 0, light)
            shape(10, 0, -31, 45, true, 0, light)
            shape(8, 12, -29, 45, true, 0, light)
            shape(60, 0, 0, 0, false, 2, light, true, 0.4)
        end
    end

    ----------------------------------------------------------------
    -- Som exclusivo de promocao (arpejo de sino + acorde), gerado do zero
    ----------------------------------------------------------------
    local sound = new("Sound", { Name = "MovementRankUp", Volume = 1 }, ScreenGui)
    sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"      -- reserva ate o WAV ficar pronto

    local function buildRankWav()
        local rate, dur = 32000, 1.5
        local n = math.floor(rate * dur)
        local samples = table.create(n)
        -- eventos: { inicio, frequencia, amplitude, decaimento }
        local events = {
            { 0.00, 523.25, 0.9, 5 }, { 0.11, 659.25, 0.9, 5 }, { 0.22, 783.99, 0.9, 5 }, { 0.33, 1046.5, 1.0, 4 },
            { 0.46, 1046.5, 0.8, 2.6 }, { 0.46, 1318.5, 0.6, 2.6 }, { 0.46, 1568.0, 0.5, 2.6 },
        }
        local partials = { { 1, 1 }, { 2.01, 0.45 }, { 3.0, 0.22 }, { 4.2, 0.12 } }
        local twoPi = math.pi * 2
        for i = 0, n - 1 do
            local t = i / rate
            local s = 0
            for _, e in ipairs(events) do
                local dt = t - e[1]
                if dt >= 0 and dt < 1.1 then
                    local env = math.exp(-e[4] * dt) * math.min(1, dt / 0.003)
                    for _, p in ipairs(partials) do
                        s = s + e[3] * p[2] * math.sin(twoPi * e[2] * p[1] * dt) * env
                    end
                end
            end
            samples[i + 1] = s * 0.2
            if i % 4000 == 0 then task.wait() end
        end
        return WavTools.encode(rate, samples)
    end
    WavTools.load(sound, "MovementSense_assets", "rankup_v1.wav", buildRankWav)

    function RankUI.playSound()
        if not State.RankSound then return end
        local v = Tuning.rankVolume / 100
        if v <= 0 then return end
        pcall(function()
            sound.Volume = v * 2
            sound.TimePosition = 0
            sound:Play()
        end)
    end

    ----------------------------------------------------------------
    -- Notificacao RANK UP! (um unico objeto, em cima da tela: nao cruza com a de movimentacao)
    ----------------------------------------------------------------
    local root = new("CanvasGroup", {
        Name = "MovementRankUp", BackgroundTransparency = 1, BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3),
        Size = UDim2.fromOffset(300, 178), GroupTransparency = 1, Visible = false, ZIndex = 110,
    }, ScreenGui)
    local pop = new("UIScale", { Scale = 1 }, root)
    local card = new("Frame", {
        BorderSizePixel = 0, Position = UDim2.fromOffset(1, 1), Size = UDim2.new(1, -2, 1, -2),
        ClipsDescendants = true, ZIndex = 110,
    }, root)
    bind(card, "BackgroundColor3", "bg")
    new("UICorner", { CornerRadius = UDim.new(0, 6) }, card)
    local cardStroke = new("UIStroke", { Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
    local topBar = new("Frame", { BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3) }, card)

    local function label(size, y, h, bold)
        return new("TextLabel", {
            BackgroundTransparency = 1, BorderSizePixel = 0, Font = bold and FONT_BOLD or FONT, TextSize = size,
            Text = "", Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, h),
            TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
    end
    local titleL, nameL, subL = label(15, 10, 20, true), label(20, 112, 26, true), label(11, 144, 16, false)
    titleL.Text = "RANK UP!"
    bind(subL, "TextColor3", "muted")

    local pulse = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.fromOffset(60, 60),
        BackgroundTransparency = 1, BorderSizePixel = 0,
    }, card)
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, pulse)
    local pulseStroke = new("UIStroke", { Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, pulse)
    local emb = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 34), Size = UDim2.fromOffset(72, 72),
        BackgroundTransparency = 1, BorderSizePixel = 0,
    }, card)
    local embScale = new("UIScale", { Scale = 1 }, emb)

    local token, tweens = 0, {}
    local function cancelAll()
        for _, t in ipairs(tweens) do t:Cancel() end
        table.clear(tweens)
    end
    local function play(inst, info, props)
        local t = TweenService:Create(inst, info, props)
        table.insert(tweens, t)
        t:Play()
        return t
    end

    function RankUI.show(idx)
        idx = math.clamp(idx, 1, #RANKS)
        token = token + 1
        local my = token
        cancelAll()
        local r = RANKS[idx]
        local c = r[3]
        cardStroke.Color, topBar.BackgroundColor3, pulseStroke.Color = c, c, c
        titleL.TextColor3, nameL.TextColor3 = c, c
        nameL.Text = r[1]
        subL.Text = "Total XP  " .. RankUI.fmt(Progress.totalXP())
        RankUI.setEmblem(emb, idx, 72)

        local base = FX.fitScale()
        root.Visible = true
        root.GroupTransparency, pop.Scale, embScale.Scale = 1, base * 0.75, 0.3
        pulse.Size, pulseStroke.Transparency = UDim2.fromOffset(60, 60), 0.2
        play(root, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 0 })
        play(pop, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = base })
        play(embScale, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
        play(pulse, TweenInfo.new(1.0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(170, 170) })
        play(pulseStroke, TweenInfo.new(1.0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 1 })
        RankUI.playSound()

        task.delay(HOLD, function()
            if my ~= token then return end
            cancelAll()
            local out = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
            local t = play(root, out, { GroupTransparency = 1 })
            play(pop, out, { Scale = base * 0.9 })
            t.Completed:Connect(function(st)
                if my == token and st == Enum.PlaybackState.Completed then root.Visible = false end
            end)
        end)
    end

    ----------------------------------------------------------------
    -- Promocao: so quando o XP TOTAL cruza um limite durante o jogo (nunca ao carregar o salvamento)
    ----------------------------------------------------------------
    RankUI.idx = (Progress.rankOf(Progress.totalXP()))
    Progress.subscribe(function()
        local idx = (Progress.rankOf(Progress.totalXP()))
        if idx == RankUI.idx then return end
        local promoted = idx > RankUI.idx
        RankUI.idx = idx
        for _, fn in ipairs(RankUI.listeners) do pcall(fn) end
        if not promoted then return end
        if State.RankAnim then
            task.delay(0.45, function()                    -- deixa a notificacao de movimento aparecer primeiro
                if RankUI.idx == idx then RankUI.show(idx) end
            end)
        else
            RankUI.playSound()
        end
    end)
end

------------------------------------------------------------------
-- ACHIEVEMENT UI: notificacao com fila, som exclusivo e preview (somente cosmetico)
-- Quem decide o desbloqueio e o modulo Progress; aqui so se mostra o aviso.
------------------------------------------------------------------
local AchUI = { dead = false, enqueue = function() end, preview = function() end, shutdown = function() end }
do
    local RAR = Progress.RARITY
    local HOLD, SHOWN_Y, HIDDEN_Y = 3.4, 64, -100

    local sound = new("Sound", { Name = "MovementAchievement", Volume = 1 }, ScreenGui)
    sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"      -- reserva ate o WAV ficar pronto

    -- som exclusivo: dois "pings" ascendentes com brilho agudo (diferente do som de rank)
    local function buildWav()
        local rate, dur = 32000, 1.3
        local n = math.floor(rate * dur)
        local samples = table.create(n)
        local events = {                       -- { inicio, frequencia, amplitude, decaimento }
            { 0.00, 880.0, 0.8, 7 }, { 0.00, 1318.5, 0.35, 7 },
            { 0.14, 1174.7, 0.8, 6 }, { 0.14, 1760.0, 0.35, 6 },
            { 0.30, 1760.0, 0.9, 3.2 }, { 0.30, 2349.3, 0.45, 3.2 }, { 0.30, 3520.0, 0.18, 4 },
        }
        local twoPi = math.pi * 2
        for i = 0, n - 1 do
            local t = i / rate
            local s = 0
            for _, e in ipairs(events) do
                local dt = t - e[1]
                if dt >= 0 and dt < 1.0 then
                    local env = math.exp(-e[4] * dt) * math.min(1, dt / 0.002)
                    s = s + e[3] * math.sin(twoPi * e[2] * dt) * env
                end
            end
            samples[i + 1] = s * 0.22
            if i % 4000 == 0 then task.wait() end
        end
        return WavTools.encode(rate, samples)
    end
    WavTools.load(sound, "MovementSense_assets", "achievement_v1.wav", buildWav)

    local function playSound()
        if not State.AchSound then return end
        local v = Tuning.achVolume / 100
        if v <= 0 then return end
        pcall(function()
            sound.Volume = v * 2
            sound.TimePosition = 0
            sound:Play()
        end)
    end

    -- um unico objeto reaproveitado para todas as notificacoes
    local root = new("CanvasGroup", {
        Name = "MovementAchievement", BackgroundTransparency = 1, BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, HIDDEN_Y),
        Size = UDim2.fromOffset(330, 78), GroupTransparency = 1, Visible = false, ZIndex = 112,
    }, ScreenGui)
    local pop = new("UIScale", { Scale = 1 }, root)
    local card = new("Frame", {
        BorderSizePixel = 0, Position = UDim2.fromOffset(1, 1), Size = UDim2.new(1, -2, 1, -2),
        ClipsDescendants = true, ZIndex = 112,
    }, root)
    bind(card, "BackgroundColor3", "bg")
    new("UICorner", { CornerRadius = UDim.new(0, 6) }, card)
    local cardStroke = new("UIStroke", { Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
    local sideBar = new("Frame", { BorderSizePixel = 0, Size = UDim2.new(0, 3, 1, 0) }, card)
    local iconBox = new("Frame", {
        BorderSizePixel = 0, Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(50, 50),
    }, card)
    new("UICorner", { CornerRadius = UDim.new(0, 8) }, iconBox)
    local iconL = new("TextLabel", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Font = FONT_BOLD, TextSize = 15, Text = "",
        TextColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1),
    }, iconBox)
    local function label(size, y, h, bold)
        return new("TextLabel", {
            BackgroundTransparency = 1, BorderSizePixel = 0, Font = bold and FONT_BOLD or FONT, TextSize = size,
            Text = "", Position = UDim2.fromOffset(76, y), Size = UDim2.new(1, -84, 0, h),
            TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, RichText = true,
        }, card)
    end
    local headL, nameL, metaL = label(10, 9, 14, true), label(16, 24, 20, true), label(11, 48, 16, false)
    headL.Text = "ACHIEVEMENT UNLOCKED"
    bind(nameL, "TextColor3", "text")
    bind(metaL, "TextColor3", "muted")

    local queue, running = {}, false
    local tweens = {}
    local function cancelAll()
        for _, t in ipairs(tweens) do t:Cancel() end
        table.clear(tweens)
    end
    local function play(inst, info, props)
        local t = TweenService:Create(inst, info, props)
        table.insert(tweens, t)
        t:Play()
        return t
    end

    -- mostra uma notificacao e so volta quando ela terminou (a fila garante que nao se sobrepoem)
    local function present(item)
        local r = RAR[math.clamp(item.rarity, 1, #RAR)]
        local c = r[2]
        cancelAll()
        cardStroke.Color, sideBar.BackgroundColor3, headL.TextColor3 = c, c, c
        iconBox.BackgroundColor3 = c
        iconL.Text = item.icon
        nameL.Text = item.name
        metaL.Text = '<font color="' .. RankUI.hexOf(c) .. '">' .. r[1] .. "</font>  " .. item.desc
        pop.Scale = FX.fitScale()
        root.Visible = true
        if State.AchAnim then
            root.GroupTransparency, root.Position = 1, UDim2.new(0.5, 0, 0, HIDDEN_Y)
            play(root, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
                { GroupTransparency = 0, Position = UDim2.new(0.5, 0, 0, SHOWN_Y) })
        else
            root.GroupTransparency, root.Position = 0, UDim2.new(0.5, 0, 0, SHOWN_Y)
        end
        playSound()
        task.wait(HOLD)
        if AchUI.dead then return end
        if State.AchAnim then
            local t = play(root, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                { GroupTransparency = 1, Position = UDim2.new(0.5, 0, 0, HIDDEN_Y) })
            t.Completed:Wait()
        end
        root.Visible = false
        task.wait(0.15)
    end

    local function pump()
        if running then return end
        running = true
        task.spawn(function()
            while not AchUI.dead and #queue > 0 do
                local item = table.remove(queue, 1)
                if not pcall(present, item) then root.Visible = false end
            end
            running = false
        end)
    end

    -- item: { name, desc, rarity (indice), icon }
    -- conquistas reais nunca sao descartadas (no maximo 22 existem); so o Preview tem limite de fila
    function AchUI.enqueue(item)
        if AchUI.dead then return end
        if item.preview then
            local n = 0
            for _, q in ipairs(queue) do
                if q.preview then n = n + 1 end
            end
            if n >= 3 then return end
        end
        table.insert(queue, item)
        pump()
    end

    -- preview: nunca desbloqueia nada; passa pelas raridades a cada clique
    local previewIdx = 0
    function AchUI.preview()
        previewIdx = previewIdx % #RAR + 1
        AchUI.enqueue({ name = "Preview Achievement", desc = "Preview only. Nothing is unlocked.", rarity = previewIdx, icon = "?", preview = true })
    end

    function AchUI.shutdown()
        AchUI.dead = true
        table.clear(queue)
        cancelAll()
    end

    Progress.onUnlock(function(a)
        AchUI.enqueue({ name = a.name, desc = a.desc, rarity = a.rar, icon = a.icon })
    end)
end

-- Menu Keybind: captura, validacao (sem conflito com outros atalhos) e reset
do
    local flashToken = 0
    function Keybinds.check(code)
        if code == Enum.KeyCode.Unknown then return false, "Key not supported" end
        local why = Keybinds.reserved[code]
        if why then return false, "In use (" .. why .. ")" end
        return true, ""
    end
    function Keybinds.refresh()
        local b = Keybinds.button
        if not b then return end
        if Keybinds.capturing then
            b.Text = Keybinds.message ~= "" and Keybinds.message or "Press any key..."
        else
            b.Text = "Menu Keybind: " .. Keybinds.menu.Name
        end
    end
    function Keybinds.set(code)
        Keybinds.menu = code
        Keybinds.refresh()
    end
    function Keybinds.reset()
        Keybinds.capturing = false
        Keybinds.set(Keybinds.default)
    end
    function Keybinds.begin()
        Keybinds.capturing, Keybinds.message = true, ""
        Keybinds.refresh()
    end
    function Keybinds.cancel()
        if not Keybinds.capturing then return end
        Keybinds.capturing, Keybinds.message = false, ""
        Keybinds.refresh()
    end
    function Keybinds.flash(msg)                         -- aviso curto; continua esperando uma tecla valida
        flashToken = flashToken + 1
        local my = flashToken
        Keybinds.message = msg
        Keybinds.refresh()
        task.delay(1.2, function()
            if flashToken == my and Keybinds.capturing then
                Keybinds.message = ""
                Keybinds.refresh()
            end
        end)
    end
    function Keybinds.onKey(code)
        if code == Enum.KeyCode.Escape then
            Keybinds.cancel()
            return
        end
        local ok, why = Keybinds.check(code)
        if not ok then
            Keybinds.flash(why)
            return
        end
        Keybinds.capturing, Keybinds.message = false, ""
        Keybinds.set(code)
    end
    Keybinds.refresh()
end

-- preenchido mais abaixo (preferencias visuais); declarado aqui, com todos os campos, para a interface usar
local Persist = {
    dead = false, ready = false, statusLabel = false,
    flush = function() end, saveAll = function() end, shutdown = function() end, autoLoad = function() end,
}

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
    { "Main", "Movement" }, { "Visuals", "Visuals" }, { "Ranked", "Progression" }, { "Ranked", "Mastery" }, { "Ranked", "Achievements" }, { "Ranked", "Titles" },
    { "Miscellaneous", "World" },
    { "Miscellaneous", "Settings" }, { "Miscellaneous", "Information" },
}

-- 1. MOVE
do
    local left, right = buildPage("Movement", "Farm")
    toggleRow(left, "Speed (X)", "Speed")
    uiRefs.speed = createSlider(left, 16, 500, function() return Tuning.speed end, function(v) Tuning.speed = v end, " speed")
    toggleRow(left, "Fly (E)", "Fly")
    uiRefs.flySpeed = createSlider(left, 20, 300, function() return Tuning.fly end, function(v) Tuning.fly = v end, " speed")
    toggleRow(left, "Noclip", "Noclip")
    toggleRow(left, "Jump boost", "Jump")
    uiRefs.jump = createSlider(left, 10, 300, function() return Tuning.jump end, function(v) Tuning.jump = v end, " height")
    toggleRow(left, "Auto jump", "AutoJump")
    hrRow(left)
    noteRow(left, "With the menu open, the character controls are paused and the mouse is free.")
    toggleRow(right, "Auto Farm 100m", "FlyFarm")
    noteRow(right, "Holds you at 100 m altitude to farm distance. It does not run together with Fly.")
    hrRow(right)
    labelRow(right, "On-screen buttons", { bold = true })
    toggleRow(right, "Speed button", "BtnSpeed")
    toggleRow(right, "Fly button", "BtnFly")
    toggleRow(right, "Noclip button", "BtnNoclip")
    toggleRow(right, "Jump boost button", "BtnJump")
    toggleRow(right, "Auto jump button", "BtnAutoJump")
    noteRow(right, "Tap a button to turn the function on or off. Drag it to move it.")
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

    hrRow(right)
    labelRow(right, "Movement FX", { bold = true })
    toggleRow(right, "Movement FX", "MovementFX")
    toggleRow(right, "Hitsound", "FXSound")
    toggleRow(right, "Show Points", "FXPoints")
    toggleRow(right, "Combo System", "FXCombo")
    labelRow(right, "Hitsound Volume")
    uiRefs.fxVolume = createSlider(right, 0, 100, function() return Tuning.fxVolume end, function(v)
        Tuning.fxVolume = v
    end)
    labelRow(right, "Notification Color")
    do
        local row = new("TextButton", {
            BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false, Text = "",
            Size = UDim2.new(1, 0, 0, 22),
        })
        local sw = new("Frame", {
            BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(35, 14),
        }, row)
        local lbl = text(row, "", { pos = UDim2.fromOffset(43, 0), sizeU = UDim2.new(1, -43, 1, 0) })
        local function render()
            local c = FX.colors[Settings.fxColor] or FX.colors[1]
            sw.BackgroundColor3 = c[2]
            lbl.Text = c[1] .. "  (click)"
            FX.applyColor()
        end
        row.MouseButton1Click:Connect(function()
            Settings.fxColor = Settings.fxColor % #FX.colors + 1
            render()
        end)
        uiRefs.fxColor = render
        render()
        addRow(right, row)
    end
    labelRow(right, "Notification Duration")
    uiRefs.fxDuration = createSlider(right, 1, 6, function() return Tuning.fxDuration end, function(v)
        Tuning.fxDuration = v
    end, "s")
    createButton(right, "Preview", FX.preview)
    noteRow(right, "Visual only. Points never change your real XP.")
end

-- 3. PROGRESSION (rank, estatisticas e salvamento; tudo vem do modulo Progress)
do
    local left, right = buildPage("Rank", "Statistics")
    local RANKS = Progress.RANKS
    local fmt = RankUI.fmt
    local BAR_INFO = TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

    -- cartao do rank: emblema + nome + proximo rank
    local card = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 96) })
    local emblemBox = new("Frame", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 6), Size = UDim2.fromOffset(84, 84),
    }, card)
    text(card, "CURRENT RANK", { size = 10, color = "muted", pos = UDim2.fromOffset(96, 10), sizeU = UDim2.new(1, -96, 0, 14) })
    local nameL = new("TextLabel", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Font = FONT_BOLD, TextSize = 20, Text = "",
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(96, 28), Size = UDim2.new(1, -96, 0, 26),
    }, card)
    local nextL = text(card, "", { size = 12, color = "muted", pos = UDim2.fromOffset(96, 58), sizeU = UDim2.new(1, -96, 0, 16) })
    nextL.RichText = true
    addRow(left, card)

    -- barra de progresso animada
    local barRow = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 40) })
    local barTrack = new("Frame", { BorderSizePixel = 0, Position = UDim2.fromOffset(0, 2), Size = UDim2.new(1, 0, 0, 10) }, barRow)
    bind(barTrack, "BackgroundColor3", "box")
    stroke(barTrack, "boxBorder")
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, barTrack)
    local fill = new("Frame", { BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0) }, barTrack)
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
    local pctL = text(barRow, "", { size = 12, pos = UDim2.fromOffset(0, 20), sizeU = UDim2.new(0.4, 0, 0, 16) })
    local remainL = text(barRow, "", {
        size = 12, color = "muted", align = Enum.TextXAlignment.Right,
        pos = UDim2.new(0.4, 0, 0, 20), sizeU = UDim2.new(0.6, 0, 0, 16),
    })
    addRow(left, barRow)

    local totalL = kvRow(left, "Total XP", "0", "accent")
    local sessionL = kvRow(left, "Session XP", "0")

    hrRow(left)
    labelRow(left, "Rank Up", { bold = true })
    toggleRow(left, "Rank Up animation", "RankAnim")
    toggleRow(left, "Rank Up sound", "RankSound")
    labelRow(left, "Rank Up volume")
    uiRefs.rankVolume = createSlider(left, 0, 100, function() return Tuning.rankVolume end, function(v)
        Tuning.rankVolume = v
    end)
    createButton(left, "Preview rank up", function() RankUI.show(math.min(RankUI.idx + 1, #RANKS)) end)

    -- estatisticas
    local bestComboL = kvRow(right, "Best combo", "x0")
    local bestAwardL = kvRow(right, "Highest score", "0 XP")
    local movesL = kvRow(right, "Total movements", "0")
    local surfL = kvRow(right, "Longest Pixel Surf", "0s")
    local bestSessionL = kvRow(right, "Best session", "0 XP")
    hrRow(right)
    labelRow(right, "Movements", { bold = true })
    local ORDER = { "bhop", "backbhop", "landing", "surf", "edge", "objtrimp", "edgetrimp", "perfect" }
    local countL = {}
    for _, kind in ipairs(ORDER) do
        countL[kind] = kvRow(right, Progress.MOVES[kind][1], "0")
    end
    hrRow(right)
    labelRow(right, "Save status", { bold = true })
    local statusL = noteRow(right, "")
    noteRow(right, Store.hasFS and ("File: " .. Store.playerDir() .. "/progress.json (kept apart from your preferences).")
        or "This executor cannot write files: progress is kept in memory only for this session.")
    createButton(right, "Save now", Progress.saveNow)
    hrRow(right)
    noteRow(right, "Reset Progression erases: XP and rank, records and statistics, Mastery XP and levels, achievements and their unlock dates, unlocked titles and the equipped title. A backup is saved first. Your visual preferences (theme, HUD positions, notification options) are kept.")
    local resetBtn
    local armed, armToken = false, 0
    resetBtn = createButton(right, "Reset Progression", function()
        armToken = armToken + 1
        local my = armToken
        if not armed then
            armed = true
            resetBtn.Text = "Click again to confirm"
            resetBtn.TextColor3 = palette.bad
            task.delay(5, function()
                if armed and armToken == my then
                    armed = false
                    resetBtn.Text = "Reset Progression"
                end
            end)
            return
        end
        armed = false
        local ok, msg = Progress.resetProgress()
        resetBtn.Text = ok and "Progression reset" or msg
        task.delay(2.5, function()
            if not armed and armToken == my then resetBtn.Text = "Reset Progression" end
        end)
    end)

    -- atualizacao: so escreve nas propriedades quando o valor mudou
    local shown = {}
    local function setText(label, key, value)
        if shown[key] ~= value then
            shown[key] = value
            label.Text = value
        end
    end
    local STATUS_COLOR = {
        error = "bad", corrupt = "bad", recovered = "warn", pending = "warn",
        saved = "accent", loaded = "accent", new = "muted", memory = "muted",
    }
    local function paintStatus()
        local key = STATUS_COLOR[shown.statusKind] or "muted"
        statusL.TextColor3 = key == "warn" and Color3.fromRGB(240, 180, 60) or palette[key]
    end
    local lastIdx, lastPct, tFill = 0, -1, nil

    local function refresh()
        local snap = Progress.snapshot()
        local idx, pct, remain = Progress.rankOf(snap.total.xp)
        local r = RANKS[idx]
        if idx ~= lastIdx then
            local first = lastIdx == 0
            lastIdx = idx
            RankUI.setEmblem(emblemBox, idx, 84)
            nameL.Text, nameL.TextColor3, fill.BackgroundColor3 = r[1], r[3], r[3]
            local nx = RANKS[idx + 1]
            nextL.Text = nx and ('Next  <font color="' .. RankUI.hexOf(nx[3]) .. '">' .. nx[1] .. "</font>")
                or "Maximum rank reached"
            lastPct = first and -2 or -1
        end
        if pct ~= lastPct then
            local size = UDim2.new(pct, 0, 1, 0)
            if tFill then tFill:Cancel() end
            if lastPct == -2 then
                fill.Size = size                       -- primeira carga: sem animar
            else
                tFill = TweenService:Create(fill, BAR_INFO, { Size = size })
                tFill:Play()
            end
            lastPct = pct
        end
        setText(pctL, "pct", string.format("%.1f%%", pct * 100))
        setText(remainL, "remain", remain > 0 and (fmt(remain) .. " XP remaining") or "Max rank")
        setText(totalL, "total", fmt(snap.total.xp))
        setText(sessionL, "session", fmt(snap.session.xp))
        setText(bestComboL, "combo", "x" .. snap.best.combo)
        setText(bestAwardL, "award", fmt(snap.best.award) .. " XP")
        setText(movesL, "moves", fmt(snap.total.moves))
        setText(surfL, "surf", snap.best.surf .. "s")
        setText(bestSessionL, "bestSession", fmt(snap.best.sessionXP) .. " XP")
        for _, kind in ipairs(ORDER) do setText(countL[kind], kind, fmt(snap.counts[kind])) end
        local kind, msg = Progress.getStatus()
        setText(statusL, "status", msg)
        if shown.statusKind ~= kind then shown.statusKind = kind end
        paintStatus()
    end
    table.insert(paletteHooks, paintStatus)
    Progress.subscribe(refresh)
    refresh()
end

-- 4. MASTERY (nivel 1-50 por movimentacao; vem do modulo Progress)
do
    local left, right = buildPage("Mastery - Core", "Mastery - Advanced")
    local fmt = RankUI.fmt
    local BAR_INFO = TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    local cards = {}

    local function buildCard(list, kind)
        local holder = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 88) })
        local emb = new("Frame", {
            BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 10), Size = UDim2.fromOffset(54, 54),
        }, holder)
        local diamond = new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(34, 34),
            Rotation = 45, BorderSizePixel = 0,
        }, emb)
        new("UICorner", { CornerRadius = UDim.new(0, 6) }, diamond)
        local diamondStroke = new("UIStroke", { Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, diamond)
        local ring = new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(52, 52),
            BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false,
        }, emb)
        new("UICorner", { CornerRadius = UDim.new(1, 0) }, ring)
        local ringStroke = new("UIStroke", { Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, ring)
        local lvlL = new("TextLabel", {
            BackgroundTransparency = 1, BorderSizePixel = 0, Font = FONT_BOLD, TextSize = 15, Text = "1",
            TextColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1),
        }, emb)
        text(holder, Progress.MOVES[kind][1], { bold = true, size = 13, pos = UDim2.fromOffset(66, 2), sizeU = UDim2.new(1, -150, 0, 18) })
        local catL = text(holder, "", {
            bold = true, size = 11, align = Enum.TextXAlignment.Right, raw = Color3.new(1, 1, 1),
            pos = UDim2.new(1, -84, 0, 2), sizeU = UDim2.fromOffset(84, 18),
        })
        local subL = text(holder, "", { size = 11, color = "muted", pos = UDim2.fromOffset(66, 22), sizeU = UDim2.new(1, -66, 0, 14) })
        local track = new("Frame", { BorderSizePixel = 0, Position = UDim2.fromOffset(66, 40), Size = UDim2.new(1, -66, 0, 8) }, holder)
        bind(track, "BackgroundColor3", "box")
        stroke(track, "boxBorder")
        new("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
        local fill = new("Frame", { BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0) }, track)
        new("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
        local pctL = text(holder, "", { size = 11, pos = UDim2.fromOffset(66, 52), sizeU = UDim2.fromOffset(60, 14) })
        local needL = text(holder, "", {
            size = 11, color = "muted", align = Enum.TextXAlignment.Right,
            pos = UDim2.fromOffset(130, 52), sizeU = UDim2.new(1, -130, 0, 14),
        })
        needL.TextTruncate = Enum.TextTruncate.AtEnd
        local totalL = text(holder, "", { size = 11, color = "muted", pos = UDim2.fromOffset(66, 68), sizeU = UDim2.new(1, -66, 0, 14) })
        totalL.TextTruncate = Enum.TextTruncate.AtEnd
        addRow(list, holder)
        cards[kind] = {
            xp = -1, runs = -1, level = 0, pct = -1, first = true, diamond = diamond, diamondStroke = diamondStroke, ring = ring,
            ringStroke = ringStroke, lvlL = lvlL, catL = catL, subL = subL, fill = fill, pctL = pctL, needL = needL, totalL = totalL, tween = nil,
        }
    end

    for _, kind in ipairs({ "bhop", "backbhop", "landing", "surf" }) do buildCard(left, kind) end
    for _, kind in ipairs({ "edge", "objtrimp", "edgetrimp", "perfect" }) do buildCard(right, kind) end

    -- so mexe nos elementos de uma movimentacao quando o Mastery XP ou as execucoes mudaram
    local function update(kind)
        local c, info = cards[kind], Progress.masteryInfo(kind)
        if c.xp == info.xp and c.runs == info.runs then return end
        c.xp, c.runs = info.xp, info.runs
        local cat = Progress.MCATS[info.cat]
        if c.level ~= info.level then
            c.level = info.level
            c.lvlL.Text = tostring(info.level)
            c.diamond.BackgroundColor3 = cat[3]:Lerp(Color3.new(0, 0, 0), 0.35)
            c.diamondStroke.Color = cat[3]
            c.ringStroke.Color = cat[3]
            c.ring.Visible = info.max
            c.catL.Text, c.catL.TextColor3 = cat[2], cat[3]
            c.fill.BackgroundColor3 = cat[3]
        end
        c.subL.Text = "Level " .. info.level .. "  -  " .. fmt(info.runs) .. (info.runs == 1 and " run" or " runs")
        c.pctL.Text = info.max and "100%" or string.format("%.1f%%", info.pct * 100)
        c.needL.Text = info.max and "MAX LEVEL" or (fmt(info.into) .. " / " .. fmt(info.need) .. " XP")
        c.totalL.Text = "Total Mastery XP  " .. fmt(info.xp) .. (info.max and "" or ("  -  " .. fmt(info.need - info.into) .. " to Lv " .. (info.level + 1)))
        c.needL.TextColor3 = info.max and cat[3] or palette.muted
        c.needL:SetAttribute("max", info.max)
        if info.pct ~= c.pct then
            c.pct = info.pct
            local size = UDim2.new(info.pct, 0, 1, 0)
            if c.tween then c.tween:Cancel() end
            if c.first then
                c.first = false
                c.fill.Size = size
            else
                c.tween = TweenService:Create(c.fill, BAR_INFO, { Size = size })
                c.tween:Play()
            end
        end
    end
    local function refresh()
        for kind in pairs(cards) do update(kind) end
    end
    -- "MAX LEVEL" fica na cor da categoria; o resto segue o tema
    table.insert(paletteHooks, function()
        for _, c in pairs(cards) do
            if not c.needL:GetAttribute("max") then c.needL.TextColor3 = palette.muted end
        end
    end)
    Progress.subscribe(refresh)
    refresh()

    -- legenda e regras (coluna da direita)
    hrRow(right)
    labelRow(right, "Categories", { bold = true })
    for i, cat in ipairs(Progress.MCATS) do
        local last = Progress.MCATS[i + 1]
        labelRow(right, cat[2] .. "  (level " .. (last and (cat[1] .. "-" .. (last[1] - 1)) or tostring(cat[1])) .. ")", { raw = cat[3] })
    end
    noteRow(right, "Mastery XP equals the base XP of each movement. Combo never changes it. It is separate from your general rank.")
end

-- 5. ACHIEVEMENTS
do
    local left, right = buildPage("Achievements", "Achievement list")
    local fmt = RankUI.fmt
    local ACH, RAR = Progress.ACH, Progress.RARITY
    local BAR_INFO = TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    local FILTERS = { "All", "Locked", "Unlocked", "Progression", "Combo", "Movement", "Mastery" }
    local filter = 1

    -- resumo
    local totalL = kvRow(left, "Unlocked", "0 / " .. #ACH, "accent")
    local pctL = kvRow(left, "Completion", "0.0%")
    local sumBar = new("Frame", { BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 10) })
    bind(sumBar, "BackgroundColor3", "box")
    stroke(sumBar, "boxBorder")
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, sumBar)
    local sumFill = new("Frame", { BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0) }, sumBar)
    bind(sumFill, "BackgroundColor3", "accent")
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, sumFill)
    addRow(left, sumBar)

    -- filtros (duas linhas de botoes)
    hrRow(left)
    labelRow(left, "Filter", { bold = true })
    local chips = {}
    local applyFilter
    local function chipRow(from, to)
        local row = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 26) })
        local n = to - from + 1
        for i = from, to do
            local k = i - from
            local b = new("TextButton", {
                BorderSizePixel = 0, AutoButtonColor = false, Font = FONT, TextSize = 11, Text = FILTERS[i],
                Position = UDim2.new(k / n, k > 0 and 2 or 0, 0, 0), Size = UDim2.new(1 / n, -2, 1, 0),
            }, row)
            bind(b, "BackgroundColor3", "field")
            local st = stroke(b, "fieldBorder")
            b.MouseButton1Click:Connect(function()
                filter = i
                applyFilter()
            end)
            chips[i] = { btn = b, stroke = st }
        end
        addRow(left, row)
    end
    chipRow(1, 4)
    chipRow(5, 7)
    local function paintChips()
        for i, c in pairs(chips) do
            local on = i == filter
            c.btn.TextColor3 = on and palette.accent or palette.text
            c.stroke.Color = on and palette.accent or palette.fieldBorder
        end
    end
    table.insert(paletteHooks, paintChips)

    -- notificacoes
    hrRow(left)
    labelRow(left, "Notifications", { bold = true })
    toggleRow(left, "Achievement animation", "AchAnim")
    toggleRow(left, "Achievement sound", "AchSound")
    labelRow(left, "Achievement volume")
    uiRefs.achVolume = createSlider(left, 0, 100, function() return Tuning.achVolume end, function(v)
        Tuning.achVolume = v
    end)
    createButton(left, "Preview", AchUI.preview)
    noteRow(left, "Preview never unlocks real achievements. Rarity only changes the look.")

    -- cartoes (criados uma vez; depois so mudam as propriedades que mudaram)
    local cardsList = {}
    local function buildCard(a)
        local rc = RAR[a.rar][2]
        local card = new("Frame", { BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 74) })
        bind(card, "BackgroundColor3", "box")
        new("UICorner", { CornerRadius = UDim.new(0, 6) }, card)
        local cs = new("UIStroke", { Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = rc }, card)
        local icon = new("Frame", { BorderSizePixel = 0, Position = UDim2.fromOffset(10, 12), Size = UDim2.fromOffset(48, 48), BackgroundColor3 = rc }, card)
        new("UICorner", { CornerRadius = UDim.new(0, 8) }, icon)
        new("TextLabel", {
            BackgroundTransparency = 1, BorderSizePixel = 0, Font = FONT_BOLD, TextSize = 14, Text = a.icon,
            TextColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1),
        }, icon)
        text(card, a.name, { bold = true, size = 13, pos = UDim2.fromOffset(68, 6), sizeU = UDim2.new(1, -150, 0, 16) })
        text(card, RAR[a.rar][1], {
            bold = true, size = 11, raw = rc, align = Enum.TextXAlignment.Right,
            pos = UDim2.new(1, -84, 0, 6), sizeU = UDim2.fromOffset(76, 16),
        })
        local desc = text(card, a.desc, { size = 11, color = "muted", pos = UDim2.fromOffset(68, 24), sizeU = UDim2.new(1, -76, 0, 14) })
        desc.TextTruncate = Enum.TextTruncate.AtEnd
        local track = new("Frame", { BorderSizePixel = 0, Position = UDim2.fromOffset(68, 44), Size = UDim2.new(1, -150, 0, 6) }, card)
        bind(track, "BackgroundColor3", "bg")
        new("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
        local fill = new("Frame", { BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = rc }, track)
        new("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
        local numL = text(card, "", {
            size = 11, align = Enum.TextXAlignment.Right, pos = UDim2.new(1, -78, 0, 39), sizeU = UDim2.fromOffset(70, 16),
        })
        local stateL = text(card, "", { size = 10, color = "muted", pos = UDim2.fromOffset(68, 54), sizeU = UDim2.new(1, -76, 0, 14) })
        -- cobertura escura: conquista bloqueada fica com aparencia mais escura
        local dim = new("Frame", {
            BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5, BorderSizePixel = 0,
            Size = UDim2.fromScale(1, 1), ZIndex = 5, Active = false,
        }, card)
        new("UICorner", { CornerRadius = UDim.new(0, 6) }, dim)
        addRow(right, card)
        cardsList[#cardsList + 1] = {
            def = a, card = card, stroke = cs, fill = fill, numL = numL, stateL = stateL, dim = dim,
            unlocked = nil, value = -1, ts = -1, first = true, tween = nil,
        }
    end
    for _, a in ipairs(ACH) do buildCard(a) end

    local function dateText(ts)
        return ts > 0 and os.date("%Y-%m-%d", ts) or "date unknown"
    end

    local lastTotal, lastPct = -1, -1
    local function refresh()
        local unlockedCount = 0
        for _, c in ipairs(cardsList) do
            local unlocked, ts, value, goal = Progress.achInfo(c.def)
            if unlocked then unlockedCount = unlockedCount + 1 end
            if c.unlocked ~= unlocked or c.ts ~= ts then
                c.unlocked, c.ts = unlocked, ts
                c.dim.Visible = not unlocked
                c.stroke.Transparency = unlocked and 0 or 0.6
                c.stateL.Text = unlocked and ("Unlocked  -  " .. dateText(ts)) or "Locked"
                if applyFilter and FILTERS[filter] ~= "All" then applyFilter() end
            end
            if c.value ~= value then
                c.value = value
                c.numL.Text = fmt(value) .. "/" .. fmt(goal)
                local size = UDim2.new(value / goal, 0, 1, 0)
                if c.tween then c.tween:Cancel() end
                if c.first then
                    c.first = false
                    c.fill.Size = size
                else
                    c.tween = TweenService:Create(c.fill, BAR_INFO, { Size = size })
                    c.tween:Play()
                end
            end
        end
        if unlockedCount ~= lastTotal then
            lastTotal = unlockedCount
            totalL.Text = unlockedCount .. " / " .. #ACH
            local frac = unlockedCount / #ACH
            pctL.Text = string.format("%.1f%%", frac * 100)
            if frac ~= lastPct then
                lastPct = frac
                TweenService:Create(sumFill, BAR_INFO, { Size = UDim2.new(frac, 0, 1, 0) }):Play()
            end
        end
    end

    function applyFilter()
        local f = FILTERS[filter]
        for _, c in ipairs(cardsList) do
            local show = f == "All" or (f == "Locked" and not c.unlocked) or (f == "Unlocked" and c.unlocked) or c.def.cat == f
            if c.card.Visible ~= show then c.card.Visible = show end
        end
        paintChips()
    end
    applyFilter()
    Progress.subscribe(refresh)
    refresh()
    sumFill.Size = UDim2.new(lastPct > 0 and lastPct or 0, 0, 1, 0)
end

-- 6. TITLES (cosmeticos; nunca dao vantagem de jogabilidade)
do
    local left, right = buildPage("Titles", "Available titles")
    local TITLES, RAR = Progress.TITLES, Progress.RARITY

    local function hexOfRarity(t) return RAR[t.rar][2] end

    -- titulo equipado
    local eq = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 52) })
    text(eq, "EQUIPPED TITLE", { size = 10, color = "muted", sizeU = UDim2.new(1, 0, 0, 14) })
    local eqName = new("TextLabel", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Font = FONT_BOLD, TextSize = 20, Text = "None",
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 28),
    }, eq)
    bind(eqName, "TextColor3", "muted")
    addRow(left, eq)
    local countL = kvRow(left, "Unlocked", "0 / " .. #TITLES, "accent")
    createButton(left, "Remove title", function() Progress.unequip() end)
    hrRow(left)
    toggleRow(left, "Show Title in Watermark", "TitleWatermark")
    noteRow(left, "Titles are cosmetic. They never give any gameplay advantage.")
    noteRow(left, "Click an unlocked title to equip it. Click the equipped one to remove it.")

    -- linhas (criadas uma vez)
    local rows = {}
    for _, t in ipairs(TITLES) do
        local rc = hexOfRarity(t)
        local row = new("TextButton", { BorderSizePixel = 0, AutoButtonColor = false, Text = "", Size = UDim2.new(1, 0, 0, 60) })
        bind(row, "BackgroundColor3", "box")
        new("UICorner", { CornerRadius = UDim.new(0, 6) }, row)
        local rs = new("UIStroke", { Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = rc }, row)
        text(row, t.name, { bold = true, size = 13, raw = rc, pos = UDim2.fromOffset(12, 6), sizeU = UDim2.new(1, -110, 0, 18) })
        local tagL = text(row, "", {
            bold = true, size = 10, align = Enum.TextXAlignment.Right, color = "muted",
            pos = UDim2.new(1, -100, 0, 8), sizeU = UDim2.fromOffset(88, 14),
        })
        local reqL = text(row, "", { size = 11, color = "muted", pos = UDim2.fromOffset(12, 26), sizeU = UDim2.new(1, -24, 0, 28) })
        reqL.TextWrapped = true
        reqL.TextYAlignment = Enum.TextYAlignment.Top
        local dim = new("Frame", {
            BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5, BorderSizePixel = 0,
            Size = UDim2.fromScale(1, 1), ZIndex = 5, Active = false,
        }, row)
        new("UICorner", { CornerRadius = UDim.new(0, 6) }, dim)
        row.MouseButton1Click:Connect(function()
            local unlocked = Progress.titleInfo(t)
            if not unlocked then return end
            local cur = Progress.equippedTitle()
            if cur and cur.id == t.id then Progress.unequip() else Progress.equip(t.id) end
        end)
        addRow(right, row)
        rows[#rows + 1] = { def = t, tagL = tagL, reqL = reqL, dim = dim, stroke = rs, state = nil }
    end

    local lastEq, lastCount = nil, -1
    local function refresh()
        local cur = Progress.equippedTitle()
        local curId = cur and cur.id or ""
        local count = 0
        for _, r in ipairs(rows) do
            local unlocked, ts = Progress.titleInfo(r.def)
            if unlocked then count = count + 1 end
            local state = (unlocked and (curId == r.def.id and "equipped" or "unlocked") or "locked") .. ts
            if r.state ~= state then
                r.state = state
                r.dim.Visible = not unlocked
                r.stroke.Transparency = unlocked and 0 or 0.6
                if not unlocked then
                    r.tagL.Text, r.tagL.TextColor3 = "LOCKED", palette.muted
                    r.reqL.Text = "Requirement: " .. r.def.req
                elseif curId == r.def.id then
                    r.tagL.Text, r.tagL.TextColor3 = "EQUIPPED", palette.accent
                    r.reqL.Text = "Click to remove this title."
                else
                    r.tagL.Text, r.tagL.TextColor3 = "UNLOCKED", palette.text
                    r.reqL.Text = "Click to equip."
                end
            end
        end
        if lastEq ~= curId then
            lastEq = curId
            if cur then
                eqName.Text, eqName.TextColor3 = cur.name, hexOfRarity(cur)
            else
                eqName.Text, eqName.TextColor3 = "None", palette.muted
            end
        end
        if count ~= lastCount then
            lastCount = count
            countL.Text = count .. " / " .. #TITLES
        end
    end
    -- cores que dependem do tema sao repintadas de novo
    table.insert(paletteHooks, function()
        lastEq = nil
        for _, r in ipairs(rows) do r.state = nil end
        refresh()
    end)
    Progress.subscribe(refresh)
    refresh()
end

-- 4. WORLD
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
    hrRow(right)
    toggleRow(right, "Anti Nextbot", "AntiBot")
    uiRefs.anti = createSlider(right, 10, 200, function() return Tuning.antiRange end, function(v) Tuning.antiRange = v end, " studs")
    noteRow(right, "Moves you away when a bot gets closer than this range.")
end

-- 4. SETTINGS
do
    local left, right = buildPage("General", "Customization")
    toggleRow(left, "Watermark", "Watermark")
    toggleRow(left, "Show Rank in Watermark", "RankWatermark")
    toggleRow(left, "Resizable menu", "Resizable")
    hrRow(left)
    labelRow(left, "Interface shortcuts", { bold = true })
    Keybinds.button = createButton(left, "Menu Keybind", function()
        if Keybinds.capturing then Keybinds.cancel() else Keybinds.begin() end
    end)
    createButton(left, "Reset Menu Keybind", function() Keybinds.reset() end)
    kvRow(left, "Watermark", "F6")
    kvRow(left, "Keybinds panel", "F7")
    createButton(left, "Show / hide Keybinds panel", function()
        local item = HUD.items.Hotkeys
        if item then item.frame.Visible = not item.frame.Visible end
    end)
    noteRow(left, "Click Menu Keybind, then press a key. ESC cancels. Keys used by other shortcuts are blocked. The mobile menu button is always available.")
    hrRow(left)
    labelRow(left, "Interface theme")
    uiRefs.theme = createSelect(left, THEME_NAMES, function() return Settings.theme end, function(i)
        Settings.theme = i
        applyPalette()
    end)
    labelRow(left, "Menu scale")
    uiRefs.scale = createSlider(left, 50, 150, function() return Settings.scale end, function(v)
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

    hrRow(right)
    labelRow(right, "Data", { bold = true })
    toggleRow(right, "Auto Save Progress", "AutoSaveProgress")
    toggleRow(right, "Auto Save Visual Preferences", "AutoSavePrefs")
    toggleRow(right, "Auto Load Visual Preferences", "AutoLoadPrefs")
    createButton(right, "Save now", function() Persist.saveAll() end)
    createButton(right, "Reset HUD Positions", function() HUD.reset() end)
    Persist.statusLabel = noteRow(right, "")

    -- CONFIGS (criar, salvar, carregar, apagar, exportar e importar) dentro da aba Settings
    local HttpService = cloneref(game:GetService("HttpService"))
    local FOLDER = "MovementSense_configs"
    local hasFS = (writefile and readfile and listfiles and delfile) ~= nil

    local CONFIG_STATE = {
        "FlyFarm", "Speed", "Fly", "Noclip", "Players", "Bots", "LightBoost", "AntiAFK", "Headless",
        "Korblox", "Jump", "AutoJump", "AntiBot", "Watermark", "Resizable",
        "BtnSpeed", "BtnFly", "BtnNoclip", "BtnJump", "BtnAutoJump",
        "MovementFX", "FXSound", "FXPoints", "FXCombo", "RankAnim", "RankSound", "RankWatermark",
        "AchAnim", "AchSound", "TitleWatermark",
    }
    local TUNING_RANGES = { speed = { 16, 500 }, fly = { 20, 300 }, jump = { 10, 300 }, antiRange = { 10, 200 }, fxVolume = { 0, 100 }, fxDuration = { 1, 6 }, rankVolume = { 0, 100 }, achVolume = { 0, 100 } }

    local function collectConfig()
        local state, tuning = {}, {}
        for _, key in ipairs(CONFIG_STATE) do state[key] = State[key] and true or false end
        for key in pairs(TUNING_RANGES) do tuning[key] = Tuning[key] end
        return {
            v = 1, state = state, tuning = tuning,
            settings = {
                theme = Settings.theme, scale = Settings.scale, opacity = Settings.opacity,
                accent = Settings.accent, fps = Settings.fps, fxColor = Settings.fxColor,
            },
        }
    end

    local function clampInt(v, lo, hi)
        v = tonumber(v)
        if not v then return nil end
        return math.clamp(math.floor(v + 0.5), lo, hi)
    end

    local function applyConfig(cfg)
        if type(cfg) ~= "table" then return false, "invalid config" end
        if type(cfg.tuning) == "table" then
            for key, range in pairs(TUNING_RANGES) do
                local v = clampInt(cfg.tuning[key], range[1], range[2])
                if v then Tuning[key] = v end
            end
        end
        if type(cfg.settings) == "table" then
            local st = cfg.settings
            Settings.theme = clampInt(st.theme, 1, #THEME_NAMES) or Settings.theme
            Settings.scale = clampInt(st.scale, 50, 150) or Settings.scale
            Settings.opacity = clampInt(st.opacity, 50, 100) or Settings.opacity
            Settings.accent = clampInt(st.accent, 1, #ACCENTS) or Settings.accent
            Settings.fxColor = clampInt(st.fxColor, 1, #FX.colors) or Settings.fxColor
            uiScale.Scale = Settings.scale / 100
            applyOpacity()
            applyPalette()
            applyFpsCap(clampInt(st.fps, FPS_MIN, FPS_MAX) or Settings.fps)
        end
        if type(cfg.state) == "table" then
            for _, key in ipairs(CONFIG_STATE) do
                local v = cfg.state[key]
                if type(v) == "boolean" and State[key] ~= v then setToggle(key, v) end
            end
        end
        for _, refresh in pairs(uiRefs) do pcall(refresh) end
        return true
    end

    local function encode(cfg)
        local ok, res = pcall(function() return HttpService:JSONEncode(cfg) end)
        return ok and res or nil
    end
    local function decode(str)
        local ok, res = pcall(function() return HttpService:JSONDecode(str) end)
        if ok and type(res) == "table" then return res end
        return nil
    end
    local function cleanName(str)
        str = tostring(str or ""):gsub("[^%w_%-]", "_")
        return str:sub(1, 24)
    end
    local function path(name) return FOLDER .. "/" .. name .. ".json" end
    local function ensureFolder()
        if makefolder and isfolder and not isfolder(FOLDER) then pcall(makefolder, FOLDER) end
    end

    local status
    local names, sel = { "(none)" }, 1
    local renderSel

    hrRow(left)
    labelRow(left, "Configs")
    noteRow(left, hasFS and "Save your functions and settings and load them later."
        or "This executor cannot save files. Use Export / Import instead.")
    local nameBox = createTextBox(left, "Config name")
    local function selectedName()
        local n = names[sel]
        if n and n ~= "(none)" then return n end
        return nil
    end
    local function refreshList(select)
        table.clear(names)
        if hasFS then
            ensureFolder()
            local ok, files = pcall(listfiles, FOLDER)
            if ok and type(files) == "table" then
                for _, f in ipairs(files) do
                    local n = tostring(f):match("([^/\\]+)%.json$")
                    if n then table.insert(names, n) end
                end
                table.sort(names, function(a, b) return a:lower() < b:lower() end)
            end
        end
        if #names == 0 then names[1] = "(none)" end
        if select then
            for i, n in ipairs(names) do if n == select then sel = i end end
        end
        sel = math.clamp(sel, 1, #names)
        if renderSel then renderSel() end
    end

    createButton(left, "Create / Save", function()
        if not hasFS then status.Text = "No file support in this executor."; return end
        local name = cleanName(nameBox.Text)
        if name == "" then name = selectedName() or "" end
        if name == "" then status.Text = "Type a config name first."; return end
        ensureFolder()
        local json = encode(collectConfig())
        local ok = json and pcall(writefile, path(name), json)
        if ok then
            status.Text = "Saved: " .. name
            nameBox.Text = ""
            refreshList(name)
        else
            status.Text = "Could not save the config."
        end
    end)
    hrRow(left)
    labelRow(left, "Saved configs")
    renderSel = createSelect(left, names, function() return sel end, function(i) sel = i end)
    createButton(left, "Load", function()
        local name = selectedName()
        if not (hasFS and name) then status.Text = "Select a saved config first."; return end
        local ok, content = pcall(readfile, path(name))
        local cfg = ok and decode(content)
        if cfg and applyConfig(cfg) then
            status.Text = "Loaded: " .. name
        else
            status.Text = "Could not load that config."
        end
    end)
    createButton(left, "Delete", function()
        local name = selectedName()
        if not (hasFS and name) then status.Text = "Select a saved config first."; return end
        pcall(delfile, path(name))
        status.Text = "Deleted: " .. name
        refreshList()
    end)

    hrRow(right)
    labelRow(right, "Import / Export")
    noteRow(right, "Export copies your current setup. Paste a setup below to import it.")
    local importBox = createTextBox(right, "Paste a config here")
    createButton(right, "Export (copy current)", function()
        local json = encode(collectConfig())
        if not json then status.Text = "Could not export."; return end
        if setclipboard and pcall(setclipboard, json) then
            status.Text = "Copied to the clipboard (" .. #json .. " chars)."
        else
            importBox.Text = json
            status.Text = "No clipboard: the config is in the box above. Copy it from there."
        end
    end)
    createButton(right, "Import (apply pasted)", function()
        local cfg = decode((importBox.Text:gsub("^%s+", ""):gsub("%s+$", "")))
        if cfg and applyConfig(cfg) then
            status.Text = "Imported. Use Create / Save to keep it."
        else
            status.Text = "That is not a valid config."
        end
    end)
    status = noteRow(right, "")
    refreshList()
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
    dot(btn, "accent", UDim2.new(0, -22, 0.5, 0))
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
    HUD.register("Watermark", wmFrame)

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
        local rankSeg = State.RankWatermark and ('<font color="' .. RankUI.hex() .. '">' .. RankUI.name() .. '</font>' .. sep) or ""
        local title = State.TitleWatermark and Progress.equippedTitle()
        local titleSeg = title and ('<font color="' .. RankUI.hexOf(Progress.RARITY[title.rar][2]) .. '">' .. title.name .. '</font>' .. sep) or ""
        wmLabel.Text = '<b>MovementSense<font color="' .. acc .. '">.lol</font></b>' .. sep
            .. '<font color="' .. acc .. '">' .. LocalPlayer.Name .. '</font>' .. sep .. rankSeg .. titleSeg
            .. lastFps .. ' FPS' .. sep .. ping .. ' ms' .. sep .. os.date("%H:%M")
        wmFrame.Size = UDim2.fromOffset(math.max(280, wmLabel.TextBounds.X + 24), 34)
        HUD.clamp(wmFrame)                         -- a largura muda com o texto: nunca passa da borda
    end
    table.insert(paletteHooks, refreshWatermark)
    table.insert(RankUI.listeners, refreshWatermark)
    local shownTitle = Progress.equippedTitle()
    Progress.subscribe(function()                              -- so redesenha quando o titulo muda
        local cur = Progress.equippedTitle()
        if cur ~= shownTitle then
            shownTitle = cur
            refreshWatermark()
        end
    end)
    refreshWatermark()
end

-- Hotkeys ("Keybinds")
do
    local ROWS = {
        { "Speed", "X", "Speed" }, { "Fly", "E", "Fly" },     -- atalhos da interface ficam em Settings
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
    HUD.register("Hotkeys", hkFrame)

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
    if refreshScreenButtons then refreshScreenButtons() end
end

onChange.RankWatermark = function() refreshWatermark() end
onChange.TitleWatermark = function() refreshWatermark() end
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

------------------------------------------------------------------
-- PREFERENCIAS VISUAIS: arquivo proprio por jogador (preferences.json), separado do progresso.
-- Salva sozinho quando algo muda, ao fechar o menu e ao sair; carrega sozinho ao iniciar.
------------------------------------------------------------------
do
    local STATE_KEYS = {
        "Watermark", "RankWatermark", "Resizable", "MovementFX", "FXSound", "FXPoints", "FXCombo",
        "RankAnim", "RankSound", "AutoSaveProgress", "AutoSavePrefs", "AutoLoadPrefs",
        "AchAnim", "AchSound", "TitleWatermark",
        -- visuais e de interface (nao alteram a jogabilidade)
        "Players", "Bots", "LightBoost", "Headless", "Korblox",
        "BtnSpeed", "BtnFly", "BtnNoclip", "BtnJump", "BtnAutoJump", "HotkeysVisible",
    }
    local AUTO_KEYS = { "AutoSaveProgress", "AutoSavePrefs", "AutoLoadPrefs" }
    local TUNING_KEYS = { "fxVolume", "fxDuration", "rankVolume", "achVolume" }
    local RANGES = {
        fxVolume = { 0, 100 }, fxDuration = { 1, 6 }, rankVolume = { 0, 100 }, achVolume = { 0, 100 },
        theme = { 1, #THEME_NAMES }, scale = { 50, 150 }, opacity = { 50, 100 },
        accent = { 1, #ACCENTS }, fxColor = { 1, #FX.colors }, fps = { FPS_MIN, FPS_MAX },
    }
    local SETTINGS_KEYS = { "theme", "scale", "opacity", "accent", "fxColor", "fps" }

    -- HotkeysVisible vive no proprio painel (F7), nao em State
    local function getFlag(k)
        if k == "HotkeysVisible" then return hkFrame ~= nil and hkFrame.Visible end
        return State[k] and true or false
    end

    local function num(v, key)
        v = tonumber(v)
        if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
        return math.clamp(math.floor(v + 0.5), RANGES[key][1], RANGES[key][2])
    end

    -- so aceita campos conhecidos, com o tipo certo e dentro dos limites
    local function sanitize(raw)
        if type(raw) ~= "table" then return nil end
        local out = { state = {}, tuning = {}, settings = {}, hud = {}, menuKey = "" }
        if type(raw.hud) == "table" then
            local n = 0
            for name, v in pairs(raw.hud) do
                if n < 20 and type(name) == "string" and #name <= 32 and type(v) == "table" then
                    local x, y = tonumber(v.x), tonumber(v.y)
                    if x and y and x == x and y == y then
                        out.hud[name] = { x = math.clamp(x, 0, 1), y = math.clamp(y, 0, 1) }
                        n += 1
                    end
                end
            end
        end
        if type(raw.menuKey) == "string" then
            local ok, code = pcall(function() return Enum.KeyCode[raw.menuKey] end)
            if ok and code and Keybinds.check(code) then out.menuKey = raw.menuKey end
        end
        if type(raw.state) == "table" then
            for _, k in ipairs(STATE_KEYS) do
                if type(raw.state[k]) == "boolean" then out.state[k] = raw.state[k] end
            end
        end
        if type(raw.tuning) == "table" then
            for _, k in ipairs(TUNING_KEYS) do out.tuning[k] = num(raw.tuning[k], k) end
        end
        if type(raw.settings) == "table" then
            for _, k in ipairs(SETTINGS_KEYS) do out.settings[k] = num(raw.settings[k], k) end
        end
        return out
    end

    local function collect()
        local out = { state = {}, tuning = {}, settings = {}, hud = HUD.collect(), menuKey = Keybinds.menu.Name }
        for _, k in ipairs(STATE_KEYS) do out.state[k] = getFlag(k) end
        for _, k in ipairs(TUNING_KEYS) do out.tuning[k] = Tuning[k] end
        for _, k in ipairs(SETTINGS_KEYS) do out.settings[k] = Settings[k] end
        return out
    end

    -- assinatura barata para saber se alguma preferencia mudou
    local function signature()
        local t = {}
        for _, k in ipairs(STATE_KEYS) do t[#t + 1] = getFlag(k) and "1" or "0" end
        for _, k in ipairs(TUNING_KEYS) do t[#t + 1] = tostring(Tuning[k]) end
        for _, k in ipairs(SETTINGS_KEYS) do t[#t + 1] = tostring(Settings[k]) end
        t[#t + 1] = Keybinds.menu.Name
        local names = {}
        for name in pairs(HUD.items) do names[#names + 1] = name end
        table.sort(names)
        for _, name in ipairs(names) do
            local item = HUD.items[name]
            if item.custom then
                local pos = HUD.collect()[name]
                if pos then t[#t + 1] = name .. "=" .. pos.x .. ":" .. pos.y end
            end
        end
        return table.concat(t, ",")
    end

    -- restaura so o que esta no arquivo (o resto fica no padrao) e atualiza a interface
    local function apply(p, onlyAuto)
        local st = p.state or {}
        if onlyAuto then
            for _, k in ipairs(AUTO_KEYS) do
                if type(st[k]) == "boolean" then State[k] = st[k] end
            end
        else
            for k, v in pairs(p.settings or {}) do
                if k ~= "fps" then Settings[k] = v end
            end
            for k, v in pairs(p.tuning or {}) do Tuning[k] = v end
            uiScale.Scale = Settings.scale / 100
            applyOpacity()
            applyPalette()
            FX.applyColor()
            if p.settings and p.settings.fps then applyFpsCap(p.settings.fps) end
            for _, k in ipairs(STATE_KEYS) do
                local v = st[k]
                if type(v) == "boolean" and getFlag(k) ~= v then
                    if k == "HotkeysVisible" then
                        if hkFrame then hkFrame.Visible = v end
                    else
                        setToggle(k, v)       -- chama o onChange: Korblox, Headless, botoes na tela, FPS etc.
                    end
                end
            end
        end
        if not onlyAuto and p.hud then HUD.restore(p.hud) end
        if not onlyAuto and p.menuKey ~= "" then
            local ok, code = pcall(function() return Enum.KeyCode[p.menuKey] end)
            if ok and code and Keybinds.check(code) then Keybinds.set(code) end
        end
        for _, refresh in pairs(uiRefs) do pcall(refresh) end
    end

    local store
    local function showStatus()
        if Persist.statusLabel and store then
            Persist.statusLabel.Text = "Preferences: " .. store.status.text
        end
    end
    store = Store.new({
        name = "preferences", blank = function() return {} end, sanitize = sanitize, delay = 1,
        autosave = function() return State.AutoSavePrefs end, onStatus = showStatus,
        newText = "no file yet (saved when you change something)",
    })
    store.load()
    local lastSig = signature()
    local lastAuto = ""
    showStatus()

    local function autoSignature()
        return (State.AutoSaveProgress and "1" or "0") .. (State.AutoSavePrefs and "1" or "0") .. (State.AutoLoadPrefs and "1" or "0")
    end

    -- chamada UMA vez no fim do script, quando TODOS os onChange ja existem (antes ela rodava cedo
    -- demais e funcoes como Korblox, Headless, LightBoost e botoes na tela nao reagiam)
    function Persist.autoLoad()
        if store.found then
            -- "Auto Load" desligado: so restaura as proprias chaves automaticas
            apply(store.data, store.data.state.AutoLoadPrefs == false)
        end
        lastSig, lastAuto = signature(), autoSignature()
        Persist.ready = true                      -- so a partir daqui o salvamento automatico pode gravar
    end

    local function syncPrefs()
        if not Persist.ready then return end      -- nunca grava os padroes por cima das preferencias salvas
        local sig = signature()
        if sig ~= lastSig then
            lastSig = sig
            store.data = collect()
            local auto = autoSignature()
            if auto ~= lastAuto then
                lastAuto = auto
                store.saveNow()                   -- a escolha dos botoes automaticos sempre e gravada
            else
                store.markDirty()
            end
        end
    end

    -- um unico loop leve (1 Hz, sem conexoes): qualquer mudanca de preferencia dispara o salvamento
    task.spawn(function()
        while not Persist.dead do
            task.wait(1)
            pcall(syncPrefs)
        end
    end)

    function Persist.flush()                      -- ao fechar a interface / sair
        pcall(syncPrefs)
        store.flush()
        Progress.flush()
    end
    function Persist.saveAll()                    -- botao "Save now": salva mesmo com o automatico desligado
        if not Persist.ready then return end
        store.data = collect()
        lastSig = signature()
        store.saveNow()
        Progress.saveNow()
    end
    function Persist.shutdown()
        Persist.dead = true
        pcall(syncPrefs)
        store.shutdown()
    end

    -- ao encerrar a sessao (quando o ambiente permitir); o salvamento periodico cobre os outros casos
    track(Players.PlayerRemoving:Connect(function(plr)
        if plr == LocalPlayer then pcall(Persist.flush) end
    end))
    track(LocalPlayer.OnTeleport:Connect(function() pcall(Persist.flush) end))
end
applyOpacity()
applyCursorStyle()
selectTab(1)
updateHotkeys()

local mobile: any = {}
local function setMenuVisible(visible)
    MainFrame.Visible = visible
    if not visible then Keybinds.cancel() end
    if not visible then pcall(Persist.flush) end      -- salva ao fechar a interface
    if capture.set then capture.set(visible) end
    if mobile.refresh then mobile.refresh() end
end

------------------------------------------------------------------
-- Botoes na tela para as funcoes de movimento (liga/desliga, arrastaveis)
------------------------------------------------------------------
do
    local DEFS = {
        { feature = "Speed", show = "BtnSpeed", label = "SPEED" },
        { feature = "Fly", show = "BtnFly", label = "FLY" },
        { feature = "Noclip", show = "BtnNoclip", label = "NOCLIP" },
        { feature = "Jump", show = "BtnJump", label = "JUMP" },
        { feature = "AutoJump", show = "BtnAutoJump", label = "AUTO JUMP" },
    }
    local SIZE = 56
    local entries = {}
    local startX = math.max(0, vp.X - SIZE - 16)

    for i, def in ipairs(DEFS) do
        local button = new("TextButton", {
            Name = "ScreenBtn_" .. def.feature, Size = UDim2.fromOffset(SIZE, SIZE),
            Position = UDim2.fromOffset(startX, 90 + (i - 1) * (SIZE + 8)),
            BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 40, Active = true,
            Visible = State[def.show],
        }, ScreenGui)
        bind(button, "BackgroundColor3", "panel")
        new("UICorner", { CornerRadius = UDim.new(0, 10) }, button)
        local st = stroke(button, "border")
        local name = new("TextLabel", {
            BackgroundTransparency = 1, Font = FONT_BOLD, TextSize = 11, Text = def.label,
            Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, 0, 0, 20), ZIndex = 41,
        }, button)
        bind(name, "TextColor3", "text")
        local bar = new("Frame", {
            BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(0.6, 0, 0, 4), ZIndex = 41,
        }, button)
        new("UICorner", { CornerRadius = UDim.new(1, 0) }, bar)
        entries[i] = { def = def, button = button, bar = bar, stroke = st }
        HUD.register("Btn_" .. def.feature, button)

        -- toque = liga/desliga; arrastar = mover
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
                HUD.touch(button)
                button.Position = UDim2.fromOffset(
                    math.clamp(startOff.X + delta.X, 0, math.max(0, screen.X - SIZE)),
                    math.clamp(startOff.Y + delta.Y, 0, math.max(0, screen.Y - SIZE)))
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
            if not moved then setToggle(def.feature, not State[def.feature]) end
        end))

        onChange[def.show] = function(on) button.Visible = on end
    end

    -- indicador: barra na cor de destaque quando a funcao esta ligada
    function refreshScreenButtons()
        for _, e in ipairs(entries) do
            local on = State[e.def.feature]
            e.bar.BackgroundColor3 = on and palette.accent or palette.box
            e.stroke.Color = on and palette.accent or palette.border
        end
    end
    table.insert(paletteHooks, refreshScreenButtons)
    refreshScreenButtons()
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
    HUD.register("MenuButton", button)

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
            HUD.touch(button)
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
onChange.AntiBot = function(on)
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

-- Speed + Jump + Fly
local lastSpeedSet = nil
local jumpSaved = nil
local function restoreJump()
    local hum = getHum()
    if hum and jumpSaved then
        pcall(function()
            hum.UseJumpPower = jumpSaved.useJP
            if jumpSaved.useJP then hum.JumpPower = jumpSaved.jp else hum.JumpHeight = jumpSaved.jh end
        end)
    end
    jumpSaved = nil
end

track(RunService.RenderStepped:Connect(function()
    local hum = getHum()
    if hum then
        -- guarda a velocidade original (so quando nao fomos nos que mudamos)
        if lastSpeedSet == nil or hum.WalkSpeed ~= lastSpeedSet then origSpeed = hum.WalkSpeed end
        if State.Speed then
            local target = hum.MoveDirection.Magnitude > 0 and Tuning.speed or origSpeed
            if hum.WalkSpeed ~= target then hum.WalkSpeed = target end
            lastSpeedSet = target
            speedApplied = true
        elseif speedApplied then
            hum.WalkSpeed = origSpeed
            lastSpeedSet = nil
            speedApplied = false
        end

        if State.Jump then
            if not jumpSaved then
                jumpSaved = { useJP = hum.UseJumpPower, jh = hum.JumpHeight, jp = hum.JumpPower }
            end
            if hum.UseJumpPower then hum.UseJumpPower = false end
            if hum.JumpHeight ~= Tuning.jump then hum.JumpHeight = Tuning.jump end
        elseif jumpSaved then
            restoreJump()
        end

        if State.AutoJump and not capture.active and hum.FloorMaterial ~= Enum.Material.Air
            and hum:GetState() ~= Enum.HumanoidStateType.Jumping then
            hum.Jump = true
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
            flyLV.VectorVelocity = dir * Tuning.fly
            flyAO.CFrame = cam.CFrame
        end
    elseif flyActive or flyAtt then
        destroyFly()
    end
end))

-- Anti Nextbot: se um bot chegar perto, te joga para longe
local antiElapsed = 0
track(RunService.Heartbeat:Connect(function(dt)
    if not State.AntiBot then return end
    antiElapsed = antiElapsed + dt
    if antiElapsed < 0.1 then return end
    antiElapsed = 0
    local hrp = getHrp()
    if not hrp then return end
    local myChar = LocalPlayer.Character
    for model in pairs(botSet) do
        if not model.Parent then
            botSet[model] = nil
        elseif model ~= myChar and not Players:GetPlayerFromCharacter(model) then
            local root = model:FindFirstChild("HumanoidRootPart")
            local h = model:FindFirstChildOfClass("Humanoid")
            if root and h and h.Health > 0 then
                local offset = hrp.Position - root.Position
                if offset.Magnitude < Tuning.antiRange then
                    local away = offset.Magnitude > 0.1 and offset.Unit or Vector3.new(1, 0, 0)
                    hrp.CFrame = CFrame.new(hrp.Position + away * 100 + Vector3.new(0, 50, 0)) * hrp.CFrame.Rotation
                    break
                end
            end
        end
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

-- Teclas: menu (personalizavel, padrao B), X (speed), E (fly), F6 (watermark), F7 (keybinds)
track(UserInputService.InputBegan:Connect(function(input, gameProcessed)
    -- capturando a nova tecla do menu: nada mais reage (nem o menu abre ou fecha)
    if Keybinds.capturing and input.UserInputType == Enum.UserInputType.Keyboard then
        Keybinds.onKey(input.KeyCode)
        return
    end
    if gameProcessed then return end
    if input.KeyCode == Keybinds.menu then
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

        local CURSOR_SIZE = Vector2.new(24, 30)
        local CURSOR_TIP = Vector2.new(2, 2) -- ponta da seta dentro da imagem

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

-- carrega as preferencias salvas agora que tudo foi construido
pcall(Persist.autoLoad)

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
    pcall(restoreJump)
    for model in pairs(espGuis) do removeEsp(model) end
    pcall(function() RunService:UnbindFromRenderStep("MovementSenseCapture") end)
    if capture.set then pcall(capture.set, false) end
    if capture.cleanup then pcall(capture.cleanup) end
    if mobile.gui then pcall(function() mobile.gui:Destroy() end) end
    pcall(FX.cleanup)
    pcall(Persist.shutdown)
    pcall(AchUI.shutdown)
    pcall(Progress.shutdown)
    getgenv().MovementSenseProgress = nil
    ScreenGui:Destroy()
    getgenv().BaconCleanup = nil
end
getgenv().BaconCleanup = cleanup
