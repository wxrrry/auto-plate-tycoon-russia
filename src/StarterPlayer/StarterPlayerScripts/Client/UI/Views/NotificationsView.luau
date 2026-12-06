--!strict
--[[
	NotificationsView: Unified, animated toast stack rendered in a single ScreenGui.
	Supports smooth slide/fade animations via TweenService, queuing/eviction above
	MAX_VISIBLE, and responsive sizing across desktop and mobile viewports.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent:WaitForChild("Components")
local UiIcons = require(ComponentsFolder:WaitForChild("UiIcons") :: ModuleScript)

export type ToastSpec = {
	tag: string,
	title: string,
	message: string,
	accentColor: Color3,
	duration: number?,
	iconKey: string?,
	highlight: boolean?,
}

type ActiveToast = {
	wrapper: Frame,
	card: CanvasGroup,
	dismissed: boolean,
}

local MAX_VISIBLE_TOASTS = 4
local DEFAULT_DURATION = 3.6
local TWEEN_IN_INFO = TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_OUT_INFO = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local NotificationsView = {}

local screenGui: ScreenGui? = nil
local stackContainer: Frame? = nil
local stackLayout: UIListLayout? = nil
local uiScale: UIScale? = nil
local maxVisibleToasts = MAX_VISIBLE_TOASTS
local activeToasts: { ActiveToast } = {}
local nextLayoutOrder = 0
local unbindViewport: (() -> ())? = nil

local function updateResponsiveScale(vp: Vector2)
	if not uiScale or not stackContainer then
		return
	end
	if vp.Y < 480 then
		maxVisibleToasts = 2
		uiScale.Scale = 0.78
		stackContainer.Size = UDim2.new(0, math.min(296, math.floor(vp.X * 0.46)), 0.44, 0)
		stackContainer.Position = UDim2.new(1, -10, 0, 4)
		stackContainer.AnchorPoint = Vector2.new(1, 0)
		if stackLayout then
			stackLayout.Padding = UDim.new(0, 4)
		end
	elseif vp.X < 640 then
		maxVisibleToasts = 3
		uiScale.Scale = 0.86
		stackContainer.Size = UDim2.new(0, math.max(220, math.floor(vp.X * 0.62)), 0.45, 0)
		stackContainer.Position = UDim2.new(1, -10, 0, 8)
		stackContainer.AnchorPoint = Vector2.new(1, 0)
		if stackLayout then
			stackLayout.Padding = UDim.new(0, 8)
		end
	elseif vp.X < 1000 then
		maxVisibleToasts = 4
		uiScale.Scale = 0.94
		stackContainer.Size = UDim2.new(0, 320, 0.55, 0)
		stackContainer.Position = UDim2.new(1, -14, 0, 12)
		stackContainer.AnchorPoint = Vector2.new(1, 0)
		if stackLayout then
			stackLayout.Padding = UDim.new(0, 8)
		end
	else
		maxVisibleToasts = 4
		uiScale.Scale = 1
		stackContainer.Size = UDim2.new(0, 340, 0.6, 0)
		stackContainer.Position = UDim2.new(1, -18, 0, 14)
		stackContainer.AnchorPoint = Vector2.new(1, 0)
		if stackLayout then
			stackLayout.Padding = UDim.new(0, 8)
		end
	end
end

local function dismissToast(toast: ActiveToast)
	if toast.dismissed then
		return
	end
	toast.dismissed = true

	local idx = table.find(activeToasts, toast)
	if idx then
		table.remove(activeToasts, idx)
	end

	local tween = TweenService:Create(toast.card, TWEEN_OUT_INFO, {
		GroupTransparency = 1,
		Position = UDim2.fromOffset(24, 0),
	})
	tween:Play()
	tween.Completed:Connect(function()
		if toast.wrapper.Parent then
			toast.wrapper:Destroy()
		end
	end)
end

--- Builds the Notifications ScreenGui under LocalPlayer.PlayerGui.
function NotificationsView.mount()
	if screenGui then
		return
	end

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "NotificationsGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 30
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local container = Instance.new("Frame")
	container.Name = "ToastStack"
	container.BackgroundTransparency = 1
	container.Size = UDim2.new(0, 340, 0.6, 0)
	container.Position = UDim2.new(1, -18, 0, 14)
	container.AnchorPoint = Vector2.new(1, 0)

	local scale = Instance.new("UIScale")
	scale.Parent = container

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = container

	container.Parent = gui
	gui.Parent = playerGui

	screenGui = gui
	stackContainer = container
	stackLayout = layout
	uiScale = scale

	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = Theme.bindViewportChanged(updateResponsiveScale)
end

--- Displays an animated notification toast in the unified stack.
function NotificationsView.showToast(spec: ToastSpec)
	if not stackContainer then
		NotificationsView.mount()
	end
	local container = stackContainer
	if not container then
		return
	end

	while #activeToasts >= maxVisibleToasts do
		dismissToast(activeToasts[1])
	end

	nextLayoutOrder += 1

	local wrapper = Instance.new("Frame")
	wrapper.Name = "ToastWrapper"
	wrapper.BackgroundTransparency = 1
	wrapper.Size = UDim2.new(1, 0, 0, 0)
	wrapper.AutomaticSize = Enum.AutomaticSize.Y
	wrapper.LayoutOrder = nextLayoutOrder

	local card = Instance.new("CanvasGroup")
	card.Name = "ToastCard"
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.Position = UDim2.fromOffset(26, 0)
	card.GroupTransparency = 1
	card.BackgroundColor3 = Theme.Colors.Surface
	card.BorderSizePixel = 0

	local minSizeConstraint = Instance.new("UISizeConstraint")
	minSizeConstraint.MinSize = Vector2.new(0, 52)
	minSizeConstraint.Parent = card

	local isHighlighted = spec.highlight == true
	Theme.addCorner(card, Theme.Radii.Medium)
	Theme.addStroke(
		card,
		if isHighlighted then spec.accentColor else Theme.Colors.Border,
		if isHighlighted then 1.5 else 1,
		if isHighlighted then 0.12 else 0.15
	)
	Theme.addShadow(card, 0.5)
	Theme.addMetallicGradient(card, 90)

	local accentBar = Instance.new("Frame")
	accentBar.Name = "AccentBar"
	accentBar.Size = UDim2.new(0, 4, 1, 0)
	accentBar.BackgroundColor3 = spec.accentColor
	accentBar.BorderSizePixel = 0
	accentBar.Parent = card

	local hasIcon = spec.iconKey ~= nil and spec.iconKey ~= ""
	if hasIcon then
		local iconSlot = Instance.new("Frame")
		iconSlot.Name = "IconSlot"
		iconSlot.Size = UDim2.fromOffset(30, 30)
		iconSlot.AnchorPoint = Vector2.new(0, 0.5)
		iconSlot.Position = UDim2.new(0, 12, 0.5, 0)
		iconSlot.BackgroundColor3 = Theme.Colors.SurfaceElevated
		iconSlot.BorderSizePixel = 0
		Theme.addCorner(iconSlot, Theme.Radii.Small)
		Theme.addStroke(iconSlot, spec.accentColor, 1, if isHighlighted then 0.15 else 0.4)

		local iconTint = if Theme.Colors.SurfaceElevated:GetContrastRatio(spec.accentColor) < 3.0
			then spec.accentColor:Lerp(Theme.Colors.TextPrimary, 0.35)
			else spec.accentColor
		local icon = UiIcons.create(spec.iconKey :: string, 20, iconTint)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Parent = iconSlot

		iconSlot.Parent = card
	end

	local contentLeft = if hasIcon then 48 else 10
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.Position = UDim2.fromOffset(contentLeft, 0)
	content.Size = UDim2.new(1, -(contentLeft + 4), 0, 0)
	content.AutomaticSize = Enum.AutomaticSize.Y

	Theme.addPadding(content, 10, 10)

	local contentLayout = Instance.new("UIListLayout")
	contentLayout.FillDirection = Enum.FillDirection.Vertical
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Padding = UDim.new(0, 4)
	contentLayout.Parent = content

	local headerRow = Instance.new("Frame")
	headerRow.Name = "HeaderRow"
	headerRow.BackgroundTransparency = 1
	headerRow.Size = UDim2.new(1, 0, 0, 20)
	headerRow.LayoutOrder = 1

	local headerLayout = Instance.new("UIListLayout")
	headerLayout.FillDirection = Enum.FillDirection.Horizontal
	headerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	headerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	headerLayout.Padding = UDim.new(0, 8)
	headerLayout.Parent = headerRow

	local tagBadge = Instance.new("TextLabel")
	tagBadge.Name = "TagBadge"
	tagBadge.AutomaticSize = Enum.AutomaticSize.X
	tagBadge.Size = UDim2.new(0, 0, 0, 18)
	tagBadge.BackgroundColor3 = spec.accentColor
	tagBadge.BorderSizePixel = 0
	tagBadge.Text = spec.tag
	tagBadge.TextColor3 = Theme.readableTextColor(spec.accentColor, Theme.Colors.TextDark)
	tagBadge.Font = Theme.Fonts.Bold
	tagBadge.TextSize = 10
	tagBadge.LayoutOrder = 1
	Theme.addCorner(tagBadge, Theme.Radii.Small)
	Theme.addPadding(tagBadge, 2, 7)
	tagBadge.Parent = headerRow

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "TitleLabel"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Size = UDim2.new(0, 0, 0, 20)
	titleLabel.Text = spec.title
	titleLabel.TextColor3 = Theme.Colors.TextPrimary
	titleLabel.Font = Theme.Fonts.Bold
	titleLabel.TextSize = 14
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.LayoutOrder = 2

	local titleFlex = Instance.new("UIFlexItem")
	titleFlex.FlexMode = Enum.UIFlexMode.Fill
	titleFlex.Parent = titleLabel

	titleLabel.Parent = headerRow

	headerRow.Parent = content

	local bodyLabel = Instance.new("TextLabel")
	bodyLabel.Name = "BodyLabel"
	bodyLabel.BackgroundTransparency = 1
	bodyLabel.Size = UDim2.new(1, 0, 0, 0)
	bodyLabel.AutomaticSize = Enum.AutomaticSize.Y
	bodyLabel.Text = spec.message
	bodyLabel.TextColor3 = Theme.Colors.TextSecondary
	bodyLabel.Font = Theme.Fonts.SemiBold
	bodyLabel.TextSize = 12
	bodyLabel.TextWrapped = true
	bodyLabel.TextXAlignment = Enum.TextXAlignment.Left
	bodyLabel.LayoutOrder = 2
	bodyLabel.Parent = content

	content.Parent = card
	card.Parent = wrapper
	wrapper.Parent = container

	local toast: ActiveToast = {
		wrapper = wrapper,
		card = card,
		dismissed = false,
	}
	table.insert(activeToasts, toast)

	local enterTween = TweenService:Create(card, TWEEN_IN_INFO, {
		GroupTransparency = 0,
		Position = UDim2.fromOffset(0, 0),
	})
	enterTween:Play()

	local duration = spec.duration or DEFAULT_DURATION
	task.delay(duration, function()
		dismissToast(toast)
	end)
end

return NotificationsView
