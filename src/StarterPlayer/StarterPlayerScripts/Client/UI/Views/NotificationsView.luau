--!strict
--[[
	NotificationsView: Unified, animated toast stack rendered in a single ScreenGui.
	Supports smooth slide/fade animations via TweenService, queuing/eviction above
	MAX_VISIBLE, and responsive sizing across desktop and mobile viewports.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)

export type ToastSpec = {
	tag: string,
	title: string,
	message: string,
	accentColor: Color3,
	duration: number?,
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
local uiScale: UIScale? = nil
local activeToasts: { ActiveToast } = {}
local nextLayoutOrder = 0
local unbindViewport: (() -> ())? = nil

local function updateResponsiveScale(vp: Vector2)
	if not uiScale or not stackContainer then
		return
	end
	if vp.X < 640 then
		uiScale.Scale = 0.86
		stackContainer.Size = UDim2.new(0.92, 0, 0.55, 0)
		stackContainer.Position = UDim2.new(0.5, 0, 0, 10)
		stackContainer.AnchorPoint = Vector2.new(0.5, 0)
	elseif vp.X < 1000 then
		uiScale.Scale = 0.94
		stackContainer.Size = UDim2.new(0, 320, 0.55, 0)
		stackContainer.Position = UDim2.new(1, -14, 0, 12)
		stackContainer.AnchorPoint = Vector2.new(1, 0)
	else
		uiScale.Scale = 1
		stackContainer.Size = UDim2.new(0, 340, 0.6, 0)
		stackContainer.Position = UDim2.new(1, -18, 0, 14)
		stackContainer.AnchorPoint = Vector2.new(1, 0)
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

	while #activeToasts >= MAX_VISIBLE_TOASTS do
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

	Theme.addCorner(card, Theme.Radii.Medium)
	Theme.addStroke(card, Theme.Colors.Border, 1, 0.15)
	Theme.addShadow(card, 0.5)
	Theme.addMetallicGradient(card, 90)

	local accentBar = Instance.new("Frame")
	accentBar.Name = "AccentBar"
	accentBar.Size = UDim2.new(0, 4, 1, 0)
	accentBar.BackgroundColor3 = spec.accentColor
	accentBar.BorderSizePixel = 0
	accentBar.Parent = card

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.Position = UDim2.fromOffset(10, 0)
	content.Size = UDim2.new(1, -14, 0, 0)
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
	tagBadge.TextColor3 = spec.accentColor:GetContrastingColor()
	tagBadge.Font = Theme.Fonts.Bold
	tagBadge.TextSize = 10
	tagBadge.LayoutOrder = 1
	Theme.addCorner(tagBadge, Theme.Radii.Small)
	Theme.addPadding(tagBadge, 2, 7)
	tagBadge.Parent = headerRow

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "TitleLabel"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Size = UDim2.new(1, -90, 0, 20)
	titleLabel.Text = spec.title
	titleLabel.TextColor3 = Theme.Colors.TextPrimary
	titleLabel.Font = Theme.Fonts.Bold
	titleLabel.TextSize = 14
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.LayoutOrder = 2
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
