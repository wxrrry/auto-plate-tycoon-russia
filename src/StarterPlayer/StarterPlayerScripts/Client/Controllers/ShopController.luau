--!strict
--[[
	ShopController: Client controller for the Tea Shop ("Чайная лавка") near the KPP barrier.
	Listens for `OpenShopPrompt`, syncs shared lobby stock updates (`ShopStateUpdated`),
	opens ShopWindow cleanly with control suspension, and dispatches Buy/Use RPCs.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local NetFolder = Shared:WaitForChild("Net")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

local ControllersFolder = script.Parent
local StateController = require(ControllersFolder:WaitForChild("StateController") :: ModuleScript)
local NotificationController = require(ControllersFolder:WaitForChild("NotificationController") :: ModuleScript)
local LaptopApi = require(ControllersFolder:WaitForChild("LaptopApi") :: ModuleScript)

local UIRoot = ControllersFolder.Parent:WaitForChild("UI")
local BasementWindow = require(UIRoot:WaitForChild("Basement"):WaitForChild("BasementWindow") :: ModuleScript)
local LaptopWindow = require(UIRoot:WaitForChild("Laptop"):WaitForChild("LaptopWindow") :: ModuleScript)
local ShopWindow = require(UIRoot:WaitForChild("Shop"):WaitForChild("ShopWindow") :: ModuleScript)

type ShopStateSnapshot = GameTypes.ShopStateSnapshot

local ShopController = {}

local localPlayer = Players.LocalPlayer
local initialized = false
local actionLock = false
local controlsDisabled = false
local cachedShopState: ShopStateSnapshot? = nil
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
	return if okCtrl then controls else nil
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

local function renderFromState()
	local snapshot = StateController.getSnapshot()
	if snapshot then
		ShopWindow.render(snapshot, cachedShopState, actionLock or LaptopApi.isBusy())
	end
end

local function fetchShopStateAsync()
	task.spawn(function()
		local res = LaptopApi.getShopState()
		if res and typeof(res.offers) == "table" then
			cachedShopState = (res :: any) :: ShopStateSnapshot
			renderFromState()
		end
	end)
end

local function reportShopError(errorCode: string?)
	local code = errorCode or "OperationFailed"
	NotificationController.notifyErrorCode(code)
	if code == "NotAtTeaShop" then
		ShopWindow.showStatusMessage("Подойдите ближе к Чайной лавке у шлагбаума.", true)
	elseif code == "OutOfStock" then
		ShopWindow.showStatusMessage("Этот товар уже раскупили в текущем завозе.", true)
	elseif code == "InsufficientFunds" then
		ShopWindow.showStatusMessage("Недостаточно рублей для покупки.", true)
	elseif code == "StrongerBuffActive" then
		ShopWindow.showStatusMessage("Уже активен более сильный чайный бафф этого типа.", true)
	elseif code == "NoFreeRackSlot" then
		ShopWindow.showStatusMessage("Стеллаж заполнен — освободите место перед открытием билета.", true)
	elseif code == "CollectionFull" then
		ShopWindow.showStatusMessage("Коллекция заполнена — продайте лишние номера или сложите в подвал.", true)
	else
		ShopWindow.showStatusMessage(`Ошибка: {code}`, true)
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
			warn(`[ShopController] Action error: {err}`)
		end
		actionLock = false
		renderFromState()
	end)
end

--- Opens the Tea Shop window on `"Market"` or `"Inventory"`.
function ShopController.open(tab: ShopWindow.ShopTab?)
	if ShopWindow.isOpen() or LaptopWindow.isOpen() or BasementWindow.isOpen() then
		return
	end
	if not StateController.getSnapshot() then
		NotificationController.push("OperationError", "Загрузка профиля", "Подождите пару секунд, профиль ещё загружается.")
		return
	end

	setCharacterControlsEnabled(false)
	ShopWindow.open(tab or "Market")
	fetchShopStateAsync()
	renderFromState()
end

function ShopController.close()
	if ShopWindow.isOpen() then
		ShopWindow.close()
	end
	setCharacterControlsEnabled(true)
end

--- Initializes Tea Shop UI, RemoteEvent listeners, and `OpenShopPrompt` discovery.
function ShopController.init()
	if initialized then
		return
	end
	initialized = true

	ShopWindow.mount({
		onCloseRequested = function()
			ShopController.close()
		end,
		onBuyItem = function(itemId: string)
			runExclusiveAction(function()
				local res = LaptopApi.buyShopItem(itemId)
				if res.shopState then
					cachedShopState = res.shopState :: ShopStateSnapshot
				end
				if res.ok then
					NotificationController.notifyShopBought(itemId)
					ShopWindow.showStatusMessage("Покупка добавлена в ваш инвентарь!", false)
				else
					reportShopError(res.error)
				end
			end)
		end,
		onUseItem = function(itemId: string)
			runExclusiveAction(function()
				local res = LaptopApi.useShopItem(itemId)
				if res.ok then
					NotificationController.notifyShopUsed(res)
					if res.kind == "Ticket" then
						ShopWindow.showStatusMessage("Билет открыт! Новый номер уже размещён на стеллаже.", false)
					else
						ShopWindow.showStatusMessage("Бафф активирован и добавлен к текущим бонусам.", false)
					end
				else
					reportShopError(res.error)
				end
			end)
		end,
	})

	StateController.onStateChanged(function()
		renderFromState()
	end)

	task.spawn(function()
		local remotesRoot = ReplicatedStorage:WaitForChild(RemotesSchema.ROOT_FOLDER_NAME, 15)
		if not remotesRoot then
			return
		end
		local eventsFolder = remotesRoot:WaitForChild(RemotesSchema.EVENTS_FOLDER_NAME, 15)
		local shopUpdated = if eventsFolder then eventsFolder:WaitForChild(RemotesSchema.Events.ShopStateUpdated, 15) else nil
		if shopUpdated and shopUpdated:IsA("RemoteEvent") then
			table.insert(
				connections,
				shopUpdated.OnClientEvent:Connect(function(shopSnap: unknown)
					if typeof(shopSnap) == "table" then
						cachedShopState = shopSnap :: ShopStateSnapshot
						renderFromState()
					end
				end)
			)
		end
		fetchShopStateAsync()
	end)

	table.insert(
		connections,
		ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, triggerPlayer: Player)
			if triggerPlayer == localPlayer and prompt.Name == "OpenShopPrompt" then
				ShopController.open("Market")
			end
		end)
	)

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed then
				return
			end
			if ShopWindow.isOpen() and (input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.Backspace) then
				ShopController.close()
			end
		end)
	)

	table.insert(
		connections,
		localPlayer.CharacterRemoving:Connect(function()
			if ShopWindow.isOpen() or controlsDisabled then
				ShopController.close()
			end
		end)
	)

	task.spawn(function()
		while initialized do
			task.wait(1)
			ShopWindow.tickTimers()
		end
	end)
end

return ShopController
