-- MovementSense V4.2.1 - MemeDash (Stability, Hotkeys & HUD Polish)
-- Menu estilo Neverlose, Input Capture, HUD (watermark, keybinds, botoes na tela) com posicoes salvas,
-- e preferencias visuais salvas por jogador em MovementSense_data/<UserId>/preferences.json.
-- Nada aqui altera a fisica do jogo.

-- cloneref seguro: se o executor falhar ou receber nil, devolve o proprio objeto em vez de dar erro
local rawCloneref = cloneref
local function cloneref(x)
    if rawCloneref then
        local ok, r = pcall(rawCloneref, x)
        if ok and r then return r end
    end
    return x
end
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
local VERSION = "V4.2.6"
local METER = 0.28                  -- 1 stud = 0.28 m (usado no ESP)
local FARM_HEIGHT = 100 / METER     -- 100 m reais em studs (~357)
local SPEED_VALUE = 60
local FLY_SPEED = 100
local KORBLOX_MESH_ID = "rbxassetid://101851696"      -- mesh da perna Korblox
local KORBLOX_COLOR = Color3.fromRGB(50, 50, 50)      -- cinza escuro

-- Estado (funcoes ligadas/desligadas)
local State = {
    FlyFarm = false, Speed = false, Fly = false, Noclip = false,
    Players = false, Bots = false, LightBoost = false, AntiAFK = false,
    CustomFOV = false, Headless = false, Korblox = false, Jump = false, AutoJump = false, AntiBot = false,
    -- mostrar botao na tela
    BtnSpeed = true, BtnFly = true, BtnNoclip = true, BtnJump = true, BtnAutoJump = true,
    -- configuracoes do menu
    Watermark = true, CustomCursor = false, Resizable = true,
    -- preferencias visuais: salvar/carregar automatico (ligado por padrao)
    AutoSavePrefs = true, AutoLoadPrefs = true,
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
local Tuning = { speed = SPEED_VALUE, fly = FLY_SPEED, jump = 50, antiRange = 50 }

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
    local hui = nil
    if gethui then
        local okH, res = pcall(gethui)               -- alguns executores falham aqui (cloneref nil)
        if okH and typeof(res) == "Instance" then hui = res end
    end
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
    -- tenta cada destino ate algum aceitar; o ultimo recurso e o PlayerGui
    local placed = false
    for _, parent in ipairs({ hui, CoreGui, playerGui }) do
        if parent and pcall(function() ScreenGui.Parent = parent end) and ScreenGui.Parent == parent then
            placed = true
            break
        end
    end
    if not placed then warn("[MovementSense] nao foi possivel criar a interface") end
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


local Settings = { theme = 1, scale = 100, opacity = 100, accent = 1, cursorStyle = 1, fps = 240, fov = 70 }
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
    { "Main", "Movement" }, { "Visuals", "Visuals" },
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
    labelRow(right, "Camera", { bold = true })
    toggleRow(right, "Custom FOV", "CustomFOV")
    labelRow(right, "Field of View")
    uiRefs.fov = createSlider(right, 70, 120, function() return Settings.fov end, function(v)
        Settings.fov = v
    end)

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
    }
    local TUNING_RANGES = { speed = { 16, 500 }, fly = { 20, 300 }, jump = { 10, 300 }, antiRange = { 10, 200 } }

    local function collectConfig()
        local state, tuning = {}, {}
        for _, key in ipairs(CONFIG_STATE) do state[key] = State[key] and true or false end
        for key in pairs(TUNING_RANGES) do tuning[key] = Tuning[key] end
        return {
            v = 1, state = state, tuning = tuning,
            settings = {
                theme = Settings.theme, scale = Settings.scale, opacity = Settings.opacity,
                accent = Settings.accent, fps = Settings.fps,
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
        wmLabel.Text = '<b>MovementSense<font color="' .. acc .. '">.lol</font></b>' .. sep
            .. '<font color="' .. acc .. '">' .. LocalPlayer.Name .. '</font>' .. sep
            .. lastFps .. ' FPS' .. sep .. ping .. ' ms' .. sep .. os.date("%H:%M")
        wmFrame.Size = UDim2.fromOffset(math.max(280, wmLabel.TextBounds.X + 24), 34)
        HUD.clamp(wmFrame)                         -- a largura muda com o texto: nunca passa da borda
    end
    table.insert(paletteHooks, refreshWatermark)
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
        "Watermark", "Resizable", "AutoSavePrefs", "AutoLoadPrefs",
        -- visuais e de interface (nao alteram a jogabilidade)
        "Players", "Bots", "LightBoost", "Headless", "Korblox", "CustomFOV",
        "BtnSpeed", "BtnFly", "BtnNoclip", "BtnJump", "BtnAutoJump", "HotkeysVisible",
    }
    local AUTO_KEYS = { "AutoSavePrefs", "AutoLoadPrefs" }
    local TUNING_KEYS = {}
    local RANGES = {
        theme = { 1, #THEME_NAMES }, scale = { 50, 150 }, opacity = { 50, 100 },
        accent = { 1, #ACCENTS }, fps = { FPS_MIN, FPS_MAX }, fov = { 70, 120 },
    }
    local SETTINGS_KEYS = { "theme", "scale", "opacity", "accent", "fps", "fov" }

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
        return (State.AutoSavePrefs and "1" or "0") .. (State.AutoLoadPrefs and "1" or "0")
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
    end
    function Persist.saveAll()                    -- botao "Save now": salva mesmo com o automatico desligado
        if not Persist.ready then return end
        store.data = collect()
        lastSig = signature()
        store.saveNow()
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
-- FOV personalizado: o callback de render so existe enquanto a opcao estiver ligada
local FOVCtl = { saved = nil, bound = false, stop = function() end }
function FOVCtl.stop()
    if not FOVCtl.bound then return end
    FOVCtl.bound = false
    pcall(function() RunService:UnbindFromRenderStep("MovementSenseFOV") end)
    local cam = workspace.CurrentCamera
    if cam and FOVCtl.saved then cam.FieldOfView = FOVCtl.saved end
    FOVCtl.saved = nil
end
onChange.CustomFOV = function(on)
    if not on then
        FOVCtl.stop()
        return
    end
    if FOVCtl.bound then return end
    local cam = workspace.CurrentCamera
    FOVCtl.saved = cam and cam.FieldOfView or 70
    FOVCtl.bound = true
    -- roda logo depois da camera do jogo, entao o valor escolhido prevalece
    RunService:BindToRenderStep("MovementSenseFOV", Enum.RenderPriority.Camera.Value + 1, function()
        local c = workspace.CurrentCamera
        if c and c.FieldOfView ~= Settings.fov then c.FieldOfView = Settings.fov end
    end)
end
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

-- Jogos com movimento proprio (MemeDash): o WalkSpeed e ignorado. O script do jogo le o atributo "VipSpeed"
-- (tetos macios) e tem tetos FIXOS no codigo (70 / 75). Enquanto o Speed estiver ligado: o atributo e mantido e
-- as constantes de teto das funcoes do script "movement" passam a seguir o slider (nunca abaixo do original).
-- Ao desligar, tudo volta ao original. Precisa de getgc + debug.getconstants/setconstant (se faltar, so o atributo).
local vip = { orig = nil, on = false, script = nil, hooks = {}, scanning = false, last = nil, warned = false }
local CAP_TARGETS = { [70] = true, [75] = true, [75.00001] = true }

function vip.unpatch()
    for _, h in ipairs(vip.hooks) do
        pcall(debug.setconstant, h.fn, h.idx, h.orig)
    end
    vip.hooks = {}
    vip.script = nil
    vip.last = nil
end

function vip.restore()
    vip.unpatch()
    if vip.on then
        vip.on = false
        pcall(function() LocalPlayer:SetAttribute("VipSpeed", vip.orig) end)
    end
end

function vip.scan(target)
    vip.scanning = true
    local found = {}
    pcall(function()
        for _, cfn in ipairs(getgc(true)) do
            local isLua = type(cfn) == "function" and (not islclosure or islclosure(cfn))
            if isLua then
                local okEnv, sc = pcall(function() return getfenv(cfn).script end)
                if okEnv and sc == target then
                    local okC, ks = pcall(debug.getconstants, cfn)
                    if okC and type(ks) == "table" then
                        for cidx, cval in pairs(ks) do
                            if type(cval) == "number" and CAP_TARGETS[cval] then
                                table.insert(found, { fn = cfn, idx = cidx, orig = cval })
                            end
                        end
                    end
                end
            end
        end
    end)
    if vip.on then
        vip.hooks = found
    end
    vip.script = target
    vip.last = nil
    vip.scanning = false
end

function vip.apply(cap)
    if vip.last == cap then return end
    vip.last = cap
    for _, h in ipairs(vip.hooks) do
        pcall(debug.setconstant, h.fn, h.idx, math.max(h.orig, cap))
    end
end

function vip.step()
    if State.Speed then
        if not vip.on then
            vip.on = true
            vip.orig = LocalPlayer:GetAttribute("VipSpeed")
        end
        if LocalPlayer:GetAttribute("VipSpeed") ~= Tuning.speed then
            LocalPlayer:SetAttribute("VipSpeed", Tuning.speed)      -- reaplica se o jogo limpar o valor
        end
        local mvs = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("movement")
        if mvs and getgc and debug.getconstants and debug.setconstant then
            if vip.script ~= mvs and not vip.scanning then
                vip.hooks = {}
                vip.script = nil
                task.spawn(vip.scan, mvs)
            end
            if vip.script == mvs then
                vip.apply(Tuning.speed)
            end
        end
    elseif vip.on then
        vip.restore()
    end
end

track(RunService.RenderStepped:Connect(function()
    local okv, errv = pcall(vip.step)
    if not okv and not vip.warned then
        vip.warned = true
        warn("[MovementSense] speed: " .. tostring(errv))
    end

    local hum = getHum()
    if hum then
        -- guarda a velocidade original (so quando nao fomos nos que mudamos)
        if lastSpeedSet == nil or hum.WalkSpeed ~= lastSpeedSet then origSpeed = hum.WalkSpeed end
        if State.Speed and not (hum.Parent and hum.Parent:FindFirstChild("movement")) then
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
    pcall(vip.restore)
    pcall(restoreJump)
    for model in pairs(espGuis) do removeEsp(model) end
    pcall(function() RunService:UnbindFromRenderStep("MovementSenseCapture") end)
    pcall(FOVCtl.stop)
    if capture.set then pcall(capture.set, false) end
    if capture.cleanup then pcall(capture.cleanup) end
    if mobile.gui then pcall(function() mobile.gui:Destroy() end) end
    pcall(Persist.shutdown)
    ScreenGui:Destroy()
    getgenv().BaconCleanup = nil
end
getgenv().BaconCleanup = cleanup
