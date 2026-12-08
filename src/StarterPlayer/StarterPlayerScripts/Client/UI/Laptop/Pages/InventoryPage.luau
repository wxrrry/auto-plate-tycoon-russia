--!strict
--[[
	InventoryPage: PNG + 9-slice Player License Plates Inventory ("МОИ НОМЕРА / INVENTORY").
	Displays all collected plates sorted by rarity & recency, with filters and
	server-authoritative Place (Rack/Wall), Remove, Lock/Unlock, and Sell actions.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local PlateRarityConfig = require(ConfigFolder:WaitForChild("PlateRarityConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

local UIFolder = script.Parent.Parent.Parent
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local LaptopAssets = require(script.Parent.Parent:WaitForChild("LaptopAssets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord
type SlotKind = GameTypes.SlotKind

export type InventoryCallbacks = {
	onPlacePlate: (plateId: string, slotKind: SlotKind) -> (),
	onRemovePlate: (plateId: string) -> (),
	onSellPlate: (plateId: string) -> (),
	onToggleLock: (plateId: string, nextLocked: boolean) -> (),
}

type FilterMode = "All" | "Unplaced" | "Placed" | "RarePlus"

local FILTER_SPECS: { { id: FilterMode, label: string } } = {
	{ id = "All", label = "Все" },
	{ id = "Unplaced", label = "Склад" },
	{ id = "Placed", label = "В гараже" },
	{ id = "RarePlus", label = "Редкие+" },
}

local InventoryPage = {}

local mounted = false
local callbacks: InventoryCallbacks? = nil
local cachedBusy = false
local cachedNearComputer = true
local activeFilter: FilterMode = "All"
local lastSnapshot: ProfileSnapshot? = nil
local lastRenderFingerprint = ""

local summaryLabel: TextLabel? = nil
local emptyLabel: TextLabel? = nil
local gridScroll: ScrollingFrame? = nil
local filterButtons: { [FilterMode]: ImageButton } = {}

local function formatSpacePlate(letters: string, digits: string): string
	local chars = PlateFormatter.splitLetters(letters)
	if #chars == 3 then
		return `{chars[1]} {digits} {chars[2]}{chars[3]}`
	end
	return `{letters} {digits}`
end

local function createMiniPlate(plate: PlateRecord): Frame
	local width = 148
	local height = 40
	local rColor = Theme.getRarityColor(plate.rarity)

	local root = Instance.new("Frame")
	root.Name = "MiniGostPlate"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(width, height)

	local glowBox = Instance.new("Frame")
	glowBox.Position = UDim2.fromOffset(2, 2)
	glowBox.Size = UDim2.new(1, -4, 1, -4)
	glowBox.BackgroundTransparency = 1
	glowBox.ZIndex = 7
	Theme.addCorner(glowBox, UDim.new(0, 6))
	Theme.addStroke(glowBox, rColor, 1.8, 0.15)
	glowBox.Parent = root

	local bg = Instance.new("ImageLabel")
	bg.Size = UDim2.fromScale(1, 1)
	bg.ZIndex = 8
	LaptopAssets.applySlice(bg, "plate_frame_9s", 0.52)
	bg.Parent = root

	local face = Instance.new("Frame")
	face.BackgroundTransparency = 1
	face.Position = UDim2.fromOffset(7, 6)
	face.Size = UDim2.fromOffset(width - 14, height - 12)
	face.ZIndex = 9
	face.Parent = root

	local divX = math.floor((width - 14) * 0.74)
	local mainLbl = Instance.new("TextLabel")
	mainLbl.BackgroundTransparency = 1
	mainLbl.Position = UDim2.fromOffset(2, 0)
	mainLbl.Size = UDim2.fromOffset(divX - 4, height - 12)
	mainLbl.Font = Enum.Font.GothamBlack
	mainLbl.Text = formatSpacePlate(plate.letters, plate.digits)
	mainLbl.TextColor3 = Color3.fromRGB(16, 20, 28)
	mainLbl.TextScaled = false
	mainLbl.TextWrapped = false
	mainLbl.ClipsDescendants = true
	mainLbl.TextSize = 12
	mainLbl.ZIndex = 10
	mainLbl.Parent = face

	local div = Instance.new("Frame")
	div.Position = UDim2.fromOffset(divX, -2)
	div.Size = UDim2.new(0, 1.5, 1, 4)
	div.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
	div.BorderSizePixel = 0
	div.ZIndex = 10
	div.Parent = face

	local rightW = (width - 14) - divX - 3
	local regLbl = Instance.new("TextLabel")
	regLbl.BackgroundTransparency = 1
	regLbl.Position = UDim2.fromOffset(divX + 2, 0)
	regLbl.Size = UDim2.fromOffset(rightW, math.floor((height - 12) * 0.58))
	regLbl.Font = Enum.Font.GothamBold
	regLbl.Text = plate.region
	regLbl.TextColor3 = Color3.fromRGB(16, 20, 28)
	regLbl.TextScaled = false
	regLbl.TextWrapped = false
	regLbl.TextSize = 10
	regLbl.ZIndex = 10
	regLbl.Parent = face

	local rusLbl = Instance.new("TextLabel")
	rusLbl.BackgroundTransparency = 1
	rusLbl.Position = UDim2.fromOffset(divX + 2, math.floor((height - 12) * 0.58))
	rusLbl.Size = UDim2.fromOffset(math.floor(rightW * 0.48), 9)
	rusLbl.Font = Enum.Font.GothamBold
	rusLbl.Text = "RUS"
	rusLbl.TextColor3 = Color3.fromRGB(24, 30, 40)
	rusLbl.TextScaled = true
	rusLbl.ZIndex = 10
	rusLbl.Parent = face

	local flag = Instance.new("Frame")
	flag.AnchorPoint = Vector2.new(1, 0.5)
	flag.Position = UDim2.new(1, -2, 0.78, 0)
	flag.Size = UDim2.fromOffset(12, 7)
	flag.BackgroundTransparency = 1
	flag.ZIndex = 10
	flag.Parent = face

	local stripes = {
		Color3.fromRGB(246, 248, 252),
		Color3.fromRGB(30, 88, 214),
		Color3.fromRGB(216, 40, 52),
	}
	for idx, col in stripes do
		local st = Instance.new("Frame")
		st.Position = UDim2.fromScale(0, (idx - 1) / 3)
		st.Size = UDim2.fromScale(1, 1 / 3 + 0.03)
		st.BackgroundColor3 = col
		st.BorderSizePixel = 0
		st.ZIndex = 10
		st.Parent = flag
	end

	return root
end

local function createCardActionButton(
	parent: Instance,
	text: string,
	sliceKey: string,
	pos: UDim2,
	size: UDim2,
	disabled: boolean,
	onClick: () -> ()
): ImageButton
	local btn = Instance.new("ImageButton")
	btn.Position = pos
	btn.Size = size
	btn.AutoButtonColor = false
	btn.ImageTransparency = if disabled then 0.5 else 0
	btn.ZIndex = 8
	LaptopAssets.applySlice(btn, sliceKey, 0.48)
	btn.Parent = parent

	local actLbl, _ = LaptopAssets.createShadowedText(btn, "Lbl", {
		font = Enum.Font.GothamBold,
		text = text,
		color = if disabled then Color3.fromRGB(160, 174, 192) else Color3.fromRGB(255, 255, 255),
		textSize = 11,
		truncate = Enum.TextTruncate.AtEnd,
		zIndex = 9,
	})
	local actStroke = Instance.new("UIStroke")
	actStroke.Color = Color3.fromRGB(14, 20, 32)
	actStroke.Thickness = 1.1
	actStroke.Transparency = 0.25
	actStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	actStroke.Parent = actLbl

	btn.Activated:Connect(function()
		if not disabled and not cachedBusy then
			onClick()
		end
	end)
	return btn
end

local function matchesFilter(plate: PlateRecord): boolean
	if activeFilter == "All" then
		return true
	elseif activeFilter == "Unplaced" then
		return plate.placement == nil
	elseif activeFilter == "Placed" then
		return plate.placement ~= nil
	elseif activeFilter == "RarePlus" then
		return PlateRarityConfig.isRareOrBetter(plate.rarity)
	end
	return true
end

local function updateFilterButtonStyles()
	for id, btn in filterButtons do
		local selected = (id == activeFilter)
		LaptopAssets.applySlice(btn, if selected then "tab_active_9s" else "tab_inactive_9s", 0.52)
	end
end

local function buildFingerprint(snapshot: ProfileSnapshot): string
	local parts = table.create((if snapshot.plates then #snapshot.plates else 0) + 4)
	table.insert(parts, tostring(activeFilter))
	table.insert(parts, tostring(snapshot.upgrades.autoSell))
	table.insert(parts, tostring(cachedNearComputer))
	table.insert(parts, tostring(cachedBusy))
	if snapshot.plates then
		for _, p in snapshot.plates do
			local kind = if p.placement then p.placement.kind else "-"
			local slot = if p.placement then tostring(p.placement.slot) else "0"
			table.insert(parts, `{p.id}:{p.locked and 1 or 0}:{kind}:{slot}`)
		end
	end
	return table.concat(parts, "|")
end

local function rebuildGrid(snapshot: ProfileSnapshot)
	if not gridScroll then
		return
	end
	for _, ch in gridScroll:GetChildren() do
		if ch:IsA("GuiObject") and not ch:IsA("UIGridLayout") then
			ch:Destroy()
		end
	end

	local filtered: { PlateRecord } = {}
	if snapshot.plates then
		for _, p in snapshot.plates do
			if matchesFilter(p) then
				table.insert(filtered, p)
			end
		end
	end

	table.sort(filtered, function(a: PlateRecord, b: PlateRecord): boolean
		local ra = EconomyConfig.RARITY_RANK[a.rarity] or 1
		local rb = EconomyConfig.RARITY_RANK[b.rarity] or 1
		if ra ~= rb then
			return ra > rb
		end
		return (a.rolledAt or 0) > (b.rolledAt or 0)
	end)

	if emptyLabel then
		emptyLabel.Visible = (#filtered == 0)
	end

	local autoSellLvl = if snapshot.upgrades then snapshot.upgrades.autoSell else 0
	for idx, plate in filtered do
		local card = Instance.new("ImageLabel")
		card.Name = `PlateCard_{plate.id}`
		card.LayoutOrder = idx
		card.ZIndex = 7
		LaptopAssets.applySlice(card, "status_pill_9s", 0.72)
		card.Parent = gridScroll

		local mini = createMiniPlate(plate)
		mini.Position = UDim2.fromOffset(10, 10)
		mini.ZIndex = 8
		mini.Parent = card

		local raritySpec = EconomyConfig.RARITIES[plate.rarity]
		local rarityName = if raritySpec then raritySpec.displayName else plate.rarity
		local rColor = Theme.getReadableRarityTextColor(plate.rarity, Color3.fromRGB(18, 26, 40))

		local rLbl = Instance.new("TextLabel")
		rLbl.BackgroundTransparency = 1
		rLbl.Position = UDim2.fromOffset(166, 8)
		rLbl.Size = UDim2.fromOffset(152, 16)
		rLbl.Font = Enum.Font.GothamBlack
		rLbl.Text = rarityName
		rLbl.TextColor3 = rColor
		rLbl.TextSize = 12
		rLbl.TextXAlignment = Enum.TextXAlignment.Left
		rLbl.TextTruncate = Enum.TextTruncate.AtEnd
		rLbl.ZIndex = 8
		rLbl.Parent = card

		local sellPrice = EconomyConfig.getPlateSellPriceForPlate(
			plate.rarity,
			plate.letters,
			plate.digits,
			plate.region,
			plate.priceVariance,
			autoSellLvl,
			false
		) or 0

		local pLbl = Instance.new("TextLabel")
		pLbl.BackgroundTransparency = 1
		pLbl.Position = UDim2.fromOffset(166, 26)
		pLbl.Size = UDim2.fromOffset(152, 16)
		pLbl.Font = Enum.Font.GothamBold
		pLbl.Text = Theme.formatCurrency(sellPrice)
		pLbl.TextColor3 = Color3.fromRGB(74, 222, 128)
		pLbl.TextSize = 12
		pLbl.TextXAlignment = Enum.TextXAlignment.Left
		pLbl.ZIndex = 8
		pLbl.Parent = card

		local statusParts: { string } = {}
		if plate.placement then
			local placeName = if plate.placement.kind == "Wall" then "Стена" else "Стеллаж"
			table.insert(statusParts, `{placeName} #{plate.placement.slot}`)
		else
			table.insert(statusParts, "На складе")
		end
		if plate.locked then
			table.insert(statusParts, "[ЗАМОК]")
		end

		local sLbl = Instance.new("TextLabel")
		sLbl.BackgroundTransparency = 1
		sLbl.Position = UDim2.fromOffset(12, 54)
		sLbl.Size = UDim2.new(1, -24, 0, 16)
		sLbl.Font = Enum.Font.GothamMedium
		sLbl.Text = table.concat(statusParts, "  •  ")
		sLbl.TextColor3 = if plate.locked then Color3.fromRGB(251, 191, 36) else Color3.fromRGB(168, 184, 206)
		sLbl.TextSize = 11
		sLbl.TextXAlignment = Enum.TextXAlignment.Left
		sLbl.ZIndex = 8
		sLbl.Parent = card

		-- Action buttons row (Y=74..108)
		local placementKind = if plate.placement then plate.placement.kind else nil
		local isOnRack = (placementKind == "Rack")
		local isLocked = plate.locked == true
		local canOperate = cachedNearComputer and not cachedBusy

		if placementKind == nil then
			createCardActionButton(
				card,
				"Стеллаж",
				"btn_blue_9s",
				UDim2.fromOffset(10, 74),
				UDim2.fromOffset(74, 34),
				not canOperate,
				function()
					if callbacks then
						callbacks.onPlacePlate(plate.id, "Rack")
					end
				end
			)
			createCardActionButton(
				card,
				"Стена",
				"btn_gold_9s",
				UDim2.fromOffset(88, 74),
				UDim2.fromOffset(72, 34),
				not canOperate,
				function()
					if callbacks then
						callbacks.onPlacePlate(plate.id, "Wall")
					end
				end
			)
		elseif placementKind == "Rack" then
			createCardActionButton(
				card,
				"На стену",
				"btn_gold_9s",
				UDim2.fromOffset(10, 74),
				UDim2.fromOffset(76, 34),
				not canOperate,
				function()
					if callbacks then
						callbacks.onPlacePlate(plate.id, "Wall")
					end
				end
			)
			createCardActionButton(
				card,
				"Снять",
				"btn_blue_9s",
				UDim2.fromOffset(90, 74),
				UDim2.fromOffset(70, 34),
				not canOperate,
				function()
					if callbacks then
						callbacks.onRemovePlate(plate.id)
					end
				end
			)
		else
			createCardActionButton(
				card,
				"Стеллаж",
				"btn_blue_9s",
				UDim2.fromOffset(10, 74),
				UDim2.fromOffset(76, 34),
				not canOperate,
				function()
					if callbacks then
						callbacks.onPlacePlate(plate.id, "Rack")
					end
				end
			)
			createCardActionButton(
				card,
				"Снять",
				"btn_blue_9s",
				UDim2.fromOffset(90, 74),
				UDim2.fromOffset(70, 34),
				not canOperate,
				function()
					if callbacks then
						callbacks.onRemovePlate(plate.id)
					end
				end
			)
		end

		createCardActionButton(
			card,
			if isLocked then "Откр." else "Замок",
			if isLocked then "tab_active_9s" else "tab_inactive_9s",
			UDim2.fromOffset(164, 74),
			UDim2.fromOffset(66, 34),
			not canOperate,
			function()
				if callbacks then
					callbacks.onToggleLock(plate.id, not isLocked)
				end
			end
		)

		local canSell = canOperate and isOnRack and not isLocked
		createCardActionButton(
			card,
			if isLocked then "Зам." elseif not isOnRack then "В стел." else "Продать",
			if canSell then "btn_green_9s" else "tab_inactive_9s",
			UDim2.fromOffset(234, 74),
			UDim2.fromOffset(84, 34),
			not canSell,
			function()
				if callbacks then
					callbacks.onSellPlate(plate.id)
				end
			end
		)
	end
end

--- Mounts the Inventory management grid inside `parentFrame`.
function InventoryPage.mount(parentFrame: ScrollingFrame, cb: InventoryCallbacks)
	if mounted then
		return
	end
	mounted = true
	callbacks = cb

	local root = Instance.new("Frame")
	root.Name = "InventoryDashboardRoot"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = 4
	root.Parent = parentFrame

	-- Top Header Strip (X=10, Y=4, W=1056, H=48)
	local topBar = Instance.new("ImageLabel")
	topBar.Name = "InventoryHeader"
	topBar.Position = UDim2.fromOffset(10, 4)
	topBar.Size = UDim2.fromOffset(1056, 48)
	topBar.ZIndex = 5
	LaptopAssets.applySlice(topBar, "panel_header_9s", 0.72)
	topBar.Parent = root

	local sumLbl = Instance.new("TextLabel")
	sumLbl.BackgroundTransparency = 1
	sumLbl.Position = UDim2.fromOffset(16, 0)
	sumLbl.Size = UDim2.fromOffset(520, 48)
	sumLbl.Font = Enum.Font.GothamBlack
	sumLbl.Text = `МОИ НОМЕРА: 0/{ProfileConfig.MAX_COLLECTION_SIZE}`
	sumLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	sumLbl.TextSize = 14
	sumLbl.TextXAlignment = Enum.TextXAlignment.Left
	sumLbl.ZIndex = 6
	sumLbl.Parent = topBar
	summaryLabel = sumLbl

	table.clear(filterButtons)
	for idx, spec in FILTER_SPECS do
		local fx = 558 + (idx - 1) * 122
		local fBtn = Instance.new("ImageButton")
		fBtn.Name = `Filter_{spec.id}`
		fBtn.AnchorPoint = Vector2.new(0, 0.5)
		fBtn.Position = UDim2.new(0, fx, 0.5, 0)
		fBtn.Size = UDim2.fromOffset(116, 36)
		fBtn.AutoButtonColor = false
		fBtn.ZIndex = 6
		fBtn.Parent = topBar
		filterButtons[spec.id] = fBtn

		local fLbl, _ = LaptopAssets.createShadowedText(fBtn, "Lbl", {
			font = Enum.Font.GothamBold,
			text = spec.label,
			color = Color3.fromRGB(255, 255, 255),
			textSize = 12,
			zIndex = 7,
		})
		local fStroke = Instance.new("UIStroke")
		fStroke.Color = Color3.fromRGB(14, 20, 32)
		fStroke.Thickness = 1.2
		fStroke.Transparency = 0.25
		fStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		fStroke.Parent = fLbl

		fBtn.Activated:Connect(function()
			activeFilter = spec.id
			updateFilterButtonStyles()
			if lastSnapshot then
				lastRenderFingerprint = ""
				InventoryPage.render(lastSnapshot, false, cachedBusy, cachedNearComputer)
			end
		end)
	end
	updateFilterButtonStyles()

	-- Main Inventory Grid Card (X=10, Y=58, W=1056, H=404)
	local bodyPanel = Instance.new("ImageLabel")
	bodyPanel.Name = "InventoryGridPanel"
	bodyPanel.Position = UDim2.fromOffset(10, 58)
	bodyPanel.Size = UDim2.fromOffset(1056, 404)
	bodyPanel.ZIndex = 5
	LaptopAssets.applySlice(bodyPanel, "panel_card_9s", 0.72)
	bodyPanel.Parent = root

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "InventoryScroll"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(14, 14)
	scroll.Size = UDim2.new(1, -28, 1, -28)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Color3.fromRGB(56, 189, 248)
	scroll.ZIndex = 6
	scroll.Parent = bodyPanel
	gridScroll = scroll

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(330, 116)
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll

	local emp = Instance.new("TextLabel")
	emp.BackgroundTransparency = 1
	emp.Size = UDim2.fromScale(1, 1)
	emp.Font = Enum.Font.GothamBold
	emp.Text = "Номера не найдены. Нажмите [КРУТИТЬ 1X] на вкладке «ВЫБИВАНИЕ»!"
	emp.TextColor3 = Color3.fromRGB(168, 184, 206)
	emp.TextSize = 15
	emp.Visible = false
	emp.ZIndex = 7
	emp.Parent = bodyPanel
	emptyLabel = emp
end

--- Renders player's plate inventory & placement actions cleanly when changed.
function InventoryPage.render(
	snapshot: ProfileSnapshot,
	_autoRollActive: boolean,
	isBusy: boolean,
	isNearComputer: boolean?,
	_garageNumber: string?
)
	if not mounted then
		return
	end

	lastSnapshot = snapshot
	cachedBusy = isBusy
	cachedNearComputer = if isNearComputer == nil then true else isNearComputer

	local totalPlates = if snapshot.plates then #snapshot.plates else 0
	local rackCount = 0
	if snapshot.garageRackPlacements then
		for _ in snapshot.garageRackPlacements do
			rackCount += 1
		end
	end
	local wallCount = 0
	if snapshot.wallPlacements then
		for _ in snapshot.wallPlacements do
			wallCount += 1
		end
	end
	local maxRack = UpgradeConfig.getUnlockedRackSlots(snapshot)
	local maxWall = UpgradeConfig.getUnlockedWallSlots(snapshot)

	if summaryLabel then
		summaryLabel.Text = `МОИ НОМЕРА: {totalPlates}/{ProfileConfig.MAX_COLLECTION_SIZE}   •   Стеллаж: {rackCount}/{maxRack}   •   Стена: {wallCount}/{maxWall}`
	end

	local fp = buildFingerprint(snapshot)
	if fp ~= lastRenderFingerprint then
		lastRenderFingerprint = fp
		rebuildGrid(snapshot)
	end
end

return InventoryPage
