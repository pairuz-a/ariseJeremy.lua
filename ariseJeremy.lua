local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService  = game:GetService("UserInputService")
local VirtualUser       = game:GetService("VirtualUser")
local Workspace         = game:GetService("Workspace")

local LocalPlayer    = Players.LocalPlayer
local BrainrotConfig = require(ReplicatedStorage.Data.BrainrotConfig)
local GameEvents     = require(ReplicatedStorage.Modules.GameEvents)
local ClientData     = require(LocalPlayer.PlayerScripts:WaitForChild("ClientDataController"))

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
    Footer = "v3 · Obsidian UI",
    ToggleKeybind = Enum.KeyCode.RightControl,
    Center = true,
    AutoShow = true,
    Resizable = true,
    NotifySide = "Right",
})

local Config = {
    autoArise          = true,
    autoAttack         = true,
    autoEquipBest      = true,
    autoResolveChoice  = true,
    antiAfk            = true,

    autoSell           = true,
    autoRebirth        = true,
    autoIndex          = true,
    autoLoot           = true,
    autoUpgrade        = false,

    respectBiomeLocks  = true,
    returnIfLocked     = true,

    ariseRadius        = 8,
    attackInterval     = 0.35,
    sellKeepFree       = 2,
    sellBatchMax       = 8,
    rebirthDelay       = 1.5,
    indexInterval      = 25,
    lootInterval       = 4,
    upgradeInterval    = 20,
    scanInterval       = 0.12,
    respawnGrace       = 0.25,
    targetPriority     = "rarity",
    debug              = false,
}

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
        return
    end
    pcall(function()
        remote.OnClientEvent:Connect(fn)
    end)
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
    for _, k in ipairs(d.Army or {}) do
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

local FarmState = {
    target = nil,
    arising = false,
    ariseStartedAt = 0,
    nextAriseTry = 0,
    graceUntil = 0,
    lastAttack = 0,
    wasAttacking = false,
    blacklist = setmetatable({}, { __mode = "k" }),
    status = "booting...",
    targetText = "no target",
    alive = true,
}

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
    local dest = safeCFrame
    if not dest then
        local spawn = Workspace:FindFirstChildOfClass("SpawnLocation")
        if spawn then
            dest = spawn.CFrame + Vector3.new(0, 4, 0)
        end
    end
    if dest then
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
        hrp.CFrame = dest + Vector3.new(0, 3, 0)
    end
    FarmState.status = "returned from locked " .. tostring(id)
    if Config.debug then
        warn("[WW] returned from locked biome: " .. tostring(id))
    end
    return true
end

local function collectTargets()
    local folder = aliveFolder()
    if not folder then
        return {}
    end
    local out = {}
    local me = LocalPlayer.UserId
    for _, model in folder:GetChildren() do
        if model:IsA("Model") then
            local id = model:GetAttribute("BrainrotId")
            if id then
                local biomeId = model:GetAttribute("BiomeId")
                if biomeUnlocked(biomeId) then
                    local by = model:GetAttribute("BeingArisedBy")
                    if (not by or by == me) and not FarmState.blacklist[model] then
                        local ok, pivot = pcall(function()
                            return model:GetPivot()
                        end)
                        if ok and pivot then
                            local pos = pivot.Position
                            if not lockedBiomeAt(pos) then
                                local cfg = brainrotDef(id, nil)
                                out[#out + 1] = {
                                    model = model,
                                    id = id,
                                    biome = biomeId,
                                    pos = pos,
                                    rarity = rarityRank(cfg),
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

local function pickTarget(list, mePos)
    if #list == 0 then
        return nil
    end
    if Config.targetPriority == "nearest" and mePos then
        table.sort(list, function(a, b)
            return (a.pos - mePos).Magnitude < (b.pos - mePos).Magnitude
        end)
        return list[1]
    end
    table.sort(list, function(a, b)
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

local function placeNear(pos, radius)
    local _, hum, hrp = getCharacterParts()
    if not hrp or (hum and hum.Health <= 0) then
        return false
    end
    local delta = pos - hrp.Position
    local flat = Vector3.new(delta.X, 0, delta.Z)
    if flat.Magnitude < 0.05 then
        flat = Vector3.new(1, 0, 0)
    end
    flat = flat.Unit
    local dest = Vector3.new(pos.X - flat.X * radius, pos.Y + 3, pos.Z - flat.Z * radius)
    if lockedBiomeAt(dest) then
        return false
    end
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
    hrp.CFrame = CFrame.lookAt(dest, Vector3.new(pos.X, dest.Y, pos.Z))
    return true
end

local function stopAttackOnce()
    if FarmState.wasAttacking then
        FarmState.wasAttacking = false
        fire("StopAttack")
    end
end

local function clearTarget(cancelRemote)
    if cancelRemote and FarmState.arising then
        fire("CancelArise")
    end
    FarmState.target = nil
    FarmState.arising = false
    FarmState.ariseStartedAt = 0
    FarmState.nextAriseTry = 0
end

local function updateFarm(now)
    local _, hum, hrp = getCharacterParts()
    if not (hum and hrp and hum.Health > 0) then
        FarmState.status = "waiting for character..."
        FarmState.targetText = "—"
        return
    end
    rememberSafeSpot(hrp)
    if rescueFromLockedBiome(hrp) then
        clearTarget(true)
        stopAttackOnce()
        return
    end

    local folder = aliveFolder()
    if not folder then
        clearTarget(false)
        stopAttackOnce()
        FarmState.status = "waiting for BrainrotsAlive"
        FarmState.targetText = "—"
        return
    end

    local target = FarmState.target

    if target then
        local model = target.model
        local alive = model and model.Parent == folder
        if not alive then

            local wasArising = FarmState.arising
            FarmState.target = nil
            FarmState.arising = false
            FarmState.targetText = "—"
            stopAttackOnce()
            if wasArising then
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
            local biomeId = model:GetAttribute("BiomeId")
            local locked = (not biomeUnlocked(biomeId)) or lockedBiomeAt(target.pos)
            local contested = by ~= nil and by ~= LocalPlayer.UserId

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

    if not target and now >= FarmState.graceUntil then
        local list = collectTargets()
        if #list > 0 then
            target = pickTarget(list, hrp.Position)
            FarmState.target = target
            FarmState.arising = false
            FarmState.ariseStartedAt = 0
            FarmState.nextAriseTry = 0
        end
    end

    if not target then
        stopAttackOnce()
        FarmState.targetText = "no wild target"
        if Config.autoArise or Config.autoAttack then
            FarmState.status = "holding"
        else
            FarmState.status = "idle"
        end
        return
    end

    FarmState.targetText = ("%s · %s"):format(tostring(target.id), tostring(target.biome))

    local ok, pivot = pcall(function()
        return target.model:GetPivot()
    end)
    if ok and pivot then
        target.pos = pivot.Position
    end

    local dist = (target.pos - hrp.Position).Magnitude

    if Config.autoAttack then
        if now - FarmState.lastAttack >= Config.attackInterval then
            FarmState.lastAttack = now
            FarmState.wasAttacking = true
            fire("AttackBrainrot", target.model)
        end
    elseif FarmState.wasAttacking then
        stopAttackOnce()
    end

    if Config.autoArise then
        if not FarmState.arising then
            if dist > 16 then
                placeNear(target.pos, Config.ariseRadius)
            end
            local _, _, hrp2 = getCharacterParts()
            if hrp2 and (target.pos - hrp2.Position).Magnitude <= 18 then
                fire("StartArise", target.model)
                FarmState.arising = true
                FarmState.ariseStartedAt = now
                FarmState.nextAriseTry = now + 3
                FarmState.status = "arising " .. tostring(target.id)
            else
                FarmState.status = "approaching " .. tostring(target.id)
            end
        else
            local by = target.model:GetAttribute("BeingArisedBy")
            if by == LocalPlayer.UserId then
                FarmState.status = "arising " .. tostring(target.id)
            elseif now >= FarmState.nextAriseTry then

                FarmState.nextAriseTry = now + 3
                fire("StartArise", target.model)
            end
        end
    else
        FarmState.status = "targeting " .. tostring(target.id)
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
    task.wait(0.55)
    local after = getData()
    local nowCount = after and backpackCount(after) or before
    if nowCount >= before then

        fire("BulkSellBrainrots")
        task.wait(0.35)
    end
    return true
end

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
    FarmState.status = "selling " .. #keys .. " brainrot(s)"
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
    task.wait(0.9)
    if Config.autoEquipBest then
        fire("EquipBestBrainrots")
    end
end

local function tryUpgrade()
    local d = getData()
    if not d or type(d.Backpack) ~= "table" then
        return
    end
    local best
    for key, entry in pairs(d.Backpack) do
        if type(entry) == "table" then
            for stat, lvl in pairs(entry.Stats or {}) do
                if type(lvl) == "number" and (not best or lvl < best.lvl) then
                    best = { key = key, stat = stat, lvl = lvl }
                end
            end
        end
    end
    if best then
        fire("UpgradeBrainrotStat", best.key, best.stat)
    end
end

onEvent("BrainrotAwaitingChoice", function(a, b)
    if not Config.autoResolveChoice then
        return
    end
    if type(b) == "table" then
        fire("ResolveDefeatedBrainrot", a, 1)
    else
        fire("ResolveDefeatedBrainrot", a, b or 1)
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
    Economy = Window:AddTab("Economy", "coins", nil, 2),
    Safety = Window:AddTab("Safety", "shield", nil, 3),
}

local FarmBox = Tabs.Farm:AddGroupbox({
    Side = "Left",
    Name = "Farming",
    Description = "Arise, attack, cleanup",
    IconName = "zap",
    PopOut = false,
})

bindToggle(FarmBox, "autoArise", "ww_autoArise", "Auto Arise", "Fire StartArise on the current target")
bindToggle(FarmBox, "autoAttack", "ww_autoAttack", "Auto Attack", "Keep attacking the current target until it dies", function(value)
    if not value then
        stopAttackOnce()
    end
end)
bindToggle(FarmBox, "autoEquipBest", "ww_autoEquipBest", "Auto Equip Best", "Equip best after captures and sells")
bindToggle(FarmBox, "autoResolveChoice", "ww_autoResolveChoice", "Resolve Choice", "Answer BrainrotAwaitingChoice automatically")
bindToggle(FarmBox, "antiAfk", "ww_antiAfk", "Anti-AFK", "Stay connected while idle")

FarmBox:AddDivider()
FarmBox:AddButton({
    Text = "Stop Attack Now",
    Func = function()
        FarmState.wasAttacking = false
        fire("StopAttack")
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

StatusBox:AddLabel("ww_Target", { Text = "Target: —", DoesWrap = true })
StatusBox:AddLabel("ww_Status", { Text = "booting...", DoesWrap = true })
StatusBox:AddDivider()
StatusBox:AddLabel("ww_Cash", { Text = "Cash: $0" })
StatusBox:AddLabel("ww_Rebirths", { Text = "Rebirths: 0" })
StatusBox:AddLabel("ww_Backpack", { Text = "Backpack: 0/20" })

local EconBox = Tabs.Economy:AddGroupbox({
    Side = "Left",
    Name = "Economy",
    Description = "Selling and progression",
    IconName = "coins",
    PopOut = false,
})

bindToggle(EconBox, "autoSell", "ww_autoSell", "Smart Bulk Sell", "Sell lowest value when backpack fills")
bindToggle(EconBox, "autoRebirth", "ww_autoRebirth", "Auto Rebirth", "Rebirth once affordable")
bindToggle(EconBox, "autoIndex", "ww_autoIndex", "Claim Index", "Fire ClaimIndexMilestone periodically")
bindToggle(EconBox, "autoLoot", "ww_autoLoot", "Loot Fountains", "Fire LootFountain periodically")
bindToggle(EconBox, "autoUpgrade", "ww_autoUpgrade", "Upgrade Stats", "Spends currency — off by default")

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
    Text = "Arise Hover Radius",
    Default = Config.ariseRadius,
    Min = 4,
    Max = 18,
    Rounding = 0,
    Suffix = " studs",
    Callback = function(value)
        Config.ariseRadius = value
    end,
})

TuneBox:AddSlider("ww_attackInterval", {
    Text = "Attack Interval",
    Default = Config.attackInterval,
    Min = 0.15,
    Max = 1,
    Rounding = 2,
    Suffix = "s",
    Callback = function(value)
        Config.attackInterval = value
    end,
})

TuneBox:AddDropdown("ww_targetPriority", {
    Values = { "rarity", "nearest" },
    Default = "rarity",
    Multi = false,
    Text = "Target Priority",
    Tooltip = "Rarity first, or nearest first",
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

bindToggle(SafetyBox, "respectBiomeLocks", "ww_respectBiomeLocks", "Respect Biome Locks", "Only target/enter biomes unlocked by your Rebirths")
bindToggle(SafetyBox, "returnIfLocked", "ww_returnIfLocked", "Return If Locked", "Walk back to the last safe spot if caught inside a locked biome")

SafetyBox:AddDivider()
SafetyBox:AddButton({
    Text = "Return To Safe Spot",
    Func = function()
        local _, _, hrp = getCharacterParts()
        if hrp and safeCFrame then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
            hrp.CFrame = safeCFrame + Vector3.new(0, 3, 0)
            FarmState.status = "returned to safe spot"
        end
    end,
    Tooltip = "Teleport to the last remembered unlocked position",
})

local InfoBox = Tabs.Safety:AddGroupbox({
    Side = "Right",
    Name = "Notes",
    IconName = "info",
    PopOut = false,
})

InfoBox:AddLabel(
    "Locked biomes are determined from BrainrotConfig.Biomes[id].MinRebirths compared to your current Rebirths, plus the biome Position/Size box check.\n\nAttack stickiness: the current target is never dropped while it is alive; arise retries instead of cancelling.",
    true
)

local function refreshUIStats()
    local d = getData()
    if not d then
        return
    end
    setLabel("ww_Cash", "Cash: $" .. formatMoney(d.Money))
    setLabel("ww_Rebirths", "Rebirths: " .. tostring(tonumber(d.Rebirths) or 0))
    setLabel("ww_Backpack", ("Backpack: %d/%d"):format(backpackCount(d), capacityOf(d)))
    setLabel("ww_Target", "Target: " .. tostring(FarmState.targetText))
    setLabel("ww_Status", "Status: " .. tostring(FarmState.status))
end

Library:OnUnload(function()
    FarmState.alive = false
    FarmState.wasAttacking = false
    fire("StopAttack")
end)

Library:Notify({
    Title = "Arise AutoFarm",
    Description = "v3 loaded on Obsidian UI. Toggle window with RightControl.",
    Time = 4,
})

task.spawn(function()
    while FarmState.alive do
        local ok, err = pcall(function()
            updateFarm(os.clock())
        end)
        if not ok and Config.debug then
            warn("[WW] farm loop: " .. tostring(err))
        end
        task.wait(Config.scanInterval)
    end
end)

task.spawn(function()
    local timers = { sell = 0, rebirth = 0, index = 0, loot = 0, upgrade = 0, ui = 0 }
    while FarmState.alive do
        local now = os.clock()
        local ok, err = pcall(function()
            local d = getData()
            if d then
                local _, hum = getCharacterParts()
                local alive = hum and hum.Health > 0
                if alive then
                    if Config.autoLoot and now - timers.loot >= Config.lootInterval then
                        timers.loot = now
                        fire("LootFountain")
                    end
                    if Config.autoIndex and now - timers.index >= Config.indexInterval then
                        timers.index = now
                        fire("ClaimIndexMilestone")
                    end
                    if Config.autoUpgrade and now - timers.upgrade >= Config.upgradeInterval then
                        timers.upgrade = now
                        tryUpgrade()
                    end
                end
                if Config.autoRebirth and now - timers.rebirth >= Config.rebirthDelay then
                    timers.rebirth = now
                    tryRebirth()
                end
                if Config.autoSell and now - timers.sell >= 0.9 then
                    timers.sell = now
                    smartSell()
                end
                if now - timers.ui >= 0.2 then
                    timers.ui = now
                    refreshUIStats()
                end
            end
        end)
        if not ok and Config.debug then
            warn("[WW] economy loop: " .. tostring(err))
        end
        task.wait(0.2)
    end
end)

print("[WW] Arise a Brainrot AutoFarm v3 (Obsidian UI) loaded.")
