--!strict
--[[
	HudView: "ГСК-Тюнинг" HUD featuring top-left "В бокс" teleport button,
	left 2x2 extensible navigation tile grid, compact ~460px bottom-center
	dashboard (avatar + box №, animated ₽ balance, N/200 radial ring, АВТО/СКУП
	pills), and a floating Last-Drop + AutoRoll toggle widget stacked above.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local PlateRarityConfig = require(ConfigFolder:WaitForChild("PlateRarityConfig") :: ModuleScript)

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent:WaitForChild("Components")
local PlateCard = require(ComponentsFolder:WaitForChild("PlateCard") :: ModuleScript)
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

local DOCK_WIDTH = 460
local BALANCE_ANIM_DURATION = 0.35
local HOVER_TWEEN = TweenInfo.new(Theme.Motion.Fast, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PRESS_TWEEN = TweenInfo.new(Theme.Motion.Press, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PULSE_INFO = TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

type TileHandles = {
	iconSlot: Frame,
	label: TextLabel,
}

local art = require(script.Parent.Parent:WaitForChild("ReferenceArt") :: ModuleScript)
local HudView = {}

local screenGui: ScreenGui? = nil
local laptopOpenState = false
local quick:any=nil
local wide=false
local teleportBtnHandle: UiWidgets.ButtonHandle? = nil
local leftTileDock: Frame? = nil
local leftTileGrid: UIGridLayout? = nil
local leftTileScale: UIScale? = nil
local tileHandles: { TileHandles } = {}
local collectionBadgeFrame: Frame? = nil
local collectionBadgeLabel: TextLabel? = nil
local upgradeDot: Frame? = nil

local bottomCenterStack: Frame? = nil
local bottomScale: UIScale? = nil

-- LastDropWidget refs
local lastDropWidget: Frame? = nil
local lastDropStroke: UIStroke? = nil
local lastDropAccentBar: Frame? = nil
local miniPlatesRow: Frame? = nil
local lastDropKeyRendered = ""

-- AutoRollToggle button inside LastDropWidget
local autoRollToggleBtn: TextButton? = nil
local autoRollToggleFace: Frame? = nil
local autoRollToggleLip: Frame? = nil
local autoRollToggleStroke: UIStroke? = nil
local autoRollToggleScale: UIScale? = nil
local autoRollToggleDot: Frame? = nil
local autoRollToggleLabel: TextLabel? = nil
local autoRollRestBg = Theme.Colors.LockedBg
local autoRollInteractable = true
local autoRollPulseTween: Tween? = nil
local autoRollColorTween: Tween? = nil

-- AutomotiveHudDock refs
local boxNumberLabel: TextLabel? = nil
local proximityHintLabel: TextLabel? = nil
local balanceValueLabel: TextLabel? = nil

-- Collection Radial Ring refs
local ringRightFill: Frame? = nil
local ringLeftFill: Frame? = nil
local ringRightGrad: UIGradient? = nil
local ringLeftGrad: UIGradient? = nil
local ringCenterLabel: TextLabel? = nil

local preserveBuffBanner: Frame? = nil
local preserveBuffStroke: UIStroke? = nil
local preserveBuffLabel: TextLabel? = nil
local levelBarTextLabel: TextLabel? = nil
local setLevelBarProgress: ((number) -> ())? = nil

-- Mini status pills
local autoPillFrame: Frame? = nil
local autoPillStroke: UIStroke? = nil
local autoPillDot: Frame? = nil
local autoPillLabel: TextLabel? = nil

local sellPillFrame: Frame? = nil
local sellPillStroke: UIStroke? = nil
local sellPillDot: Frame? = nil
local sellPillLabel: TextLabel? = nil

-- Animated balance state
local hasRenderedBalance = false
local displayedBalance = 0
local animStartBalance = 0
local animTargetBalance = 0
local animElapsed = 0
local balanceConn: RBXScriptConnection? = nil

-- Viewport & callbacks
local unbindViewport: (() -> ())? = nil
local onTileClicked: ((pageId: string) -> ())? = nil
local onProfileClicked: (() -> ())? = nil
local onTeleportClicked: (() -> ())? = nil
local onToggleAutoRoll: (() -> ())? = nil

local function stopBalanceAnimation()
	if balanceConn then
		balanceConn:Disconnect()
		balanceConn = nil
	end
end

local function setBalanceImmediate(amount: number)
	stopBalanceAnimation()
	displayedBalance = amount
	animStartBalance = amount
	animTargetBalance = amount
	if balanceValueLabel then
		balanceValueLabel.Text = Theme.formatCurrency(amount)
	end
end

local function animateBalanceTo(targetAmount: number)
	if targetAmount ~= targetAmount then
		targetAmount = 0
	end
	if not hasRenderedBalance then
		hasRenderedBalance = true
		setBalanceImmediate(targetAmount)
		return
	end
	if math.floor(targetAmount) == math.floor(animTargetBalance) and balanceConn ~= nil then
		return
	end
	if math.floor(targetAmount) == math.floor(displayedBalance) then
		setBalanceImmediate(targetAmount)
		return
	end

	animStartBalance = displayedBalance
	animTargetBalance = targetAmount
	animElapsed = 0

	if not balanceConn then
		balanceConn = RunService.RenderStepped:Connect(function(dt: number)
			animElapsed += dt
			local alpha = math.clamp(animElapsed / BALANCE_ANIM_DURATION, 0, 1)
			local eased = 1 - (1 - alpha) ^ 3
			displayedBalance = math.round(animStartBalance + (animTargetBalance - animStartBalance) * eased)
			if balanceValueLabel then
				balanceValueLabel.Text = Theme.formatCurrency(displayedBalance)
			end
			if alpha >= 1 then
				displayedBalance = animTargetBalance
				if balanceValueLabel then
					balanceValueLabel.Text = Theme.formatCurrency(animTargetBalance)
				end
				stopBalanceAnimation()
			end
		end)
	end
end

local function updateResponsiveLayout(vp: Vector2)
	local isMobileLayout = UserInputService.TouchEnabled or vp.Y < 540 or vp.X < 760

	wide=vp.X>=990 and vp.Y>=540
	if quick then
		quick.frame.Visible=wide and not laptopOpenState
		quick.scale.Scale=math.min(1.3,vp.X/1280)
		local tools=screenGui and screenGui:FindFirstChild("PlayerTools")
		if tools and tools:IsA("Frame") then
			local factor=tools:FindFirstChildOfClass("UIScale")
			if factor then factor.Scale=if wide then quick.scale.Scale else .84 end
			tools.Position=if wide then UDim2.new(.5,625*quick.scale.Scale,1,-3*quick.scale.Scale) else UDim2.new(1,-9,0,6)
		end
	end
	if bottomCenterStack then bottomCenterStack.Visible=not wide and not laptopOpenState end
	if teleportBtnHandle then
		local btn = teleportBtnHandle.button
		btn.Position = if isMobileLayout then UDim2.fromOffset(10, 4) else UDim2.fromOffset(14, 10)
	end

	if leftTileDock and leftTileGrid and leftTileScale then
		leftTileScale.Scale = math.clamp(math.min((vp.Y-155)/312,vp.X/720),.56,1.0)
		leftTileDock.AnchorPoint = Vector2.new(0,.5)
		leftTileDock.Position = UDim2.new(0,13,if vp.X<630 then .33 else .48,0)
		leftTileDock.Size = UDim2.fromOffset(150,310)
		leftTileGrid.CellSize = UDim2.fromOffset(70,70)
		leftTileGrid.CellPadding = UDim2.fromOffset(9,10)
	end

	if bottomCenterStack and bottomScale then
		if isMobileLayout then
			if vp.X < 630 then
				bottomScale.Scale = math.clamp((vp.X - 24) / DOCK_WIDTH, 0.72, 0.94)
				bottomCenterStack.Position = UDim2.new(0.5, 0, 1, -8)
			else
				bottomScale.Scale = math.clamp((vp.X - 316) / DOCK_WIDTH, 0.68, 0.86)
				bottomCenterStack.Position = UDim2.new(0.5, 0, 1, -8)
			end
		elseif vp.X < 1050 then
			bottomScale.Scale = 0.92
			bottomCenterStack.Position = UDim2.new(0.5, 0, 1, -12)
		else
			bottomScale.Scale = 1.0
			bottomCenterStack.Position = UDim2.new(0.5, 0, 1, -14)
		end
	end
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

local function createMiniStatusPill(name: string, layoutOrder: number): (Frame, UIStroke, Frame, TextLabel)
	local pill = Instance.new("Frame")
	pill.Name = name
	pill.Size = UDim2.fromOffset(94, 23)
	pill.BackgroundColor3 = Theme.Colors.LockedBg
	pill.BorderSizePixel = 0
	pill.LayoutOrder = layoutOrder

	Theme.addCorner(pill, Theme.Radii.Small)
	local stroke = Theme.addStroke(pill, Theme.Colors.Border, 1, 0.2)
	Theme.addPadding(pill, 2, 6)

	local dot = Instance.new("Frame")
	dot.Name = "LedDot"
	dot.Size = UDim2.fromOffset(6, 6)
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.fromScale(0, 0.5)
	dot.BackgroundColor3 = Theme.Colors.Locked
	dot.BorderSizePixel = 0
	Theme.addCorner(dot, Theme.Radii.Pill)
	dot.Parent = pill

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Text"
	lbl.BackgroundTransparency = 1
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.Size = UDim2.new(1, -10, 1, 0)
	lbl.Text = "..."
	lbl.TextColor3 = Theme.Colors.TextMuted
	lbl.Font = Theme.Fonts.Bold
	lbl.TextSize = 9
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Parent = pill

	return pill, stroke, dot, lbl
end

local function applyPillTone(
	pill: Frame?,
	stroke: UIStroke?,
	dot: Frame?,
	lbl: TextLabel?,
	tone: "Active" | "Stopped" | "Warning" | "Locked"
)
	if not pill or not stroke or not dot or not lbl then
		return
	end
	if tone == "Active" then
		pill.BackgroundColor3 = Theme.Colors.SuccessBg
		stroke.Color = Theme.Colors.Success
		dot.BackgroundColor3 = Theme.Colors.Success
		lbl.TextColor3 = Theme.Colors.TextPrimary
	elseif tone == "Warning" then
		pill.BackgroundColor3 = Theme.Colors.DangerBg
		stroke.Color = Theme.Colors.Danger
		dot.BackgroundColor3 = Theme.Colors.Danger
		lbl.TextColor3 = Theme.Colors.TextPrimary
	elseif tone == "Stopped" then
		pill.BackgroundColor3 = Theme.Colors.SurfaceMuted
		stroke.Color = Theme.Colors.BorderLight
		dot.BackgroundColor3 = Theme.Colors.AccentAmber
		lbl.TextColor3 = Theme.Colors.TextSecondary
	else
		pill.BackgroundColor3 = Theme.Colors.LockedBg
		stroke.Color = Theme.Colors.Border
		dot.BackgroundColor3 = Theme.Colors.Locked
		lbl.TextColor3 = Theme.Colors.TextMuted
	end
end

local function buildRadialRing(parent: Frame)
	local ring = Instance.new("Frame")
	ring.Name = "RadialRing"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromOffset(48, 48)
	ring.BackgroundColor3 = Theme.Colors.Border
	ring.BorderSizePixel = 0
	Theme.addCorner(ring, Theme.Radii.Pill)
	ring.Parent = parent

	local halfSeq = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.498, 0),
		NumberSequenceKeypoint.new(0.502, 1),
		NumberSequenceKeypoint.new(1, 1),
	})

	local rightHalf = Instance.new("Frame")
	rightHalf.Name = "RightHalf"
	rightHalf.BackgroundTransparency = 1
	rightHalf.Position = UDim2.fromScale(0.5, 0)
	rightHalf.Size = UDim2.fromScale(0.5, 1)
	rightHalf.ClipsDescendants = true
	rightHalf.ZIndex = 2
	rightHalf.Parent = ring

	local rightCircle = Instance.new("Frame")
	rightCircle.Name = "RightFill"
	rightCircle.Position = UDim2.fromScale(-1, 0)
	rightCircle.Size = UDim2.fromScale(2, 1)
	rightCircle.BackgroundColor3 = Theme.Colors.Info
	rightCircle.BorderSizePixel = 0
	Theme.addCorner(rightCircle, Theme.Radii.Pill)
	local rGrad = Instance.new("UIGradient")
	rGrad.Rotation = 0
	rGrad.Transparency = halfSeq
	rGrad.Parent = rightCircle
	rightCircle.Parent = rightHalf

	local leftHalf = Instance.new("Frame")
	leftHalf.Name = "LeftHalf"
	leftHalf.BackgroundTransparency = 1
	leftHalf.Position = UDim2.fromScale(0, 0)
	leftHalf.Size = UDim2.fromScale(0.5, 1)
	leftHalf.ClipsDescendants = true
	leftHalf.ZIndex = 2
	leftHalf.Parent = ring

	local leftCircle = Instance.new("Frame")
	leftCircle.Name = "LeftFill"
	leftCircle.Position = UDim2.fromScale(0, 0)
	leftCircle.Size = UDim2.fromScale(2, 1)
	leftCircle.BackgroundColor3 = Theme.Colors.Info
	leftCircle.BorderSizePixel = 0
	Theme.addCorner(leftCircle, Theme.Radii.Pill)
	local lGrad = Instance.new("UIGradient")
	lGrad.Rotation = 180
	lGrad.Transparency = halfSeq
	lGrad.Parent = leftCircle
	leftCircle.Parent = leftHalf

	local innerCutout = Instance.new("Frame")
	innerCutout.Name = "InnerCutout"
	innerCutout.AnchorPoint = Vector2.new(0.5, 0.5)
	innerCutout.Position = UDim2.fromScale(0.5, 0.5)
	innerCutout.Size = UDim2.fromOffset(36, 36)
	innerCutout.BackgroundColor3 = Theme.Colors.Background
	innerCutout.BorderSizePixel = 0
	innerCutout.ZIndex = 4
	Theme.addCorner(innerCutout, Theme.Radii.Pill)
	innerCutout.Parent = ring

	local centerLbl = Instance.new("TextLabel")
	centerLbl.Name = "RingLabel"
	centerLbl.BackgroundTransparency = 1
	centerLbl.Size = UDim2.fromScale(1, 1)
	centerLbl.Text = "0/200"
	centerLbl.TextColor3 = Theme.Colors.TextPrimary
	centerLbl.Font = Theme.Fonts.Bold
	centerLbl.TextSize = 9
	centerLbl.ZIndex = 5
	centerLbl.Parent = innerCutout

	ringRightFill = rightCircle
	ringLeftFill = leftCircle
	ringRightGrad = rGrad
	ringLeftGrad = lGrad
	ringCenterLabel = centerLbl
end

local function updateRadialRing(count: number, maxCap: number)
	if not ringRightGrad or not ringLeftGrad or not ringRightFill or not ringLeftFill or not ringCenterLabel then
		return
	end
	local safeMax = math.max(1, maxCap)
	local ratio = math.clamp(count / safeMax, 0, 1)
	local angle = ratio * 360

	ringRightGrad.Rotation = math.clamp(angle, 0, 180)
	ringLeftGrad.Rotation = math.clamp(angle, 180, 360)

	local fillColor = if ratio >= 1
		then Theme.Colors.Danger
		elseif ratio >= 0.85 then Theme.Colors.AccentAmber
		else Theme.Colors.Info
	ringRightFill.BackgroundColor3 = fillColor
	ringLeftFill.BackgroundColor3 = fillColor
	ringCenterLabel.Text = `{count}/{safeMax}`
end

local function setAutoRollPulse(isRunning: boolean)
	if autoRollPulseTween then
		autoRollPulseTween:Cancel()
		autoRollPulseTween = nil
	end
	if autoRollToggleDot then
		autoRollToggleDot.BackgroundTransparency = 0
		if isRunning then
			local tw = TweenService:Create(autoRollToggleDot, PULSE_INFO, {
				BackgroundTransparency = 0.65,
			})
			autoRollPulseTween = tw
			tw:Play()
		end
	end
end

local function styleAutoRollToggle(model: HudRenderModel)
	if not autoRollToggleBtn or not autoRollToggleFace or not autoRollToggleLip or not autoRollToggleStroke or not autoRollToggleDot or not autoRollToggleLabel then
		return
	end

	local labelText: string
	local bgColor: Color3
	local borderColor: Color3
	local dotColor: Color3
	local textColor: Color3
	local interactable = true

	if not model.autoRollUnlocked then
		labelText = "ЗАКР."
		bgColor = Theme.Colors.LockedBg
		borderColor = Theme.Colors.Border
		dotColor = Theme.Colors.Locked
		textColor = Theme.Colors.TextMuted
	elseif model.autoRollActive then
		labelText = "ВКЛ"
		bgColor = Theme.Colors.SuccessBg
		borderColor = Theme.Colors.Success
		dotColor = Theme.Colors.Success
		textColor = Theme.Colors.TextPrimary
	elseif model.isNearComputer then
		labelText = "АВТО"
		bgColor = Theme.Colors.Primary
		borderColor = Theme.Colors.PrimaryAccent
		dotColor = Theme.Colors.AccentAmber
		textColor = Theme.Colors.TextPrimary
	else
		labelText = "У ПК"
		bgColor = Theme.Colors.SurfaceMuted
		borderColor = Theme.Colors.BorderLight
		dotColor = Theme.Colors.TextMuted
		textColor = Theme.Colors.TextSecondary
	end

	autoRollRestBg = bgColor
	autoRollInteractable = interactable
	autoRollToggleLabel.Text = labelText
	autoRollToggleLabel.TextColor3 = Theme.readableTextColor(bgColor, textColor)
	if autoRollColorTween then
		autoRollColorTween:Cancel()
		autoRollColorTween = nil
	end
	autoRollToggleFace.BackgroundColor3 = bgColor
	autoRollToggleLip.BackgroundColor3 = Theme.darkenColor(bgColor, 0.25)
	autoRollToggleStroke.Color = borderColor
	autoRollToggleDot.BackgroundColor3 = dotColor
	autoRollToggleBtn.Active = interactable
	autoRollToggleBtn.Interactable = interactable
	setAutoRollPulse(model.autoRollActive)
end

local function computeLastDropKey(model: HudRenderModel): string
	if not model.showLastDropWidget then
		return "hidden"
	end
	if #model.lastDrop == 0 then
		return "empty"
	end
	local parts: { string } = {}
	for _, entry in model.lastDrop do
		table.insert(
			parts,
			`{entry.plate.id}:{if entry.autoSold then "1" else "0"}:{entry.soldPrice or 0}`
		)
	end
	return table.concat(parts, "|")
end

local function renderLastDropChips(model: HudRenderModel)
	if not miniPlatesRow or not lastDropStroke or not lastDropAccentBar then
		return
	end

	local key = computeLastDropKey(model)
	if key == lastDropKeyRendered then
		return
	end
	lastDropKeyRendered = key

	for _, child in miniPlatesRow:GetChildren() do
		if not child:IsA("UIGridStyleLayout") then
			child:Destroy()
		end
	end

	if not model.showLastDropWidget then
		return
	end

	if #model.lastDrop == 0 then
		lastDropAccentBar.BackgroundColor3 = Theme.Colors.BorderLight
		lastDropStroke.Color = Theme.Colors.BorderLight
		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.Name = "EmptyDropLabel"
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.Size = UDim2.fromScale(1, 1)
		emptyLbl.Text = "Продано"
		emptyLbl.TextColor3 = Theme.Colors.TextSecondary
		emptyLbl.Font = Theme.Fonts.SemiBold
		emptyLbl.TextSize = 11
		emptyLbl.TextXAlignment = Enum.TextXAlignment.Left
		emptyLbl.Parent = miniPlatesRow
		return
	end

	local topRarityColor = Theme.getRarityColor(model.lastDrop[1].plate.rarity)
	lastDropAccentBar.BackgroundColor3 = topRarityColor
	local bestIsRarePlus = PlateRarityConfig.isRareOrBetter(model.lastDrop[1].plate.rarity)
	lastDropStroke.Color = if bestIsRarePlus then topRarityColor else Theme.Colors.BorderLight

	local singleMode = #model.lastDrop == 1
	for idx, entry in model.lastDrop do
		local plate = entry.plate
		local rarityColor = Theme.getRarityColor(plate.rarity)
		local raritySpec = EconomyConfig.RARITIES[plate.rarity]
		local rarityName = if raritySpec then raritySpec.displayName else plate.rarity

		local chip = Instance.new("Frame")
		chip.Name = `DropChip_{idx}`
		chip.Size = if singleMode then UDim2.fromOffset(296, 44) else UDim2.fromOffset(148, 44)
		chip.BorderSizePixel = 0
		chip.LayoutOrder = idx
		Theme.addCorner(chip, Theme.Radii.Small)
		Theme.addCardGradient(chip, 90)
		Theme.addStroke(chip, rarityColor, 1, 0.22)
		Theme.addPadding(chip, 3, 6)

		if singleMode then
			local strip = PlateCard.createGostPlateStrip(plate.letters, plate.digits, plate.region, true, plate.plateType)
			strip.AnchorPoint = Vector2.new(0, 0.5)
			strip.Position = UDim2.new(0, 0, 0.5, 0)
			strip.Size = UDim2.fromOffset(124, 28)
			strip.Parent = chip

			local metaCol = Instance.new("Frame")
			metaCol.Name = "Meta"
			metaCol.BackgroundTransparency = 1
			metaCol.Position = UDim2.fromOffset(132, 0)
			metaCol.Size = UDim2.new(1, -132, 1, 0)
			metaCol.Parent = chip

			local metaLayout = Instance.new("UIListLayout")
			metaLayout.FillDirection = Enum.FillDirection.Vertical
			metaLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			metaLayout.SortOrder = Enum.SortOrder.LayoutOrder
			metaLayout.Padding = UDim.new(0, 3)
			metaLayout.Parent = metaCol

			local rarityPill = Instance.new("TextLabel")
			rarityPill.Name = "RarityPill"
			rarityPill.AutomaticSize = Enum.AutomaticSize.X
			rarityPill.Size = UDim2.new(0, 0, 0, 16)
			rarityPill.BackgroundColor3 = rarityColor
			rarityPill.BorderSizePixel = 0
			rarityPill.Text = string.upper(rarityName)
			rarityPill.TextColor3 = Theme.readableTextColor(rarityColor, Theme.Colors.TextDark)
			rarityPill.Font = Theme.Fonts.Bold
			rarityPill.TextSize = 9
			rarityPill.LayoutOrder = 1
			Theme.addCorner(rarityPill, Theme.Radii.Small)
			Theme.addPadding(rarityPill, 1, 6)
			rarityPill.Parent = metaCol

			if entry.autoSold then
				local soldLbl = Instance.new("TextLabel")
				soldLbl.Name = "AutoSoldTag"
				soldLbl.AutomaticSize = Enum.AutomaticSize.X
				soldLbl.Size = UDim2.new(0, 0, 0, 15)
				soldLbl.BackgroundColor3 = Theme.Colors.AccentAmber
				soldLbl.BorderSizePixel = 0
				soldLbl.Text = `АВТО-₽ +{Theme.formatCurrency(entry.soldPrice or 0)}`
				soldLbl.TextColor3 = Theme.Colors.TextDark
				soldLbl.Font = Theme.Fonts.Bold
				soldLbl.TextSize = 8
				soldLbl.LayoutOrder = 2
				Theme.addCorner(soldLbl, Theme.Radii.Small)
				Theme.addPadding(soldLbl, 1, 5)
				soldLbl.Parent = metaCol
			end
		else
			local strip = PlateCard.createGostPlateStrip(plate.letters, plate.digits, plate.region, true, plate.plateType)
			strip.AnchorPoint = Vector2.new(0.5, 0)
			strip.Position = UDim2.new(0.5, 0, 0, 0)
			strip.Size = UDim2.fromOffset(102, 22)
			strip.Parent = chip

			local bottomMeta = Instance.new("Frame")
			bottomMeta.Name = "BottomMeta"
			bottomMeta.BackgroundTransparency = 1
			bottomMeta.AnchorPoint = Vector2.new(0, 1)
			bottomMeta.Position = UDim2.fromScale(0, 1)
			bottomMeta.Size = UDim2.new(1, 0, 0, 15)
			bottomMeta.Parent = chip

			local bottomLayout = Instance.new("UIListLayout")
			bottomLayout.FillDirection = Enum.FillDirection.Horizontal
			bottomLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
			bottomLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			bottomLayout.SortOrder = Enum.SortOrder.LayoutOrder
			bottomLayout.Padding = UDim.new(0, 4)
			bottomLayout.Parent = bottomMeta

			local rarityPill = Instance.new("TextLabel")
			rarityPill.Name = "RarityPill"
			rarityPill.AutomaticSize = Enum.AutomaticSize.X
			rarityPill.Size = UDim2.new(0, 0, 0, 14)
			rarityPill.BackgroundColor3 = rarityColor
			rarityPill.BorderSizePixel = 0
			rarityPill.Text = rarityName
			rarityPill.TextColor3 = Theme.readableTextColor(rarityColor, Theme.Colors.TextDark)
			rarityPill.Font = Theme.Fonts.Bold
			rarityPill.TextSize = 8
			rarityPill.LayoutOrder = 1
			Theme.addCorner(rarityPill, Theme.Radii.Small)
			Theme.addPadding(rarityPill, 1, 5)
			rarityPill.Parent = bottomMeta

			if entry.autoSold then
				local soldLbl = Instance.new("TextLabel")
				soldLbl.Name = "AutoSoldTag"
				soldLbl.AutomaticSize = Enum.AutomaticSize.X
				soldLbl.Size = UDim2.new(0, 0, 0, 14)
				soldLbl.BackgroundColor3 = Theme.Colors.AccentAmber
				soldLbl.BorderSizePixel = 0
				soldLbl.Text = "АВТО-₽"
				soldLbl.TextColor3 = Theme.Colors.TextDark
				soldLbl.Font = Theme.Fonts.Bold
				soldLbl.TextSize = 8
				soldLbl.LayoutOrder = 2
				Theme.addCorner(soldLbl, Theme.Radii.Small)
				Theme.addPadding(soldLbl, 1, 4)
				soldLbl.Parent = bottomMeta
			end
		end

		chip.Parent = miniPlatesRow
	end
end

--- Merges non-nil HUD interaction callbacks (`onTileClicked`, `onTeleportClicked`, `onToggleAutoRoll`).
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
	laptopOpenState = isOpen
	local tools=screenGui and screenGui:FindFirstChild("PlayerTools")
	if tools and tools:IsA("Frame") then tools.Visible=not isOpen end
	if leftTileDock then
		leftTileDock.Visible = not isOpen and not leftTileDock:GetAttribute("Hidden")
	end
	if bottomCenterStack then
		bottomCenterStack.Visible = not isOpen and not wide
		if quick then quick.frame.Visible=wide and not isOpen end
	end
end

--- Builds the ГСК-Тюнинг HUD ScreenGui under LocalPlayer.PlayerGui.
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

	-- 2. Left 2x2 extensible tile dock
	local tileDock = Instance.new("Frame")
	tileDock.Name = "LeftTileDock"
	tileDock.BackgroundTransparency = 1
	tileDock.BorderSizePixel = 0
	tileDock.AnchorPoint = Vector2.new(0, 0.5)
	tileDock.Position = UDim2.new(0, 16, 0.5, 0)
	tileDock.Size = UDim2.fromOffset(172, 0)
	tileDock.AutomaticSize = Enum.AutomaticSize.None
	tileDock.Parent = gui

	local tScale = Instance.new("UIScale")
	tScale.Scale = 1
	tScale.Parent = tileDock

	local tGrid = Instance.new("UIGridLayout")
	tGrid.FillDirection = Enum.FillDirection.Horizontal
	tGrid.FillDirectionMaxCells = 2
	tGrid.SortOrder = Enum.SortOrder.LayoutOrder
	tGrid.CellSize = UDim2.fromOffset(82, 82)
	tGrid.CellPadding = UDim2.fromOffset(8, 8)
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
	local utility=Instance.new("Frame")
	utility.Name="PlayerTools"
	utility.AnchorPoint=Vector2.new(1,1)
	utility.Position=UDim2.new(1,-12,1,-12)
	utility.Size=UDim2.fromOffset(142,44)
	utility.BackgroundTransparency=1
	utility.Parent=gui
	utility.ZIndex=7
	Instance.new("UIScale").Parent=utility
	for index,id in {"Profile","Settings"} do
		local handle=UiWidgets.createButton({name=id,text=if index==1 then "Профиль" else "",size=UDim2.fromOffset(if index==1 then 92 else 44,44),bgColor=Theme.Colors.Surface,textColor=Theme.Colors.TextPrimary,borderColor=Theme.Colors.BorderLight,textSize=14})
		handle.button.Position=UDim2.fromOffset((index-1)*98,0)
		handle.button.Parent=utility
		if index==2 and not art(handle.button,23,5,6,34,32,5) then handle.button.Text="Опции" end
		handle.button.Activated:Connect(function()
			if id=="Profile" and onProfileClicked then onProfileClicked()
			elseif onTileClicked then onTileClicked(id) end
		end)
	end

	-- 3. Bottom-Center Stack (LastDropWidget + AutomotiveHudDock)
	local makeQuick=require(script.Parent:WaitForChild("QuickBar") :: ModuleScript)
	quick=makeQuick(gui,function(id:string)
		if onTileClicked then onTileClicked(id) end
	end,function()
		if onToggleAutoRoll then onToggleAutoRoll() end
	end)
	local bStack = Instance.new("Frame")
	bStack.Name = "BottomCenterStack"
	bStack.AnchorPoint = Vector2.new(0.5, 1)
	bStack.Position = UDim2.new(0.5, 0, 1, -14)
	bStack.Size = UDim2.fromOffset(DOCK_WIDTH, 0)
	bStack.AutomaticSize = Enum.AutomaticSize.Y
	bStack.BackgroundTransparency = 1
	bStack.BorderSizePixel = 0
	bStack.Parent = gui

	local bScale = Instance.new("UIScale")
	bScale.Scale = 1
	bScale.Parent = bStack

	local bLayout = Instance.new("UIListLayout")
	bLayout.FillDirection = Enum.FillDirection.Vertical
	bLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	bLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	bLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bLayout.Padding = UDim.new(0, 8)
	bLayout.Parent = bStack

	-- 3a. Floating Last-Drop + AutoRoll Widget
	local dropWidget = Instance.new("Frame")
	dropWidget.Name = "LastDropWidget"
	dropWidget.Size = UDim2.new(1, 0, 0, 56)
	dropWidget.BackgroundColor3 = Theme.Colors.Background
	dropWidget.BorderSizePixel = 0
	dropWidget.Visible = false
	dropWidget.LayoutOrder = 1
	Theme.addCorner(dropWidget, Theme.Radii.Large)
	local dropStroke = Theme.addStroke(dropWidget, Theme.Colors.BorderLight, 1.5, 0.15)
	Theme.addShadow(dropWidget, 0.35)
	dropWidget.Parent = bStack

	local dropAccent = Instance.new("Frame")
	dropAccent.Name = "RarityAccentBar"
	dropAccent.AnchorPoint = Vector2.new(0, 0.5)
	dropAccent.Position = UDim2.new(0, 8, 0.5, 0)
	dropAccent.Size = UDim2.fromOffset(3, 38)
	dropAccent.BackgroundColor3 = Theme.Colors.BorderLight
	dropAccent.BorderSizePixel = 0
	Theme.addCorner(dropAccent, Theme.Radii.Pill)
	dropAccent.Parent = dropWidget

	local platesRow = Instance.new("Frame")
	platesRow.Name = "MiniPlatesRow"
	platesRow.BackgroundTransparency = 1
	platesRow.Position = UDim2.fromOffset(16, 0)
	platesRow.Size = UDim2.new(1, -154, 1, 0)
	platesRow.Parent = dropWidget

	local platesRowLayout = Instance.new("UIListLayout")
	platesRowLayout.FillDirection = Enum.FillDirection.Horizontal
	platesRowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	platesRowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	platesRowLayout.Padding = UDim.new(0, 6)
	platesRowLayout.Parent = platesRow

	-- Inline AutoRoll Toggle Button (>= 44px height)
	local arBtn = Instance.new("TextButton")
	arBtn.Name = "AutoRollToggleButton"
	arBtn.AnchorPoint = Vector2.new(1, 0.5)
	arBtn.Position = UDim2.new(1, -8, 0.5, 0)
	arBtn.Size = UDim2.fromOffset(126, 44)
	arBtn.BackgroundTransparency = 1
	arBtn.BorderSizePixel = 0
	arBtn.Text = ""
	arBtn.AutoButtonColor = false
	arBtn.Parent = dropWidget

	local arBody = Instance.new("Frame")
	arBody.Name = "VisualBody"
	arBody.AnchorPoint = Vector2.new(0.5, 0.5)
	arBody.Position = UDim2.fromScale(0.5, 0.5)
	arBody.Size = UDim2.fromScale(1, 1)
	arBody.BackgroundTransparency = 1
	arBody.Parent = arBtn

	local arScale = Instance.new("UIScale")
	arScale.Scale = 1
	arScale.Parent = arBody

	local arLip = Instance.new("Frame")
	arLip.Name = "BottomLip"
	arLip.AnchorPoint = Vector2.new(0, 1)
	arLip.Position = UDim2.fromScale(0, 1)
	arLip.Size = UDim2.new(1, 0, 0.5, 0)
	arLip.BackgroundColor3 = Theme.darkenColor(Theme.Colors.LockedBg, 0.25)
	arLip.BorderSizePixel = 0
	arLip.ZIndex = 1
	Theme.addCorner(arLip, Theme.Radii.Medium)
	arLip.Parent = arBody

	local arFace = Instance.new("Frame")
	arFace.Name = "Face"
	arFace.Size = UDim2.new(1, 0, 1, -3)
	arFace.Position = UDim2.fromOffset(0, 0)
	arFace.BackgroundColor3 = Theme.Colors.LockedBg
	arFace.BorderSizePixel = 0
	arFace.ZIndex = 2
	Theme.addCorner(arFace, Theme.Radii.Medium)
	local arBtnStroke = Theme.addStroke(arFace, Theme.Colors.Border, 1, 0.15)
	arFace.Parent = arBody

	local arIcon = UiIcons.create("icon_auto_turbo", 24, nil)
	arIcon.AnchorPoint = Vector2.new(0, 0.5)
	arIcon.Position = UDim2.new(0, 8, 0.5, 0)
	arIcon.ZIndex = 3
	arIcon.Parent = arFace

	local arDot = Instance.new("Frame")
	arDot.Name = "LedDot"
	arDot.AnchorPoint = Vector2.new(1, 0.5)
	arDot.Position = UDim2.new(1, -8, 0.5, 0)
	arDot.Size = UDim2.fromOffset(6, 6)
	arDot.BackgroundColor3 = Theme.Colors.Locked
	arDot.BorderSizePixel = 0
	arDot.ZIndex = 3
	Theme.addCorner(arDot, Theme.Radii.Pill)
	arDot.Parent = arFace

	local arLbl = Instance.new("TextLabel")
	arLbl.Name = "Label"
	arLbl.BackgroundTransparency = 1
	arLbl.Position = UDim2.fromOffset(27, 0)
	arLbl.Size = UDim2.new(1, -43, 1, 0)
	arLbl.Text = "ЗАКР."
	arLbl.TextColor3 = Theme.Colors.TextMuted
	arLbl.Font = Theme.Fonts.Bold
	arLbl.TextSize = 10
	arLbl.TextXAlignment = Enum.TextXAlignment.Left
	arLbl.TextTruncate = Enum.TextTruncate.AtEnd
	arLbl.ZIndex = 3
	arLbl.Parent = arFace

	local arScaleTween: Tween? = nil
	local arFaceTween: Tween? = nil

	local function animateArBg(target: Color3)
		if autoRollColorTween then
			autoRollColorTween:Cancel()
		end
		local tw = TweenService:Create(arFace, HOVER_TWEEN, { BackgroundColor3 = target })
		autoRollColorTween = tw
		tw:Play()
	end

	local function animateArPress(pressed: boolean)
		if arScaleTween then
			arScaleTween:Cancel()
		end
		if arFaceTween then
			arFaceTween:Cancel()
		end
		local targetScale = if pressed then 0.96 else 1
		local targetPos = if pressed then UDim2.fromOffset(0, 2) else UDim2.fromOffset(0, 0)
		local sTw = TweenService:Create(arScale, PRESS_TWEEN, { Scale = targetScale })
		local fTw = TweenService:Create(arFace, PRESS_TWEEN, { Position = targetPos })
		arScaleTween = sTw
		arFaceTween = fTw
		sTw:Play()
		fTw:Play()
	end

	arBtn.MouseEnter:Connect(function()
		if autoRollInteractable then
			animateArBg(autoRollRestBg:Lerp(Color3.fromRGB(255, 255, 255), 0.12))
		end
	end)
	arBtn.MouseLeave:Connect(function()
		animateArBg(autoRollRestBg)
		animateArPress(false)
	end)
	arBtn.MouseButton1Down:Connect(function()
		if autoRollInteractable then
			animateArBg(autoRollRestBg:Lerp(Color3.fromRGB(0, 0, 0), 0.14))
			animateArPress(true)
		end
	end)
	arBtn.MouseButton1Up:Connect(function()
		if autoRollInteractable then
			animateArBg(autoRollRestBg:Lerp(Color3.fromRGB(255, 255, 255), 0.10))
			animateArPress(false)
		end
	end)
	arBtn.Activated:Connect(function()
		if onToggleAutoRoll then
			onToggleAutoRoll()
		end
	end)

	-- 3b. Compact ~460px Dashboard (AutomotiveHudDock)
	local dock = Instance.new("Frame")
	dock.Name = "AutomotiveHudDock"
	dock.Size = UDim2.new(1, 0, 0, 74)
	dock.BackgroundColor3 = Theme.Colors.Background
	dock.BorderSizePixel = 0
	dock.LayoutOrder = 2
	Theme.addCorner(dock, Theme.Radii.Large)
	Theme.addStroke(dock, Theme.Colors.BorderLight, 1.5, 0.15)
	Theme.addShadow(dock, 0.35)
	dock.Parent = bStack

	-- Tricolor strip outside DockBody
	local stripeBar = Instance.new("Frame")
	stripeBar.Name = "RacingAccentBar"
	stripeBar.BackgroundTransparency = 1
	stripeBar.Size = UDim2.new(1, -24, 0, 3)
	stripeBar.Position = UDim2.fromOffset(12, 0)
	stripeBar.Parent = dock

	local stripeColors = {
		Color3.fromRGB(240, 244, 250),
		Theme.Colors.Primary,
		Color3.fromRGB(214, 52, 48),
	}
	for i, col in stripeColors do
		local seg = Instance.new("Frame")
		seg.Name = `Stripe_{i}`
		seg.BorderSizePixel = 0
		seg.BackgroundColor3 = col
		seg.Size = UDim2.new(1 / 3, 0, 1, 0)
		seg.Position = UDim2.fromScale((i - 1) / 3, 0)
		seg.Parent = stripeBar
	end

	local dockBody = Instance.new("Frame")
	dockBody.Name = "DockBody"
	dockBody.BackgroundTransparency = 1
	dockBody.Size = UDim2.fromScale(1, 1)
	Theme.addPadding(dockBody, 10, 12)
	dockBody.Parent = dock

	local dockLayout = Instance.new("UIListLayout")
	dockLayout.FillDirection = Enum.FillDirection.Horizontal
	dockLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	dockLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dockLayout.Padding = UDim.new(0, 8)
	dockLayout.Parent = dockBody

	-- Optional Active Basement Preserve / Night Luck Buff Strip above LastDropWidget
	local buffBanner = Instance.new("Frame")
	buffBanner.Name = "PreserveBuffBanner"
	buffBanner.BackgroundColor3 = Theme.Colors.WarningBg
	buffBanner.BorderSizePixel = 0
	buffBanner.Size = UDim2.new(1, 0, 0, 22)
	buffBanner.Visible = false
	buffBanner.LayoutOrder = 0
	Theme.addCorner(buffBanner, Theme.Radii.Small)
	local buffStroke = Theme.addStroke(buffBanner, Theme.Colors.AccentAmber, 1, 0.1)
	Theme.addPadding(buffBanner, 2, 10)

	local buffLbl = Instance.new("TextLabel")
	buffLbl.Name = "PreserveBuffText"
	buffLbl.BackgroundTransparency = 1
	buffLbl.Size = UDim2.fromScale(1, 1)
	buffLbl.Text = "ЗАКАТКА УДАЧИ"
	buffLbl.TextColor3 = Theme.Colors.AccentAmber
	buffLbl.Font = Theme.Fonts.Bold
	buffLbl.TextSize = 11
	buffLbl.TextXAlignment = Enum.TextXAlignment.Center
	buffLbl.TextTruncate = Enum.TextTruncate.AtEnd
	buffLbl.Parent = buffBanner
	buffBanner.Parent = bStack

	-- Optional Level + XP thin progress strip under AutomotiveHudDock
	local lvlStrip = Instance.new("Frame")
	lvlStrip.Name = "LevelProgressStrip"
	lvlStrip.BackgroundColor3 = Theme.Colors.Background
	lvlStrip.BorderSizePixel = 0
	lvlStrip.Size = UDim2.new(1, 0, 0, 26)
	lvlStrip.LayoutOrder = 3
	Theme.addCorner(lvlStrip, Theme.Radii.Small)
	Theme.addStroke(lvlStrip, Theme.Colors.Border, 1, 0.25)
	Theme.addPadding(lvlStrip, 3, 10)
	lvlStrip.Parent = bStack

	local lvlTxt = Instance.new("TextLabel")
	lvlTxt.Name = "LevelXpLabel"
	lvlTxt.BackgroundTransparency = 1
	lvlTxt.Size = UDim2.new(1, 0, 0, 12)
	lvlTxt.Font = Theme.Fonts.Bold
	lvlTxt.Text = "Уровень 1  ·  XP 0 / 120"
	lvlTxt.TextColor3 = Theme.Colors.TextSecondary
	lvlTxt.TextSize = 10
	lvlTxt.TextXAlignment = Enum.TextXAlignment.Left
	lvlTxt.Parent = lvlStrip

	local lvlBarTrack, setLvlBar = UiWidgets.createProgressBar("HudLevelBar", 5, Theme.Colors.PrimaryAccent)
	lvlBarTrack.AnchorPoint = Vector2.new(0, 1)
	lvlBarTrack.Position = UDim2.new(0, 0, 1, 0)
	lvlBarTrack.Parent = lvlStrip

	levelBarTextLabel = lvlTxt
	setLevelBarProgress = setLvlBar

	-- Cluster 1: Avatar + Box № + Near/Far indicator (114x54)
	local boxCluster = Instance.new("Frame")
	boxCluster.Name = "BoxCluster"
	boxCluster.BackgroundTransparency = 1
	boxCluster.Size = UDim2.fromOffset(114, 54)
	boxCluster.LayoutOrder = 1
	boxCluster.Parent = dockBody

	local avatarFrame = Instance.new("Frame")
	avatarFrame.Name = "PortraitFrame"
	avatarFrame.AnchorPoint = Vector2.new(0, 0.5)
	avatarFrame.Position = UDim2.new(0, 0, 0.5, 0)
	avatarFrame.Size = UDim2.fromOffset(42, 42)
	avatarFrame.BackgroundColor3 = Theme.Colors.SurfaceElevated
	avatarFrame.BorderSizePixel = 0
	Theme.addCorner(avatarFrame, Theme.Radii.Pill)
	Theme.addStroke(avatarFrame, Theme.Colors.PrimaryAccent, 2, 0)
	avatarFrame.Parent = boxCluster

	local avatarImg = Instance.new("ImageLabel")
	avatarImg.Name = "AvatarPortrait"
	avatarImg.BackgroundTransparency = 1
	avatarImg.Size = UDim2.fromScale(1, 1)
	avatarImg.Image = ""
	Theme.addCorner(avatarImg, Theme.Radii.Pill)
	avatarImg.Parent = avatarFrame

	local boxNumLbl = Instance.new("TextLabel")
	boxNumLbl.Name = "BoxNumberLabel"
	boxNumLbl.BackgroundTransparency = 1
	boxNumLbl.Position = UDim2.fromOffset(48, 8)
	boxNumLbl.Size = UDim2.new(1, -48, 0, 18)
	boxNumLbl.Text = "№..."
	boxNumLbl.TextColor3 = Theme.Colors.TextPrimary
	boxNumLbl.Font = Theme.Fonts.Bold
	boxNumLbl.TextSize = 12
	boxNumLbl.TextXAlignment = Enum.TextXAlignment.Left
	boxNumLbl.TextTruncate = Enum.TextTruncate.AtEnd
	boxNumLbl.Parent = boxCluster

	local proxHintLbl = Instance.new("TextLabel")
	proxHintLbl.Name = "ProximityHint"
	proxHintLbl.BackgroundTransparency = 1
	proxHintLbl.Position = UDim2.fromOffset(48, 28)
	proxHintLbl.Size = UDim2.new(1, -48, 0, 14)
	proxHintLbl.Text = "Далеко"
	proxHintLbl.TextColor3 = Theme.Colors.TextMuted
	proxHintLbl.Font = Theme.Fonts.SemiBold
	proxHintLbl.TextSize = 10
	proxHintLbl.TextXAlignment = Enum.TextXAlignment.Left
	proxHintLbl.TextTruncate = Enum.TextTruncate.AtEnd
	proxHintLbl.Parent = boxCluster

	-- Cluster 2: Animated ₽ Balance (146x54)
	local balCluster = Instance.new("Frame")
	balCluster.Name = "BalanceCluster"
	balCluster.Size = UDim2.fromOffset(146, 54)
	balCluster.BorderSizePixel = 0
	balCluster.LayoutOrder = 2
	Theme.addCorner(balCluster, Theme.Radii.Medium)
	Theme.addCardGradient(balCluster, 90)
	Theme.addStroke(balCluster, Theme.Colors.Border, 1, 0.18)
	Theme.addPadding(balCluster, 6, 8)
	balCluster.Parent = dockBody

	local coinIcon = UiIcons.create("icon_coin_rub", 32, nil)
	coinIcon.AnchorPoint = Vector2.new(0, 0.5)
	coinIcon.Position = UDim2.new(0, 0, 0.5, 0)
	coinIcon.Parent = balCluster

	local balTitle = Instance.new("TextLabel")
	balTitle.Name = "Title"
	balTitle.BackgroundTransparency = 1
	balTitle.Position = UDim2.fromOffset(30, 3)
	balTitle.Size = UDim2.new(1, -30, 0, 12)
	balTitle.Text = ""
	balTitle.Visible = false
	balTitle.TextColor3 = Theme.Colors.TextMuted
	balTitle.Font = Theme.Fonts.Bold
	balTitle.TextSize = 9
	balTitle.TextXAlignment = Enum.TextXAlignment.Left
	balTitle.Parent = balCluster

	local balVal = Instance.new("TextLabel")
	balVal.Name = "BalanceValue"
	balVal.BackgroundTransparency = 1
	balVal.Position = UDim2.fromOffset(38, 12)
	balVal.Size = UDim2.new(1, -40, 0, 24)
	balVal.Text = "0 ₽"
	balVal.TextColor3 = Theme.Colors.AccentAmber
	balVal.Font = Theme.Fonts.Bold
	balVal.TextSize = 16
	balVal.TextScaled = true
	balVal.TextXAlignment = Enum.TextXAlignment.Left
	balVal.TextTruncate = Enum.TextTruncate.AtEnd
	balVal.Parent = balCluster

	local balSizeConstraint = Instance.new("UITextSizeConstraint")
	balSizeConstraint.MinTextSize = 11
	balSizeConstraint.MaxTextSize = 16
	balSizeConstraint.Parent = balVal

	-- Cluster 3: Collection Radial Ring N/200 (56x54)
	local ringCluster = Instance.new("Frame")
	ringCluster.Name = "CollectionRingCluster"
	ringCluster.BackgroundTransparency = 1
	ringCluster.Size = UDim2.fromOffset(56, 54)
	ringCluster.LayoutOrder = 3
	ringCluster.Parent = dockBody
	buildRadialRing(ringCluster)

	-- Cluster 4: Mini Status Pills АВТО / СКУП (94x50)
	local statusCluster = Instance.new("Frame")
	statusCluster.Name = "StatusCluster"
	statusCluster.BackgroundTransparency = 1
	statusCluster.Size = UDim2.fromOffset(94, 50)
	statusCluster.LayoutOrder = 4
	statusCluster.Parent = dockBody

	local statusLayout = Instance.new("UIListLayout")
	statusLayout.FillDirection = Enum.FillDirection.Vertical
	statusLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	statusLayout.SortOrder = Enum.SortOrder.LayoutOrder
	statusLayout.Padding = UDim.new(0, 4)
	statusLayout.Parent = statusCluster

	local aPill, aStroke, aDot, aLbl = createMiniStatusPill("AutoRollPill", 1)
	aPill.Parent = statusCluster
	local sPill, sStroke, sDot, sLbl = createMiniStatusPill("AutoSellPill", 2)
	sPill.Parent = statusCluster

	gui.Parent = playerGui

	-- Load character headshot portrait asynchronously
	task.spawn(function()
		local ok, content = pcall(function()
			return Players:GetUserThumbnailAsync(
				player.UserId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size150x150
			)
		end)
		if ok and content and avatarImg.Parent then
			avatarImg.Image = content
		end
	end)

	screenGui = gui
	teleportBtnHandle = tpHandle
	leftTileDock = tileDock
	leftTileGrid = tGrid
	leftTileScale = tScale
	collectionBadgeFrame = colBadge
	collectionBadgeLabel = colBadgeLbl
	upgradeDot = upgDot

	bottomCenterStack = bStack
	bottomScale = bScale

	lastDropWidget = dropWidget
	lastDropStroke = dropStroke
	lastDropAccentBar = dropAccent
	miniPlatesRow = platesRow

	autoRollToggleBtn = arBtn
	autoRollToggleFace = arFace
	autoRollToggleLip = arLip
	autoRollToggleStroke = arBtnStroke
	autoRollToggleScale = arScale
	autoRollToggleDot = arDot
	autoRollToggleLabel = arLbl

	boxNumberLabel = boxNumLbl
	proximityHintLabel = proxHintLbl
	balanceValueLabel = balVal

	preserveBuffBanner = buffBanner
	preserveBuffStroke = buffStroke
	preserveBuffLabel = buffLbl

	autoPillFrame = aPill
	autoPillStroke = aStroke
	autoPillDot = aDot
	autoPillLabel = aLbl

	sellPillFrame = sPill
	sellPillStroke = sStroke
	sellPillDot = sDot
	sellPillLabel = sLbl

	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = Theme.bindViewportChanged(updateResponsiveLayout)
end

--- Updates all HUD elements from the rendered model.
function HudView.render(model: HudRenderModel)
	if not screenGui then
		HudView.mount()
	end

	if quick then quick.render(model) end
	-- Top-left "В бокс" visibility
	if teleportBtnHandle then
		teleportBtnHandle.button.Visible = (not model.isNearComputer) and model.hasOwnedGarage
	end

	-- Left 2x2 tile badges
	if collectionBadgeLabel and collectionBadgeFrame then
		collectionBadgeLabel.Text = `{model.collectionCount}/{model.maxCollection}`
		collectionBadgeFrame.Visible = true
	end
	if upgradeDot then
		upgradeDot.Visible = model.hasAffordableUpgrade
	end

	if preserveBuffBanner and preserveBuffLabel then
		preserveBuffBanner.Visible = model.preserveBuffVisible
		preserveBuffLabel.Text = model.preserveBuffText
		local buffCol = model.preserveBuffColor or Theme.Colors.AccentAmber
		preserveBuffLabel.TextColor3 = buffCol
		if preserveBuffStroke then
			preserveBuffStroke.Color = buffCol
		end
	end

	if levelBarTextLabel and setLevelBarProgress then
		local lvl = model.level or 1
		local xpCur = model.xp or 0
		local xpReq = math.max(1, model.xpForNextLevel or 120)
		levelBarTextLabel.Text = `Уровень {lvl}  ·  XP {Theme.formatNumber(xpCur)} / {Theme.formatNumber(xpReq)}`
		setLevelBarProgress(math.clamp(xpCur / xpReq, 0, 1))
	end

	-- Box number & near/far status
	if boxNumberLabel then
		boxNumberLabel.Text = if model.garageNumber and #model.garageNumber > 0
			then `№{model.garageNumber}`
			else "№..."
	end
	if proximityHintLabel then
		if model.isNearComputer then
			proximityHintLabel.Text = "У ПК"
			proximityHintLabel.TextColor3 = Theme.Colors.Success
		else
			proximityHintLabel.Text = "Далеко"
			proximityHintLabel.TextColor3 = Theme.Colors.TextMuted
		end
	end

	-- Animated balance
	animateBalanceTo(model.balance)

	-- Radial collection ring N/200
	updateRadialRing(model.collectionCount, model.maxCollection)

	-- Mini status pills
	if autoPillLabel then
		local autoText: string
		local autoTone: "Active" | "Stopped" | "Warning" | "Locked"
		if not model.autoRollUnlocked then
			autoText = "ЗАКР"
			autoTone = "Locked"
		elseif model.autoRollActive then
			autoText = "АВТО"
			autoTone = "Active"
		elseif not model.hasEnoughMoney then
			autoText = "НЕТ ₽"
			autoTone = "Warning"
		else
			autoText = "СТОП"
			autoTone = "Stopped"
		end
		autoPillLabel.Text = autoText
		applyPillTone(autoPillFrame, autoPillStroke, autoPillDot, autoPillLabel, autoTone)
	end

	if sellPillLabel then
		local sellText: string
		local sellTone: "Active" | "Stopped" | "Warning" | "Locked"
		if not model.autoSellUnlocked then
			sellText = "ЗАКР"
			sellTone = "Locked"
		elseif model.autoSellActive then
			sellText = "СКУП"
			sellTone = "Active"
		else
			sellText = "ВЫКЛ"
			sellTone = "Stopped"
		end
		sellPillLabel.Text = sellText
		applyPillTone(sellPillFrame, sellPillStroke, sellPillDot, sellPillLabel, sellTone)
	end

	-- Floating Last-Drop + AutoRoll widget
	if lastDropWidget then
		lastDropWidget.Visible = model.showLastDropWidget
	end
	renderLastDropChips(model)
	styleAutoRollToggle(model)
end

--- Shows or hides the gameplay HUD (used by MainMenuController during the intro screen).
function HudView.setVisible(visible: boolean)
	if screenGui then
		screenGui.Enabled = visible
	end
end

return HudView
