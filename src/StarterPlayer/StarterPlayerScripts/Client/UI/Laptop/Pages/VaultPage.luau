--!strict
--[[
	VaultPage: Read-only "Коллекция" tab inside Laptop OS displaying all plates
	stored inside the 4 Basement Collection Crates ("Ящики подвала") in matching
	Dark Slate / ГСК-Тюнинг styling. Plates stored here cannot be sold.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")
local TypesFolder = Shared:WaitForChild("Types")

local BasementConfig = require(ConfigFolder:WaitForChild("BasementConfig") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local PlateEvaluator = require(PlatesFolder:WaitForChild("PlateEvaluator") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)

local Theme = require(script.Parent.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local LaptopWindow = require(script.Parent.Parent:WaitForChild("LaptopWindow") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent.Parent:WaitForChild("Components")
local PlateCard = require(ComponentsFolder:WaitForChild("PlateCard") :: ModuleScript)
local PlatePreview3D = require(ComponentsFolder:WaitForChild("PlatePreview3D") :: ModuleScript)
local UiIcons = require(ComponentsFolder:WaitForChild("UiIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord
type CrateRule = GameTypes.CrateRule

export type VaultCallbacks = {
	onReturnToRack: (crateIndex: number, plateId: string) -> (),
}

type VaultEntry = {
	crateIndex: number,
	crateRule: CrateRule?,
	plate: PlateRecord,
}

local VaultPage = {}

local callbacks: VaultCallbacks? = nil
local mounted = false
local activeCrateFilter = 0 -- 0 = Все ящики, 1..4 = конкретный ящик
local selectedPlateId: string? = nil
local cachedSnapshot: ProfileSnapshot? = nil
local cachedBusy = false
local cachedNearComputer = true
local lastCatalogKey = ""
local isPageVisible = false
local isUpdatingSplit = false
local parentScrollRef: ScrollingFrame? = nil

local emptyCard: Frame? = nil
local headerCard: Frame? = nil
local ruleSummaryLabel: TextLabel? = nil
local splitContainer: Frame? = nil
local splitLayout: UIListLayout? = nil
local catalogCard: Frame? = nil
local catalogScroll: ScrollingFrame? = nil
local gridFrame: Frame? = nil
local gridLayoutRef: UIGridLayout? = nil
local filteredEmptyLabel: TextLabel? = nil
local countHeaderLabel: TextLabel? = nil
local inspectorCard: Frame? = nil

local crateFilterButtons: { [number]: UiWidgets.ButtonHandle } = {}
local inspectorEmptyLabel: TextLabel? = nil
local inspectorBody: Frame? = nil
local preview3DHandle: PlatePreview3D.PlatePreviewHandle? = nil
local inspectorMetaLabel: TextLabel? = nil
local inspectorRuleBadgeLabel: TextLabel? = nil
local returnToRackBtn: UiWidgets.ButtonHandle? = nil
local farNoteLabel: TextLabel? = nil

local function getCrate(snapshot: ProfileSnapshot, idx: number): GameTypes.BasementCrateData?
	local crates = snapshot.basementCrates
	if not crates then
		return nil
	end
	return crates[tostring(idx)] or (crates :: any)[idx]
end

local function gatherVaultEntries(snapshot: ProfileSnapshot): ({ VaultEntry }, { [number]: number })
	local entries: { VaultEntry } = {}
	local counts: { [number]: number } = { [0] = 0 }

	for idx = 1, ProfileConfig.MAX_BASEMENT_CRATES do
		local crate = getCrate(snapshot, idx)
		local cCount = if crate and crate.plates then #crate.plates else 0
		counts[idx] = cCount
		counts[0] += cCount

		if crate and crate.plates then
			for _, plate in crate.plates do
				table.insert(entries, {
					crateIndex = idx,
					crateRule = crate.rule,
					plate = plate,
				})
			end
		end
	end

	return entries, counts
end

local function findEntryByPlateId(entries: { VaultEntry }, id: string?): VaultEntry?
	if not id then
		return nil
	end
	for _, entry in entries do
		if entry.plate.id == id then
			return entry
		end
	end
	return nil
end

local function refreshInspector(entries: { VaultEntry })
	if
		not inspectorEmptyLabel
		or not inspectorBody
		or not preview3DHandle
		or not inspectorMetaLabel
		or not inspectorRuleBadgeLabel
	then
		return
	end

	local entry = findEntryByPlateId(entries, selectedPlateId)
	if not entry then
		selectedPlateId = nil
		inspectorEmptyLabel.Visible = true
		inspectorBody.Visible = false
		preview3DHandle.setActive(false)
		preview3DHandle.setPlate(nil)
		return
	end

	local plate = entry.plate
	inspectorEmptyLabel.Visible = false
	inspectorBody.Visible = true
	preview3DHandle.setPlate(plate)
	preview3DHandle.setActive(isPageVisible)

	local raritySpec = EconomyConfig.RARITIES[plate.rarity]
	local rarityName = if raritySpec then raritySpec.displayName else plate.rarity
	local eval = PlateEvaluator.evaluate(plate.letters, plate.digits, plate.region)
	local traitsStr = if #eval.tags > 0 then table.concat(eval.tags, " · ") else "Стандартная комбинация"
	local badgeShort, ruleDesc = BasementConfig.describeRule(entry.crateRule)

	inspectorMetaLabel.Text = `{PlateFormatter.formatFull(plate.letters, plate.digits, plate.region)}\n{rarityName} · {traitsStr}`
	inspectorRuleBadgeLabel.Text = `Ящик №{entry.crateIndex} ({badgeShort}) · {ruleDesc}\nТолько для коллекционирования (продажа отключена)`

	if returnToRackBtn and farNoteLabel then
		if not cachedNearComputer then
			returnToRackBtn.button.Visible = false
			farNoteLabel.Visible = true
		else
			farNoteLabel.Visible = false
			returnToRackBtn.button.Visible = true
			local rackCount = 0
			if cachedSnapshot and cachedSnapshot.garageRackPlacements then
				for _ in cachedSnapshot.garageRackPlacements do
					rackCount += 1
				end
			end
			local unlockedRackSlots = UpgradeConfig.getUnlockedRackSlots(cachedSnapshot)
			if cachedBusy then
				returnToRackBtn.setStyle(
					"Выполнение...",
					Theme.Colors.SurfaceElevated,
					Theme.Colors.TextMuted,
					Theme.Colors.Border,
					false
				)
			elseif rackCount >= unlockedRackSlots then
				returnToRackBtn.setStyle(
					`Стеллаж заполнен ({rackCount}/{unlockedRackSlots})`,
					Theme.Colors.LockedBg,
					Theme.Colors.TextMuted,
					Theme.Colors.Border,
					false
				)
			else
				returnToRackBtn.setStyle(
					"Вернуть на стеллаж",
					Theme.Colors.Primary,
					Theme.Colors.TextPrimary,
					Theme.Colors.PrimaryAccent,
					true
				)
			end
		end
	end
end

local function updateResponsiveSplit(parentScroll: ScrollingFrame)
	if isUpdatingSplit then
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

	isUpdatingSplit = true
	local compact = absW < 680 or absH < 260

	if compact then
		splitLayout.FillDirection = Enum.FillDirection.Vertical
		inspectorCard.LayoutOrder = 1
		catalogCard.LayoutOrder = 2

		inspectorCard.Size = UDim2.new(1, 0, 0, 0)
		inspectorCard.AutomaticSize = Enum.AutomaticSize.Y

		catalogCard.AutomaticSize = Enum.AutomaticSize.None
		catalogCard.Size = UDim2.new(1, 0, 0, 340)

		catalogScroll.AutomaticSize = Enum.AutomaticSize.None
		catalogScroll.Size = UDim2.new(1, 0, 1, -28)
		catalogScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		catalogScroll.ScrollingEnabled = true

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

		local measuredHeaderH = if headerCard and headerCard.Visible and headerCard.AbsoluteSize.Y > 0
			then headerCard.AbsoluteSize.Y
			else 106
		local remainingH = absH - (measuredHeaderH + 12)

		catalogCard.AutomaticSize = Enum.AutomaticSize.None
		catalogCard.Size = UDim2.new(0.55, -5, 0, math.max(320, remainingH))

		catalogScroll.AutomaticSize = Enum.AutomaticSize.None
		catalogScroll.Size = UDim2.new(1, 0, 1, -28)
		catalogScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		catalogScroll.ScrollingEnabled = true

		local catWidth = absW * 0.55 - 32
		gridLayoutRef.CellSize = if catWidth >= 460 then UDim2.new(0.5, -5, 0, 132) else UDim2.new(1, 0, 0, 132)
	end

	isUpdatingSplit = false
end

local function rebuildVaultCatalog()
	if
		not cachedSnapshot
		or not emptyCard
		or not headerCard
		or not splitContainer
		or not gridFrame
		or not filteredEmptyLabel
		or not countHeaderLabel
		or not ruleSummaryLabel
	then
		return
	end

	local allEntries, counts = gatherVaultEntries(cachedSnapshot)
	local totalCount = counts[0] or 0

	for filterIdx = 0, ProfileConfig.MAX_BASEMENT_CRATES do
		local btn = crateFilterButtons[filterIdx]
		if btn then
			local isSel = (activeCrateFilter == filterIdx)
			local cnt = counts[filterIdx] or 0
			local label = if filterIdx == 0
				then `Все ({cnt})`
				else `Ящик {filterIdx} ({cnt}/{ProfileConfig.MAX_PLATES_PER_CRATE})`
			btn.setStyle(
				label,
				if isSel then Theme.Colors.Primary else Theme.Colors.SurfaceMuted,
				if isSel then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary,
				if isSel then Theme.Colors.PrimaryAccent else Theme.Colors.Border,
				true
			)
		end
	end

	if totalCount == 0 then
		emptyCard.Visible = true
		headerCard.Visible = false
		splitContainer.Visible = false
		if preview3DHandle then
			preview3DHandle.setActive(false)
			preview3DHandle.setPlate(nil)
		end
		lastCatalogKey = ""
		return
	end

	emptyCard.Visible = false
	headerCard.Visible = true
	splitContainer.Visible = true

	if activeCrateFilter == 0 then
		ruleSummaryLabel.Text = `Всего в подвальной коллекции: {totalCount} ном. · Продажа коллекционных номеров отключена`
	else
		local crate = getCrate(cachedSnapshot, activeCrateFilter)
		local badgeShort, fullDesc = BasementConfig.describeRule(if crate then crate.rule else nil)
		ruleSummaryLabel.Text = `Ящик №{activeCrateFilter} · {badgeShort} — {fullDesc}`
	end

	local filtered: { VaultEntry } = {}
	for _, entry in allEntries do
		if activeCrateFilter == 0 or entry.crateIndex == activeCrateFilter then
			table.insert(filtered, entry)
		end
	end

	table.sort(filtered, function(a: VaultEntry, b: VaultEntry): boolean
		local rA = EconomyConfig.RARITY_RANK[a.plate.rarity] or 1
		local rB = EconomyConfig.RARITY_RANK[b.plate.rarity] or 1
		if rA ~= rB then
			return rA > rB
		end
		return a.plate.rolledAt > b.plate.rolledAt
	end)

	if #filtered > 0 then
		if not findEntryByPlateId(filtered, selectedPlateId) then
			selectedPlateId = filtered[1].plate.id
		end
	else
		selectedPlateId = nil
	end

	countHeaderLabel.Text = `Коллекция ({#filtered})`
	filteredEmptyLabel.Visible = (#filtered == 0)
	gridFrame.Visible = (#filtered > 0)

	local keyParts: { string } = { tostring(activeCrateFilter), tostring(selectedPlateId or "-") }
	for _, entry in filtered do
		table.insert(keyParts, `{entry.crateIndex}:{entry.plate.id}:{entry.plate.rarity}`)
	end
	local catalogKey = table.concat(keyParts, "|")

	if catalogKey ~= lastCatalogKey then
		lastCatalogKey = catalogKey
		for _, child in gridFrame:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end

		for idx, entry in filtered do
			local isSelected = (selectedPlateId == entry.plate.id)
			local cardFrame, _ = PlateCard.create({
				plate = entry.plate,
				statusText = `Ящик №{entry.crateIndex}`,
				statusColor = Theme.Colors.Info,
				selected = isSelected,
				compact = true,
				showApproxPrice = false,
				showComboTags = true,
				layoutOrder = idx,
				onClick = function(clicked: PlateRecord)
					selectedPlateId = clicked.id
					rebuildVaultCatalog()
				end,
			})
			cardFrame.Parent = gridFrame
		end
	end

	refreshInspector(allEntries)
	if parentScrollRef then
		updateResponsiveSplit(parentScrollRef)
	end
end

--- Mounts the Vault ("Коллекция") page inside `parentScroll`.
function VaultPage.mount(parentScroll: ScrollingFrame, cb: VaultCallbacks?)
	callbacks = cb
	if mounted then
		return
	end
	mounted = true
	parentScrollRef = parentScroll

	-- 1. Empty Basement Collection Card
	local empty = Instance.new("Frame")
	empty.Name = "EmptyVaultCard"
	empty.BackgroundColor3 = Theme.Colors.Surface
	empty.BorderSizePixel = 0
	empty.Size = UDim2.new(1, 0, 0, 320)
	empty.LayoutOrder = 1
	empty.Visible = false
	Theme.addCorner(empty, Theme.Radii.Large)
	Theme.addStroke(empty, Theme.Colors.Border, 1, 0.2)
	Theme.addPadding(empty, 24, 24)
	empty.Parent = parentScroll
	emptyCard = empty

	local emptyLayout = Instance.new("UIListLayout")
	emptyLayout.FillDirection = Enum.FillDirection.Vertical
	emptyLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	emptyLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	emptyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	emptyLayout.Padding = UDim.new(0, 12)
	emptyLayout.Parent = empty

	local emptyIllus = UiIcons.create("illus_empty_rack", 150, Theme.Colors.Info)
	emptyIllus.LayoutOrder = 1
	emptyIllus.Parent = empty

	local emptyTitle = Instance.new("TextLabel")
	emptyTitle.BackgroundTransparency = 1
	emptyTitle.Size = UDim2.new(1, 0, 0, 26)
	emptyTitle.Text = "В ящиках подвала пока пусто"
	emptyTitle.TextColor3 = Theme.Colors.TextPrimary
	emptyTitle.Font = Theme.Fonts.Bold
	emptyTitle.TextSize = 20
	emptyTitle.LayoutOrder = 2
	emptyTitle.Parent = empty

	local emptySub = Instance.new("TextLabel")
	emptySub.BackgroundTransparency = 1
	emptySub.Size = UDim2.new(0.85, 0, 0, 42)
	emptySub.TextWrapped = true
	emptySub.Text = "Нажмите «Убрать» на номере в «Гараже» — он сразу переместится в ящик подвала и появится здесь."
	emptySub.TextColor3 = Theme.Colors.TextSecondary
	emptySub.Font = Theme.Fonts.Regular
	emptySub.TextSize = 13
	emptySub.LayoutOrder = 3
	emptySub.Parent = empty

	-- 2. Crate Filter Header Card
	local hCard, hBody = UiWidgets.createSectionCard("VaultFiltersCard", "Ящики подвала", 1, nil, "Garage", Theme.Colors.Info)
	hCard.Parent = parentScroll
	headerCard = hCard

	local fScroll = Instance.new("ScrollingFrame")
	fScroll.Name = "CrateFilterBar"
	fScroll.BackgroundTransparency = 1
	fScroll.BorderSizePixel = 0
	fScroll.Size = UDim2.new(1, 0, 0, 48)
	fScroll.CanvasSize = UDim2.fromOffset(0, 0)
	fScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	fScroll.ScrollingDirection = Enum.ScrollingDirection.X
	fScroll.ScrollBarThickness = 2
	fScroll.LayoutOrder = 1
	fScroll.Parent = hBody

	local fLayout = Instance.new("UIListLayout")
	fLayout.FillDirection = Enum.FillDirection.Horizontal
	fLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	fLayout.SortOrder = Enum.SortOrder.LayoutOrder
	fLayout.Padding = UDim.new(0, 8)
	fLayout.Parent = fScroll

	for filterIdx = 0, ProfileConfig.MAX_BASEMENT_CRATES do
		local btn = UiWidgets.createButton({
			name = `CrateFilter_{filterIdx}`,
			text = if filterIdx == 0 then "Все (0)" else `Ящик {filterIdx}`,
			size = UDim2.fromOffset(if filterIdx == 0 then 112 else 148, 42),
			bgColor = Theme.Colors.SurfaceMuted,
			textColor = Theme.Colors.TextSecondary,
			textSize = 14,
			layoutOrder = filterIdx + 1,
		})
		btn.button.Parent = fScroll
		btn.button.Activated:Connect(function()
			activeCrateFilter = filterIdx
			rebuildVaultCatalog()
		end)
		crateFilterButtons[filterIdx] = btn
	end

	local rSummary = Instance.new("TextLabel")
	rSummary.Name = "RuleSummary"
	rSummary.BackgroundTransparency = 1
	rSummary.Size = UDim2.new(1, 0, 0, 20)
	rSummary.Text = ""
	rSummary.TextColor3 = Theme.Colors.TextSecondary
	rSummary.Font = Theme.Fonts.SemiBold
	rSummary.TextSize = 12
	rSummary.TextXAlignment = Enum.TextXAlignment.Left
	rSummary.TextTruncate = Enum.TextTruncate.AtEnd
	rSummary.LayoutOrder = 2
	rSummary.Parent = hBody
	ruleSummaryLabel = rSummary

	-- 3. Responsive Split Container (Left Catalog / Right Read-Only Preview Inspector)
	local split = Instance.new("Frame")
	split.Name = "VaultSplit"
	split.BackgroundTransparency = 1
	split.Size = UDim2.new(1, 0, 0, 0)
	split.AutomaticSize = Enum.AutomaticSize.Y
	split.LayoutOrder = 2
	split.Parent = parentScroll
	splitContainer = split

	local sLayout = Instance.new("UIListLayout")
	sLayout.FillDirection = Enum.FillDirection.Horizontal
	sLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	sLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sLayout.Padding = UDim.new(0, 10)
	sLayout.Parent = split
	splitLayout = sLayout

	local catCard = Instance.new("Frame")
	catCard.Name = "VaultCatalogCard"
	catCard.BackgroundColor3 = Theme.Colors.Surface
	catCard.BorderSizePixel = 0
	catCard.Size = UDim2.new(0.55, -5, 0, 400)
	catCard.LayoutOrder = 1
	Theme.addCorner(catCard, Theme.Radii.Large)
	Theme.addStroke(catCard, Theme.Colors.Border, 1, 0.2)
	Theme.addPadding(catCard, 12, 12)
	catCard.Parent = split
	catalogCard = catCard

	local cntHdr = Instance.new("TextLabel")
	cntHdr.BackgroundTransparency = 1
	cntHdr.Size = UDim2.new(1, 0, 0, 22)
	cntHdr.Text = "Коллекция (0)"
	cntHdr.TextColor3 = Theme.Colors.TextPrimary
	cntHdr.Font = Theme.Fonts.Bold
	cntHdr.TextSize = 14
	cntHdr.TextXAlignment = Enum.TextXAlignment.Left
	cntHdr.Parent = catCard
	countHeaderLabel = cntHdr

	local cScroll = Instance.new("ScrollingFrame")
	cScroll.Name = "VaultCatalogScroll"
	cScroll.BackgroundTransparency = 1
	cScroll.BorderSizePixel = 0
	cScroll.Position = UDim2.fromOffset(0, 28)
	cScroll.Size = UDim2.new(1, 0, 1, -28)
	cScroll.CanvasSize = UDim2.fromOffset(0, 0)
	cScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	cScroll.ScrollBarThickness = 5
	cScroll.ScrollBarImageColor3 = Theme.Colors.BorderLight
	cScroll.Parent = catCard
	catalogScroll = cScroll

	local cLayout = Instance.new("UIListLayout")
	cLayout.FillDirection = Enum.FillDirection.Vertical
	cLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cLayout.Padding = UDim.new(0, 8)
	cLayout.Parent = cScroll

	local gFrame = Instance.new("Frame")
	gFrame.Name = "VaultPlatesGrid"
	gFrame.BackgroundTransparency = 1
	gFrame.Size = UDim2.new(1, 0, 0, 0)
	gFrame.AutomaticSize = Enum.AutomaticSize.Y
	gFrame.Visible = false
	gFrame.LayoutOrder = 2
	gFrame.Parent = cScroll
	gridFrame = gFrame

	local gLayout = Instance.new("UIGridLayout")
	gLayout.CellSize = UDim2.new(0.5, -5, 0, 132)
	gLayout.CellPadding = UDim2.fromOffset(8, 8)
	gLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gLayout.Parent = gFrame
	gridLayoutRef = gLayout

	local fEmpty = Instance.new("TextLabel")
	fEmpty.Name = "FilteredEmptyHint"
	fEmpty.BackgroundTransparency = 1
	fEmpty.Size = UDim2.new(1, 0, 0, 60)
	fEmpty.Text = "В этом ящике пока нет номеров"
	fEmpty.TextColor3 = Theme.Colors.TextSecondary
	fEmpty.Font = Theme.Fonts.SemiBold
	fEmpty.TextSize = 14
	fEmpty.Visible = false
	fEmpty.LayoutOrder = 1
	fEmpty.Parent = cScroll
	filteredEmptyLabel = fEmpty

	local inspCard = Instance.new("Frame")
	inspCard.Name = "VaultInspectorCard"
	inspCard.BackgroundColor3 = Theme.Colors.Surface
	inspCard.BorderSizePixel = 0
	inspCard.Size = UDim2.new(0.45, -5, 0, 0)
	inspCard.AutomaticSize = Enum.AutomaticSize.Y
	inspCard.LayoutOrder = 2
	Theme.addCorner(inspCard, Theme.Radii.Large)
	Theme.addStroke(inspCard, Theme.Colors.Border, 1, 0.2)
	Theme.addPadding(inspCard, 12, 12)
	inspCard.Parent = split
	inspectorCard = inspCard

	local inspEmpty = Instance.new("TextLabel")
	inspEmpty.BackgroundTransparency = 1
	inspEmpty.Size = UDim2.new(1, 0, 0, 180)
	inspEmpty.Text = "Выберите номер слева"
	inspEmpty.TextColor3 = Theme.Colors.TextSecondary
	inspEmpty.Font = Theme.Fonts.SemiBold
	inspEmpty.TextSize = 14
	inspEmpty.Parent = inspCard
	inspectorEmptyLabel = inspEmpty

	local inspBody = Instance.new("Frame")
	inspBody.BackgroundTransparency = 1
	inspBody.Size = UDim2.new(1, 0, 0, 0)
	inspBody.AutomaticSize = Enum.AutomaticSize.Y
	inspBody.Visible = false
	inspBody.Parent = inspCard
	inspectorBody = inspBody

	local iLayout = Instance.new("UIListLayout")
	iLayout.FillDirection = Enum.FillDirection.Vertical
	iLayout.SortOrder = Enum.SortOrder.LayoutOrder
	iLayout.Padding = UDim.new(0, 10)
	iLayout.Parent = inspBody

	local prev3D = PlatePreview3D.create({
		parent = inspBody,
		size = UDim2.new(1, 0, 0, 172),
		layoutOrder = 1,
	})
	preview3DHandle = prev3D

	local metaLbl = Instance.new("TextLabel")
	metaLbl.BackgroundTransparency = 1
	metaLbl.Size = UDim2.new(1, 0, 0, 0)
	metaLbl.AutomaticSize = Enum.AutomaticSize.Y
	metaLbl.TextWrapped = true
	metaLbl.Text = ""
	metaLbl.TextColor3 = Theme.Colors.TextPrimary
	metaLbl.Font = Theme.Fonts.Bold
	metaLbl.TextSize = 15
	metaLbl.TextXAlignment = Enum.TextXAlignment.Left
	metaLbl.LayoutOrder = 2
	metaLbl.Parent = inspBody
	inspectorMetaLabel = metaLbl

	local ruleBox = Instance.new("Frame")
	ruleBox.Name = "VaultCollectionBadge"
	ruleBox.BackgroundColor3 = Theme.Colors.InfoBg
	ruleBox.BorderSizePixel = 0
	ruleBox.Size = UDim2.new(1, 0, 0, 0)
	ruleBox.AutomaticSize = Enum.AutomaticSize.Y
	ruleBox.LayoutOrder = 3
	Theme.addCorner(ruleBox, Theme.Radii.Small)
	Theme.addStroke(ruleBox, Theme.Colors.Info, 1, 0.25)
	Theme.addPadding(ruleBox, 10, 12)
	ruleBox.Parent = inspBody

	local ruleBadgeLbl = Instance.new("TextLabel")
	ruleBadgeLbl.BackgroundTransparency = 1
	ruleBadgeLbl.Size = UDim2.new(1, 0, 0, 0)
	ruleBadgeLbl.AutomaticSize = Enum.AutomaticSize.Y
	ruleBadgeLbl.TextWrapped = true
	ruleBadgeLbl.Text = ""
	ruleBadgeLbl.TextColor3 = Theme.Colors.Info
	ruleBadgeLbl.Font = Theme.Fonts.SemiBold
	ruleBadgeLbl.TextSize = 12
	ruleBadgeLbl.TextXAlignment = Enum.TextXAlignment.Left
	ruleBadgeLbl.Parent = ruleBox
	inspectorRuleBadgeLabel = ruleBadgeLbl

	local retBtn = UiWidgets.createButton({
		name = "ReturnToRackBtn",
		text = "Вернуть на стеллаж",
		size = UDim2.new(1, 0, 0, 46),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.PrimaryAccent,
		textSize = 14,
		uiIconKey = "icon_garage_box",
		iconSize = 26,
		cornerRadius = Theme.Radii.Medium,
		layoutOrder = 4,
	})
	retBtn.button.Parent = inspBody
	retBtn.button.Activated:Connect(function()
		if not callbacks or not cachedSnapshot or not selectedPlateId or not cachedNearComputer or cachedBusy then
			return
		end
		local entries, _ = gatherVaultEntries(cachedSnapshot)
		local entry = findEntryByPlateId(entries, selectedPlateId)
		if entry then
			callbacks.onReturnToRack(entry.crateIndex, entry.plate.id)
		end
	end)
	returnToRackBtn = retBtn

	local fNote = Instance.new("TextLabel")
	fNote.Name = "VaultFarNote"
	fNote.BackgroundTransparency = 1
	fNote.Size = UDim2.new(1, 0, 0, 22)
	fNote.Text = "Подойдите к компьютеру гаража"
	fNote.TextColor3 = Theme.Colors.AccentAmber
	fNote.Font = Theme.Fonts.SemiBold
	fNote.TextSize = 12
	fNote.Visible = false
	fNote.LayoutOrder = 5
	fNote.Parent = inspBody
	farNoteLabel = fNote

	parentScroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateResponsiveSplit(parentScroll)
	end)
	hCard:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateResponsiveSplit(parentScroll)
	end)
	inspCard:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateResponsiveSplit(parentScroll)
	end)
	LaptopWindow.onPageVisibilityChanged("Vault", function(visible: boolean)
		isPageVisible = visible
		if visible then
			rebuildVaultCatalog()
			updateResponsiveSplit(parentScroll)
		end
		if preview3DHandle then
			preview3DHandle.setActive(visible and selectedPlateId ~= nil)
		end
	end)
	updateResponsiveSplit(parentScroll)
end

--- Renders all basement crate plates in read-only collection mode.
function VaultPage.render(
	snapshot: ProfileSnapshot,
	_autoRollActive: boolean,
	isBusy: boolean,
	isNearComputer: boolean?,
	_garageNumber: string?
)
	if not mounted then
		return
	end
	cachedSnapshot = snapshot
	cachedBusy = isBusy
	cachedNearComputer = if isNearComputer ~= nil then isNearComputer else true
	rebuildVaultCatalog()
end

return VaultPage
