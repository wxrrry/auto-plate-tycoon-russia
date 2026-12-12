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
local Workshop=require(ConfigFolder:WaitForChild("Workshop") :: ModuleScript)
local Progress=require(ConfigFolder:WaitForChild("ClubProgression") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

local UIFolder = script.Parent.Parent.Parent
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = UIFolder:WaitForChild("Components")
local GostPlateWidget = require(ComponentsFolder:WaitForChild("GostPlateWidget") :: ModuleScript)
local LaptopAssets = require(script.Parent.Parent:WaitForChild("LaptopAssets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord
type SlotKind = GameTypes.SlotKind

export type InventoryCallbacks = {
	onTrade: () -> (),
	onMount: (string) -> (),
	onUnMount: (string) -> (),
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
local window=require(script.Parent.Parent.LaptopWindow)
local K=require(UIFolder.Views.DashboardKit)
local phone:ScrollingFrame?=nil
local fitCollection:((number)->())?=nil
local matched=0
local segment=1
local pages=1
local jumpToSelection=false
local pageCaption:TextLabel?=nil
local prev:TextButton?=nil
local nextPage:TextButton?=nil

local mounted = false
local callbacks: InventoryCallbacks? = nil
local cachedBusy = false
local cachedNearComputer = true
local inspection: Frame? = nil
local selectedId: string? = nil
local query = ""
local byNewest = false
local activeFilter: FilterMode = "All"
local lastSnapshot: ProfileSnapshot? = nil
local lastRenderFingerprint = ""

local summaryLabel: TextLabel? = nil
local emptyLabel: TextLabel? = nil
local gridScroll: ScrollingFrame? = nil
local filterButtons: { [FilterMode]: ImageButton } = {}

local function createMiniPlate(plate: PlateRecord, large: boolean?): Frame
	local rColor = Theme.getRarityColor(plate.rarity)
	local handle = GostPlateWidget.create({
		width = if large then 268 else 148,
		height = if large then 82 else 46,
		letters = plate.letters,
		digits = plate.digits,
		region = plate.region,
		rarity = plate.rarity,
		showFooter = true,
		footerText = "О Р И Г И Н А Л",
		showStarBadge = false,
		glowColor = rColor,
		zIndex = 8,
	})
	return handle.root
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
	btn.AutoButtonColor = true
	btn.Interactable=not disabled
	btn.ImageTransparency = if disabled then 0.5 else 0
	btn.ZIndex = 8
	LaptopAssets.applySlice(btn, if disabled then "tab_inactive_9s" else sliceKey, 0.48)
	btn.Parent = parent

	local actLbl, shadow = LaptopAssets.createShadowedText(btn, "Lbl", {
		font = Enum.Font.GothamBold,
		text = text,
		color = if disabled then Color3.fromRGB(160, 174, 192) else Color3.fromRGB(255, 255, 255),
		textSize = Theme.Type.Body,
		truncate = Enum.TextTruncate.AtEnd,
		zIndex = 9,
	})
	for _,lbl in {actLbl,shadow} do
		lbl.TextScaled=true
		local cap=Instance.new("UITextSizeConstraint",lbl)
		cap.MaxTextSize=Theme.Type.Body
	end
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
	table.insert(parts,tostring(Workshop.saleBonus(snapshot,os.time())))
	table.insert(parts,tostring(snapshot.carPlateId))
	for car,id in snapshot.drive.mounts do table.insert(parts,car..id) end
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

local function utf8First(value:string):string
	return value:sub(1,(utf8.offset(value,2) or (#value+1))-1)
end
local searchField: TextBox? = nil
function InventoryPage.focusPlate(id:string)
	selectedId=id
	jumpToSelection=true
	activeFilter="All"
	query=""
	if searchField then searchField.Text="" end
	updateFilterButtonStyles()
	lastRenderFingerprint=""
end

local function rebuildGrid(snapshot: ProfileSnapshot)
	local saleBonus=Workshop.saleBonus(snapshot,os.time())
	if not gridScroll then
		return
	end
	for _, ch in gridScroll:GetChildren() do
		if ch:IsA("GuiObject") and not ch:IsA("UIGridLayout") then
			ch:Destroy()
		end
	end

	local side=inspection
	if not side then return end
	for _,node in side:GetChildren() do if not node:IsA("UIScale") then node:Destroy() end end
	Theme.addCorner(side,Theme.Radii.Medium)
	Theme.addStroke(side,Theme.Colors.BorderLight,1,.1)
	local filtered: { PlateRecord } = {}
	if snapshot.plates then
		for _, p in snapshot.plates do
			local key=string.upper(utf8First(p.letters)..p.digits..p.letters:sub(utf8First(p.letters):len()+1)..p.region):gsub("%s","")
			if matchesFilter(p) and (query=="" or key:find(query,1,true) or p.digits:find(query,1,true) or p.letters:find(query,1,true)) then
				table.insert(filtered, p)
			end
		end
	end

	table.sort(filtered, function(a: PlateRecord, b: PlateRecord): boolean
		local ra = EconomyConfig.RARITY_RANK[a.rarity] or 1
		local rb = EconomyConfig.RARITY_RANK[b.rarity] or 1
		if not byNewest and ra ~= rb then
			return ra > rb
		end
		return (a.rolledAt or 0) > (b.rolledAt or 0)
	end)

	if emptyLabel then
		emptyLabel.Visible = (#filtered == 0)
	end

	local limit=Theme.Layout.PageSize
	pages=math.max(1,math.ceil(#filtered/limit))
	if jumpToSelection then
		for i,item in filtered do
			if item.id==selectedId then segment=math.ceil(i/limit) break end
		end
		jumpToSelection=false
	end
	segment=math.clamp(segment,1,pages)
	local first=(segment-1)*limit+1
	local last=math.min(#filtered,segment*limit)
	matched=last-first+1
	if pageCaption then pageCaption.Text=segment.." / "..pages end
	if prev then prev.Interactable=segment>1 end
	if nextPage then nextPage.Interactable=segment<pages end
	if fitCollection then fitCollection(matched) end
	local autoSellLvl = if snapshot.upgrades then snapshot.upgrades.autoSell else 0
	local chosen=filtered[first]
	for index=first,last do
		if filtered[index].id==selectedId then chosen=filtered[index] break end
	end
	for idx=first,last do
		local plate=filtered[idx]
		local card = Instance.new("ImageButton")
		card.AutoButtonColor=true
		card.Activated:Connect(function()
			selectedId=plate.id
			if phone then phone.CanvasPosition=Vector2.zero end
			if lastSnapshot then rebuildGrid(lastSnapshot) end
		end)
		card.Name = `PlateCard_{plate.id}`
		card.LayoutOrder = idx
		card.ZIndex = 7
		LaptopAssets.applySlice(card, "status_pill_9s", 0.72)
		card.Parent = gridScroll

		local mini = createMiniPlate(plate)
		mini.Position = UDim2.fromOffset(10, 28)
		mini.Parent = card

		local raritySpec = EconomyConfig.RARITIES[plate.rarity]
		local rarityName = if raritySpec then raritySpec.displayName else plate.rarity
		local rColor = Theme.getReadableRarityTextColor(plate.rarity, Color3.fromRGB(18, 26, 40))

		Theme.addCorner(card,Theme.Radii.Medium)
		Theme.addStroke(card,if plate==chosen then Theme.Colors.AccentAmber else rColor,if plate==chosen then 2.5 else 1.25,0)
		card.BackgroundColor3=Theme.Club.Panel:Lerp(if plate==chosen then K.gold else rColor,if plate==chosen then .27 else .14)
		local rLbl = Instance.new("TextLabel")
		rLbl.BackgroundTransparency = 1
		rLbl.Position = UDim2.fromOffset(8, 84)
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
			false,
			saleBonus
		) or 0

		local pLbl = Instance.new("TextLabel")
		pLbl.BackgroundTransparency = 1
		pLbl.Position = UDim2.fromOffset(8, 5)
		pLbl.Size = UDim2.fromOffset(84, 16)
		pLbl.TextScaled=true
		local priceLimit=Instance.new("UITextSizeConstraint",pLbl)
		priceLimit.MaxTextSize=Theme.Type.Caption
		pLbl.Font = Enum.Font.GothamBold
		pLbl.Text = Theme.formatCurrency(sellPrice)
		pLbl.TextColor3 = Color3.fromRGB(74, 222, 128)
		pLbl.TextSize = 12
		pLbl.TextXAlignment = Enum.TextXAlignment.Left
		pLbl.ZIndex = 8
		pLbl.Parent = card

		local mountedHere=false
		for _,id in snapshot.drive.mounts do if id==plate.id then mountedHere=true break end end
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
		sLbl.Position = UDim2.fromOffset(94, 5)
		sLbl.Size = UDim2.fromOffset(66,16)
		sLbl.TextScaled=true
		local statusLimit=Instance.new("UITextSizeConstraint",sLbl)
		statusLimit.MaxTextSize=Theme.Type.Caption
		sLbl.Font = Enum.Font.GothamMedium
		sLbl.Text = table.concat(statusParts, "  •  ")
		sLbl.TextColor3 = if plate.locked then Color3.fromRGB(251, 191, 36) else Color3.fromRGB(168, 184, 206)
		sLbl.TextSize = 11
		sLbl.TextXAlignment = Enum.TextXAlignment.Right
		local wall=plate.placement and plate.placement.kind=="Wall"
		sLbl.Text=if mountedHere then "НА АВТО" elseif wall then "СТЕНА" elseif plate.placement then "ПОЛКА" else "СКЛАД"
		local hover=K.box(card,4,74,160,40,Theme.Club.Ink,6)
		hover.ZIndex=12 hover.Visible=false
		local luckText=K.text(hover,4,1,152,38,Progress.describe(plate),Theme.Club.Mint,13,true)
		luckText.TextWrapped=true luckText.ZIndex=13
		card.MouseEnter:Connect(function() hover.Visible=true end)
		card.MouseLeave:Connect(function() hover.Visible=false end)
		rLbl.TextXAlignment=Enum.TextXAlignment.Center
		sLbl.ZIndex = 8
		sLbl.Parent = card

		if plate~=chosen then continue end
		local function caption(y:number,txt:string,col:Color3,size:number)
			local t=Instance.new("TextLabel")
			t.BackgroundTransparency=1
			t.Text=txt t.TextColor3=col t.TextSize=size t.Font=Theme.Fonts.Bold
			t.Position=UDim2.fromOffset(5,y) t.Size=UDim2.fromOffset(320,26) t.ZIndex=8
			t.Parent=side
		end
		caption(8,"ИНСПЕКЦИЯ И ДЕЙСТВИЯ",Theme.Colors.TextPrimary,16)
		local big=createMiniPlate(plate,true)
		big.Position=UDim2.fromOffset(31,53)
		big.Parent=side
		caption(141,rarityName.."   •   "..sLbl.Text,rColor,16)
		caption(169,Progress.describe(plate),Theme.Club.Mint,14)
		createCardActionButton(side,if mountedHere then "Снять с авто" else "На авто","btn_green_9s",UDim2.fromOffset(114,200),UDim2.fromOffset(112,52),cachedBusy or wall==true,function()
			if callbacks then
				if mountedHere then callbacks.onUnMount(plate.id) else callbacks.onMount(plate.id) end
			end
		end)
		createCardActionButton(side,"ОБМЕН","btn_blue_9s",UDim2.fromOffset(232,200),UDim2.fromOffset(87,52),plate.bound==true or plate.paid==true or mountedHere or plate.locked==true or plate.placement~=nil,function() if callbacks then callbacks.onTrade() end end)
		local price=pLbl:Clone()
		price.Position=UDim2.fromOffset(10,203) price.Size=UDim2.fromOffset(98,42)
		price.TextScaled=true price.TextXAlignment=Enum.TextXAlignment.Center price.Parent=side
		local slot=0
		local function action(_parent:Instance,txt:string,style:string,_pos:UDim2,_size:UDim2,disabled:boolean,cb:()->())
			local x=12+158*(slot%2)
			local y=258+56*math.floor(slot/2)
			slot+=1
			createCardActionButton(side,txt,style,UDim2.fromOffset(x,y),UDim2.fromOffset(148,52),disabled or (mountedHere and (txt=="На стену" or txt=="Стена")),cb)
		end
		local placementKind = if plate.placement then plate.placement.kind else nil
		local isOnRack = (placementKind == "Rack")
		local isLocked = plate.locked == true
		local canOperate = cachedNearComputer and not cachedBusy

		if placementKind == nil then
			action(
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
			action(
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
			action(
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
			action(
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
			action(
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
			action(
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

		action(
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

		local canSell = canOperate and isOnRack and not isLocked and not mountedHere and not plate.paid
		action(
			card,
			if plate.paid then "Личный" elseif mountedHere then "На авто" elseif isLocked then "Зам." elseif not isOnRack then "В стел." else "Продать",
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
	local art=require(script.Parent.Parent.Parent.ReferenceArt)
	art(topBar,"bag",12,7,34,34,7)

	local sumLbl = Instance.new("TextLabel")
	sumLbl.BackgroundTransparency = 1
	sumLbl.Position = UDim2.fromOffset(55, 0)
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
		fBtn.Size = UDim2.fromOffset(116, 42)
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
			segment=1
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
	scroll.Position = UDim2.fromOffset(12, 57)
	scroll.Size = UDim2.fromOffset(697,336)
	local pane=Instance.new("Frame")
	pane.BackgroundColor3=Theme.Colors.SurfaceMuted
	pane.Position=UDim2.fromOffset(716,11)
	pane.Size=UDim2.fromOffset(330,382)
	pane.ZIndex=6 pane.Parent=bodyPanel
	inspection=pane
	local search=Instance.new("TextBox")
	searchField=search
	search.ClearTextOnFocus=false search.Text=""
	search.PlaceholderText="Поиск по номеру или региону"
	search.Font=Theme.Fonts.SemiBold search.TextSize=15
	search.TextColor3=Theme.Colors.TextPrimary search.PlaceholderColor3=Theme.Colors.TextSecondary
	search.BackgroundColor3=Theme.Colors.SurfaceMuted
	search.Position=UDim2.fromOffset(12,7) search.Size=UDim2.fromOffset(330,44)
	search.ZIndex=7 search.Parent=bodyPanel
	Theme.addCorner(search,Theme.Radii.Medium)
	search:GetPropertyChangedSignal("Text"):Connect(function()
		query=search.Text:upper():gsub("%s","")
		for lower,upper in {["а"]="А",["в"]="В",["е"]="Е",["к"]="К",["м"]="М",["н"]="Н",["о"]="О",["р"]="Р",["с"]="С",["т"]="Т",["у"]="У",["х"]="Х"} do query=query:gsub(lower,upper) end
		scroll.CanvasPosition=Vector2.zero
		segment=1
		if lastSnapshot then rebuildGrid(lastSnapshot) end
	end)
	local sortBtn:ImageButton
	sortBtn=createCardActionButton(bodyPanel,"Сначала редкие","tab_inactive_9s",UDim2.fromOffset(352,7),UDim2.fromOffset(174,44),false,function()
		byNewest=not byNewest
		segment=1
		for _,c in sortBtn:GetDescendants() do if c:IsA("TextLabel") then c.Text=if byNewest then "Сначала новые" else "Сначала редкие" end end
		if lastSnapshot then rebuildGrid(lastSnapshot) end
	end)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Color3.fromRGB(56, 189, 248)
	scroll.ZIndex = 6
	scroll.Parent = bodyPanel
	gridScroll = scroll
	local pager=K.box(bodyPanel,534,7,166,44,K.base,Theme.Layout.Radius)
	pager.ZIndex=7
	local function turn(delta:number)
		local dest=math.clamp(segment+delta,1,pages)
		if dest==segment then return end
		segment=dest
		scroll.CanvasPosition=Vector2.zero
		if lastSnapshot then rebuildGrid(lastSnapshot) end
	end
	prev=K.button(pager,0,0,44,44,"<",K.raised,function() turn(-1) end)
	local nextButton=K.button(pager,122,0,44,44,">",K.raised,function() turn(1) end)
	nextButton.Position=UDim2.new(1,-44,0,0)
	nextPage=nextButton
	local counter=K.text(pager,48,0,0,44,"1 / 1",K.gold,Theme.Type.Body,true)
	counter.Size=UDim2.new(1,-96,1,0)
	pageCaption=counter

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(166, 105)
	grid.CellPadding = UDim2.fromOffset(7, 9)
	grid.FillDirectionMaxCells=4
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll

	local emp = Instance.new("TextLabel")
	emp.BackgroundTransparency = 1
	emp.Position=UDim2.fromOffset(10,60)
	emp.Size=UDim2.fromOffset(680,310)
	emp.Font = Enum.Font.GothamBold
	emp.Text = "Здесь пока пусто. Проверьте фильтры или откройте «Выбивание»."
	emp.TextColor3 = Color3.fromRGB(168, 184, 206)
	emp.TextSize = 15
	emp.Visible = false
	emp.ZIndex = 7
	emp.Parent = bodyPanel
	local emptyArt=art(emp,"illus_empty_rack",0,0,208,90,8)
	if emptyArt then
		emptyArt.AnchorPoint=Vector2.new(.5,1)
		emptyArt.Position=UDim2.new(.5,0,.5,-32)
	end
	emp.TextWrapped=true
	emptyLabel = emp
	local scale=Instance.new("UIScale",pane)
	local filters=K.box(root,0,0,0,0,K.base)
	filters.BackgroundTransparency=1
	local jump=K.button(root,0,0,0,0,"Перейти к компьютеру",Theme.Colors.Primary,window.teleport)
	jump.Visible=false
	grid.HorizontalAlignment=Enum.HorizontalAlignment.Center
	window.responsive("Inventory",function(page,w,move)
		if w==0 then
			fitCollection=nil
			phone=nil
			jump.Visible=false
			scale.Scale=1
			grid.FillDirectionMaxCells=4
			scroll.AutomaticCanvasSize=Enum.AutomaticSize.Y
			scroll.CanvasSize=UDim2.fromOffset(0,0)
			scroll.ScrollBarThickness=6
			scroll.ScrollingEnabled=true
			return
		end
		phone=page
		local touch=Theme.Layout.Touch
		local row=Theme.Layout.Row
		local cols=math.max(1,math.floor(w/173))
		grid.FillDirectionMaxCells=cols
		scroll.AutomaticCanvasSize=Enum.AutomaticSize.None
		scroll.CanvasPosition=Vector2.zero
		scroll.ScrollBarThickness=0
		scroll.ScrollingEnabled=false
		scale.Scale=math.min(1,(w-2)/330)
		move(filters,page,0,0,w,touch)
		for index,spec in FILTER_SPECS do
			local button=filterButtons[spec.id]
			move(button,filters,(index-1)*math.floor(w/4),0,math.floor(w/4)-3,touch)
		end
		move(search,page,0,row,w-108,touch)
		search.PlaceholderText="Номер или регион"
		move(sortBtn,page,w-104,row,104,touch)
		fitCollection=function(count:number)
			local y=row*2
			jump.Visible=not cachedNearComputer
			if jump.Visible then
				move(jump,page,2,y,w-4,touch)
				y+=row
			end
			if count>0 then
				move(pane,page,math.floor((w-330*scale.Scale)/2),y,330,372)
				y+=math.ceil(372*scale.Scale)+Theme.Layout.Gap
			else
				move(pane,page,0,y,0,0)
			end
			move(pager,page,2,y,w-4,touch)
			y+=row
			move(emp,page,0,y,w,268)
			local h=math.ceil(count/cols)*114
			scroll.CanvasSize=UDim2.fromOffset(0,h)
			move(scroll,page,0,y,w,h)
			page.CanvasSize=UDim2.fromOffset(0,y+math.max(h,if count==0 then 268 else 0))
		end
		if fitCollection then fitCollection(matched) end
	end)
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
