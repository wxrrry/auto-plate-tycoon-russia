--!strict
local art=require(script.Parent.Parent:WaitForChild("ReferenceArt") :: ModuleScript)
--[[
	BasementWindow: Unified interactive UI for the Garage Basement ("Погреб ГСК"):
	- Tab "Preserves": Lucky Preserves ("Закатки удачи") timed buffs + live cooldowns.
	- Tab "Crates": 4 Collection Crates ("Ящики коллекций", up to 100 matching plates each,
	  locked to 1 criterion: Region, 3 Letters, 3 Digits, Triple Letters, or Triple Digits).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local BasementConfig = require(ConfigFolder:WaitForChild("BasementConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

local UIRoot = script.Parent.Parent
local Theme = require(UIRoot:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = UIRoot:WaitForChild("Components")
local AutoIcons = require(ComponentsFolder:WaitForChild("AutoIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)
local PlateCard = require(ComponentsFolder:WaitForChild("PlateCard") :: ModuleScript)

export type ProfileSnapshot = GameTypes.ProfileSnapshot
export type PlateRecord = GameTypes.PlateRecord
export type CrateRuleKind = GameTypes.CrateRuleKind
export type BasementTab = "Preserves" | "Crates"

export type BasementCallbacks = {
	onCloseRequested: () -> (),
	onActivatePreserve: (preserveId: string) -> (),
	onStorePlate: (crateIndex: number, plateId: string, ruleKind: CrateRuleKind?) -> (),
	onStoreMatching: (crateIndex: number) -> (),
	onWithdrawPlate: (crateIndex: number, plateId: string) -> (),
}

local OPEN_TWEEN = TweenInfo.new(Theme.Motion.Standard, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CLOSE_TWEEN = TweenInfo.new(Theme.Motion.Fast, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local BasementWindow = {}

local screenGui: ScreenGui? = nil
local backdrop: TextButton? = nil
local windowGroup: CanvasGroup? = nil
local uiScale: UIScale? = nil

local titleSubLabel: TextLabel? = nil
local balanceChipLabel: TextLabel? = nil
local statusBanner: Frame? = nil
local statusBannerLabel: TextLabel? = nil

local tabPreservesBtn: UiWidgets.ButtonHandle? = nil
local tabCratesBtn: UiWidgets.ButtonHandle? = nil
local preservesPage: ScrollingFrame? = nil
local cratesPage: ScrollingFrame? = nil

-- Preserves widgets
local activeBuffLabel: TextLabel? = nil
local activeBuffSubLabel: TextLabel? = nil
local setActiveBuffProgress: ((number) -> ())? = nil
local preserveCardHandles: { [string]: { statusLbl: TextLabel, btn: UiWidgets.ButtonHandle } } = {}

-- Crates widgets
local crateTabButtons: { [number]: UiWidgets.ButtonHandle } = {}
local crateHeaderTitleLabel: TextLabel? = nil
local crateHeaderRuleLabel: TextLabel? = nil
local setCrateProgress: ((number) -> ())? = nil
local storeAllMatchingBtn: UiWidgets.ButtonHandle? = nil

local ruleChooserPanel: Frame? = nil
local ruleChooserTitleLabel: TextLabel? = nil
local ruleChooserButtonsHost: Frame? = nil
local depositHintLabel: TextLabel? = nil
local depositGrid: Frame? = nil
local depositEmptyLabel: TextLabel? = nil
local storedCountHeaderLabel: TextLabel? = nil
local storedGrid: Frame? = nil
local storedEmptyLabel: TextLabel? = nil

local callbacks: BasementCallbacks? = nil
local activeTab: BasementTab = "Preserves"
local activeCrateIndex = 1
local selectedSeedPlateId: string? = nil
local isVisibleState = false
local lastCratesKey = ""
local lastCachedSnapshot: ProfileSnapshot? = nil
local lastCachedBusy = false
local unbindViewport: (() -> ())? = nil

local function formatMmSs(totalSeconds: number): string
	local clamped = math.max(0, math.floor(totalSeconds))
	return string.format("%02d:%02d", math.floor(clamped / 60), clamped % 60)
end

local function clearGridChildren(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function findPlateById(plates: { PlateRecord }, plateId: string?): PlateRecord?
	if not plateId then
		return nil
	end
	for _, p in plates do
		if p.id == plateId then
			return p
		end
	end
	return nil
end

local StoreLayout=require(ComponentsFolder:WaitForChild("StoreLayout") :: ModuleScript)
local function applyTabSelection()
	if preservesPage then
		preservesPage.Visible = (activeTab == "Preserves")
	end
	if cratesPage then
		cratesPage.Visible = (activeTab == "Crates")
	end
	if tabPreservesBtn then
		local sel = (activeTab == "Preserves")
		tabPreservesBtn.setStyle(
			"Закатки удачи",
			if sel then Theme.Colors.AccentAmber else Theme.Colors.SurfaceMuted,
			if sel then Theme.Colors.TextDark else Theme.Colors.TextSecondary,
			if sel then Theme.Colors.AccentAmber else Theme.Colors.Border,
			true
		)
	end
	if tabCratesBtn then
		local sel = (activeTab == "Crates")
		tabCratesBtn.setStyle(
			"Ящики коллекций",
			if sel then Theme.Colors.Primary else Theme.Colors.SurfaceMuted,
			if sel then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary,
			if sel then Theme.Colors.Info else Theme.Colors.Border,
			true
		)
	end
end

--- Shows a brief inline status banner inside the basement window.
function BasementWindow.showStatusMessage(text: string, isError: boolean?)
	if not statusBanner or not statusBannerLabel then
		return
	end
	local stroke = statusBanner:FindFirstChildOfClass("UIStroke")
	if isError then
		statusBanner.BackgroundColor3 = Theme.Colors.DangerBg
		statusBannerLabel.TextColor3 = Theme.Colors.Danger
		if stroke then
			stroke.Color = Theme.Colors.Danger
		end
	else
		statusBanner.BackgroundColor3 = Theme.Colors.SuccessBg
		statusBannerLabel.TextColor3 = Theme.Colors.Success
		if stroke then
			stroke.Color = Theme.Colors.Success
		end
	end
	statusBannerLabel.Text = text
	statusBanner.Visible = true
end

function BasementWindow.clearStatusMessage()
	if statusBanner then
		statusBanner.Visible = false
	end
end

local function renderPreservesTab(snapshot: ProfileSnapshot, isBusy: boolean)
	local now = os.time()
	local buffs = snapshot.cellarBuffs
	local activeSpec = if buffs and buffs.activeId and (buffs.expiresAt or 0) > now
		then BasementConfig.getPreserve(buffs.activeId)
		else nil

	if activeBuffLabel and activeBuffSubLabel and setActiveBuffProgress then
		if activeSpec and buffs then
			local rem = math.max(0, buffs.expiresAt - now)
			activeBuffLabel.Text = `Активно: {activeSpec.title}  ·  осталось {formatMmSs(rem)}`
			activeBuffLabel.TextColor3 = activeSpec.jarColor
			activeBuffSubLabel.Text = activeSpec.effectSummary
			setActiveBuffProgress(rem / math.max(1, activeSpec.durationSeconds))
		else
			activeBuffLabel.Text = "Активная закатка не выбрана"
			activeBuffLabel.TextColor3 = Theme.Colors.TextSecondary
			activeBuffSubLabel.Text = "Выберите любую банку ниже, чтобы получить бонус к удаче, скорости или ценам продаж."
			setActiveBuffProgress(0)
		end
	end

	for _, preserveId in BasementConfig.PRESERVE_ORDER do
		local spec = BasementConfig.getPreserve(preserveId)
		local handle = preserveCardHandles[preserveId]
		if spec and handle then
			local cooldownUntil = if buffs and buffs.cooldowns then (buffs.cooldowns[preserveId] or 0) else 0
			local cdRem = math.max(0, cooldownUntil - now)
			local isActiveThis = activeSpec ~= nil and activeSpec.id == preserveId
			local activeRem = if isActiveThis and buffs then math.max(0, buffs.expiresAt - now) else 0

			if isActiveThis then
				handle.statusLbl.Text = `АКТИВНА СЕЙЧАС · {formatMmSs(activeRem)}`
				handle.statusLbl.TextColor3 = Theme.Colors.Success
			elseif cdRem > 0 then
				handle.statusLbl.Text = `Перезарядка · осталось {formatMmSs(cdRem)}`
				handle.statusLbl.TextColor3 = Theme.Colors.Warning
			else
				handle.statusLbl.Text = `Длительность: {formatMmSs(spec.durationSeconds)} · Готова к открытию`
				handle.statusLbl.TextColor3 = Theme.Colors.TextMuted
			end

			if isBusy then
				handle.btn.setStyle("Выполнение...", Theme.Colors.SurfaceElevated, Theme.Colors.TextMuted, Theme.Colors.Border, false)
			elseif cdRem > 0 then
				handle.btn.setStyle(
					`Остывает ({formatMmSs(cdRem)})`,
					Theme.Colors.LockedBg,
					Theme.Colors.TextMuted,
					Theme.Colors.Border,
					false
				)
			elseif snapshot.balance < spec.cost then
				handle.btn.setStyle(
					`Нужно {Theme.formatCurrency(spec.cost)}`,
					Theme.Colors.DangerBg,
					Theme.Colors.Danger,
					Theme.Colors.Danger,
					false
				)
			else
				handle.btn.setStyle(
					`Открыть закатку · {Theme.formatCurrency(spec.cost)}`,
					spec.jarColor,
					Theme.readableTextColor(spec.jarColor, Theme.Colors.TextDark),
					spec.jarColor,
					true
				)
			end
		end
	end
end

local function canDeposit(snapshot:ProfileSnapshot,p:PlateRecord):boolean
	if p.placement then return false end
	for _,id in snapshot.drive.mounts do if p.id==id then return false end end
	return true
end
local function buildCratesRenderKey(snapshot: ProfileSnapshot, isBusy: boolean): string
	local parts = {
		tostring(activeCrateIndex),
		tostring(selectedSeedPlateId or ""),
		tostring(isBusy),
		tostring(#snapshot.plates),
	}
	for idx = 1, ProfileConfig.MAX_BASEMENT_CRATES do
		local c = snapshot.basementCrates[tostring(idx)]
		if c then
			local rStr = if c.rule then `{c.rule.kind}:{c.rule.value}` else "none"
			table.insert(parts, `{idx}={rStr}:{#c.plates}`)
		end
	end
	for _, p in snapshot.plates do
		if canDeposit(snapshot,p) then
			table.insert(parts, p.id)
		end
	end
	local currentCrate = snapshot.basementCrates[tostring(activeCrateIndex)]
	if currentCrate then
		for _, p in currentCrate.plates do
			table.insert(parts, p.id)
		end
	end
	return table.concat(parts, "|")
end

local function renderCratesTab(snapshot: ProfileSnapshot, isBusy: boolean)
	-- Update selector buttons cleanly every time
	for idx = 1, ProfileConfig.MAX_BASEMENT_CRATES do
		local btn = crateTabButtons[idx]
		local crate = snapshot.basementCrates[tostring(idx)]
		if btn then
			local count = if crate then #crate.plates else 0
			local shortRule, _ = BasementConfig.describeRule(if crate then crate.rule else nil)
			local isSel = (idx == activeCrateIndex)
			btn.setStyle(
				`Ящик №{idx}\n{shortRule} ({count}/100)`,
				if isSel then Theme.Colors.Primary else Theme.Colors.SurfaceMuted,
				if isSel then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary,
				if isSel then Theme.Colors.AccentAmber else Theme.Colors.Border,
				true
			)
		end
	end

	local nextKey = buildCratesRenderKey(snapshot, isBusy)
	if nextKey == lastCratesKey then
		return
	end
	lastCratesKey = nextKey

	local crate = snapshot.basementCrates[tostring(activeCrateIndex)] or { rule = nil, plates = {} }
	local crateCount = #crate.plates
	local shortRule, fullRule = BasementConfig.describeRule(crate.rule)

	if crateHeaderTitleLabel then
		crateHeaderTitleLabel.Text = `Ящик коллекций №{activeCrateIndex}  ·  {crateCount} / {BasementConfig.MAX_PLATES_PER_CRATE} номеров ({shortRule})`
	end
	if crateHeaderRuleLabel then
		crateHeaderRuleLabel.Text = fullRule
	end
	if setCrateProgress then
		setCrateProgress(crateCount / math.max(1, BasementConfig.MAX_PLATES_PER_CRATE))
	end

	-- Collect unplaced inventory plates
	local unplacedPlates: { PlateRecord } = {}
	for i = #snapshot.plates, 1, -1 do
		local p = snapshot.plates[i]
		if canDeposit(snapshot,p) then
			table.insert(unplacedPlates, p)
		end
	end

	-- Matching plates for non-empty locked crate
	local matchingPlates: { PlateRecord } = {}
	if crate.rule then
		for _, p in unplacedPlates do
			if BasementConfig.doesPlateMatchRule(p, crate.rule) then
				table.insert(matchingPlates, p)
			end
		end
	end

	if storeAllMatchingBtn then
		if crate.rule == nil then
			storeAllMatchingBtn.button.Visible = false
		elseif crateCount >= BasementConfig.MAX_PLATES_PER_CRATE then
			storeAllMatchingBtn.button.Visible = true
			storeAllMatchingBtn.setStyle("Ящик заполнен (100/100)", Theme.Colors.LockedBg, Theme.Colors.TextMuted, Theme.Colors.Border, false)
		elseif #matchingPlates == 0 then
			storeAllMatchingBtn.button.Visible = true
			storeAllMatchingBtn.setStyle("Подходящих на складе нет", Theme.Colors.SurfaceMuted, Theme.Colors.TextMuted, Theme.Colors.Border, false)
		else
			local room = BasementConfig.MAX_PLATES_PER_CRATE - crateCount
			local willMove = math.min(room, #matchingPlates)
			storeAllMatchingBtn.button.Visible = true
			storeAllMatchingBtn.setStyle(
				`Сложить все подходящие (+{willMove} шт.)`,
				Theme.Colors.Success,
				Theme.Colors.TextDark,
				Theme.Colors.Success,
				not isBusy
			)
		end
	end

	-- Populate Deposit Grid & Empty-Crate Seed Rule Chooser
	if depositGrid and depositEmptyLabel and depositHintLabel and ruleChooserPanel and ruleChooserTitleLabel and ruleChooserButtonsHost then
		clearGridChildren(depositGrid)
		clearGridChildren(ruleChooserButtonsHost)

		if crate.rule ~= nil then
			selectedSeedPlateId = nil
			ruleChooserPanel.Visible = false
			depositHintLabel.Text = `Подходящие номера со склада ({#matchingPlates} шт. · нажмите на номер, чтобы убрать в ящик):`

			if #matchingPlates == 0 then
				depositEmptyLabel.Text = "Нет подходящих свободных номеров на складе (номера со стеллажа или стены нужно сначала убрать на склад)."
				depositEmptyLabel.Visible = true
			else
				depositEmptyLabel.Visible = false
				for idx, plate in matchingPlates do
					local card, _ = PlateCard.create({
						plate = plate,
						statusText = if isBusy then "Занято" else "+ В ящик",
						statusColor = Theme.Colors.Success,
						compact = true,
						layoutOrder = idx,
						onClick = function(clickedPlate: PlateRecord)
							if callbacks and not isBusy then
								callbacks.onStorePlate(activeCrateIndex, clickedPlate.id, nil)
							end
						end,
					})
					card.Parent = depositGrid
				end
			end
		else
			depositHintLabel.Text = `Свободные номера на складе ({#unplacedPlates} шт. · выберите первый номер для создания коллекции):`
			local seedPlate = findPlateById(unplacedPlates, selectedSeedPlateId)
			if not seedPlate then
				selectedSeedPlateId = nil
				ruleChooserPanel.Visible = false
			else
				ruleChooserPanel.Visible = true
				local fullText = PlateFormatter.formatFull(seedPlate.letters, seedPlate.digits, seedPlate.region)
				ruleChooserTitleLabel.Text = `Выбран {fullText} — по какому правилу собирать этот ящик?`

				local ruleChoices: { { kind: CrateRuleKind, label: string, color: Color3 } } = {
					{ kind = "Region", label = `1 регион: {seedPlate.region}`, color = Theme.Colors.Primary },
					{ kind = "Letters", label = `3 буквы: {seedPlate.letters}`, color = Theme.Colors.Info },
					{ kind = "Digits", label = `3 цифры: {seedPlate.digits}`, color = Theme.Colors.AccentAmber },
				}
				if BasementConfig.isTripleLetters(seedPlate.letters) then
					table.insert(ruleChoices, { kind = "TripleLetters", label = "Все 3 один. буквы", color = Theme.Colors.Success })
				end
				if BasementConfig.isTripleDigits(seedPlate.digits) then
					table.insert(ruleChoices, { kind = "TripleDigits", label = "Все 3 один. цифры", color = Theme.Colors.Success })
				end

				for rIdx, choice in ruleChoices do
					local rBtn = UiWidgets.createButton({
						name = `RuleChoice_{choice.kind}`,
						text = choice.label,
						size = UDim2.fromOffset(172, Theme.Layout.Touch),
						bgColor = choice.color,
						textColor = Theme.readableTextColor(choice.color, Theme.Colors.TextDark),
						borderColor = choice.color,
						textSize = 12,
						layoutOrder = rIdx,
					})
					rBtn.button.Activated:Connect(function()
						if callbacks and seedPlate and not isBusy then
							local chosenId = seedPlate.id
							selectedSeedPlateId = nil
							callbacks.onStorePlate(activeCrateIndex, chosenId, choice.kind)
						end
					end)
					rBtn.button.Parent = ruleChooserButtonsHost
				end
			end

			if #unplacedPlates == 0 then
				depositEmptyLabel.Text = "На складе нет свободных номеров (снимите номер со стеллажа/стены или выбейте новый)."
				depositEmptyLabel.Visible = true
			else
				depositEmptyLabel.Visible = false
				for idx, plate in unplacedPlates do
					local isSel = (plate.id == selectedSeedPlateId)
					local card, _ = PlateCard.create({
						plate = plate,
						statusText = if isSel then "Выбран" else "Выбрать",
						statusColor = if isSel then Theme.Colors.AccentAmber else Theme.Colors.Info,
						selected = isSel,
						compact = true,
						layoutOrder = idx,
						onClick = function(clickedPlate: PlateRecord)
							selectedSeedPlateId = if selectedSeedPlateId == clickedPlate.id then nil else clickedPlate.id
							lastCratesKey = ""
							if lastCachedSnapshot then
								renderCratesTab(lastCachedSnapshot, lastCachedBusy)
							end
						end,
					})
					card.Parent = depositGrid
				end
			end
		end
	end

	-- Populate Stored Plates Grid
	if storedCountHeaderLabel and storedGrid and storedEmptyLabel then
		storedCountHeaderLabel.Text = `Содержимое ящика №{activeCrateIndex} ({crateCount} / {BasementConfig.MAX_PLATES_PER_CRATE} шт.) — нажмите на номер, чтобы вернуть на склад:`
		clearGridChildren(storedGrid)

		if crateCount == 0 then
			storedEmptyLabel.Visible = true
		else
			storedEmptyLabel.Visible = false
			for idx = crateCount, 1, -1 do
				local plate = crate.plates[idx]
				local card, _ = PlateCard.create({
					plate = plate,
					statusText = if isBusy then "Занято" else "На склад",
					statusColor = Theme.Colors.Warning,
					compact = true,
					showApproxPrice = false,
					layoutOrder = crateCount - idx + 1,
					onClick = function(clickedPlate: PlateRecord)
						if callbacks and not isBusy then
							callbacks.onWithdrawPlate(activeCrateIndex, clickedPlate.id)
						end
					end,
				})
				card.Parent = storedGrid
			end
		end
	end
end

--- Mounts the BasementWindow UI lazily on LocalPlayer.PlayerGui.
function BasementWindow.mount(cbs: BasementCallbacks)
	callbacks = cbs
	if screenGui then
		return
	end

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "BasementWindowGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 22
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false

	local bgDismiss = Instance.new("TextButton")
	bgDismiss.Name = "Backdrop"
	bgDismiss.Size = UDim2.fromScale(1, 1)
	bgDismiss.BackgroundColor3 = Color3.new(0, 0, 0)
	bgDismiss.BackgroundTransparency = 0.42
	bgDismiss.BorderSizePixel = 0
	bgDismiss.Text = ""
	bgDismiss.AutoButtonColor = false
	bgDismiss.Parent = gui
	bgDismiss.Activated:Connect(function()
		if callbacks then
			callbacks.onCloseRequested()
		end
	end)

	local win = Instance.new("CanvasGroup")
	win.Name = "BasementShell"
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.5)
	win.Size = UDim2.new(0.88, 0, 0.86, 0)
	win.BackgroundColor3 = Theme.Colors.Background
	win.BorderSizePixel = 0
	win.GroupTransparency = 0
	win.ZIndex = 2
	win.Parent = gui

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.zero
	sizeConstraint.MaxSize = Vector2.new(1060, 740)
	sizeConstraint.Parent = win

	local scale = Instance.new("UIScale")
	scale.Parent = win
	uiScale = scale

	Theme.addCorner(win, Theme.Radii.Large)
	Theme.addStroke(win, Theme.Colors.BorderLight, 1.5, 0.1)

	-- Top Header
	local topbar = Instance.new("Frame")
	topbar.Name = "Topbar"
	topbar.Size = UDim2.new(1, 0, 0, 56)
	topbar.BackgroundColor3 = Theme.Colors.Surface
	topbar.BorderSizePixel = 0
	topbar.Parent = win

	local accentLine = Instance.new("Frame")
	accentLine.Size = UDim2.new(1, 0, 0, 2)
	accentLine.BackgroundColor3 = Theme.Colors.AccentAmber
	accentLine.BorderSizePixel = 0
	accentLine.Parent = topbar

	local iconBadge = Instance.new("Frame")
	iconBadge.Size = UDim2.fromOffset(32, 32)
	iconBadge.Position = UDim2.fromOffset(14, 12)
	iconBadge.BackgroundColor3 = Theme.Colors.WarningBg
	iconBadge.BorderSizePixel = 0
	Theme.addCorner(iconBadge, Theme.Radii.Small)
	Theme.addStroke(iconBadge, Theme.Colors.AccentAmber, 1, 0.2)
	iconBadge.Parent = topbar

	local gIcon = AutoIcons.create("Garage", 20, Theme.Colors.AccentAmber)
	gIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	gIcon.Position = UDim2.fromScale(0.5, 0.5)
	gIcon.Parent = iconBadge
	gIcon.Visible=art(iconBadge,"crate",0,0,32,32,4)==nil

	local titleLbl = Instance.new("TextLabel")
	titleLbl.BackgroundTransparency = 1
	titleLbl.Position = UDim2.fromOffset(56, 8)
	titleLbl.Size = UDim2.fromOffset(220, 20)
	titleLbl.Font = Theme.Fonts.Display
	titleLbl.Text = "ПОДВАЛ ГСК"
	titleLbl.TextColor3 = Theme.Colors.TextPrimary
	titleLbl.TextSize = Theme.Type.Action
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.Parent = topbar

	local subLbl = Instance.new("TextLabel")
	subLbl.BackgroundTransparency = 1
	subLbl.Position = UDim2.fromOffset(56, 28)
	subLbl.Size = UDim2.fromOffset(220, 16)
	subLbl.Font = Theme.Fonts.Regular
	subLbl.Text = "Закатки удачи и ящики коллекций"
	subLbl.TextColor3 = Theme.Colors.TextMuted
	subLbl.TextSize = 11
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.Parent = topbar
	titleSubLabel = subLbl

	local tabRow = Instance.new("Frame")
	tabRow.BackgroundTransparency = 1
	tabRow.AnchorPoint = Vector2.new(0.5, 0.5)
	tabRow.Position = UDim2.new(0.5, 20, 0.5, 1)
	tabRow.Size = UDim2.fromOffset(316, 34)
	tabRow.Parent = topbar

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabRow

	local pTabBtn = UiWidgets.createButton({
		name = "TabPreserves",
		text = "Закатки удачи",
		size = UDim2.fromOffset(146, 34),
		textSize = 12,
		layoutOrder = 1,
	})
	pTabBtn.button.Activated:Connect(function()
		activeTab = "Preserves"
		applyTabSelection()
		if lastCachedSnapshot then
			BasementWindow.render(lastCachedSnapshot, lastCachedBusy)
		end
	end)
	pTabBtn.button.Parent = tabRow
	tabPreservesBtn = pTabBtn

	local cTabBtn = UiWidgets.createButton({
		name = "TabCrates",
		text = "Ящики коллекций",
		size = UDim2.fromOffset(162, 34),
		textSize = 12,
		layoutOrder = 2,
	})
	cTabBtn.button.Activated:Connect(function()
		activeTab = "Crates"
		applyTabSelection()
		if lastCachedSnapshot then
			BasementWindow.render(lastCachedSnapshot, lastCachedBusy)
		end
	end)
	cTabBtn.button.Parent = tabRow
	tabCratesBtn = cTabBtn

	local rightUtility = Instance.new("Frame")
	rightUtility.BackgroundTransparency = 1
	rightUtility.AnchorPoint = Vector2.new(1, 0.5)
	rightUtility.Position = UDim2.new(1, -14, 0.5, 1)
	rightUtility.Size = UDim2.fromOffset(230, 34)
	rightUtility.Parent = topbar

	local rUtilLayout = Instance.new("UIListLayout")
	rUtilLayout.FillDirection = Enum.FillDirection.Horizontal
	rUtilLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rUtilLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rUtilLayout.Padding = UDim.new(0, 8)
	rUtilLayout.Parent = rightUtility

	local balChip = Instance.new("Frame")
	balChip.AutomaticSize = Enum.AutomaticSize.X
	balChip.Size = UDim2.fromOffset(0, 30)
	balChip.BackgroundColor3 = Theme.Colors.SurfaceElevated
	balChip.BorderSizePixel = 0
	balChip.LayoutOrder = 1
	Theme.addCorner(balChip, Theme.Radii.Small)
	Theme.addStroke(balChip, Theme.Colors.AccentAmber, 1, 0.25)
	Theme.addPadding(balChip, 2, 10)
	balChip.Parent = rightUtility

	local balLbl = Instance.new("TextLabel")
	balLbl.BackgroundTransparency = 1
	balLbl.AutomaticSize = Enum.AutomaticSize.X
	balLbl.Size = UDim2.fromScale(0, 1)
	balLbl.Font = Theme.Fonts.Bold
	balLbl.Text = "0 ₽"
	balLbl.TextColor3 = Theme.Colors.AccentAmber
	balLbl.TextSize = 12
	balLbl.Parent = balChip
	balanceChipLabel = balLbl

	local closeBtn = UiWidgets.createButton({
		name = "CloseButton",
		text = "X",
		size = UDim2.fromOffset(88, 30),
		bgColor = Theme.Colors.Danger,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.Danger,
		textSize = 12,
		layoutOrder = 2,
	})
	closeBtn.button.Activated:Connect(function()
		if callbacks then
			callbacks.onCloseRequested()
		end
	end)
	closeBtn.button.Parent = rightUtility

	-- Inline status banner
	local sBanner = Instance.new("Frame")
	sBanner.BackgroundColor3 = Theme.Colors.InfoBg
	sBanner.BorderSizePixel = 0
	sBanner.Position = UDim2.new(0, 16, 0, 62)
	sBanner.Size = UDim2.new(1, -32, 0, 28)
	sBanner.Visible = false
	Theme.addCorner(sBanner, Theme.Radii.Small)
	Theme.addStroke(sBanner, Theme.Colors.Info, 1, 0.2)
	Theme.addPadding(sBanner, 2, 12)
	sBanner.Parent = win

	local sBannerLbl = Instance.new("TextLabel")
	sBannerLbl.BackgroundTransparency = 1
	sBannerLbl.Size = UDim2.fromScale(1, 1)
	sBannerLbl.Font = Theme.Fonts.SemiBold
	sBannerLbl.TextSize = 12
	sBannerLbl.TextXAlignment = Enum.TextXAlignment.Left
	sBannerLbl.TextWrapped=true
	sBannerLbl.Parent = sBanner
	statusBanner = sBanner
	statusBannerLabel = sBannerLbl

	local contentHost = Instance.new("Frame")
	contentHost.Name = "ContentHost"
	contentHost.BackgroundTransparency = 1
	contentHost.Position = UDim2.fromOffset(0, 60)
	contentHost.Size = UDim2.new(1, 0, 1, -60)
	contentHost.Parent = win

	local function createScrollPage(name: string): ScrollingFrame
		local sc = Instance.new("ScrollingFrame")
		sc.Name = name
		sc.BackgroundTransparency = 1
		sc.BorderSizePixel = 0
		sc.Size = UDim2.fromScale(1, 1)
		sc.CanvasSize = UDim2.fromOffset(0, 0)
		sc.AutomaticCanvasSize = Enum.AutomaticSize.Y
		sc.ScrollBarThickness = 6
		sc.ScrollBarImageColor3 = Theme.Colors.BorderLight
		Theme.addPadding(sc, Theme.Layout.Margin, Theme.Layout.Margin)

		local lay = Instance.new("UIListLayout")
		lay.FillDirection = Enum.FillDirection.Vertical
		lay.Padding = UDim.new(0, 12)
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		lay.Parent = sc

		sc.Parent = contentHost
		return sc
	end

	-- === TAB 1: PRESERVES ===
	local pScroll = createScrollPage("PreservesPage")
	preservesPage = pScroll
	StoreLayout.banner(pScroll,"cellar","ЗАПАСЫ УДАЧИ")

	local buffCard, buffBody = UiWidgets.createSectionCard(
		"ActivePreserveCard",
		"Текущая закатка удачи",
		1,
		"Бафф действует во время круток и продаж номеров наверху",
		"Turbo",
		Theme.Colors.AccentAmber
	)
	buffCard.Parent = pScroll

	local aLbl = Instance.new("TextLabel")
	aLbl.BackgroundTransparency = 1
	aLbl.Size = UDim2.new(1, 0, 0, 22)
	aLbl.Font = Theme.Fonts.Bold
	aLbl.TextSize = 14
	aLbl.TextXAlignment = Enum.TextXAlignment.Left
	aLbl.Text = "Нет активной закатки"
	aLbl.LayoutOrder = 1
	aLbl.Parent = buffBody
	activeBuffLabel = aLbl

	local aSub = Instance.new("TextLabel")
	aSub.BackgroundTransparency = 1
	aSub.AutomaticSize = Enum.AutomaticSize.Y
	aSub.Size = UDim2.new(1, 0, 0, 18)
	aSub.Font = Theme.Fonts.Regular
	aSub.TextSize = 12
	aSub.TextColor3 = Theme.Colors.TextSecondary
	aSub.TextWrapped = true
	aSub.TextXAlignment = Enum.TextXAlignment.Left
	aSub.Text = ""
	aSub.LayoutOrder = 2
	aSub.Parent = buffBody
	activeBuffSubLabel = aSub

	local buffProgTrack, setBuffProg = UiWidgets.createProgressBar("BuffProg", 8, Theme.Colors.AccentAmber)
	buffProgTrack.LayoutOrder = 3
	buffProgTrack.Parent = buffBody
	setActiveBuffProgress = setBuffProg

	local shelfCard, shelfBody = UiWidgets.createSectionCard(
		"PreserveShelfCard",
		"Полка погреба (4 рецепта)",
		2,
		"Нажмите на подходящую банку, чтобы открыть её в этой сессии",
		"Key",
		Theme.Colors.Success
	)
	shelfCard.Parent = pScroll

	local shelfGrid = Instance.new("Frame")
	shelfGrid.BackgroundTransparency = 1
	shelfGrid.AutomaticSize = Enum.AutomaticSize.Y
	shelfGrid.Size = UDim2.new(1, 0, 0, 0)
	shelfGrid.LayoutOrder = 1
	shelfGrid.Parent = shelfBody

	local shelfGridLayout = Instance.new("UIGridLayout")
	shelfGridLayout.CellSize = UDim2.fromOffset(390, 152)
	shelfGridLayout.CellPadding = UDim2.fromOffset(10, 10)
	shelfGridLayout.HorizontalAlignment=Enum.HorizontalAlignment.Center
	shelfGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	shelfGridLayout.Parent = shelfGrid

	for idx, preserveId in BasementConfig.PRESERVE_ORDER do
		local spec = BasementConfig.getPreserve(preserveId)
		if not spec then
			continue
		end

		local card = Instance.new("Frame")
		card.Name = `PreserveCard_{preserveId}`
		card.BackgroundColor3 = Theme.Colors.SurfaceElevated
		card.BorderSizePixel = 0
		card.LayoutOrder = idx
		Theme.addCorner(card, Theme.Radii.Medium)
		Theme.addStroke(card, spec.jarColor, 1.4, 0.25)
		Theme.addPadding(card, 12, 14)
		card.Parent = shelfGrid

		art(card,"cellar",0,0,96,46,3)
		local stripe=Instance.new("Frame")
		stripe.Size=UDim2.new(1,0,0,2)
		stripe.Position=UDim2.fromOffset(0,50)
		stripe.BackgroundColor3=spec.jarColor
		stripe.BorderSizePixel=0
		stripe.Parent=card

		local jTitle = Instance.new("TextLabel")
		jTitle.BackgroundTransparency = 1
		jTitle.Position = UDim2.fromOffset(100, 0)
		jTitle.Size = UDim2.new(1,-100,0,22)
		jTitle.TextScaled=true
		local titleCap=Instance.new("UITextSizeConstraint",jTitle)
		titleCap.MaxTextSize=Theme.Type.Action
		jTitle.Font = Theme.Fonts.Bold
		jTitle.Text = spec.title
		jTitle.TextColor3 = Theme.Colors.TextPrimary
		jTitle.TextSize = 14
		jTitle.TextXAlignment = Enum.TextXAlignment.Left
		jTitle.Parent = card

		local jSub = Instance.new("TextLabel")
		jSub.BackgroundTransparency = 1
		jSub.Position = UDim2.fromOffset(100, 22)
		jSub.Size = UDim2.new(1,-100,0,26)
		jSub.TextWrapped=true
		jSub.Font = Theme.Fonts.Regular
		jSub.Text = spec.subtitle
		jSub.TextColor3 = Theme.Colors.TextMuted
		jSub.TextSize = 11
		jSub.TextXAlignment = Enum.TextXAlignment.Left
		jSub.Parent = card

		local jEffect = Instance.new("TextLabel")
		jEffect.BackgroundTransparency = 1
		jEffect.Position = UDim2.fromOffset(0, 58)
		jEffect.Size = UDim2.new(1, 0, 0, 32)
		jEffect.Font = Theme.Fonts.SemiBold
		jEffect.Text = spec.effectSummary
		jEffect.TextColor3 = Theme.Colors.TextSecondary
		jEffect.TextSize = 12
		jEffect.TextWrapped = true
		jEffect.TextXAlignment = Enum.TextXAlignment.Left
		jEffect.TextYAlignment = Enum.TextYAlignment.Top
		jEffect.Parent = card

		local jStatus = Instance.new("TextLabel")
		jStatus.BackgroundTransparency = 1
		jStatus.Position = UDim2.fromOffset(0, 94)
		jStatus.Size = UDim2.new(1,0,0,28)
		jStatus.TextWrapped=true
		jStatus.Font = Theme.Fonts.Bold
		jStatus.Text = ""
		jStatus.TextSize = 11
		jStatus.TextXAlignment = Enum.TextXAlignment.Left
		jStatus.Parent = card

		local jBtn = UiWidgets.createButton({
			name = `Activate_{preserveId}`,
			text = `Открыть · {Theme.formatCurrency(spec.cost)}`,
			size = UDim2.new(1,0,0,Theme.Layout.Touch),
			bgColor = spec.jarColor,
			textColor = Theme.readableTextColor(spec.jarColor, Theme.Colors.TextDark),
			borderColor = spec.jarColor,
			textSize = 12,
		})
		jBtn.button.Position = UDim2.new(0,0,1,-Theme.Layout.Touch)
		jBtn.button.Activated:Connect(function()
			if callbacks and not lastCachedBusy then
				callbacks.onActivatePreserve(preserveId)
			end
		end)
		jBtn.button.Parent = card

		preserveCardHandles[preserveId] = {
			statusLbl = jStatus,
			btn = jBtn,
		}
	end

	-- === TAB 2: COLLECTION CRATES ===
	local cScroll = createScrollPage("CratesPage")
	cratesPage = cScroll

	local selectorRow = Instance.new("Frame")
	selectorRow.Name = "CrateSelectorRow"
	selectorRow.BackgroundTransparency = 1
	selectorRow.AutomaticSize = Enum.AutomaticSize.Y
	selectorRow.Size = UDim2.new(1, 0, 0, 0)
	selectorRow.LayoutOrder = 1
	selectorRow.Parent = cScroll

	local selGrid = Instance.new("UIGridLayout")
	selGrid.CellSize = UDim2.fromOffset(200, 48)
	selGrid.CellPadding = UDim2.fromOffset(8, 8)
	selGrid.HorizontalAlignment=Enum.HorizontalAlignment.Center
	selGrid.SortOrder = Enum.SortOrder.LayoutOrder
	selGrid.Parent = selectorRow

	for idx = 1, ProfileConfig.MAX_BASEMENT_CRATES do
		local cBtn = UiWidgets.createButton({
			name = `CrateTab_{idx}`,
			text = `Ящик №{idx}\nПУСТОЙ (0/100)`,
			size = UDim2.fromOffset(200, 48),
			bgColor = Theme.Colors.SurfaceMuted,
			textColor = Theme.Colors.TextSecondary,
			borderColor = Theme.Colors.Border,
			textSize = 11,
			layoutOrder = idx,
		})
		cBtn.button.Activated:Connect(function()
			activeCrateIndex = idx
			selectedSeedPlateId = nil
			lastCratesKey = ""
			if lastCachedSnapshot then
				renderCratesTab(lastCachedSnapshot, lastCachedBusy)
			end
		end)
		cBtn.button.Parent = selectorRow
		crateTabButtons[idx] = cBtn
	end

	local crateInfoCard, crateInfoBody = UiWidgets.createSectionCard(
		"SelectedCrateCard",
		nil,
		2,
		nil,
		nil,
		Theme.Colors.AccentAmber
	)
	crateInfoCard.Parent = cScroll

	local chTitle = Instance.new("TextLabel")
	chTitle.BackgroundTransparency = 1
	chTitle.Size = UDim2.new(1, 0, 0, 22)
	chTitle.Font = Theme.Fonts.Bold
	chTitle.TextColor3 = Theme.Colors.TextPrimary
	chTitle.TextSize = 15
	chTitle.TextXAlignment = Enum.TextXAlignment.Left
	chTitle.LayoutOrder = 1
	chTitle.Parent = crateInfoBody
	crateHeaderTitleLabel = chTitle

	local chRule = Instance.new("TextLabel")
	chRule.BackgroundTransparency = 1
	chRule.AutomaticSize = Enum.AutomaticSize.Y
	chRule.Size = UDim2.new(1, 0, 0, 18)
	chRule.Font = Theme.Fonts.SemiBold
	chRule.TextColor3 = Theme.Colors.AccentAmber
	chRule.TextSize = 12
	chRule.TextWrapped = true
	chRule.TextXAlignment = Enum.TextXAlignment.Left
	chRule.LayoutOrder = 2
	chRule.Parent = crateInfoBody
	crateHeaderRuleLabel = chRule

	local cProg, setCProg = UiWidgets.createProgressBar("CrateProg", 8, Theme.Colors.Primary)
	cProg.LayoutOrder = 3
	cProg.Parent = crateInfoBody
	setCrateProgress = setCProg

	local batchBtn = UiWidgets.createButton({
		name = "StoreAllMatchingButton",
		text = "Сложить все подходящие со склада",
		size = UDim2.new(1, 0, 0, Theme.Layout.Touch),
		bgColor = Theme.Colors.Success,
		textColor = Theme.Colors.TextDark,
		borderColor = Theme.Colors.Success,
		textSize = 12,
		layoutOrder = 4,
	})
	batchBtn.button.Activated:Connect(function()
		if callbacks and not lastCachedBusy then
			callbacks.onStoreMatching(activeCrateIndex)
		end
	end)
	batchBtn.button.Parent = crateInfoBody
	storeAllMatchingBtn = batchBtn

	-- Deposit Card
	local depCard, depBody = UiWidgets.createSectionCard(
		"CrateDepositCard",
		"Положить номера со склада в этот ящик",
		3,
		"В один ящик помещается до 100 номеров строго по одному критерию",
		"Plate",
		Theme.Colors.Success
	)
	depCard.Parent = cScroll

	local rPanel = Instance.new("Frame")
	rPanel.Name = "RuleChooserPanel"
	rPanel.BackgroundColor3 = Theme.Colors.SurfaceElevated
	rPanel.BorderSizePixel = 0
	rPanel.AutomaticSize = Enum.AutomaticSize.Y
	rPanel.Size = UDim2.new(1, 0, 0, 0)
	rPanel.Visible = false
	rPanel.LayoutOrder = 1
	Theme.addCorner(rPanel, Theme.Radii.Small)
	Theme.addStroke(rPanel, Theme.Colors.AccentAmber, 1.5, 0.1)
	Theme.addPadding(rPanel, 10, 12)
	rPanel.Parent = depBody
	ruleChooserPanel = rPanel

	local rPanelLay = Instance.new("UIListLayout")
	rPanelLay.FillDirection = Enum.FillDirection.Vertical
	rPanelLay.Padding = UDim.new(0, 8)
	rPanelLay.SortOrder = Enum.SortOrder.LayoutOrder
	rPanelLay.Parent = rPanel

	local rTitle = Instance.new("TextLabel")
	rTitle.BackgroundTransparency = 1
	rTitle.AutomaticSize = Enum.AutomaticSize.Y
	rTitle.Size = UDim2.new(1, 0, 0, 18)
	rTitle.Font = Theme.Fonts.Bold
	rTitle.TextColor3 = Theme.Colors.AccentAmber
	rTitle.TextSize = 12
	rTitle.TextWrapped = true
	rTitle.TextXAlignment = Enum.TextXAlignment.Left
	rTitle.LayoutOrder = 1
	rTitle.Parent = rPanel
	ruleChooserTitleLabel = rTitle

	local rHost = Instance.new("Frame")
	rHost.BackgroundTransparency = 1
	rHost.AutomaticSize = Enum.AutomaticSize.Y
	rHost.Size = UDim2.new(1, 0, 0, 0)
	rHost.LayoutOrder = 2
	rHost.Parent = rPanel
	ruleChooserButtonsHost = rHost

	local rHostLayout = Instance.new("UIGridLayout")
	rHostLayout.CellSize = UDim2.fromOffset(172, Theme.Layout.Touch)
	rHostLayout.CellPadding = UDim2.fromOffset(8, 8)
	rHostLayout.HorizontalAlignment=Enum.HorizontalAlignment.Center
	rHostLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rHostLayout.Parent = rHost

	local dHint = Instance.new("TextLabel")
	dHint.BackgroundTransparency = 1
	dHint.AutomaticSize = Enum.AutomaticSize.Y
	dHint.Size = UDim2.new(1, 0, 0, 18)
	dHint.Font = Theme.Fonts.SemiBold
	dHint.TextColor3 = Theme.Colors.TextSecondary
	dHint.TextSize = 12
	dHint.TextWrapped = true
	dHint.TextXAlignment = Enum.TextXAlignment.Left
	dHint.LayoutOrder = 2
	dHint.Parent = depBody
	depositHintLabel = dHint

	local dEmpty = Instance.new("TextLabel")
	dEmpty.BackgroundTransparency = 1
	dEmpty.AutomaticSize = Enum.AutomaticSize.Y
	dEmpty.Size = UDim2.new(1, 0, 0, 26)
	dEmpty.Font = Theme.Fonts.Regular
	dEmpty.TextColor3 = Theme.Colors.TextMuted
	dEmpty.TextSize = 12
	dEmpty.TextWrapped = true
	dEmpty.TextXAlignment = Enum.TextXAlignment.Left
	dEmpty.Visible = false
	dEmpty.LayoutOrder = 3
	dEmpty.Parent = depBody
	depositEmptyLabel = dEmpty

	local dGrid = Instance.new("Frame")
	dGrid.BackgroundTransparency = 1
	dGrid.AutomaticSize = Enum.AutomaticSize.Y
	dGrid.Size = UDim2.new(1, 0, 0, 0)
	dGrid.LayoutOrder = 4
	dGrid.Parent = depBody
	depositGrid = dGrid

	local dGridLayout = Instance.new("UIGridLayout")
	dGridLayout.CellSize = UDim2.fromOffset(178, 124)
	dGridLayout.CellPadding = UDim2.fromOffset(8, 8)
	dGridLayout.HorizontalAlignment=Enum.HorizontalAlignment.Center
	dGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dGridLayout.Parent = dGrid

	-- Stored Plates Card
	local stCard, stBody = UiWidgets.createSectionCard(
		"CrateStoredCard",
		"Номера внутри этого ящика",
		4,
		"Можно забрать любой номер обратно на склад; при опустошении критерий сбросится",
		"Rack",
		Theme.Colors.Info
	)
	stCard.Parent = cScroll

	local stHdr = Instance.new("TextLabel")
	stHdr.BackgroundTransparency = 1
	stHdr.AutomaticSize = Enum.AutomaticSize.Y
	stHdr.Size = UDim2.new(1, 0, 0, 18)
	stHdr.Font = Theme.Fonts.SemiBold
	stHdr.TextColor3 = Theme.Colors.TextSecondary
	stHdr.TextSize = 12
	stHdr.TextWrapped = true
	stHdr.TextXAlignment = Enum.TextXAlignment.Left
	stHdr.LayoutOrder = 1
	stHdr.Parent = stBody
	storedCountHeaderLabel = stHdr

	local stEmpty = Instance.new("TextLabel")
	stEmpty.BackgroundTransparency = 1
	stEmpty.Size = UDim2.new(1, 0, 0, 26)
	stEmpty.Font = Theme.Fonts.Regular
	stEmpty.Text = "Ящик пуст. Выберите первый номер выше, чтобы задать серию коллекции."
	stEmpty.TextColor3 = Theme.Colors.TextMuted
	stEmpty.TextSize = 12
	stEmpty.TextXAlignment = Enum.TextXAlignment.Left
	stEmpty.Visible = false
	stEmpty.LayoutOrder = 2
	stEmpty.Parent = stBody
	storedEmptyLabel = stEmpty

	local stGrid = Instance.new("Frame")
	stGrid.BackgroundTransparency = 1
	stGrid.AutomaticSize = Enum.AutomaticSize.Y
	stGrid.Size = UDim2.new(1, 0, 0, 0)
	stGrid.LayoutOrder = 3
	stGrid.Parent = stBody
	storedGrid = stGrid

	local stGridLayout = Instance.new("UIGridLayout")
	stGridLayout.CellSize = UDim2.fromOffset(178, 124)
	stGridLayout.CellPadding = UDim2.fromOffset(8, 8)
	stGridLayout.HorizontalAlignment=Enum.HorizontalAlignment.Center
	stGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	stGridLayout.Parent = stGrid

	gui.Parent = playerGui
	screenGui = gui
	backdrop = bgDismiss
	windowGroup = win

	applyTabSelection()
	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = StoreLayout.bind({
		win=win,header=topbar,tabs=tabRow,right=rightUtility,balance=balChip,
		close=closeBtn.button,subtitle=subLbl,host=contentHost,status=sBanner,
		grids={shelfGridLayout},cardHeight=194,
	})
	gui.Destroying:Connect(function() if unbindViewport then unbindViewport() end end)
end

--- Renders current snapshot state into whichever BasementWindow tab is visible.
function BasementWindow.render(snapshot: ProfileSnapshot, isBusy: boolean)
	lastCachedSnapshot = snapshot
	lastCachedBusy = isBusy

	if not screenGui then
		return
	end
	if balanceChipLabel then
		balanceChipLabel.Text = Theme.formatCurrency(snapshot.balance)
	end

	renderPreservesTab(snapshot, isBusy)
	if activeTab == "Crates" then
		renderCratesTab(snapshot, isBusy)
	end
end

--- Updates only 1-second timer labels on the Preserves tab without rebuilding grids.
function BasementWindow.tickTimers()
	if not isVisibleState or not lastCachedSnapshot then
		return
	end
	renderPreservesTab(lastCachedSnapshot, lastCachedBusy)
end

--- Opens BasementWindow directly on `tab` and optional `crateIndex`.
function BasementWindow.open(tab: BasementTab?, crateIndex: number?, garageNumber: string?)
	if not screenGui or not windowGroup or not backdrop then
		return
	end

	if tab then
		activeTab = tab
	end
	if crateIndex and crateIndex >= 1 and crateIndex <= ProfileConfig.MAX_BASEMENT_CRATES then
		activeCrateIndex = crateIndex
	end
	selectedSeedPlateId = nil
	lastCratesKey = ""
	applyTabSelection()
	BasementWindow.clearStatusMessage()

	if titleSubLabel then
		local boxTag = if garageNumber then `Бокс №{garageNumber} · ` else ""
		titleSubLabel.Text = `{boxTag}Закатки удачи и ящики коллекций`
	end

	isVisibleState = true
	screenGui.Enabled = true
	backdrop.BackgroundTransparency = 1
	windowGroup.GroupTransparency = 1
	windowGroup.Position = UDim2.new(0.5, 0, 0.52, 0)

	TweenService:Create(backdrop, OPEN_TWEEN, { BackgroundTransparency = 0.42 }):Play()
	TweenService:Create(windowGroup, OPEN_TWEEN, {
		GroupTransparency = 0,
		Position = UDim2.fromScale(0.5, 0.5),
	}):Play()
end

function BasementWindow.close()
	if not isVisibleState or not screenGui or not windowGroup or not backdrop then
		return
	end
	isVisibleState = false
	selectedSeedPlateId = nil

	TweenService:Create(backdrop, CLOSE_TWEEN, { BackgroundTransparency = 1 }):Play()
	local tw = TweenService:Create(windowGroup, CLOSE_TWEEN, {
		GroupTransparency = 1,
		Position = UDim2.new(0.5, 0, 0.52, 0),
	})
	tw.Completed:Once(function()
		if not isVisibleState and screenGui then
			screenGui.Enabled = false
		end
	end)
	tw:Play()
end

function BasementWindow.isOpen(): boolean
	return isVisibleState
end

return BasementWindow
