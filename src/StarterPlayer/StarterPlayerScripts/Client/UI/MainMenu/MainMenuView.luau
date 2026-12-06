--!strict
--[[
	MainMenuView: Full-screen "ГСК-Тюнинг" Main Menu overlay paired with the live 3D
	garage stage. Features a left-aligned dark gradient panel, animated staggered
	entrance, legendary А 777 АА 77 showcase badge, tactile "НАЧАТЬ ИГРУ" CTA button,
	and a full-screen cinematic fade curtain for transitioning onto the map.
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

	-- Left-side cinematic dark gradient vignette (keeps right-side 3D character completely clear)
	local vignette = Instance.new("Frame")
	vignette.Name = "LeftVignette"
	vignette.Size = UDim2.fromScale(0.68, 1)
	vignette.Position = UDim2.fromScale(0, 0)
	vignette.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
	vignette.BackgroundTransparency = 0
	vignette.BorderSizePixel = 0
	vignette.ZIndex = 1
	vignette.Parent = screenGui

	local vignetteGrad = Instance.new("UIGradient")
	vignetteGrad.Rotation = 0
	vignetteGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(0.45, 0.24),
		NumberSequenceKeypoint.new(0.75, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	vignetteGrad.Parent = vignette

	-- Subtle bottom cinematic bar for depth
	local bottomFade = Instance.new("Frame")
	bottomFade.Name = "BottomVignette"
	bottomFade.AnchorPoint = Vector2.new(0, 1)
	bottomFade.Position = UDim2.fromScale(0, 1)
	bottomFade.Size = UDim2.new(1, 0, 0.22, 0)
	bottomFade.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
	bottomFade.BorderSizePixel = 0
	bottomFade.ZIndex = 1
	bottomFade.Parent = screenGui

	local bottomGrad = Instance.new("UIGradient")
	bottomGrad.Rotation = 270
	bottomGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(1, 1),
	})
	bottomGrad.Parent = bottomFade

	-- Left hero content container (animated slide-in)
	local contentPanel = Instance.new("Frame")
	contentPanel.Name = "HeroContent"
	contentPanel.AnchorPoint = Vector2.new(0, 0.5)
	contentPanel.Position = UDim2.new(0, 64, 0.5, 0)
	contentPanel.Size = UDim2.fromOffset(440, 430)
	contentPanel.BackgroundTransparency = 1
	contentPanel.ZIndex = 5
	contentPanel.Parent = screenGui

	local contentScale = Instance.new("UIScale")
	contentScale.Scale = 1
	contentScale.Parent = contentPanel

	local contentLayout = Instance.new("UIListLayout")
	contentLayout.FillDirection = Enum.FillDirection.Vertical
	contentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	contentLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	contentLayout.Padding = UDim.new(0, 14)
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Parent = contentPanel

	-- Top pill badge: "ГСК «УДАЧА»  ·  МОСКВА"
	local badgeFrame = Instance.new("Frame")
	badgeFrame.Name = "CoopBadge"
	badgeFrame.Size = UDim2.fromOffset(244, 30)
	badgeFrame.BackgroundColor3 = Color3.fromRGB(34, 42, 58)
	badgeFrame.BackgroundTransparency = 0.15
	badgeFrame.BorderSizePixel = 0
	badgeFrame.LayoutOrder = 1
	Theme.addCorner(badgeFrame, Theme.Radii.Pill)
	Theme.addStroke(badgeFrame, Theme.Colors.AccentAmber, 1.2, 0.25)
	badgeFrame.Parent = contentPanel

	local badgeLabel = Instance.new("TextLabel")
	badgeLabel.Name = "Label"
	badgeLabel.Size = UDim2.fromScale(1, 1)
	badgeLabel.BackgroundTransparency = 1
	badgeLabel.Font = Theme.Fonts.Bold
	badgeLabel.Text = "ГСК «УДАЧА»  ·  МОСКВА"
	badgeLabel.TextSize = 13
	badgeLabel.TextColor3 = Theme.Colors.AccentAmber
	badgeLabel.Parent = badgeFrame

	-- Russian tricolor micro-bar
	local tricolorRow = Instance.new("Frame")
	tricolorRow.Name = "TricolorBar"
	tricolorRow.Size = UDim2.fromOffset(114, 4)
	tricolorRow.BackgroundTransparency = 1
	tricolorRow.LayoutOrder = 2
	tricolorRow.Parent = contentPanel

	local tricolorLayout = Instance.new("UIListLayout")
	tricolorLayout.FillDirection = Enum.FillDirection.Horizontal
	tricolorLayout.Padding = UDim.new(0, 3)
	tricolorLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tricolorLayout.Parent = tricolorRow

	local tricolorPalette = {
		Color3.fromRGB(244, 247, 252),
		Color3.fromRGB(38, 108, 224),
		Color3.fromRGB(224, 56, 48),
	}
	for idx, col in tricolorPalette do
		local seg = Instance.new("Frame")
		seg.Name = `Band_{idx}`
		seg.Size = UDim2.fromOffset(36, 4)
		seg.BackgroundColor3 = col
		seg.BorderSizePixel = 0
		seg.LayoutOrder = idx
		Theme.addCorner(seg, Theme.Radii.Pill)
		seg.Parent = tricolorRow
	end

	-- Main title block
	local titleWrap = Instance.new("Frame")
	titleWrap.Name = "TitleWrap"
	titleWrap.Size = UDim2.new(1, 0, 0, 96)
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
		textSize = 44,
		color = Theme.Colors.TextPrimary,
		size = UDim2.new(1, 0, 0, 50),
		layoutOrder = 1,
		parent = titleWrap,
	})

	createTextLabel({
		name = "SubTitle",
		text = "AUTO PLATE TYCOON RUSSIA",
		font = Theme.Fonts.SemiBold,
		textSize = 18,
		color = Theme.Colors.PrimaryAccent,
		size = UDim2.new(1, 0, 0, 24),
		layoutOrder = 2,
		parent = titleWrap,
	})

	-- Description
	createTextLabel({
		name = "Description",
		text = "Выбивай редкие госномера РФ, собирай легендарные серии, обустраивай гаражный бокс и стань главным коллекционером кооператива.",
		font = Theme.Fonts.Regular,
		textSize = 15,
		color = Theme.Colors.TextSecondary,
		size = UDim2.new(1, 0, 0, 62),
		layoutOrder = 4,
		wrapped = true,
		parent = contentPanel,
	})

	-- Legendary showcase strip ("А 777 АА | 77")
	local plateTag = Instance.new("Frame")
	plateTag.Name = "HeroPlateTag"
	plateTag.Size = UDim2.new(0, 310, 0, 44)
	plateTag.BackgroundColor3 = Color3.fromRGB(24, 32, 46)
	plateTag.BackgroundTransparency = 0.12
	plateTag.BorderSizePixel = 0
	plateTag.LayoutOrder = 5
	Theme.addCorner(plateTag, Theme.Radii.Medium)
	Theme.addStroke(plateTag, Theme.Colors.AccentAmber, 1.4, 0.2)
	plateTag.Parent = contentPanel

	local tagPad = Instance.new("UIPadding")
	tagPad.PaddingLeft = UDim.new(0, 14)
	tagPad.PaddingRight = UDim.new(0, 14)
	tagPad.Parent = plateTag

	local tagLabel = Instance.new("TextLabel")
	tagLabel.Name = "PlateNumberText"
	tagLabel.Size = UDim2.fromScale(1, 1)
	tagLabel.BackgroundTransparency = 1
	tagLabel.Font = Theme.Fonts.Bold
	tagLabel.Text = "А 777 АА  |  77   ·   ЛЕГЕНДАРНЫЙ"
	tagLabel.TextSize = 14
	tagLabel.TextColor3 = Theme.Colors.AccentAmber
	tagLabel.TextXAlignment = Enum.TextXAlignment.Left
	tagLabel.Parent = plateTag

	-- Spacer
	local spacer = Instance.new("Frame")
	spacer.Name = "Spacer"
	spacer.Size = UDim2.new(1, 0, 0, 4)
	spacer.BackgroundTransparency = 1
	spacer.LayoutOrder = 6
	spacer.Parent = contentPanel

	-- Primary CTA button: "НАЧАТЬ ИГРУ"
	local playBtnHandle = UiWidgets.createButton({
		name = "StartGameButton",
		text = "НАЧАТЬ ИГРУ",
		size = UDim2.fromOffset(310, 58),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.AccentAmber,
		textSize = 20,
		layoutOrder = 7,
		cornerRadius = Theme.Radii.Large,
	})
	playBtnHandle.button.Parent = contentPanel

	-- Subtle breathing highlight on the button border
	local pulseTween = TweenService:Create(
		playBtnHandle.stroke,
		TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = 0.02 }
	)
	pulseTween:Play()

	local hintLabel = createTextLabel({
		name = "KeyHint",
		text = "Нажмите [Enter] или кнопку, чтобы войти на карту",
		font = Theme.Fonts.Regular,
		textSize = 13,
		color = Theme.Colors.TextMuted,
		size = UDim2.new(1, 0, 0, 22),
		layoutOrder = 8,
		parent = contentPanel,
	})

	-- Full-screen cinematic transition curtain (starts dark, fades out on menu reveal)
	local curtain = Instance.new("Frame")
	curtain.Name = "TransitionCurtain"
	curtain.Size = UDim2.fromScale(1, 1)
	curtain.Position = UDim2.fromScale(0, 0)
	curtain.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
	curtain.BackgroundTransparency = 0
	curtain.BorderSizePixel = 0
	curtain.ZIndex = 50
	curtain.Parent = screenGui

	-- Wire button click
	local clickConn = playBtnHandle.button.Activated:Connect(function()
		onPlayClicked()
	end)

	-- Responsive scaling for smaller viewports
	local function updateScale()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local vp = cam.ViewportSize
		local scale = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.72, 1.12)
		contentScale.Scale = scale
		contentPanel.Position = UDim2.new(0, math.floor(56 * scale), 0.5, 0)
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
			-- Start slightly offset to the left, then glide smoothly in
			local targetPos = contentPanel.Position
			contentPanel.Position = UDim2.new(targetPos.X.Scale, targetPos.X.Offset - 42, targetPos.Y.Scale, targetPos.Y.Offset)
			TweenService:Create(
				contentPanel,
				TweenInfo.new(0.65, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
				{ Position = targetPos }
			):Play()

			-- Lift opening curtain smoothly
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
			local currentPos = contentPanel.Position
			TweenService:Create(
				contentPanel,
				TweenInfo.new(0.38, Enum.EasingStyle.Quart, Enum.EasingDirection.In),
				{ Position = UDim2.new(currentPos.X.Scale, currentPos.X.Offset - 90, currentPos.Y.Scale, currentPos.Y.Offset) }
			):Play()
			TweenService:Create(
				vignette,
				TweenInfo.new(0.40, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundTransparency = 1 }
			):Play()
			TweenService:Create(
				bottomFade,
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
