--!strict
--[[
	CollectionPage: Full plate catalog ("Коллекция") with search, rarity filters
	with counts, sorting, "Стена: X / 6" counter, responsive 2-column Desktop /
	stacked Mobile split, PlatePreview3D showcase, server GetSellEstimate,
	"На стену" via movePlate(..., "Wall"), illus_empty_rack empty state, and
	proximity-gated action buttons (hidden when > 22 studs for shared FarActionBar).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")
local TypesFolder = Shared:WaitForChild("Types")

local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local PlateEvaluator = require(PlatesFolder:WaitForChild("PlateEvaluator") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)

local Theme = require(script.Parent.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local LaptopWindow = require(script.Parent.Parent:WaitForChild("LaptopWindow") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent.Parent:WaitForChild("Components")
local PlateCard = require(ComponentsFolder:WaitForChild("PlateCard") :: ModuleScript)
local PlatePreview3D = require(ComponentsFolder:WaitForChild("PlatePreview3D") :: ModuleScript)
local UiIcons = require(ComponentsFolder:WaitForChild("UiIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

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
	onNavigateToRoll: () -> (),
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
local cachedNearComputer = true
local cachedGarageNumber: string? = nil
local cachedEstimate: SellEstimateInfo? = nil
local lastCatalogKey = ""
local lastSelectedStateSig = ""
local isCompactSplit = false
local isCollectionVisible = false
local isUpdatingSplitLayout = false

local emptyCollectionCard: Frame? = nil
local filterCardFrame: Frame? = nil
local searchSortRow: Frame? = nil
local searchSortLayout: UIListLayout? = nil
local sortScrollRef: ScrollingFrame? = nil
local splitContainer: Frame? = nil
local splitLayout: UIListLayout? = nil
local catalogCard: Frame? = nil
local catalogScroll: ScrollingFrame? = nil
local inspectorCard: Frame? = nil

local filterButtons: { [string]: UiWidgets.ButtonHandle } = {}
local sortButtons: { [SortMode]: UiWidgets.ButtonHandle } = {}
local searchInputBox: TextBox? = nil
local countHeaderLabel: TextLabel? = nil
local wallCounterBadge: Frame? = nil
local wallCounterLabel: TextLabel? = nil
local gridFrame: Frame? = nil
local gridLayoutRef: UIGridLayout? = nil
local filteredEmptyBox: Frame? = nil

-- Inspector widgets
local inspectorEmptyLabel: TextLabel? = nil
local inspectorBody: Frame? = nil
local preview3DHandle: PlatePreview3D.PlatePreviewHandle? = nil
local inspectorMetaLabel: TextLabel? = nil
local inspectorActionsBox: Frame? = nil
local inspectorFarNoteLabel: TextLabel? = nil
local inspectorPlaceBtn: UiWidgets.ButtonHandle? = nil
local inspectorWallBtn: UiWidgets.ButtonHandle? = nil
local inspectorLockBtn: UiWidgets.ButtonHandle? = nil
local inspectorSellBtn: UiWidgets.ButtonHandle? = nil

local function getLocalDisplayPrice(plate: PlateRecord): number
	local price, _ = PlateCard.getApproxSellPrice(plate)
	return price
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

local function countPlacements(plates: { PlateRecord }): (number, number)
	local rackCount = 0
	local wallCount = 0
	for _, p in plates do
		if p.placement then
			if p.placement.kind == "Wall" then
				wallCount += 1
			elseif p.placement.kind == "Rack" then
				rackCount += 1
			end
		end
	end
	return rackCount, wallCount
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
				if isSel then Theme.Colors.PrimaryAccent else Theme.Colors.Border,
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
		or not preview3DHandle
		or not inspectorMetaLabel
		or not inspectorActionsBox
		or not inspectorFarNoteLabel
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
		preview3DHandle.setActive(false)
		preview3DHandle.setPlate(nil)
		return
	end

	inspectorEmptyLabel.Visible = false
	inspectorBody.Visible = true
	preview3DHandle.setPlate(plate)
	preview3DHandle.setActive(isCollectionVisible)

	local rackCount, wallCount = countPlacements(cachedSnapshot.plates)
	local rackFull = rackCount >= ProfileConfig.MAX_RACK_SLOTS
	local wallFull = wallCount >= ProfileConfig.MAX_WALL_SLOTS

	local raritySpec = EconomyConfig.RARITIES[plate.rarity]
	local rarityName = if raritySpec then raritySpec.displayName else plate.rarity
	local regionName = PlateFormatter.getRegionName(plate.region)
	local eval = PlateEvaluator.evaluate(plate.letters, plate.digits, plate.region)
	local traitsStr = if #eval.tags > 0 then table.concat(eval.tags, " · ") else "Стандартная комбинация"
	local dateText = os.date("%d.%m.%Y %H:%M", plate.rolledAt)

	local placementText = "На складе (в коллекции)"
	if plate.placement then
		placementText = if plate.placement.kind == "Wall"
			then `Стена · место №{plate.placement.slot}`
			else `Стеллаж · слот №{plate.placement.slot}`
	end

	local estPrice = getLocalDisplayPrice(plate)
	local estText = `~{Theme.formatCurrency(estPrice)} (проверка...)`
	local serverCanSell = (plate.placement == nil) and (plate.locked ~= true)
	local blockMsg: string? = nil

	if plate.placement ~= nil then
		blockMsg = "Сначала снимите на склад"
	elseif plate.locked == true then
		blockMsg = "Снимите замок для продажи"
	end

	if cachedEstimate and cachedEstimate.plateId == plate.id then
		if cachedEstimate.sellPrice then
			estPrice = cachedEstimate.sellPrice
		end
		if plate.placement ~= nil then
			serverCanSell = false
			blockMsg = "Сначала снимите на склад"
		elseif plate.locked == true then
			serverCanSell = false
			blockMsg = "Снимите замок для продажи"
		else
			serverCanSell = cachedEstimate.canSell
			if not cachedEstimate.canSell then
				if cachedEstimate.blockReason == "PlateIsPlacedInGarage" or cachedEstimate.blockReason == "PlacedInGarage" then
					blockMsg = "Сначала снимите на склад"
				elseif cachedEstimate.blockReason == "PlateIsLocked" or cachedEstimate.blockReason == "PlateLocked" then
					blockMsg = "Снимите замок для продажи"
				else
					blockMsg = "Продажа недоступна"
				end
			else
				blockMsg = nil
			end
		end
		estText = Theme.formatCurrency(estPrice)
	end

	inspectorMetaLabel.Text = table.concat({
		`Номер: {PlateFormatter.formatFull(plate.letters, plate.digits, plate.region)}`,
		`Регион: {plate.region} — {regionName}`,
		`Редкость: {rarityName}`,
		`Признаки: {traitsStr}`,
		`Размещение: {placementText}`,
		`Получен: {dateText} · Оценка: {estText}`,
	}, "\n")

	-- Hide mutating buttons when > 22 studs away (LaptopWindow displays FarActionBar)
	inspectorActionsBox.Visible = cachedNearComputer
	inspectorFarNoteLabel.Visible = not cachedNearComputer
	if not cachedNearComputer then
		local boxTxt = if cachedGarageNumber and #cachedGarageNumber > 0 then ` №{cachedGarageNumber}` else ""
		inspectorFarNoteLabel.Text = `Действия с номером (Стена, Стеллаж, Замок, Продажа) доступны за ПК в боксе{boxTxt}.`
		return
	end

	if plate.placement then
		if plate.placement.kind == "Rack" then
			inspectorPlaceBtn.setStyle(
				"На склад",
				Theme.Colors.SurfaceMuted,
				Theme.Colors.TextSecondary,
				Theme.Colors.Border,
				not cachedBusy
			)
			inspectorWallBtn.setStyle(
				if wallFull then `Стена ({wallCount}/{ProfileConfig.MAX_WALL_SLOTS})` else "На стену",
				if wallFull then Theme.Colors.LockedBg else Theme.Colors.InfoBg,
				if wallFull then Theme.Colors.Locked else Theme.Colors.Info,
				if wallFull then Theme.Colors.Border else Theme.Colors.Info,
				(not cachedBusy) and (not wallFull)
			)
		else
			inspectorPlaceBtn.setStyle(
				if rackFull then `Стеллаж ({rackCount}/{ProfileConfig.MAX_RACK_SLOTS})` else "На стеллаж",
				if rackFull then Theme.Colors.LockedBg else Theme.Colors.SurfaceElevated,
				if rackFull then Theme.Colors.Locked else Theme.Colors.TextPrimary,
				if rackFull then Theme.Colors.Border else Theme.Colors.BorderLight,
				(not cachedBusy) and (not rackFull)
			)
			inspectorWallBtn.setStyle(
				"На склад",
				Theme.Colors.SurfaceMuted,
				Theme.Colors.TextSecondary,
				Theme.Colors.Border,
				not cachedBusy
			)
		end
	else
		inspectorPlaceBtn.setStyle(
			if rackFull then `Стеллаж ({rackCount}/{ProfileConfig.MAX_RACK_SLOTS})` else "На стеллаж",
			if rackFull then Theme.Colors.LockedBg else Theme.Colors.SurfaceElevated,
			if rackFull then Theme.Colors.Locked else Theme.Colors.TextPrimary,
			if rackFull then Theme.Colors.Border else Theme.Colors.BorderLight,
			(not cachedBusy) and (not rackFull)
		)
		inspectorWallBtn.setStyle(
			if wallFull then `Стена ({wallCount}/{ProfileConfig.MAX_WALL_SLOTS})` else "На стену",
			if wallFull then Theme.Colors.LockedBg else Theme.Colors.InfoBg,
			if wallFull then Theme.Colors.Locked else Theme.Colors.Info,
			if wallFull then Theme.Colors.Border else Theme.Colors.Info,
			(not cachedBusy) and (not wallFull)
		)
	end

	local isLocked = plate.locked == true
	inspectorLockBtn.setStyle(
		if isLocked then "Снять замок" else "Замок",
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
			`Продать · {Theme.formatCurrency(estPrice)}`,
			Theme.Colors.Danger,
			Theme.Colors.TextPrimary,
			Theme.Colors.Danger,
			true
		)
	end
end

local function updateResponsiveSplitLayout(parentScroll: ScrollingFrame)
	if isUpdatingSplitLayout then
		return
	end
	if not splitContainer or not splitLayout or not catalogCard or not catalogScroll or not inspectorCard or not gridLayoutRef then
		return
	end
	local absW = parentScroll.AbsoluteSize.X - 28
	local absH = parentScroll.AbsoluteSize.Y - 24
	if absW <= 0 then
		return
	end

	isUpdatingSplitLayout = true

	if searchSortRow and searchSortLayout and searchInputBox and sortScrollRef then
		if absW >= 720 then
			searchSortLayout.FillDirection = Enum.FillDirection.Horizontal
			searchSortLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			searchSortRow.AutomaticSize = Enum.AutomaticSize.None
			searchSortRow.Size = UDim2.new(1, 0, 0, 48)
			searchInputBox.Size = UDim2.new(0, 250, 0, 40)
			sortScrollRef.Size = UDim2.new(1, -258, 0, 48)
		else
			searchSortLayout.FillDirection = Enum.FillDirection.Vertical
			searchSortLayout.VerticalAlignment = Enum.VerticalAlignment.Top
			searchSortRow.AutomaticSize = Enum.AutomaticSize.Y
			searchSortRow.Size = UDim2.new(1, 0, 0, 0)
			searchInputBox.Size = UDim2.new(1, 0, 0, 38)
			sortScrollRef.Size = UDim2.new(1, 0, 0, 48)
		end
	end

	local compact = absW < 680 or absH < 360
	isCompactSplit = compact

	if compact then
		splitLayout.FillDirection = Enum.FillDirection.Vertical
		inspectorCard.LayoutOrder = 1
		catalogCard.LayoutOrder = 2

		inspectorCard.Size = UDim2.new(1, 0, 0, 0)
		inspectorCard.AutomaticSize = Enum.AutomaticSize.Y

		catalogCard.Size = UDim2.new(1, 0, 0, 0)
		catalogCard.AutomaticSize = Enum.AutomaticSize.Y

		catalogScroll.Size = UDim2.new(1, 0, 0, 0)
		catalogScroll.AutomaticSize = Enum.AutomaticSize.Y
		catalogScroll.AutomaticCanvasSize = Enum.AutomaticSize.None
		catalogScroll.ScrollingEnabled = false

		gridLayoutRef.CellSize = if absW < 460 then UDim2.new(1, 0, 0, 132) else UDim2.new(0.5, -5, 0, 132)
		if preview3DHandle then
			preview3DHandle.frame.Size = UDim2.new(1, 0, 0, 154)
		end
	else
		splitLayout.FillDirection = Enum.FillDirection.Horizontal
		catalogCard.LayoutOrder = 1
		inspectorCard.LayoutOrder = 2

		inspectorCard.Size = UDim2.new(0.45, -5, 0, 0)
		inspectorCard.AutomaticSize = Enum.AutomaticSize.Y

		local previewH = if absH < 560 then 152 else 172
		if preview3DHandle then
			preview3DHandle.frame.Size = UDim2.new(1, 0, 0, previewH)
		end

		local defaultFilterH = if absW >= 720 then 198 else 244
		local measuredFilterH = if filterCardFrame and filterCardFrame.Visible and filterCardFrame.AbsoluteSize.Y > 0
			then filterCardFrame.AbsoluteSize.Y
			else defaultFilterH
		local filterTotalHeight = measuredFilterH + 12
		local remainingH = absH - filterTotalHeight
		local estimatedInspectorH = if cachedNearComputer then (previewH + 215) else (previewH + 165)
		local measuredInspectorH = if inspectorCard.AbsoluteSize.Y > 0
			then inspectorCard.AbsoluteSize.Y
			else estimatedInspectorH

		-- Keep a single vertical scroll: inner CatalogScroll only when both panels fit inside absH
		if remainingH >= 280 and measuredInspectorH <= remainingH then
			catalogCard.AutomaticSize = Enum.AutomaticSize.None
			catalogCard.Size = UDim2.new(0.55, -5, 0, remainingH)

			catalogScroll.AutomaticSize = Enum.AutomaticSize.None
			catalogScroll.Size = UDim2.new(1, 0, 1, -28)
			catalogScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
			catalogScroll.ScrollingEnabled = true
		else
			catalogCard.Size = UDim2.new(0.55, -5, 0, 0)
			catalogCard.AutomaticSize = Enum.AutomaticSize.Y

			catalogScroll.Size = UDim2.new(1, 0, 0, 0)
			catalogScroll.AutomaticSize = Enum.AutomaticSize.Y
			catalogScroll.AutomaticCanvasSize = Enum.AutomaticSize.None
			catalogScroll.ScrollingEnabled = false
		end

		local catWidth = absW * 0.55 - 32
		gridLayoutRef.CellSize = if catWidth >= 460 then UDim2.new(0.5, -5, 0, 132) else UDim2.new(1, 0, 0, 132)
	end

	isUpdatingSplitLayout = false
end

local function rebuildCatalog()
	if
		not cachedSnapshot
		or not emptyCollectionCard
		or not filterCardFrame
		or not splitContainer
		or not gridFrame
		or not filteredEmptyBox
		or not countHeaderLabel
		or not wallCounterBadge
		or not wallCounterLabel
	then
		return
	end

	local plates = cachedSnapshot.plates
	local _, wallCount = countPlacements(plates)

	wallCounterLabel.Text = `Стена: {wallCount} / {ProfileConfig.MAX_WALL_SLOTS}`
	if wallCount >= ProfileConfig.MAX_WALL_SLOTS then
		wallCounterBadge.BackgroundColor3 = Theme.Colors.WarningBg
		wallCounterLabel.TextColor3 = Theme.Colors.AccentAmber
	else
		wallCounterBadge.BackgroundColor3 = Theme.Colors.InfoBg
		wallCounterLabel.TextColor3 = Theme.Colors.Info
	end

	-- Empty collection showcase (illus_empty_rack + "К выпуску")
	if #plates == 0 then
		emptyCollectionCard.Visible = true
		filterCardFrame.Visible = false
		splitContainer.Visible = false
		if preview3DHandle then
			preview3DHandle.setActive(false)
		end
		return
	end

	emptyCollectionCard.Visible = false
	filterCardFrame.Visible = true
	splitContainer.Visible = true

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

	-- Auto-select first visible plate if none selected yet
	if not selectedPlateId and #filtered > 0 then
		selectedPlateId = filtered[1].id
		if callbacks then
			callbacks.onRequestSellEstimate(filtered[1].id)
		end
	end

	countHeaderLabel.Text = `Показано: {#filtered} · Всего: {#plates} / {ProfileConfig.MAX_COLLECTION_SIZE}`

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
		filteredEmptyBox.Visible = true
		gridFrame.Visible = false
	else
		filteredEmptyBox.Visible = false
		gridFrame.Visible = true

		for idx, plate in filtered do
			local cardFrame, _ = PlateCard.create({
				plate = plate,
				compact = true,
				selected = (plate.id == selectedPlateId),
				layoutOrder = idx,
				onClick = function(clickedPlate: PlateRecord)
					selectedPlateId = clickedPlate.id
					local placementKey = if clickedPlate.placement
						then `{clickedPlate.placement.kind}{clickedPlate.placement.slot}`
						else "-"
					lastSelectedStateSig = `{clickedPlate.id}:{tostring(clickedPlate.locked == true)}:{placementKey}`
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

	-- 0. Empty Collection Showcase (illus_empty_rack + "К выпуску")
	local emptyCard = Instance.new("Frame")
	emptyCard.Name = "EmptyCollectionCard"
	emptyCard.BackgroundColor3 = Theme.Colors.Surface
	emptyCard.BorderSizePixel = 0
	emptyCard.Size = UDim2.new(1, 0, 0, 0)
	emptyCard.AutomaticSize = Enum.AutomaticSize.Y
	emptyCard.Visible = false
	emptyCard.LayoutOrder = 1
	Theme.addCorner(emptyCard, Theme.Radii.Medium)
	Theme.addStroke(emptyCard, Theme.Colors.Border, 1, 0.15)
	Theme.addPadding(emptyCard, 24, 18)
	emptyCard.Parent = parentScroll
	emptyCollectionCard = emptyCard

	local emptyLayout = Instance.new("UIListLayout")
	emptyLayout.FillDirection = Enum.FillDirection.Vertical
	emptyLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	emptyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	emptyLayout.Padding = UDim.new(0, 10)
	emptyLayout.Parent = emptyCard

	local emptyIllus = UiIcons.create("illus_empty_rack", 112, nil)
	emptyIllus.LayoutOrder = 1
	emptyIllus.Parent = emptyCard

	local emptyHeading = Instance.new("TextLabel")
	emptyHeading.BackgroundTransparency = 1
	emptyHeading.Size = UDim2.new(1, 0, 0, 22)
	emptyHeading.Text = "Коллекция пока пуста"
	emptyHeading.TextColor3 = Theme.Colors.TextPrimary
	emptyHeading.Font = Theme.Fonts.Bold
	emptyHeading.TextSize = 16
	emptyHeading.LayoutOrder = 2
	emptyHeading.Parent = emptyCard

	local emptySub = Instance.new("TextLabel")
	emptySub.BackgroundTransparency = 1
	emptySub.Size = UDim2.new(1, 0, 0, 0)
	emptySub.AutomaticSize = Enum.AutomaticSize.Y
	emptySub.TextWrapped = true
	emptySub.Text = "Выпустите первые российские номера в терминале — они появятся здесь и на стеллаже в гараже."
	emptySub.TextColor3 = Theme.Colors.TextSecondary
	emptySub.Font = Theme.Fonts.Regular
	emptySub.TextSize = 12
	emptySub.LayoutOrder = 3
	emptySub.Parent = emptyCard

	local toRollBtn = UiWidgets.createButton({
		name = "EmptyGoToRollBtn",
		text = "К выпуску",
		size = UDim2.fromOffset(220, 44),
		bgColor = Theme.Colors.Success,
		textColor = Theme.Colors.TextDark,
		borderColor = Theme.Colors.Success,
		textSize = 14,
		uiIconKey = "icon_roll_press",
		layoutOrder = 4,
	})
	toRollBtn.button.Parent = emptyCard
	toRollBtn.button.Activated:Connect(function()
		if callbacks then
			callbacks.onNavigateToRoll()
		end
	end)

	-- 1. Filter, Search, Wall Counter & Sort Card
	local filterCard, filterBody = UiWidgets.createSectionCard(
		"CollectionFilters",
		"Каталог и фильтрация номеров",
		1,
		nil,
		"Filter",
		Theme.Colors.Info
	)
	filterCard.Parent = parentScroll
	filterCardFrame = filterCard

	local topMetaRow = Instance.new("Frame")
	topMetaRow.Name = "TopMetaRow"
	topMetaRow.BackgroundTransparency = 1
	topMetaRow.Size = UDim2.new(1, 0, 0, 26)
	topMetaRow.LayoutOrder = 0
	topMetaRow.Parent = filterBody

	local countLbl = Instance.new("TextLabel")
	countLbl.BackgroundTransparency = 1
	countLbl.Size = UDim2.new(1, -124, 1, 0)
	countLbl.Text = "Загрузка коллекции..."
	countLbl.TextColor3 = Theme.Colors.TextSecondary
	countLbl.Font = Theme.Fonts.SemiBold
	countLbl.TextSize = 12
	countLbl.TextXAlignment = Enum.TextXAlignment.Left
	countLbl.TextTruncate = Enum.TextTruncate.AtEnd
	countLbl.Parent = topMetaRow
	countHeaderLabel = countLbl

	local wBadge, wLbl = UiWidgets.createBadge("WallCounterBadge", "Стена: 0 / 6", Theme.Colors.InfoBg, Theme.Colors.Info)
	wBadge.AnchorPoint = Vector2.new(1, 0.5)
	wBadge.Position = UDim2.new(1, 0, 0.5, 0)
	wBadge.Parent = topMetaRow
	wallCounterBadge = wBadge
	wallCounterLabel = wLbl

	local ssRow = Instance.new("Frame")
	ssRow.Name = "SearchAndSortRow"
	ssRow.BackgroundTransparency = 1
	ssRow.Size = UDim2.new(1, 0, 0, 48)
	ssRow.LayoutOrder = 1
	ssRow.Parent = filterBody
	searchSortRow = ssRow

	local ssLayout = Instance.new("UIListLayout")
	ssLayout.FillDirection = Enum.FillDirection.Horizontal
	ssLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	ssLayout.SortOrder = Enum.SortOrder.LayoutOrder
	ssLayout.Padding = UDim.new(0, 8)
	ssLayout.Parent = ssRow
	searchSortLayout = ssLayout

	local searchBox = Instance.new("TextBox")
	searchBox.Name = "PlateSearchBox"
	searchBox.BackgroundColor3 = Theme.Colors.SurfaceMuted
	searchBox.BorderSizePixel = 0
	searchBox.Size = UDim2.new(0, 250, 0, 40)
	searchBox.PlaceholderText = "Поиск по номеру или региону (А777АА, 77, Москва)..."
	searchBox.PlaceholderColor3 = Theme.Colors.TextMuted
	searchBox.Text = ""
	searchBox.TextColor3 = Theme.Colors.TextPrimary
	searchBox.Font = Theme.Fonts.SemiBold
	searchBox.TextSize = 12
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.ClearTextOnFocus = false
	searchBox.LayoutOrder = 1
	Theme.addCorner(searchBox, Theme.Radii.Small)
	Theme.addStroke(searchBox, Theme.Colors.Border, 1, 0.2)
	Theme.addPadding(searchBox, 4, 10)
	searchBox.Parent = ssRow
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		searchQuery = searchBox.Text
		rebuildCatalog()
	end)
	searchInputBox = searchBox

	local sortScroll = Instance.new("ScrollingFrame")
	sortScroll.Name = "SortBar"
	sortScroll.BackgroundTransparency = 1
	sortScroll.BorderSizePixel = 0
	sortScroll.Size = UDim2.new(1, -258, 0, 48)
	sortScroll.CanvasSize = UDim2.fromOffset(0, 0)
	sortScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	sortScroll.ScrollingDirection = Enum.ScrollingDirection.X
	sortScroll.ScrollBarThickness = 2
	sortScroll.LayoutOrder = 2
	sortScroll.Parent = ssRow
	sortScrollRef = sortScroll

	local sLayout = Instance.new("UIListLayout")
	sLayout.FillDirection = Enum.FillDirection.Horizontal
	sLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	sLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sLayout.Padding = UDim.new(0, 6)
	sLayout.Parent = sortScroll

	for idx, item in SORT_ITEMS do
		local btn = UiWidgets.createButton({
			name = `Sort_{item.id}`,
			text = item.label,
			size = UDim2.fromOffset(96, 44),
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

	local filterScroll = Instance.new("ScrollingFrame")
	filterScroll.Name = "RarityFilters"
	filterScroll.BackgroundTransparency = 1
	filterScroll.BorderSizePixel = 0
	filterScroll.Size = UDim2.new(1, 0, 0, 48)
	filterScroll.CanvasSize = UDim2.fromOffset(0, 0)
	filterScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	filterScroll.ScrollingDirection = Enum.ScrollingDirection.X
	filterScroll.ScrollBarThickness = 2
	filterScroll.LayoutOrder = 2
	filterScroll.Parent = filterBody

	local fLayout = Instance.new("UIListLayout")
	fLayout.FillDirection = Enum.FillDirection.Horizontal
	fLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	fLayout.SortOrder = Enum.SortOrder.LayoutOrder
	fLayout.Padding = UDim.new(0, 6)
	fLayout.Parent = filterScroll

	for idx, item in FILTER_ITEMS do
		local btn = UiWidgets.createButton({
			name = `Filter_{item.id}`,
			text = item.label,
			size = UDim2.fromOffset(104, 44),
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

	-- 2. Responsive Split Container (Desktop 2-col: Left Catalog / Right Inspector; Mobile stacked)
	local split = Instance.new("Frame")
	split.Name = "CollectionSplit"
	split.BackgroundTransparency = 1
	split.Size = UDim2.new(1, 0, 0, 0)
	split.AutomaticSize = Enum.AutomaticSize.Y
	split.LayoutOrder = 2
	split.Parent = parentScroll
	splitContainer = split

	local spltLayout = Instance.new("UIListLayout")
	spltLayout.FillDirection = Enum.FillDirection.Horizontal
	spltLayout.SortOrder = Enum.SortOrder.LayoutOrder
	spltLayout.Padding = UDim.new(0, 10)
	spltLayout.Parent = split
	splitLayout = spltLayout

	-- Left: Catalog Card
	local catCard = Instance.new("Frame")
	catCard.Name = "CollectionGridCard"
	catCard.BackgroundColor3 = Theme.Colors.Surface
	catCard.BorderSizePixel = 0
	catCard.Size = UDim2.new(0.55, -5, 0, 380)
	catCard.LayoutOrder = 1
	Theme.addCorner(catCard, Theme.Radii.Medium)
	Theme.addStroke(catCard, Theme.Colors.Border, 1, 0.1)
	Theme.addPadding(catCard, 12, 12)
	catCard.Parent = split
	catalogCard = catCard

	local catHeader = Instance.new("TextLabel")
	catHeader.BackgroundTransparency = 1
	catHeader.Size = UDim2.new(1, 0, 0, 20)
	catHeader.Text = "Номера в наличии"
	catHeader.TextColor3 = Theme.Colors.TextPrimary
	catHeader.Font = Theme.Fonts.Bold
	catHeader.TextSize = 14
	catHeader.TextXAlignment = Enum.TextXAlignment.Left
	catHeader.Parent = catCard

	local catScroll = Instance.new("ScrollingFrame")
	catScroll.Name = "CatalogScroll"
	catScroll.BackgroundTransparency = 1
	catScroll.BorderSizePixel = 0
	catScroll.Position = UDim2.fromOffset(0, 26)
	catScroll.Size = UDim2.new(1, 0, 1, -28)
	catScroll.CanvasSize = UDim2.fromOffset(0, 0)
	catScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	catScroll.ScrollBarThickness = 5
	catScroll.ScrollBarImageColor3 = Theme.Colors.BorderLight
	catScroll.Parent = catCard
	catalogScroll = catScroll

	local catLayout = Instance.new("UIListLayout")
	catLayout.FillDirection = Enum.FillDirection.Vertical
	catLayout.SortOrder = Enum.SortOrder.LayoutOrder
	catLayout.Padding = UDim.new(0, 8)
	catLayout.Parent = catScroll

	local filtEmpty = Instance.new("Frame")
	filtEmpty.Name = "FilteredEmptyBox"
	filtEmpty.BackgroundColor3 = Theme.Colors.SurfaceMuted
	filtEmpty.BorderSizePixel = 0
	filtEmpty.Size = UDim2.new(1, 0, 0, 0)
	filtEmpty.AutomaticSize = Enum.AutomaticSize.Y
	filtEmpty.Visible = false
	filtEmpty.LayoutOrder = 1
	Theme.addCorner(filtEmpty, Theme.Radii.Small)
	Theme.addPadding(filtEmpty, 14, 12)
	filtEmpty.Parent = catScroll
	filteredEmptyBox = filtEmpty

	local feLayout = Instance.new("UIListLayout")
	feLayout.FillDirection = Enum.FillDirection.Vertical
	feLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	feLayout.SortOrder = Enum.SortOrder.LayoutOrder
	feLayout.Padding = UDim.new(0, 8)
	feLayout.Parent = filtEmpty

	local feLbl = Instance.new("TextLabel")
	feLbl.BackgroundTransparency = 1
	feLbl.Size = UDim2.new(1, 0, 0, 20)
	feLbl.Text = "Номера по фильтру не найдены"
	feLbl.TextColor3 = Theme.Colors.TextMuted
	feLbl.Font = Theme.Fonts.SemiBold
	feLbl.TextSize = 12
	feLbl.LayoutOrder = 1
	feLbl.Parent = filtEmpty

	local resetFiltBtn = UiWidgets.createButton({
		name = "ResetFiltersBtn",
		text = "Сбросить фильтры",
		size = UDim2.fromOffset(180, 44),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		textSize = 12,
		layoutOrder = 2,
	})
	resetFiltBtn.button.Parent = filtEmpty
	resetFiltBtn.button.Activated:Connect(function()
		activeFilter = "All"
		searchQuery = ""
		if searchInputBox then
			searchInputBox.Text = ""
		end
		rebuildCatalog()
	end)

	local grid = Instance.new("Frame")
	grid.Name = "PlateGrid"
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.new(1, 0, 0, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.Visible = false
	grid.LayoutOrder = 2
	grid.Parent = catScroll

	local gLayout = Instance.new("UIGridLayout")
	gLayout.CellSize = UDim2.new(0.5, -5, 0, 132)
	gLayout.CellPadding = UDim2.fromOffset(8, 8)
	gLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gLayout.Parent = grid
	gridFrame = grid
	gridLayoutRef = gLayout

	-- Right: Inspector Card with PlatePreview3D
	local inspCard, inspBody = UiWidgets.createSectionCard(
		"PlateInspector",
		"3D-инспектор номера",
		2,
		nil,
		"Plate",
		Theme.Colors.AccentAmber
	)
	inspCard.Size = UDim2.new(0.45, -5, 0, 0)
	inspCard.Parent = split
	inspectorCard = inspCard

	local inspEmpty = Instance.new("TextLabel")
	inspEmpty.BackgroundColor3 = Theme.Colors.SurfaceMuted
	inspEmpty.Size = UDim2.new(1, 0, 0, 56)
	inspEmpty.Text = "Выберите номер в каталоге, чтобы осмотреть 3D-модель, характеристики и действия."
	inspEmpty.TextColor3 = Theme.Colors.TextMuted
	inspEmpty.Font = Theme.Fonts.SemiBold
	inspEmpty.TextSize = 11
	inspEmpty.TextWrapped = true
	inspEmpty.BorderSizePixel = 0
	inspEmpty.LayoutOrder = 1
	Theme.addCorner(inspEmpty, Theme.Radii.Small)
	Theme.addPadding(inspEmpty, 6, 10)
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

	local preview = PlatePreview3D.create({
		parent = inspContent,
		size = UDim2.new(1, 0, 0, 184),
		layoutOrder = 1,
	})
	preview3DHandle = preview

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

	local farNote = Instance.new("TextLabel")
	farNote.Name = "InspectorFarNote"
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
	farNote.LayoutOrder = 3
	Theme.addCorner(farNote, Theme.Radii.Small)
	Theme.addPadding(farNote, 8, 10)
	farNote.Parent = inspContent
	inspectorFarNoteLabel = farNote

	local actionsBox = Instance.new("Frame")
	actionsBox.Name = "InspectorActionsBox"
	actionsBox.BackgroundTransparency = 1
	actionsBox.Size = UDim2.new(1, 0, 0, 0)
	actionsBox.AutomaticSize = Enum.AutomaticSize.Y
	actionsBox.LayoutOrder = 4
	actionsBox.Parent = inspContent
	inspectorActionsBox = actionsBox

	local aBoxLayout = Instance.new("UIListLayout")
	aBoxLayout.FillDirection = Enum.FillDirection.Vertical
	aBoxLayout.SortOrder = Enum.SortOrder.LayoutOrder
	aBoxLayout.Padding = UDim.new(0, 8)
	aBoxLayout.Parent = actionsBox

	local actionRow1 = Instance.new("Frame")
	actionRow1.BackgroundTransparency = 1
	actionRow1.Size = UDim2.new(1, 0, 0, 44)
	actionRow1.LayoutOrder = 1
	actionRow1.Parent = actionsBox

	local r1Layout = Instance.new("UIListLayout")
	r1Layout.FillDirection = Enum.FillDirection.Horizontal
	r1Layout.SortOrder = Enum.SortOrder.LayoutOrder
	r1Layout.Padding = UDim.new(0, 8)
	r1Layout.Parent = actionRow1

	local placeBtn = UiWidgets.createButton({
		name = "PlaceOrRemoveBtn",
		text = "На стеллаж",
		size = UDim2.new(0.5, -4, 0, 44),
		textSize = 12,
		uiIconKey = "icon_garage_box",
		layoutOrder = 1,
	})
	placeBtn.button.Parent = actionRow1
	placeBtn.button.Activated:Connect(function()
		if not callbacks or not cachedSnapshot or not selectedPlateId or not cachedNearComputer then
			return
		end
		local plate = findPlateById(cachedSnapshot.plates, selectedPlateId)
		if not plate then
			return
		end
		if plate.placement then
			if plate.placement.kind == "Rack" then
				callbacks.onRemoveFromGarage(plate.id)
			else
				callbacks.onMovePlate(plate.id, "Rack")
			end
		else
			callbacks.onPlacePlate(plate.id, "Rack")
		end
	end)
	inspectorPlaceBtn = placeBtn

	local wallBtn = UiWidgets.createButton({
		name = "PlaceWallBtn",
		text = "На стену",
		size = UDim2.new(0.5, -4, 0, 44),
		textSize = 12,
		iconKind = "Wall",
		layoutOrder = 2,
	})
	wallBtn.button.Parent = actionRow1
	wallBtn.button.Activated:Connect(function()
		if not callbacks or not cachedSnapshot or not selectedPlateId or not cachedNearComputer then
			return
		end
		local plate = findPlateById(cachedSnapshot.plates, selectedPlateId)
		if not plate then
			return
		end
		if plate.placement and plate.placement.kind == "Wall" then
			callbacks.onRemoveFromGarage(plate.id)
		else
			-- Always use movePlate(..., "Wall") so server auto-selects free Wall slot 1..6
			callbacks.onMovePlate(plate.id, "Wall")
		end
	end)
	inspectorWallBtn = wallBtn

	local actionRow2 = Instance.new("Frame")
	actionRow2.BackgroundTransparency = 1
	actionRow2.Size = UDim2.new(1, 0, 0, 44)
	actionRow2.LayoutOrder = 2
	actionRow2.Parent = actionsBox

	local r2Layout = Instance.new("UIListLayout")
	r2Layout.FillDirection = Enum.FillDirection.Horizontal
	r2Layout.SortOrder = Enum.SortOrder.LayoutOrder
	r2Layout.Padding = UDim.new(0, 8)
	r2Layout.Parent = actionRow2

	local lockBtn = UiWidgets.createButton({
		name = "ToggleLockBtn",
		text = "Замок",
		size = UDim2.new(0.42, -4, 0, 44),
		textSize = 12,
		uiIconKey = "icon_lock",
		layoutOrder = 1,
	})
	lockBtn.button.Parent = actionRow2
	lockBtn.button.Activated:Connect(function()
		if not callbacks or not cachedSnapshot or not selectedPlateId or not cachedNearComputer then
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
		text = "Продать",
		size = UDim2.new(0.58, -4, 0, 44),
		bgColor = Theme.Colors.Danger,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.Danger,
		textSize = 12,
		uiIconKey = "icon_autosell_tag",
		layoutOrder = 2,
	})
	sellBtn.button.Parent = actionRow2
	sellBtn.button.Activated:Connect(function()
		if not callbacks or not cachedSnapshot or not selectedPlateId or not cachedNearComputer then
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

	parentScroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateResponsiveSplitLayout(parentScroll)
	end)
	filterCard:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateResponsiveSplitLayout(parentScroll)
	end)
	inspCard:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateResponsiveSplitLayout(parentScroll)
	end)
	LaptopWindow.onPageVisibilityChanged("Collection", function(visible: boolean)
		isCollectionVisible = visible
		if preview3DHandle then
			preview3DHandle.setActive(visible and selectedPlateId ~= nil)
		end
		if visible then
			updateResponsiveSplitLayout(parentScroll)
		end
	end)
	updateResponsiveSplitLayout(parentScroll)
end

--- Stores server sell estimate for the currently selected plate and refreshes inspector.
function CollectionPage.setServerSellEstimate(estimate: SellEstimateInfo)
	if estimate.plateId ~= selectedPlateId then
		return
	end
	cachedEstimate = estimate
	refreshInspector()
end

--- Updates catalog, 3D inspector, and proximity-gated buttons from live state.
function CollectionPage.render(
	snapshot: ProfileSnapshot,
	_autoRollActive: boolean,
	isBusy: boolean,
	isNearComputer: boolean?,
	garageNumber: string?
)
	if not mounted then
		return
	end
	cachedSnapshot = snapshot
	cachedBusy = isBusy
	if isNearComputer ~= nil then
		cachedNearComputer = isNearComputer
	end
	if garageNumber ~= nil then
		cachedGarageNumber = garageNumber
	end

	local selectedPlate = if selectedPlateId then findPlateById(snapshot.plates, selectedPlateId) else nil
	if selectedPlateId and not selectedPlate then
		selectedPlateId = nil
		cachedEstimate = nil
		lastSelectedStateSig = ""
	elseif selectedPlate then
		local placementKey = if selectedPlate.placement
			then `{selectedPlate.placement.kind}{selectedPlate.placement.slot}`
			else "-"
		local nextSig = `{selectedPlate.id}:{tostring(selectedPlate.locked == true)}:{placementKey}`
		if nextSig ~= lastSelectedStateSig then
			lastSelectedStateSig = nextSig
			cachedEstimate = nil
			if callbacks then
				callbacks.onRequestSellEstimate(selectedPlate.id)
			end
		end
	end

	rebuildCatalog()
end

return CollectionPage
