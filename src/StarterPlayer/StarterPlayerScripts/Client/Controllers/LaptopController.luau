--!strict
--[[
	LaptopController: Orchestrates Garage PC discovery, ownership enforcement,
	ProximityController near/far updates, teleport-to-desk action, safe open/close
	lifecycle with character control restoration, and client-server integration
	for the main Computer UI page ("Выбивание").
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

local ControllersFolder = script.Parent
local LaptopApi = require(ControllersFolder:WaitForChild("LaptopApi") :: ModuleScript)
local NotificationController = require(ControllersFolder:WaitForChild("NotificationController") :: ModuleScript)
local ProximityController = require(ControllersFolder:WaitForChild("ProximityController") :: ModuleScript)
local StateController = require(ControllersFolder:WaitForChild("StateController") :: ModuleScript)

local UIFolder = ControllersFolder.Parent:WaitForChild("UI")
local ViewsFolder = UIFolder:WaitForChild("Views")
local HudView = require(ViewsFolder:WaitForChild("HudView") :: ModuleScript)

local LaptopFolder = UIFolder:WaitForChild("Laptop")
local LaptopWindow = require(LaptopFolder:WaitForChild("LaptopWindow") :: ModuleScript)
local PagesFolder = LaptopFolder:WaitForChild("Pages")
local InventoryPage = require(PagesFolder:WaitForChild("InventoryPage") :: ModuleScript)
local RollPage = require(PagesFolder:WaitForChild("RollPage") :: ModuleScript)
local UpgradePage = require(PagesFolder:WaitForChild("UpgradePage") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord
type SlotKind = GameTypes.SlotKind
type UpgradeKind = GameTypes.UpgradeKind

local LaptopController = {}

local localPlayer = Players.LocalPlayer
local initialized = false
local ownedGarage: Model? = nil
local ownedGarageNumber: string? = nil
local actionLock = false
local controlsDisabled = false
local trackedGarages: { [Model]: boolean } = {}
local connections: { RBXScriptConnection } = {}

local monitorCameraActive = false
local isReturningCamera = false
local cameraAnimToken = 0
local savedCameraType: Enum.CameraType? = nil
local savedCameraCFrame: CFrame? = nil
local savedFieldOfView: number? = nil
local activeCameraTween: Tween? = nil
local activeFovTween: Tween? = nil
local activeDofTween: Tween? = nil
local monitorDofEffect: DepthOfFieldEffect? = nil
local hiddenCharItems: { Instance } = {}

local CAMERA_TWEEN_INFO = TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function getMonitorScreenPart(garage: Model?): BasePart?
	local targetGarage = garage or ownedGarage
	if not targetGarage then
		return nil
	end
	local scr = targetGarage:FindFirstChild("MonitorScreen")
	if scr and scr:IsA("BasePart") then
		return scr
	end
	return nil
end

local function setLocalCharacterHidden(hidden: boolean)
	if hidden then
		table.clear(hiddenCharItems)
		local char = localPlayer.Character
		if char then
			for _, desc in char:GetDescendants() do
				if desc:IsA("BasePart") then
					table.insert(hiddenCharItems, desc)
					desc.LocalTransparencyModifier = 1
				end
			end
		end
		if ownedGarage then
			for _, part in ownedGarage:GetChildren() do
				if part:IsA("BasePart") and string.sub(part.Name, 1, 5) == "Chair" then
					table.insert(hiddenCharItems, part)
					part.LocalTransparencyModifier = 1
				end
			end
		end
	else
		for _, desc in hiddenCharItems do
			if desc.Parent and desc:IsA("BasePart") then
				desc.LocalTransparencyModifier = 0
			end
		end
		table.clear(hiddenCharItems)
	end
end

local function cancelCameraTweens()
	if activeCameraTween then
		activeCameraTween:Cancel()
		activeCameraTween = nil
	end
	if activeFovTween then
		activeFovTween:Cancel()
		activeFovTween = nil
	end
	if activeDofTween then
		activeDofTween:Cancel()
		activeDofTween = nil
	end
end

local function enterMonitorCamera(monitorScreen: BasePart)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if not monitorCameraActive and not isReturningCamera then
		savedCameraType = camera.CameraType
		savedCameraCFrame = camera.CFrame
		savedFieldOfView = camera.FieldOfView
	end
	cameraAnimToken += 1
	isReturningCamera = false
	monitorCameraActive = true

	cancelCameraTweens()

	camera.CameraType = Enum.CameraType.Scriptable

	-- Straight-on close-up framing perpendicular to MonitorScreen (NormalId.Right = +X)
	local cf = monitorScreen.CFrame
	local camPos = cf:PointToWorldSpace(Vector3.new(1.86, -0.02, 0))
	local lookAt = cf:PointToWorldSpace(Vector3.new(0, -0.02, 0))
	local targetCF = CFrame.lookAt(camPos, lookAt)

	activeCameraTween = TweenService:Create(camera, CAMERA_TWEEN_INFO, { CFrame = targetCF })
	activeFovTween = TweenService:Create(camera, CAMERA_TWEEN_INFO, { FieldOfView = 52 })
	if activeCameraTween then
		activeCameraTween:Play()
	end
	if activeFovTween then
		activeFovTween:Play()
	end

	if not monitorDofEffect then
		local dof = Instance.new("DepthOfFieldEffect")
		dof.Name = "MonitorDepthOfField"
		dof.FarIntensity = 0.55
		dof.FocusDistance = 1.86
		dof.InFocusRadius = 2.2
		dof.NearIntensity = 0
		dof.Parent = Lighting
		monitorDofEffect = dof
	else
		monitorDofEffect.FarIntensity = 0.55
	end

	setLocalCharacterHidden(true)
end

local function exitMonitorCamera()
	cancelCameraTweens()
	setLocalCharacterHidden(false)

	if not monitorCameraActive then
		if monitorDofEffect then
			monitorDofEffect:Destroy()
			monitorDofEffect = nil
		end
		return
	end

	monitorCameraActive = false
	cameraAnimToken += 1
	local token = cameraAnimToken

	local camera = Workspace.CurrentCamera
	local targetType = savedCameraType or Enum.CameraType.Custom
	local targetCF = savedCameraCFrame
	local targetFov = savedFieldOfView or 70

	if camera and targetCF then
		isReturningCamera = true
		camera.CameraType = Enum.CameraType.Scriptable

		local returnCamTween = TweenService:Create(camera, CAMERA_TWEEN_INFO, { CFrame = targetCF })
		local returnFovTween = TweenService:Create(camera, CAMERA_TWEEN_INFO, { FieldOfView = targetFov })
		activeCameraTween = returnCamTween
		activeFovTween = returnFovTween

		if monitorDofEffect then
			local dofTween = TweenService:Create(monitorDofEffect, CAMERA_TWEEN_INFO, { FarIntensity = 0 })
			activeDofTween = dofTween
			dofTween:Play()
		end

		returnCamTween.Completed:Once(function()
			if cameraAnimToken ~= token then
				return
			end
			isReturningCamera = false
			activeCameraTween = nil
			activeFovTween = nil
			activeDofTween = nil
			if monitorDofEffect then
				monitorDofEffect:Destroy()
				monitorDofEffect = nil
			end
			if camera.Parent then
				camera.CameraType = targetType
				camera.FieldOfView = targetFov
				if targetType == Enum.CameraType.Scriptable then
					camera.CFrame = targetCF
				end
			end
			savedCameraType = nil
			savedCameraCFrame = nil
			savedFieldOfView = nil
		end)

		returnCamTween:Play()
		returnFovTween:Play()
	else
		isReturningCamera = false
		if monitorDofEffect then
			monitorDofEffect:Destroy()
			monitorDofEffect = nil
		end
		if camera then
			camera.CameraType = targetType
			camera.FieldOfView = targetFov
		end
		savedCameraType = nil
		savedCameraCFrame = nil
		savedFieldOfView = nil
	end
end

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
	local isNear = ProximityController.isNearComputer()
	local garageNum = ProximityController.getGarageNumber() or ownedGarageNumber
	LaptopWindow.render(snapshot, StateController.isAutoRollActive(), busy, garageNum, isNear)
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
	elseif code == "NoFreeWallSlot" then
		LaptopWindow.showStatusMessage("Все 6 мест на стене уже заняты.", true)
	elseif code == "NoFreeRackSlot" then
		LaptopWindow.showStatusMessage("Стеллаж заполнен — освободите место.", true)
	elseif code == "StrongerBuffActive" then
		LaptopWindow.showStatusMessage("Уже активен более сильный чайный бафф.", true)
	elseif code == "ItemNotOwned" then
		LaptopWindow.showStatusMessage("Предмета нет в инвентаре.", true)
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

--- Opens the Garage PC window directly to RollPage when triggered at the PC.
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
	ProximityController.refresh()
	LaptopWindow.setActivePage("Roll")
	setCharacterControlsEnabled(false)
	HudView.setLaptopOpen(true)
	local monitorScreen = getMonitorScreenPart(garage)
	LaptopWindow.open(ownedGarageNumber, monitorScreen)
	if monitorScreen then
		enterMonitorCamera(monitorScreen)
	end
	renderFromState()
end

--- Opens the Garage PC window directly to `pageId` from the HUD.
function LaptopController.openToPage(pageId: LaptopWindow.PageId)
	local garage = ownedGarage or ProximityController.getGarageModel()
	if garage and isOwnedByLocalPlayer(garage) then
		ownedGarage = garage
		ownedGarageNumber = ownedGarageNumber or extractGarageNumber(garage)
	else
		NotificationController.push("OperationError", "Гараж не назначен", "Дождитесь назначения своего гаража в ГСК.")
		return
	end
	if not StateController.getSnapshot() then
		NotificationController.push("OperationError", "Загрузка профиля", "Подождите пару секунд, профиль ещё загружается.")
		return
	end

	ProximityController.refresh()
	LaptopWindow.setActivePage(pageId)
	if not LaptopWindow.isOpen() then
		-- The HUD always opens on the player's screen, even after using a physical monitor.
		LaptopWindow.open(ownedGarageNumber,nil)
		if not LaptopWindow.isOpen() then return end
		setCharacterControlsEnabled(false)
		HudView.setLaptopOpen(true)
	end
	renderFromState()
end

--- Closes the Garage PC window and restores player camera, movement & HUD state.
function LaptopController.close()
	if not LaptopWindow.isOpen() and not controlsDisabled and not monitorCameraActive then
		return
	end
	exitMonitorCamera()
	LaptopWindow.close()
	HudView.setLaptopOpen(false)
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

local function mountPlate(id:string)
	runExclusiveAction(function()
		local result=LaptopApi.club("mount",id,nil)
		if result.ok then
			NotificationController.push("Teleport","Автомобиль",if id=="" then "Номер снят" else "Номер установлен на авто")
		else
			NotificationController.push("OperationError","Автомобиль",result.error or "Попробуйте ещё раз")
		end
	end)
end

local function mountPages()
	LaptopWindow.mount()
	LaptopWindow.setOnCloseRequested(function()
		LaptopController.close()
	end)
	LaptopWindow.setOnAutoToggleRequested(function()
		local snap = StateController.getSnapshot()
		if not snap then
			return
		end
		if not snap.unlocks.autoRoll or snap.upgrades.autoRoll < 1 then
			LaptopWindow.setActivePage("Upgrade")
			renderFromState()
			return
		end
		runExclusiveAction(function()
			local nextEnabled = not StateController.isAutoRollActive()
			local res = LaptopApi.setAutoRollEnabled(nextEnabled)
			if not res.ok then
				reportApiError(res.error)
			end
		end)
	end)
	LaptopWindow.setOnTeleportRequested(function()
		runExclusiveAction(function()
			local res = LaptopApi.teleportToGarage()
			if res.ok then
				ProximityController.refresh()
				local garageNum = if typeof(res.garageNumber) == "string" and #(res.garageNumber :: string) > 0
					then (res.garageNumber :: string)
					else (ProximityController.getGarageNumber() or ownedGarageNumber)
				NotificationController.notifyTeleported(garageNum)
				renderFromState()
			else
				reportApiError(res.error)
			end
		end)
	end)
	LaptopWindow.setOnMaximizeToggle(function()
		if LaptopWindow.isOnMonitor() then
			exitMonitorCamera()
			LaptopWindow.setDisplayMode(nil)
		elseif ProximityController.isNearComputer() then
			local monitorScreen = getMonitorScreenPart(ownedGarage)
			if monitorScreen then
				LaptopWindow.setDisplayMode(monitorScreen)
				enterMonitorCamera(monitorScreen)
			end
		end
	end)

	local rollScroll = LaptopWindow.registerPage("Roll", RollPage.render)
	RollPage.mount(rollScroll, {
		onRollRequested = function(count: number)
			runExclusiveAction(function()
				local res = LaptopApi.rollPlates(count)
				if res.ok then
					RollPage.showServerRollResult(res)
					NotificationController.notifyRollResult(res)
					local plates = (res.plates or {}) :: { PlateRecord }
					if #plates > 0 then
						local bestPlate = plates[1]
						local bestRank = EconomyConfig.RARITY_RANK[bestPlate.rarity] or 1
						for i = 2, #plates do
							local cand = plates[i]
							local r = EconomyConfig.RARITY_RANK[cand.rarity] or 1
							if r > bestRank then
								bestRank = r
								bestPlate = cand
							end
						end
						local spec = EconomyConfig.RARITIES[bestPlate.rarity]
						local rarityName = if spec then spec.displayName else bestPlate.rarity
						local plateStr = PlateFormatter.formatFull(bestPlate.letters, bestPlate.digits, bestPlate.region)
						LaptopWindow.pushTickerMessage(
							`* История выигрышей: Игрок {localPlayer.DisplayName} выбил {rarityName} [{plateStr}]!`
						)
					end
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
		onOpenUpgrades = function()
			LaptopWindow.setActivePage("Upgrade")
			renderFromState()
		end,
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
		onUseShopItem = function(itemId: string)
			runExclusiveAction(function()
				local res = LaptopApi.useShopItem(itemId)
				if res.ok then
					NotificationController.notifyShopUsed(res)
					if res.kind == "Ticket" then
						LaptopWindow.showStatusMessage("Билет открыт! Номер размещён на стеллаже.", false)
					else
						LaptopWindow.showStatusMessage("Буст удачи активирован!", false)
					end
				else
					reportApiError(res.error)
				end
			end)
		end,
	})

	local upgradeScroll = LaptopWindow.registerPage("Upgrade", UpgradePage.render)
	UpgradePage.mount(upgradeScroll, {
		onPurchaseUpgrade = function(upgradeId: UpgradeKind)
			runExclusiveAction(function()
				local res = LaptopApi.purchaseUpgrade(upgradeId)
				if res.ok then
					local newLevel = if typeof(res.newLevel) == "number" then (res.newLevel :: number) else 1
					NotificationController.notifyUpgradePurchased(upgradeId, newLevel)
					LaptopWindow.showStatusMessage("Улучшение приобретено!", false)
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
		onBackToRoll = function()
			LaptopWindow.setActivePage("Roll")
			renderFromState()
		end,
	})

	local inventoryScroll = LaptopWindow.registerPage("Inventory", InventoryPage.render)
	InventoryPage.mount(inventoryScroll, {
		onMount=mountPlate,
		onUnMount=function(id:string)
			runExclusiveAction(function()
				local res=LaptopApi.drive("unmount",id)
				if res.ok then LaptopWindow.showStatusMessage("Номер снят с машины",false)
				else reportApiError(res.error) end
			end)
		end,
		onTrade=function()
			LaptopController.close()
			require(ControllersFolder:WaitForChild("ClubController") :: ModuleScript).show("Trade")
		end,
		onPlacePlate = function(plateId: string, slotKind: SlotKind)
			runExclusiveAction(function()
				local snap = StateController.getSnapshot()
				local plateRecord: PlateRecord? = nil
				if snap and snap.plates then
					for _, p in snap.plates do
						if p.id == plateId then
							plateRecord = p
							break
						end
					end
				end

				local targetSlot: number? = nil
				if slotKind == "Wall" then
					local maxWall = if snap then UpgradeConfig.getUnlockedWallSlots(snap) else 1
					local wallMap = if snap and snap.wallPlacements then snap.wallPlacements else {}
					for i = 1, maxWall do
						if wallMap[tostring(i)] == nil then
							targetSlot = i
							break
						end
					end
					if not targetSlot then
						reportApiError("NoFreeWallSlot")
						return
					end
				end

				local alreadyPlaced = plateRecord ~= nil and plateRecord.placement ~= nil
				local res = if alreadyPlaced
					then LaptopApi.movePlate(plateId, slotKind, targetSlot)
					else LaptopApi.placePlate(plateId, slotKind, targetSlot)
				if res.ok then
					LaptopWindow.showStatusMessage(
						if slotKind == "Wall" then "Номер повешен на Стену Почёта!" else "Номер установлен на стеллаж!",
						false
					)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onRemovePlate = function(plateId: string)
			runExclusiveAction(function()
				local res = LaptopApi.removePlateFromGarage(plateId)
				if res.ok then
					LaptopWindow.showStatusMessage("Номер убран обратно на склад.", false)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onSellPlate = function(plateId: string)
			runExclusiveAction(function()
				local snap = StateController.getSnapshot()
				local plateText = "Номер"
				if snap and snap.plates then
					for _, p in snap.plates do
						if p.id == plateId then
							plateText = PlateFormatter.formatFull(p.letters, p.digits, p.region)
							break
						end
					end
				end
				local res = LaptopApi.sellPlate(plateId)
				if res.ok then
					local amount = if typeof(res.creditedAmount) == "number"
						then (res.creditedAmount :: number)
						else 0
					NotificationController.notifyPlateSold(plateText, amount)
					LaptopWindow.showStatusMessage("Номер продан!", false)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onToggleLock = function(plateId: string, nextLocked: boolean)
			runExclusiveAction(function()
				local res = LaptopApi.setPlateLocked(plateId, nextLocked)
				if res.ok then
					LaptopWindow.showStatusMessage(
						if nextLocked then "Номер защищён замком." else "Замок с номера снят.",
						false
					)
				else
					reportApiError(res.error)
				end
			end)
		end,
	})
end

--- Initializes Laptop UI views, state subscriptions, proximity updates, and garage computer prompts.
function LaptopController.init()
	if initialized then
		return
	end
	initialized = true

	mountPages()

	local club=require(ControllersFolder:WaitForChild("ClubController") :: ModuleScript)
	HudView.setOnQuickAction(function(actionId: string)
		if actionId:sub(1,6)=="Mount:" then
			mountPlate(actionId:sub(7))
			return
		end
		if actionId:sub(1,6)=="Plate:" then
			InventoryPage.focusPlate(actionId:sub(7))
			LaptopController.openToPage("Inventory")
			return
		elseif actionId=="Leaderboard" or actionId=="Quests" or actionId=="Settings" or actionId=="Trade" then
			club.show(actionId)
			return
		elseif actionId=="Collection" then
			LaptopController.openToPage("Inventory")
			return
		elseif actionId=="Shop" or actionId=="Garage" or actionId=="Luck" then
			local drive=require(script.Parent.DriveController)
			drive.show(if actionId=="Shop" then "Store" else actionId)
			return
		end
		if actionId == "Roll" or actionId == "Upgrade" or actionId == "Inventory" then
			LaptopController.openToPage(actionId :: LaptopWindow.PageId)
		elseif actionId == "Upgrades" then
			LaptopController.openToPage("Upgrade")
		elseif actionId == "Vault" then
			LaptopController.openToPage("Inventory")
		elseif actionId == "Perks" or actionId == "Stats" then
			LaptopController.openToPage("Roll")
		end
	end)

	StateController.onStateChanged(function()
		renderFromState()
	end)
	StateController.onAutoRollStateChanged(function()
		renderFromState()
	end)
	ProximityController.onNearChanged(function(_, garageNum)
		if garageNum and #garageNum > 0 then
			ownedGarageNumber = garageNum
		end
		renderFromState()
	end)

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed then
				return
			end
			if LaptopWindow.isOpen() and input.KeyCode == Enum.KeyCode.Backspace then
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
