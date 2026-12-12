--!strict
--[[
	UpgradePage: PNG + 9-slice Equipment & Automation Upgrades screen for the
	Garage Computer ("УЛУЧШЕНИЕ / UPGRADE").
	Reads UpgradeConfig & EconomyConfig and invokes server-authoritative PurchaseUpgrade,
	SetAutoRollEnabled, and UpdateAutomationSettings endpoints via LaptopController.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)

local UIFolder = script.Parent.Parent.Parent
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local LaptopAssets = require(script.Parent.Parent:WaitForChild("LaptopAssets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type UpgradeKind = GameTypes.UpgradeKind

export type UpgradeCallbacks = {
	onPurchaseUpgrade: (upgradeId: UpgradeKind) -> (),
	onSelectBatchCount: (count: number) -> (),
	onToggleAutoRoll: (nextEnabled: boolean) -> (),
	onToggleAutoSell: (nextEnabled: boolean) -> (),
	onBackToRoll: () -> (),
}

type UpgradeRowHandle = {
	id: UpgradeKind,
	levelLabel: TextLabel,
	effectLabel: TextLabel,
	buyBtn: ImageButton,
	buyBtnLabel: TextLabel,
	buyBtnShadow: TextLabel,
}

local COLOR_GOLD = Color3.fromRGB(251, 191, 36)
local COLOR_EMERALD = Color3.fromRGB(74, 222, 128)
local COLOR_CYAN = Color3.fromRGB(56, 189, 248)

local UpgradePage = {}
local window=require(script.Parent.Parent.LaptopWindow)

local mounted = false
local callbacks: UpgradeCallbacks? = nil
local cachedBusy = false
local cachedNearComputer = true
local cachedAutoRollActive = false
local cachedAutoRollUnlocked = false
local cachedAutoSellUnlocked = false
local cachedAutoSellEnabled = false

local rowHandles: { UpgradeRowHandle } = {}
local batchButtons: { [number]: { btn: ImageButton, label: TextLabel } } = {}
local autoRollBtn: ImageButton? = nil
local autoRollBtnLbl: TextLabel? = nil
local autoRollBtnSh: TextLabel? = nil
local autoRollStatusLbl: TextLabel? = nil

local autoSellBtn: ImageButton? = nil
local autoSellBtnLbl: TextLabel? = nil
local autoSellBtnSh: TextLabel? = nil
local autoSellStatusLbl: TextLabel? = nil

--- Mounts the Upgrades & Automation page inside `parentFrame`.
function UpgradePage.mount(parentFrame: ScrollingFrame, cb: UpgradeCallbacks)
	if mounted then
		return
	end
	mounted = true
	callbacks = cb

	local root = Instance.new("Frame")
	root.Name = "UpgradeDashboardRoot"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = 4
	root.Parent = parentFrame

	-- =========================================================================
	-- LEFT PANEL: EQUIPMENT & GARAGE UPGRADES LIST (X=10, Y=4, W=700, H=456)
	-- =========================================================================
	local listPanel = Instance.new("ImageLabel")
	listPanel.Name = "UpgradeListPanel"
	listPanel.Position = UDim2.fromOffset(10, 4)
	listPanel.Size = UDim2.fromOffset(700, 456)
	listPanel.ZIndex = 5
	LaptopAssets.applySlice(listPanel, "panel_card_9s", 0.72)
	listPanel.Parent = root

	local listHeader = Instance.new("ImageLabel")
	listHeader.Name = "ListHeader"
	listHeader.Position = UDim2.fromOffset(12, 10)
	listHeader.Size = UDim2.new(1, -24, 0, 40)
	listHeader.ZIndex = 6
	LaptopAssets.applySlice(listHeader, "panel_header_9s", 0.72)
	listHeader.Parent = listPanel

	LaptopAssets.createShadowedText(listHeader, "Title", {
		font = Enum.Font.GothamBlack,
		text = "МАСТЕРСКАЯ",
		color = Color3.fromRGB(255, 255, 255),
		textSize = 15,
		zIndex = 7,
	})

	local box=require(UIFolder.Views.DashboardKit).button(listHeader,4,-2,148,44,"Мой бокс",Theme.Colors.Success,function()
		require(UIFolder.Parent.Controllers.DriveController).show("Workshop")
	end)
	box.ZIndex=10
	local toTree=require(UIFolder.Views.DashboardKit).button(listHeader,0,-2,148,44,"Тюнинг авто",Theme.Colors.Primary,function()
		require(UIFolder.Parent.Controllers.DriveController).show("Tree")
	end)
	toTree.Position=UDim2.new(1,-152,0,-2)
	toTree.ZIndex=10
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "UpgradeScroll"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(12, 56)
	scroll.Size = UDim2.new(1, -24, 1, -68)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = COLOR_CYAN
	scroll.ZIndex = 6
	scroll.Parent = listPanel

	local art=require(script.Parent.Parent.Parent:WaitForChild("ReferenceArt") :: ModuleScript)
	Theme.stripes(listHeader,164,8,9)
	local listLayout = Instance.new("UIGridLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.CellSize=UDim2.fromOffset(216,189)
	listLayout.CellPadding=UDim2.fromOffset(8,8)
	listLayout.FillDirectionMaxCells=3
	listLayout.Parent = scroll

	table.clear(rowHandles)
	for idx, upgradeId in UpgradeConfig.UPGRADE_ORDER do
		local def = (UpgradeConfig.DEFINITIONS :: { [string]: UpgradeConfig.UpgradeDefinition })[upgradeId]
		if not def then
			continue
		end

		local card = Instance.new("ImageLabel")
		card.Name = `UpgradeRow_{upgradeId}`
		card.Size = UDim2.new(1, -10, 0, 74)
		card.LayoutOrder = idx
		card.ZIndex = 7
		LaptopAssets.applySlice(card, "status_pill_9s", 0.75)
		card.Parent = scroll
		local illustration=({"roll","icon_auto_turbo","money","illus_empty_rack","bench","cellar","clover","rewards","garage"})[idx] or "tune"
		art(card,illustration,5,28,206,64,8)
		Theme.addCorner(card,Theme.Radii.Medium)
		Theme.addStroke(card,Theme.Colors.BorderLight,1,.12)

		local titleLbl = Instance.new("TextLabel")
		titleLbl.BackgroundTransparency = 1
		titleLbl.Position = UDim2.fromOffset(6,4)
		titleLbl.Size = UDim2.fromOffset(204,21)
		titleLbl.TextScaled=true
		titleLbl.Font = Enum.Font.GothamBlack
		titleLbl.Text = def.title
		titleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
		titleLbl.TextSize = 14
		titleLbl.TextXAlignment = Enum.TextXAlignment.Center
		titleLbl.ZIndex = 8
		titleLbl.Parent = card

		local lvlLbl = Instance.new("TextLabel")
		lvlLbl.BackgroundTransparency = 1
		lvlLbl.Position = UDim2.fromOffset(9,115)
		lvlLbl.Size = UDim2.fromOffset(200,20)
		lvlLbl.Font = Enum.Font.GothamBold
		lvlLbl.Text = `Ур. {def.minLevel}/{def.maxLevel}`
		lvlLbl.TextColor3 = COLOR_GOLD
		lvlLbl.TextSize = 13
		lvlLbl.TextXAlignment = Enum.TextXAlignment.Left
		lvlLbl.ZIndex = 8
		lvlLbl.Parent = card

		local effectLbl = Instance.new("TextLabel")
		effectLbl.BackgroundTransparency = 1
		effectLbl.Position = UDim2.fromOffset(8,92)
		effectLbl.Size = UDim2.fromOffset(200,24)
		effectLbl.TextScaled=true
		effectLbl.Font = Enum.Font.GothamMedium
		effectLbl.Text = def.description
		effectLbl.TextColor3 = Color3.fromRGB(186, 200, 218)
		effectLbl.TextSize = 11
		effectLbl.TextWrapped = true
		effectLbl.TextXAlignment = Enum.TextXAlignment.Left
		effectLbl.TextYAlignment = Enum.TextYAlignment.Top
		effectLbl.ZIndex = 8
		effectLbl.Parent = card

		local buyBtn = Instance.new("ImageButton")
		buyBtn.Name = "BuyButton"
		buyBtn.AnchorPoint = Vector2.new(1, 0.5)
		buyBtn.Position = UDim2.fromOffset(209,161)
		buyBtn.Size = UDim2.fromOffset(202,44)
		buyBtn.AutoButtonColor = false
		buyBtn.ZIndex = 8
		LaptopAssets.applySlice(buyBtn, "btn_green_9s", 0.58)
		buyBtn.Parent = card

		local bMain, bSh = LaptopAssets.createShadowedText(buyBtn, "BuyText", {
			font = Enum.Font.GothamBlack,
			text = "УЛУЧШИТЬ",
			color = Color3.fromRGB(255, 255, 255),
			textSize = 12,
			truncate = Enum.TextTruncate.AtEnd,
			zIndex = 9,
		})

		buyBtn.Activated:Connect(function()
			if not cachedNearComputer then window.teleport() return end
			if callbacks and not cachedBusy and buyBtn.Interactable then
				callbacks.onPurchaseUpgrade(upgradeId)
			end
		end)

		table.insert(rowHandles, {
			id = upgradeId,
			levelLabel = lvlLbl,
			effectLabel = effectLbl,
			buyBtn = buyBtn,
			buyBtnLabel = bMain,
			buyBtnShadow = bSh,
		})
	end

	-- =========================================================================
	-- RIGHT PANEL: AUTOMATION CONTROLS & SHORTCUTS (X=720, Y=4, W=346, H=456)
	-- =========================================================================
	local autoPanel = Instance.new("ImageLabel")
	autoPanel.Name = "AutomationPanel"
	autoPanel.Position = UDim2.fromOffset(720, 4)
	autoPanel.Size = UDim2.fromOffset(346, 456)
	autoPanel.ZIndex = 5
	LaptopAssets.applySlice(autoPanel, "panel_card_9s", 0.72)
	autoPanel.Parent = root

	local autoHeader = Instance.new("ImageLabel")
	autoHeader.Name = "AutoHeader"
	autoHeader.Position = UDim2.fromOffset(12, 10)
	autoHeader.Size = UDim2.new(1, -24, 0, 40)
	autoHeader.ZIndex = 6
	LaptopAssets.applySlice(autoHeader, "panel_header_9s", 0.72)
	autoHeader.Parent = autoPanel
	art(autoHeader,"icon_auto_turbo",10,5,30,29,9)

	LaptopAssets.createShadowedText(autoHeader, "Title", {
		font = Enum.Font.GothamBlack,
		text = "АВТОМАТИЗАЦИЯ",
		color = Color3.fromRGB(255, 255, 255),
		textSize = 15,
		zIndex = 7,
	})

	-- Batch selector (1X .. 5X)
	local batchBox = Instance.new("ImageLabel")
	batchBox.Position = UDim2.fromOffset(14, 62)
	batchBox.Size = UDim2.new(1, -28, 0, 96)
	batchBox.ZIndex = 6
	LaptopAssets.applySlice(batchBox, "status_pill_9s", 0.75)
	batchBox.Parent = autoPanel

	LaptopAssets.createShadowedText(batchBox, "BatchTitle", {
		pos = UDim2.fromOffset(12, 8),
		size = UDim2.new(1, -24, 0, 20),
		font = Enum.Font.GothamBold,
		text = "Круток для Авторолла:",
		color = Color3.fromRGB(232, 239, 248),
		textSize = 13,
		xAlign = Enum.TextXAlignment.Left,
		zIndex = 7,
	})

	table.clear(batchButtons)
	for count = 1, 5 do
		local bx = 12 + (count - 1) * 58
		local bBtn = Instance.new("ImageButton")
		bBtn.Name = `Batch_{count}`
		bBtn.Position = UDim2.fromOffset(bx, 38)
		bBtn.Size = UDim2.fromOffset(54, 42)
		bBtn.AutoButtonColor = false
		bBtn.ZIndex = 7
		LaptopAssets.applySlice(bBtn, "tab_inactive_9s", 0.55)
		bBtn.Parent = batchBox

		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.Font = Enum.Font.GothamBlack
		lbl.Text = `{count}X`
		lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
		lbl.TextSize = 14
		lbl.ZIndex = 8
		lbl.Parent = bBtn

		batchButtons[count] = { btn = bBtn, label = lbl }
		bBtn.Activated:Connect(function()
			if callbacks and not cachedBusy then
				callbacks.onSelectBatchCount(count)
			end
		end)
	end

	-- Auto-Roll Toggle Card
	local arCard = Instance.new("ImageLabel")
	arCard.Position = UDim2.fromOffset(14, 168)
	arCard.Size = UDim2.new(1, -28, 0, 106)
	arCard.ZIndex = 6
	LaptopAssets.applySlice(arCard, "status_pill_9s", 0.75)
	arCard.Parent = autoPanel

	local arStatus = Instance.new("TextLabel")
	arStatus.BackgroundTransparency = 1
	arStatus.Position = UDim2.fromOffset(14, 10)
	arStatus.Size = UDim2.new(1, -28, 0, 26)
	arStatus.Font = Enum.Font.GothamBold
	arStatus.Text = "Автокрутка: заблокирована"
	arStatus.TextColor3 = Color3.fromRGB(226, 234, 244)
	arStatus.TextSize = 13
	arStatus.TextXAlignment = Enum.TextXAlignment.Left
	arStatus.ZIndex = 7
	arStatus.Parent = arCard
	autoRollStatusLbl = arStatus

	local arBtn = Instance.new("ImageButton")
	arBtn.Position = UDim2.fromOffset(14, 42)
	arBtn.Size = UDim2.new(1, -28, 0, 50)
	arBtn.AutoButtonColor = false
	arBtn.ZIndex = 7
	LaptopAssets.applySlice(arBtn, "btn_gold_9s", 0.65)
	arBtn.Parent = arCard
	autoRollBtn = arBtn

	local arM, arS = LaptopAssets.createShadowedText(arBtn, "Label", {
		font = Enum.Font.GothamBlack,
		text = "ВКЛЮЧИТЬ АВТОКРУТКУ",
		color = Color3.fromRGB(255, 255, 255),
		textSize = 13,
		zIndex = 8,
	})
	autoRollBtnLbl = arM
	autoRollBtnSh = arS

	arBtn.Activated:Connect(function()
		if callbacks and not cachedBusy and cachedAutoRollUnlocked then
			callbacks.onToggleAutoRoll(not cachedAutoRollActive)
		end
	end)

	-- Auto-Sell Toggle Card
	local asCard = Instance.new("ImageLabel")
	asCard.Position = UDim2.fromOffset(14, 284)
	asCard.Size = UDim2.new(1, -28, 0, 106)
	asCard.ZIndex = 6
	LaptopAssets.applySlice(asCard, "status_pill_9s", 0.75)
	asCard.Parent = autoPanel

	local asStatus = Instance.new("TextLabel")
	asStatus.BackgroundTransparency = 1
	asStatus.Position = UDim2.fromOffset(14, 10)
	asStatus.Size = UDim2.new(1, -28, 0, 26)
	asStatus.Font = Enum.Font.GothamBold
	asStatus.Text = "Автопродажа: заблокирована"
	asStatus.TextColor3 = Color3.fromRGB(226, 234, 244)
	asStatus.TextSize = 13
	asStatus.TextXAlignment = Enum.TextXAlignment.Left
	asStatus.ZIndex = 7
	asStatus.Parent = asCard
	autoSellStatusLbl = asStatus

	local asBtn = Instance.new("ImageButton")
	asBtn.Position = UDim2.fromOffset(14, 42)
	asBtn.Size = UDim2.new(1, -28, 0, 50)
	asBtn.AutoButtonColor = false
	asBtn.ZIndex = 7
	LaptopAssets.applySlice(asBtn, "btn_blue_9s", 0.65)
	asBtn.Parent = asCard
	autoSellBtn = asBtn

	local asM, asS = LaptopAssets.createShadowedText(asBtn, "Label", {
		font = Enum.Font.GothamBlack,
		text = "АВТОПРОДАЖА: ВЫКЛ",
		color = Color3.fromRGB(255, 255, 255),
		textSize = 13,
		zIndex = 8,
	})
	autoSellBtnLbl = asM
	autoSellBtnSh = asS

	asBtn.Activated:Connect(function()
		if callbacks and not cachedBusy and cachedAutoSellUnlocked then
			callbacks.onToggleAutoSell(not cachedAutoSellEnabled)
		end
	end)

	-- Back to Roll Button
	local backBtn = Instance.new("ImageButton")
	backBtn.Position = UDim2.fromOffset(14, 398)
	backBtn.Size = UDim2.new(1, -28, 0, 48)
	backBtn.AutoButtonColor = false
	backBtn.ZIndex = 7
	LaptopAssets.applySlice(backBtn, "btn_upgrade_9s", 0.62)
	backBtn.Parent = autoPanel

	LaptopAssets.createShadowedText(backBtn, "Label", {
		font = Enum.Font.GothamBlack,
		text = "< НАЗАД К ВЫБИВАНИЮ",
		color = Color3.fromRGB(255, 255, 255),
		textSize = 13,
		zIndex = 8,
	})

	backBtn.Activated:Connect(function()
		if callbacks then
			callbacks.onBackToRoll()
		end
	end)
	local jump=require(UIFolder.Views.DashboardKit).button(root,0,0,0,0,"К ВЫДАЧЕ И АВТОМАТИЗАЦИИ",Theme.Colors.Primary,cb.onBackToRoll)
	jump.Name="Automation"
	jump.Visible=false
	listLayout.HorizontalAlignment=Enum.HorizontalAlignment.Center
	window.responsive("Upgrade",function(page,w,move)
		if w==0 then
			listLayout.FillDirectionMaxCells=3
			scroll.ScrollingEnabled=true
			scroll.AutomaticCanvasSize=Enum.AutomaticSize.Y
			scroll.ScrollBarThickness=6
			scroll.CanvasSize=UDim2.fromOffset(0,0)
			jump.Visible=false
			return
		end
		jump.Visible=true
		move(jump,page,2,2,w-4,Theme.Layout.Touch)
		local cols=if w>=456 then 2 else 1
		listLayout.FillDirectionMaxCells=cols
		local h=math.ceil(#rowHandles/cols)*197
		scroll.ScrollingEnabled=false
		scroll.ScrollBarThickness=0
		scroll.AutomaticCanvasSize=Enum.AutomaticSize.None
		scroll.CanvasPosition=Vector2.zero
		scroll.CanvasSize=UDim2.fromOffset(0,h)
		move(box,page,2,Theme.Layout.Row,w/2-6,Theme.Layout.Touch)
		move(toTree,page,w/2+4,Theme.Layout.Row,w/2-6,Theme.Layout.Touch)
		move(scroll,page,0,Theme.Layout.Row*2,w,h)
		page.CanvasSize=UDim2.fromOffset(0,h+Theme.Layout.Row*2)
	end)
end

--- Updates upgrade statuses, prices, and automation toggle states from `snapshot`.
function UpgradePage.render(
	snapshot: ProfileSnapshot,
	autoRollActive: boolean,
	isBusy: boolean,
	isNearComputer: boolean?,
	_garageNumber: string?
)
	if not mounted then
		return
	end

	cachedBusy = isBusy
	cachedNearComputer = if isNearComputer == nil then true else isNearComputer
	cachedAutoRollActive = autoRollActive
	cachedAutoRollUnlocked = snapshot.unlocks.autoRoll and snapshot.upgrades.autoRoll >= 1
	cachedAutoSellUnlocked = snapshot.unlocks.autoSell and snapshot.upgrades.autoSell >= 1
	cachedAutoSellEnabled = snapshot.automation and snapshot.automation.autoSellEnabled == true

	for _, handle in rowHandles do
		local info = UpgradeConfig.getStatusForProfile(snapshot :: any, handle.id)
		if info then
			handle.levelLabel.Text = `УР. {info.currentLevel}/{info.maxLevel}`
			local track=handle.levelLabel:FindFirstChild("Track") :: Frame?
			if not track then
				track=Instance.new("Frame")
				track.Name="Track"
				track.Position=UDim2.fromOffset(82,6)
				track.Size=UDim2.fromOffset(113,8)
				track.BackgroundColor3=Theme.Colors.Background
				track.ZIndex=9
				Theme.addCorner(track,Theme.Radii.Pill)
				track.Parent=handle.levelLabel
				local fill=Instance.new("Frame")
				fill.Name="Fill"
				fill.BackgroundColor3=Color3.fromRGB(90,220,117)
				fill.ZIndex=10
				Theme.addCorner(fill,Theme.Radii.Pill)
				fill.Parent=track
			end
			local progress=track:FindFirstChild("Fill") :: Frame
			progress.Size=UDim2.fromScale(info.currentLevel/math.max(info.maxLevel,1),1)
			local nextLine = if info.nextEffectText then ` -> След: {info.nextEffectText}` else ""
			handle.effectLabel.Text = `{info.currentEffectText}{nextLine}`

			handle.buyBtn.Interactable=not isBusy and info.isUnlocked and not info.isMaxLevel and (not cachedNearComputer or snapshot.balance>=(info.nextCost or math.huge))
			if info.isMaxLevel then
				LaptopAssets.applySlice(handle.buyBtn, "tab_inactive_9s", 0.58)
				handle.buyBtn.BackgroundTransparency = 0.25
				LaptopAssets.setShadowedText(handle.buyBtnLabel, handle.buyBtnShadow, "МАКС. УРОВЕНЬ", Color3.fromRGB(203, 213, 225))
			elseif not info.isUnlocked then
				LaptopAssets.applySlice(handle.buyBtn, "tab_inactive_9s", 0.58)
				handle.buyBtn.BackgroundTransparency = 0.35
				LaptopAssets.setShadowedText(handle.buyBtnLabel, handle.buyBtnShadow, "НУЖЕН ПОДВАЛ", Color3.fromRGB(203, 213, 225))
			elseif info.nextCost then
				local canAfford = cachedNearComputer and snapshot.balance >= info.nextCost and not isBusy
				LaptopAssets.applySlice(handle.buyBtn, if canAfford then "btn_green_9s" else "tab_inactive_9s", 0.58)
				handle.buyBtn.BackgroundTransparency = if canAfford then 0 else 0.15
				LaptopAssets.setShadowedText(
					handle.buyBtnLabel,
					handle.buyBtnShadow,
					if cachedNearComputer then "УЛУЧШИТЬ   "..Theme.formatCurrency(info.nextCost) else "К КОМПЬЮТЕРУ",
					if canAfford or not cachedNearComputer then Theme.Colors.TextPrimary else Theme.Club.Gold
				)
			end
		end
	end

	local maxUnlocked = math.clamp(snapshot.upgrades.multiRoll, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
	local selected = math.clamp(snapshot.automation and snapshot.automation.selectedRollCount or 1, 1, maxUnlocked)
	for count, entry in batchButtons do
		local unlocked = count <= maxUnlocked
		local isSelected = (count == selected)
		if isSelected then
			LaptopAssets.applySlice(entry.btn, "tab_active_9s", 0.55)
			entry.btn.BackgroundTransparency = 0
			entry.label.TextColor3 = Color3.fromRGB(255, 255, 255)
		elseif unlocked then
			LaptopAssets.applySlice(entry.btn, "tab_inactive_9s", 0.55)
			entry.btn.BackgroundTransparency = 0
			entry.label.TextColor3 = Color3.fromRGB(226, 234, 244)
		else
			LaptopAssets.applySlice(entry.btn, "tab_inactive_9s", 0.55)
			entry.btn.BackgroundTransparency = 0.55
			entry.label.TextColor3 = Theme.Colors.TextSecondary
		end
	end

	if autoRollBtn and autoRollStatusLbl then
		if not cachedAutoRollUnlocked then
			autoRollStatusLbl.Text = "Автокрутка: нужен Ур. 1"
			LaptopAssets.applySlice(autoRollBtn, "tab_inactive_9s", 0.65)
			autoRollBtn.BackgroundTransparency = 0.4
			LaptopAssets.setShadowedText(autoRollBtnLbl, autoRollBtnSh, "ЗАБЛОКИРОВАНО")
		elseif autoRollActive then
			autoRollStatusLbl.Text = "Автокрутка: работает"
			autoRollStatusLbl.TextColor3 = COLOR_EMERALD
			LaptopAssets.applySlice(autoRollBtn, "btn_green_9s", 0.65)
			autoRollBtn.BackgroundTransparency = 0
			LaptopAssets.setShadowedText(autoRollBtnLbl, autoRollBtnSh, "АВТОКРУТКА: ВКЛ")
		else
			autoRollStatusLbl.Text = "Автокрутка: на паузе"
			autoRollStatusLbl.TextColor3 = COLOR_GOLD
			LaptopAssets.applySlice(autoRollBtn, "btn_gold_9s", 0.65)
			autoRollBtn.BackgroundTransparency = 0
			LaptopAssets.setShadowedText(autoRollBtnLbl, autoRollBtnSh, "ВКЛЮЧИТЬ АВТОКРУТКУ")
		end
	end

	if autoSellBtn and autoSellStatusLbl then
		if not cachedAutoSellUnlocked then
			autoSellStatusLbl.Text = "Автопродажа: нужен Ур. 1"
			LaptopAssets.applySlice(autoSellBtn, "tab_inactive_9s", 0.65)
			autoSellBtn.BackgroundTransparency = 0.4
			LaptopAssets.setShadowedText(autoSellBtnLbl, autoSellBtnSh, "ЗАБЛОКИРОВАНО")
		elseif cachedAutoSellEnabled then
			autoSellStatusLbl.Text = "Автопродажа: активна (Эпик+ защищён)"
			autoSellStatusLbl.TextColor3 = COLOR_EMERALD
			LaptopAssets.applySlice(autoSellBtn, "btn_green_9s", 0.65)
			autoSellBtn.BackgroundTransparency = 0
			LaptopAssets.setShadowedText(autoSellBtnLbl, autoSellBtnSh, "АВТОПРОДАЖА: ВКЛ")
		else
			autoSellStatusLbl.Text = "Автопродажа: отключена"
			autoSellStatusLbl.TextColor3 = Color3.fromRGB(203, 213, 225)
			LaptopAssets.applySlice(autoSellBtn, "btn_blue_9s", 0.65)
			autoSellBtn.BackgroundTransparency = 0
			LaptopAssets.setShadowedText(autoSellBtnLbl, autoSellBtnSh, "АВТОПРОДАЖА: ВЫКЛ")
		end
	end
end

return UpgradePage
