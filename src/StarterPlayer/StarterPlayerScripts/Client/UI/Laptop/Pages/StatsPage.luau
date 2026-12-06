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
		ruleText = "Базовые гражданские сочетания без парных цифр/букв, круглых чисел и последовательностей.",
	},
	Uncommon = {
		letters = "АМН",
		digits = "300",
		region = "77",
		ruleText = "Круглые сотни (100-900), круглые десятки (010-090), парные цифры (449) или парные буквы.",
	},
	Rare = {
		letters = "КСТ",
		digits = "505",
		region = "177",
		ruleText = "Зеркальные цифры (505), последовательность (123, 789, 321), первая десятка (001-009) или круглые с парными буквами.",
	},
	Epic = {
		letters = "ВМР",
		digits = "777",
		region = "777",
		ruleText = "Три одинаковые цифры (777), три одинаковые буквы (ООО), либо первая десятка (001-009) с парными буквами.",
	},
	Legendary = {
		letters = "ААА",
		digits = "777",
		region = "77",
		ruleText = "Три одинаковые буквы + три одинаковые цифры (или 001/007/777), либо три одинаковые цифры + парные буквы на 1-3/2-3 местах.",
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

	local icon = UiIcons.create(uiIconKey, 24, accentColor)
	icon.AnchorPoint = Vector2.new(1, 0)
	icon.Position = UDim2.new(1, -10, 0, 8)
	icon.Parent = tile

	local inner = Instance.new("Frame")
	inner.Name = "Content"
	inner.BackgroundTransparency = 1
	inner.Position = UDim2.fromOffset(16, 8)
	inner.Size = UDim2.new(1, -42, 1, -16)
	inner.Parent = tile

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 14)
	title.Text = titleText
	title.TextColor3 = Theme.Colors.TextMuted
	title.Font = Theme.Fonts.SemiBold
	title.TextSize = 11
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Parent = inner

	local val = Instance.new("TextLabel")
	val.Name = "Value"
	val.BackgroundTransparency = 1
	val.Position = UDim2.fromOffset(0, 18)
	val.Size = UDim2.new(1, 0, 0, 24)
	val.Text = "—"
	val.TextColor3 = Theme.Colors.TextPrimary
	val.Font = Theme.Fonts.Bold
	val.TextSize = 17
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
		"Отчёт по профилю",
		1,
		"Реальные серверные данные о крутках, затратах и доходах с продаж.",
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

	local tRolls = createPngStatTile("TotalRollsTile", "Выполнено круток", Theme.Colors.Info, 1, "icon_roll_press")
	tRolls.frame.Parent = grid
	tileRolls = tRolls

	local tCol = createPngStatTile("InCollectionTile", "Номеров в коллекции", Theme.Colors.PrimaryAccent, 2, "icon_garage_box")
	tCol.frame.Parent = grid
	tileCollection = tCol

	local tSold = createPngStatTile("TotalSoldTile", "Продано номеров", Theme.Colors.Success, 3, "icon_autosell_tag")
	tSold.frame.Parent = grid
	tileSold = tSold

	local tSpend = createPngStatTile("RollSpendTile", "Затраты на крутки", Theme.Colors.Warning, 4, "icon_auto_turbo")
	tSpend.frame.Parent = grid
	tileRollSpend = tSpend

	local tEarn = createPngStatTile("SalesIncomeTile", "Доход от продаж", Theme.Colors.AccentAmber, 5, "icon_coin_rub")
	tEarn.frame.Parent = grid
	tileEarned = tEarn

	local tTotal = createPngStatTile("AllSpentTile", "Все траты (вкл. апгрейды)", Theme.Colors.Danger, 6, "icon_upgrade_wrench")
	tTotal.frame.Parent = grid
	tileTotalSpent = tTotal

	-- 2. Rarity Distribution in Collection
	local rarityCard, rarityBody = UiWidgets.createSectionCard(
		"RarityBreakdown",
		"Распределение коллекции по редкостям",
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
		"Текущие уровни оборудования",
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
	upgLbl.Font = Theme.Fonts.SemiBold
	upgLbl.TextSize = 12
	upgLbl.TextXAlignment = Enum.TextXAlignment.Left
	upgLbl.Parent = upgBody
	upgradesSummaryLabel = upgLbl

	-- 4. Codex ("Кодекс комбинаций") — PlateEvaluator + EconomyConfig, no wall income / special series
	local perTagPct = math.round(EconomyConfig.TRAIT_BONUS_PER_TAG * 100)
	local maxBonusPct = math.round(EconomyConfig.MAX_TRAIT_BONUS * 100)
	local codexCard, codexBody = UiWidgets.createSectionCard(
		"CodexCard",
		"Кодекс комбинаций (ГОСТ Р 50577)",
		4,
		`Редкость определяется сочетанием букв и цифр. Каждый дополнительный признак добавляет +{perTagPct}% к цене продажи (до +{maxBonusPct}%).`,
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
		local basePrice = if spec then spec.sellPrice else 0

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
		headerLine.Text = `{if spec then spec.displayName else rarityId} · Шанс {pctText} · База {Theme.formatCurrency(basePrice)}`
		headerLine.TextColor3 = Theme.getReadableRarityTextColor(rarityId, Theme.Colors.SurfaceElevated)
		headerLine.Font = Theme.Fonts.Bold
		headerLine.TextSize = 12
		headerLine.TextXAlignment = Enum.TextXAlignment.Left
		headerLine.TextTruncate = Enum.TextTruncate.AtEnd
		headerLine.LayoutOrder = 1
		headerLine.Parent = infoBox

		local ruleLbl = Instance.new("TextLabel")
		ruleLbl.BackgroundTransparency = 1
		ruleLbl.Size = UDim2.new(1, 0, 0, 0)
		ruleLbl.AutomaticSize = Enum.AutomaticSize.Y
		ruleLbl.TextWrapped = true
		ruleLbl.Text = if ex then ex.ruleText else ""
		ruleLbl.TextColor3 = Theme.Colors.TextSecondary
		ruleLbl.Font = Theme.Fonts.Regular
		ruleLbl.TextSize = 11
		ruleLbl.TextXAlignment = Enum.TextXAlignment.Left
		ruleLbl.LayoutOrder = 2
		ruleLbl.Parent = infoBox

		if ex then
			local eval = PlateEvaluator.evaluate(ex.letters, ex.digits, ex.region)
			local tagText = if #eval.tags > 0 then table.concat(eval.tags, " · ") else "Без бонусных признаков"
			local exTagLbl = Instance.new("TextLabel")
			exTagLbl.BackgroundTransparency = 1
			exTagLbl.Size = UDim2.new(1, 0, 0, 0)
			exTagLbl.AutomaticSize = Enum.AutomaticSize.Y
			exTagLbl.TextWrapped = true
			exTagLbl.Text = `Пример: {tagText}`
			exTagLbl.TextColor3 = Theme.Colors.TextMuted
			exTagLbl.Font = Theme.Fonts.SemiBold
			exTagLbl.TextSize = 10
			exTagLbl.TextXAlignment = Enum.TextXAlignment.Left
			exTagLbl.LayoutOrder = 3
			exTagLbl.Parent = infoBox
		end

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

	local lettersLbl = Instance.new("TextLabel")
	lettersLbl.Name = "AllowedLettersInfo"
	lettersLbl.BackgroundColor3 = Theme.Colors.SurfaceMuted
	lettersLbl.BorderSizePixel = 0
	lettersLbl.Size = UDim2.new(1, 0, 0, 0)
	lettersLbl.AutomaticSize = Enum.AutomaticSize.Y
	lettersLbl.TextWrapped = true
	lettersLbl.Text = `Допустимые буквы ГОСТ (12): {table.concat(PlateConfig.ALLOWED_LETTERS, ", ")} · Стеллаж: до {ProfileConfig.MAX_RACK_SLOTS} номеров, Стена славы: до {ProfileConfig.MAX_WALL_SLOTS} номеров.`
	lettersLbl.TextColor3 = Theme.Colors.TextSecondary
	lettersLbl.Font = Theme.Fonts.SemiBold
	lettersLbl.TextSize = 11
	lettersLbl.TextXAlignment = Enum.TextXAlignment.Left
	lettersLbl.LayoutOrder = 99
	Theme.addCorner(lettersLbl, Theme.Radii.Small)
	Theme.addPadding(lettersLbl, 8, 10)
	lettersLbl.Parent = codexBody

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
		tileRolls.setValues(Theme.formatNumber(totalRolled), "Всего сгенерировано номеров")
	end
	if tileCollection then
		tileCollection.setValues(
			`{collectionCount} / {ProfileConfig.MAX_COLLECTION_SIZE}`,
			"На складе и в гараже"
		)
	end
	if tileSold then
		tileSold.setValues(Theme.formatNumber(stats.totalSold), "Ручные и автопродажи")
	end
	if tileRollSpend then
		tileRollSpend.setValues(Theme.formatCurrency(rollSpendExact), `{Theme.formatCurrency(EconomyConfig.ROLL_COST)} за попытку`)
	end
	if tileEarned then
		tileEarned.setValues(Theme.formatCurrency(stats.totalEarned), "Суммарный доход профиля")
	end
	if tileTotalSpent then
		tileTotalSpent.setValues(Theme.formatCurrency(stats.totalSpent), "Крутки + модернизация бокса")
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

		upgradesSummaryLabel.Text = table.concat({
			`- Мультикрутка (Пресс): Ур. {snapshot.upgrades.multiRoll} / {EconomyConfig.MAX_MULTI_ROLL_LEVEL} (до ×{snapshot.upgrades.multiRoll})`,
			`- Автокрутка (Автолиния): {arText}`,
			`- Автопродажа (Скупщик): {asText}`,
			`- Профиль создан: {os.date("%d.%m.%Y %H:%M", stats.createdAt)}`,
		}, "\n")
	end
end

return StatsPage
