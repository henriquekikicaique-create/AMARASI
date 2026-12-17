--[[
    AMARASI 👻 - Christmas Dungeon 2026
    Version: 0.1 - Diagnostic Core

    Purpose:
      * Read-only scan of the current client-visible dungeon state.
      * Identify the seven catalogued mobs by Animal / AttackType.
      * Read health, boss flags, room attributes and DungeonRoom ObjectValue.
      * Estimate the player's room from the documented room bounds.
      * Display a compact, refreshable diagnostic UI.

    This version DOES NOT attack, move/teleport the character, collect loot,
    invoke RemoteEvents, activate tools, or select dungeon completion buttons.

    Important:
      * Room bounds are the values documented during the user's Dex++ survey.
      * A room estimate based only on bounds is marked as an estimate.
      * No combat / navigation / loot API has been verified yet.
]]

if not game or not game.GetService then
    error("AMARASI: Roblox client environment not available.")
end

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    error("AMARASI: LocalPlayer unavailable.")
end

local PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 10)
if not PlayerGui then
    error("AMARASI: PlayerGui unavailable.")
end

-- Remove a previous copy of this diagnostic panel.
local previous = PlayerGui:FindFirstChild("AmarasiDiagnostic")
if previous then
    previous:Destroy()
end

-- ---------------------------------------------------------------------------
-- Catalog: preserved from Amarasi_Christmas2026_Catalog.lua / JSON.
-- ---------------------------------------------------------------------------

local MobCatalog = {
    {
        Id = "bauble_frog",
        DisplayName = "Sapo de enfeite",
        DexIdentifier = "BaubleFrogFX_Flop",
        Animal = "Bauble Frog",
        AttackType = "BaubleFrog",
        Tier = "Small",
        Room = 2,
        IsBoss = false,
    },
    {
        Id = "wreath_cobra",
        DisplayName = "Grinalda de Cobra",
        DexIdentifier = "WreathCobraFX_Snap",
        Animal = "Wreath Cobra",
        AttackType = "WreathCobra",
        Tier = "Med",
        Room = 2,
        IsBoss = false,
    },
    {
        Id = "chimney_golem",
        DisplayName = "Golem da Chaminé",
        DexIdentifier = "CGolemFX_Hammer",
        Animal = "Chimney Golem",
        AttackType = "ChimneyGolem",
        Tier = "Boss",
        Room = 3,
        IsBoss = true,
    },
    {
        Id = "gingerbread_turtle",
        DisplayName = "Tartaruga de pão de gengibre",
        DexIdentifier = "_GTurtleFX_Sfx",
        Animal = "Gingerbread Turtle",
        AttackType = "GingerbreadTurtle",
        Tier = "Large",
        Room = 4,
        IsBoss = false,
    },
    {
        Id = "yule_mammoth",
        DisplayName = "Mamute de Yule",
        DexIdentifier = "YuleMammothFX_Arrive",
        Animal = "Yule Mammoth",
        AttackType = "YuleMammoth",
        Tier = "Boss",
        Room = 5,
        IsBoss = true,
    },
    {
        Id = "peppermint_croc",
        DisplayName = "Crocodilo de hortelã-pimenta",
        DexIdentifier = "_PCrocFX_Sfx",
        Animal = "Peppermint Croc",
        AttackType = "PeppermintCroc",
        Tier = "Large",
        Room = 6,
        IsBoss = false,
    },
    {
        Id = "nutcracker_king",
        DisplayName = "Rei Quebra-nozes",
        DexIdentifier = "NutcrackerKingFX_Land",
        Animal = "Nutcracker King",
        AttackType = "NutcrackerKing",
        Tier = "Boss",
        Room = 7,
        IsBoss = true,
    },
}

local ByAnimal, ByAttackType = {}, {}
for _, entry in ipairs(MobCatalog) do
    ByAnimal[entry.Animal] = entry
    ByAttackType[entry.AttackType] = entry
end

-- ---------------------------------------------------------------------------
-- Room survey: the room names and bounds documented in the conversation.
-- Bounds are used only for a best-effort player-room estimate.
-- ---------------------------------------------------------------------------

local Rooms = {
    {
        Name = "01_Start", Internal = "Start", XDIndex = 1, XDRoom = 0,
        MinX = -40110, MaxX = -39930, MinZ = 41900, MaxZ = 42100,
    },
    {
        Name = "02_R1", Internal = "R1", XDIndex = 2, XDRoom = 1,
        MinX = -39894, MaxX = -39784, MinZ = 41962, MaxZ = 42038,
    },
    {
        Name = "03_Hearth", Internal = "Hearth", XDIndex = 3, XDRoom = 2,
        MinX = -39748, MaxX = -39660, MinZ = 41962, MaxZ = 42046,
    },
    {
        Name = "04_R3", Internal = "R3", XDIndex = 4, XDRoom = 3,
        MinX = -39614, MaxX = -39504, MinZ = 41992, MaxZ = 42064,
    },
    {
        Name = "05_Garden", Internal = "Garden", XDIndex = 5, XDRoom = 4,
        MinX = -39456, MaxX = -39346, MinZ = 41947, MaxZ = 42113,
    },
    {
        Name = "06_R5", Internal = "R5", XDIndex = 6, XDRoom = 5,
        MinX = -39310, MaxX = -39230, MinZ = 41904, MaxZ = 42088,
    },
    {
        Name = "07_Throne", Internal = "Throne", XDIndex = 7, XDRoom = 6,
        MinX = -39194, MaxX = -39048, MinZ = 41932, MaxZ = 42060,
    },
}

local MapPlan = "Start@0,0,0;R1@0,0,0;Hearth@0,0,0;R3@0,21,0;Garden@0,0,0;R5@0,0,0;Throne@0,0,0"

-- ---------------------------------------------------------------------------
-- Small safe helpers.
-- ---------------------------------------------------------------------------

local function getAttribute(instance, name)
    local ok, value = pcall(function()
        return instance:GetAttribute(name)
    end)
    if ok then return value end
    return nil
end

local function readNumber(model, attributeName)
    local value = getAttribute(model, attributeName)
    if typeof(value) == "number" then
        return value
    end

    local child
    local ok = pcall(function()
        child = model:FindFirstChild(attributeName)
    end)
    if ok and child and (child:IsA("NumberValue") or child:IsA("IntValue")) then
        return child.Value
    end
    return nil
end

local function getModelPosition(model)
    local part = model.PrimaryPart
        or model:FindFirstChild("HumanoidRootPart", true)
        or model:FindFirstChildWhichIsA("BasePart", true)

    return part and part.Position or nil
end

local function getCurrentRunId()
    local chain = Workspace:FindFirstChild("XmasDungeon_Chain")
    local chain1 = chain and chain:FindFirstChild("Chain_1")
    if not chain1 then return nil end

    -- MapPlan is confirmed on Chain_1; run-id is not assumed to live here.
    return getAttribute(chain1, "_DungeonRun")
end

local function getChain1()
    local chain = Workspace:FindFirstChild("XmasDungeon_Chain")
    return chain and chain:FindFirstChild("Chain_1") or nil
end

local function detectPlayerRoom(position)
    local matches = {}
    for _, room in ipairs(Rooms) do
        if position.X >= room.MinX and position.X <= room.MaxX
            and position.Z >= room.MinZ and position.Z <= room.MaxZ then
            table.insert(matches, room)
        end
    end

    if #matches == 1 then
        return matches[1], "bounds"
    elseif #matches > 1 then
        return nil, "ambiguous"
    end
    return nil, "outside-known-bounds"
end

local function getRoomRuntime(room)
    local chain1 = getChain1()
    local folder = chain1 and chain1:FindFirstChild(room.Name)
    if not folder then return nil end

    return {
        XDIndex = getAttribute(folder, "XDIndex"),
        XDRoom = getAttribute(folder, "XDRoom"),
        Folder = folder,
    }
end

local function resolveMob(model)
    local animal = getAttribute(model, "Animal")
    if typeof(animal) == "string" and ByAnimal[animal] then
        return ByAnimal[animal]
    end

    local attackType = getAttribute(model, "AttackType")
    if typeof(attackType) == "string" and ByAttackType[attackType] then
        return ByAttackType[attackType]
    end

    return nil
end

local function hasChristmasDungeonEvidence(model)
    local xpScaler = getAttribute(model, "_XPScaler")
    if xpScaler == "XmasDungeon" then
        return true, "_XPScaler"
    end

    local runId = getAttribute(model, "_DungeonRun")
    if typeof(runId) == "string" and string.match(runId, "^XD_") then
        return true, "_DungeonRun"
    end

    -- A direct ObjectValue reference to one of the known Chain_1 room folders
    -- is also accepted as evidence, without treating a number as a room object.
    local roomValue = model:FindFirstChild("DungeonRoom")
    if roomValue and roomValue:IsA("ObjectValue") and roomValue.Value then
        local chain1 = getChain1()
        if chain1 and roomValue.Value.Parent == chain1 then
            for _, room in ipairs(Rooms) do
                if roomValue.Value.Name == room.Name then
                    return true, "DungeonRoom:ObjectValue"
                end
            end
        end
    end

    return false, "no-dungeon-marker"
end

local function identifyBoss(model, catalogEntry)
    if catalogEntry and catalogEntry.IsBoss then
        return true
    end

    -- Live Nutcracker King capture showed the exact casing _XdBoss.
    -- _XDBoss is retained as a compatibility check from earlier catalog notes.
    return getAttribute(model, "_XdBoss") == true
        or getAttribute(model, "_XDBoss") == true
end

local function scanMobs()
    local results = {}
    local folder = Workspace:FindFirstChild("Animal_Live")
    folder = folder and folder:FindFirstChild("Aggressors")
    if not folder then
        return results, "Workspace.Animal_Live.Aggressors not found"
    end

    local currentRun = getCurrentRunId()
    for _, instance in ipairs(folder:GetChildren()) do
        if instance:IsA("Model") then
            local catalogEntry = resolveMob(instance)
            if catalogEntry then
                local inDungeon, evidence = hasChristmasDungeonEvidence(instance)
                if inDungeon then
                    local dungeonRun = getAttribute(instance, "_DungeonRun")
                    local sameRun = (not currentRun) or (not dungeonRun) or (dungeonRun == currentRun)

                    local roomObject = instance:FindFirstChild("DungeonRoom")
                    local roomObjectName = nil
                    if roomObject and roomObject:IsA("ObjectValue") and roomObject.Value then
                        roomObjectName = roomObject.Value.Name
                    end

                    local health = readNumber(instance, "Health")
                    local maxHealth = readNumber(instance, "MaxHealth")
                    local state = getAttribute(instance, "_State")
                    local position = getModelPosition(instance)

                    table.insert(results, {
                        ModelName = instance.Name,
                        DisplayName = catalogEntry.DisplayName,
                        Animal = getAttribute(instance, "Animal"),
                        AttackType = getAttribute(instance, "AttackType"),
                        Tier = getAttribute(instance, "Tier"),
                        CatalogRoom = catalogEntry.Room,
                        DungeonRoomAttribute = getAttribute(instance, "_DungeonRoom"),
                        DungeonRoomObject = roomObjectName,
                        Health = health,
                        MaxHealth = maxHealth,
                        State = state,
                        IsBoss = identifyBoss(instance, catalogEntry),
                        IsAlive = health == nil and "HP n/a" or (health > 0),
                        RunId = dungeonRun,
                        SameRun = sameRun,
                        Evidence = evidence,
                        Position = position,
                    })
                end
            end
        end
    end

    table.sort(results, function(a, b)
        if a.IsBoss ~= b.IsBoss then return a.IsBoss end
        return a.DisplayName < b.DisplayName
    end)

    return results, nil
end

local function readPlayerPosition()
    local character = LocalPlayer.Character
    if not character then return nil end
    local root = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
    return root and root.Position or nil
end

local function readDungeonStatus()
    local gate = Workspace:FindFirstChild("XmasDungeonGate")
    if not gate then return "Gate: não encontrado" end

    local state = getAttribute(gate, "GateState")
    local count = getAttribute(gate, "GateCount")
    local maxCount = getAttribute(gate, "GateMax")
    return string.format("Gate: %s | Jogadores: %s/%s",
        tostring(state or "n/a"), tostring(count or "n/a"), tostring(maxCount or "n/a"))
end

-- ---------------------------------------------------------------------------
-- UI.
-- ---------------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "AmarasiDiagnostic"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 1000
gui.Parent = PlayerGui

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.fromOffset(570, 540)
main.Position = UDim2.new(0.5, -285, 0.5, -270)
main.BackgroundColor3 = Color3.fromRGB(20, 17, 29)
main.BorderSizePixel = 0
main.Parent = gui

local mainCorner = Instance.new("UICorner")
mainCorner.CornerRadius = UDim.new(0, 12)
mainCorner.Parent = main

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = Color3.fromRGB(133, 85, 190)
mainStroke.Thickness = 1.5
mainStroke.Parent = main

local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 48)
header.BackgroundColor3 = Color3.fromRGB(40, 28, 57)
header.BorderSizePixel = 0
header.Parent = main

local headerCorner = Instance.new("UICorner")
headerCorner.CornerRadius = UDim.new(0, 12)
headerCorner.Parent = header

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(15, 0)
title.Size = UDim2.new(1, -110, 1, 0)
title.Font = Enum.Font.GothamBold
title.Text = "AMARASI 👻"
title.TextColor3 = Color3.fromRGB(231, 211, 255)
title.TextSize = 21
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = header

local close = Instance.new("TextButton")
close.Name = "Close"
close.Size = UDim2.fromOffset(34, 30)
close.Position = UDim2.new(1, -42, 0, 9)
close.BackgroundColor3 = Color3.fromRGB(104, 61, 131)
close.BorderSizePixel = 0
close.Font = Enum.Font.GothamBold
close.Text = "X"
close.TextColor3 = Color3.new(1, 1, 1)
close.TextSize = 14
close.Parent = header
local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 7)
closeCorner.Parent = close

local subtitle = Instance.new("TextLabel")
subtitle.BackgroundTransparency = 1
subtitle.Position = UDim2.fromOffset(15, 55)
subtitle.Size = UDim2.new(1, -30, 0, 22)
subtitle.Font = Enum.Font.GothamMedium
subtitle.Text = "CHRISTMAS DUNGEON 2026  |  DIAGNOSTIC v0.1"
subtitle.TextColor3 = Color3.fromRGB(166, 151, 187)
subtitle.TextSize = 11
subtitle.TextXAlignment = Enum.TextXAlignment.Left
subtitle.Parent = main

local status = Instance.new("TextLabel")
status.Name = "Status"
status.BackgroundColor3 = Color3.fromRGB(32, 62, 49)
status.BorderSizePixel = 0
status.Position = UDim2.fromOffset(15, 84)
status.Size = UDim2.new(1, -30, 0, 28)
status.Font = Enum.Font.GothamBold
status.Text = "SOMENTE LEITURA — aguardando leitura"
status.TextColor3 = Color3.fromRGB(160, 235, 190)
status.TextSize = 11
status.Parent = main
local statusCorner = Instance.new("UICorner")
statusCorner.CornerRadius = UDim.new(0, 7)
statusCorner.Parent = status

local refresh = Instance.new("TextButton")
refresh.Name = "Refresh"
refresh.Position = UDim2.fromOffset(15, 122)
refresh.Size = UDim2.fromOffset(150, 32)
refresh.BackgroundColor3 = Color3.fromRGB(105, 69, 151)
refresh.BorderSizePixel = 0
refresh.Font = Enum.Font.GothamBold
refresh.Text = "ATUALIZAR"
refresh.TextColor3 = Color3.new(1, 1, 1)
refresh.TextSize = 12
refresh.Parent = main
local refreshCorner = Instance.new("UICorner")
refreshCorner.CornerRadius = UDim.new(0, 7)
refreshCorner.Parent = refresh

local minimize = Instance.new("TextButton")
minimize.Name = "Minimize"
minimize.Position = UDim2.fromOffset(175, 122)
minimize.Size = UDim2.fromOffset(105, 32)
minimize.BackgroundColor3 = Color3.fromRGB(62, 53, 76)
minimize.BorderSizePixel = 0
minimize.Font = Enum.Font.GothamBold
minimize.Text = "MINIMIZAR"
minimize.TextColor3 = Color3.new(1, 1, 1)
minimize.TextSize = 11
minimize.Parent = main
local minimizeCorner = Instance.new("UICorner")
minimizeCorner.CornerRadius = UDim.new(0, 7)
minimizeCorner.Parent = minimize

local scroll = Instance.new("ScrollingFrame")
scroll.Name = "Output"
scroll.Position = UDim2.fromOffset(15, 166)
scroll.Size = UDim2.new(1, -30, 1, -181)
scroll.BackgroundColor3 = Color3.fromRGB(12, 11, 18)
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 5
scroll.ScrollBarImageColor3 = Color3.fromRGB(130, 91, 174)
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.Parent = main
local scrollCorner = Instance.new("UICorner")
scrollCorner.CornerRadius = UDim.new(0, 8)
scrollCorner.Parent = scroll

local output = Instance.new("TextLabel")
output.Name = "Text"
output.BackgroundTransparency = 1
output.Position = UDim2.fromOffset(10, 9)
output.Size = UDim2.new(1, -20, 0, 100)
output.Font = Enum.Font.Code
output.TextColor3 = Color3.fromRGB(225, 219, 234)
output.TextSize = 12
output.TextXAlignment = Enum.TextXAlignment.Left
output.TextYAlignment = Enum.TextYAlignment.Top
output.TextWrapped = true
output.Text = "Clique em ATUALIZAR para iniciar a leitura."
output.Parent = scroll

local minimized = false
local fullSize = main.Size
local minimizedSize = UDim2.fromOffset(570, 160)

minimize.Activated:Connect(function()
    minimized = not minimized
    if minimized then
        main.Size = minimizedSize
        scroll.Visible = false
        minimize.Text = "EXPANDIR"
    else
        main.Size = fullSize
        scroll.Visible = true
        minimize.Text = "MINIMIZAR"
    end
end)

close.Activated:Connect(function()
    gui:Destroy()
end)

-- Drag the panel by its header.
do
    local dragging = false
    local dragStart, startPosition

    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPosition = main.Position
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            main.Position = UDim2.new(
                startPosition.X.Scale,
                startPosition.X.Offset + delta.X,
                startPosition.Y.Scale,
                startPosition.Y.Offset + delta.Y
            )
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

-- ---------------------------------------------------------------------------
-- Render diagnostic snapshot.
-- ---------------------------------------------------------------------------

local function buildReport()
    local lines = {}
    local function add(line) table.insert(lines, line) end

    add("AMARASI 👻  |  DIAGNOSTIC v0.1")
    add(string.rep("=", 54))
    add(os.date("%d/%m/%Y %H:%M:%S"))
    add("")

    add("[ JOGADOR ]")
    local playerPosition = readPlayerPosition()
    if playerPosition then
        add(string.format("Posição: X %.2f | Y %.2f | Z %.2f",
            playerPosition.X, playerPosition.Y, playerPosition.Z))
        local room, reason = detectPlayerRoom(playerPosition)
        if room then
            add("Sala estimada: " .. room.Name)
            add(string.format("Catálogo: XDIndex %d | XDRoom %d", room.XDIndex, room.XDRoom))
            local runtime = getRoomRuntime(room)
            if runtime then
                add(string.format("Runtime: XDIndex %s | XDRoom %s",
                    tostring(runtime.XDIndex), tostring(runtime.XDRoom)))
            else
                add("Pasta desta sala não encontrada em Chain_1.")
            end
        elseif reason == "ambiguous" then
            add("Sala estimada: ambígua (limites sobrepostos).")
        else
            add("Sala estimada: fora dos limites conhecidos / transição.")
        end
    else
        add("Personagem ou HumanoidRootPart indisponível.")
    end

    add("")
    add("[ DUNGEON ]")
    add(readDungeonStatus())
    local chain1 = getChain1()
    local runtimeMapPlan = chain1 and getAttribute(chain1, "MapPlan")
    add("MapPlan documentado: " .. MapPlan)
    add("MapPlan runtime: " .. tostring(runtimeMapPlan or "não encontrado"))

    add("")
    add("[ INIMIGOS RECONHECIDOS ]")
    local mobs, scanError = scanMobs()
    if scanError then
        add(scanError)
    elseif #mobs == 0 then
        add("Nenhum mob do catálogo com marcador de dungeon foi encontrado.")
    else
        add("Total: " .. tostring(#mobs))
        for index, mob in ipairs(mobs) do
            add("")
            add(string.format("%d) %s%s", index, mob.DisplayName, mob.IsBoss and "  [BOSS]" or ""))
            add("   Animal: " .. tostring(mob.Animal))
            add("   AttackType: " .. tostring(mob.AttackType))
            add("   Tier: " .. tostring(mob.Tier))
            add("   _DungeonRoom: " .. tostring(mob.DungeonRoomAttribute))
            add("   DungeonRoom ObjectValue: " .. tostring(mob.DungeonRoomObject))
            add("   HP: " .. tostring(mob.Health) .. " / " .. tostring(mob.MaxHealth))
            add("   Estado: " .. tostring(mob.State or "n/a"))
            add("   Vivo: " .. tostring(mob.IsAlive))
            add("   Execução: " .. tostring(mob.RunId or "n/a") .. " | mesma execução: " .. tostring(mob.SameRun))
            add("   Evidência dungeon: " .. tostring(mob.Evidence))
            if mob.Position then
                add(string.format("   Posição: %.1f, %.1f, %.1f",
                    mob.Position.X, mob.Position.Y, mob.Position.Z))
            end
        end
    end

    add("")
    add("[ CATÁLOGO ]")
    for _, entry in ipairs(MobCatalog) do
        add(string.format("%s | Sala %d | %s",
            entry.DisplayName, entry.Room, entry.IsBoss and "BOSS" or entry.Tier))
    end

    add("")
    add(string.rep("=", 54))
    add("DIAGNÓSTICO SOMENTE LEITURA")
    add("Sem combate, teleporte, coleta ou RemoteEvents.")

    return table.concat(lines, "\n")
end

local function refreshReport()
    status.Text = "LENDO DADOS VISÍVEIS..."
    status.BackgroundColor3 = Color3.fromRGB(72, 57, 35)
    status.TextColor3 = Color3.fromRGB(255, 220, 160)

    local ok, report = pcall(buildReport)
    if ok then
        output.Text = report
        task.wait()
        scroll.CanvasSize = UDim2.new(0, 0, 0, output.TextBounds.Y + 20)
        status.Text = "LEITURA CONCLUÍDA — SOMENTE LEITURA"
        status.BackgroundColor3 = Color3.fromRGB(32, 62, 49)
        status.TextColor3 = Color3.fromRGB(160, 235, 190)
    else
        output.Text = "Falha ao atualizar diagnóstico:\n" .. tostring(report)
        status.Text = "ERRO NA LEITURA"
        status.BackgroundColor3 = Color3.fromRGB(75, 35, 40)
        status.TextColor3 = Color3.fromRGB(255, 175, 175)
    end
end

refresh.Activated:Connect(refreshReport)

-- First read and periodic refresh. This loop only reads state and updates UI.
task.spawn(function()
    refreshReport()
    while gui.Parent do
        task.wait(4)
        if gui.Parent and not minimized then
            refreshReport()
        end
    end
end)

print("AMARASI Diagnostic v0.1 carregado. Modo somente leitura.")
