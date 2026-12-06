--!strict
--[[
	CollectionPage: Full plate catalog ("Коллекция") with rarity filtering,
	sorting, plate detail inspector (region, traits, placement, lock state),
	placement/removal triggers, and server-estimated confirmed manual sale.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)
local PlateEvaluator = require(PlatesFolder:WaitForChild("PlateEvaluator") :: ModuleScript)

local Theme = require(script.Parent.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent.Parent:WaitForChild("Components")
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)
local PlateCard = require(ComponentsFolder:WaitForChild("PlateCard") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord
type SlotKind = GameTypes.SlotKind

export type SortMode = "Newest" | "Rarity" | "Placed" | "Value"

export type SellEstimateInfo = {
	plateId: string,
	sellPrice: number?,
	canSell: boolean,
	blockReason: string?,
}

export type CollectionCallbacks = {
	onRequestSellEstimate: (plateId: string) -> (),
	onRequestSellPlate: (plate: PlateRecord, estimatedPrice: number) -> (),
	onToggleLock: (plateId: string, locked: boolean) -> (),
	onPlacePlate: (plateId: string, slotKind: SlotKind) -> (),
	onMovePlate: (plateId: string, targetKind: SlotKind) -> (),
	onRemoveFromGarage: (plateId: string) -> (),
}

local RARITY_RANK: { [string]: number } = {
	Common = 1,
	Uncommon = 2,
	Rare = 3,
	Epic = 4,
	Legendary = 5,
}

local FILTER_ITEMS: { { id: string, label: string } } = {
	{ id = "All", label = "Все" },
	{ id = "Common", label = "Обычн." },
	{ id = "Uncommon", label = "Необычн." },
	{ id = "Rare", label = "Редкие" },
	{ id = "Epic", label = "Эпич." },
	{ id = "Legendary", label = "Легенд." },
}

local SORT_ITEMS: { { id: SortMode, label: string } } = {
	{ id = "Newest", label = "Новые" },
	{ id = "Rarity", label = "Редкость" },
	{ id = "Placed", label = "В гараже" },
	{ id = "Value", label = "Цена" },
}

local CollectionPage = {}

local callbacks: CollectionCallbacks? = nil
local mounted = false

local activeFilter = "All"
local activeSort: SortMode = "Newest"
local searchQuery = ""
local selectedPlateId: string? = nil
local cachedSnapshot: ProfileSnapshot? = nil
local cachedBusy = false
local cachedEstimate: SellEstimateInfo? = nil
local lastCatalogKey = ""

local filterButtons: { [string]: UiWidgets.ButtonHandle } = {}
local sortButtons: { [SortMode]: UiWidgets.ButtonHandle } = {}
local countHeaderLabel: TextLabel? = nil
local gridFrame: Frame? = nil
local emptyGridLabel: TextLabel? = nil

-- Inspector widgets
local inspectorEmptyLabel: TextLabel? = nil
local inspectorBody: Frame? = nil
local inspectorStripSlot: Frame? = nil
local inspectorMetaLabel: TextLabel? = nil
local inspectorPlaceBtn: UiWidgets.ButtonHandle? = nil
local inspectorWallBtn: UiWidgets.ButtonHandle? = nil
local inspectorLockBtn: UiWidgets.ButtonHandle? = nil
local inspectorSellBtn: UiWidgets.ButtonHandle? = nil

local function getLocalDisplayPrice(plate: PlateRecord): number
	local eval = PlateEvaluator.evaluate(plate.letters, plate.digits, plate.region)
	local bonusCount = math.max(0, #eval.tags - 1)
	return EconomyConfig.getPlateSellPrice(plate.rarity, 0, false, bonusCount) or 0
end

local function findPlateById(plates: { PlateRecord }, id: string?): PlateRecord?
	if not id then
		return nil
	end
	for _, plate in plates do
		if plate.id == id then
			return plate
		end
	end
	return nil
end

local function updateFilterAndSortVisuals(plates: { PlateRecord })
	local counts: { [string]: number } = { All = #plates }
	for _, p in plates do
		counts[p.rarity] = (counts[p.rarity] or 0) + 1
	end

	for _, item in FILTER_ITEMS do
		local btn = filterButtons[item.id]
		if btn then
			local isSel = (activeFilter == item.id)
			local cnt = counts[item.id] or 0
			local accent = if item.id == "All" then Theme.Colors.Primary else Theme.getRarityColor(item.id)
			btn.setStyle(
				`{item.label} ({cnt})`,
				if isSel then accent else Theme.Colors.SurfaceMuted,
				if isSel and item.id ~= "All" then Theme.Colors.TextDark elseif isSel then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary,
				if isSel then accent else Theme.Colors.Border,
				true
			)
		end
	end

	for _, item in SORT_ITEMS do
		local btn = sortButtons[item.id]
		if btn then
			local isSel = (activeSort == item.id)
			btn.setStyle(
				item.label,
				if isSel then Theme.Colors.Primary else Theme.Colors.SurfaceMuted,
				if isSel then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary,
				if isSel then Theme.Colors.Info else Theme.Colors.Border,
				true
			)
		end
	end
end

local function refreshInspector()
	if
		not cachedSnapshot
		or not inspectorEmptyLabel
		or not inspectorBody
		or not inspectorStripSlot
		or not inspectorMetaLabel
		or not inspectorPlaceBtn
		or not inspectorWallBtn
		or not inspectorLockBtn
		or not inspectorSellBtn
	then
		return
	end

	local plate = findPlateById(cachedSnapshot.plates, selectedPlateId)
	if not plate then
		selectedPlateId = nil
		inspectorEmptyLabel.Visible = true
		inspectorBody.Visible = false
		return
	end

	inspectorEmptyLabel.Visible = false
	inspectorBody.Visible = true

	for _, child in inspectorStripSlot:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local strip = PlateCard.createGostPlateStrip(plate.letters, plate.digits, plate.region, false, true, plate.plateType)
	strip.Parent = inspectorStripSlot

	local raritySpec = EconomyConfig.RARITIES[plate.rarity]
	local rarityName = if raritySpec then raritySpec.displayName else plate.rarity
	local regionName = PlateFormatter.getRegionName(plate.region)
	local eval = PlateEvaluator.evaluate(plate.letters, plate.digits, plate.region)
	local traitsStr = if #eval.tags > 0 then table.concat(eval.tags, ", ") else "Стандартная комбинация"
	local dateText = os.date("%d.%m.%Y %H:%M", plate.rolledAt)

	local placementText = "На складе (в коллекции)"
	if plate.placement then
		placementText = if plate.placement.kind == "Wall"
			then `Стена славы · место №{plate.placement.slot}`
			else `Гаражный стеллаж · слот №{plate.placement.slot}`
	end

	local estText = "Запрос оценки сервера..."
	local estPrice = getLocalDisplayPrice(plate)
	local serverCanSell = (plate.placement == nil) and (plate.locked ~= true)
	local blockMsg: string? = nil

	if plate.placement ~= nil then
		blockMsg = "Для продажи сначала нажмите «На склад»"
	elseif plate.locked == true then
		blockMsg = "Номер защищён от продажи (снимите замок)"
	end

	if cachedEstimate and cachedEstimate.plateId == plate.id then
		if cachedEstimate.sellPrice then
			estPrice = cachedEstimate.sellPrice
		end
		serverCanSell = cachedEstimate.canSell
		if not cachedEstimate.canSell then
			if cachedEstimate.blockReason == "PlateIsPlacedInGarage" or cachedEstimate.blockReason == "PlacedInGarage" then
				blockMsg = "Для продажи сначала нажмите «На склад»"
			elseif cachedEstimate.blockReason == "PlateIsLocked" or cachedEstimate.blockReason == "PlateLocked" then
				blockMsg = "Номер защищён от продажи (снимите замок)"
			else
				blockMsg = "Продажа временно недоступна"
			end
		else
			blockMsg = nil
		end
		estText = Theme.formatCurrency(estPrice)
	else
		estText = `~{Theme.formatCurrency(estPrice)} (проверка...)`
	end

	inspectorMetaLabel.Text = table.concat({
		`Номер: {PlateFormatter.formatFull(plate.letters, plate.digits, plate.region)}`,
		`Регион: {plate.region} — {regionName}`,
		`Редкость: {rarityName} ({traitsStr})`,
		`Размещение: {placementText}`,
		`Получен: {dateText}`,
		`Оценка продажи: {estText}`,
	}, "\n")

	if plate.placement then
		local moveLabel = if plate.placement.kind == "Rack" then "Повесить на стену" else "Положить на стеллаж"
		local moveBg = if plate.placement.kind == "Rack" then Theme.Colors.InfoBg else Theme.Colors.SurfaceElevated
		local moveText = if plate.placement.kind == "Rack" then Theme.Colors.Info else Theme.Colors.TextPrimary
		local moveBorder = if plate.placement.kind == "Rack" then Theme.Colors.Info else Theme.Colors.BorderLight

		inspectorPlaceBtn.setStyle(moveLabel, moveBg, moveText, moveBorder, not cachedBusy)
		inspectorWallBtn.button.Visible = true
		inspectorWallBtn.setStyle(
			"На склад",
			Theme.Colors.SurfaceMuted,
			Theme.Colors.TextSecondary,
			Theme.Colors.Border,
			not cachedBusy
		)
	else
		inspectorPlaceBtn.setStyle(
			"Положить на стеллаж",
			Theme.Colors.SurfaceElevated,
			Theme.Colors.TextPrimary,
			Theme.Colors.BorderLight,
			not cachedBusy
		)
		inspectorWallBtn.button.Visible = true
		inspectorWallBtn.setStyle(
			"Повесить на стену",
			Theme.Colors.InfoBg,
			Theme.Colors.Info,
			Theme.Colors.Info,
			not cachedBusy
		)
	end

	local isLocked = plate.locked == true
	inspectorLockBtn.setStyle(
		if isLocked then "Снять замок" else "Защитить замком",
		if isLocked then Theme.Colors.WarningBg else Theme.Colors.SurfaceElevated,
		if isLocked then Theme.Colors.AccentAmber else Theme.Colors.TextSecondary,
		if isLocked then Theme.Colors.AccentAmber else Theme.Colors.Border,
		not cachedBusy
	)

	if not serverCanSell then
		inspectorSellBtn.setStyle(
			blockMsg or "Продажа заблокирована",
			Theme.Colors.LockedBg,
			Theme.Colors.TextMuted,
			Theme.Colors.Border,
			false
		)
	elseif cachedBusy then
		inspectorSellBtn.setStyle(
			"Выполнение...",
			Theme.Colors.SurfaceElevated,
			Theme.Colors.TextMuted,
			Theme.Colors.Border,
			false
		)
	else
		inspectorSellBtn.setStyle(
			`Продать за {Theme.formatCurrency(estPrice)}`,
			Theme.Colors.Danger,
			Theme.Colors.TextPrimary,
			Theme.Colors.Danger,
			true
		)
	end
end

local function rebuildCatalog()
	if not cachedSnapshot or not gridFrame or not emptyGridLabel or not countHeaderLabel then
		return
	end

	local plates = cachedSnapshot.plates
	updateFilterAndSortVisuals(plates)

	local filtered: { PlateRecord } = {}
	local q = string.lower(searchQuery)
	for _, plate in plates do
		if activeFilter == "All" or plate.rarity == activeFilter then
			if #q == 0 then
				table.insert(filtered, plate)
			else
				local full = string.lower(PlateFormatter.formatFull(plate.letters, plate.digits, plate.region))
				local regName = string.lower(PlateFormatter.getRegionName(plate.region))
				if string.find(full, q, 1, true) or string.find(regName, q, 1, true) then
					table.insert(filtered, plate)
				end
			end
		end
	end

	table.sort(filtered, function(a: PlateRecord, b: PlateRecord): boolean
		if activeSort == "Rarity" then
			local ra = RARITY_RANK[a.rarity] or 0
			local rb = RARITY_RANK[b.rarity] or 0
			if ra ~= rb then
				return ra > rb
			end
		elseif activeSort == "Placed" then
			local pa = if a.placement then 1 else 0
			local pb = if b.placement then 1 else 0
			if pa ~= pb then
				return pa > pb
			end
		elseif activeSort == "Value" then
			local va = getLocalDisplayPrice(a)
			local vb = getLocalDisplayPrice(b)
			if va ~= vb then
				return va > vb
			end
		end
		if a.rolledAt ~= b.rolledAt then
			return a.rolledAt > b.rolledAt
		end
		return a.id > b.id
	end)

	countHeaderLabel.Text = `Показано: {#filtered} · Всего в коллекции: {#plates} / {ProfileConfig.MAX_COLLECTION_SIZE}`

	local keyParts: { string } = { activeFilter, activeSort, searchQuery, selectedPlateId or "none" }
	for _, p in filtered do
		local placed = if p.placement then `{p.placement.kind}{p.placement.slot}` else "-"
		table.insert(keyParts, `{p.id}:{tostring(p.locked == true)}:{placed}`)
	end
	local nextKey = table.concat(keyParts, "|")
	if nextKey == lastCatalogKey then
		refreshInspector()
		return
	end
	lastCatalogKey = nextKey

	for _, child in gridFrame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	if #filtered == 0 then
		emptyGridLabel.Visible = true
		gridFrame.Visible = false
	else
		emptyGridLabel.Visible = false
		gridFrame.Visible = true

		for idx, plate in filtered do
			local cardFrame, _ = PlateCard.create({
				plate = plate,
				compact = true,
				selected = (plate.id == selectedPlateId),
				layoutOrder = idx,
				onClick = function(clickedPlate: PlateRecord)
					selectedPlateId = clickedPlate.id
					cachedEstimate = nil
					rebuildCatalog()
					if callbacks then
						callbacks.onRequestSellEstimate(clickedPlate.id)
					end
				end,
			})
			cardFrame.Parent = gridFrame
		end
	end

	refreshInspector()
end

--- Mounts CollectionPage inside `parentScroll`.
function CollectionPage.mount(parentScroll: ScrollingFrame, cb: CollectionCallbacks)
	if mounted then
		return
	end
	mounted = true
	callbacks = cb

	-- 1. Filter, Search & Sort Card
	local filterCard, filterBody = UiWidgets.createSectionCard(
		"CollectionFilters",
		"Каталог, поиск и фильтрация номеров",
		1,
		nil,
		"Filter",
		Theme.Colors.Info
	)
	filterCard.Parent = parentScroll

	local searchBox = Instance.new("TextBox")
	searchBox.Name = "PlateSearchBox"
	searchBox.BackgroundColor3 = Theme.Colors.SurfaceMuted
	searchBox.BorderSizePixel = 0
	searchBox.Size = UDim2.new(1, 0, 0, 34)
	searchBox.PlaceholderText = "Поиск по номеру или региону (например: А777АА, 77, Москва)..."
	searchBox.PlaceholderColor3 = Theme.Colors.TextMuted
	searchBox.Text = ""
	searchBox.TextColor3 = Theme.Colors.TextPrimary
	searchBox.Font = Theme.Fonts.SemiBold
	searchBox.TextSize = 12
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.ClearTextOnFocus = false
	searchBox.LayoutOrder = 0
	Theme.addCorner(searchBox, Theme.Radii.Small)
	Theme.addStroke(searchBox, Theme.Colors.Border, 1, 0.2)
	Theme.addPadding(searchBox, 4, 10)
	searchBox.Parent = filterBody
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		searchQuery = searchBox.Text
		rebuildCatalog()
	end)

	local countLbl = Instance.new("TextLabel")
	countLbl.BackgroundTransparency = 1
	countLbl.Size = UDim2.new(1, 0, 0, 16)
	countLbl.Text = "Загрузка коллекции..."
	countLbl.TextColor3 = Theme.Colors.TextSecondary
	countLbl.Font = Theme.Fonts.SemiBold
	countLbl.TextSize = 11
	countLbl.TextXAlignment = Enum.TextXAlignment.Left
	countLbl.LayoutOrder = 1
	countLbl.Parent = filterBody
	countHeaderLabel = countLbl

	local filterScroll = Instance.new("ScrollingFrame")
	filterScroll.Name = "RarityFilters"
	filterScroll.BackgroundTransparency = 1
	filterScroll.BorderSizePixel = 0
	filterScroll.Size = UDim2.new(1, 0, 0, 32)
	filterScroll.CanvasSize = UDim2.fromOffset(0, 0)
	filterScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	filterScroll.ScrollingDirection = Enum.ScrollingDirection.X
	filterScroll.ScrollBarThickness = 2
	filterScroll.LayoutOrder = 2
	filterScroll.Parent = filterBody

	local fLayout = Instance.new("UIListLayout")
	fLayout.FillDirection = Enum.FillDirection.Horizontal
	fLayout.SortOrder = Enum.SortOrder.LayoutOrder
	fLayout.Padding = UDim.new(0, 6)
	fLayout.Parent = filterScroll

	for idx, item in FILTER_ITEMS do
		local btn = UiWidgets.createButton({
			name = `Filter_{item.id}`,
			text = item.label,
			size = UDim2.fromOffset(92, 28),
			bgColor = Theme.Colors.SurfaceMuted,
			textColor = Theme.Colors.TextSecondary,
			textSize = 11,
			layoutOrder = idx,
		})
		btn.button.Parent = filterScroll
		btn.button.Activated:Connect(function()
			activeFilter = item.id
			rebuildCatalog()
		end)
		filterButtons[item.id] = btn
	end

	local sortScroll = Instance.new("ScrollingFrame")
	sortScroll.Name = "SortBar"
	sortScroll.BackgroundTransparency = 1
	sortScroll.BorderSizePixel = 0
	sortScroll.Size = UDim2.new(1, 0, 0, 30)
	sortScroll.CanvasSize = UDim2.fromOffset(0, 0)
	sortScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	sortScroll.ScrollingDirection = Enum.ScrollingDirection.X
	sortScroll.ScrollBarThickness = 2
	sortScroll.LayoutOrder = 3
	sortScroll.Parent = filterBody

	local sLayout = Instance.new("UIListLayout")
	sLayout.FillDirection = Enum.FillDirection.Horizontal
	sLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sLayout.Padding = UDim.new(0, 6)
	sLayout.Parent = sortScroll

	for idx, item in SORT_ITEMS do
		local btn = UiWidgets.createButton({
			name = `Sort_{item.id}`,
			text = item.label,
			size = UDim2.fromOffset(88, 26),
			bgColor = Theme.Colors.SurfaceMuted,
			textColor = Theme.Colors.TextSecondary,
			textSize = 11,
			layoutOrder = idx,
		})
		btn.button.Parent = sortScroll
		btn.button.Activated:Connect(function()
			activeSort = item.id
			rebuildCatalog()
		end)
		sortButtons[item.id] = btn
	end

	-- 2. Selected Plate Inspector Card
	local inspCard, inspBody = UiWidgets.createSectionCard(
		"PlateInspector",
		"Инспектор выбранного номера",
		2,
		nil,
		"Plate",
		Theme.Colors.AccentAmber
	)
	inspCard.Parent = parentScroll

	local inspEmpty = Instance.new("TextLabel")
	inspEmpty.BackgroundColor3 = Theme.Colors.SurfaceMuted
	inspEmpty.Size = UDim2.new(1, 0, 0, 46)
	inspEmpty.Text = "Нажмите на любой номер ниже, чтобы увидеть детали, размещение и продажу."
	inspEmpty.TextColor3 = Theme.Colors.TextMuted
	inspEmpty.Font = Theme.Fonts.SemiBold
	inspEmpty.TextSize = 11
	inspEmpty.TextWrapped = true
	inspEmpty.BorderSizePixel = 0
	inspEmpty.LayoutOrder = 1
	Theme.addCorner(inspEmpty, Theme.Radii.Small)
	inspEmpty.Parent = inspBody
	inspectorEmptyLabel = inspEmpty

	local inspContent = Instance.new("Frame")
	inspContent.Name = "InspectorContent"
	inspContent.BackgroundTransparency = 1
	inspContent.Size = UDim2.new(1, 0, 0, 0)
	inspContent.AutomaticSize = Enum.AutomaticSize.Y
	inspContent.Visible = false
	inspContent.LayoutOrder = 2
	inspContent.Parent = inspBody
	inspectorBody = inspContent

	local inspLayout = Instance.new("UIListLayout")
	inspLayout.FillDirection = Enum.FillDirection.Vertical
	inspLayout.SortOrder = Enum.SortOrder.LayoutOrder
	inspLayout.Padding = UDim.new(0, 8)
	inspLayout.Parent = inspContent

	local stripSlot = Instance.new("Frame")
	stripSlot.Name = "StripSlot"
	stripSlot.BackgroundTransparency = 1
	stripSlot.Size = UDim2.new(1, 0, 0, 84)
	stripSlot.LayoutOrder = 1
	stripSlot.Parent = inspContent
	local stripConstraint = Instance.new("UISizeConstraint")
	stripConstraint.MaxSize = Vector2.new(390, 84)
	stripConstraint.Parent = stripSlot
	inspectorStripSlot = stripSlot

	local metaLbl = Instance.new("TextLabel")
	metaLbl.Name = "MetaInfo"
	metaLbl.BackgroundTransparency = 1
	metaLbl.Size = UDim2.new(1, 0, 0, 0)
	metaLbl.AutomaticSize = Enum.AutomaticSize.Y
	metaLbl.TextWrapped = true
	metaLbl.Text = ""
	metaLbl.TextColor3 = Theme.Colors.TextPrimary
	metaLbl.Font = Theme.Fonts.SemiBold
	metaLbl.TextSize = 12
	metaLbl.TextXAlignment = Enum.TextXAlignment.Left
	metaLbl.LayoutOrder = 2
	metaLbl.Parent = inspContent
	inspectorMetaLabel = metaLbl

	local actionRow1 = Instance.new("Frame")
	actionRow1.BackgroundTransparency = 1
	actionRow1.Size = UDim2.new(1, 0, 0, 34)
	actionRow1.LayoutOrder = 3
	actionRow1.Parent = inspContent

	local r1Layout = Instance.new("UIListLayout")
	r1Layout.FillDirection = Enum.FillDirection.Horizontal
	r1Layout.SortOrder = Enum.SortOrder.LayoutOrder
	r1Layout.Padding = UDim.new(0, 8)
	r1Layout.Parent = actionRow1

	local placeBtn = UiWidgets.createButton({
		name = "PlaceOrRemoveBtn",
		text = "На стеллаж",
		size = UDim2.new(0.33, -5, 1, 0),
		textSize = 11,
		iconKind = "Rack",
		layoutOrder = 1,
	})
	placeBtn.button.Parent = actionRow1
	placeBtn.button.Activated:Connect(function()
		if not callbacks or not cachedSnapshot or not selectedPlateId then
			return
		end
		local plate = findPlateById(cachedSnapshot.plates, selectedPlateId)
		if not plate then
			return
		end
		if plate.placement then
			local targetKind: SlotKind = if plate.placement.kind == "Rack" then "Wall" else "Rack"
			callbacks.onMovePlate(plate.id, targetKind)
		else
			callbacks.onPlacePlate(plate.id, "Rack")
		end
	end)
	inspectorPlaceBtn = placeBtn

	local wallBtn = UiWidgets.createButton({
		name = "PlaceWallBtn",
		text = "Повесить на стену",
		size = UDim2.new(0.33, -5, 1, 0),
		textSize = 11,
		iconKind = "Wall",
		layoutOrder = 2,
	})
	wallBtn.button.Parent = actionRow1
	wallBtn.button.Activated:Connect(function()
		if not callbacks or not cachedSnapshot or not selectedPlateId then
			return
		end
		local plate = findPlateById(cachedSnapshot.plates, selectedPlateId)
		if not plate then
			return
		end
		if plate.placement then
			callbacks.onRemoveFromGarage(plate.id)
		else
			callbacks.onPlacePlate(plate.id, "Wall")
		end
	end)
	inspectorWallBtn = wallBtn

	local lockBtn = UiWidgets.createButton({
		name = "ToggleLockBtn",
		text = "Защитить",
		size = UDim2.new(0.34, -4, 1, 0),
		textSize = 11,
		iconKind = "Key",
		layoutOrder = 3,
	})
	lockBtn.button.Parent = actionRow1
	lockBtn.button.Activated:Connect(function()
		if not callbacks or not cachedSnapshot or not selectedPlateId then
			return
		end
		local plate = findPlateById(cachedSnapshot.plates, selectedPlateId)
		if plate then
			callbacks.onToggleLock(plate.id, plate.locked ~= true)
		end
	end)
	inspectorLockBtn = lockBtn

	local sellBtn = UiWidgets.createButton({
		name = "SellSelectedBtn",
		text = "Продать номер",
		size = UDim2.new(1, 0, 0, 42),
		bgColor = Theme.Colors.Danger,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.Danger,
		textSize = 13,
		iconKind = "Sell",
		layoutOrder = 4,
	})
	sellBtn.button.Parent = inspContent
	sellBtn.button.Activated:Connect(function()
		if not callbacks or not cachedSnapshot or not selectedPlateId then
			return
		end
		local plate = findPlateById(cachedSnapshot.plates, selectedPlateId)
		if not plate then
			return
		end
		local price = if cachedEstimate and cachedEstimate.plateId == plate.id and cachedEstimate.sellPrice
			then cachedEstimate.sellPrice
			else getLocalDisplayPrice(plate)
		callbacks.onRequestSellPlate(plate, price)
	end)
	inspectorSellBtn = sellBtn

	-- 3. Catalog Grid Card
	local listCard, listBody = UiWidgets.createSectionCard("CollectionGridCard", "Номера в наличии", 3, nil, "Garage", Theme.Colors.Success)
	listCard.Parent = parentScroll

	local emptyLbl = Instance.new("TextLabel")
	emptyLbl.BackgroundColor3 = Theme.Colors.SurfaceMuted
	emptyLbl.Size = UDim2.new(1, 0, 0, 64)
	emptyLbl.Text = "Номера по выбранному фильтру отсутствуют."
	emptyLbl.TextColor3 = Theme.Colors.TextMuted
	emptyLbl.Font = Theme.Fonts.SemiBold
	emptyLbl.TextSize = 12
	emptyLbl.BorderSizePixel = 0
	emptyLbl.LayoutOrder = 1
	Theme.addCorner(emptyLbl, Theme.Radii.Small)
	emptyLbl.Parent = listBody
	emptyGridLabel = emptyLbl

	local grid = Instance.new("Frame")
	grid.Name = "PlateGrid"
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.new(1, 0, 0, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.Visible = false
	grid.LayoutOrder = 2
	grid.Parent = listBody

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(236, 132)
	gridLayout.CellPadding = UDim2.fromOffset(10, 10)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid
	gridFrame = grid
end

--- Stores server sell estimate for the currently selected plate and refreshes inspector.
function CollectionPage.setServerSellEstimate(estimate: SellEstimateInfo)
	cachedEstimate = estimate
	refreshInspector()
end

--- Updates catalog and inspector whenever profile state changes.
function CollectionPage.render(snapshot: ProfileSnapshot, _autoRollActive: boolean, isBusy: boolean)
	if not mounted then
		return
	end
	cachedSnapshot = snapshot
	cachedBusy = isBusy

	if selectedPlateId and not findPlateById(snapshot.plates, selectedPlateId) then
		selectedPlateId = nil
		cachedEstimate = nil
	end

	rebuildCatalog()
end

return CollectionPage
