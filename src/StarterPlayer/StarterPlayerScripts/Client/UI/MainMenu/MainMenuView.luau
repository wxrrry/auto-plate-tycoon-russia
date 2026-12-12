--!strict
local art=require(script.Parent.Parent:WaitForChild("ReferenceArt") :: ModuleScript)
--[[
	MainMenuView: Clean, minimal, cinematic Main Menu overlay paired with the live 3D
	neon garage studio. Zero clutter — just a soft left gradient vignette, crisp brand
	typography with Russian tricolor accent, one short tagline, a bold tactile "НАЧАТЬ ИГРУ"
	CTA button, and a smooth full-screen transition curtain.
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

--- Mounts the minimal cinematic Main Menu ScreenGui into PlayerGui and wires `onPlayClicked`.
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

	-- Soft left cinematic gradient vignette (no boxy card framing, full focus on 3D scene)
	local vignette = Instance.new("Frame")
	vignette.Name = "LeftVignette"
	vignette.Size = UDim2.fromScale(0.58, 1)
	vignette.Position = UDim2.fromScale(0, 0)
	vignette.BackgroundColor3 = Color3.fromRGB(7, 10, 18)
	vignette.BorderSizePixel = 0
	vignette.ZIndex = 1
	vignette.Parent = screenGui

	local vignetteGrad = Instance.new("UIGradient")
	vignetteGrad.Rotation = 0
	vignetteGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.50, 0.42),
		NumberSequenceKeypoint.new(0.82, 0.82),
		NumberSequenceKeypoint.new(1, 1),
	})
	vignetteGrad.Parent = vignette

	-- Subtle bottom letterbox gradient for cinematic depth
	local bottomFade = Instance.new("Frame")
	bottomFade.Name = "BottomVignette"
	bottomFade.AnchorPoint = Vector2.new(0, 1)
	bottomFade.Position = UDim2.fromScale(0, 1)
	bottomFade.Size = UDim2.new(1, 0, 0.18, 0)
	bottomFade.BackgroundColor3 = Color3.fromRGB(7, 10, 18)
	bottomFade.BorderSizePixel = 0
	bottomFade.ZIndex = 1
	bottomFade.Parent = screenGui

	local bottomGrad = Instance.new("UIGradient")
	bottomGrad.Rotation = 270
	bottomGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	bottomGrad.Parent = bottomFade

	-- Clean floating left hero stack (zero heavy container box)
	local contentPanel = Instance.new("Frame")
	contentPanel.Name = "HeroContent"
	contentPanel.AnchorPoint = Vector2.new(0, 0.5)
	contentPanel.Position = UDim2.new(0, 72, 0.5, 0)
	contentPanel.Size = UDim2.fromOffset(420, 290)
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

	-- Thin sleek Russian tricolor accent bar
	local tricolorRow = Instance.new("Frame")
	tricolorRow.Name = "TricolorBar"
	tricolorRow.Size = UDim2.fromOffset(108, 4)
	tricolorRow.BackgroundTransparency = 1
	tricolorRow.LayoutOrder = 1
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
		seg.Size = UDim2.fromOffset(34, 4)
		seg.BackgroundColor3 = col
		seg.BorderSizePixel = 0
		seg.LayoutOrder = idx
		Theme.addCorner(seg, Theme.Radii.Pill)
		seg.Parent = tricolorRow
	end

	-- Bold crisp title block
	local titleWrap = Instance.new("Frame")
	titleWrap.Name = "TitleWrap"
	titleWrap.Size = UDim2.new(1, 0, 0, 86)
	titleWrap.BackgroundTransparency = 1
	titleWrap.LayoutOrder = 2
	titleWrap.Parent = contentPanel

	local titleLayout = Instance.new("UIListLayout")
	titleLayout.FillDirection = Enum.FillDirection.Vertical
	titleLayout.Padding = UDim.new(0, 2)
	titleLayout.SortOrder = Enum.SortOrder.LayoutOrder
	titleLayout.Parent = titleWrap

	local mainTitle = Instance.new("TextLabel")
	mainTitle.Name = "MainTitle"
	mainTitle.BackgroundTransparency = 1
	mainTitle.Size = UDim2.new(1, 0, 0, 54)
	mainTitle.Font = Theme.Fonts.Bold
	mainTitle.Text = "АВТОНОМЕР-ПРО"
	mainTitle.TextSize = 46
	mainTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
	mainTitle.TextXAlignment = Enum.TextXAlignment.Left
	mainTitle.LayoutOrder = 1
	mainTitle.Parent = titleWrap

	local titleGrad = Instance.new("UIGradient")
	titleGrad.Rotation = 90
	titleGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(206, 222, 244)),
	})
	titleGrad.Parent = mainTitle

	local subTitle = Instance.new("TextLabel")
	subTitle.Name = "SubTitle"
	subTitle.BackgroundTransparency = 1
	subTitle.Size = UDim2.new(1, 0, 0, 22)
	subTitle.Font = Theme.Fonts.Bold
	subTitle.Text = "AUTO PLATE TYCOON  ·  RUSSIA"
	subTitle.TextSize = 15
	subTitle.TextColor3 = Theme.Colors.AccentAmber
	subTitle.TextXAlignment = Enum.TextXAlignment.Left
	subTitle.LayoutOrder = 2
	subTitle.Parent = titleWrap

	-- Single short atmospheric tagline
	local tagline = Instance.new("TextLabel")
	tagline.Name = "Tagline"
	tagline.BackgroundTransparency = 1
	tagline.Size = UDim2.new(1, 0, 0, 24)
	tagline.Font = Theme.Fonts.Regular
	tagline.Text = "Охота за легендарными госномерами"
	tagline.TextSize = 16
	tagline.TextColor3 = Theme.Colors.TextSecondary
	tagline.TextXAlignment = Enum.TextXAlignment.Left
	tagline.LayoutOrder = 3
	tagline.Parent = contentPanel

	-- Breathing spacer
	local spacer = Instance.new("Frame")
	spacer.Name = "Spacer"
	spacer.Size = UDim2.new(1, 0, 0, 10)
	spacer.BackgroundTransparency = 1
	spacer.LayoutOrder = 4
	spacer.Parent = contentPanel

	-- Bold primary CTA button: "НАЧАТЬ ИГРУ"
	local playBtnHandle = UiWidgets.createButton({
		name = "StartGameButton",
		text = "НАЧАТЬ ИГРУ",
		size = UDim2.fromOffset(296, 58),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.AccentAmber,
		textSize = 20,
		layoutOrder = 5,
		cornerRadius = Theme.Radii.Large,
	})
	playBtnHandle.button.Parent = contentPanel
	art(playBtnHandle.button,3,14,9,42,38,9)

	local pulseTween = TweenService:Create(
		playBtnHandle.stroke,
		TweenInfo.new(1.05, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = 0.02 }
	)
	pulseTween:Play()

	-- Full-screen cinematic transition curtain
	local curtain = Instance.new("Frame")
	curtain.Name = "TransitionCurtain"
	curtain.Size = UDim2.fromScale(1, 1)
	curtain.Position = UDim2.fromScale(0, 0)
	curtain.BackgroundColor3 = Color3.fromRGB(7, 10, 18)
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
		local scale = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.72, 1.15)
		contentScale.Scale = scale
		contentPanel.Position = UDim2.new(0, math.floor(68 * scale), 0.5, 0)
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
			local targetPos = contentPanel.Position
			contentPanel.Position = UDim2.new(targetPos.X.Scale, targetPos.X.Offset - 44, targetPos.Y.Scale, targetPos.Y.Offset)
			TweenService:Create(
				contentPanel,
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
			local currentPos = contentPanel.Position
			TweenService:Create(
				contentPanel,
				TweenInfo.new(0.38, Enum.EasingStyle.Quart, Enum.EasingDirection.In),
				{ Position = UDim2.new(currentPos.X.Scale, currentPos.X.Offset - 100, currentPos.Y.Scale, currentPos.Y.Offset) }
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
