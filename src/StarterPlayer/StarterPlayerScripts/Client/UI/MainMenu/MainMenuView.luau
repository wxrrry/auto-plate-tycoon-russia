--!strict
--[[
	MainMenuView: Modern glassmorphic "ГСК-Тюнинг" Main Menu overlay paired with the
	live 3D neon garage studio. Features a left glass card with vertical cobalt-to-amber
	accent strip, personalized player greeting, compact feature pills, tactile "НАЧАТЬ ИГРУ"
	CTA button with smooth border pulse, and cinematic fade curtain.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local UIFolder = script.Parent.Parent
local Theme = require(UIFolder:WaitForChild("Theme", 10) :: ModuleScript)
local ComponentsFolder = UIFolder:WaitForChild("Components", 10) :: Folder
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets", 10) :: ModuleScript)

export type MenuViewHandle = {
	screenGui: ScreenGui,
	playEntrance: () -> (),
	playExit: () -> (),
	tweenCurtain: (targetTransparency: number, duration: number) -> Tween,
	setButtonBusy: (busy: boolean) -> (),
	destroy: () -> (),
}

local MainMenuView = {}

local function createTextLabel(props: {
	name: string,
	text: string,
	font: Enum.Font,
	textSize: number,
	color: Color3,
	size: UDim2,
	layoutOrder: number,
	xAlign: Enum.TextXAlignment?,
	wrapped: boolean?,
	parent: Instance,
}): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = props.name
	lbl.BackgroundTransparency = 1
	lbl.Size = props.size
	lbl.Font = props.font
	lbl.Text = props.text
	lbl.TextSize = props.textSize
	lbl.TextColor3 = props.color
	lbl.TextXAlignment = props.xAlign or Enum.TextXAlignment.Left
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.TextWrapped = props.wrapped == true
	lbl.LayoutOrder = props.layoutOrder
	lbl.Parent = props.parent
	return lbl
end

local function createFeaturePill(parent: Instance, text: string, order: number)
	local pill = Instance.new("Frame")
	pill.Name = `FeaturePill_{order}`
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.Size = UDim2.fromOffset(0, 28)
	pill.BackgroundColor3 = Color3.fromRGB(28, 38, 54)
	pill.BackgroundTransparency = 0.15
	pill.BorderSizePixel = 0
	pill.LayoutOrder = order
	Theme.addCorner(pill, Theme.Radii.Small)
	Theme.addStroke(pill, Theme.Colors.BorderLight, 1, 0.35)
	pill.Parent = parent

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = pill

	local lbl = Instance.new("TextLabel")
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.new(0, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Theme.Fonts.SemiBold
	lbl.Text = text
	lbl.TextSize = 12
	lbl.TextColor3 = Theme.Colors.TextSecondary
	lbl.Parent = pill
end

--- Mounts the Main Menu ScreenGui into PlayerGui and wires `onPlayClicked`.
function MainMenuView.mount(onPlayClicked: () -> ()): MenuViewHandle
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui", 10) :: PlayerGui

	local existing = playerGui:FindFirstChild("MainMenuGui")
	if existing then
		existing:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "MainMenuGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 100
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- Subtle left cinematic vignette keeping the right-center 3D hero & BMW completely crisp
	local vignette = Instance.new("Frame")
	vignette.Name = "LeftVignette"
	vignette.Size = UDim2.fromScale(0.62, 1)
	vignette.Position = UDim2.fromScale(0, 0)
	vignette.BackgroundColor3 = Color3.fromRGB(8, 12, 20)
	vignette.BorderSizePixel = 0
	vignette.ZIndex = 1
	vignette.Parent = screenGui

	local vignetteGrad = Instance.new("UIGradient")
	vignetteGrad.Rotation = 0
	vignetteGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.14),
		NumberSequenceKeypoint.new(0.48, 0.36),
		NumberSequenceKeypoint.new(0.80, 0.78),
		NumberSequenceKeypoint.new(1, 1),
	})
	vignetteGrad.Parent = vignette

	-- Sleek glassmorphic left hero card
	local card = Instance.new("Frame")
	card.Name = "HeroGlassCard"
	card.AnchorPoint = Vector2.new(0, 0.5)
	card.Position = UDim2.new(0, 52, 0.5, 0)
	card.Size = UDim2.fromOffset(448, 438)
	card.BackgroundColor3 = Color3.fromRGB(14, 20, 30)
	card.BackgroundTransparency = 0.24
	card.BorderSizePixel = 0
	card.ZIndex = 5
	Theme.addCorner(card, Theme.Radii.Large)
	Theme.addStroke(card, Theme.Colors.BorderLight, 1.2, 0.45)
	card.Parent = screenGui

	local cardScale = Instance.new("UIScale")
	cardScale.Scale = 1
	cardScale.Parent = card

	-- Left vertical cobalt-to-amber neon accent bar inside card
	local accentBar = Instance.new("Frame")
	accentBar.Name = "AccentBar"
	accentBar.Position = UDim2.fromOffset(0, 18)
	accentBar.Size = UDim2.new(0, 4, 1, -36)
	accentBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	accentBar.BorderSizePixel = 0
	accentBar.ZIndex = 6
	Theme.addCorner(accentBar, Theme.Radii.Pill)
	local barGrad = Instance.new("UIGradient")
	barGrad.Rotation = 90
	barGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.Colors.PrimaryAccent),
		ColorSequenceKeypoint.new(1, Theme.Colors.AccentAmber),
	})
	barGrad.Parent = accentBar
	accentBar.Parent = card

	local contentPanel = Instance.new("Frame")
	contentPanel.Name = "HeroContent"
	contentPanel.Position = UDim2.fromOffset(28, 24)
	contentPanel.Size = UDim2.new(1, -52, 1, -48)
	contentPanel.BackgroundTransparency = 1
	contentPanel.ZIndex = 6
	contentPanel.Parent = card

	local contentLayout = Instance.new("UIListLayout")
	contentLayout.FillDirection = Enum.FillDirection.Vertical
	contentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	contentLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	contentLayout.Padding = UDim.new(0, 13)
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Parent = contentPanel

	-- Personalized welcome pill
	local welcomePill = Instance.new("Frame")
	welcomePill.Name = "WelcomeBadge"
	welcomePill.AutomaticSize = Enum.AutomaticSize.X
	welcomePill.Size = UDim2.fromOffset(0, 28)
	welcomePill.BackgroundColor3 = Color3.fromRGB(26, 36, 52)
	welcomePill.BackgroundTransparency = 0.1
	welcomePill.BorderSizePixel = 0
	welcomePill.LayoutOrder = 1
	Theme.addCorner(welcomePill, Theme.Radii.Pill)
	Theme.addStroke(welcomePill, Theme.Colors.AccentAmber, 1.1, 0.3)
	welcomePill.Parent = contentPanel

	local welcomePad = Instance.new("UIPadding")
	welcomePad.PaddingLeft = UDim.new(0, 12)
	welcomePad.PaddingRight = UDim.new(0, 12)
	welcomePad.Parent = welcomePill

	local playerName = if localPlayer then localPlayer.DisplayName else "Игрок"
	local welcomeLabel = Instance.new("TextLabel")
	welcomeLabel.AutomaticSize = Enum.AutomaticSize.X
	welcomeLabel.Size = UDim2.new(0, 0, 1, 0)
	welcomeLabel.BackgroundTransparency = 1
	welcomeLabel.Font = Theme.Fonts.Bold
	welcomeLabel.Text = `ПРИВЕТ, {string.upper(playerName)}  ·  МОСКВА`
	welcomeLabel.TextSize = 12
	welcomeLabel.TextColor3 = Theme.Colors.AccentAmber
	welcomeLabel.Parent = welcomePill

	-- Russian tricolor micro-bar
	local tricolorRow = Instance.new("Frame")
	tricolorRow.Name = "TricolorBar"
	tricolorRow.Size = UDim2.fromOffset(120, 4)
	tricolorRow.BackgroundTransparency = 1
	tricolorRow.LayoutOrder = 2
	tricolorRow.Parent = contentPanel

	local tricolorLayout = Instance.new("UIListLayout")
	tricolorLayout.FillDirection = Enum.FillDirection.Horizontal
	tricolorLayout.Padding = UDim.new(0, 3)
	tricolorLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tricolorLayout.Parent = tricolorRow

	for idx, col in {
		Color3.fromRGB(244, 247, 252),
		Color3.fromRGB(38, 108, 224),
		Color3.fromRGB(224, 56, 48),
	} do
		local seg = Instance.new("Frame")
		seg.Name = `Band_{idx}`
		seg.Size = UDim2.fromOffset(38, 4)
		seg.BackgroundColor3 = col
		seg.BorderSizePixel = 0
		seg.LayoutOrder = idx
		Theme.addCorner(seg, Theme.Radii.Pill)
		seg.Parent = tricolorRow
	end

	-- Main Title Block
	local titleWrap = Instance.new("Frame")
	titleWrap.Name = "TitleWrap"
	titleWrap.Size = UDim2.new(1, 0, 0, 78)
	titleWrap.BackgroundTransparency = 1
	titleWrap.LayoutOrder = 3
	titleWrap.Parent = contentPanel

	local titleLayout = Instance.new("UIListLayout")
	titleLayout.FillDirection = Enum.FillDirection.Vertical
	titleLayout.Padding = UDim.new(0, 2)
	titleLayout.SortOrder = Enum.SortOrder.LayoutOrder
	titleLayout.Parent = titleWrap

	createTextLabel({
		name = "MainTitle",
		text = "АВТОНОМЕР-ПРО",
		font = Theme.Fonts.Bold,
		textSize = 40,
		color = Theme.Colors.TextPrimary,
		size = UDim2.new(1, 0, 0, 46),
		layoutOrder = 1,
		parent = titleWrap,
	})

	createTextLabel({
		name = "SubTitle",
		text = "AUTO PLATE TYCOON RUSSIA",
		font = Theme.Fonts.SemiBold,
		textSize = 16,
		color = Theme.Colors.PrimaryAccent,
		size = UDim2.new(1, 0, 0, 22),
		layoutOrder = 2,
		parent = titleWrap,
	})

	-- Description
	createTextLabel({
		name = "Description",
		text = "Выбивай редкие госномера РФ, собирай коллекции в 3 гаражных кооперативах, обустраивай бокс и ставь лучшие номера на свой авто.",
		font = Theme.Fonts.Regular,
		textSize = 14,
		color = Theme.Colors.TextSecondary,
		size = UDim2.new(1, 0, 0, 58),
		layoutOrder = 4,
		wrapped = true,
		parent = contentPanel,
	})

	-- Compact modern feature pills row
	local pillsRow = Instance.new("Frame")
	pillsRow.Name = "FeaturePills"
	pillsRow.Size = UDim2.new(1, 0, 0, 30)
	pillsRow.BackgroundTransparency = 1
	pillsRow.LayoutOrder = 5
	pillsRow.Parent = contentPanel

	local pillsLayout = Instance.new("UIListLayout")
	pillsLayout.FillDirection = Enum.FillDirection.Horizontal
	pillsLayout.Padding = UDim.new(0, 8)
	pillsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pillsLayout.Parent = pillsRow

	createFeaturePill(pillsRow, "3 ГСК · 24 БОКСА", 1)
	createFeaturePill(pillsRow, "125 СЛОТОВ", 2)
	createFeaturePill(pillsRow, "ПОДВАЛ И МРЭО", 3)

	-- Primary CTA button: "НАЧАТЬ ИГРУ"
	local playBtnHandle = UiWidgets.createButton({
		name = "StartGameButton",
		text = "НАЧАТЬ ИГРУ",
		size = UDim2.new(1, 0, 0, 56),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.AccentAmber,
		textSize = 20,
		layoutOrder = 6,
		cornerRadius = Theme.Radii.Large,
	})
	playBtnHandle.button.Parent = contentPanel

	local pulseTween = TweenService:Create(
		playBtnHandle.stroke,
		TweenInfo.new(1.0, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = 0.02 }
	)
	pulseTween:Play()

	local hintLabel = createTextLabel({
		name = "KeyHint",
		text = "[Enter] — войти на карту   ·   [M] — музыка",
		font = Theme.Fonts.Regular,
		textSize = 12,
		color = Theme.Colors.TextMuted,
		size = UDim2.new(1, 0, 0, 20),
		layoutOrder = 7,
		parent = contentPanel,
	})

	-- Full-screen cinematic transition curtain
	local curtain = Instance.new("Frame")
	curtain.Name = "TransitionCurtain"
	curtain.Size = UDim2.fromScale(1, 1)
	curtain.Position = UDim2.fromScale(0, 0)
	curtain.BackgroundColor3 = Color3.fromRGB(8, 12, 20)
	curtain.BackgroundTransparency = 0
	curtain.BorderSizePixel = 0
	curtain.ZIndex = 50
	curtain.Parent = screenGui

	local clickConn = playBtnHandle.button.Activated:Connect(function()
		onPlayClicked()
	end)

	local function updateScale()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local vp = cam.ViewportSize
		local scale = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.72, 1.12)
		cardScale.Scale = scale
		card.Position = UDim2.new(0, math.floor(48 * scale), 0.5, 0)
	end
	updateScale()

	local vpConn: RBXScriptConnection? = nil
	if workspace.CurrentCamera then
		vpConn = workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	screenGui.Parent = playerGui

	local destroyed = false

	local handle: MenuViewHandle = {
		screenGui = screenGui,

		playEntrance = function()
			if destroyed then
				return
			end
			local targetPos = card.Position
			card.Position = UDim2.new(targetPos.X.Scale, targetPos.X.Offset - 48, targetPos.Y.Scale, targetPos.Y.Offset)
			TweenService:Create(
				card,
				TweenInfo.new(0.65, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
				{ Position = targetPos }
			):Play()
			TweenService:Create(
				curtain,
				TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundTransparency = 1 }
			):Play()
		end,

		playExit = function()
			if destroyed then
				return
			end
			pulseTween:Cancel()
			local currentPos = card.Position
			TweenService:Create(
				card,
				TweenInfo.new(0.38, Enum.EasingStyle.Quart, Enum.EasingDirection.In),
				{ Position = UDim2.new(currentPos.X.Scale, currentPos.X.Offset - 110, currentPos.Y.Scale, currentPos.Y.Offset) }
			):Play()
			TweenService:Create(
				vignette,
				TweenInfo.new(0.40, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundTransparency = 1 }
			):Play()
			hintLabel.TextTransparency = 1
		end,

		tweenCurtain = function(targetTransparency: number, duration: number): Tween
			local tween = TweenService:Create(
				curtain,
				TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
				{ BackgroundTransparency = targetTransparency }
			)
			tween:Play()
			return tween
		end,

		setButtonBusy = function(busy: boolean)
			if destroyed then
				return
			end
			playBtnHandle.setStyle(
				if busy then "ЗАГРУЗКА..." else "НАЧАТЬ ИГРУ",
				if busy then Theme.Colors.PrimaryHover else Theme.Colors.Primary,
				Theme.Colors.TextPrimary,
				Theme.Colors.AccentAmber,
				not busy
			)
		end,

		destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			pulseTween:Cancel()
			clickConn:Disconnect()
			if vpConn then
				vpConn:Disconnect()
				vpConn = nil
			end
			screenGui:Destroy()
		end,
	}

	return handle
end

return MainMenuView
