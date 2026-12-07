--!strict
--[[
	StatsPage: Real-data player telemetry, equipment report, and GOST Codex
	("Отчёты и кодекс") in ГСК-Тюнинг style.
	Uses UiIcons PNG-backed KPI tiles with responsive 3/2/1-column grid,
	collection rarity breakdown, and PlateEvaluator + EconomyConfig codex
	with miniature GOST strips (zero wall income promises, zero special series).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")
local TypesFolder = Shared:WaitForChild("Types")

local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)
local PlateEvaluator = require(PlatesFolder:WaitForChild("PlateEvaluator") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)

local Theme = require(script.Parent.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent.Parent:WaitForChild("Components")
local PlateCard = require(ComponentsFolder:WaitForChild("PlateCard") :: ModuleScript)
local UiIcons = require(ComponentsFolder:WaitForChild("UiIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot

type KpiTileHandle = {
	frame: Frame,
	setValues: (valueText: string, subText: string?) -> (),
}

type RarityRowRefs = {
	rarityId: string,
	countLabel: TextLabel,
	setProgress: (number) -> (),
}

type CodexRowRefs = {
	layout: UIListLayout,
	infoBox: Frame,
	plateSlot: Frame,
}

type CodexExampleSpec = {
	letters: string,
	digits: string,
	region: string,
	ruleText: string,
}

local CODEX_EXAMPLES: { [string]: CodexExampleSpec } = {
	Common = {
		letters = "ВРК",
		digits = "418",
		region = "77",
		ruleText = "Случайные гражданские буквы и обычные цифры (включая простые пары вроде 112 или ААВ).",
	},
	Uncommon = {
		letters = "АМН",
		digits = "300",
		region = "77",
		ruleText = "Обычные буквы + зеркала (101, 252), лесенки (123, 321), круглые сотни (100–900) или совпадение с регионом (178/178).",
	},
	Rare = {
		letters = "КСТ",
		digits = "777",
		region = "77",
		ruleText = "Три одинаковые буквы (ААА), обычные буквы + триплеты (111–999) или 001–009, либо народная серия (ВОР, ХАМ, ХАН).",
	},
	Epic = {
		letters = "ВМР",
		digits = "418",
		region = "77",
		ruleText = "Спецсерия с прочими цифрами, ААА + 001–009/100–900, триплет в свой регион (К777МН 777), либо народная серия с триплетом/001–009/регионом.",
	},
	Legendary = {
		letters = "ААА",
		digits = "777",
		region = "77",
		ruleText = "ААА + триплет или совпадение с регионом; либо спецсерия + триплет, 001–009, сотня или совпадение с регионом.",
	},
	Mythic = {
		letters = "ААА",
		digits = "777",
		region = "777",
		ruleText = "ААА + триплет + совпадение с регионом (А777АА 777), либо спецсерия в родном регионе + 001/007/777/999 или совпадение с регионом (А097МР 97).",
	},
}

local StatsPage = {}

local mounted = false

local kpiGridLayout: UIGridLayout? = nil
local codexRows: { CodexRowRefs } = {}

local tileRolls: KpiTileHandle? = nil
local tileCollection: KpiTileHandle? = nil
local tileSold: KpiTileHandle? = nil
local tileRollSpend: KpiTileHandle? = nil
local tileEarned: KpiTileHandle? = nil
local tileTotalSpent: KpiTileHandle? = nil
local rarityRows: { RarityRowRefs } = {}
local upgradesSummaryLabel: TextLabel? = nil

local function createPngStatTile(
	name: string,
	titleText: string,
	accentColor: Color3,
	layoutOrder: number,
	uiIconKey: string
): KpiTileHandle
	local tile = Instance.new("Frame")
	tile.Name = name
	tile.BackgroundColor3 = Theme.Colors.SurfaceElevated
	tile.BorderSizePixel = 0
	tile.Size = UDim2.fromOffset(180, 82)
	tile.LayoutOrder = layoutOrder

	Theme.addCorner(tile, Theme.Radii.Small)
	Theme.addStroke(tile, Theme.Colors.Border, 1, 0.12)
	Theme.addMetallicGradient(tile, 90)

	local accentBar = Instance.new("Frame")
	accentBar.Name = "AccentStripe"
	accentBar.Size = UDim2.new(0, 3, 1, -14)
	accentBar.Position = UDim2.fromOffset(6, 7)
	accentBar.BackgroundColor3 = accentColor
	accentBar.BorderSizePixel = 0
	Theme.addCorner(accentBar, Theme.Radii.Pill)
	accentBar.Parent = tile

	local icon = UiIcons.create(uiIconKey, 40, accentColor)
	icon.AnchorPoint = Vector2.new(1, 0)
	icon.Position = UDim2.new(1, -10, 0, 8)
	icon.Parent = tile

	local inner = Instance.new("Frame")
	inner.Name = "Content"
	inner.BackgroundTransparency = 1
	inner.Position = UDim2.fromOffset(16, 10)
	inner.Size = UDim2.new(1, -56, 1, -20)
	inner.Parent = tile

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 20)
	title.Text = titleText
	title.TextColor3 = Theme.Colors.TextSecondary
	title.Font = Theme.Fonts.Bold
	title.TextSize = 15
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Parent = inner

	local val = Instance.new("TextLabel")
	val.Name = "Value"
	val.BackgroundTransparency = 1
	val.Position = UDim2.fromOffset(0, 24)
	val.Size = UDim2.new(1, 0, 0, 32)
	val.Text = "—"
	val.TextColor3 = Theme.Colors.TextPrimary
	val.Font = Theme.Fonts.Bold
	val.TextSize = 25
	val.TextXAlignment = Enum.TextXAlignment.Left
	val.TextTruncate = Enum.TextTruncate.AtEnd
	val.Parent = inner

	local sub = Instance.new("TextLabel")
	sub.Name = "Sub"
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(0, 44)
	sub.Size = UDim2.new(1, 0, 0, 16)
	sub.Text = ""
	sub.TextColor3 = Theme.Colors.TextSecondary
	sub.Font = Theme.Fonts.Regular
	sub.TextSize = 10
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	sub.Parent = inner

	return {
		frame = tile,
		setValues = function(valueText: string, subText: string?)
			val.Text = valueText
			sub.Text = subText or ""
		end,
	}
end

local function updateResponsiveStatsLayout(containerWidth: number)
	if containerWidth <= 0 then
		return
	end

	if kpiGridLayout then
		if containerWidth >= 740 then
			kpiGridLayout.CellSize = UDim2.new(1 / 3, -6, 0, 82)
		elseif containerWidth >= 440 then
			kpiGridLayout.CellSize = UDim2.new(0.5, -4, 0, 82)
		else
			kpiGridLayout.CellSize = UDim2.new(1, 0, 0, 82)
		end
	end

	local wideCodex = containerWidth >= 560
	for _, row in codexRows do
		if wideCodex then
			row.layout.FillDirection = Enum.FillDirection.Horizontal
			row.layout.VerticalAlignment = Enum.VerticalAlignment.Center
			row.infoBox.LayoutOrder = 1
			row.plateSlot.LayoutOrder = 2
			row.infoBox.Size = UDim2.new(1, -214, 0, 0)
			row.plateSlot.Size = UDim2.fromOffset(204, 48)
		else
			row.layout.FillDirection = Enum.FillDirection.Vertical
			row.layout.VerticalAlignment = Enum.VerticalAlignment.Top
			row.plateSlot.LayoutOrder = 1
			row.infoBox.LayoutOrder = 2
			row.plateSlot.Size = UDim2.new(1, 0, 0, 48)
			row.infoBox.Size = UDim2.new(1, 0, 0, 0)
		end
	end
end

--- Mounts StatsPage ("Отчёты и кодекс") inside `parentScroll`.
function StatsPage.mount(parentScroll: ScrollingFrame)
	if mounted then
		return
	end
	mounted = true

	-- 1. Core Economy & Activity KPIs (PNG-backed UiIcons + 3/2/1 responsive grid)
	local kpiCard, kpiBody = UiWidgets.createSectionCard(
		"StatsKpis",
		"Профиль",
		1,
		nil,
		"Stats",
		Theme.Colors.Info
	)
	kpiCard.Parent = parentScroll

	local grid = Instance.new("Frame")
	grid.Name = "KpiGrid"
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.new(1, 0, 0, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.Parent = kpiBody

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(1 / 3, -6, 0, 82)
	gridLayout.CellPadding = UDim2.fromOffset(8, 8)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid
	kpiGridLayout = gridLayout

	local tRolls = createPngStatTile("TotalRollsTile", "Крутки", Theme.Colors.Info, 1, "icon_roll_press")
	tRolls.frame.Parent = grid
	tileRolls = tRolls

	local tCol = createPngStatTile("InCollectionTile", "Номера", Theme.Colors.PrimaryAccent, 2, "icon_garage_box")
	tCol.frame.Parent = grid
	tileCollection = tCol

	local tSold = createPngStatTile("TotalSoldTile", "Продано", Theme.Colors.Success, 3, "icon_autosell_tag")
	tSold.frame.Parent = grid
	tileSold = tSold

	local tSpend = createPngStatTile("RollSpendTile", "Крутки ₽", Theme.Colors.Warning, 4, "icon_auto_turbo")
	tSpend.frame.Parent = grid
	tileRollSpend = tSpend

	local tEarn = createPngStatTile("SalesIncomeTile", "Доход", Theme.Colors.AccentAmber, 5, "icon_coin_rub")
	tEarn.frame.Parent = grid
	tileEarned = tEarn

	local tTotal = createPngStatTile("AllSpentTile", "Траты", Theme.Colors.Danger, 6, "icon_upgrade_wrench")
	tTotal.frame.Parent = grid
	tileTotalSpent = tTotal

	-- 2. Rarity Distribution in Collection
	local rarityCard, rarityBody = UiWidgets.createSectionCard(
		"RarityBreakdown",
		"Редкости",
		2,
		nil,
		"Plate",
		Theme.Colors.AccentAmber
	)
	rarityCard.Parent = parentScroll

	for idx, rarityId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rarityId]
		local rarityColor = Theme.getRarityColor(rarityId)

		local row = Instance.new("Frame")
		row.Name = `StatRarity_{rarityId}`
		row.BackgroundColor3 = Theme.Colors.SurfaceElevated
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, 0, 0, 38)
		row.LayoutOrder = idx
		Theme.addCorner(row, Theme.Radii.Small)
		Theme.addPadding(row, 6, 10)
		row.Parent = rarityBody

		local top = Instance.new("Frame")
		top.BackgroundTransparency = 1
		top.Size = UDim2.new(1, 0, 0, 16)
		top.Parent = row

		local nameLbl = Instance.new("TextLabel")
		nameLbl.BackgroundTransparency = 1
		nameLbl.Size = UDim2.fromScale(0.65, 1)
		nameLbl.Text = if spec then spec.displayName else rarityId
		nameLbl.TextColor3 = Theme.getReadableRarityTextColor(rarityId, Theme.Colors.SurfaceElevated)
		nameLbl.Font = Theme.Fonts.Bold
		nameLbl.TextSize = 12
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.Parent = top

		local cntLbl = Instance.new("TextLabel")
		cntLbl.BackgroundTransparency = 1
		cntLbl.Position = UDim2.fromScale(0.65, 0)
		cntLbl.Size = UDim2.fromScale(0.35, 1)
		cntLbl.Text = "0 шт."
		cntLbl.TextColor3 = Theme.Colors.TextPrimary
		cntLbl.Font = Theme.Fonts.Bold
		cntLbl.TextSize = 12
		cntLbl.TextXAlignment = Enum.TextXAlignment.Right
		cntLbl.Parent = top

		local track, setProgress = UiWidgets.createProgressBar("Bar", 6, rarityColor)
		track.Position = UDim2.fromOffset(0, 20)
		track.Parent = row

		table.insert(rarityRows, {
			rarityId = rarityId,
			countLabel = cntLbl,
			setProgress = setProgress,
		})
	end

	-- 3. Current Equipment Summary
	local upgCard, upgBody = UiWidgets.createSectionCard(
		"UpgradesSnapshot",
		"Улучшения",
		3,
		nil,
		"Wrench",
		Theme.Colors.PrimaryAccent
	)
	upgCard.Parent = parentScroll

	local upgLbl = Instance.new("TextLabel")
	upgLbl.BackgroundTransparency = 1
	upgLbl.Size = UDim2.new(1, 0, 0, 0)
	upgLbl.AutomaticSize = Enum.AutomaticSize.Y
	upgLbl.TextWrapped = true
	upgLbl.Text = "—"
	upgLbl.TextColor3 = Theme.Colors.TextPrimary
	upgLbl.Font = Theme.Fonts.Bold
	upgLbl.TextSize = 14
	upgLbl.TextXAlignment = Enum.TextXAlignment.Left
	upgLbl.Parent = upgBody
	upgradesSummaryLabel = upgLbl

	-- 4. Codex — clean visual plate rarity examples
	local codexCard, codexBody = UiWidgets.createSectionCard(
		"CodexCard",
		"Редкости и цены",
		4,
		nil,
		"Plate",
		Theme.Colors.Info
	)
	codexCard.Parent = parentScroll

	local totalWeight = 0
	for _, rarityId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rarityId]
		if spec then
			totalWeight += spec.weight
		end
	end
	totalWeight = math.max(1, totalWeight)

	for idx, rarityId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rarityId]
		local ex = CODEX_EXAMPLES[rarityId]
		local rarityColor = Theme.getRarityColor(rarityId)
		local pct = if spec then (spec.weight / totalWeight) * 100 else 0
		local pctText = if math.abs(pct - math.round(pct)) < 0.05
			then string.format("%.0f%%", pct)
			else string.format("%.1f%%", pct)
		local priceRangeText = if spec
			then `{Theme.formatNumber(spec.minSellPrice)}–{Theme.formatCurrency(spec.maxSellPrice)}`
			else "0 ₽"

		local row = Instance.new("Frame")
		row.Name = `Codex_{rarityId}`
		row.BackgroundColor3 = Theme.Colors.SurfaceElevated
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, 0, 0, 0)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.LayoutOrder = idx
		Theme.addCorner(row, Theme.Radii.Small)
		Theme.addStroke(row, rarityColor, 1, 0.3)
		Theme.addPadding(row, 10, 12)
		row.Parent = codexBody

		local rowLayout = Instance.new("UIListLayout")
		rowLayout.FillDirection = Enum.FillDirection.Horizontal
		rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
		rowLayout.Padding = UDim.new(0, 10)
		rowLayout.Parent = row

		local infoBox = Instance.new("Frame")
		infoBox.Name = "InfoBox"
		infoBox.BackgroundTransparency = 1
		infoBox.Size = UDim2.new(1, -214, 0, 0)
		infoBox.AutomaticSize = Enum.AutomaticSize.Y
		infoBox.LayoutOrder = 1
		infoBox.Parent = row

		local infoLayout = Instance.new("UIListLayout")
		infoLayout.FillDirection = Enum.FillDirection.Vertical
		infoLayout.SortOrder = Enum.SortOrder.LayoutOrder
		infoLayout.Padding = UDim.new(0, 4)
		infoLayout.Parent = infoBox

		local headerLine = Instance.new("TextLabel")
		headerLine.BackgroundTransparency = 1
		headerLine.Size = UDim2.new(1, 0, 0, 18)
		headerLine.Text = `{if spec then spec.displayName else rarityId} · {pctText} · {priceRangeText}`
		headerLine.TextColor3 = Theme.getReadableRarityTextColor(rarityId, Theme.Colors.SurfaceElevated)
		headerLine.Font = Theme.Fonts.Bold
		headerLine.TextSize = 15
		headerLine.TextXAlignment = Enum.TextXAlignment.Left
		headerLine.TextTruncate = Enum.TextTruncate.AtEnd
		headerLine.LayoutOrder = 1
		headerLine.Parent = infoBox

		local plateSlot = Instance.new("Frame")
		plateSlot.Name = "ExamplePlateSlot"
		plateSlot.BackgroundTransparency = 1
		plateSlot.Size = UDim2.fromOffset(204, 48)
		plateSlot.LayoutOrder = 2
		plateSlot.Parent = row

		if ex then
			local strip = PlateCard.createGostPlateStrip(ex.letters, ex.digits, ex.region, true)
			strip.Size = UDim2.fromScale(1, 1)
			strip.Parent = plateSlot
		end

		table.insert(codexRows, {
			layout = rowLayout,
			infoBox = infoBox,
			plateSlot = plateSlot,
		})
	end

	parentScroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateResponsiveStatsLayout(parentScroll.AbsoluteSize.X - 28)
	end)
	updateResponsiveStatsLayout(parentScroll.AbsoluteSize.X - 28)
end

--- Updates all telemetry fields strictly from live ProfileSnapshot.
function StatsPage.render(
	snapshot: ProfileSnapshot,
	_autoRollActive: boolean,
	_isBusy: boolean,
	_isNearComputer: boolean?,
	_garageNumber: string?
)
	if not mounted then
		return
	end

	local stats = snapshot.stats
	local totalRolled = stats.totalRolled
	local rollSpendExact = totalRolled * EconomyConfig.ROLL_COST
	local collectionCount = #snapshot.plates

	if tileRolls then
		tileRolls.setValues(Theme.formatNumber(totalRolled), "")
	end
	if tileCollection then
		tileCollection.setValues(
			`{collectionCount} / {ProfileConfig.MAX_COLLECTION_SIZE}`,
			""
		)
	end
	if tileSold then
		tileSold.setValues(Theme.formatNumber(stats.totalSold), "")
	end
	if tileRollSpend then
		tileRollSpend.setValues(Theme.formatCurrency(rollSpendExact), "")
	end
	if tileEarned then
		tileEarned.setValues(Theme.formatCurrency(stats.totalEarned), "")
	end
	if tileTotalSpent then
		tileTotalSpent.setValues(Theme.formatCurrency(stats.totalSpent), "")
	end

	local rarityCounts: { [string]: number } = {}
	for _, plate in snapshot.plates do
		rarityCounts[plate.rarity] = (rarityCounts[plate.rarity] or 0) + 1
	end

	for _, row in rarityRows do
		local count = rarityCounts[row.rarityId] or 0
		local pct = if collectionCount > 0 then math.round((count / collectionCount) * 100) else 0
		row.countLabel.Text = `{count} шт. ({pct}%)`
		row.setProgress(if collectionCount > 0 then (count / collectionCount) else 0)
	end

	if upgradesSummaryLabel then
		local arText = if snapshot.unlocks.autoRoll and snapshot.upgrades.autoRoll >= 1
			then `Ур. {snapshot.upgrades.autoRoll} / {EconomyConfig.MAX_AUTO_ROLL_LEVEL}`
			else "Закрыто"
		local asText = if snapshot.unlocks.autoSell and snapshot.upgrades.autoSell >= 1
			then `Ур. {snapshot.upgrades.autoSell} / {EconomyConfig.MAX_AUTO_SELL_LEVEL}`
			else "Закрыто"

		upgradesSummaryLabel.Text = `×{snapshot.upgrades.multiRoll} · Авто: {arText} · Скупщик: {asText}`
	end
end

return StatsPage
