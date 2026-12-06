--!strict
--[[
	ConfirmModal: Friendly toy-like confirmation popup with big visual icon,
	price/plate highlight badge, and chunky red/green/blue 3D buttons.
]]

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local UiIcons = require(script.Parent:WaitForChild("UiIcons") :: ModuleScript)
local UiWidgets = require(script.Parent:WaitForChild("UiWidgets") :: ModuleScript)

export type ConfirmConfig = {
	title: string,
	message: string,
	highlightText: string?,
	confirmText: string?,
	cancelText: string?,
	confirmColor: Color3?,
	onConfirm: () -> (),
	onCancel: (() -> ())?,
}

local ConfirmModal = {}

local backdrop: TextButton? = nil
local cardFrame: Frame? = nil
local cardScale: UIScale? = nil
local titleLabel: TextLabel? = nil
local highlightChip: TextLabel? = nil
local cancelBtn: UiWidgets.ButtonHandle? = nil
local confirmBtn: UiWidgets.ButtonHandle? = nil

local activeConfirmCallback: (() -> ())? = nil
local activeCancelCallback: (() -> ())? = nil

function ConfirmModal.mount(parentContainer: GuiObject)
	if backdrop then
		return
	end

	local bg = Instance.new("TextButton")
	bg.Name = "ConfirmModalBackdrop"
	bg.Text = ""
	bg.AutoButtonColor = false
	bg.BackgroundColor3 = Color3.fromRGB(10, 14, 24)
	bg.BackgroundTransparency = 0.28
	bg.BorderSizePixel = 0
	bg.Size = UDim2.fromScale(1, 1)
	bg.ZIndex = 60
	bg.Visible = false
	bg.Parent = parentContainer

	local card = Instance.new("Frame")
	card.Name = "ConfirmCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(360, 260)
	card.BackgroundColor3 = Theme.Colors.Surface
	card.BorderSizePixel = 0
	card.ZIndex = 62
	Theme.addCorner(card, Theme.Radii.Large)
	Theme.addStroke(card, Theme.Colors.BorderLight, 3, 0)
	Theme.addShadow(card, 0.32)
	Theme.addPadding(card, 18, 18)
	card.Parent = bg

	local scale = Instance.new("UIScale")
	scale.Scale = 0.92
	scale.Parent = card

	local iconWrap = Instance.new("Frame")
	iconWrap.Name = "HeroIcon"
	iconWrap.AnchorPoint = Vector2.new(0.5, 0)
	iconWrap.Position = UDim2.new(0.5, 0, 0, 0)
	iconWrap.Size = UDim2.fromOffset(64, 64)
	iconWrap.BackgroundColor3 = Theme.Colors.DangerBg
	iconWrap.BorderSizePixel = 0
	iconWrap.ZIndex = 63
	Theme.addCorner(iconWrap, Theme.Radii.Pill)
	Theme.addStroke(iconWrap, Theme.Colors.Danger, 2, 0.2)
	iconWrap.Parent = card

	local heroIcon = UiIcons.create("icon_sell_tag", 44, Theme.Colors.AccentAmber)
	heroIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	heroIcon.Position = UDim2.fromScale(0.5, 0.5)
	heroIcon.ZIndex = 64
	heroIcon.Parent = iconWrap

	local tLbl = Instance.new("TextLabel")
	tLbl.Name = "Title"
	tLbl.BackgroundTransparency = 1
	tLbl.Position = UDim2.fromOffset(0, 72)
	tLbl.Size = UDim2.new(1, 0, 0, 30)
	tLbl.Text = "Продать?"
	tLbl.TextColor3 = Theme.Colors.TextPrimary
	tLbl.Font = Theme.Fonts.Bold
	tLbl.TextSize = 22
	tLbl.ZIndex = 63
	tLbl.Parent = card

	local hlLbl = Instance.new("TextLabel")
	hlLbl.Name = "HighlightChip"
	hlLbl.BackgroundColor3 = Theme.Colors.SurfaceMuted
	hlLbl.BorderSizePixel = 0
	hlLbl.Position = UDim2.fromOffset(0, 110)
	hlLbl.Size = UDim2.new(1, 0, 0, 44)
	hlLbl.Text = ""
	hlLbl.TextColor3 = Theme.Colors.AccentAmber
	hlLbl.Font = Theme.Fonts.Bold
	hlLbl.TextSize = 18
	hlLbl.TextTruncate = Enum.TextTruncate.AtEnd
	hlLbl.Visible = false
	hlLbl.ZIndex = 63
	Theme.addCorner(hlLbl, Theme.Radii.Medium)
	Theme.addStroke(hlLbl, Theme.Colors.AccentAmber, 2, 0.2)
	hlLbl.Parent = card

	local btnRow = Instance.new("Frame")
	btnRow.Name = "ButtonRow"
	btnRow.BackgroundTransparency = 1
	btnRow.AnchorPoint = Vector2.new(0, 1)
	btnRow.Position = UDim2.fromScale(0, 1)
	btnRow.Size = UDim2.new(1, 0, 0, 54)
	btnRow.ZIndex = 63
	btnRow.Parent = card

	local cancel = UiWidgets.createButton({
		name = "CancelButton",
		text = "Нет",
		size = UDim2.new(0.46, -4, 1, 0),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.PrimaryAccent,
		textSize = 16,
		cornerRadius = Theme.Radii.Medium,
	})
	cancel.button.Position = UDim2.fromScale(0, 0)
	cancel.button.ZIndex = 64
	cancel.button.Parent = btnRow

	local confirm = UiWidgets.createButton({
		name = "ConfirmButton",
		text = "Да",
		size = UDim2.new(0.54, -4, 1, 0),
		bgColor = Theme.Colors.Danger,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.darkenColor(Theme.Colors.Danger, 0.25),
		textSize = 16,
		uiIconKey = "icon_coin_rub",
		iconSize = 26,
		cornerRadius = Theme.Radii.Medium,
	})
	confirm.button.AnchorPoint = Vector2.new(1, 0)
	confirm.button.Position = UDim2.fromScale(1, 0)
	confirm.button.ZIndex = 64
	confirm.button.Parent = btnRow

	cancel.button.Activated:Connect(function()
		local cb = activeCancelCallback
		ConfirmModal.hide()
		if cb then
			cb()
		end
	end)

	bg.Activated:Connect(function()
		local cb = activeCancelCallback
		ConfirmModal.hide()
		if cb then
			cb()
		end
	end)

	confirm.button.Activated:Connect(function()
		local cb = activeConfirmCallback
		ConfirmModal.hide()
		if cb then
			cb()
		end
	end)

	backdrop = bg
	cardFrame = card
	cardScale = scale
	titleLabel = tLbl
	highlightChip = hlLbl
	cancelBtn = cancel
	confirmBtn = confirm
end

function ConfirmModal.show(config: ConfirmConfig)
	if not backdrop then
		return
	end

	activeConfirmCallback = config.onConfirm
	activeCancelCallback = config.onCancel

	if titleLabel then
		-- Keep title ultra-short and kid-friendly
		local shortTitle = if string.find(config.title, "продаж") then "Продать?" else config.title
		titleLabel.Text = shortTitle
	end

	if highlightChip then
		if config.highlightText and #config.highlightText > 0 then
			highlightChip.Text = config.highlightText
			highlightChip.Visible = true
		else
			highlightChip.Visible = false
		end
	end

	if cancelBtn then
		cancelBtn.label.Text = config.cancelText or "Нет"
	end

	if confirmBtn then
		local col = config.confirmColor or Theme.Colors.Danger
		local txt = config.confirmText or "Да"
		confirmBtn.label.Text = txt
		confirmBtn.setStyle(col, Theme.readableTextColor(col, Theme.Colors.TextPrimary), Theme.darkenColor(col, 0.25))
	end

	backdrop.Visible = true
	if cardScale then
		cardScale.Scale = 0.90
		TweenService:Create(
			cardScale,
			TweenInfo.new(Theme.Motion.Fast, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		):Play()
	end
end

function ConfirmModal.hide()
	if not backdrop then
		return
	end
	backdrop.Visible = false
	activeConfirmCallback = nil
	activeCancelCallback = nil
end

return ConfirmModal
