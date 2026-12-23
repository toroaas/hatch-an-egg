-- GameClient (LocalScript in StarterPlayer/StarterPlayerScripts)
-- Baut die GUI (Coins, Kapazitaet, Upgrades), zeigt Feedback-Popups und spielt Soundeffekte.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local sendStateRemote = remotes:WaitForChild("SendState")
local requestStateRemote = remotes:WaitForChild("RequestState")
local buyUpgradeRemote = remotes:WaitForChild("BuyUpgrade")
local feedbackRemote = remotes:WaitForChild("Feedback")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ---------------------------------------------------------------------------
-- Farben und Soundeffekte
-- ---------------------------------------------------------------------------

local COLOR_GOLD = Color3.fromRGB(255, 208, 80)
local COLOR_PANEL = Color3.fromRGB(34, 25, 62)
local COLOR_TEXT = Color3.fromRGB(255, 255, 255)
local COLOR_SOFT_TEXT = Color3.fromRGB(205, 210, 240)
local COLOR_BUTTON_AFFORDABLE = Color3.fromRGB(46, 160, 92)
local COLOR_BUTTON_LOCKED = Color3.fromRGB(92, 92, 118)
local COLOR_BUTTON_MAX = Color3.fromRGB(196, 144, 32)

-- Eingebaute Roblox-Sounds (rbxasset), damit keine eigenen Audio-Assets noetig sind.
local SOUND_IDS = {
	pickup = "rbxasset://sounds/electronicpingshort.wav",
	sell = "rbxasset://sounds/action_fetch.mp3",
	upgrade = "rbxasset://sounds/switch3.wav",
	denied = "rbxasset://sounds/impact_generic.mp3",
	click = "rbxasset://sounds/clickfast.wav",
}

local function playSound(name, volume, speed)
	local soundId = SOUND_IDS[name]
	if not soundId then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume or 0.5
	sound.PlaybackSpeed = speed or 1
	sound.Parent = SoundService
	SoundService:PlayLocalSound(sound)
	task.delay(5, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

-- ---------------------------------------------------------------------------
-- GUI-Hilfsfunktionen
-- ---------------------------------------------------------------------------

local function new(className, props, parent)
	local instance = Instance.new(className)
	for key, value in pairs(props) do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function addCorner(parent, radius)
	return new("UICorner", { CornerRadius = UDim.new(0, radius or 12) }, parent)
end

local function addStroke(parent, color, thickness, transparency)
	return new("UIStroke", {
		Color = color or COLOR_GOLD,
		Thickness = thickness or 2,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

-- ---------------------------------------------------------------------------
-- GUI aufbauen
-- ---------------------------------------------------------------------------

local screenGui = new("ScreenGui", {
	Name = "HatchAnEggGui",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

-- Statuspanel oben links: Coins, Eier, Tipp
local statusPanel = new("Frame", {
	Name = "StatusPanel",
	Position = UDim2.fromOffset(16, 16),
	Size = UDim2.fromOffset(360, 132),
	BackgroundColor3 = COLOR_PANEL,
	BackgroundTransparency = 0.12,
	BorderSizePixel = 0,
}, screenGui)
addCorner(statusPanel, 18)
addStroke(statusPanel, COLOR_GOLD, 2.5)

local coinsLabel = new("TextLabel", {
	Name = "CoinsLabel",
	Position = UDim2.fromOffset(18, 8),
	Size = UDim2.new(1, -36, 0, 40),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "Coins: 0",
	TextColor3 = COLOR_GOLD,
	TextScaled = true,
	TextXAlignment = Enum.TextXAlignment.Left,
}, statusPanel)

local eggsLabel = new("TextLabel", {
	Name = "EggsLabel",
	Position = UDim2.fromOffset(18, 50),
	Size = UDim2.new(1, -36, 0, 26),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "Eier: 0 / 10",
	TextColor3 = COLOR_TEXT,
	TextScaled = true,
	TextXAlignment = Enum.TextXAlignment.Left,
}, statusPanel)

new("TextLabel", {
	Name = "HintLabel",
	Position = UDim2.fromOffset(18, 82),
	Size = UDim2.new(1, -36, 0, 40),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "Lauf ueber Eier, um sie aufzuheben. Lauf dann ueber die goldene Verkaufsstation, um Coins zu bekommen!",
	TextColor3 = COLOR_SOFT_TEXT,
	TextSize = 14,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
}, statusPanel)

local saveLabel = new("TextLabel", {
	Name = "SaveLabel",
	Position = UDim2.fromOffset(20, 156),
	Size = UDim2.fromOffset(430, 22),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "",
	TextColor3 = COLOR_SOFT_TEXT,
	TextSize = 14,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTransparency = 0.05,
}, screenGui)

-- Upgrade-Panel unten links
local upgradePanel = new("Frame", {
	Name = "UpgradePanel",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 16, 1, -16),
	Size = UDim2.fromOffset(360, 324),
	BackgroundColor3 = COLOR_PANEL,
	BackgroundTransparency = 0.12,
	BorderSizePixel = 0,
}, screenGui)
addCorner(upgradePanel, 18)
addStroke(upgradePanel, COLOR_GOLD, 2.5)

new("TextLabel", {
	Name = "UpgradeTitle",
	Position = UDim2.fromOffset(18, 8),
	Size = UDim2.new(1, -36, 0, 30),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "UPGRADES",
	TextColor3 = COLOR_GOLD,
	TextScaled = true,
	TextXAlignment = Enum.TextXAlignment.Left,
}, upgradePanel)

local upgradeButtons = {}

for index, key in ipairs(GameConfig.UpgradeOrder) do
	local upgrade = GameConfig.Upgrades[key]

	local button = new("TextButton", {
		Name = "Upgrade_" .. key,
		Position = UDim2.fromOffset(14, 46 + (index - 1) * 68),
		Size = UDim2.new(1, -28, 0, 60),
		BackgroundColor3 = COLOR_BUTTON_LOCKED,
		AutoButtonColor = true,
		BorderSizePixel = 0,
		Text = "",
	}, upgradePanel)
	addCorner(button, 12)
	addStroke(button, COLOR_TEXT, 1.5, 0.6)

	local nameLabel = new("TextLabel", {
		Name = "NameLabel",
		Position = UDim2.fromOffset(14, 6),
		Size = UDim2.fromOffset(196, 24),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = upgrade.name,
		TextColor3 = COLOR_TEXT,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, button)

	local infoLabel = new("TextLabel", {
		Name = "InfoLabel",
		Position = UDim2.fromOffset(14, 33),
		Size = UDim2.fromOffset(196, 20),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = "Stufe 1/" .. upgrade.maxLevel .. " · " .. upgrade.shortDescription,
		TextColor3 = COLOR_SOFT_TEXT,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, button)

	local costLabel = new("TextLabel", {
		Name = "CostLabel",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(124, 32),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		Text = "",
		TextColor3 = COLOR_GOLD,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, button)

	button.MouseButton1Click:Connect(function()
		buyUpgradeRemote:FireServer(key)
		playSound("click", 0.3, 1.15)
	end)

	upgradeButtons[key] = {
		button = button,
		infoLabel = infoLabel,
		costLabel = costLabel,
	}
end

-- Legende oben rechts: Wert pro Ei
local legendPanel = new("Frame", {
	Name = "LegendPanel",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 16),
	Size = UDim2.fromOffset(216, 184),
	BackgroundColor3 = COLOR_PANEL,
	BackgroundTransparency = 0.18,
	BorderSizePixel = 0,
}, screenGui)
addCorner(legendPanel, 16)
addStroke(legendPanel, COLOR_GOLD, 2)

new("TextLabel", {
	Name = "LegendTitle",
	Position = UDim2.fromOffset(14, 8),
	Size = UDim2.new(1, -28, 0, 24),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "EI-WERTE PRO EI",
	TextColor3 = COLOR_GOLD,
	TextScaled = true,
	TextXAlignment = Enum.TextXAlignment.Left,
}, legendPanel)

for index, key in ipairs(GameConfig.RarityOrder) do
	local rarity = GameConfig.Rarities[key]
	local rowY = 38 + (index - 1) * 27

	local dot = new("Frame", {
		Name = "Dot_" .. key,
		Position = UDim2.fromOffset(14, rowY + 5),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = rarity.color,
		BorderSizePixel = 0,
	}, legendPanel)
	addCorner(dot, 999)

	new("TextLabel", {
		Name = "Name_" .. key,
		Position = UDim2.fromOffset(36, rowY),
		Size = UDim2.fromOffset(100, 24),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = rarity.shortName,
		TextColor3 = rarity.color,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, legendPanel)

	new("TextLabel", {
		Name = "Value_" .. key,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, rowY),
		Size = UDim2.fromOffset(64, 24),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = GameConfig.formatNumber(rarity.value) .. " C.",
		TextColor3 = COLOR_TEXT,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, legendPanel)
end

-- Popup-Text in der Bildschirmmitte
local popupLabel = new("TextLabel", {
	Name = "Popup",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 190),
	Size = UDim2.new(0.8, 0, 0, 54),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "",
	TextColor3 = COLOR_TEXT,
	TextScaled = true,
	TextStrokeColor3 = Color3.fromRGB(20, 12, 40),
	TextStrokeTransparency = 0.2,
	TextTransparency = 1,
}, screenGui)

local popupTween = nil

local function showPopup(text, color)
	popupLabel.Text = text
	popupLabel.TextColor3 = color or COLOR_TEXT
	popupLabel.TextTransparency = 0
	popupLabel.Position = UDim2.new(0.5, 0, 0, 190)
	if popupTween then
		popupTween:Cancel()
	end
	local tween = TweenService:Create(popupLabel, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0, 120),
		TextTransparency = 1,
	})
	popupTween = tween
	tween:Play()
end

-- ---------------------------------------------------------------------------
-- Zustand aktualisieren
-- ---------------------------------------------------------------------------

local function updateGui(state)
	coinsLabel.Text = "Coins: " .. GameConfig.formatNumber(state.coins)
	eggsLabel.Text = "Eier: " .. state.carried .. " / " .. state.capacity

	for _, key in ipairs(GameConfig.UpgradeOrder) do
		local ui = upgradeButtons[key]
		local level = state.levels[key] or 1
		local cost = state.costs[key]
		local upgrade = GameConfig.Upgrades[key]

		ui.infoLabel.Text = "Stufe " .. level .. "/" .. upgrade.maxLevel .. " · " .. upgrade.shortDescription
		if cost == nil then
			ui.costLabel.Text = "MAX"
			ui.costLabel.TextColor3 = COLOR_GOLD
			ui.button.BackgroundColor3 = COLOR_BUTTON_MAX
		else
			ui.costLabel.Text = GameConfig.formatNumber(cost) .. " Coins"
			ui.costLabel.TextColor3 = COLOR_GOLD
			if state.coins >= cost then
				ui.button.BackgroundColor3 = COLOR_BUTTON_AFFORDABLE
			else
				ui.button.BackgroundColor3 = COLOR_BUTTON_LOCKED
			end
		end
	end

	if state.dataStoreOk then
		saveLabel.Text = "Fortschritt wird gespeichert"
		saveLabel.TextColor3 = Color3.fromRGB(170, 255, 190)
	else
		saveLabel.Text = "Speichern nicht verfuegbar – Fortschritt gilt nur fuer diese Sitzung"
		saveLabel.TextColor3 = Color3.fromRGB(255, 190, 120)
	end
end

sendStateRemote.OnClientEvent:Connect(function(state)
	if type(state) == "table" then
		updateGui(state)
	end
end)

-- ---------------------------------------------------------------------------
-- Feedback vom Server: Popups und Sounds
-- ---------------------------------------------------------------------------

feedbackRemote.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then
		return
	end
	local kind = payload.kind

	if kind == "pickup" then
		local rarity = GameConfig.Rarities[payload.rarity]
		if rarity then
			showPopup("+1 " .. rarity.eggName, rarity.color)
		end
		playSound("pickup", 0.45, 1.2 + math.random() * 0.4)
	elseif kind == "sell" then
		local text = "+" .. GameConfig.formatNumber(payload.total or 0) .. " Coins"
		if (payload.count or 0) > 0 then
			text ..= "  (" .. payload.count .. " Eier verkauft)"
		end
		showPopup(text, COLOR_GOLD)
		playSound("sell", 0.6, 1)
		task.delay(0.12, function()
			playSound("pickup", 0.35, 1.5)
		end)
	elseif kind == "full" then
		showPopup("Rucksack voll! Verkaufe deine Eier an der goldenen Station.", Color3.fromRGB(255, 170, 90))
		playSound("denied", 0.45, 0.9)
	elseif kind == "empty" then
		showPopup("Du hast keine Eier dabei.", COLOR_SOFT_TEXT)
		playSound("click", 0.3, 0.7)
	elseif kind == "upgrade" then
		local upgrade = GameConfig.Upgrades[payload.upgrade]
		local upgradeName = upgrade and upgrade.name or "Upgrade"
		showPopup(upgradeName .. " ist jetzt Stufe " .. tostring(payload.level) .. "!", Color3.fromRGB(140, 255, 170))
		playSound("upgrade", 0.6, 1.15)
	elseif kind == "denied" then
		showPopup(
			"Zu wenig Coins! Du brauchst " .. GameConfig.formatNumber(payload.cost or 0) .. " Coins.",
			Color3.fromRGB(255, 130, 130)
		)
		playSound("denied", 0.45, 0.9)
	elseif kind == "max" then
		local upgrade = GameConfig.Upgrades[payload.upgrade]
		local upgradeName = upgrade and upgrade.name or "Dieses Upgrade"
		showPopup(upgradeName .. " ist schon auf der Maximalstufe!", COLOR_GOLD)
		playSound("click", 0.35, 0.8)
	end
end)

-- Ersten Spielstand anfragen (der Server sendet ihn ausserdem bei Aenderungen).
requestStateRemote:FireServer()
