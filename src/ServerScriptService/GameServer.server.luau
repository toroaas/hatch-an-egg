-- GameServer (Script in ServerScriptService)
-- Baut die Welt zur Laufzeit und verwaltet Eier, Verkauf, Upgrades und Spielstaende.

local DataStoreService = game:GetService("DataStoreService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

-- ---------------------------------------------------------------------------
-- Einstellungen
-- ---------------------------------------------------------------------------

local DATASTORE_NAME = "HatchAnEgg_v1"
local AUTOSAVE_INTERVAL = 120
local MAX_EGGS_PER_GENERATOR = 7
local EGG_SPAWN_INTERVAL = 1.6

local SPAWN_POSITION = Vector3.new(0, 0.6, 84)
local SELL_POSITION = Vector3.new(0, 0, 66)
local UPGRADE_Z = 66
local UPGRADE_POSITIONS = {
	speed = Vector3.new(-48, 0, UPGRADE_Z),
	capacity = Vector3.new(-24, 0, UPGRADE_Z),
	luck = Vector3.new(24, 0, UPGRADE_Z),
	value = Vector3.new(48, 0, UPGRADE_Z),
}

local GENERATOR_DEFS = {
	{ name = "Wald-Generator", x = -58, z = 28, radius = 13, color = Color3.fromRGB(95, 220, 120), premium = false },
	{ name = "Wiesen-Generator", x = 58, z = 28, radius = 13, color = Color3.fromRGB(255, 215, 90), premium = false },
	{ name = "See-Generator", x = -58, z = -24, radius = 13, color = Color3.fromRGB(90, 185, 255), premium = false },
	{ name = "Berg-Generator", x = 58, z = -24, radius = 13, color = Color3.fromRGB(180, 130, 250), premium = false },
	{ name = "Gold-Generator", x = 0, z = -55, radius = 14, color = Color3.fromRGB(255, 205, 60), premium = true },
}

local COLOR_GOLD = Color3.fromRGB(255, 205, 70)
local COLOR_PANEL = Color3.fromRGB(38, 28, 64)

-- ---------------------------------------------------------------------------
-- Remotes (werden zur Laufzeit in ReplicatedStorage erstellt)
-- ---------------------------------------------------------------------------

local remotesFolder = Instance.new("Folder")
remotesFolder.Name = "Remotes"
remotesFolder.Parent = ReplicatedStorage

local function makeRemote(name)
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = remotesFolder
	return remote
end

local requestStateRemote = makeRemote("RequestState")
local sendStateRemote = makeRemote("SendState")
local buyUpgradeRemote = makeRemote("BuyUpgrade")
local feedbackRemote = makeRemote("Feedback")

-- ---------------------------------------------------------------------------
-- Laufzeit-Zustand
-- ---------------------------------------------------------------------------

local playerData = {} -- [Player] = Spielstand
local eggParts = {} -- [BasePart] = { rarity = string, generator = table, taken = boolean }
local generators = {} -- Liste aller Ei-Generatoren
local sellPad = nil
local dataStore = nil
local dataStoreOk = false

local buyUpgrade -- wird weiter unten definiert (wird schon beim Weltaufbau benutzt)

local sellCooldown = {} -- [Player] = os.clock()
local emptyCooldown = {} -- [Player] = os.clock()
local buyCooldown = {} -- [Player] = os.clock()
local lastFullFeedback = {} -- [Player] = os.clock()

-- ---------------------------------------------------------------------------
-- Hilfe-Funktionen fuer den Weltaufbau
-- ---------------------------------------------------------------------------

local function newPart(props)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	local parent = Workspace
	for key, value in pairs(props) do
		if key == "Parent" then
			parent = value
		else
			part[key] = value
		end
	end
	part.Parent = parent
	return part
end

-- Erstellt eine flache Scheibe (Zylinder, der auf dem Boden liegt).
-- topY ist die Oberkante, auf der Spieler laufen.
local function createDisc(name, x, z, radius, topY, color, material)
	local thickness = 0.3
	return newPart({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(thickness, radius * 2, radius * 2),
		CFrame = CFrame.new(x, topY - thickness * 0.5, z) * CFrame.Angles(0, 0, math.pi * 0.5),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

-- Schild mit Pfosten. Die Vorderseite zeigt in Richtung target.
local function createBoard(x, z, target, title, subtitle, accentColor, width, height)
	local board = newPart({
		Name = "Board",
		Size = Vector3.new(width or 20, height or 5.5, 0.6),
		CFrame = CFrame.lookAt(Vector3.new(x, 9, z), Vector3.new(target.X, 9, target.Z)),
		Color = COLOR_PANEL,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CastShadow = false,
	})
	newPart({
		Name = "BoardPost",
		Size = Vector3.new(0.8, 9, 0.8),
		Position = Vector3.new(x, 4.5, z),
		Color = Color3.fromRGB(120, 85, 60),
		Material = Enum.Material.Wood,
		CanCollide = false,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Name = "BoardGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = board

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromScale(0.04, 0.06)
	titleLabel.Size = UDim2.fromScale(0.92, 0.5)
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.Text = title
	titleLabel.TextColor3 = accentColor or COLOR_GOLD
	titleLabel.TextScaled = true
	titleLabel.Parent = gui

	local subtitleLabel = Instance.new("TextLabel")
	subtitleLabel.Name = "Subtitle"
	subtitleLabel.BackgroundTransparency = 1
	subtitleLabel.Position = UDim2.fromScale(0.04, 0.58)
	subtitleLabel.Size = UDim2.fromScale(0.92, 0.34)
	subtitleLabel.Font = Enum.Font.GothamBold
	subtitleLabel.Text = subtitle or ""
	subtitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	subtitleLabel.TextScaled = true
	subtitleLabel.Parent = gui

	return board
end

-- ---------------------------------------------------------------------------
-- Weltaufbau
-- ---------------------------------------------------------------------------

local function buildLighting()
	Lighting.Ambient = Color3.fromRGB(120, 120, 140)
	Lighting.OutdoorAmbient = Color3.fromRGB(175, 175, 195)
	Lighting.Brightness = 2.4
	Lighting.ClockTime = 13.5
	Lighting.GeographicLatitude = 35
	Lighting.GlobalShadows = true
	Lighting.FogEnd = 800
	Lighting.FogStart = 300
	Lighting.FogColor = Color3.fromRGB(190, 225, 255)
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.6
	Lighting.ShadowSoftness = 0.3

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.28
	atmosphere.Haze = 1.4
	atmosphere.Glare = 0.2
	atmosphere.Color = Color3.fromRGB(199, 226, 255)
	atmosphere.Decay = Color3.fromRGB(106, 142, 190)
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.5
	bloom.Size = 24
	bloom.Threshold = 1.1
	bloom.Parent = Lighting

	local sunRays = Instance.new("SunRaysEffect")
	sunRays.Intensity = 0.08
	sunRays.Spread = 0.6
	sunRays.Parent = Lighting
end

local function buildGround()
	newPart({
		Name = "Ground",
		Size = Vector3.new(220, 4, 220),
		Position = Vector3.new(0, -2, 0),
		Color = Color3.fromRGB(112, 205, 96),
		Material = Enum.Material.Grass,
	})

	local pathColor = Color3.fromRGB(238, 224, 178)
	local paths = {
		{ size = Vector3.new(10, 0.1, 124), position = Vector3.new(0, 0.05, 22) },
		{ size = Vector3.new(146, 0.1, 10), position = Vector3.new(0, 0.05, 28) },
		{ size = Vector3.new(146, 0.1, 10), position = Vector3.new(0, 0.05, -24) },
	}
	for _, path in ipairs(paths) do
		newPart({
			Name = "Path",
			Size = path.size,
			Position = path.position,
			Color = pathColor,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
		})
	end
end

local function buildSpawn()
	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "SpawnLocation"
	spawnLocation.Size = Vector3.new(14, 1, 14)
	spawnLocation.Position = SPAWN_POSITION
	spawnLocation.Anchored = true
	spawnLocation.CanCollide = true
	spawnLocation.Neutral = true
	spawnLocation.Duration = 0
	spawnLocation.Color = Color3.fromRGB(90, 210, 255)
	spawnLocation.Material = Enum.Material.Neon
	spawnLocation.TopSurface = Enum.SurfaceType.Smooth
	spawnLocation.BottomSurface = Enum.SurfaceType.Smooth
	spawnLocation.Parent = Workspace

	-- Regenbogen-Bogen ueber dem Spawn.
	local rainbow = {
		Color3.fromRGB(235, 70, 70),
		Color3.fromRGB(250, 150, 50),
		Color3.fromRGB(255, 225, 70),
		Color3.fromRGB(90, 210, 100),
		Color3.fromRGB(70, 160, 250),
		Color3.fromRGB(110, 100, 235),
		Color3.fromRGB(170, 100, 235),
	}
	local segments = 14
	for band, color in ipairs(rainbow) do
		local radius = 10 + (band - 1) * 1.5
		local segmentLength = math.pi * radius / segments
		for index = 1, segments do
			local angle = math.pi * (index - 0.5) / segments
			newPart({
				Name = "Rainbow",
				Size = Vector3.new(segmentLength + 0.35, 1.3, 2.2),
				CFrame = CFrame.new(
					math.cos(angle) * radius,
					SPAWN_POSITION.Y + 0.4 + math.sin(angle) * radius,
					SPAWN_POSITION.Z
				) * CFrame.Angles(0, 0, angle),
				Color = color,
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CastShadow = false,
			})
		end
	end
end

local function buildSellStation()
	local ring = createDisc(
		"SellPadRing",
		SELL_POSITION.X,
		SELL_POSITION.Z,
		10.5,
		0.35,
		Color3.fromRGB(210, 150, 25),
		Enum.Material.SmoothPlastic
	)
	ring.CanCollide = true
	sellPad = createDisc(
		"SellPad",
		SELL_POSITION.X,
		SELL_POSITION.Z,
		9,
		0.45,
		Color3.fromRGB(255, 225, 120),
		Enum.Material.Neon
	)

	createBoard(
		SELL_POSITION.X,
		53,
		SPAWN_POSITION,
		"VERKAUFSSTATION",
		"Lauf mit Eiern ueber die goldene Platte!",
		COLOR_GOLD,
		18,
		5.2
	)
end

local function buildUpgradePads()
	for _, key in ipairs(GameConfig.UpgradeOrder) do
		local upgrade = GameConfig.Upgrades[key]
		local position = UPGRADE_POSITIONS[key]

		newPart({
			Name = "UpgradePadBase_" .. key,
			Size = Vector3.new(15, 0.3, 15),
			Position = Vector3.new(position.X, 0.1, position.Z),
			Color = Color3.fromRGB(70, 55, 110),
			Material = Enum.Material.SmoothPlastic,
		})

		local pad = newPart({
			Name = "UpgradePad_" .. key,
			Size = Vector3.new(12.5, 0.3, 12.5),
			Position = Vector3.new(position.X, 0.25, position.Z),
			Color = Color3.fromRGB(110, 190, 255),
			Material = Enum.Material.Neon,
		})

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "UpgradePrompt"
		prompt.ActionText = "Verbessern"
		prompt.ObjectText = upgrade.name
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Parent = pad

		prompt.Triggered:Connect(function(player)
			local success, err = pcall(function()
				buyUpgrade(player, key)
			end)
			if not success then
				warn("[HatchAnEgg] Prompt-Fehler: " .. tostring(err))
			end
		end)

		createBoard(
			position.X,
			53,
			SPAWN_POSITION,
			upgrade.name,
			upgrade.description .. " | ab " .. GameConfig.formatNumber(upgrade.baseCost) .. " Coins",
			Color3.fromRGB(140, 210, 255),
			18,
			5.2
		)
	end
end

local function buildGenerators()
	for _, def in ipairs(GENERATOR_DEFS) do
		local darkColor = Color3.new(def.color.R * 0.62, def.color.G * 0.62, def.color.B * 0.62)
		createDisc(def.name .. "Ring", def.x, def.z, def.radius + 1.3, 0.35, darkColor, Enum.Material.SmoothPlastic)
		local innerMaterial = def.premium and Enum.Material.Neon or Enum.Material.SmoothPlastic
		createDisc(def.name .. "Pad", def.x, def.z, def.radius, 0.45, def.color, innerMaterial)

		local subtitle = def.premium and "Höhere Chance auf seltene Eier!" or "Lauf ueber die Eier, um sie aufzuheben!"
		createBoard(def.x, def.z + def.radius + 4.5, SPAWN_POSITION, def.name, subtitle, def.color, 20, 5.5)

		table.insert(generators, {
			name = def.name,
			position = Vector3.new(def.x, 0, def.z),
			radius = def.radius,
			premium = def.premium,
			topY = 0.45,
			eggs = {},
		})
	end
end

local function buildTree(x, z, scale)
	newPart({
		Name = "TreeTrunk",
		Size = Vector3.new(2.4 * scale, 9 * scale, 2.4 * scale),
		Position = Vector3.new(x, 4.5 * scale, z),
		Color = Color3.fromRGB(139, 90, 43),
		Material = Enum.Material.Wood,
	})

	local leafColors = {
		Color3.fromRGB(64, 185, 90),
		Color3.fromRGB(88, 210, 100),
		Color3.fromRGB(52, 160, 80),
	}
	local blobs = {
		{ offset = Vector3.new(0, 10.5 * scale, 0), size = 11 * scale },
		{ offset = Vector3.new(3.6 * scale, 8.6 * scale, 1.4 * scale), size = 7.5 * scale },
		{ offset = Vector3.new(-3.4 * scale, 8.9 * scale, -1.2 * scale), size = 7 * scale },
	}
	for index, blob in ipairs(blobs) do
		newPart({
			Name = "TreeLeaves",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(blob.size, blob.size, blob.size),
			Position = Vector3.new(x, 0, z) + blob.offset,
			Color = leafColors[index],
			Material = Enum.Material.Grass,
			CanCollide = false,
		})
	end
end

local function buildDecorations()
	local treeSpots = {
		{ -92, -82, 1.1 },
		{ -94, -48, 1 },
		{ -92, -8, 1.15 },
		{ -90, 46, 1 },
		{ -92, 82, 1.2 },
		{ 92, -82, 1.1 },
		{ 94, -48, 1.05 },
		{ 92, -8, 1 },
		{ 90, 46, 1.15 },
		{ 92, 82, 1.2 },
		{ -34, -88, 1.15 },
		{ 34, -88, 1.05 },
		{ -72, 94, 1 },
		{ 72, 94, 1.1 },
		{ -82, 50, 0.9 },
		{ 82, 50, 0.95 },
	}
	for _, spot in ipairs(treeSpots) do
		buildTree(spot[1], spot[2], spot[3])
	end

	-- Bunte Blumen am Rand.
	local random = Random.new(20261223)
	local flowerColors = {
		Color3.fromRGB(255, 110, 150),
		Color3.fromRGB(255, 220, 90),
		Color3.fromRGB(120, 190, 255),
		Color3.fromRGB(255, 150, 70),
		Color3.fromRGB(200, 120, 255),
	}
	for _ = 1, 36 do
		local angle = random:NextNumber(0, math.pi * 2)
		local distance = random:NextNumber(86, 102)
		local x = math.cos(angle) * distance
		local z = math.sin(angle) * distance
		newPart({
			Name = "FlowerStem",
			Size = Vector3.new(0.35, 1.3, 0.35),
			Position = Vector3.new(x, 0.65, z),
			Color = Color3.fromRGB(60, 150, 80),
			Material = Enum.Material.Grass,
			CanCollide = false,
			CastShadow = false,
		})
		newPart({
			Name = "FlowerHead",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.2, 1.2, 1.2),
			Position = Vector3.new(x, 1.55, z),
			Color = flowerColors[random:NextInteger(1, #flowerColors)],
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
		})
	end

	-- Wolken im Himmel.
	local cloudSpots = {
		{ -70, 62, -90 },
		{ 64, 70, -82 },
		{ 0, 76, -100 },
		{ -82, 68, 62 },
		{ 78, 64, 72 },
		{ 20, 72, 104 },
	}
	for _, spot in ipairs(cloudSpots) do
		local puffs = {
			{ Vector3.new(0, 0, 0), 16 },
			{ Vector3.new(9, 1.5, 1), 11 },
			{ Vector3.new(-9, 1, -1), 12 },
		}
		for _, puff in ipairs(puffs) do
			newPart({
				Name = "Cloud",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(puff[2], puff[2] * 0.55, puff[2] * 0.7),
				Position = Vector3.new(spot[1], spot[2], spot[3]) + puff[1],
				Color = Color3.fromRGB(255, 255, 255),
				Material = Enum.Material.SmoothPlastic,
				Transparency = 0.12,
				CanCollide = false,
				CastShadow = false,
			})
		end
	end
end

local function buildBarriers()
	local walls = {
		{ size = Vector3.new(2, 80, 224), position = Vector3.new(-106, 40, 0) },
		{ size = Vector3.new(2, 80, 224), position = Vector3.new(106, 40, 0) },
		{ size = Vector3.new(224, 80, 2), position = Vector3.new(0, 40, -106) },
		{ size = Vector3.new(224, 80, 2), position = Vector3.new(0, 40, 106) },
	}
	for _, wall in ipairs(walls) do
		newPart({
			Name = "Barrier",
			Size = wall.size,
			Position = wall.position,
			Transparency = 1,
			CanCollide = true,
			CastShadow = false,
		})
	end
end

-- ---------------------------------------------------------------------------
-- Spielstand (DataStore mit Fallback auf Sitzungsdaten)
-- ---------------------------------------------------------------------------

local function defaultData()
	return {
		coins = 0,
		speedLevel = 1,
		capacityLevel = 1,
		luckLevel = 1,
		valueLevel = 1,
		eggs = {},
		totalSold = 0,
		totalCoins = 0,
	}
end

local function sanitizeData(raw)
	local data = defaultData()
	if type(raw) ~= "table" then
		return data
	end

	data.coins = math.max(0, math.floor(tonumber(raw.coins) or 0))
	for _, key in ipairs(GameConfig.UpgradeOrder) do
		local upgrade = GameConfig.Upgrades[key]
		local level = math.floor(tonumber(raw[key .. "Level"]) or 1)
		data[key .. "Level"] = math.clamp(level, 1, upgrade.maxLevel)
	end
	data.totalSold = math.max(0, math.floor(tonumber(raw.totalSold) or 0))
	data.totalCoins = math.max(0, math.floor(tonumber(raw.totalCoins) or 0))

	if type(raw.eggs) == "table" then
		local maxEggs = GameConfig.getCapacity(data.capacityLevel)
		for _, rarityKey in ipairs(raw.eggs) do
			if GameConfig.Rarities[rarityKey] and #data.eggs < maxEggs then
				table.insert(data.eggs, rarityKey)
			end
		end
	end

	return data
end

local function initDataStore()
	local success, result = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if success and result then
		dataStore = result
		dataStoreOk = true
	else
		dataStore = nil
		dataStoreOk = false
		warn("[HatchAnEgg] DataStore nicht verfuegbar, nutze Sitzungsdaten: " .. tostring(result))
	end
end

local function loadData(player)
	local data = defaultData()
	if not dataStore then
		dataStoreOk = false
		return data
	end

	local success, result = pcall(function()
		return dataStore:GetAsync("Player_" .. player.UserId)
	end)
	if success then
		dataStoreOk = true
		data = sanitizeData(result)
	else
		dataStoreOk = false
		warn("[HatchAnEgg] Laden fehlgeschlagen fuer " .. player.Name .. ": " .. tostring(result))
	end
	return data
end

local function saveData(player, data)
	if not dataStore then
		return false
	end

	local success, err = pcall(function()
		dataStore:SetAsync("Player_" .. player.UserId, {
			coins = data.coins,
			speedLevel = data.speedLevel,
			capacityLevel = data.capacityLevel,
			luckLevel = data.luckLevel,
			valueLevel = data.valueLevel,
			eggs = data.eggs,
			totalSold = data.totalSold,
			totalCoins = data.totalCoins,
		})
	end)
	if not success then
		dataStoreOk = false
		warn("[HatchAnEgg] Speichern fehlgeschlagen fuer " .. player.Name .. ": " .. tostring(err))
	end
	return success
end

-- ---------------------------------------------------------------------------
-- Zustand an den Client senden
-- ---------------------------------------------------------------------------

local function sendState(player)
	local data = playerData[player]
	if not data or not player.Parent then
		return
	end

	local levels = {}
	local costs = {}
	for _, key in ipairs(GameConfig.UpgradeOrder) do
		levels[key] = data[key .. "Level"]
		costs[key] = GameConfig.getUpgradeCost(key, levels[key])
	end

	sendStateRemote:FireClient(player, {
		coins = data.coins,
		capacity = GameConfig.getCapacity(data.capacityLevel),
		carried = #data.eggs,
		levels = levels,
		costs = costs,
		dataStoreOk = dataStoreOk,
	})
end

-- ---------------------------------------------------------------------------
-- Eier
-- ---------------------------------------------------------------------------

local function playerFromHit(hit)
	local model = hit:FindFirstAncestorOfClass("Model")
	if not model then
		return nil
	end
	return Players:GetPlayerFromCharacter(model)
end

local function currentLuckLevel()
	local best = 1
	for _, data in pairs(playerData) do
		if data.luckLevel > best then
			best = data.luckLevel
		end
	end
	return best
end

local function collectEgg(player, eggPart)
	local data = playerData[player]
	local info = eggParts[eggPart]
	if not data or not info or info.taken then
		return
	end

	local maxEggs = GameConfig.getCapacity(data.capacityLevel)
	if #data.eggs >= maxEggs then
		local now = os.clock()
		if not lastFullFeedback[player] or now - lastFullFeedback[player] > 1.5 then
			lastFullFeedback[player] = now
			feedbackRemote:FireClient(player, { kind = "full", capacity = maxEggs })
		end
		return
	end

	info.taken = true
	eggParts[eggPart] = nil
	table.insert(data.eggs, info.rarity)
	if eggPart.Parent then
		eggPart:Destroy()
	end

	feedbackRemote:FireClient(player, {
		kind = "pickup",
		rarity = info.rarity,
		carried = #data.eggs,
		capacity = maxEggs,
	})
	sendState(player)
end

local function createEgg(generator)
	local rarityKey = GameConfig.rollRarity(currentLuckLevel(), generator.premium)
	local rarity = GameConfig.Rarities[rarityKey]

	local angle = math.random() * math.pi * 2
	local distance = math.sqrt(math.random()) * math.max(2, generator.radius - 4)
	local position = Vector3.new(
		generator.position.X + math.cos(angle) * distance,
		generator.topY + 1.55,
		generator.position.Z + math.sin(angle) * distance
	)

	local egg = Instance.new("Part")
	egg.Name = "Egg_" .. rarityKey
	egg.Shape = Enum.PartType.Ball
	egg.Size = Vector3.new(2.2, 2.9, 2.2)
	egg.Color = rarity.color
	egg.Material = rarity.neon and Enum.Material.Neon or Enum.Material.SmoothPlastic
	egg.Anchored = true
	egg.CanCollide = false
	egg.CanTouch = true
	egg.CanQuery = false
	egg.CastShadow = true
	egg.CFrame = CFrame.new(position) * CFrame.Angles(0, angle, 0)

	if rarity.tier >= 3 then
		local light = Instance.new("PointLight")
		light.Color = rarity.color
		light.Range = 9 + rarity.tier
		light.Brightness = rarity.tier >= 4 and 3 or 1.6
		light.Parent = egg
	end

	eggParts[egg] = { rarity = rarityKey, generator = generator, taken = false }
	table.insert(generator.eggs, egg)

	egg.Touched:Connect(function(hit)
		local player = playerFromHit(hit)
		if player then
			collectEgg(player, egg)
		end
	end)

	egg.Parent = Workspace
	return egg
end

local function refillGenerators()
	for _, generator in ipairs(generators) do
		for index = #generator.eggs, 1, -1 do
			local egg = generator.eggs[index]
			local info = eggParts[egg]
			if not info or info.taken or not egg.Parent then
				table.remove(generator.eggs, index)
			end
		end
		if #generator.eggs < MAX_EGGS_PER_GENERATOR then
			local success, err = pcall(createEgg, generator)
			if not success then
				warn("[HatchAnEgg] Ei konnte nicht erstellt werden: " .. tostring(err))
			end
		end
	end
end

-- ---------------------------------------------------------------------------
-- Verkauf und Upgrades
-- ---------------------------------------------------------------------------

local function sellEggs(player)
	local data = playerData[player]
	if not data then
		return
	end

	local now = os.clock()
	if sellCooldown[player] and now - sellCooldown[player] < 0.75 then
		return
	end
	sellCooldown[player] = now

	if #data.eggs == 0 then
		if not emptyCooldown[player] or now - emptyCooldown[player] > 3 then
			emptyCooldown[player] = now
			feedbackRemote:FireClient(player, { kind = "empty" })
		end
		return
	end

	local multiplier = GameConfig.getValueMultiplier(data.valueLevel)
	local total = 0
	local counts = {}
	for _, rarityKey in ipairs(data.eggs) do
		local rarity = GameConfig.Rarities[rarityKey]
		if rarity then
			total += math.floor(rarity.value * multiplier + 0.5)
			counts[rarityKey] = (counts[rarityKey] or 0) + 1
		end
	end

	local count = #data.eggs
	data.eggs = {}
	data.coins += total
	data.totalSold += count
	data.totalCoins += total

	feedbackRemote:FireClient(player, {
		kind = "sell",
		total = total,
		count = count,
		counts = counts,
	})
	sendState(player)
end

local function applyWalkSpeed(player)
	local data = playerData[player]
	if not data then
		return
	end
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = GameConfig.getWalkSpeed(data.speedLevel)
	end
end

function buyUpgrade(player, upgradeKey)
	local data = playerData[player]
	if not data or type(upgradeKey) ~= "string" then
		return
	end
	local upgrade = GameConfig.Upgrades[upgradeKey]
	if not upgrade then
		return
	end

	local now = os.clock()
	if buyCooldown[player] and now - buyCooldown[player] < 0.15 then
		return
	end
	buyCooldown[player] = now

	local level = data[upgradeKey .. "Level"]
	local cost = GameConfig.getUpgradeCost(upgradeKey, level)
	if cost == nil then
		feedbackRemote:FireClient(player, { kind = "max", upgrade = upgradeKey })
		return
	end
	if data.coins < cost then
		feedbackRemote:FireClient(player, {
			kind = "denied",
			upgrade = upgradeKey,
			cost = cost,
		})
		return
	end

	data.coins -= cost
	data[upgradeKey .. "Level"] = level + 1
	if upgradeKey == "speed" then
		applyWalkSpeed(player)
	end

	feedbackRemote:FireClient(player, {
		kind = "upgrade",
		upgrade = upgradeKey,
		level = level + 1,
		cost = cost,
	})
	sendState(player)
end

-- ---------------------------------------------------------------------------
-- Spieler-Ereignisse
-- ---------------------------------------------------------------------------

local function onCharacterAdded(player, character)
	local humanoid = character:WaitForChild("Humanoid", 8)
	if humanoid then
		local data = playerData[player]
		if data then
			humanoid.WalkSpeed = GameConfig.getWalkSpeed(data.speedLevel)
		end
	end
	task.wait(0.6)
	sendState(player)
end

local function onPlayerAdded(player)
	local data = loadData(player)
	playerData[player] = data

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)

	if player.Character then
		applyWalkSpeed(player)
	end

	task.delay(1, function()
		sendState(player)
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	local data = playerData[player]
	if data then
		saveData(player, data)
	end
	playerData[player] = nil
	sellCooldown[player] = nil
	emptyCooldown[player] = nil
	buyCooldown[player] = nil
	lastFullFeedback[player] = nil
end)

requestStateRemote.OnServerEvent:Connect(function(player)
	sendState(player)
end)

buyUpgradeRemote.OnServerEvent:Connect(function(player, upgradeKey)
	local success, err = pcall(buyUpgrade, player, upgradeKey)
	if not success then
		warn("[HatchAnEgg] Upgrade-Fehler: " .. tostring(err))
	end
end)

-- ---------------------------------------------------------------------------
-- Start: Welt bauen, Eier spawnen, Autosave
-- ---------------------------------------------------------------------------

initDataStore()

buildLighting()
buildGround()
buildSpawn()
buildSellStation()
buildUpgradePads()
buildGenerators()
buildDecorations()
buildBarriers()

if sellPad then
	sellPad.Touched:Connect(function(hit)
		local player = playerFromHit(hit)
		if player then
			local success, err = pcall(sellEggs, player)
			if not success then
				warn("[HatchAnEgg] Verkauf-Fehler: " .. tostring(err))
			end
		end
	end)
end

refillGenerators()
task.spawn(function()
	while true do
		task.wait(EGG_SPAWN_INTERVAL)
		local success, err = pcall(refillGenerators)
		if not success then
			warn("[HatchAnEgg] Generator-Fehler: " .. tostring(err))
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(AUTOSAVE_INTERVAL)
		if dataStore then
			for player, data in pairs(playerData) do
				if player.Parent then
					saveData(player, data)
				end
			end
		end
	end
end)

game:BindToClose(function()
	if not dataStore then
		return
	end
	for player, data in pairs(playerData) do
		saveData(player, data)
	end
	task.wait(2)
end)

print("[HatchAnEgg] Server gestartet. DataStore aktiv: " .. tostring(dataStoreOk))
