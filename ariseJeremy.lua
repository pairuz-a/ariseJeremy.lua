local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService  = game:GetService("UserInputService")
local VirtualUser       = game:GetService("VirtualUser")
local Workspace         = game:GetService("Workspace")
local RunService        = game:GetService("RunService")
local Lighting          = game:GetService("Lighting")

local LocalPlayer    = Players.LocalPlayer
local BrainrotConfig = require(ReplicatedStorage.Data.BrainrotConfig)
local GameEvents     = require(ReplicatedStorage.Modules.GameEvents)
local ClientData     = require(LocalPlayer.PlayerScripts:WaitForChild("ClientDataController"))

pcall(function()
    if type(getgenv().__WW_STOP) == "function" then
        getgenv().__WW_STOP()
    end
end)
pcall(function()
    if type(getgenv().SetAutoAbsorb) == "function" then
        getgenv().SetAutoAbsorb(false)
    end
end)

local function safeRequire(path)
    local node = ReplicatedStorage
    for _, part in ipairs(path) do
        node = node and node:FindFirstChild(part)
    end
    if not node then
        return nil
    end
    local ok, mod = pcall(require, node)
    if ok and type(mod) == "table" then
        return mod
    end
    return nil
end

local RebirthShopConfig  = safeRequire({"Config", "RebirthShopConfig"})
local PlaytimeGiftConfig = safeRequire({"Config", "PlaytimeGiftConfig"})
local BrewConfig         = safeRequire({"Config", "BrewConfig"})
local DungeonConfig      = safeRequire({"Config", "DungeonConfig"})
local StatsCalculator    = safeRequire({"Modules", "StatsCalculator"})

local repo = "https://raw.githubusercontent.com/deividcomsono/Obsidian/main/"
local function replace_once(src, needle, repl)
    local a, b = string.find(src, needle, 1, true)
    if not a then
        return src
    end
    return string.sub(src, 1, a - 1) .. repl .. string.sub(src, b + 1)
end
local uiOk, Library = pcall(function()
    local src = game:HttpGet(repo .. "Library.lua")
    src = src:gsub("\r\n", "\n")
    src = replace_once(src,
        "local protectgui = protectgui or (syn and syn.protect_gui) or function() end",
        "local protectgui = function() end")
    src = replace_once(src,
        "local gethui = gethui or function()\n    return CoreGui\nend",
        "local gethui = function()\n    return game:GetService(\"Players\").LocalPlayer:WaitForChild(\"PlayerGui\")\nend")
    return loadstring(src)()
end)
if not uiOk or not Library then
    error("[WW] failed to load Obsidian UI: " .. tostring(Library))
end

local Options = Library.Options
local Toggles = Library.Toggles
local Labels = Library.Labels

Library.ShowToggleFrameInKeybinds = true

local Window = Library:CreateWindow({
    Title = "Arise AutoFarm",
    Footer = "v4 · full progression",
    ToggleKeybind = Enum.KeyCode.RightControl,
    Center = true,
    AutoShow = true,
    Resizable = true,
    NotifySide = "Right",
})

local Config = {
    autoAttack = true,
    autoArise = true,
    autoEquipBest = true,
    autoResolveChoice = true,
    resolveChoiceMode = "Arise",
    antiAfk = true,

    autoSell = true,
    autoRebirth = true,
    autoLoot = true,
    autoUpgrade = true,
    autoRebirthUpgrade = true,
    autoPlaytime = true,
    autoQuest = true,
    autoAura = true,
    auraEquipBest = true,
    autoBrew = true,
    autoFeed = true,
    autoFuse = true,

    autoDungeon = false,
    dungeonPrivate = true,
    dungeonFloorMode = "checkpoint",
    dungeonStartFloor = 1,
    dungeonStopFloor = 50,
    dungeonRejoinDelay = 1.5,

    autoBoss = false,
    bossId = "Auto",
    bossFallback = false,
    bossResolve = "Arise",
    bossAssist = false,

    respectBiomeLocks = true,
    returnIfLocked = true,
    bestAreaOnly = true,
    hideCutscene = true,
    inventoryFullMode = "fuse_then_sell",

    ariseRadius = 8,
    moveSpeed = 46,
    autoWarp = true,
    warpMinDistance = 90,
    warpCooldown = 3,
    engageRange = 14,
    sellKeepFree = 2,
    sellBatchMax = 8,
    rebirthDelay = 1.5,
    lootInterval = 4,
    upgradeInterval = 1.2,
    scanInterval = 0.12,
    respawnGrace = 0.25,
    targetPriority = "rarity",
    debug = false,
}

local CutsceneState = {
    module = nil,
    originals = {},
}

local CUTSCENE_FNS = {"PlayCutsceneById", "PlayAuraCutscene", "PlayAbsorbCutscene"}

local function sweepCutsceneArtifacts()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        for _, name in ipairs({"AbsorbCutsceneGui", "AriseCutsceneGui", "NewAuraCutsceneGui"}) do
            local gui = pg:FindFirstChild(name)
            if gui then
                gui:Destroy()
            end
        end
    end
    local stage = Workspace:FindFirstChild("AriseCutsceneStage")
    if stage then
        stage:Destroy()
    end
    for _, name in ipairs({"__AriseCutsceneCC", "__AriseCutsceneBloom", "__AriseCutsceneDOF"}) do
        local fx = Lighting:FindFirstChild(name)
        if fx then
            fx:Destroy()
        end
    end
    local cam = Workspace.CurrentCamera
    if cam and cam.CameraType == Enum.CameraType.Scriptable then
        cam.CameraType = Enum.CameraType.Custom
        cam.FieldOfView = 70
    end
end

local function applyHideCutscene(on)
    if not CutsceneState.module then
        local ok, mod = pcall(function()
            return require(LocalPlayer.PlayerScripts:WaitForChild("AriseCutsceneController", 5))
        end)
        if ok and type(mod) == "table" then
            CutsceneState.module = mod
            for _, fn in ipairs(CUTSCENE_FNS) do
                if type(mod[fn]) == "function" then
                    CutsceneState.originals[fn] = mod[fn]
                end
            end
        end
    end
    local mod = CutsceneState.module
    if mod then
        for _, fn in ipairs(CUTSCENE_FNS) do
            if on then
                mod[fn] = function() end
            elseif CutsceneState.originals[fn] then
                mod[fn] = CutsceneState.originals[fn]
            end
        end
    end
    if on then
        sweepCutsceneArtifacts()
    end
    return mod ~= nil
end

applyHideCutscene(Config.hideCutscene)

local RARITY_RANK = {
    Common = 1, Uncommon = 2, Rare = 3, Epic = 4,
    Legendary = 5, Mythic = 6, Secret = 7, Divine = 8, Omega = 9,
}

local function getEvent(name)
    local ok, remote = pcall(function()
        return GameEvents.GetEvent(name)
    end)
    if ok and remote then
        return remote
    end
    local folder = ReplicatedStorage:FindFirstChild("GameEvents")
    return folder and folder:FindFirstChild(name) or nil
end

local function fire(name, ...)
    local remote = getEvent(name)
    if not remote then
        if Config.debug then
            warn(("[WW] missing remote: %s"):format(tostring(name)))
        end
        return false
    end
    local args = table.pack(...)
    local ok, err = pcall(function()
        return remote:FireServer(table.unpack(args, 1, args.n))
    end)
    if not ok then
        warn(("[WW] fire %s failed: %s"):format(tostring(name), tostring(err)))
    end
    return ok
end

local function onEvent(name, fn)
    local remote = getEvent(name)
    if not remote then
        return nil
    end
    local conn
    local ok = pcall(function()
        conn = remote.OnClientEvent:Connect(fn)
    end)
    if ok then
        return conn
    end
    return nil
end

local lastData = nil

local function getData()
    local ok, d = pcall(ClientData.GetData)
    if ok and type(d) == "table" then
        lastData = d
        return d
    end
    return lastData
end

local function getRebirths()
    local d = getData()
    return (d and tonumber(d.Rebirths)) or 0
end

local function capacityOf(d)
    local base = tonumber(d.BaseCapacity) or 20
    if StatsCalculator and type(StatsCalculator.ComputeStats) == "function" then
        local ok, stats = pcall(StatsCalculator.ComputeStats, d)
        if ok and type(stats) == "table" and type(stats.Capacity) == "number" then
            return math.floor(base + stats.Capacity)
        end
    end
    local upgrades = d.RebirthUpgrades or {}
    local bonus = (tonumber(upgrades.CapacityBonus) or 0) * 5
    return base + bonus
end

local function backpackCount(d)
    local n = 0
    for _ in pairs(d.Backpack or {}) do
        n = n + 1
    end
    return n
end

local function inArmy(d, key)
    for _, k in pairs(d.Army or {}) do
        if k == key then
            return true
        end
    end
    return false
end

local function rebirthCost(d)
    local base = tonumber(BrainrotConfig.REBIRTH_BASE_COST) or 12000
    local mult = tonumber(BrainrotConfig.REBIRTH_COST_MULTIPLIER) or 3
    return math.floor(base * mult ^ (tonumber(d.Rebirths) or 0))
end

local function brainrotDef(key, entry)
    local cfg = BrainrotConfig.Brainrots
    if type(cfg) ~= "table" then
        return nil
    end
    local id = key
    if type(entry) == "table" then
        id = entry.Id or entry.BrainrotId or entry.Name or key
    end
    return cfg[id] or cfg[tostring(key)]
end

local function rarityRank(cfg)
    if not cfg then
        return 0
    end
    local r = cfg.Rarity or cfg.RarityName or cfg.TierName or cfg.Tier or ""
    if type(r) == "number" then
        return r
    end
    return RARITY_RANK[tostring(r)] or 0
end

local function sellValue(key, entry, cfg)
    if type(entry) == "table" then
        local v = tonumber(entry.Value or entry.SellValue or entry.Price)
        if v then
            return v
        end
    end
    if cfg then
        local v = tonumber(cfg.SellValue or cfg.Price or cfg.Value or cfg.BaseValue)
        if v then
            return v
        end
    end
    return rarityRank(cfg) * 100
end

local function biomeDef(id)
    local biomes = BrainrotConfig.Biomes
    if type(biomes) ~= "table" then
        return nil
    end
    return biomes[id]
end

local function biomeRequiredRebirths(def)
    if type(def) ~= "table" then
        return 0
    end
    return tonumber(def.MinRebirths or def.RebirthRequirement or def.RebirthsRequired or 0) or 0
end

local function biomeUnlocked(id)
    if not Config.respectBiomeLocks then
        return true
    end
    local def = biomeDef(id)
    if not def then
        return true
    end
    return getRebirths() >= biomeRequiredRebirths(def)
end

local function biomeAt(pos)
    if typeof(pos) ~= "Vector3" then
        return nil
    end
    local biomes = BrainrotConfig.Biomes
    if type(biomes) ~= "table" then
        return nil
    end
    for id, def in pairs(biomes) do
        if type(def) == "table" then
            local center = def.Position
            local size = def.Size
            if typeof(center) == "Vector3" and typeof(size) == "Vector3" then
                if
                    math.abs(pos.X - center.X) <= math.abs(size.X) / 2 + 4
                    and math.abs(pos.Y - center.Y) <= math.abs(size.Y) / 2 + 16
                    and math.abs(pos.Z - center.Z) <= math.abs(size.Z) / 2 + 4
                then
                    return id
                end
            end
        end
    end
    return nil
end

local function lockedBiomeAt(pos)
    if not Config.respectBiomeLocks or typeof(pos) ~= "Vector3" then
        return false, nil
    end
    local biomes = BrainrotConfig.Biomes
    if type(biomes) ~= "table" then
        return false, nil
    end
    local rebirths = getRebirths()
    for id, def in pairs(biomes) do
        if type(def) == "table" then
            local req = biomeRequiredRebirths(def)
            if req > rebirths then
                local center = def.Position
                local size = def.Size
                if typeof(center) == "Vector3" and typeof(size) == "Vector3" then
                    if
                        math.abs(pos.X - center.X) <= math.abs(size.X) / 2 + 4
                        and math.abs(pos.Y - center.Y) <= math.abs(size.Y) / 2 + 16
                        and math.abs(pos.Z - center.Z) <= math.abs(size.Z) / 2 + 4
                    then
                        return true, id
                    end
                end
            end
        end
    end
    return false, nil
end

local function bestUnlockedBiomeId()
    local biomes = BrainrotConfig.Biomes
    if type(biomes) ~= "table" then
        return nil
    end
    local rebirths = getRebirths()
    local bestId, bestReq, bestZ = nil, -1, math.huge
    for id, def in pairs(biomes) do
        if type(def) == "table" then
            local req = biomeRequiredRebirths(def)
            if req <= rebirths then
                local pos = def.Position
                local z = (typeof(pos) == "Vector3") and pos.Z or 0
                if req > bestReq or (req == bestReq and z < bestZ) then
                    bestId = id
                    bestReq = req
                    bestZ = z
                end
            end
        end
    end
    return bestId
end

local function isBossModel(model)
    if not model then
        return false
    end
    if model:GetAttribute("IsBiomeBoss") == true then
        return true
    end
    return string.find(model.Name, "_WorldBoss", 1, true) ~= nil
end

local function isDungeonMob(model)
    if not model then
        return false
    end
    return model:GetAttribute("IsDungeonMob") == true and model:GetAttribute("IsBiomeBoss") ~= true
end

local function isWildModel(model)
    if not model then
        return false
    end
    return model:GetAttribute("BrainrotId") ~= nil and not isBossModel(model) and model:GetAttribute("IsDungeonMob") ~= true
end

local FarmState = {
    target = nil,
    resolving = false,
    graceUntil = 0,
    engaged = nil,
    engagedAt = 0,
    nextResolveAt = 0,
    wasAttacking = false,
    blacklist = setmetatable({}, { __mode = "k" }),
    status = "booting...",
    targetText = "no target",
    mode = "wild",
    alive = true,
}

local DungeonState = {
    myParty = nil,
    hud = nil,
    inRun = false,
    lastHudAt = 0,
    managed = false,
    paused = false,
    nextActionAt = 0,
    readySentAt = 0,
    exitPad = nil,
    exitRoom = nil,
    exitStartedAt = 0,
    playerAnchored = false,
    lastFloor = 0,
    statusText = "idle",
}

local AuraState = {
    nextTry = 0,
    nextEquip = 0,
    lastRolled = "",
    nextPlaytime = 0,
    nextClaim = 0,
    nextQuest = 0,
    questBusy = false,
    paySync = 0,
    nextUpgrade = 0,
    nextRebirthUpgrade = 0,
    nextBrew = 0,
    nextFeed = 0,
    nextFuse = 0,
    nextSell = 0,
    nextRebirth = 0,
    nextLoot = 0,
    nextDungeon = 0,
    nextUi = 0,
    nextCutSweep = 0,
}

local PlaytimeState = { payload = nil }

local function getCharacterParts()
    local char = LocalPlayer.Character
    if not char then
        return nil, nil, nil
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local hrp = char:FindFirstChild("HumanoidRootPart")
    return char, hum, hrp
end

local function aliveFolder()
    return Workspace:FindFirstChild("BrainrotsAlive")
end

local MoveState = {
    active = false,
    dest = nil,
    arrive = 1.0,
}

local function setMoveDestination(dest, arrive)
    if typeof(dest) ~= "Vector3" then
        MoveState.active = false
        MoveState.dest = nil
        return
    end
    MoveState.active = true
    MoveState.dest = dest
    MoveState.arrive = arrive or 1.0
end

local function clearMoveDestination()
    MoveState.active = false
    MoveState.dest = nil
end

local WarpState = {
    lastAt = -100,
    lastBiome = nil,
}

local function warpToBiome(biomeId)
    if not Config.autoWarp or type(biomeId) ~= "string" or biomeId == "" then
        return false
    end
    if DungeonState.inRun then
        return false
    end
    if not biomeUnlocked(biomeId) then
        return false
    end
    local _, _, hrpNow = getCharacterParts()
    if hrpNow and biomeAt(hrpNow.Position) == biomeId then
        return false
    end
    local now = os.clock()
    if now - WarpState.lastAt < Config.warpCooldown then
        return false
    end
    WarpState.lastAt = now
    WarpState.lastBiome = biomeId
    clearMoveDestination()
    return fire("ShopAction", "TeleportBiome", biomeId)
end

RunService.Heartbeat:Connect(function(dt)
    if not FarmState.alive or not MoveState.active or not MoveState.dest then
        return
    end
    local _, hum, hrp = getCharacterParts()
    if not hrp or (hum and hum.Health <= 0) then
        return
    end
    local delta = MoveState.dest - hrp.Position
    local dist = delta.Magnitude
    if dist <= MoveState.arrive then
        return
    end
    local speed = tonumber(Config.moveSpeed) or 46
    local step = math.min(speed * dt, dist - MoveState.arrive * 0.5)
    if step <= 0 then
        return
    end
    local unit = delta.Unit
    local nextPos = hrp.Position + unit * step
    local look = Vector3.new(MoveState.dest.X, nextPos.Y, MoveState.dest.Z)
    if (look - nextPos).Magnitude < 0.1 then
        look = nextPos + Vector3.new(unit.X, 0, unit.Z)
    end
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
    if hrp.Anchored then
        hrp.Anchored = false
    end
    hrp.CFrame = CFrame.lookAt(nextPos, look)
end)

local safeCFrame = nil
local lockedRescueUntil = 0

local function rememberSafeSpot(hrp)
    if hrp and not lockedBiomeAt(hrp.Position) then
        safeCFrame = hrp.CFrame
    end
end

local function rescueFromLockedBiome(hrp)
    if not hrp or not Config.returnIfLocked then
        return false
    end
    local locked, id = lockedBiomeAt(hrp.Position)
    if not locked then
        return false
    end
    local now = os.clock()
    if now < lockedRescueUntil then
        return true
    end
    lockedRescueUntil = now + 1
    local warped = warpToBiome("StarterMeadow")
    if not warped then
        local dest = safeCFrame
        if not dest then
            local spawn = Workspace:FindFirstChildOfClass("SpawnLocation")
            if spawn then
                dest = spawn.CFrame + Vector3.new(0, 4, 0)
            end
        end
        if dest then
            if DungeonState.playerAnchored then
                hrp.Anchored = false
                DungeonState.playerAnchored = false
            end
            setMoveDestination(dest.Position + Vector3.new(0, 3, 0), 1.5)
        end
    end
    FarmState.status = "returned from locked " .. tostring(id)
    if Config.debug then
        warn("[WW] returned from locked biome: " .. tostring(id))
    end
    return true
end

local function currentQuest()
    local d = getData()
    if d and type(d.ActiveQuest) == "table" then
        return d.ActiveQuest
    end
    return nil
end

local function activeQuestBiome()
    if not Config.autoQuest then
        return nil
    end
    local q = currentQuest()
    if type(q) ~= "table" or q.Completed == true then
        return nil
    end
    local tb = q.TargetBiome
    if type(tb) ~= "string" or tb == "" then
        return nil
    end
    if not biomeUnlocked(tb) then
        return nil
    end
    return tb
end

local function wildFocusBiome()
    if not Config.bestAreaOnly then
        return nil
    end
    local questBiome = activeQuestBiome()
    if questBiome then
        return questBiome
    end
    return bestUnlockedBiomeId()
end

local function collectTargets(mode)
    local folder = aliveFolder()
    if not folder then
        return {}
    end
    local out = {}
    local me = LocalPlayer.UserId
    local now = os.clock()
    local bestBiome = nil
    if mode == "wild" then
        bestBiome = wildFocusBiome()
    end
    for _, model in ipairs(folder:GetChildren()) do
        if model:IsA("Model") then
            local id = model:GetAttribute("BrainrotId")
            if id then
                local include = false
                local biomeId = model:GetAttribute("BiomeId")
                if mode == "dungeon" then
                    include = isDungeonMob(model)
                elseif mode == "boss" then
                    include = isBossModel(model) and (Config.bossId == "" or Config.bossId == "Auto" or Config.bossId == id)
                    if include then
                        include = biomeUnlocked(biomeId)
                    end
                else
                    include = isWildModel(model) and biomeUnlocked(biomeId)
                    if include and bestBiome and biomeId ~= bestBiome then
                        include = false
                    end
                end
                if include then
                    local by = model:GetAttribute("BeingArisedBy")
                    local bannedUntil = FarmState.blacklist[model]
                    if (not by or by == me) and (not bannedUntil or bannedUntil <= now) then
                        local ok, pivot = pcall(function()
                            return model:GetPivot()
                        end)
                        if ok and pivot then
                            local pos = pivot.Position
                            if mode == "dungeon" or not lockedBiomeAt(pos) then
                                local cfg = brainrotDef(id, nil)
                                out[#out + 1] = {
                                    model = model,
                                    id = id,
                                    biome = biomeId,
                                    pos = pos,
                                    rarity = rarityRank(cfg),
                                    hp = tonumber(model:GetAttribute("HP")) or 0,
                                    elite = model:GetAttribute("IsDungeonElite") == true,
                                }
                            end
                        end
                    end
                end
            end
        end
    end
    return out
end

local function pickTarget(list, mePos, mode)
    if #list == 0 then
        return nil
    end
    if mode == "dungeon" then
        table.sort(list, function(a, b)
            if a.hp ~= b.hp and a.hp > 0 and b.hp > 0 then
                return a.hp < b.hp
            end
            if mePos then
                return (a.pos - mePos).Magnitude < (b.pos - mePos).Magnitude
            end
            return tostring(a.id) < tostring(b.id)
        end)
        return list[1]
    end
    if mode == "boss" then
        if mePos then
            table.sort(list, function(a, b)
                return (a.pos - mePos).Magnitude < (b.pos - mePos).Magnitude
            end)
        end
        return list[1]
    end
    if Config.targetPriority == "nearest" and mePos then
        table.sort(list, function(a, b)
            return (a.pos - mePos).Magnitude < (b.pos - mePos).Magnitude
        end)
        return list[1]
    end
    local quest = nil
    if Config.targetPriority == "quest" then
        quest = currentQuest()
    end
    local questBiome = quest and not quest.Completed and quest.TargetBiome or nil
    table.sort(list, function(a, b)
        if questBiome then
            local aq = a.biome == questBiome
            local bq = b.biome == questBiome
            if aq ~= bq then
                return aq
            end
        end
        if a.rarity ~= b.rarity then
            return a.rarity > b.rarity
        end
        if mePos then
            return (a.pos - mePos).Magnitude < (b.pos - mePos).Magnitude
        end
        return tostring(a.id) < tostring(b.id)
    end)
    return list[1]
end

local function placeNear(pos, radius, biomeId)
    local _, hum, hrp = getCharacterParts()
    if not hrp or (hum and hum.Health <= 0) then
        return false
    end
    if DungeonState.playerAnchored then
        hrp.Anchored = false
        DungeonState.playerAnchored = false
    end
    local dist = (pos - hrp.Position).Magnitude
    if not (DungeonState.inRun and Config.autoDungeon) then
        local here = biomeAt(hrp.Position)
        local needWarp = false
        if biomeId then
            needWarp = here ~= biomeId
        else
            needWarp = dist > (tonumber(Config.warpMinDistance) or 90)
        end
        if needWarp and Config.autoWarp and biomeId and warpToBiome(biomeId) then
            return "warping"
        end
    end
    local delta = pos - hrp.Position
    local flat = Vector3.new(delta.X, 0, delta.Z)
    if flat.Magnitude < 0.05 then
        flat = Vector3.new(1, 0, 0)
    end
    flat = flat.Unit
    local dest = Vector3.new(pos.X - flat.X * radius, pos.Y + 3, pos.Z - flat.Z * radius)
    if not (DungeonState.inRun and Config.autoDungeon) and lockedBiomeAt(dest) then
        return false
    end
    setMoveDestination(dest, 0.75)
    return "walking"
end

local function stopAttackOnce()
    FarmState.engaged = nil
    if FarmState.wasAttacking then
        FarmState.wasAttacking = false
        fire("StopAttack")
    end
end

local function clearTarget(cancelArise)
    if cancelArise and FarmState.resolving then
        fire("CancelArise")
    end
    FarmState.target = nil
    FarmState.resolving = false
    FarmState.nextResolveAt = 0
    FarmState.engaged = nil
end

local function releaseAnchor(hrp)
    if DungeonState.playerAnchored then
        DungeonState.playerAnchored = false
        if hrp then
            hrp.Anchored = false
        end
    end
end

local function findRoomModel()
    for _, v in ipairs(Workspace:GetChildren()) do
        if v:IsA("Model") and string.find(v.Name, "DungeonRoom", 1, true) then
            return v
        end
    end
    return nil
end

local function stepDungeonExit(now, hrp)
    local room = findRoomModel()
    if not room then
        return false
    end
    if DungeonState.exitRoom ~= room or DungeonState.exitStartedAt == 0 then
        DungeonState.exitRoom = room
        DungeonState.exitStartedAt = now
        DungeonState.exitPad = nil
    end
    local elapsed = now - DungeonState.exitStartedAt
    local names = {"ExitLandingPad", "ExitPortalBack", "ExitBarrier"}
    local pick = names[1]
    if elapsed > 2.2 then
        pick = names[2]
    end
    if elapsed > 4.4 then
        pick = names[3]
    end
    local part = room:FindFirstChild(pick, true)
    if not part or not part:IsA("BasePart") then
        part = room:FindFirstChild("ExitLandingPad", true)
    end
    if not part or not part:IsA("BasePart") then
        return false
    end
    DungeonState.exitPad = part
    releaseAnchor(hrp)
    local dest
    if elapsed <= 2.2 then
        dest = part.Position + Vector3.new(0, 2.6, 0)
    else
        local portal = room:FindFirstChild("ExitPortalBack", true)
        local targetPos = part.Position
        if portal and portal:IsA("BasePart") then
            targetPos = portal.Position
        end
        local dir = Vector3.new(targetPos.X - part.Position.X, 0, targetPos.Z - part.Position.Z)
        if dir.Magnitude < 0.1 then
            dir = Vector3.new(0, 0, -1)
        end
        dest = part.Position + dir.Unit * 2 + Vector3.new(0, 2.6, 0)
    end
    setMoveDestination(dest, 0.4)
    return true
end

local function resolveTarget(now, target, mode)
    if now < FarmState.nextResolveAt then
        return
    end
    FarmState.nextResolveAt = now + 0.65
    FarmState.resolving = true
    local choice = Config.resolveChoiceMode
    if mode == "boss" and Config.bossResolve then
        choice = Config.bossResolve
    end
    fire("ResolveDefeatedBrainrot", target.model, choice)
    FarmState.status = "claiming " .. tostring(target.id)
end

local function decideMode()
    if Config.autoDungeon and not DungeonState.paused then
        return "dungeon"
    end
    if Config.autoBoss then
        local hasBoss = false
        local folder = aliveFolder()
        if folder then
            for _, m in ipairs(folder:GetChildren()) do
                if m:IsA("Model") and isBossModel(m) then
                    local id = m:GetAttribute("BrainrotId")
                    if id and (Config.bossId == "" or Config.bossId == "Auto" or Config.bossId == id) and biomeUnlocked(m:GetAttribute("BiomeId")) then
                        hasBoss = true
                        break
                    end
                end
            end
        end
        if hasBoss or not Config.bossFallback then
            return "boss"
        end
    end
    return "wild"
end

local function updateCombat(now)
    local _, hum, hrp = getCharacterParts()
    if not (hum and hrp and hum.Health > 0) then
        FarmState.status = "waiting for character..."
        FarmState.targetText = "—"
        clearMoveDestination()
        return
    end
    if AuraState.questBusy then
        FarmState.status = "quest errand"
        return
    end
    local inDungeonRun = Config.autoDungeon and DungeonState.inRun
    if not inDungeonRun then
        rememberSafeSpot(hrp)
        if rescueFromLockedBiome(hrp) then
            clearTarget(true)
            stopAttackOnce()
            return
        end
    end
    if not aliveFolder() then
        clearTarget(false)
        stopAttackOnce()
        clearMoveDestination()
        FarmState.status = "waiting for BrainrotsAlive"
        FarmState.targetText = "—"
        return
    end

    local mode = decideMode()
    FarmState.mode = mode

    local target = FarmState.target
    if target then
        local model = target.model
        local valid = model and model.Parent == aliveFolder() and target.mode == mode
        if valid and mode == "dungeon" then
            valid = isDungeonMob(model)
        elseif valid and mode == "boss" then
            valid = isBossModel(model) and (Config.bossId == "" or Config.bossId == "Auto" or Config.bossId == target.id)
        elseif valid and mode == "wild" then
            valid = isWildModel(model)
            if valid then
                local focus = wildFocusBiome()
                if focus and model:GetAttribute("BiomeId") ~= focus then
                    valid = false
                end
            end
        end
        if not valid then
            local wasClaiming = FarmState.resolving
            local wasAwaiting = model and target and (model:GetAttribute("AwaitingChoice") == true)
            local hpNow = model and tonumber(model:GetAttribute("HP"))
            local wasZero = model and FarmState.engaged == model and ((model:GetAttribute("Claimed") == true) or (hpNow ~= nil and hpNow <= 0))
            FarmState.target = nil
            FarmState.resolving = false
            FarmState.engaged = nil
            FarmState.targetText = "—"
            stopAttackOnce()
            if wasClaiming or wasAwaiting or wasZero then
                FarmState.status = "captured " .. tostring(target.id)
                FarmState.graceUntil = now + Config.respawnGrace
                if Config.autoEquipBest then
                    fire("EquipBestBrainrots")
                end
            else
                FarmState.status = "target lost"
            end
            target = nil
        else
            local by = model:GetAttribute("BeingArisedBy")
            local contested = by ~= nil and by ~= LocalPlayer.UserId and not (mode == "boss" and Config.bossAssist)
            local biomeId = model:GetAttribute("BiomeId")
            local locked = false
            if mode ~= "dungeon" then
                locked = (not biomeUnlocked(biomeId)) or lockedBiomeAt(target.pos)
            end
            if contested or locked then
                if contested then
                    FarmState.blacklist[model] = now + 10
                end
                clearTarget(true)
                stopAttackOnce()
                FarmState.status = contested and "target taken" or "target in locked biome"
                FarmState.targetText = "—"
                target = nil
            end
        end
    end

    local dungeonCleared = false
    if mode == "dungeon" then
        local hud = DungeonState.hud
        if not (Config.autoDungeon and DungeonState.inRun) then
            target = nil
            FarmState.target = nil
            stopAttackOnce()
            clearMoveDestination()
            FarmState.status = DungeonState.paused and "dungeon complete (stop floor)" or "dungeon: starting..."
            FarmState.targetText = "dungeon"
            return
        end
        if hud and (hud.RoomCleared == true or (tonumber(hud.AliveCount) == 0 and tonumber(hud.TotalCount or 1) > 0)) then
            dungeonCleared = true
        end
    end

    if mode == "boss" and not target and not FarmState.graceWait then
        local bosses = collectTargets("boss")
        if #bosses == 0 then
            stopAttackOnce()
            clearMoveDestination()
            FarmState.targetText = "waiting for boss"
            FarmState.status = Config.bossId == "Auto" and "no unlocked boss alive" or ("boss missing: " .. tostring(Config.bossId))
            return
        end
    end

    if dungeonCleared then
        stopAttackOnce()
        if stepDungeonExit(now, hrp) then
            FarmState.targetText = "exit portal"
            FarmState.status = "room clear · climbing"
        else
            FarmState.status = "room clear · exit not found"
        end
        return
    end

    if not target and now >= FarmState.graceUntil then
        local list = collectTargets(mode)
        if mode == "boss" and #list == 0 and Config.bossFallback then
            mode = "wild"
            FarmState.mode = mode
            list = collectTargets("wild")
        end
        if #list > 0 then
            target = pickTarget(list, hrp.Position, mode)
            FarmState.target = target
            target.mode = mode
            FarmState.resolving = false
        end
    end

    if not target then
        stopAttackOnce()
        clearMoveDestination()
        FarmState.targetText = "no target"
        if mode == "boss" then
            FarmState.status = "waiting for boss"
        elseif mode == "dungeon" then
            FarmState.status = "dungeon: no mobs"
        elseif Config.autoAttack or Config.autoArise then
            FarmState.status = "holding"
        else
            FarmState.status = "idle"
        end
        return
    end

    local _, _, hrp2 = getCharacterParts()
    if not hrp2 then
        return
    end
    local ok, pivot = pcall(function()
        return target.model:GetPivot()
    end)
    if ok and pivot then
        target.pos = pivot.Position
    end
    FarmState.targetText = ("%s · %s"):format(tostring(target.id), tostring(target.biome or "?"))

    local dist = (target.pos - hrp2.Position).Magnitude
    local awaiting = target.model:GetAttribute("AwaitingChoice") == true

    if awaiting then
        clearMoveDestination()
        if Config.autoResolveChoice or Config.autoArise then
            resolveTarget(now, target, mode)
        else
            FarmState.status = "awaiting choice: " .. tostring(target.id)
        end
        return
    end

    if FarmState.resolving then
        FarmState.resolving = false
    end

    local approachDist = (tonumber(Config.ariseRadius) or 8) + 2.5
    local engageRange = math.max(tonumber(Config.engageRange) or 14, approachDist + 3)
    local model = target.model
    if Config.autoAttack then
        local hp = tonumber(model:GetAttribute("HP"))
        local claimed = model:GetAttribute("Claimed") == true
        local deadish = claimed or (hp ~= nil and hp <= 0)
        if not deadish then
            if FarmState.engaged ~= model then
                if dist <= engageRange then
                    FarmState.engaged = model
                    FarmState.engagedAt = now
                    FarmState.wasAttacking = true
                    fire("AttackBrainrot", model)
                end
            elseif model:GetAttribute("AttackedBy") == nil and now - FarmState.engagedAt > 1.8 and dist <= engageRange then
                FarmState.engagedAt = now
                fire("AttackBrainrot", model)
            end
        end
    elseif FarmState.wasAttacking or FarmState.engaged then
        stopAttackOnce()
    end

    if dist > approachDist then
        local move = placeNear(target.pos, Config.ariseRadius, target.biome)
        if move == "warping" then
            FarmState.status = "warping to " .. tostring(target.id)
        elseif move == "walking" then
            FarmState.status = "walking to " .. tostring(target.id)
        else
            clearMoveDestination()
            FarmState.status = "blocked path to " .. tostring(target.id)
        end
    else
        clearMoveDestination()
        FarmState.status = (mode == "boss" and "bossing " or "attacking ") .. tostring(target.id)
    end
end

local function sellableEntries(d)
    local out = {}
    for key, entry in pairs(d.Backpack or {}) do
        local locked = type(entry) == "table" and entry.Locked == true
        if not locked and not inArmy(d, key) then
            local cfg = brainrotDef(key, entry)
            out[#out + 1] = {
                key = key,
                rarity = rarityRank(cfg),
                value = sellValue(key, entry, cfg),
            }
        end
    end
    table.sort(out, function(a, b)
        if a.rarity ~= b.rarity then
            return a.rarity < b.rarity
        end
        return a.value < b.value
    end)
    return out
end

local function bulkSellWithKeys(keys)
    if #keys == 0 then
        return false
    end
    local d = getData()
    local before = d and backpackCount(d) or 0
    fire("BulkSellBrainrots", keys)
    task.wait(0.4)
    local after = getData()
    local nowCount = after and backpackCount(after) or before
    if nowCount >= before then
        fire("BulkSellBrainrots")
        task.wait(0.25)
    end
    return true
end

local tryFuse = nil

local function smartSell()
    local d = getData()
    if not d then
        return
    end
    local cap = capacityOf(d)
    local count = backpackCount(d)
    if cap - count > Config.sellKeepFree then
        return
    end
    if Config.inventoryFullMode ~= "sell_worst" and tryFuse then
        local okFuse, fused = pcall(tryFuse, os.clock())
        if okFuse and fused == true then
            return
        end
        if Config.inventoryFullMode == "fuse_only" then
            return
        end
    end
    local entries = sellableEntries(d)
    if #entries == 0 then
        return
    end
    local overflow = (count - (cap - Config.sellKeepFree)) + 1
    local take = math.clamp(overflow, 1, Config.sellBatchMax)
    local keys = {}
    for i = 1, math.min(take, #entries) do
        keys[#keys + 1] = entries[i].key
    end
    bulkSellWithKeys(keys)
    if Config.autoEquipBest then
        fire("EquipBestBrainrots")
    end
end

local function tryRebirth()
    local d = getData()
    if not d then
        return
    end
    local cost = rebirthCost(d)
    if (tonumber(d.Money) or 0) < cost then
        return
    end
    FarmState.status = "rebirthing"
    fire("RequestRebirth")
    task.wait(0.7)
    if Config.autoEquipBest then
        fire("EquipBestBrainrots")
    end
end

local function rebirthUpgradeCost(def, level)
    local fallback = (tonumber(def.BaseCost) or 1) + (tonumber(def.CostStep) or 1) * level
    if RebirthShopConfig and type(RebirthShopConfig.GetCost) == "function" then
        local id = def.Id or def
        local ok, cost = pcall(RebirthShopConfig.GetCost, id, level)
        if ok and type(cost) == "number" and cost < 999999 then
            return cost
        end
        if id ~= def then
            local ok2, cost2 = pcall(RebirthShopConfig.GetCost, def, level)
            if ok2 and type(cost2) == "number" and cost2 < 999999 then
                return cost2
            end
        end
    end
    return fallback
end

local function tryRebirthUpgrades()
    local d = getData()
    if not d or not RebirthShopConfig or type(RebirthShopConfig.Upgrades) ~= "table" then
        return
    end
    local rp = tonumber(d.RebirthPoints) or 0
    if rp <= 0 then
        return
    end
    local levels = d.RebirthUpgrades or {}
    local priority = {"MoneyMult", "DamageMult", "CapacityBonus", "ShardDrop", "LuckBonus"}
    local byId = {}
    for _, def in ipairs(RebirthShopConfig.Upgrades) do
        if type(def) == "table" and def.Id then
            byId[def.Id] = def
        end
    end
    for _, id in ipairs(priority) do
        local def = byId[id]
        if def then
            local lvl = tonumber(levels[id]) or 0
            if lvl < (tonumber(def.MaxLevel) or 20) then
                local cost = rebirthUpgradeCost(def, lvl)
                if cost and rp >= cost then
                    fire("BuyRebirthUpgrade", id)
                    FarmState.status = "bought " .. id
                    return
                end
            end
        end
    end
end

local function tryUpgradeSp()
    local d = getData()
    if not d or type(d.Backpack) ~= "table" then
        return
    end
    local best, bestScore = nil, -1
    for uuid, entry in pairs(d.Backpack) do
        if type(entry) == "table" then
            local sp = tonumber(entry.SkillPoints or entry.SP) or 0
            if sp > 0 then
                local cfg = brainrotDef(entry.Id, entry)
                local score = rarityRank(cfg) * 100 + (tonumber(entry.Tier) or 1) * 10 + (inArmy(d, uuid) and 5 or 0)
                if score > bestScore then
                    bestScore = score
                    best = uuid
                end
            end
        end
    end
    if best then
        fire("UpgradeBrainrotStat", best, "Power")
    end
end

local function auraRank(id)
    local auras = BrainrotConfig.Auras
    if type(auras) ~= "table" then
        return 0
    end
    local cfg = auras[id]
    if type(cfg) ~= "table" then
        return 0
    end
    local r = cfg.Rarity or cfg.RarityName or cfg.TierName or cfg.Tier
    if type(r) == "number" then
        return r
    end
    if r and RARITY_RANK[tostring(r)] then
        return RARITY_RANK[tostring(r)]
    end
    local w = tonumber(cfg.Weight or cfg.WeightValue or cfg.Chance)
    if w and w > 0 then
        return math.floor(1000000 / w)
    end
    return 0
end

local function tryAura(now)
    local d = getData()
    if not d then
        return
    end
    local serverNow = Workspace:GetServerTimeNow()
    local nextRoll = tonumber(d.NextRollAt) or 0
    if serverNow >= nextRoll - 0.05 and now >= AuraState.nextTry then
        AuraState.nextTry = now + 2
        fire("RollAura")
    end
    if not Config.auraEquipBest then
        return
    end
    local owned = d.OwnedAuras or {}
    local current = d.EquippedAriseColor
    local best, bestRank = nil, 0
    for id in pairs(owned) do
        local rank = auraRank(id)
        if rank > bestRank then
            bestRank = rank
            best = id
        end
    end
    if best and best ~= current and now >= AuraState.nextEquip then
        local curRank = current and auraRank(current) or 0
        if bestRank > curRank then
            AuraState.nextEquip = now + 1.5
            fire("EquipAura", best)
        end
    end
end

local function tryPlaytime(now)
    local d = getData()
    if not d then
        return
    end
    if now >= AuraState.paySync then
        AuraState.paySync = now + 20
        fire("SyncPlaytimeGifts")
    end
    local payload = PlaytimeState.payload
    if not payload or type(payload.Claimed) ~= "table" then
        payload = d.PlaytimeRewards
    end
    if type(payload) ~= "table" or not PlaytimeGiftConfig or type(PlaytimeGiftConfig.Gifts) ~= "table" then
        return
    end
    local seconds = tonumber(payload.Seconds) or 0
    local claimed = payload.Claimed or {}
    if now < AuraState.nextClaim then
        return
    end
    for _, g in ipairs(PlaytimeGiftConfig.Gifts) do
        if type(g) == "table" and g.Id and g.Seconds then
            if seconds >= (tonumber(g.Seconds) or math.huge) and not claimed[g.Id] then
                AuraState.nextClaim = now + 0.6
                fire("ClaimPlaytimeGift", g.Id)
                return
            end
        end
    end
end

local function tryBrew(now)
    local d = getData()
    if not d or not BrewConfig or type(BrewConfig.Recipes) ~= "table" then
        return
    end
    local cost = tonumber(BrewConfig.SHARD_COST) or 300
    local frags = d.ElementalFragments or {}
    local priority = {"Void", "Solar", "Inferno", "Frost", "Stone", "Emerald"}
    local byElement = {}
    for _, r in ipairs(BrewConfig.Recipes) do
        if type(r) == "table" and r.Element then
            byElement[r.Element] = r
        end
    end
    for _, el in ipairs(priority) do
        local r = byElement[el]
        if r and (tonumber(frags[el]) or 0) >= cost then
            fire("BrewPotion", r.Id or el)
            return
        end
    end
    for _, r in ipairs(BrewConfig.Recipes) do
        if type(r) == "table" and r.Element and (tonumber(frags[r.Element]) or 0) >= cost then
            fire("BrewPotion", r.Id or r.Element)
            return
        end
    end
end

local function tryFeed(now)
    local d = getData()
    if not d or type(d.Potions) ~= "table" then
        return
    end
    local potionId = nil
    for id, count in pairs(d.Potions) do
        if (tonumber(count) or 0) > 0 then
            potionId = id
            break
        end
    end
    if not potionId then
        return
    end
    local bestUuid, bestScore = nil, -1
    for uuid, entry in pairs(d.Backpack or {}) do
        if type(entry) == "table" and entry.Locked ~= true then
            local has = entry.Mutation == potionId
            if not has and type(entry.EventMutations) == "table" then
                for _, v in pairs(entry.EventMutations) do
                    if v == potionId then
                        has = true
                        break
                    end
                end
            end
            if not has then
                local cfg = brainrotDef(entry.Id, entry)
                local score = rarityRank(cfg) * 100 + (tonumber(entry.Tier) or 1) * 10 + (inArmy(d, uuid) and 50 or 0)
                if score > bestScore then
                    bestScore = score
                    bestUuid = uuid
                end
            end
        end
    end
    if bestUuid then
        fire("FeedPotion", potionId, bestUuid)
    end
end

tryFuse = function(now)
    local d = getData()
    if not d or type(d.Backpack) ~= "table" then
        return false
    end
    local groups = {}
    for uuid, entry in pairs(d.Backpack) do
        if type(entry) == "table" and entry.Locked ~= true and not inArmy(d, uuid) then
            local tier = tonumber(entry.Tier) or 1
            local id = entry.Id or entry.BrainrotId
            if id and tier < 5 then
                local key = tostring(id) .. "|" .. tostring(tier)
                groups[key] = groups[key] or { id = id, tier = tier, list = {} }
                table.insert(groups[key].list, uuid)
            end
        end
    end
    local keys = {}
    for k in pairs(groups) do
        keys[#keys + 1] = k
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local g = groups[k]
        if #g.list >= 3 then
            table.sort(g.list)
            fire("FuseBrainrots", g.list[1], g.list[2], g.list[3], false)
            FarmState.status = "fusing " .. tostring(g.id) .. " T" .. tostring(g.tier)
            return true
        end
    end
    return false
end

local function findQuestPrompt()
    local map = Workspace:FindFirstChild("Map")
    local npcs = map and map:FindFirstChild("DialogueNPCs")
    if not npcs then
        return nil
    end
    for _, npc in ipairs(npcs:GetChildren()) do
        if string.find(npc.Name, "QuestNPC", 1, true) then
            local prompt = npc:FindFirstChild("DialoguePrompt", true)
            if prompt and prompt:IsA("ProximityPrompt") then
                return prompt
            end
        end
    end
    return nil
end

local function walkToSync(dest, arrive, timeout)
    setMoveDestination(dest, arrive or 3)
    local t0 = os.clock()
    while os.clock() - t0 < (timeout or 12) do
        local _, hum2, hrp2 = getCharacterParts()
        if not hrp2 or (hum2 and hum2.Health <= 0) then
            clearMoveDestination()
            return false
        end
        if (hrp2.Position - dest).Magnitude <= (arrive or 3) + 2 then
            clearMoveDestination()
            return true
        end
        task.wait(0.1)
    end
    clearMoveDestination()
    return false
end

local function withQuestNpc(callback)
    local prompt = findQuestPrompt()
    if not prompt then
        return false
    end
    local part = prompt.Parent
    local _, hum, hrp = getCharacterParts()
    if not hrp or not part or not part:IsA("BasePart") or (hum and hum.Health <= 0) then
        return false
    end
    local dest = part.Position + Vector3.new(0, 2.5, 4)
    local dist = (hrp.Position - dest).Magnitude
    if dist > 90 and Config.autoWarp then
        local npcBiome = biomeAt(part.Position) or "StarterMeadow"
        if warpToBiome(npcBiome) then
            task.wait(0.6)
            local _, _, hrp3 = getCharacterParts()
            if hrp3 then
                hrp = hrp3
                dist = (hrp.Position - dest).Magnitude
            end
        end
    end
    if dist > 7 then
        local speed = math.max(tonumber(Config.moveSpeed) or 46, 10)
        local timeout = math.clamp(dist / speed + 8, 10, 70)
        FarmState.status = "walking to quest npc"
        if not walkToSync(dest, 3.0, timeout) then
            return false
        end
    end
    task.wait(0.25)
    pcall(function()
        prompt:InputHoldBegin()
    end)
    task.wait(0.35)
    pcall(function()
        prompt:InputHoldEnd()
    end)
    task.wait(0.35)
    callback()
    task.wait(0.4)
    return true
end

local function tryQuest(now)
    if not Config.autoQuest or DungeonState.inRun then
        return
    end
    if AuraState.questBusy or now < AuraState.nextQuest then
        return
    end
    local q = currentQuest()
    if q and q.Completed ~= true then
        return
    end
    stopAttackOnce()
    clearMoveDestination()
    FarmState.engaged = nil
    AuraState.questBusy = true
    AuraState.nextQuest = now + 3
    if q and q.Completed == true then
        FarmState.status = "turning in quest"
        local ok1 = withQuestNpc(function()
            fire("DialogueRemote", "Action", "TurnInQuest")
            task.wait(0.9)
        end)
        task.wait(0.3)
        if ok1 then
            withQuestNpc(function()
                fire("DialogueRemote", "Action", "AcceptQuest:Random")
                task.wait(0.7)
            end)
        end
    elseif not q then
        FarmState.status = "accepting quest"
        withQuestNpc(function()
            fire("DialogueRemote", "Action", "AcceptQuest:Random")
            task.wait(0.7)
        end)
    end
    AuraState.nextQuest = os.clock() + 2.5
    AuraState.questBusy = false
end

local function desiredDungeonFloor()
    if Config.dungeonFloorMode == "fixed" then
        return math.clamp(tonumber(Config.dungeonStartFloor) or 1, 1, 50)
    end
    local d = getData()
    local highest = tonumber(d and d.HighestDungeonFloor) or 0
    if DungeonConfig and type(DungeonConfig.GetCheckpoints) == "function" then
        local ok, cps = pcall(DungeonConfig.GetCheckpoints, highest)
        if ok and type(cps) == "table" and #cps > 0 then
            return tonumber(cps[#cps]) or 1
        end
    end
    return 1
end

local function updateDungeon(now)
    if not Config.autoDungeon then
        if DungeonState.managed then
            DungeonState.managed = false
            if DungeonState.inRun then
                fire("DungeonAction", "LeaveDungeon")
            elseif DungeonState.myParty then
                fire("DungeonAction", "LeaveParty")
            end
            DungeonState.inRun = false
            DungeonState.exitStartedAt = 0
            DungeonState.exitRoom = nil
            local _, _, hrp = getCharacterParts()
            releaseAnchor(hrp)
        end
        return
    end
    if DungeonState.paused then
        return
    end
    DungeonState.managed = true
    local hud = DungeonState.hud
    local freshHud = hud and (now - DungeonState.lastHudAt) <= 5
    if DungeonState.inRun and freshHud then
        if Config.dungeonStopFloor and tonumber(hud.Floor) and tonumber(hud.Floor) >= Config.dungeonStopFloor and (hud.RoomCleared == true or tonumber(hud.AliveCount) == 0) then
            if now >= DungeonState.nextActionAt then
                DungeonState.nextActionAt = now + 1.5
                DungeonState.paused = true
                DungeonState.inRun = false
                fire("DungeonAction", "LeaveDungeon")
                DungeonState.statusText = "stop floor reached (" .. tostring(hud.Floor) .. ")"
                local _, _, hrp = getCharacterParts()
                releaseAnchor(hrp)
            end
        end
        return
    end
    if DungeonState.inRun and not freshHud then
        DungeonState.inRun = false
        DungeonState.statusText = "run ended, rejoining"
        if now >= DungeonState.nextActionAt then
            DungeonState.nextActionAt = now + Config.dungeonRejoinDelay
            fire("DungeonAction", "SyncParty")
        end
        return
    end
    if now < DungeonState.nextActionAt then
        return
    end
    local party = DungeonState.myParty
    if party and party.InRun then
        DungeonState.inRun = true
        return
    end
    local desired = desiredDungeonFloor()
    if not party then
        DungeonState.nextActionAt = now + 0.9
        DungeonState.statusText = "creating party F" .. tostring(desired)
        fire("DungeonAction", "CreateParty", desired, Config.dungeonPrivate)
        return
    end
    local hostId = tonumber(party.HostId)
    if hostId ~= LocalPlayer.UserId then
        local meReady = false
        for _, m in pairs(party.Members or {}) do
            if type(m) == "table" and tonumber(m.UserId) == LocalPlayer.UserId then
                meReady = m.Ready == true
            end
        end
        if not meReady and now - DungeonState.readySentAt > 2.5 then
            DungeonState.readySentAt = now
            DungeonState.nextActionAt = now + 0.8
            fire("DungeonAction", "ToggleReady")
        end
        DungeonState.statusText = "waiting for host to start"
        return
    end
    if tonumber(party.CountdownLeft) and tonumber(party.CountdownLeft) > 0 then
        DungeonState.statusText = "starting in " .. tostring(party.CountdownLeft) .. "s"
        DungeonState.nextActionAt = now + 0.5
        return
    end
    if tonumber(party.StartFloor) ~= desired then
        DungeonState.nextActionAt = now + 0.7
        DungeonState.statusText = "setting floor " .. tostring(desired)
        fire("DungeonAction", "SetPartyFloor", desired)
        return
    end
    DungeonState.nextActionAt = now + 0.9
    DungeonState.statusText = "starting run F" .. tostring(desired)
    fire("DungeonAction", "StartPartyRun")
end

local function refreshBossList()
    local ids = {}
    local seen = {}
    local folder = aliveFolder()
    if folder then
        for _, m in ipairs(folder:GetChildren()) do
            if m:IsA("Model") and isBossModel(m) then
                local id = m:GetAttribute("BrainrotId")
                if id and not seen[id] then
                    seen[id] = true
                    ids[#ids + 1] = id
                end
            end
        end
    end
    table.sort(ids)
    return ids
end

local BossDropdown = nil

local function updateBossDropdown()
    if not BossDropdown then
        return
    end
    local values = {"Auto"}
    for _, id in ipairs(refreshBossList()) do
        values[#values + 1] = id
    end
    pcall(function()
        BossDropdown:SetValues(values)
    end)
end

onEvent("DungeonState", function(p)
    if type(p) ~= "table" then
        return
    end
    local now = os.clock()
    if p.Type == "PartyUpdate" then
        if p.MyParty then
            DungeonState.myParty = p.MyParty
            if p.MyParty.InRun == true then
                DungeonState.inRun = true
            else
                if DungeonState.inRun then
                    DungeonState.nextActionAt = now + Config.dungeonRejoinDelay
                end
                DungeonState.inRun = false
                DungeonState.exitStartedAt = 0
                DungeonState.exitRoom = nil
                DungeonState.exitPad = nil
                local _, _, hrp = getCharacterParts()
                releaseAnchor(hrp)
            end
        else
            DungeonState.myParty = nil
            DungeonState.inRun = false
            local _, _, hrp = getCharacterParts()
            releaseAnchor(hrp)
        end
    elseif p.Type == "RunHud" then
        DungeonState.hud = p
        if Config.autoDungeon and not DungeonState.paused then
            DungeonState.inRun = true
        end
        DungeonState.lastHudAt = now
        local floor = tonumber(p.Floor) or 0
        if floor ~= DungeonState.lastFloor then
            DungeonState.lastFloor = floor
            DungeonState.exitStartedAt = 0
            DungeonState.exitRoom = nil
            DungeonState.exitPad = nil
            local _, _, hrp = getCharacterParts()
            releaseAnchor(hrp)
        end
    end
end)

onEvent("BrainrotAwaitingChoice", function(a, b)
    if not (Config.autoResolveChoice or Config.autoArise) then
        return
    end
    if typeof(a) ~= "Instance" then
        return
    end
    local now = os.clock()
    if now < FarmState.nextResolveAt then
        return
    end
    FarmState.nextResolveAt = now + 0.5
    local choice = Config.resolveChoiceMode
    if Config.autoBoss and isBossModel(a) and Config.bossResolve then
        choice = Config.bossResolve
    end
    FarmState.resolving = true
    fire("ResolveDefeatedBrainrot", a, choice)
end)

onEvent("AuraRolled", function(payload)
    if type(payload) == "table" and payload.Id then
        AuraState.lastRolled = tostring(payload.Id)
    end
end)

onEvent("SyncPlaytimeGifts", function(payload)
    if type(payload) == "table" then
        PlaytimeState.payload = payload
    end
end)

LocalPlayer.Idled:Connect(function()
    if not Config.antiAfk then
        return
    end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new(0, 0))
    end)
end)

local function setLabel(index, text)
    local opt = Labels[index]
    if opt and opt.SetText then
        pcall(opt.SetText, opt, text)
    end
end

local function formatMoney(n)
    n = tonumber(n) or 0
    if n >= 1e9 then
        return ("%.1fB"):format(n / 1e9)
    elseif n >= 1e6 then
        return ("%.1fM"):format(n / 1e6)
    elseif n >= 1e3 then
        return ("%.1fK"):format(n / 1e3)
    end
    return tostring(math.floor(n))
end

local function bindToggle(group, key, index, text, tooltip, callback)
    group:AddToggle(index, {
        Text = text,
        Tooltip = tooltip,
        Default = Config[key],
        Callback = function(value)
            Config[key] = value
            if callback then
                callback(value)
            end
        end,
    })
end

local Tabs = {
    Farm = Window:AddTab("Farm", "zap", nil, 1),
    Dungeon = Window:AddTab("Dungeon", "castle", nil, 2),
    Boss = Window:AddTab("Boss", "crown", nil, 3),
    Progress = Window:AddTab("Progress", "sparkles", nil, 4),
    Economy = Window:AddTab("Economy", "coins", nil, 5),
    Safety = Window:AddTab("Safety", "shield", nil, 6),
}

local FarmBox = Tabs.Farm:AddGroupbox({
    Side = "Left",
    Name = "Farming",
    Description = "Attack, claim, cleanup",
    IconName = "zap",
    PopOut = false,
})

bindToggle(FarmBox, "autoAttack", "ww_autoAttack", "Auto Attack", "Keep attacking the current target until it dies", function(value)
    if not value then
        stopAttackOnce()
    end
end)
bindToggle(FarmBox, "bestAreaOnly", "ww_bestAreaOnly", "Farm Best Unlocked Area", "Only target wild brainrots in the highest biome unlocked by your Rebirths")
bindToggle(FarmBox, "autoArise", "ww_autoArise", "Auto Capture", "Claim defeated brainrots automatically")
bindToggle(FarmBox, "autoResolveChoice", "ww_autoResolveChoice", "Auto Resolve Choice", "Answer BrainrotAwaitingChoice automatically")
bindToggle(FarmBox, "autoEquipBest", "ww_autoEquipBest", "Auto Equip Best", "Equip best army after captures and sells")
bindToggle(FarmBox, "antiAfk", "ww_antiAfk", "Anti-AFK", "Stay connected while idle")

FarmBox:AddDropdown("ww_resolveChoiceMode", {
    Values = {"Arise", "Destroy"},
    Default = "Arise",
    Multi = false,
    Text = "Claim Action",
    Tooltip = "Arise captures the brainrot, Destroy sells it",
    Callback = function(value)
        Config.resolveChoiceMode = value
    end,
})

FarmBox:AddDivider()
FarmBox:AddButton({
    Text = "Stop Attack Now",
    Func = function()
        stopAttackOnce()
        FarmState.status = "attack stopped by user"
    end,
    Tooltip = "Manually fire StopAttack once",
})

local StatusBox = Tabs.Farm:AddGroupbox({
    Side = "Right",
    Name = "Live Status",
    Description = "Updated continuously",
    IconName = "activity",
    PopOut = false,
})

StatusBox:AddLabel("ww_Mode", { Text = "Mode: —", DoesWrap = true })
StatusBox:AddLabel("ww_Target", { Text = "Target: —", DoesWrap = true })
StatusBox:AddLabel("ww_Status", { Text = "booting...", DoesWrap = true })
StatusBox:AddDivider()
StatusBox:AddLabel("ww_Cash", { Text = "Cash: $0" })
StatusBox:AddLabel("ww_Rebirths", { Text = "Rebirths: 0" })
StatusBox:AddLabel("ww_RP", { Text = "Rebirth Points: 0" })
StatusBox:AddLabel("ww_Backpack", { Text = "Backpack: 0/20" })
StatusBox:AddLabel("ww_Aura", { Text = "Aura: —" })
StatusBox:AddLabel("ww_Quest", { Text = "Quest: —", DoesWrap = true })

local DungeonBox = Tabs.Dungeon:AddGroupbox({
    Side = "Left",
    Name = "Dungeon (50F Trial)",
    Description = "Solo/party auto climbing",
    IconName = "castle",
    PopOut = false,
})

bindToggle(DungeonBox, "autoDungeon", "ww_autoDungeon", "Auto Dungeon", "Create party, start run, clear floors, climb exit portal", function(value)
    if value then
        DungeonState.paused = false
        DungeonState.lastFloor = 0
        DungeonState.nextActionAt = 0
    else
        if DungeonState.inRun or DungeonState.myParty then
            fire("DungeonAction", "LeaveParty")
        end
        DungeonState.inRun = false
        DungeonState.myParty = nil
        DungeonState.exitStartedAt = 0
        local _, _, hrp = getCharacterParts()
        releaseAnchor(hrp)
    end
end)
bindToggle(DungeonBox, "dungeonPrivate", "ww_dungeonPrivate", "Private Party", "Create a private party so only you enter")

DungeonBox:AddDropdown("ww_dungeonFloorMode", {
    Values = {"checkpoint", "fixed"},
    Default = "checkpoint",
    Multi = false,
    Text = "Start Floor Mode",
    Tooltip = "Highest checkpoint or the slider value",
    Callback = function(value)
        Config.dungeonFloorMode = value
    end,
})

DungeonBox:AddSlider("ww_dungeonStartFloor", {
    Text = "Fixed Start Floor",
    Default = 1,
    Min = 1,
    Max = 50,
    Rounding = 0,
    Callback = function(value)
        Config.dungeonStartFloor = value
    end,
})

DungeonBox:AddSlider("ww_dungeonStopFloor", {
    Text = "Stop After Floor",
    Default = 50,
    Min = 1,
    Max = 50,
    Rounding = 0,
    Callback = function(value)
        Config.dungeonStopFloor = value
    end,
})

DungeonBox:AddDivider()
DungeonBox:AddButton({
    Text = "Reset Dungeon State",
    Func = function()
        DungeonState.paused = false
        DungeonState.nextActionAt = 0
        DungeonState.lastFloor = 0
        fire("DungeonAction", "SyncParty")
    end,
    Tooltip = "Unpause dungeon automation after reaching stop floor",
})

local DungeonStatus = Tabs.Dungeon:AddGroupbox({
    Side = "Right",
    Name = "Dungeon Status",
    IconName = "activity",
    PopOut = false,
})

DungeonStatus:AddLabel("ww_DungeonFloor", { Text = "Floor: —", DoesWrap = true })
DungeonStatus:AddLabel("ww_DungeonState", { Text = "State: idle", DoesWrap = true })
DungeonStatus:AddLabel("ww_DungeonParty", { Text = "Party: —", DoesWrap = true })
DungeonStatus:AddDivider()
DungeonStatus:AddLabel(
    "DungeonNotes",
    {
        Text = "Start floor follows DungeonConfig.GetCheckpoints when in checkpoint mode. Rooms are cleared by killing every DUNGEON_ mob, then the character steps onto the ExitLandingPad portal to climb. Auto Dungeon pauses at Stop After Floor.",
        DoesWrap = true,
    }
)

local BossBox = Tabs.Boss:AddGroupbox({
    Side = "Left",
    Name = "World Boss",
    Description = "Targeted biome boss farming",
    IconName = "crown",
    PopOut = false,
})

local initialBossValues = {"Auto"}
for _, id in ipairs(refreshBossList()) do
    initialBossValues[#initialBossValues + 1] = id
end

bindToggle(BossBox, "autoBoss", "ww_autoBoss", "Auto Boss", "Focus the selected world boss until it dies")

BossDropdown = BossBox:AddDropdown("ww_bossId", {
    Values = initialBossValues,
    Default = "Auto",
    Multi = false,
    Text = "Selected Boss",
    Tooltip = "Auto picks the first unlocked living boss",
    Callback = function(value)
        Config.bossId = value
    end,
})

BossBox:AddButton({
    Text = "Refresh Boss List",
    Func = function()
        updateBossDropdown()
    end,
    Tooltip = "Rescan BrainrotsAlive for live world bosses",
})

bindToggle(BossBox, "bossFallback", "ww_bossFallback", "Farm Wild While Boss Down", "Fall back to normal wild farming while the boss is dead or waiting to respawn")
bindToggle(BossBox, "bossAssist", "ww_bossAssist", "Assist Contested Boss", "Keep attacking a boss even when another player is arising it")

BossBox:AddDropdown("ww_bossResolve", {
    Values = {"Arise", "Destroy"},
    Default = "Arise",
    Multi = false,
    Text = "Boss Claim Action",
    Tooltip = "Resolve defeated boss with Arise or Destroy",
    Callback = function(value)
        Config.bossResolve = value
    end,
})

local BossStatus = Tabs.Boss:AddGroupbox({
    Side = "Right",
    Name = "Boss Status",
    IconName = "activity",
    PopOut = false,
})

BossStatus:AddLabel("ww_BossList", { Text = "Live bosses: —", DoesWrap = true })
BossStatus:AddLabel("ww_BossTarget", { Text = "Target: —", DoesWrap = true })
BossStatus:AddDivider()
BossStatus:AddLabel(
    "BossNotes",
    {
        Text = "World bosses are the Id_WorldBoss models in BrainrotsAlive with IsBiomeBoss = true. Locked-biome bosses are skipped while Respect Biome Locks is on. If the selected boss is down, Farm Wild While Boss Down keeps progression running.",
        DoesWrap = true,
    }
)

local ProgressBox = Tabs.Progress:AddGroupbox({
    Side = "Left",
    Name = "Progression",
    Description = "Full auto endgame loop",
    IconName = "sparkles",
    PopOut = false,
})

bindToggle(ProgressBox, "autoRebirthUpgrade", "ww_autoRebirthUpgrade", "Auto Rebirth Upgrades", "Spend Rebirth Points by priority")
bindToggle(ProgressBox, "autoUpgrade", "ww_autoUpgrade", "Auto SP Upgrade", "Spend SkillPoints on Power for the best brainrots")
bindToggle(ProgressBox, "autoAura", "ww_autoAura", "Auto Roll Aura", "Roll whenever the 30s cooldown is ready")
bindToggle(ProgressBox, "auraEquipBest", "ww_auraEquipBest", "Auto Equip Best Aura", "Equip the highest-rarity owned aura")
bindToggle(ProgressBox, "autoPlaytime", "ww_autoPlaytime", "Auto Playtime Gifts", "Sync and claim every available gift")
bindToggle(ProgressBox, "autoQuest", "ww_autoQuest", "Auto Quest", "Accept, complete and turn in the Quest Master trial")

local ProgressStatus = Tabs.Progress:AddGroupbox({
    Side = "Right",
    Name = "Progress Status",
    IconName = "activity",
    PopOut = false,
})

ProgressStatus:AddLabel("ww_AuraRolled", { Text = "Last roll: —" })
ProgressStatus:AddLabel("ww_Upgrades", { Text = "Rebirth upgrades: —", DoesWrap = true })
ProgressStatus:AddDivider()
ProgressStatus:AddLabel(
    "ProgressNotes",
    {
        Text = "Priority order for Rebirth Points is MoneyMult, DamageMult, CapacityBonus, ShardDrop, LuckBonus. Quest actions are TurnInQuest then AcceptQuest:Random through the Quest Master prompt.",
        DoesWrap = true,
    }
)

local EconBox = Tabs.Economy:AddGroupbox({
    Side = "Left",
    Name = "Economy",
    Description = "Selling, brewing, feeding, fusing",
    IconName = "coins",
    PopOut = false,
})

bindToggle(EconBox, "autoSell", "ww_autoSell", "Smart Bulk Sell", "Sell lowest value when backpack fills")
bindToggle(EconBox, "autoRebirth", "ww_autoRebirth", "Auto Rebirth", "Rebirth once affordable")
bindToggle(EconBox, "autoLoot", "ww_autoLoot", "Loot Fountains", "Fire LootFountain periodically")
bindToggle(EconBox, "autoBrew", "ww_autoBrew", "Auto Brew Potions", "Brew when elemental shards cover SHARD_COST")
bindToggle(EconBox, "autoFeed", "ww_autoFeed", "Auto Feed Potions", "Feed potions to best brainrots missing that mutation")
bindToggle(EconBox, "autoFuse", "ww_autoFuse", "Auto Fuse", "Fuse 3 matching brainrots into the next tier")

EconBox:AddDropdown("ww_inventoryFullMode", {
    Values = {"fuse_then_sell", "sell_worst", "fuse_only"},
    Default = Config.inventoryFullMode,
    Multi = false,
    Text = "When Inventory Full",
    Tooltip = "fuse_then_sell: fuse duplicate triples first, then sell the worst brainrots for free slots",
    Callback = function(value)
        Config.inventoryFullMode = value
    end,
})

local TuneBox = Tabs.Economy:AddGroupbox({
    Side = "Right",
    Name = "Tuning",
    Description = "Live behavior adjustments",
    IconName = "sliders-horizontal",
    PopOut = false,
})

TuneBox:AddSlider("ww_sellKeepFree", {
    Text = "Keep Free Slots",
    Default = Config.sellKeepFree,
    Min = 0,
    Max = 10,
    Rounding = 0,
    Callback = function(value)
        Config.sellKeepFree = value
    end,
})

TuneBox:AddSlider("ww_ariseRadius", {
    Text = "Hover Radius",
    Default = Config.ariseRadius,
    Min = 4,
    Max = 18,
    Rounding = 0,
    Suffix = " studs",
    Callback = function(value)
        Config.ariseRadius = value
    end,
})

TuneBox:AddSlider("ww_warpCooldown", {
    Text = "Warp Cooldown",
    Default = Config.warpCooldown,
    Min = 1,
    Max = 15,
    Rounding = 0,
    Suffix = "s",
    Callback = function(value)
        Config.warpCooldown = value
    end,
})

TuneBox:AddSlider("ww_moveSpeed", {
    Text = "Move Speed",
    Default = Config.moveSpeed,
    Min = 20,
    Max = 46,
    Rounding = 0,
    Suffix = " studs/s",
    Callback = function(value)
        Config.moveSpeed = value
    end,
})

TuneBox:AddDropdown("ww_targetPriority", {
    Values = {"rarity", "nearest", "quest"},
    Default = "rarity",
    Multi = false,
    Text = "Target Priority",
    Tooltip = "Rarity first, nearest first, or current quest biome first",
    Callback = function(value)
        Config.targetPriority = value
    end,
})

local SafetyBox = Tabs.Safety:AddGroupbox({
    Side = "Left",
    Name = "Biome Safety",
    Description = "Never wander into locked arenas",
    IconName = "shield",
    PopOut = false,
})

bindToggle(SafetyBox, "respectBiomeLocks", "ww_respectBiomeLocks", "Respect Biome Locks", "Only target and enter biomes unlocked by Rebirths")
bindToggle(SafetyBox, "returnIfLocked", "ww_returnIfLocked", "Return If Locked", "Warp back to Starter Meadow if caught inside a locked biome")
bindToggle(SafetyBox, "autoWarp", "ww_autoWarp", "Auto Biome Warp", "Use the shop Biome Teleporter pass to warp to target biomes")
bindToggle(SafetyBox, "hideCutscene", "ww_hideCutscene", "Hide Cutscenes", "Skip Aura Roll and Brainrot Arise/Absorb cutscenes", function(value)
    applyHideCutscene(value)
end)

SafetyBox:AddDivider()
SafetyBox:AddButton({
    Text = "Return To Safe Spot",
    Func = function()
        local _, _, hrp = getCharacterParts()
        if hrp and safeCFrame then
            releaseAnchor(hrp)
            local safeBiome = biomeAt(safeCFrame.Position)
            if Config.autoWarp and safeBiome and ((hrp.Position - safeCFrame.Position).Magnitude > 90) and warpToBiome(safeBiome) then
                FarmState.status = "warped to safe biome"
            else
                setMoveDestination(safeCFrame.Position + Vector3.new(0, 3, 0), 1.5)
                FarmState.status = "walking back to safe spot"
            end
        end
    end,
    Tooltip = "Warp to the last remembered unlocked biome, or walk there",
})

local InfoBox = Tabs.Safety:AddGroupbox({
    Side = "Right",
    Name = "Notes",
    IconName = "info",
    PopOut = false,
})

InfoBox:AddLabel(
    "SafetyNotes",
    {
        Text = "Locked biomes come from BrainrotConfig.Biomes[id].MinRebirths versus your Rebirths plus the biome Position/Size box check. Sticky combat: a living target is never dropped; retries happen inside the same target. Dungeon runs skip biome lock checks and never overwrite the safe spot.",
        DoesWrap = true,
    }
)

local function refreshUIStats()
    local d = getData()
    if not d then
        return
    end
    setLabel("ww_Cash", "Cash: $" .. formatMoney(d.Money))
    setLabel("ww_Rebirths", "Rebirths: " .. tostring(tonumber(d.Rebirths) or 0))
    setLabel("ww_RP", "Rebirth Points: " .. tostring(tonumber(d.RebirthPoints) or 0))
    setLabel("ww_Backpack", ("Backpack: %d/%d"):format(backpackCount(d), capacityOf(d)))
    setLabel("ww_Target", "Target: " .. tostring(FarmState.targetText))
    setLabel("ww_Status", "Status: " .. tostring(FarmState.status))
    setLabel("ww_Mode", "Mode: " .. tostring(FarmState.mode))
    local owned = 0
    for _ in pairs(d.OwnedAuras or {}) do
        owned = owned + 1
    end
    setLabel("ww_Aura", ("Aura: %s (%d owned)"):format(tostring(d.EquippedAriseColor or "—"), owned))
    setLabel("ww_AuraRolled", "Last roll: " .. (AuraState.lastRolled ~= "" and AuraState.lastRolled or "—"))
    local q = d.ActiveQuest
    if type(q) == "table" then
        setLabel("ww_Quest", ("Quest: %s %d/%d%s"):format(tostring(q.Title or q.Id), tonumber(q.Progress) or 0, tonumber(q.Target) or 0, q.Completed and " (READY)" or ""))
    else
        setLabel("ww_Quest", "Quest: none")
    end
    local levels = {}
    for id, lvl in pairs(d.RebirthUpgrades or {}) do
        levels[#levels + 1] = tostring(id) .. ":" .. tostring(lvl)
    end
    table.sort(levels)
    setLabel("ww_Upgrades", "Rebirth upgrades: " .. (#levels > 0 and table.concat(levels, " ") or "—"))
    local hud = DungeonState.hud
    if Config.autoDungeon and DungeonState.inRun and hud then
        setLabel("ww_DungeonFloor", ("Floor: %s/%s · %s · %ss"):format(tostring(hud.Floor), tostring(hud.MaxFloors or 50), hud.IsBoss and "BOSS" or (tostring(hud.AliveCount) .. " left"), tostring(math.floor(tonumber(hud.TimeLeft) or 0))))
    elseif DungeonState.paused then
        setLabel("ww_DungeonFloor", "Floor: paused at stop floor")
    else
        setLabel("ww_DungeonFloor", "Floor: —")
    end
    setLabel("ww_DungeonState", "State: " .. (Config.autoDungeon and (DungeonState.statusText ~= "" and DungeonState.statusText or tostring(FarmState.status)) or "off"))
    local p = DungeonState.myParty
    if p then
        local members = 0
        for _ in pairs(p.Members or {}) do
            members = members + 1
        end
        setLabel("ww_DungeonParty", ("Party: %d members · F%s · %s"):format(members, tostring(p.StartFloor or "?"), p.InRun and "in run" or (tostring(p.CountdownLeft or 0) .. "s countdown")))
    else
        setLabel("ww_DungeonParty", "Party: none")
    end
    local live = refreshBossList()
    if #live > 0 then
        local parts = {}
        for _, id in ipairs(live) do
            parts[#parts + 1] = id
        end
        setLabel("ww_BossList", "Live bosses: " .. table.concat(parts, ", "))
    else
        setLabel("ww_BossList", "Live bosses: none")
    end
    if Config.autoBoss then
        setLabel("ww_BossTarget", "Target: " .. (FarmState.mode == "boss" and tostring(FarmState.targetText) or "waiting"))
    else
        setLabel("ww_BossTarget", "Target: off")
    end
end

Library:OnUnload(function()
    if type(getgenv().__WW_STOP) == "function" then
        pcall(getgenv().__WW_STOP)
    else
        FarmState.alive = false
        FarmState.wasAttacking = false
        FarmState.engaged = nil
        pcall(function()
            fire("StopAttack")
        end)
    end
end)

getgenv().__WW_STOP = function()
    if not FarmState.alive then
        return
    end
    FarmState.alive = false
    FarmState.wasAttacking = false
    FarmState.engaged = nil
    clearMoveDestination()
    pcall(function()
        fire("StopAttack")
    end)
    if DungeonState.inRun then
        pcall(function()
            fire("DungeonAction", "LeaveDungeon")
        end)
    elseif DungeonState.managed or DungeonState.myParty then
        pcall(function()
            fire("DungeonAction", "LeaveParty")
        end)
    end
    local _, _, hrp = getCharacterParts()
    releaseAnchor(hrp)
end

getgenv().__WW_CONFIG = Config
getgenv().__WW_STATE = { Farm = FarmState, Dungeon = DungeonState, Aura = AuraState, Cutscene = CutsceneState }

Library:Notify({
    Title = "Arise AutoFarm",
    Description = "v4 loaded · full progression. Toggle with RightControl.",
    Time = 4,
})

task.spawn(function()
    while FarmState.alive do
        local ok, err = pcall(function()
            local now = os.clock()
            updateCombat(now)
            if now >= AuraState.nextDungeon then
                AuraState.nextDungeon = now + 0.3
                local ok2, err2 = pcall(updateDungeon, now)
                if not ok2 and Config.debug then
                    warn("[WW] dungeon loop: " .. tostring(err2))
                end
            end
        end)
        if not ok and Config.debug then
            warn("[WW] combat loop: " .. tostring(err))
        end
        task.wait(Config.scanInterval)
    end
end)

task.spawn(function()
    while FarmState.alive do
        local now = os.clock()
        local d = getData()
        if d then
            local _, hum = getCharacterParts()
            local alive = hum and hum.Health > 0
            if alive then
                if Config.autoLoot and now >= AuraState.nextLoot then
                    AuraState.nextLoot = now + Config.lootInterval
                    fire("LootFountain")
                end
                if Config.autoUpgrade and now >= AuraState.nextUpgrade then
                    AuraState.nextUpgrade = now + Config.upgradeInterval
                    tryUpgradeSp()
                end
                if Config.autoRebirthUpgrade and now >= AuraState.nextRebirthUpgrade then
                    AuraState.nextRebirthUpgrade = now + 1.0
                    tryRebirthUpgrades()
                end
                if Config.autoAura then
                    local okA, errA = pcall(tryAura, now)
                    if not okA and Config.debug then
                        warn("[WW] aura: " .. tostring(errA))
                    end
                end
                if Config.autoPlaytime then
                    local okP, errP = pcall(tryPlaytime, now)
                    if not okP and Config.debug then
                        warn("[WW] playtime: " .. tostring(errP))
                    end
                end
                if Config.autoBrew and now >= AuraState.nextBrew then
                    AuraState.nextBrew = now + 3.0
                    local okB, errB = pcall(tryBrew, now)
                    if not okB and Config.debug then
                        warn("[WW] brew: " .. tostring(errB))
                    end
                end
                if Config.autoFeed and now >= AuraState.nextFeed then
                    AuraState.nextFeed = now + 3.0
                    local okF, errF = pcall(tryFeed, now)
                    if not okF and Config.debug then
                        warn("[WW] feed: " .. tostring(errF))
                    end
                end
                if Config.autoFuse and now >= AuraState.nextFuse then
                    AuraState.nextFuse = now + 2.5
                    local okU, errU = pcall(tryFuse, now)
                    if not okU and Config.debug then
                        warn("[WW] fuse: " .. tostring(errU))
                    end
                end
                if Config.autoQuest then
                    local okQ, errQ = pcall(tryQuest, now)
                    if not okQ and Config.debug then
                        warn("[WW] quest: " .. tostring(errQ))
                    end
                end
                if Config.hideCutscene and now >= AuraState.nextCutSweep then
                    AuraState.nextCutSweep = now + 1.5
                    pcall(sweepCutsceneArtifacts)
                end
            end
            if Config.autoRebirth and now >= AuraState.nextRebirth then
                AuraState.nextRebirth = now + Config.rebirthDelay
                local okR, errR = pcall(tryRebirth)
                if not okR and Config.debug then
                    warn("[WW] rebirth: " .. tostring(errR))
                end
            end
            if Config.autoSell and now >= AuraState.nextSell then
                AuraState.nextSell = now + 0.8
                local okS, errS = pcall(smartSell)
                if not okS and Config.debug then
                    warn("[WW] sell: " .. tostring(errS))
                end
            end
            if now >= AuraState.nextUi then
                AuraState.nextUi = now + 0.2
                pcall(refreshUIStats)
            end
        end
        task.wait(0.18)
    end
end)

print("[WW] Arise a Brainrot AutoFarm v4 (Obsidian UI) loaded.")
