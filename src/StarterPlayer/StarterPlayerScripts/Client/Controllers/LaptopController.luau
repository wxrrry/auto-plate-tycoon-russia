--!strict
--[[
	LaptopController: Orchestrates Garage PC discovery, ownership enforcement,
	safe open/close lifecycle with character control restoration, and full
	client-server integration across all 6 Laptop OS pages.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

local ControllersFolder = script.Parent
local StateController = require(ControllersFolder:WaitForChild("StateController") :: ModuleScript)
local NotificationController = require(ControllersFolder:WaitForChild("NotificationController") :: ModuleScript)
local LaptopApi = require(ControllersFolder:WaitForChild("LaptopApi") :: ModuleScript)

local UIFolder = ControllersFolder.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local ViewsFolder = UIFolder:WaitForChild("Views")
local HudView = require(ViewsFolder:WaitForChild("HudView") :: ModuleScript)
local ComponentsFolder = UIFolder:WaitForChild("Components")
local ConfirmModal = require(ComponentsFolder:WaitForChild("ConfirmModal") :: ModuleScript)

local LaptopFolder = UIFolder:WaitForChild("Laptop")
local LaptopWindow = require(LaptopFolder:WaitForChild("LaptopWindow") :: ModuleScript)
local PagesFolder = LaptopFolder:WaitForChild("Pages")
local HomePage = require(PagesFolder:WaitForChild("HomePage") :: ModuleScript)
local RollPage = require(PagesFolder:WaitForChild("RollPage") :: ModuleScript)
local AutomationPage = require(PagesFolder:WaitForChild("AutomationPage") :: ModuleScript)
local UpgradesPage = require(PagesFolder:WaitForChild("UpgradesPage") :: ModuleScript)
local CollectionPage = require(PagesFolder:WaitForChild("CollectionPage") :: ModuleScript)
local StatsPage = require(PagesFolder:WaitForChild("StatsPage") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord
type UpgradeKind = GameTypes.UpgradeKind
type SlotKind = GameTypes.SlotKind

local LaptopController = {}

local localPlayer = Players.LocalPlayer
local initialized = false
local ownedGarage: Model? = nil
local ownedGarageNumber: string? = nil
local actionLock = false
local controlsDisabled = false
local trackedGarages: { [Model]: boolean } = {}
local connections: { RBXScriptConnection } = {}

local function getControlsObject(): any?
	local playerScripts = localPlayer:FindFirstChild("PlayerScripts")
	if not playerScripts then
		return nil
	end
	local playerModule = playerScripts:FindFirstChild("PlayerModule")
	if not playerModule or not playerModule:IsA("ModuleScript") then
		return nil
	end
	local ok, mod = pcall(require, playerModule)
	if not ok or typeof(mod) ~= "table" then
		return nil
	end
	local getControls = (mod :: any).GetControls
	if typeof(getControls) ~= "function" then
		return nil
	end
	local okCtrl, controls = pcall(getControls, mod)
	if okCtrl then
		return controls
	end
	return nil
end

local function setCharacterControlsEnabled(enabled: boolean)
	local controls = getControlsObject()
	if controls then
		if enabled and controlsDisabled then
			pcall(function()
				controls:Enable()
			end)
			controlsDisabled = false
		elseif not enabled and not controlsDisabled then
			pcall(function()
				controls:Disable()
			end)
			controlsDisabled = true
		end
	end
	ProximityPromptService.Enabled = enabled
end

local function extractGarageNumber(garage: Model): string
	local num = string.match(garage.Name, "Garage_(%d+)")
	return num or garage.Name
end

local function isOwnedByLocalPlayer(garage: Model): boolean
	return garage:GetAttribute("OwnerUserId") == localPlayer.UserId
end

local function renderFromState()
	local snapshot = StateController.getSnapshot()
	if not snapshot then
		return
	end
	local busy = actionLock or LaptopApi.isBusy()
	LaptopWindow.render(snapshot, StateController.isAutoRollActive(), busy, ownedGarageNumber)
end

local function reportApiError(errorCode: string?)
	local code = errorCode or "OperationFailed"
	NotificationController.notifyErrorCode(code)
	if code == "NotAtGarageComputer" then
		LaptopWindow.showStatusMessage("Вы отошли от компьютера своего гаража.", true)
	elseif code == "InsufficientFunds" then
		LaptopWindow.showStatusMessage("Недостаточно рублей для этой операции.", true)
	elseif code == "RateLimited" then
		LaptopWindow.showStatusMessage("Подождите секунду перед следующим действием.", true)
	elseif code == "CollectionFull" then
		LaptopWindow.showStatusMessage("Коллекция переполнена — продайте лишние номера.", true)
	else
		LaptopWindow.showStatusMessage(`Ошибка: {code}`, true)
	end
end

local function runExclusiveAction(worker: () -> ())
	if actionLock or LaptopApi.isBusy() then
		return
	end
	actionLock = true
	renderFromState()
	task.spawn(function()
		local ok, err = pcall(worker)
		if not ok then
			warn(`[LaptopController] Action error: {err}`)
		end
		actionLock = false
		renderFromState()
	end)
end

--- Opens the Garage PC window if the player owns the targeted garage and no window is open.
function LaptopController.openForGarage(garage: Model)
	if LaptopWindow.isOpen() then
		return
	end
	if not isOwnedByLocalPlayer(garage) then
		NotificationController.notifyErrorCode("NotAtGarageComputer", "Доступ разрешён только к компьютеру в собственном гараже.")
		return
	end
	if not StateController.getSnapshot() then
		NotificationController.push("OperationError", "Загрузка профиля", "Подождите пару секунд, профиль ещё загружается.")
		return
	end

	ownedGarage = garage
	ownedGarageNumber = extractGarageNumber(garage)
	setCharacterControlsEnabled(false)
	LaptopWindow.open(ownedGarageNumber)
	renderFromState()
end

--- Opens the Garage PC window directly to `pageId` from the bottom HUD dock.
function LaptopController.openToPage(pageId: LaptopWindow.PageId)
	local garage = ownedGarage
	if not garage or not isOwnedByLocalPlayer(garage) then
		NotificationController.push("OperationError", "Гараж не назначен", "Дождитесь назначения своего гаража в ГСК.")
		return
	end
	if not StateController.getSnapshot() then
		NotificationController.push("OperationError", "Загрузка профиля", "Подождите пару секунд, профиль ещё загружается.")
		return
	end

	LaptopWindow.setActivePage(pageId)
	if not LaptopWindow.isOpen() then
		setCharacterControlsEnabled(false)
		LaptopWindow.open(ownedGarageNumber)
	end
	renderFromState()
end

--- Closes the Garage PC window and restores player movement & prompt state.
function LaptopController.close()
	if not LaptopWindow.isOpen() and not controlsDisabled then
		return
	end
	LaptopWindow.close()
	setCharacterControlsEnabled(true)
end

local function syncGaragePrompt(garage: Model, prompt: ProximityPrompt)
	local owned = isOwnedByLocalPlayer(garage)
	prompt.Enabled = owned
	if owned then
		ownedGarage = garage
		ownedGarageNumber = extractGarageNumber(garage)
	elseif ownedGarage == garage then
		ownedGarage = nil
		ownedGarageNumber = nil
		if LaptopWindow.isOpen() then
			LaptopController.close()
		end
	end
end

local function hookMonitorScreen(garage: Model, screen: BasePart)
	local function bindPrompt(prompt: ProximityPrompt)
		if prompt:GetAttribute("_LaptopBound") then
			syncGaragePrompt(garage, prompt)
			return
		end
		prompt:SetAttribute("_LaptopBound", true)
		syncGaragePrompt(garage, prompt)

		table.insert(
			connections,
			prompt.Triggered:Connect(function(triggerPlayer: Player)
				if triggerPlayer == localPlayer then
					LaptopController.openForGarage(garage)
				end
			end)
		)
		table.insert(
			connections,
			garage:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
				syncGaragePrompt(garage, prompt)
			end)
		)
	end

	local existing = screen:FindFirstChild("ComputerPrompt")
	if existing and existing:IsA("ProximityPrompt") then
		bindPrompt(existing)
	else
		table.insert(
			connections,
			screen.ChildAdded:Connect(function(child: Instance)
				if child.Name == "ComputerPrompt" and child:IsA("ProximityPrompt") then
					bindPrompt(child)
				end
			end)
		)
	end
end

local function trackGarageModel(garage: Model)
	if trackedGarages[garage] or not string.match(garage.Name, "^Garage_%d+$") then
		return
	end
	trackedGarages[garage] = true

	local screen = garage:FindFirstChild("MonitorScreen")
	if screen and screen:IsA("BasePart") then
		hookMonitorScreen(garage, screen)
	else
		table.insert(
			connections,
			garage.ChildAdded:Connect(function(child: Instance)
				if child.Name == "MonitorScreen" and child:IsA("BasePart") then
					hookMonitorScreen(garage, child)
				end
			end)
		)
	end
end

local function mountPages()
	LaptopWindow.mount()
	LaptopWindow.setOnCloseRequested(function()
		LaptopController.close()
	end)

	local homeScroll = LaptopWindow.registerPage("Home", HomePage.render)
	HomePage.mount(homeScroll, {
		onNavigate = function(pageId)
			LaptopWindow.setActivePage(pageId)
			renderFromState()
		end,
		onQuickRoll = function()
			local snap = StateController.getSnapshot()
			if not snap then
				return
			end
			local maxLvl = math.clamp(snap.upgrades.multiRoll, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
			local count = math.clamp(snap.automation.selectedRollCount, 1, maxLvl)
			LaptopWindow.setActivePage("Roll")
			runExclusiveAction(function()
				local res = LaptopApi.rollPlates(count)
				if res.ok then
					RollPage.showServerRollResult(res)
					NotificationController.notifyRollResult(res)
				else
					reportApiError(res.error)
				end
			end)
		end,
	})

	local rollScroll = LaptopWindow.registerPage("Roll", RollPage.render)
	RollPage.mount(rollScroll, {
		onRollRequested = function(count: number)
			runExclusiveAction(function()
				local res = LaptopApi.rollPlates(count)
				if res.ok then
					RollPage.showServerRollResult(res)
					NotificationController.notifyRollResult(res)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onSelectBatchCount = function(count: number)
			runExclusiveAction(function()
				local res = LaptopApi.updateAutomationSettings({ selectedRollCount = count })
				if res.ok then
					NotificationController.notifyMultiRollChanged(count)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onBackRequested = function()
			LaptopWindow.setActivePage("Home")
			renderFromState()
		end,
	})

	local autoScroll = LaptopWindow.registerPage("Automation", AutomationPage.render)
	AutomationPage.mount(autoScroll, {
		onToggleAutoRoll = function(nextEnabled: boolean)
			runExclusiveAction(function()
				local res = LaptopApi.setAutoRollEnabled(nextEnabled)
				if not res.ok then
					reportApiError(res.error)
				end
			end)
		end,
		onToggleAutoSell = function(nextEnabled: boolean)
			runExclusiveAction(function()
				local res = LaptopApi.updateAutomationSettings({ autoSellEnabled = nextEnabled })
				if res.ok then
					LaptopWindow.showStatusMessage(
						if nextEnabled then "Автопродажа включена." else "Автопродажа выключена.",
						false
					)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onUpdateAutoSellRarities = function(raritiesMap: { [string]: boolean })
			runExclusiveAction(function()
				local res = LaptopApi.updateAutomationSettings({ autoSellRarities = raritiesMap })
				if res.ok then
					LaptopWindow.showStatusMessage("Фильтр автопродажи обновлён.", false)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onPurchaseUpgrade = function(upgradeId: UpgradeKind)
			runExclusiveAction(function()
				local res = LaptopApi.purchaseUpgrade(upgradeId)
				if res.ok then
					NotificationController.notifyUpgradePurchased(upgradeId, (res.newLevel or 1) :: number)
				else
					reportApiError(res.error)
				end
			end)
		end,
	})

	local upgradesScroll = LaptopWindow.registerPage("Upgrades", UpgradesPage.render)
	UpgradesPage.mount(upgradesScroll, function(upgradeId: UpgradeKind)
		runExclusiveAction(function()
			local res = LaptopApi.purchaseUpgrade(upgradeId)
			if res.ok then
				NotificationController.notifyUpgradePurchased(upgradeId, (res.newLevel or 1) :: number)
			else
				reportApiError(res.error)
			end
		end)
	end)

	local collectionScroll = LaptopWindow.registerPage("Collection", CollectionPage.render)
	CollectionPage.mount(collectionScroll, {
		onRequestSellEstimate = function(plateId: string)
			task.spawn(function()
				local res = LaptopApi.getSellEstimate(plateId)
				if res.ok then
					CollectionPage.setServerSellEstimate({
						plateId = plateId,
						sellPrice = res.sellPrice :: number?,
						canSell = res.canSell == true,
						blockReason = res.blockReason :: string?,
					})
				end
			end)
		end,
		onRequestSellPlate = function(plate: PlateRecord, estimatedPrice: number)
			if plate.placement ~= nil then
				reportApiError("PlateIsPlacedInGarage")
				return
			end
			if plate.locked == true then
				reportApiError("PlateIsLocked")
				return
			end

			local plateText = PlateFormatter.formatFull(plate.letters, plate.digits, plate.region)
			local raritySpec = EconomyConfig.RARITIES[plate.rarity]
			local rarityName = if raritySpec then raritySpec.displayName else plate.rarity

			ConfirmModal.show({
				title = "Подтверждение продажи номера",
				message = `Вы уверены, что хотите продать номер ({rarityName})? Это действие необратимо.`,
				highlightText = `{plateText}  |  +{Theme.formatCurrency(estimatedPrice)}`,
				confirmText = `Продать за {Theme.formatCurrency(estimatedPrice)}`,
				confirmColor = Theme.Colors.Danger,
				onConfirm = function()
					local res = LaptopApi.sellPlate(plate.id)
					if res.ok then
						local paid = (res.creditedAmount or estimatedPrice) :: number
						NotificationController.notifyPlateSold(plateText, paid)
						LaptopWindow.showStatusMessage(`Номер {plateText} продан за +{Theme.formatCurrency(paid)}.`, false)
					else
						reportApiError(res.error)
					end
					renderFromState()
				end,
			})
		end,
		onToggleLock = function(plateId: string, locked: boolean)
			runExclusiveAction(function()
				local res = LaptopApi.setPlateLocked(plateId, locked)
				if res.ok then
					LaptopWindow.showStatusMessage(
						if locked then "Номер защищён от продажи." else "Замок снят с номера.",
						false
					)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onPlacePlate = function(plateId: string, slotKind: SlotKind)
			runExclusiveAction(function()
				local slotIndex: number? = nil
				if slotKind == "Wall" then
					local snap = StateController.getSnapshot()
					if snap then
						for i = 1, ProfileConfig.MAX_WALL_SLOTS do
							if snap.wallPlacements[tostring(i)] == nil then
								slotIndex = i
								break
							end
						end
					end
					if not slotIndex then
						reportApiError("NoFreeWallSlot")
						return
					end
				end

				local res = LaptopApi.placePlate(plateId, slotKind, slotIndex)
				if res.ok then
					local slotName = if slotKind == "Wall" then "стену" else "стеллаж"
					LaptopWindow.showStatusMessage(`Номер размещён на {slotName} (№{res.slotIndex or "?"}).`, false)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onMovePlate = function(plateId: string, targetKind: SlotKind)
			runExclusiveAction(function()
				local res = LaptopApi.movePlate(plateId, targetKind, nil)
				if res.ok then
					local slotName = if targetKind == "Wall" then "стену" else "стеллаж"
					LaptopWindow.showStatusMessage(`Номер перемещён на {slotName} (№{res.slotIndex or "?"}).`, false)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onRemoveFromGarage = function(plateId: string)
			runExclusiveAction(function()
				local res = LaptopApi.removePlateFromGarage(plateId)
				if res.ok then
					LaptopWindow.showStatusMessage("Номер убран на склад коллекции.", false)
				else
					reportApiError(res.error)
				end
			end)
		end,
	})

	local statsScroll = LaptopWindow.registerPage("Stats", StatsPage.render)
	StatsPage.mount(statsScroll)
end

--- Initializes Laptop UI views, state subscriptions, and garage computer prompts.
function LaptopController.init()
	if initialized then
		return
	end
	initialized = true

	mountPages()

	HudView.setOnQuickAction(function(actionId: string)
		if actionId == "Roll" or actionId == "Automation" or actionId == "Upgrades" or actionId == "Collection" or actionId == "Stats" then
			LaptopController.openToPage(actionId :: LaptopWindow.PageId)
		end
	end)

	StateController.onStateChanged(function()
		renderFromState()
	end)
	StateController.onAutoRollStateChanged(function()
		renderFromState()
	end)

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed then
				return
			end
			if LaptopWindow.isOpen() and (input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.Backspace) then
				LaptopController.close()
			end
		end)
	)

	-- Ensure controls always recover if character resets/dies while UI is open
	table.insert(
		connections,
		localPlayer.CharacterRemoving:Connect(function()
			if LaptopWindow.isOpen() or controlsDisabled then
				LaptopController.close()
			end
		end)
	)
	local function bindCharacterDeath(char: Model)
		local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 5) :: Humanoid?
		if hum then
			hum.Died:Connect(function()
				if LaptopWindow.isOpen() or controlsDisabled then
					LaptopController.close()
				end
			end)
		end
	end
	if localPlayer.Character then
		task.spawn(bindCharacterDeath, localPlayer.Character)
	end
	table.insert(connections, localPlayer.CharacterAdded:Connect(bindCharacterDeath))

	-- Discover garages & ComputerPrompts inside Workspace.GarageCooperative
	task.spawn(function()
		local coopFolder = Workspace:WaitForChild("GarageCooperative", 30)
		if not coopFolder then
			warn("[LaptopController] Workspace.GarageCooperative not found within 30s.")
			return
		end
		for _, child in coopFolder:GetChildren() do
			if child:IsA("Model") then
				trackGarageModel(child)
			end
		end
		table.insert(
			connections,
			coopFolder.ChildAdded:Connect(function(child: Instance)
				if child:IsA("Model") then
					trackGarageModel(child)
				end
			end)
		)
	end)
end

return LaptopController
