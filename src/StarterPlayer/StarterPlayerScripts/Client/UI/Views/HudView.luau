--!strict
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent:WaitForChild("Components")
local UiIcons = require(ComponentsFolder:WaitForChild("UiIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

export type LastDropEntry = {
	plate: GameTypes.PlateRecord,
	autoSold: boolean,
	soldPrice: number?,
}

export type HudRenderModel = {
	plates: {GameTypes.PlateRecord},
	balance: number,
	garageNumber: string?,
	hasOwnedGarage: boolean,
	collectionCount: number,
	maxCollection: number,
	autoRollActive: boolean,
	autoRollUnlocked: boolean,
	autoRollIntervalSeconds: number?,
	autoSellActive: boolean,
	autoSellUnlocked: boolean,
	isNearComputer: boolean,
	hasAffordableUpgrade: boolean,
	lastDrop: { LastDropEntry },
	showLastDropWidget: boolean,
	totalRolled: number,
	rollCost: number,
	selectedRollCount: number,
	hasEnoughMoney: boolean,
	hasCollectionSpace: boolean,
	isActionBusy: boolean,
	preserveBuffVisible: boolean,
	preserveBuffText: string,
	preserveBuffColor: Color3?,
	level: number?,
	xp: number?,
	xpForNextLevel: number?,
}

export type HudCallbacks = {
	onTileClicked: ((pageId: string) -> ())?,
	onProfileClicked: (() -> ())?,
	onTeleportClicked: (() -> ())?,
	onToggleAutoRoll: (() -> ())?,
}

local HOVER_TWEEN = TweenInfo.new(Theme.Motion.Fast, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PRESS_TWEEN = TweenInfo.new(Theme.Motion.Press, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
type TileHandles = {
	iconSlot: Frame,
	label: TextLabel,
}

local art = require(script.Parent.Parent:WaitForChild("ReferenceArt") :: ModuleScript)
local HudView = {}

local screenGui: ScreenGui? = nil
local laptopOpenState = false
local quick:any=nil
local teleportBtnHandle: UiWidgets.ButtonHandle? = nil
local leftTileDock: Frame? = nil
local leftTileScale: UIScale? = nil
local tileHandles: { TileHandles } = {}
local collectionBadgeFrame: Frame? = nil
local collectionBadgeLabel: TextLabel? = nil
local upgradeDot: Frame? = nil

local onTileClicked: ((pageId: string) -> ())? = nil
local onProfileClicked: (() -> ())? = nil
local onTeleportClicked: (() -> ())? = nil
local onToggleAutoRoll: (() -> ())? = nil


local function updateResponsiveLayout(vp: Vector2)
	if leftTileScale then leftTileScale.Scale=math.clamp(math.min((vp.Y-185)/310,vp.X/720),.52,1) end
	if quick then quick.resize(vp) end
end

local TILE_THEME_COLORS: {[string]:Color3} = {
 Roll=Color3.fromHex("ffda63"), Upgrades=Color3.fromHex("89939e"), Garage=Color3.fromHex("85919e"),
 Collection=Color3.fromHex("93999e"), Leaderboard=Color3.fromHex("ffd556"), Shop=Color3.fromHex("83df97"), Quests=Color3.fromHex("c488fc"),
}

local function createNavTile(
	pageId: string,
	titleText: string,
	iconKey: string,
	layoutOrder: number
): (TextButton, Frame)
	local tileAccent = TILE_THEME_COLORS[pageId] or Theme.Colors.PrimaryAccent

	local btn = Instance.new("TextButton")
	btn.Name = `Tile_{pageId}`
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.LayoutOrder = layoutOrder

	local visualBody = Instance.new("Frame")
	visualBody.Name = "VisualBody"
	visualBody.AnchorPoint = Vector2.new(0.5, 0.5)
	visualBody.Position = UDim2.fromScale(0.5, 0.5)
	visualBody.Size = UDim2.fromScale(1, 1)
	visualBody.BackgroundColor3 = Color3.fromHex(({"59421e","292e37","292e37","292e37","503e20","203c2e","372847"})[layoutOrder])
	visualBody.BorderSizePixel=0
	visualBody.Parent=btn
	Theme.addCorner(visualBody,Theme.Radii.Medium)
	local stroke=Theme.addStroke(visualBody,tileAccent,2,.05)
	if layoutOrder==1 or layoutOrder>=5 then
		local shine=Instance.new("Frame")
		shine.Size=UDim2.new(1,6,1,6)
		shine.Position=UDim2.fromOffset(-3,-3)
		shine.BackgroundTransparency=1
		shine.Parent=visualBody
		Theme.addCorner(shine,Theme.Radii.Large)
		Theme.addStroke(shine,tileAccent,4,.86)
	end
	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = visualBody

	local iconSlot = Instance.new("Frame")
	iconSlot.Name = "IconSlot"
	iconSlot.BackgroundTransparency = 1
	iconSlot.AnchorPoint = Vector2.new(0.5, 0)
	iconSlot.Position = UDim2.new(0.5, 0, 0, 6)
	iconSlot.Size = UDim2.fromScale(0.74, 0.68)
	iconSlot.ZIndex = 2
	iconSlot.Parent = visualBody

	iconSlot.Position=UDim2.fromOffset(35,4)
	iconSlot.Size=UDim2.fromOffset(62,49)
	local offset=if layoutOrder==4 then 6 else 0
	if not art(iconSlot,layoutOrder,0,offset,62,49-offset,2) then
		local icon=UiIcons.create(iconKey,42,nil)
		icon.AnchorPoint=Vector2.new(.5,.5)
		icon.Position=UDim2.fromScale(.5,.5)
		icon.Parent=iconSlot
	end
	if layoutOrder==1 then art(visualBody,8,49,-15,27,31,6) end

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(1,51)
	label.Size = UDim2.fromOffset(68,17)
	label.Text = titleText
	label.TextColor3 = Theme.Colors.TextPrimary
	label.Font = Theme.Fonts.Bold
	label.TextScaled=true
	label.TextStrokeTransparency=.12
	local cap=Instance.new("UITextSizeConstraint")
	cap.MaxTextSize=11
	cap.Parent=label
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.ZIndex = 3
	label.Parent = visualBody

	local pressTween: Tween? = nil
	local hoverTween: Tween? = nil

	local function animateScale(target: number)
		if pressTween then
			pressTween:Cancel()
		end
		local tw = TweenService:Create(scale, PRESS_TWEEN, { Scale = target })
		pressTween = tw
		tw:Play()
	end

	local function animateStroke(transparency: number, color: Color3)
		if hoverTween then
			hoverTween:Cancel()
		end
		local tw = TweenService:Create(stroke, HOVER_TWEEN, {
			Transparency = transparency,
			Color = color,
		})
		hoverTween = tw
		tw:Play()
	end

	btn.MouseEnter:Connect(function()
		animateStroke(0, Theme.Colors.TextPrimary)
	end)
	btn.MouseLeave:Connect(function()
		animateScale(1)
		animateStroke(0.08, tileAccent)
	end)
	btn.MouseButton1Down:Connect(function()
		animateScale(0.96)
	end)
	btn.MouseButton1Up:Connect(function()
		animateScale(1)
	end)
	btn.Activated:Connect(function()
		if pageId == "Profile" then
			if onProfileClicked then
				onProfileClicked()
			elseif onTileClicked then
				onTileClicked(pageId)
			end
		elseif onTileClicked then
			onTileClicked(pageId)
		end
	end)

	table.insert(tileHandles, {
		iconSlot = iconSlot,
		label = label,
	})

	return btn, visualBody
end

function HudView.setCallbacks(cb: HudCallbacks)
	if cb.onTileClicked ~= nil then
		onTileClicked = cb.onTileClicked
	end
	if cb.onProfileClicked ~= nil then
		onProfileClicked = cb.onProfileClicked
	end
	if cb.onTeleportClicked ~= nil then
		onTeleportClicked = cb.onTeleportClicked
	end
	if cb.onToggleAutoRoll ~= nil then
		onToggleAutoRoll = cb.onToggleAutoRoll
	end
end

--- Backwards-compatible alias for `setCallbacks({ onTileClicked = cb })`.
function HudView.setOnQuickAction(cb: (actionId: string) -> ())
	onTileClicked = cb
end

--- Hides side dock tiles and bottom HUD bar while the LaptopWindow is open.
function HudView.setLaptopOpen(isOpen: boolean)
	laptopOpenState=isOpen
	if leftTileDock then leftTileDock.Visible=not isOpen and not leftTileDock:GetAttribute("Hidden") end
	if quick then quick.frame.Visible=not isOpen end
end

function HudView.mount()
	if screenGui then
		return
	end

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "HudGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- 1. Top-left "В бокс" button (visible only when far from PC)
	local tpHandle = UiWidgets.createButton({
		name = "TeleportToBoxButton",
		text = "В бокс",
		size = UDim2.fromOffset(146, 48),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.PrimaryAccent,
		textSize = 15,
		uiIconKey = "icon_teleport",
		iconSize = 30,
		iconColor = Theme.Colors.TextPrimary,
		cornerRadius = Theme.Radii.Large,
	})
	tpHandle.button.AnchorPoint = Vector2.new(0, 0)
	tpHandle.button.Position = UDim2.fromOffset(14, 10)
	tpHandle.button.Visible = false
	tpHandle.button.Activated:Connect(function()
		if onTeleportClicked then
			onTeleportClicked()
		end
	end)
	tpHandle.button.Parent = gui

	-- 2. Left 2x4 extensible tile dock
	local tileDock = Instance.new("Frame")
	tileDock.Name = "LeftTileDock"
	tileDock.BackgroundTransparency = 1
	tileDock.BorderSizePixel = 0
	tileDock.AnchorPoint = Vector2.new(0, 0.5)
	tileDock.Position = UDim2.new(0, 13, 0.45, 0)
	tileDock.Size = UDim2.fromOffset(150, 312)
	tileDock.AutomaticSize = Enum.AutomaticSize.None
	tileDock.Parent = gui

	local tScale = Instance.new("UIScale")
	tScale.Scale = 1
	tScale.Parent = tileDock

	local tGrid = Instance.new("UIGridLayout")
	tGrid.FillDirection = Enum.FillDirection.Horizontal
	tGrid.FillDirectionMaxCells = 2
	tGrid.SortOrder = Enum.SortOrder.LayoutOrder
	tGrid.CellSize = UDim2.fromOffset(70, 70)
	tGrid.CellPadding = UDim2.fromOffset(9, 10)
	tGrid.Parent = tileDock

	table.clear(tileHandles)

	local rollTile, _ = createNavTile("Roll", "ВЫБИТЬ", "icon_roll_press", 1)
	rollTile.Parent = tileDock

	local colTile, colBody = createNavTile("Collection", "ИНВЕНТАРЬ", "icon_garage_box", 4)
	colTile.Parent = tileDock

	local colBadge = Instance.new("Frame")
	colBadge.Name = "CountBadge"
	colBadge.AnchorPoint = Vector2.new(1, 0)
	colBadge.Position = UDim2.new(1, 6, 0, -6)
	colBadge.AutomaticSize = Enum.AutomaticSize.X
	colBadge.Size = UDim2.fromOffset(0, 16)
	colBadge.BackgroundColor3 = Theme.Colors.InfoBg
	colBadge.BorderSizePixel = 0
	colBadge.ZIndex = 4
	Theme.addCorner(colBadge, Theme.Radii.Small)
	Theme.addStroke(colBadge, Theme.Colors.Info, 1, 0.25)
	Theme.addPadding(colBadge, 1, 5)
	colBadge.Parent = colBody

	local colBadgeLbl = Instance.new("TextLabel")
	colBadgeLbl.Name = "CountText"
	colBadgeLbl.BackgroundTransparency = 1
	colBadgeLbl.AutomaticSize = Enum.AutomaticSize.X
	colBadgeLbl.Size = UDim2.fromScale(0, 1)
	colBadgeLbl.Text = "0"
	colBadgeLbl.TextColor3 = Theme.Colors.TextPrimary
	colBadgeLbl.Font = Theme.Fonts.Bold
	colBadgeLbl.TextSize = 9
	colBadgeLbl.ZIndex = 5
	colBadgeLbl.Parent = colBadge

	local upgTile, upgBody = createNavTile("Upgrades", "ТЮНИНГ", "icon_upgrade_wrench", 2)
	upgTile.Parent = tileDock

	local upgDot = Instance.new("Frame")
	upgDot.Name = "AffordableDot"
	upgDot.AnchorPoint = Vector2.new(1, 0)
	upgDot.Position = UDim2.new(1, -6, 0, 6)
	upgDot.Size = UDim2.fromOffset(10, 10)
	upgDot.BackgroundColor3 = Theme.Colors.Success
	upgDot.BorderSizePixel = 0
	upgDot.Visible = false
	upgDot.ZIndex = 4
	Theme.addCorner(upgDot, Theme.Radii.Pill)
	Theme.addStroke(upgDot, Theme.Colors.Background, 1.5, 0)
	upgDot.Parent = upgBody

	local garageTile=createNavTile("Garage","ГАРАЖ","icon_garage_box",3)
	garageTile.Parent=tileDock
	local rankTile=createNavTile("Leaderboard","ТОП-100","icon_stats_chart",5)
	rankTile.Parent=tileDock
	local marketTile=createNavTile("Shop","МАГАЗИН","icon_garage_box",6)
	marketTile.Parent=tileDock
	local questTile=createNavTile("Quests","КВЕСТЫ","icon_passport",7)
	questTile.Parent=tileDock
	quick=require(script.Parent.QuickBar)(gui,function(id:string)
		if id=="Profile" and onProfileClicked then onProfileClicked()
		elseif onTileClicked then onTileClicked(id) end
	end,function()
		if onToggleAutoRoll then onToggleAutoRoll() end
	end)
	gui.Parent=playerGui
	screenGui=gui
	teleportBtnHandle=tpHandle
	leftTileDock=tileDock
	leftTileScale=tScale
	collectionBadgeFrame=colBadge
	collectionBadgeLabel=colBadgeLbl
	upgradeDot=upgDot
	Theme.bindViewportChanged(updateResponsiveLayout)
	require(script.Parent.ServerBoard)(gui)
	HudView.setLaptopOpen(laptopOpenState)
end

function HudView.render(model: HudRenderModel)
	if not screenGui then
		HudView.mount()
	end

	if quick then quick.render(model) end
	-- Top-left "В бокс" visibility
	if teleportBtnHandle then
		teleportBtnHandle.button.Visible = (not model.isNearComputer) and model.hasOwnedGarage
	end

	-- Left 2x4 tile badges
	if collectionBadgeLabel and collectionBadgeFrame then
		collectionBadgeLabel.Text = `{model.collectionCount}/{model.maxCollection}`
		collectionBadgeFrame.Visible = true
	end
	if upgradeDot then
		upgradeDot.Visible = model.hasAffordableUpgrade
	end
end

function HudView.setVisible(visible: boolean)
	if screenGui then
		screenGui.Enabled = visible
	end
end

return HudView
