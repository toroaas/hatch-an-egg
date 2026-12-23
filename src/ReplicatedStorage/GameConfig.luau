-- GameConfig (ModuleScript in ReplicatedStorage)
-- Gemeinsame Werte fuer Server und Client: Seltenheiten, Upgrades und Formeln.

local GameConfig = {}

GameConfig.GameTitle = "Hatch an Egg: Ei-Sammel-Simulator"

-- Seltenheiten, sortiert von haeufig bis selten.
GameConfig.RarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }

GameConfig.Rarities = {
	Common = {
		tier = 1,
		shortName = "Gewöhnlich",
		eggName = "Gewöhnliches Ei",
		color = Color3.fromRGB(250, 250, 250),
		value = 5,
		weight = 62,
		neon = false,
	},
	Uncommon = {
		tier = 2,
		shortName = "Selten",
		eggName = "Seltenes Ei",
		color = Color3.fromRGB(105, 225, 120),
		value = 14,
		weight = 25,
		neon = false,
	},
	Rare = {
		tier = 3,
		shortName = "Edel",
		eggName = "Edles Ei",
		color = Color3.fromRGB(90, 165, 255),
		value = 40,
		weight = 10,
		neon = false,
	},
	Epic = {
		tier = 4,
		shortName = "Episch",
		eggName = "Episches Ei",
		color = Color3.fromRGB(195, 110, 255),
		value = 120,
		weight = 2.6,
		neon = true,
	},
	Legendary = {
		tier = 5,
		shortName = "Legendär",
		eggName = "Legendäres Ei",
		color = Color3.fromRGB(255, 195, 50),
		value = 400,
		weight = 0.4,
		neon = true,
	},
}

-- Upgrades: Schluessel = Datenfeld ohne "Level" (z. B. speedLevel).
GameConfig.UpgradeOrder = { "speed", "capacity", "luck", "value" }

GameConfig.Upgrades = {
	speed = {
		name = "Turbo-Schuhe",
		description = "Tempo +3 pro Stufe",
		shortDescription = "+3 Tempo",
		baseCost = 40,
		growth = 1.55,
		maxLevel = 10,
	},
	capacity = {
		name = "Großer Rucksack",
		description = "Plätze +4 pro Stufe",
		shortDescription = "+4 Plätze",
		baseCost = 35,
		growth = 1.5,
		maxLevel = 10,
	},
	luck = {
		name = "Glücks-Ei",
		description = "Bessere Eier pro Stufe",
		shortDescription = "Bessere Eier",
		baseCost = 60,
		growth = 1.6,
		maxLevel = 10,
	},
	value = {
		name = "Goldene Hände",
		description = "Coins +35 % pro Stufe",
		shortDescription = "+35 % Coins",
		baseCost = 50,
		growth = 1.6,
		maxLevel = 10,
	},
}

GameConfig.BaseWalkSpeed = 16
GameConfig.WalkSpeedPerLevel = 3
GameConfig.BaseCapacity = 10
GameConfig.CapacityPerLevel = 4
GameConfig.ValuePerLevel = 0.35

-- Kosten fuer die naechste Stufe. nil bedeutet: Maximalstufe erreicht.
function GameConfig.getUpgradeCost(key, currentLevel)
	local upgrade = GameConfig.Upgrades[key]
	if not upgrade then
		return nil
	end
	if currentLevel >= upgrade.maxLevel then
		return nil
	end
	return math.floor(upgrade.baseCost * (upgrade.growth ^ (currentLevel - 1)) + 0.5)
end

function GameConfig.getWalkSpeed(level)
	return GameConfig.BaseWalkSpeed + GameConfig.WalkSpeedPerLevel * (level - 1)
end

function GameConfig.getCapacity(level)
	return GameConfig.BaseCapacity + GameConfig.CapacityPerLevel * (level - 1)
end

function GameConfig.getValueMultiplier(level)
	return 1 + GameConfig.ValuePerLevel * (level - 1)
end

-- Wuerfelt eine Seltenheit.
-- luckLevel verbessert die Chancen auf seltene Eier.
-- premium gibt einen zusaetzlichen Bonus (Gold-Generator).
function GameConfig.rollRarity(luckLevel, premium)
	luckLevel = math.max(1, luckLevel or 1)
	local weights = {}
	local total = 0

	for _, key in ipairs(GameConfig.RarityOrder) do
		local rarity = GameConfig.Rarities[key]
		local weight = rarity.weight
		if rarity.tier == 1 then
			weight *= math.max(0.3, 1 - 0.07 * (luckLevel - 1))
		else
			weight *= 1 + 0.25 * (luckLevel - 1) * (rarity.tier - 1)
		end
		if premium and rarity.tier > 1 then
			weight *= 1.8
		end
		weights[key] = weight
		total += weight
	end

	local roll = math.random() * total
	local accumulated = 0
	for _, key in ipairs(GameConfig.RarityOrder) do
		accumulated += weights[key]
		if roll <= accumulated then
			return key
		end
	end
	return "Common"
end

-- Zahl mit Punkt als Tausendertrenner, z. B. 12345 -> "12.345".
function GameConfig.formatNumber(amount)
	local negative = amount < 0
	local text = tostring(math.abs(math.floor(amount + 0.5)))
	local result = ""
	while #text > 3 do
		result = "." .. string.sub(text, -3) .. result
		text = string.sub(text, 1, -4)
	end
	result = text .. result
	if negative then
		result = "-" .. result
	end
	return result
end

return GameConfig
