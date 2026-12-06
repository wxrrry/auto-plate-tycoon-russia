--!strict
--[[
	ConfirmModal: Reusable confirmation dialog inside the Laptop OS window
	for high-impact actions such as manual plate sales or confirmation prompts.
	Prevents accidental double submissions while awaiting server response.
]]

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local UiWidgets = require(script.Parent:WaitForChild("UiWidgets") :: ModuleScript)

export type ConfirmConfig = {
	title: string,
	message: string,
	highlightText: string?,
	confirmText: string?,
	confirmColor: Color3?,
	onConfirm: () -> (),
}

local ConfirmModal = {}

local backdrop: TextButton? = nil
local modalBox: Frame? = nil
local titleLabel: TextLabel? = nil
local messageLabel: TextLabel? = nil
local highlightLabel: TextLabel? = nil
local cancelBtn: UiWidgets.ButtonHandle? = nil
local confirmBtn: UiWidgets.ButtonHandle? = nil
local activeCallback: (() -> ())? = nil
local busy = false

--- Mounts the hidden confirmation modal inside `parentContainer`.
function ConfirmModal.mount(parentContainer: GuiObject)
	if backdrop then
		return
	end

	local bg = Instance.new("TextButton")
	bg.Name = "ConfirmBackdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
	bg.BackgroundTransparency = 0.35
	bg.Text = ""
	bg.AutoButtonColor = false
	bg.BorderSizePixel = 0
	bg.Visible = false
	bg.ZIndex = 40

	local box = Instance.new("Frame")
	box.Name = "ConfirmBox"
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.5)
	box.Size = UDim2.new(0.88, 0, 0, 0)
	box.AutomaticSize = Enum.AutomaticSize.Y
	box.BackgroundColor3 = Theme.Colors.Surface
	box.BorderSizePixel = 0
	box.ZIndex = 41
	box.Parent = bg

	local sizeCap = Instance.new("UISizeConstraint")
	sizeCap.MaxSize = Vector2.new(400, 340)
	sizeCap.Parent = box

	Theme.addCorner(box, Theme.Radii.Large)
	Theme.addStroke(box, Theme.Colors.BorderLight, 1.5, 0.1)
	Theme.addShadow(box, 0.35)
	Theme.addPadding(box, 16, 18)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 10)
	layout.Parent = box

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 22)
	title.Text = "Подтверждение"
	title.TextColor3 = Theme.Colors.TextPrimary
	title.Font = Theme.Fonts.Bold
	title.TextSize = 16
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.LayoutOrder = 1
	title.ZIndex = 42
	title.Parent = box

	local msg = Instance.new("TextLabel")
	msg.Name = "Message"
	msg.BackgroundTransparency = 1
	msg.Size = UDim2.new(1, 0, 0, 0)
	msg.AutomaticSize = Enum.AutomaticSize.Y
	msg.TextWrapped = true
	msg.Text = ""
	msg.TextColor3 = Theme.Colors.TextSecondary
	msg.Font = Theme.Fonts.Regular
	msg.TextSize = 13
	msg.TextXAlignment = Enum.TextXAlignment.Left
	msg.LayoutOrder = 2
	msg.ZIndex = 42
	msg.Parent = box

	local highlight = Instance.new("TextLabel")
	highlight.Name = "Highlight"
	highlight.BackgroundColor3 = Theme.Colors.SurfaceElevated
	highlight.Size = UDim2.new(1, 0, 0, 36)
	highlight.Text = ""
	highlight.TextColor3 = Theme.Colors.AccentAmber
	highlight.Font = Theme.Fonts.Bold
	highlight.TextSize = 14
	highlight.BorderSizePixel = 0
	highlight.Visible = false
	highlight.LayoutOrder = 3
	highlight.ZIndex = 42
	Theme.addCorner(highlight, Theme.Radii.Small)
	Theme.addStroke(highlight, Theme.Colors.Border, 1, 0.2)
	highlight.Parent = box

	local btnRow = Instance.new("Frame")
	btnRow.Name = "ButtonsRow"
	btnRow.BackgroundTransparency = 1
	btnRow.Size = UDim2.new(1, 0, 0, 44)
	btnRow.LayoutOrder = 4
	btnRow.ZIndex = 42
	btnRow.Parent = box

	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Padding = UDim.new(0, 8)
	rowLayout.Parent = btnRow

	local cancel = UiWidgets.createButton({
		name = "CancelButton",
		text = "Отмена",
		size = UDim2.new(0.48, -4, 1, 0),
		bgColor = Theme.Colors.SurfaceMuted,
		textColor = Theme.Colors.TextSecondary,
		layoutOrder = 1,
	})
	cancel.button.ZIndex = 43
	cancel.button.Parent = btnRow

	local confirm = UiWidgets.createButton({
		name = "ConfirmButton",
		text = "Подтвердить",
		size = UDim2.new(0.52, -4, 1, 0),
		bgColor = Theme.Colors.Success,
		textColor = Theme.Colors.TextDark,
		layoutOrder = 2,
	})
	confirm.button.ZIndex = 43
	confirm.button.Parent = btnRow

	cancel.button.Activated:Connect(function()
		if not busy then
			ConfirmModal.hide()
		end
	end)

	confirm.button.Activated:Connect(function()
		if busy or not activeCallback then
			return
		end
		busy = true
		confirm.setStyle("Выполнение...", Theme.Colors.LockedBg, Theme.Colors.TextMuted, Theme.Colors.Border, false)
		local cb = activeCallback
		activeCallback = nil
		task.spawn(function()
			cb()
			busy = false
			ConfirmModal.hide()
		end)
	end)

	bg.Parent = parentContainer

	backdrop = bg
	modalBox = box
	titleLabel = title
	messageLabel = msg
	highlightLabel = highlight
	cancelBtn = cancel
	confirmBtn = confirm
end

--- Displays the confirmation dialog with the provided config.
function ConfirmModal.show(config: ConfirmConfig)
	if not backdrop or not titleLabel or not messageLabel or not highlightLabel or not confirmBtn then
		return
	end
	busy = false
	activeCallback = config.onConfirm
	titleLabel.Text = config.title
	messageLabel.Text = config.message

	if config.highlightText and #config.highlightText > 0 then
		highlightLabel.Text = config.highlightText
		highlightLabel.Visible = true
	else
		highlightLabel.Visible = false
	end

	local confirmColor = config.confirmColor or Theme.Colors.Success
	confirmBtn.setStyle(
		config.confirmText or "Подтвердить",
		confirmColor,
		Theme.Colors.TextDark,
		confirmColor,
		true
	)

	backdrop.Visible = true
end

--- Hides the confirmation modal and clears pending callback state.
function ConfirmModal.hide()
	activeCallback = nil
	busy = false
	if backdrop then
		backdrop.Visible = false
	end
end

return ConfirmModal
