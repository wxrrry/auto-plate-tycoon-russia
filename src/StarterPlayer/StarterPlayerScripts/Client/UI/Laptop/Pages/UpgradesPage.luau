--!strict
--[[
	UpgradesPage: Merged "Прокачка и авто" page in ГСК-Тюнинг style.
	Features a blueprint-grid 3-track upgrade tree branching from "БОКС"
	(ПРЕСС, АВТОЛИНИЯ, СКУПЩИК) derived from UpgradeConfig & EconomyConfig,
	selected node inspector ("Сейчас -> После"), and the Automation Console
	(AutoRoll / AutoSell toggles + rarity checkboxes with Rare (с Ур. 2) lock
	and Epic/Legendary protection). Hides mutating controls when > 22 studs.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local TypesFolder = Shared:WaitForChild("Types")

local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local LevelConfig = require(ConfigFolder:WaitForChild("LevelConfig") :: ModuleScript)
local ShopConfig = require(ConfigFolder:WaitForChild("ShopConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)

local Theme = require(script.Parent.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local LaptopWindow = require(script.Parent.Parent:WaitForChild("LaptopWindow") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent.Parent:WaitForChild("Components")
local UiIcons = require(ComponentsFolder:WaitForChild("UiIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type UpgradeKind = GameTypes.UpgradeKind

export type UpgradesCallbacks = {
	onPurchaseUpgrade: (upgradeId: UpgradeKind) -> (),
	onToggleAutoRoll: (nextEnabled: boolean) -> (),
	onToggleAutoSell: (nextEnabled: boolean) -> (),
	onUpdateAutoSellRarities: (raritiesMap: { [string]: boolean }) -> (),
	onUseShopItem: ((itemId: string) -> ())?,
}

type TrackMeta = {
	id: UpgradeKind,
	shortName: string,
	iconKey: string,
	accent: Color3,
	startLevel: number,
	maxLevel: number,
	getNodeLabel: (lvl: number) -> string,
}

type NodeButtonRefs = {
	upgradeId: UpgradeKind,
	level: number,
	button: TextButton,
	stroke: UIStroke,
	titleLabel: TextLabel,
	subLabel: TextLabel,
	selectRing: UIStroke?,
}

type RarityRowRefs = {
	rarityId: string,
	statusLabel: TextLabel,
	toggleButton: UiWidgets.ButtonHandle,
	lockBadge: Frame,
	lockBadgeLabel: TextLabel,
	readOnlyBadge: Frame,
	readOnlyLabel: TextLabel,
}

type GarageCardRefs = {
	upgradeId: UpgradeKind,
	card: Frame,
	stroke: UIStroke,
	badge: Frame,
	badgeLabel: TextLabel,
	effectLabel: TextLabel,
	priceLabel: TextLabel,
	buyButton: UiWidgets.ButtonHandle,
}

local TRACKS: { TrackMeta } = {
	{
		id = "multiRoll",
		shortName = "ПРЕСС",
		iconKey = "icon_roll_press",
		accent = Theme.Colors.Info,
		startLevel = 2,
		maxLevel = EconomyConfig.MAX_MULTI_ROLL_LEVEL,
		getNodeLabel = function(lvl: number): string
			return `×{lvl}`
		end,
	},
	{
		id = "autoRoll",
		shortName = "АВТОЛИНИЯ",
		iconKey = "icon_auto_turbo",
		accent = Theme.Colors.Success,
		startLevel = 1,
		maxLevel = EconomyConfig.MAX_AUTO_ROLL_LEVEL,
		getNodeLabel = function(lvl: number): string
			if lvl == 1 then
				return "Откр."
			end
			local spec = EconomyConfig.AUTO_ROLL_LEVELS[lvl]
			local sec = if spec and spec.intervalSeconds then spec.intervalSeconds else 4.0
			return string.format("%.1fс", sec)
		end,
	},
	{
		id = "autoSell",
		shortName = "СКУПЩИК",
		iconKey = "icon_autosell_tag",
		accent = Theme.Colors.AccentAmber,
		startLevel = 1,
		maxLevel = EconomyConfig.MAX_AUTO_SELL_LEVEL,
		getNodeLabel = function(lvl: number): string
			if lvl == 1 then
				return "Откр."
			elseif lvl == 2 then
				return "+10% · Rare"
			end
			return "+20%"
		end,
	},
}

local UpgradesPage = {}

local mounted = false
local callbacks: UpgradesCallbacks? = nil
local cachedSnapshot: ProfileSnapshot? = nil
local cachedAutoRollActive = false
local cachedAutoSellEnabled = false
local cachedAutoSellRarities: { [string]: boolean } = {}
local cachedBusy = false
local cachedNearComputer = true
local cachedGarageNumber: string? = nil

local selectedTrack: UpgradeKind = "multiRoll"
local selectedNodeLevel = 2

local nodeRefs: { NodeButtonRefs } = {}

-- Selected Node Inspector UI
local inspTrackTitle: TextLabel? = nil
local inspStateBadge: Frame? = nil
local inspStateLabel: TextLabel? = nil
local inspCompareLabel: TextLabel? = nil
local inspPriceLabel: TextLabel? = nil
local inspBuyBtn: UiWidgets.ButtonHandle? = nil
local inspFarNote: TextLabel? = nil

-- Automation Console UI
local arStatusBadge: Frame? = nil
local arStatusText: TextLabel? = nil
local arToggleBtn: UiWidgets.ButtonHandle? = nil
local arFarBadge: Frame? = nil
local arFarLabel: TextLabel? = nil

local asStatusBadge: Frame? = nil
local asStatusText: TextLabel? = nil
local asToggleBtn: UiWidgets.ButtonHandle? = nil
local asFarBadge: Frame? = nil
local asFarLabel: TextLabel? = nil

local rarityRows: { RarityRowRefs } = {}
local garageCardRefs: { GarageCardRefs } = {}

-- Level & Perks UI
local levelTitleLabel: TextLabel? = nil
local levelXpLabel: TextLabel? = nil
local setLevelProgress: ((number) -> ())? = nil
local levelPerksLabel: TextLabel? = nil
local levelNextMilestoneLabel: TextLabel? = nil

-- Tea Shop Inventory & Active Buffs UI
local shopActiveBuffsLabel: TextLabel? = nil
local shopInvEmptyLabel: TextLabel? = nil
local shopInvGrid: Frame? = nil
local lastShopInvKey = ""
local isUpgradesVisible = false

local function getTrackMeta(id: UpgradeKind): TrackMeta
	for _, t in TRACKS do
		if t.id == id then
			return t
		end
	end
	return TRACKS[1]
end

local function formatRemainingMMSS(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

local function formatLevelBonusesSummary(level: number): string
	local bonuses = LevelConfig.getBonusesForLevel(level)
	local parts: { string } = {}
	if bonuses.sellBonus > 0 then
		table.insert(parts, `+{math.round(bonuses.sellBonus * 100)}% продажа`)
	end
	if bonuses.luckBonus > 0 then
		table.insert(parts, string.format("+%.1f%% удача", bonuses.luckBonus * 100))
	end
	if bonuses.rollDiscount > 0 then
		table.insert(parts, `-{math.round(bonuses.rollDiscount * 100)}% цена крутки`)
	end
	if bonuses.wallIncomeBonus > 0 then
		table.insert(parts, `+{math.round(bonuses.wallIncomeBonus * 100)}% стена`)
	end
	if #parts == 0 then
		return "Постоянные бонусы: откроются на 5 уровне"
	end
	return `Постоянные бонусы: {table.concat(parts, " · ")}`
end

local function refreshShopActiveBuffsText(snapshot: ProfileSnapshot)
	if not shopActiveBuffsLabel then
		return
	end
	local now = os.time()
	local parts: { string } = {}
	if snapshot.activeShopBuffs then
		for _, buff in snapshot.activeShopBuffs do
			local rem = math.max(0, (buff.expiresAt or 0) - now)
			if rem > 0 then
				table.insert(parts, `{ShopConfig.describeEffect(buff.effectKind, buff.value)} ({formatRemainingMMSS(rem)})`)
			end
		end
	end
	if #parts == 0 then
		shopActiveBuffsLabel.Text = "Активные баффы лавки: нет (можно активировать из инвентаря ниже)"
		shopActiveBuffsLabel.TextColor3 = Theme.Colors.TextMuted
	else
		shopActiveBuffsLabel.Text = `Активны: {table.concat(parts, " · ")}`
		shopActiveBuffsLabel.TextColor3 = Theme.Colors.Success
	end
end

local function rebuildShopInventoryGrid(snapshot: ProfileSnapshot, isBusy: boolean)
	if not shopInvGrid or not shopInvEmptyLabel then
		return
	end

	local invMap = snapshot.shopInventory or {}
	local ownedItems: { { id: string, count: number, spec: ShopConfig.ShopItemSpec } } = {}
	for _, itemId in ShopConfig.ITEM_ORDER do
		local count = invMap[itemId] or 0
		if count > 0 then
			local spec = ShopConfig.getItem(itemId)
			if spec then
				table.insert(ownedItems, {
					id = itemId,
					count = count,
					spec = spec,
				})
			end
		end
	end

	local keyParts = { tostring(isBusy) }
	for _, entry in ownedItems do
		table.insert(keyParts, `{entry.id}:{entry.count}`)
	end
	local cacheKey = table.concat(keyParts, "|")
	if cacheKey == lastShopInvKey then
		return
	end
	lastShopInvKey = cacheKey

	for _, child in shopInvGrid:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	if #ownedItems == 0 then
		shopInvEmptyLabel.Visible = true
		shopInvGrid.Visible = false
		return
	end

	shopInvEmptyLabel.Visible = false
	shopInvGrid.Visible = true

	for idx, entry in ownedItems do
		local spec = entry.spec
		local itemId = entry.id

		local card = Instance.new("Frame")
		card.Name = `ShopInvCard_{itemId}`
		card.BackgroundColor3 = Theme.Colors.SurfaceElevated
		card.BorderSizePixel = 0
		card.LayoutOrder = idx
		Theme.addCorner(card, Theme.Radii.Small)
		Theme.addStroke(card, spec.accentColor, 1.2, 0.25)
		Theme.addPadding(card, 8, 10)
		card.Parent = shopInvGrid

		local qtyBadge = Instance.new("TextLabel")
		qtyBadge.Name = "QuantityLabel"
		qtyBadge.BackgroundTransparency = 1
		qtyBadge.AnchorPoint = Vector2.new(1, 0)
		qtyBadge.Position = UDim2.fromScale(1, 0)
		qtyBadge.Size = UDim2.fromOffset(48, 18)
		qtyBadge.Text = `x{entry.count}`
		qtyBadge.TextColor3 = Theme.Colors.AccentAmber
		qtyBadge.Font = Theme.Fonts.Bold
		qtyBadge.TextSize = 12
		qtyBadge.TextXAlignment = Enum.TextXAlignment.Right
		qtyBadge.Parent = card

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Name = "ItemTitle"
		titleLbl.BackgroundTransparency = 1
		titleLbl.Position = UDim2.fromOffset(0, 0)
		titleLbl.Size = UDim2.new(1, -52, 0, 18)
		titleLbl.Text = spec.title
		titleLbl.TextColor3 = Theme.Colors.TextPrimary
		titleLbl.Font = Theme.Fonts.Bold
		titleLbl.TextSize = 12
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
		titleLbl.Parent = card

		local effectSummary = spec.subtitle
		if spec.kind == "Buff" and spec.effectKind and typeof(spec.value) == "number" and spec.durationSeconds then
			local mins = math.max(1, math.floor(spec.durationSeconds / 60))
			effectSummary = `{ShopConfig.describeEffect(spec.effectKind, spec.value)} · {mins} мин`
		end

		local descLbl = Instance.new("TextLabel")
		descLbl.Name = "ItemDesc"
		descLbl.BackgroundTransparency = 1
		descLbl.Position = UDim2.fromOffset(0, 20)
		descLbl.Size = UDim2.new(1, 0, 0, 22)
		descLbl.Text = effectSummary
		descLbl.TextColor3 = Theme.Colors.TextSecondary
		descLbl.Font = Theme.Fonts.Regular
		descLbl.TextSize = 11
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.TextTruncate = Enum.TextTruncate.AtEnd
		descLbl.Parent = card

		local actionText = if spec.kind == "Ticket" then "Открыть" else "Активировать"
		local useBtn = UiWidgets.createButton({
			name = `ActivateShopItem_{itemId}`,
			text = if isBusy then "..." else actionText,
			size = UDim2.new(1, 0, 0, 34),
			bgColor = if isBusy then Theme.Colors.SurfaceMuted else spec.accentColor,
			textColor = if isBusy then Theme.Colors.TextMuted else Theme.readableTextColor(spec.accentColor, Theme.Colors.TextDark),
			borderColor = if isBusy then Theme.Colors.Border else spec.accentColor,
			textSize = 11,
		})
		useBtn.setEnabled(not isBusy)
		useBtn.button.AnchorPoint = Vector2.new(0, 1)
		useBtn.button.Position = UDim2.new(0, 0, 1, 0)
		useBtn.button.Activated:Connect(function()
			if callbacks and callbacks.onUseShopItem and not cachedBusy then
				callbacks.onUseShopItem(itemId)
			end
		end)
		useBtn.button.Parent = card
	end
end

local function refreshInspectorAndTree()
	local snapshot = cachedSnapshot
	if not snapshot then
		return
	end

	-- Update every tree node visual state (Куплено / Доступно / Мало ₽ / Закрыто)
	for _, node in nodeRefs do
		local status = UpgradeConfig.getStatusForProfile(snapshot :: any, node.upgradeId)
		local meta = getTrackMeta(node.upgradeId)
		local cost = EconomyConfig.getUpgradeCost(node.upgradeId, node.level) or 0
		local isSelected = (node.upgradeId == selectedTrack and node.level == selectedNodeLevel)

		local currentLevel = if status then status.currentLevel else 0
		local isUnlocked = if status then status.isUnlocked else false

		local bgColor = Theme.Colors.LockedBg
		local borderColor = Theme.Colors.Border
		local titleColor = Theme.Colors.Locked
		local subText = "Закрыто"
		local subColor = Theme.Colors.Locked

		if node.level <= currentLevel then
			bgColor = Theme.Colors.SuccessBg
			borderColor = Theme.Colors.Success
			titleColor = Theme.Colors.TextPrimary
			subText = "Куплено"
			subColor = Theme.Colors.Success
		elseif node.level == currentLevel + 1 and isUnlocked then
			if snapshot.balance >= cost then
				bgColor = Theme.Colors.InfoBg
				borderColor = meta.accent
				titleColor = Theme.Colors.TextPrimary
				subText = "Доступно"
				subColor = Theme.Colors.Success
			else
				bgColor = Theme.Colors.DangerBg
				borderColor = Theme.Colors.Danger
				titleColor = Theme.Colors.TextPrimary
				subText = "Мало ₽"
				subColor = Theme.Colors.Danger
			end
		else
			bgColor = Theme.Colors.LockedBg
			borderColor = Theme.Colors.Border
			titleColor = Theme.Colors.Locked
			subText = "Закрыто"
			subColor = Theme.Colors.TextMuted
		end

		node.button.BackgroundColor3 = bgColor
		node.stroke.Color = if isSelected then Theme.Colors.AccentAmber else borderColor
		node.stroke.Thickness = if isSelected then 2.5 else 1.2
		node.stroke.Transparency = if isSelected then 0 else 0.15
		node.titleLabel.TextColor3 = titleColor
		node.subLabel.Text = subText
		node.subLabel.TextColor3 = subColor
	end

	-- Update Selected Node Inspector
	if not inspTrackTitle or not inspStateBadge or not inspStateLabel or not inspCompareLabel or not inspPriceLabel or not inspBuyBtn or not inspFarNote then
		return
	end

	local meta = getTrackMeta(selectedTrack)
	local def = UpgradeConfig.DEFINITIONS[selectedTrack]
	local status = UpgradeConfig.getStatusForProfile(snapshot :: any, selectedTrack)
	local currentLevel = if status then status.currentLevel else def.minLevel
	local isUnlocked = if status then status.isUnlocked else false
	local nodeCost = EconomyConfig.getUpgradeCost(selectedTrack, selectedNodeLevel) or 0

	inspTrackTitle.Text = `{meta.shortName} · {def.title} (Ур. {selectedNodeLevel} / {def.maxLevel})`

	local stateName = "Закрыто"
	local stateBg = Theme.Colors.LockedBg
	local stateFg = Theme.Colors.Locked
	local canPurchase = false

	if selectedNodeLevel <= currentLevel then
		stateName = "Куплено"
		stateBg = Theme.Colors.SuccessBg
		stateFg = Theme.Colors.Success
	elseif selectedNodeLevel == currentLevel + 1 and isUnlocked then
		if snapshot.balance >= nodeCost then
			stateName = "Доступно"
			stateBg = Theme.Colors.InfoBg
			stateFg = Theme.Colors.Success
			canPurchase = true
		else
			stateName = "Мало ₽"
			stateBg = Theme.Colors.DangerBg
			stateFg = Theme.Colors.Danger
		end
	end

	inspStateBadge.BackgroundColor3 = stateBg
	inspStateLabel.Text = stateName
	inspStateLabel.TextColor3 = stateFg

	local nowText = def.describeLevel(currentLevel)
	local targetText = def.describeLevel(selectedNodeLevel)
	inspCompareLabel.Text = `{nowText} -> {targetText}`

	if selectedNodeLevel <= currentLevel then
		inspPriceLabel.Text = "Куплено!"
		inspPriceLabel.TextColor3 = Theme.Colors.Success
	else
		inspPriceLabel.Text = `{Theme.formatCurrency(nodeCost)}`
		inspPriceLabel.TextColor3 = if snapshot.balance >= nodeCost then Theme.Colors.AccentAmber else Theme.Colors.Danger
	end

	-- Hide mutating button when > 22 studs (LaptopWindow displays FarActionBar)
	inspBuyBtn.button.Visible = cachedNearComputer
	inspFarNote.Visible = not cachedNearComputer

	if not cachedNearComputer then
		inspFarNote.Text = "К ПК!"
	elseif cachedBusy then
		inspBuyBtn.setStyle("...", Theme.Colors.SurfaceElevated, Theme.Colors.TextMuted, Theme.Colors.Border, false)
	elseif selectedNodeLevel <= currentLevel then
		inspBuyBtn.setStyle("Куплено", Theme.Colors.SuccessBg, Theme.Colors.Success, Theme.Colors.Success, false)
	elseif selectedNodeLevel > currentLevel + 1 or not isUnlocked then
		inspBuyBtn.setStyle(
			`Ур. {currentLevel + 1}`,
			Theme.Colors.LockedBg,
			Theme.Colors.Locked,
			Theme.Colors.Border,
			false
		)
	elseif canPurchase then
		inspBuyBtn.setStyle(
			`Купить · {Theme.formatCurrency(nodeCost)}`,
			Theme.Colors.Success,
			Theme.Colors.TextDark,
			Theme.darkenColor(Theme.Colors.Success, 0.25),
			true
		)
	else
		inspBuyBtn.setStyle(
			`{Theme.formatCurrency(nodeCost)}`,
			Theme.Colors.DangerBg,
			Theme.Colors.Danger,
			Theme.Colors.Danger,
			false
		)
	end
end

--- Mounts the merged "Прокачка и авто" UI inside `parentScroll`.
function UpgradesPage.mount(parentScroll: ScrollingFrame, cb: UpgradesCallbacks)
	if mounted then
		return
	end
	mounted = true
	callbacks = cb

	-- 0. Level & Permanent Milestone Perks Card
	local lvlCard, lvlBody = UiWidgets.createSectionCard(
		"LevelProgressionCard",
		"Уровень и постоянные перки",
		0,
		nil,
		"Trophy",
		Theme.Colors.AccentAmber
	)
	lvlCard.Parent = parentScroll

	local lvlTopRow = Instance.new("Frame")
	lvlTopRow.BackgroundTransparency = 1
	lvlTopRow.Size = UDim2.new(1, 0, 0, 22)
	lvlTopRow.LayoutOrder = 1
	lvlTopRow.Parent = lvlBody

	local lTitle = Instance.new("TextLabel")
	lTitle.BackgroundTransparency = 1
	lTitle.Size = UDim2.new(0.5, 0, 1, 0)
	lTitle.Text = "Уровень 1"
	lTitle.TextColor3 = Theme.Colors.AccentAmber
	lTitle.Font = Theme.Fonts.Bold
	lTitle.TextSize = 15
	lTitle.TextXAlignment = Enum.TextXAlignment.Left
	lTitle.Parent = lvlTopRow
	levelTitleLabel = lTitle

	local lXp = Instance.new("TextLabel")
	lXp.BackgroundTransparency = 1
	lXp.AnchorPoint = Vector2.new(1, 0)
	lXp.Position = UDim2.fromScale(1, 0)
	lXp.Size = UDim2.new(0.5, 0, 1, 0)
	lXp.Text = "XP: 0 / 120"
	lXp.TextColor3 = Theme.Colors.TextSecondary
	lXp.Font = Theme.Fonts.Mono
	lXp.TextSize = 13
	lXp.TextXAlignment = Enum.TextXAlignment.Right
	lXp.Parent = lvlTopRow
	levelXpLabel = lXp

	local lvlProgTrack, setLvlProg = UiWidgets.createProgressBar("UpgradesLevelBar", 8, Theme.Colors.PrimaryAccent)
	lvlProgTrack.LayoutOrder = 2
	lvlProgTrack.Parent = lvlBody
	setLevelProgress = setLvlProg

	local lPerks = Instance.new("TextLabel")
	lPerks.BackgroundTransparency = 1
	lPerks.AutomaticSize = Enum.AutomaticSize.Y
	lPerks.Size = UDim2.new(1, 0, 0, 18)
	lPerks.Text = "Постоянные бонусы: пока нет"
	lPerks.TextColor3 = Theme.Colors.Success
	lPerks.Font = Theme.Fonts.SemiBold
	lPerks.TextSize = 12
	lPerks.TextWrapped = true
	lPerks.TextXAlignment = Enum.TextXAlignment.Left
	lPerks.LayoutOrder = 3
	lPerks.Parent = lvlBody
	levelPerksLabel = lPerks

	local lNext = Instance.new("TextLabel")
	lNext.BackgroundTransparency = 1
	lNext.AutomaticSize = Enum.AutomaticSize.Y
	lNext.Size = UDim2.new(1, 0, 0, 16)
	lNext.Text = "Следующий перк: Ур. 5 — +2% к цене продажи"
	lNext.TextColor3 = Theme.Colors.TextMuted
	lNext.Font = Theme.Fonts.Regular
	lNext.TextSize = 11
	lNext.TextWrapped = true
	lNext.TextXAlignment = Enum.TextXAlignment.Left
	lNext.LayoutOrder = 4
	lNext.Parent = lvlBody
	levelNextMilestoneLabel = lNext

	-- 1. Blueprint Tree Card (layout-free outer container for Theme.addBlueprintGrid)
	local treeCard = Instance.new("Frame")
	treeCard.Name = "BlueprintTreeCard"
	treeCard.BackgroundColor3 = Theme.Colors.Surface
	treeCard.BorderSizePixel = 0
	treeCard.Size = UDim2.new(1, 0, 0, 0)
	treeCard.AutomaticSize = Enum.AutomaticSize.Y
	treeCard.ClipsDescendants = true
	treeCard.LayoutOrder = 1
	Theme.addCorner(treeCard, Theme.Radii.Large)
	Theme.addStroke(treeCard, Theme.Colors.BorderLight, 2, 0.15)
	Theme.addBlueprintGrid(treeCard)
	treeCard.Parent = parentScroll

	local treeInner = Instance.new("Frame")
	treeInner.Name = "TreeInner"
	treeInner.BackgroundTransparency = 1
	treeInner.Size = UDim2.new(1, 0, 0, 0)
	treeInner.AutomaticSize = Enum.AutomaticSize.Y
	treeInner.ZIndex = 2
	Theme.addPadding(treeInner, 12, 14)
	treeInner.Parent = treeCard

	local tiLayout = Instance.new("UIListLayout")
	tiLayout.FillDirection = Enum.FillDirection.Vertical
	tiLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tiLayout.Padding = UDim.new(0, 8)
	tiLayout.Parent = treeInner

	local treeTitle = Instance.new("TextLabel")
	treeTitle.Name = "TreeTitle"
	treeTitle.BackgroundTransparency = 1
	treeTitle.Size = UDim2.new(1, 0, 0, 22)
	treeTitle.Text = "Прокачка"
	treeTitle.TextColor3 = Theme.Colors.TextPrimary
	treeTitle.Font = Theme.Fonts.Bold
	treeTitle.TextSize = 16
	treeTitle.TextXAlignment = Enum.TextXAlignment.Left
	treeTitle.TextTruncate = Enum.TextTruncate.AtEnd
	treeTitle.LayoutOrder = 1
	treeTitle.Parent = treeInner

	local tracksScroll = Instance.new("ScrollingFrame")
	tracksScroll.Name = "TracksScroll"
	tracksScroll.BackgroundTransparency = 1
	tracksScroll.BorderSizePixel = 0
	tracksScroll.Size = UDim2.new(1, 0, 0, 218)
	tracksScroll.CanvasSize = UDim2.fromOffset(0, 0)
	tracksScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	tracksScroll.ScrollingDirection = Enum.ScrollingDirection.X
	tracksScroll.ScrollBarThickness = 4
	tracksScroll.ScrollBarImageColor3 = Theme.Colors.BorderLight
	tracksScroll.LayoutOrder = 2
	tracksScroll.Parent = treeInner

	local treeCanvas = Instance.new("Frame")
	treeCanvas.Name = "TreeCanvas"
	treeCanvas.BackgroundTransparency = 1
	treeCanvas.Size = UDim2.fromOffset(740, 210)
	treeCanvas.Parent = tracksScroll

	-- Root hub node "БОКС" on the left
	local rootHub = Instance.new("Frame")
	rootHub.Name = "RootBoxNode"
	rootHub.Position = UDim2.fromOffset(2, 66)
	rootHub.Size = UDim2.fromOffset(82, 64)
	rootHub.BackgroundColor3 = Theme.Colors.SurfaceElevated
	rootHub.BorderSizePixel = 0
	Theme.addCorner(rootHub, Theme.Radii.Medium)
	Theme.addStroke(rootHub, Theme.Colors.PrimaryAccent, 2, 0.1)
	rootHub.Parent = treeCanvas

	local rootIco = UiIcons.create("icon_garage_box", 36, Theme.Colors.PrimaryAccent)
	rootIco.AnchorPoint = Vector2.new(0.5, 0)
	rootIco.Position = UDim2.new(0.5, 0, 0, 4)
	rootIco.Parent = rootHub

	local rootLbl = Instance.new("TextLabel")
	rootLbl.BackgroundTransparency = 1
	rootLbl.AnchorPoint = Vector2.new(0.5, 1)
	rootLbl.Position = UDim2.new(0.5, 0, 1, -6)
	rootLbl.Size = UDim2.new(1, -6, 0, 18)
	rootLbl.Text = "БОКС"
	rootLbl.TextColor3 = Theme.Colors.TextPrimary
	rootLbl.Font = Theme.Fonts.Bold
	rootLbl.TextSize = 12
	rootLbl.Parent = rootHub

	-- Branching trunk from БОКС to the 3 tracks
	local trunkStub = Instance.new("Frame")
	trunkStub.BackgroundColor3 = Theme.Colors.BorderLight
	trunkStub.BorderSizePixel = 0
	trunkStub.Position = UDim2.fromOffset(84, 97)
	trunkStub.Size = UDim2.fromOffset(18, 2)
	trunkStub.Parent = treeCanvas

	local trunkVert = Instance.new("Frame")
	trunkVert.BackgroundColor3 = Theme.Colors.BorderLight
	trunkVert.BorderSizePixel = 0
	trunkVert.Position = UDim2.fromOffset(102, 31)
	trunkVert.Size = UDim2.fromOffset(2, 134)
	trunkVert.Parent = treeCanvas

	local TRACK_Y_POSITIONS = { 4, 71, 138 }
	for tIdx, track in TRACKS do
		local rowY = TRACK_Y_POSITIONS[tIdx]

		local branchHoriz = Instance.new("Frame")
		branchHoriz.BackgroundColor3 = track.accent
		branchHoriz.BackgroundTransparency = 0.35
		branchHoriz.BorderSizePixel = 0
		branchHoriz.Position = UDim2.fromOffset(102, rowY + 27)
		branchHoriz.Size = UDim2.fromOffset(14, 2)
		branchHoriz.Parent = treeCanvas

		local trackTag = Instance.new("Frame")
		trackTag.Name = `TrackTag_{track.id}`
		trackTag.Position = UDim2.fromOffset(116, rowY + 4)
		trackTag.Size = UDim2.fromOffset(108, 48)
		trackTag.BackgroundColor3 = Theme.Colors.SurfaceMuted
		trackTag.BorderSizePixel = 0
		Theme.addCorner(trackTag, Theme.Radii.Small)
		Theme.addStroke(trackTag, track.accent, 1, 0.35)
		trackTag.Parent = treeCanvas

		local tagIco = UiIcons.create(track.iconKey, 16, track.accent)
		tagIco.AnchorPoint = Vector2.new(0, 0.5)
		tagIco.Position = UDim2.new(0, 6, 0.5, 0)
		tagIco.Parent = trackTag

		local tagLbl = Instance.new("TextLabel")
		tagLbl.BackgroundTransparency = 1
		tagLbl.Position = UDim2.fromOffset(26, 0)
		tagLbl.Size = UDim2.new(1, -30, 1, 0)
		tagLbl.Text = track.shortName
		tagLbl.TextColor3 = track.accent
		tagLbl.Font = Theme.Fonts.Bold
		tagLbl.TextSize = 10
		tagLbl.TextXAlignment = Enum.TextXAlignment.Left
		tagLbl.TextTruncate = Enum.TextTruncate.AtEnd
		tagLbl.Parent = trackTag

		local startX = 232
		local stepX = 102
		for lvl = track.startLevel, track.maxLevel do
			local nodeIdx = lvl - track.startLevel
			local nodeX = startX + nodeIdx * stepX

			local linkBar = Instance.new("Frame")
			linkBar.BackgroundColor3 = Theme.Colors.BorderLight
			linkBar.BorderSizePixel = 0
			linkBar.Position = UDim2.fromOffset(nodeX - 10, rowY + 29)
			linkBar.Size = UDim2.fromOffset(10, 2)
			linkBar.Parent = treeCanvas

			local nodeBtn = Instance.new("TextButton")
			nodeBtn.Name = `Node_{track.id}_{lvl}`
			nodeBtn.Position = UDim2.fromOffset(nodeX, rowY + 3)
			nodeBtn.Size = UDim2.fromOffset(92, 54)
			nodeBtn.BackgroundColor3 = Theme.Colors.LockedBg
			nodeBtn.BorderSizePixel = 0
			nodeBtn.Text = ""
			nodeBtn.AutoButtonColor = false
			Theme.addCorner(nodeBtn, Theme.Radii.Small)
			local nodeStroke = Theme.addStroke(nodeBtn, Theme.Colors.Border, 1.2, 0.15)
			nodeBtn.Parent = treeCanvas

			local nIcon = UiIcons.create(track.iconKey, 14, track.accent)
			nIcon.Position = UDim2.fromOffset(6, 7)
			nIcon.Parent = nodeBtn

			local nTitle = Instance.new("TextLabel")
			nTitle.BackgroundTransparency = 1
			nTitle.Position = UDim2.fromOffset(21, 5)
			nTitle.Size = UDim2.new(1, -24, 0, 18)
			nTitle.Text = track.getNodeLabel(lvl)
			nTitle.TextColor3 = Theme.Colors.TextPrimary
			nTitle.Font = Theme.Fonts.Bold
			nTitle.TextSize = 11
			nTitle.TextScaled = true
			nTitle.TextXAlignment = Enum.TextXAlignment.Left
			nTitle.TextTruncate = Enum.TextTruncate.AtEnd
			nTitle.Parent = nodeBtn

			local nTitleConstraint = Instance.new("UITextSizeConstraint")
			nTitleConstraint.MinTextSize = 9
			nTitleConstraint.MaxTextSize = 11
			nTitleConstraint.Parent = nTitle

			local nSub = Instance.new("TextLabel")
			nSub.BackgroundTransparency = 1
			nSub.Position = UDim2.fromOffset(4, 27)
			nSub.Size = UDim2.new(1, -8, 0, 20)
			nSub.Text = "—"
			nSub.TextColor3 = Theme.Colors.TextSecondary
			nSub.Font = Theme.Fonts.Bold
			nSub.TextSize = 10
			nSub.TextTruncate = Enum.TextTruncate.AtEnd
			nSub.Parent = nodeBtn

			nodeBtn.Activated:Connect(function()
				selectedTrack = track.id
				selectedNodeLevel = lvl
				refreshInspectorAndTree()
			end)

			table.insert(nodeRefs, {
				upgradeId = track.id,
				level = lvl,
				button = nodeBtn,
				stroke = nodeStroke,
				titleLabel = nTitle,
				subLabel = nSub,
			})
		end
	end

	-- 2. Selected Node Inspector Panel
	local inspCard, inspBody = UiWidgets.createSectionCard(
		"NodeInspectorCard",
		"Улучшения",
		2,
		nil,
		"Wrench",
		Theme.Colors.AccentAmber
	)
	inspCard.Parent = parentScroll

	local inspTopRow = Instance.new("Frame")
	inspTopRow.BackgroundTransparency = 1
	inspTopRow.Size = UDim2.new(1, 0, 0, 26)
	inspTopRow.LayoutOrder = 1
	inspTopRow.Parent = inspBody

	local iTitle = Instance.new("TextLabel")
	iTitle.BackgroundTransparency = 1
	iTitle.Size = UDim2.new(1, -110, 1, 0)
	iTitle.Text = "ПРЕСС · Мультикрутка (Ур. 2 / 5)"
	iTitle.TextColor3 = Theme.Colors.TextPrimary
	iTitle.Font = Theme.Fonts.Bold
	iTitle.TextSize = 17
	iTitle.TextXAlignment = Enum.TextXAlignment.Left
	iTitle.TextTruncate = Enum.TextTruncate.AtEnd
	iTitle.Parent = inspTopRow
	inspTrackTitle = iTitle

	local sBadge, sLbl = UiWidgets.createBadge("NodeStateBadge", "Доступно", Theme.Colors.InfoBg, Theme.Colors.Success)
	sBadge.AnchorPoint = Vector2.new(1, 0.5)
	sBadge.Position = UDim2.new(1, 0, 0.5, 0)
	sBadge.Parent = inspTopRow
	inspStateBadge = sBadge
	inspStateLabel = sLbl

	local cmpLbl = Instance.new("TextLabel")
	cmpLbl.BackgroundColor3 = Theme.Colors.SurfaceMuted
	cmpLbl.BorderSizePixel = 0
	cmpLbl.Size = UDim2.new(1, 0, 0, 0)
	cmpLbl.AutomaticSize = Enum.AutomaticSize.Y
	cmpLbl.TextWrapped = true
	cmpLbl.Text = "Сейчас: ... -> После: ..."
	cmpLbl.TextColor3 = Theme.Colors.TextPrimary
	cmpLbl.Font = Theme.Fonts.Bold
	cmpLbl.TextSize = 15
	cmpLbl.TextXAlignment = Enum.TextXAlignment.Left
	cmpLbl.LayoutOrder = 2
	Theme.addCorner(cmpLbl, Theme.Radii.Small)
	Theme.addPadding(cmpLbl, 8, 10)
	cmpLbl.Parent = inspBody
	inspCompareLabel = cmpLbl

	local pLbl = Instance.new("TextLabel")
	pLbl.BackgroundTransparency = 1
	pLbl.Size = UDim2.new(1, 0, 0, 18)
	pLbl.Text = "Стоимость узла: —"
	pLbl.TextColor3 = Theme.Colors.AccentAmber
	pLbl.Font = Theme.Fonts.Bold
	pLbl.TextSize = 16
	pLbl.TextXAlignment = Enum.TextXAlignment.Left
	pLbl.LayoutOrder = 3
	pLbl.Parent = inspBody
	inspPriceLabel = pLbl

	local farNote = Instance.new("TextLabel")
	farNote.Name = "UpgradeFarNote"
	farNote.BackgroundColor3 = Theme.Colors.WarningBg
	farNote.BorderSizePixel = 0
	farNote.Size = UDim2.new(1, 0, 0, 0)
	farNote.AutomaticSize = Enum.AutomaticSize.Y
	farNote.TextWrapped = true
	farNote.Text = ""
	farNote.TextColor3 = Theme.Colors.AccentAmber
	farNote.Font = Theme.Fonts.SemiBold
	farNote.TextSize = 11
	farNote.TextXAlignment = Enum.TextXAlignment.Left
	farNote.Visible = false
	farNote.LayoutOrder = 4
	Theme.addCorner(farNote, Theme.Radii.Small)
	Theme.addPadding(farNote, 8, 10)
	farNote.Parent = inspBody
	inspFarNote = farNote

	local buyBtn = UiWidgets.createButton({
		name = "UpgradeConfirmButton",
		text = "Купить",
		size = UDim2.new(1, 0, 0, 52),
		bgColor = Theme.Colors.Success,
		textColor = Theme.Colors.TextDark,
		borderColor = Theme.darkenColor(Theme.Colors.Success, 0.25),
		textSize = 16,
		uiIconKey = "icon_upgrade_wrench",
		iconSize = 32,
		cornerRadius = Theme.Radii.Large,
		layoutOrder = 5,
	})
	buyBtn.button.Parent = inspBody
	buyBtn.button.Activated:Connect(function()
		if not callbacks or not cachedSnapshot or not cachedNearComputer then
			return
		end
		local status = UpgradeConfig.getStatusForProfile(cachedSnapshot :: any, selectedTrack)
		if status and selectedNodeLevel == status.currentLevel + 1 then
			callbacks.onPurchaseUpgrade(selectedTrack)
		end
	end)
	inspBuyBtn = buyBtn

	-- 3. Garage Infrastructure & Expansion Upgrades
	local garageCard, garageBody = UiWidgets.createSectionCard(
		"GarageUpgradesCard",
		"Обустройство гаража",
		3,
		"Расширяйте стеллаж, Стену Почёта и открывайте подвал с закатками и ящиками",
		"Wrench",
		Theme.Colors.PrimaryAccent
	)
	garageCard.Parent = parentScroll

	local garageGrid = Instance.new("Frame")
	garageGrid.Name = "GarageUpgradesGrid"
	garageGrid.BackgroundTransparency = 1
	garageGrid.Size = UDim2.new(1, 0, 0, 0)
	garageGrid.AutomaticSize = Enum.AutomaticSize.Y
	garageGrid.LayoutOrder = 1
	garageGrid.Parent = garageBody

	local garageGridLayout = Instance.new("UIGridLayout")
	garageGridLayout.CellSize = UDim2.new(0.5, -5, 0, 128)
	garageGridLayout.CellPadding = UDim2.fromOffset(8, 8)
	garageGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	garageGridLayout.Parent = garageGrid

	for idx, upgradeId in UpgradeConfig.GARAGE_UPGRADE_ORDER do
		local def = UpgradeConfig.DEFINITIONS[upgradeId]
		if not def then
			continue
		end

		local card = Instance.new("Frame")
		card.Name = `GarageUpgrade_{upgradeId}`
		card.BackgroundColor3 = Theme.Colors.SurfaceElevated
		card.BorderSizePixel = 0
		card.LayoutOrder = idx
		Theme.addCorner(card, Theme.Radii.Small)
		local cardStroke = Theme.addStroke(card, Theme.Colors.Border, 1.2, 0.2)
		Theme.addPadding(card, 8, 10)
		card.Parent = garageGrid

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Name = "UpgradeTitle"
		titleLbl.BackgroundTransparency = 1
		titleLbl.Position = UDim2.fromOffset(0, 0)
		titleLbl.Size = UDim2.new(1, -86, 0, 18)
		titleLbl.Text = def.title
		titleLbl.TextColor3 = Theme.Colors.TextPrimary
		titleLbl.Font = Theme.Fonts.Bold
		titleLbl.TextSize = 13
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
		titleLbl.Parent = card

		local badgeFrame, badgeLbl = UiWidgets.createBadge(
			`GarageBadge_{upgradeId}`,
			"—",
			Theme.Colors.SurfaceMuted,
			Theme.Colors.TextSecondary
		)
		badgeFrame.AnchorPoint = Vector2.new(1, 0)
		badgeFrame.Position = UDim2.fromScale(1, 0)
		badgeFrame.Parent = card

		local effectLbl = Instance.new("TextLabel")
		effectLbl.Name = "UpgradeEffect"
		effectLbl.BackgroundTransparency = 1
		effectLbl.Position = UDim2.fromOffset(0, 22)
		effectLbl.Size = UDim2.new(1, 0, 0, 32)
		effectLbl.Text = ""
		effectLbl.TextColor3 = Theme.Colors.TextSecondary
		effectLbl.Font = Theme.Fonts.Regular
		effectLbl.TextSize = 11
		effectLbl.TextWrapped = true
		effectLbl.TextXAlignment = Enum.TextXAlignment.Left
		effectLbl.TextYAlignment = Enum.TextYAlignment.Top
		effectLbl.TextTruncate = Enum.TextTruncate.AtEnd
		effectLbl.Parent = card

		local priceLbl = Instance.new("TextLabel")
		priceLbl.Name = "UpgradePrice"
		priceLbl.BackgroundTransparency = 1
		priceLbl.Position = UDim2.fromOffset(0, 56)
		priceLbl.Size = UDim2.new(1, 0, 0, 16)
		priceLbl.Text = ""
		priceLbl.TextColor3 = Theme.Colors.AccentAmber
		priceLbl.Font = Theme.Fonts.Bold
		priceLbl.TextSize = 12
		priceLbl.TextXAlignment = Enum.TextXAlignment.Left
		priceLbl.TextTruncate = Enum.TextTruncate.AtEnd
		priceLbl.Parent = card

		local actionBtn = UiWidgets.createButton({
			name = `BuyGarageUpgrade_{upgradeId}`,
			text = "Купить",
			size = UDim2.new(1, 0, 0, 34),
			bgColor = Theme.Colors.Success,
			textColor = Theme.Colors.TextDark,
			borderColor = Theme.darkenColor(Theme.Colors.Success, 0.25),
			textSize = 12,
		})
		actionBtn.button.AnchorPoint = Vector2.new(0, 1)
		actionBtn.button.Position = UDim2.new(0, 0, 1, 0)
		actionBtn.button.Parent = card
		actionBtn.button.Activated:Connect(function()
			if callbacks and cachedNearComputer and not cachedBusy then
				callbacks.onPurchaseUpgrade(upgradeId)
			end
		end)

		table.insert(garageCardRefs, {
			upgradeId = upgradeId,
			card = card,
			stroke = cardStroke,
			badge = badgeFrame,
			badgeLabel = badgeLbl,
			effectLabel = effectLbl,
			priceLabel = priceLbl,
			buyButton = actionBtn,
		})
	end

	-- 4. Merged Automation Console
	local autoCard, autoBody = UiWidgets.createSectionCard(
		"AutomationConsoleCard",
		"Авто",
		4,
		nil,
		"Turbo",
		Theme.Colors.Success
	)
	autoCard.Parent = parentScroll

	-- AutoRoll block
	local arBox = Instance.new("Frame")
	arBox.Name = "AutoRollConsoleRow"
	arBox.BackgroundColor3 = Theme.Colors.SurfaceElevated
	arBox.BorderSizePixel = 0
	arBox.Size = UDim2.new(1, 0, 0, 0)
	arBox.AutomaticSize = Enum.AutomaticSize.Y
	arBox.LayoutOrder = 1
	Theme.addCorner(arBox, Theme.Radii.Small)
	Theme.addStroke(arBox, Theme.Colors.Border, 1, 0.2)
	Theme.addPadding(arBox, 10, 12)
	arBox.Parent = autoBody

	local arBoxLayout = Instance.new("UIListLayout")
	arBoxLayout.FillDirection = Enum.FillDirection.Vertical
	arBoxLayout.SortOrder = Enum.SortOrder.LayoutOrder
	arBoxLayout.Padding = UDim.new(0, 8)
	arBoxLayout.Parent = arBox

	local arHeader = Instance.new("Frame")
	arHeader.BackgroundTransparency = 1
	arHeader.Size = UDim2.new(1, 0, 0, 24)
	arHeader.LayoutOrder = 1
	arHeader.Parent = arBox

	local arIco = UiIcons.create("icon_auto_turbo", 18, Theme.Colors.Success)
	arIco.AnchorPoint = Vector2.new(0, 0.5)
	arIco.Position = UDim2.new(0, 0, 0.5, 0)
	arIco.Parent = arHeader

	local arName = Instance.new("TextLabel")
	arName.BackgroundTransparency = 1
	arName.Position = UDim2.fromOffset(24, 0)
	arName.Size = UDim2.new(0.45, -24, 1, 0)
	arName.Text = "Автокрутка"
	arName.TextColor3 = Theme.Colors.TextPrimary
	arName.Font = Theme.Fonts.Bold
	arName.TextSize = 13
	arName.TextXAlignment = Enum.TextXAlignment.Left
	arName.Parent = arHeader

	local arBadge, arBadgeTxt = UiWidgets.createBadge("AutoRollBadge", "ЗАБЛОКИРОВАНО", Theme.Colors.LockedBg, Theme.Colors.Locked)
	arBadge.AnchorPoint = Vector2.new(1, 0.5)
	arBadge.Position = UDim2.new(1, 0, 0.5, 0)
	arBadge.Parent = arHeader
	arStatusBadge = arBadge
	arStatusText = arBadgeTxt

	local arBtn = UiWidgets.createButton({
		name = "ToggleAutoRollBtn",
		text = "Включить автокрутку",
		size = UDim2.new(1, 0, 0, 44),
		bgColor = Theme.Colors.Success,
		textColor = Theme.Colors.TextDark,
		uiIconKey = "icon_auto_turbo",
		layoutOrder = 2,
	})
	arBtn.button.Parent = arBox
	arBtn.button.Activated:Connect(function()
		if callbacks and cachedNearComputer then
			callbacks.onToggleAutoRoll(not cachedAutoRollActive)
		end
	end)
	arToggleBtn = arBtn

	local arFar, arFarTxt = UiWidgets.createBadge("AutoRollFarBadge", "Управление у ПК", Theme.Colors.WarningBg, Theme.Colors.AccentAmber)
	arFar.LayoutOrder = 3
	arFar.Visible = false
	arFar.Parent = arBox
	arFarBadge = arFar
	arFarLabel = arFarTxt

	-- AutoSell block
	local asBox = Instance.new("Frame")
	asBox.Name = "AutoSellConsoleRow"
	asBox.BackgroundColor3 = Theme.Colors.SurfaceElevated
	asBox.BorderSizePixel = 0
	asBox.Size = UDim2.new(1, 0, 0, 0)
	asBox.AutomaticSize = Enum.AutomaticSize.Y
	asBox.LayoutOrder = 2
	Theme.addCorner(asBox, Theme.Radii.Small)
	Theme.addStroke(asBox, Theme.Colors.Border, 1, 0.2)
	Theme.addPadding(asBox, 10, 12)
	asBox.Parent = autoBody

	local asBoxLayout = Instance.new("UIListLayout")
	asBoxLayout.FillDirection = Enum.FillDirection.Vertical
	asBoxLayout.SortOrder = Enum.SortOrder.LayoutOrder
	asBoxLayout.Padding = UDim.new(0, 8)
	asBoxLayout.Parent = asBox

	local asHeader = Instance.new("Frame")
	asHeader.BackgroundTransparency = 1
	asHeader.Size = UDim2.new(1, 0, 0, 24)
	asHeader.LayoutOrder = 1
	asHeader.Parent = asBox

	local asIco = UiIcons.create("icon_autosell_tag", 18, Theme.Colors.AccentAmber)
	asIco.AnchorPoint = Vector2.new(0, 0.5)
	asIco.Position = UDim2.new(0, 0, 0.5, 0)
	asIco.Parent = asHeader

	local asName = Instance.new("TextLabel")
	asName.BackgroundTransparency = 1
	asName.Position = UDim2.fromOffset(24, 0)
	asName.Size = UDim2.new(0.45, -24, 1, 0)
	asName.Text = "Автопродажа"
	asName.TextColor3 = Theme.Colors.TextPrimary
	asName.Font = Theme.Fonts.Bold
	asName.TextSize = 13
	asName.TextXAlignment = Enum.TextXAlignment.Left
	asName.Parent = asHeader

	local asBadge, asBadgeTxt = UiWidgets.createBadge("AutoSellBadge", "ЗАБЛОКИРОВАНО", Theme.Colors.LockedBg, Theme.Colors.Locked)
	asBadge.AnchorPoint = Vector2.new(1, 0.5)
	asBadge.Position = UDim2.new(1, 0, 0.5, 0)
	asBadge.Parent = asHeader
	asStatusBadge = asBadge
	asStatusText = asBadgeTxt

	local asBtn = UiWidgets.createButton({
		name = "ToggleAutoSellBtn",
		text = "Включить автопродажу",
		size = UDim2.new(1, 0, 0, 44),
		bgColor = Theme.Colors.SurfaceMuted,
		textColor = Theme.Colors.TextPrimary,
		uiIconKey = "icon_autosell_tag",
		layoutOrder = 2,
	})
	asBtn.button.Parent = asBox
	asBtn.button.Activated:Connect(function()
		if callbacks and cachedNearComputer then
			callbacks.onToggleAutoSell(not cachedAutoSellEnabled)
		end
	end)
	asToggleBtn = asBtn

	local asFar, asFarTxt = UiWidgets.createBadge("AutoSellFarBadge", "Управление у ПК", Theme.Colors.WarningBg, Theme.Colors.AccentAmber)
	asFar.LayoutOrder = 3
	asFar.Visible = false
	asFar.Parent = asBox
	asFarBadge = asFar
	asFarLabel = asFarTxt

	-- Rarity Filter Rows
	local filterHeader = Instance.new("TextLabel")
	filterHeader.BackgroundTransparency = 1
	filterHeader.Size = UDim2.new(1, 0, 0, 20)
	filterHeader.Text = "Автопродажа"
	filterHeader.TextColor3 = Theme.Colors.TextPrimary
	filterHeader.Font = Theme.Fonts.Bold
	filterHeader.TextSize = 14
	filterHeader.TextXAlignment = Enum.TextXAlignment.Left
	filterHeader.LayoutOrder = 3
	filterHeader.Parent = autoBody

	for idx, rarityId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rarityId]
		local rarityColor = Theme.getRarityColor(rarityId)

		local row = Instance.new("Frame")
		row.Name = `RarityFilterRow_{rarityId}`
		row.BackgroundColor3 = Theme.Colors.SurfaceElevated
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, 0, 0, 52)
		row.LayoutOrder = 3 + idx
		Theme.addCorner(row, Theme.Radii.Small)
		Theme.addStroke(row, rarityColor, 1, 0.35)
		Theme.addPadding(row, 4, 10)
		row.Parent = autoBody

		local dot = Instance.new("Frame")
		dot.Size = UDim2.fromOffset(8, 8)
		dot.Position = UDim2.new(0, 0, 0.5, -4)
		dot.BackgroundColor3 = rarityColor
		dot.BorderSizePixel = 0
		Theme.addCorner(dot, Theme.Radii.Pill)
		dot.Parent = row

		local rName = Instance.new("TextLabel")
		rName.BackgroundTransparency = 1
		rName.Position = UDim2.fromOffset(14, 4)
		rName.Size = UDim2.new(0.52, -14, 0, 18)
		rName.Text = if spec then spec.displayName else rarityId
		rName.TextColor3 = Theme.getReadableRarityTextColor(rarityId, Theme.Colors.SurfaceElevated)
		rName.Font = Theme.Fonts.Bold
		rName.TextSize = 12
		rName.TextXAlignment = Enum.TextXAlignment.Left
		rName.TextTruncate = Enum.TextTruncate.AtEnd
		rName.Parent = row

		local rSub = Instance.new("TextLabel")
		rSub.BackgroundTransparency = 1
		rSub.Position = UDim2.fromOffset(14, 24)
		rSub.Size = UDim2.new(0.52, -14, 0, 16)
		rSub.Text = "..."
		rSub.TextColor3 = Theme.Colors.TextSecondary
		rSub.Font = Theme.Fonts.Regular
		rSub.TextSize = 10
		rSub.TextXAlignment = Enum.TextXAlignment.Left
		rSub.TextTruncate = Enum.TextTruncate.AtEnd
		rSub.Parent = row

		local toggleBtn = UiWidgets.createButton({
			name = `Checkbox_{rarityId}`,
			text = "Оставлять",
			size = UDim2.new(0.45, 0, 0, 44),
			bgColor = Theme.Colors.SurfaceMuted,
			textColor = Theme.Colors.TextSecondary,
			textSize = 11,
		})
		toggleBtn.button.AnchorPoint = Vector2.new(1, 0.5)
		toggleBtn.button.Position = UDim2.new(1, 0, 0.5, 0)
		toggleBtn.button.Parent = row
		toggleBtn.button.Activated:Connect(function()
			if not callbacks or not cachedNearComputer then
				return
			end
			local nextMap: { [string]: boolean } = {}
			for key, val in cachedAutoSellRarities do
				if val == true then
					nextMap[key] = true
				end
			end
			if nextMap[rarityId] == true then
				nextMap[rarityId] = nil
			else
				nextMap[rarityId] = true
			end
			callbacks.onUpdateAutoSellRarities(nextMap)
		end)

		local lockBadge = Instance.new("Frame")
		lockBadge.Name = `LockBadge_{rarityId}`
		lockBadge.AnchorPoint = Vector2.new(1, 0.5)
		lockBadge.Position = UDim2.new(1, 0, 0.5, 0)
		lockBadge.Size = UDim2.new(0.45, 0, 0, 34)
		lockBadge.BackgroundColor3 = Theme.Colors.LockedBg
		lockBadge.BorderSizePixel = 0
		lockBadge.Visible = false
		Theme.addCorner(lockBadge, Theme.Radii.Small)
		Theme.addStroke(lockBadge, Theme.Colors.Border, 1, 0.2)
		Theme.addPadding(lockBadge, 2, 8)
		lockBadge.Parent = row

		local lbIco = UiIcons.create("icon_lock", 16, Theme.Colors.Locked)
		lbIco.AnchorPoint = Vector2.new(0, 0.5)
		lbIco.Position = UDim2.new(0, 0, 0.5, 0)
		lbIco.Parent = lockBadge

		local lbLbl = Instance.new("TextLabel")
		lbLbl.BackgroundTransparency = 1
		lbLbl.Position = UDim2.fromOffset(20, 0)
		lbLbl.Size = UDim2.new(1, -20, 1, 0)
		lbLbl.Text = "всегда защищены"
		lbLbl.TextColor3 = Theme.Colors.Locked
		lbLbl.Font = Theme.Fonts.Bold
		lbLbl.TextSize = 10
		lbLbl.TextXAlignment = Enum.TextXAlignment.Left
		lbLbl.TextTruncate = Enum.TextTruncate.AtEnd
		lbLbl.Parent = lockBadge

		local roBadge, roLbl = UiWidgets.createBadge(`ReadOnlyBadge_{rarityId}`, "Сохраняется", Theme.Colors.SurfaceMuted, Theme.Colors.TextSecondary)
		roBadge.AnchorPoint = Vector2.new(1, 0.5)
		roBadge.Position = UDim2.new(1, 0, 0.5, 0)
		roBadge.Visible = false
		roBadge.Parent = row

		table.insert(rarityRows, {
			rarityId = rarityId,
			statusLabel = rSub,
			toggleButton = toggleBtn,
			lockBadge = lockBadge,
			lockBadgeLabel = lbLbl,
			readOnlyBadge = roBadge,
			readOnlyLabel = roLbl,
		})
	end

	-- 5. Tea Shop Inventory Card (usable anytime from anywhere)
	local shopCard, shopBody = UiWidgets.createSectionCard(
		"TeaShopInventoryCard",
		"ИНВЕНТАРЬ ЧАЙНОЙ ЛАВКИ",
		5,
		"Активируйте купленные баффы и билеты из любой точки",
		"Star",
		Theme.Colors.AccentAmber
	)
	shopCard.Parent = parentScroll

	local activeBuffsLbl = Instance.new("TextLabel")
	activeBuffsLbl.Name = "ShopActiveBuffsLabel"
	activeBuffsLbl.BackgroundTransparency = 1
	activeBuffsLbl.AutomaticSize = Enum.AutomaticSize.Y
	activeBuffsLbl.Size = UDim2.new(1, 0, 0, 18)
	activeBuffsLbl.Text = "Активные баффы лавки: нет (можно активировать из инвентаря ниже)"
	activeBuffsLbl.TextColor3 = Theme.Colors.TextMuted
	activeBuffsLbl.Font = Theme.Fonts.SemiBold
	activeBuffsLbl.TextSize = 12
	activeBuffsLbl.TextWrapped = true
	activeBuffsLbl.TextXAlignment = Enum.TextXAlignment.Left
	activeBuffsLbl.LayoutOrder = 1
	activeBuffsLbl.Parent = shopBody
	shopActiveBuffsLabel = activeBuffsLbl

	local emptyInvLbl = Instance.new("TextLabel")
	emptyInvLbl.Name = "ShopInvEmptyLabel"
	emptyInvLbl.BackgroundTransparency = 1
	emptyInvLbl.AutomaticSize = Enum.AutomaticSize.Y
	emptyInvLbl.Size = UDim2.new(1, 0, 0, 22)
	emptyInvLbl.Text = "В инвентаре лавки пусто. Загляните в Чайную лавку у КПП."
	emptyInvLbl.TextColor3 = Theme.Colors.TextSecondary
	emptyInvLbl.Font = Theme.Fonts.Regular
	emptyInvLbl.TextSize = 12
	emptyInvLbl.TextWrapped = true
	emptyInvLbl.TextXAlignment = Enum.TextXAlignment.Left
	emptyInvLbl.LayoutOrder = 2
	emptyInvLbl.Parent = shopBody
	shopInvEmptyLabel = emptyInvLbl

	local invGridFrame = Instance.new("Frame")
	invGridFrame.Name = "ShopInvGrid"
	invGridFrame.BackgroundTransparency = 1
	invGridFrame.Size = UDim2.new(1, 0, 0, 0)
	invGridFrame.AutomaticSize = Enum.AutomaticSize.Y
	invGridFrame.Visible = false
	invGridFrame.LayoutOrder = 3
	invGridFrame.Parent = shopBody
	shopInvGrid = invGridFrame

	local invGridLayout = Instance.new("UIGridLayout")
	invGridLayout.CellSize = UDim2.new(0.5, -5, 0, 96)
	invGridLayout.CellPadding = UDim2.fromOffset(8, 8)
	invGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	invGridLayout.Parent = invGridFrame

	LaptopWindow.onPageVisibilityChanged("Upgrades", function(visible: boolean)
		isUpgradesVisible = visible
		if visible and cachedSnapshot then
			refreshShopActiveBuffsText(cachedSnapshot)
		end
	end)

	task.spawn(function()
		while mounted do
			if isUpgradesVisible and cachedSnapshot then
				refreshShopActiveBuffsText(cachedSnapshot)
			end
			task.wait(1)
		end
	end)
end

--- Renders all upgrade tree tracks, selected node inspector, and automation console.
function UpgradesPage.render(
	snapshot: ProfileSnapshot,
	autoRollActive: boolean,
	isBusy: boolean,
	isNearComputer: boolean?,
	garageNumber: string?
)
	if not mounted then
		return
	end

	cachedSnapshot = snapshot
	cachedAutoRollActive = autoRollActive
	cachedAutoSellEnabled = snapshot.automation.autoSellEnabled
	cachedAutoSellRarities = table.clone(snapshot.automation.autoSellRarities)
	cachedBusy = isBusy
	cachedNearComputer = if isNearComputer == nil then true else isNearComputer
	cachedGarageNumber = garageNumber

	refreshInspectorAndTree()

	-- Garage expansion & infrastructure cards
	for _, item in garageCardRefs do
		local status = UpgradeConfig.getStatusForProfile(snapshot :: any, item.upgradeId)
		if not status then
			continue
		end

		if status.maxLevel <= 1 then
			if status.isMaxLevel then
				item.badgeLabel.Text = "Открыто"
				item.badge.BackgroundColor3 = Theme.Colors.SuccessBg
				item.badgeLabel.TextColor3 = Theme.Colors.Success
			elseif not status.isUnlocked then
				item.badgeLabel.Text = "Подвал"
				item.badge.BackgroundColor3 = Theme.Colors.LockedBg
				item.badgeLabel.TextColor3 = Theme.Colors.Locked
			else
				item.badgeLabel.Text = "Закрыто"
				item.badge.BackgroundColor3 = Theme.Colors.SurfaceMuted
				item.badgeLabel.TextColor3 = Theme.Colors.TextSecondary
			end
		else
			item.badgeLabel.Text = `{status.currentLevel}/{status.maxLevel}`
			if status.isMaxLevel then
				item.badge.BackgroundColor3 = Theme.Colors.SuccessBg
				item.badgeLabel.TextColor3 = Theme.Colors.Success
			elseif not status.isUnlocked then
				item.badge.BackgroundColor3 = Theme.Colors.LockedBg
				item.badgeLabel.TextColor3 = Theme.Colors.Locked
			else
				item.badge.BackgroundColor3 = Theme.Colors.InfoBg
				item.badgeLabel.TextColor3 = Theme.Colors.Info
			end
		end

		if status.isMaxLevel then
			item.effectLabel.Text = status.currentEffectText
			item.priceLabel.Text = "Максимум"
			item.priceLabel.TextColor3 = Theme.Colors.Success
			item.stroke.Color = Theme.Colors.Success
		elseif not status.isUnlocked then
			item.effectLabel.Text = "Требуется открыть подвал гаража"
			local costVal = status.nextCost or 0
			item.priceLabel.Text = `Цена: {Theme.formatCurrency(costVal)}`
			item.priceLabel.TextColor3 = Theme.Colors.TextMuted
			item.stroke.Color = Theme.Colors.Border
		else
			item.effectLabel.Text = if status.nextEffectText
				then `{status.currentEffectText} -> {status.nextEffectText}`
				else status.currentEffectText
			local costVal = status.nextCost or 0
			local canAfford = snapshot.balance >= costVal
			item.priceLabel.Text = `Стоимость: {Theme.formatCurrency(costVal)}`
			item.priceLabel.TextColor3 = if canAfford then Theme.Colors.AccentAmber else Theme.Colors.Danger
			item.stroke.Color = if canAfford then Theme.Colors.PrimaryAccent else Theme.Colors.Border
		end

		if not cachedNearComputer then
			item.buyButton.setStyle(
				"К ПК!",
				Theme.Colors.WarningBg,
				Theme.Colors.AccentAmber,
				Theme.Colors.AccentAmber,
				false
			)
		elseif isBusy then
			item.buyButton.setStyle(
				"...",
				Theme.Colors.SurfaceMuted,
				Theme.Colors.TextMuted,
				Theme.Colors.Border,
				false
			)
		elseif status.isMaxLevel then
			item.buyButton.setStyle(
				"Открыто",
				Theme.Colors.SuccessBg,
				Theme.Colors.Success,
				Theme.Colors.Success,
				false
			)
		elseif not status.isUnlocked then
			item.buyButton.setStyle(
				"Нужен подвал",
				Theme.Colors.LockedBg,
				Theme.Colors.Locked,
				Theme.Colors.Border,
				false
			)
		else
			local costVal = status.nextCost or 0
			if snapshot.balance >= costVal then
				item.buyButton.setStyle(
					`Купить · {Theme.formatCurrency(costVal)}`,
					Theme.Colors.Success,
					Theme.Colors.TextDark,
					Theme.darkenColor(Theme.Colors.Success, 0.25),
					true
				)
			else
				item.buyButton.setStyle(
					`Мало ₽ · {Theme.formatCurrency(costVal)}`,
					Theme.Colors.DangerBg,
					Theme.Colors.Danger,
					Theme.Colors.Danger,
					false
				)
			end
		end
	end

	-- Level & permanent milestone perks
	local level = math.max(1, math.floor(snapshot.level or 1))
	local xp = math.max(0, math.floor(snapshot.xp or 0))
	local xpNeeded = LevelConfig.getXpForNextLevel(level)
	if levelTitleLabel then
		levelTitleLabel.Text = `Уровень {level}`
	end
	if levelXpLabel then
		levelXpLabel.Text = `{Theme.formatNumber(xp)} / {Theme.formatNumber(xpNeeded)} XP`
	end
	if setLevelProgress then
		setLevelProgress(math.clamp(xp / math.max(1, xpNeeded), 0, 1))
	end
	if levelPerksLabel then
		levelPerksLabel.Text = formatLevelBonusesSummary(level)
	end
	if levelNextMilestoneLabel then
		local nextMilestone = LevelConfig.getNextMilestone(level)
		if nextMilestone then
			levelNextMilestoneLabel.Text = `След. веха: Ур. {nextMilestone.level} — {nextMilestone.title} ({nextMilestone.description})`
		else
			levelNextMilestoneLabel.Text = "Все вехи уровня открыты!"
		end
	end

	-- Tea Shop active buffs & anytime inventory
	refreshShopActiveBuffsText(snapshot)
	rebuildShopInventoryGrid(snapshot, isBusy)

	-- Auto-roll console state
	local arUnlocked = snapshot.unlocks.autoRoll and snapshot.upgrades.autoRoll >= 1
	local arLvl = snapshot.upgrades.autoRoll
	local arSpec = EconomyConfig.AUTO_ROLL_LEVELS[arLvl]
	local arInterval = if arSpec and arSpec.intervalSeconds then arSpec.intervalSeconds else 4.0
	local batch = math.clamp(snapshot.automation.selectedRollCount, 1, snapshot.upgrades.multiRoll)

	if arStatusBadge and arStatusText then
		if not arUnlocked then
			arStatusBadge.BackgroundColor3 = Theme.Colors.LockedBg
			arStatusText.Text = "ЗАКР"
			arStatusText.TextColor3 = Theme.Colors.Locked
		elseif autoRollActive then
			arStatusBadge.BackgroundColor3 = Theme.Colors.SuccessBg
			arStatusText.Text = `ВКЛ · ×{batch}`
			arStatusText.TextColor3 = Theme.Colors.Success
		else
			arStatusBadge.BackgroundColor3 = Theme.Colors.WarningBg
			arStatusText.Text = "ВЫКЛ"
			arStatusText.TextColor3 = Theme.Colors.Warning
		end
	end

	if arToggleBtn and arFarBadge and arFarLabel then
		arToggleBtn.button.Visible = cachedNearComputer and arUnlocked
		arFarBadge.Visible = (not cachedNearComputer) or (not arUnlocked)
		if not arUnlocked then
			arFarBadge.BackgroundColor3 = Theme.Colors.LockedBg
			arFarLabel.Text = "Ур. 1"
			arFarLabel.TextColor3 = Theme.Colors.Locked
		elseif not cachedNearComputer then
			arFarBadge.BackgroundColor3 = Theme.Colors.WarningBg
			arFarLabel.Text = "К ПК!"
			arFarLabel.TextColor3 = Theme.Colors.AccentAmber
		elseif autoRollActive then
			arToggleBtn.setStyle("ВЫКЛ", Theme.Colors.Danger, Theme.Colors.TextPrimary, Theme.darkenColor(Theme.Colors.Danger, 0.25), not isBusy)
		else
			arToggleBtn.setStyle("ВКЛ", Theme.Colors.Success, Theme.Colors.TextDark, Theme.darkenColor(Theme.Colors.Success, 0.25), not isBusy)
		end
	end

	-- Auto-sell console state
	local asUnlocked = snapshot.unlocks.autoSell and snapshot.upgrades.autoSell >= 1
	local asLvl = snapshot.upgrades.autoSell
	local asSpec = EconomyConfig.AUTO_SELL_LEVELS[asLvl]
	local bonusPct = if asSpec then math.round(asSpec.bonusMultiplier * 100) else 0

	if asStatusBadge and asStatusText then
		if not asUnlocked then
			asStatusBadge.BackgroundColor3 = Theme.Colors.LockedBg
			asStatusText.Text = "ЗАКР"
			asStatusText.TextColor3 = Theme.Colors.Locked
		elseif snapshot.automation.autoSellEnabled then
			asStatusBadge.BackgroundColor3 = Theme.Colors.SuccessBg
			asStatusText.Text = `ВКЛ · +{bonusPct}%`
			asStatusText.TextColor3 = Theme.Colors.Success
		else
			asStatusBadge.BackgroundColor3 = Theme.Colors.SurfaceMuted
			asStatusText.Text = "ВЫКЛ"
			asStatusText.TextColor3 = Theme.Colors.TextSecondary
		end
	end

	if asToggleBtn and asFarBadge and asFarLabel then
		asToggleBtn.button.Visible = cachedNearComputer and asUnlocked
		asFarBadge.Visible = (not cachedNearComputer) or (not asUnlocked)
		if not asUnlocked then
			asFarBadge.BackgroundColor3 = Theme.Colors.LockedBg
			asFarLabel.Text = "Ур. 1"
			asFarLabel.TextColor3 = Theme.Colors.Locked
		elseif not cachedNearComputer then
			asFarBadge.BackgroundColor3 = Theme.Colors.WarningBg
			asFarLabel.Text = "К ПК!"
			asFarLabel.TextColor3 = Theme.Colors.AccentAmber
		elseif snapshot.automation.autoSellEnabled then
			asToggleBtn.setStyle("ВЫКЛ", Theme.Colors.WarningBg, Theme.Colors.Warning, Theme.Colors.Warning, not isBusy)
		else
			asToggleBtn.setStyle("ВКЛ", Theme.Colors.Success, Theme.Colors.TextDark, Theme.darkenColor(Theme.Colors.Success, 0.25), not isBusy)
		end
	end

	-- Rarity filter rows
	for _, row in rarityRows do
		local raritySpec = EconomyConfig.RARITIES[row.rarityId]
		local allowedGlobally = raritySpec ~= nil and raritySpec.autoSellAllowed == true
		local allowedByLevel = asUnlocked and asSpec ~= nil and asSpec.allowedRarities[row.rarityId] == true
		local bonusMult = if asSpec and allowedGlobally then asSpec.bonusMultiplier else 0
		local minEst = if raritySpec then math.round(raritySpec.minSellPrice * (1 + bonusMult)) else 0
		local maxEst = if raritySpec then math.round(raritySpec.maxSellPrice * (1 + bonusMult)) else 0

		if not allowedGlobally then
			row.statusLabel.Text = "Защита"
			row.statusLabel.TextColor3 = Theme.Colors.TextMuted
			row.toggleButton.button.Visible = false
			row.readOnlyBadge.Visible = false
			row.lockBadge.Visible = true
			row.lockBadgeLabel.Text = "Защита"
		elseif row.rarityId == "Rare" and asLvl < 2 then
			row.statusLabel.Text = "Ур. 2"
			row.statusLabel.TextColor3 = Theme.Colors.Warning
			row.toggleButton.button.Visible = false
			row.readOnlyBadge.Visible = false
			row.lockBadge.Visible = true
			row.lockBadgeLabel.Text = "Ур. 2"
		elseif not asUnlocked or not allowedByLevel then
			row.statusLabel.Text = "Ур. 1"
			row.statusLabel.TextColor3 = Theme.Colors.TextMuted
			row.toggleButton.button.Visible = false
			row.readOnlyBadge.Visible = false
			row.lockBadge.Visible = true
			row.lockBadgeLabel.Text = "Закрыто"
		else
			local active = snapshot.automation.autoSellRarities[row.rarityId] == true
			row.lockBadge.Visible = false
			if active then
				row.statusLabel.Text = `+{Theme.formatNumber(minEst)}–{Theme.formatCurrency(maxEst)}`
				row.statusLabel.TextColor3 = Theme.Colors.AccentAmber
			else
				row.statusLabel.Text = "В гараж"
				row.statusLabel.TextColor3 = Theme.Colors.Success
			end

			if cachedNearComputer then
				row.readOnlyBadge.Visible = false
				row.toggleButton.button.Visible = true
				if active then
					row.toggleButton.setStyle(
						"Продать",
						Theme.Colors.WarningBg,
						Theme.Colors.AccentAmber,
						Theme.Colors.AccentAmber,
						not isBusy
					)
				else
					row.toggleButton.setStyle(
						"Оставить",
						Theme.Colors.SuccessBg,
						Theme.Colors.Success,
						Theme.Colors.Success,
						not isBusy
					)
				end
			else
				row.toggleButton.button.Visible = false
				row.readOnlyBadge.Visible = true
				if active then
					row.readOnlyBadge.BackgroundColor3 = Theme.Colors.WarningBg
					row.readOnlyLabel.Text = "Продать"
					row.readOnlyLabel.TextColor3 = Theme.Colors.AccentAmber
				else
					row.readOnlyBadge.BackgroundColor3 = Theme.Colors.SuccessBg
					row.readOnlyLabel.Text = "Оставить"
					row.readOnlyLabel.TextColor3 = Theme.Colors.Success
				end
			end
		end
	end
end

return UpgradesPage
