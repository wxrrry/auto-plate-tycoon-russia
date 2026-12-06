--!strict
--[[
	AutoRollService: Server-authoritative online-only automated plate rolling.
	Uses unlocked multi-roll power and auto-sell filters via PlateRollService,
	enforces single-loop-per-player ownership, preserves cooldown across rapid
	stop/start toggles, and stops safely on low funds, full collection, leave,
	session loss, or server shutdown. Never runs offline or auto-starts on join.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local NetFolder = Shared:WaitForChild("Net")

local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

local ServerFolder = script.Parent.Parent
local NetServerFolder = ServerFolder:WaitForChild("Net")
local ServicesFolder = ServerFolder:WaitForChild("Services")

local RemoteRegistry = require(NetServerFolder:WaitForChild("RemoteRegistry") :: ModuleScript)
local RateLimiter = require(NetServerFolder:WaitForChild("RateLimiter") :: ModuleScript)
local InputValidator = require(NetServerFolder:WaitForChild("InputValidator") :: ModuleScript)

local PlayerDataService = require(ServicesFolder:WaitForChild("PlayerDataService") :: ModuleScript)
local EconomyService = require(ServicesFolder:WaitForChild("EconomyService") :: ModuleScript)
local GarageOwnershipService = require(ServicesFolder:WaitForChild("GarageOwnershipService") :: ModuleScript)
local PlateRollService = require(ServicesFolder:WaitForChild("PlateRollService") :: ModuleScript)

export type ToggleAutoRollResult = {
	ok: boolean,
	error: string?,
	requestId: string?,
	active: boolean?,
}

local MAX_COMPUTER_DISTANCE_STUDS = 22
local TOGGLE_COOLDOWN_SECONDS = 0.45

local STOP_REASONS_TEXT: { [string]: string } = {
	InsufficientFunds = "Автокрутка остановлена: недостаточно средств.",
	CollectionFull = "Автокрутка остановлена: коллекция заполнена.",
	AutoRollLocked = "Автокрутка не разблокирована.",
	ProfileNotReady = "Автокрутка остановлена: профиль недоступен.",
	ProfileUnloading = "Автокрутка остановлена: завершение сессии.",
	CriticalError = "Автокрутка остановлена из-за ошибки сервера.",
}

local AutoRollService = {}

local toggleLimiter = RateLimiter.new(2, TOGGLE_COOLDOWN_SECONDS * 2)
local activePlayers: { [Player]: boolean } = {}
local loopGenerations: { [Player]: number } = {}
local loopThreads: { [Player]: thread } = {}
local lastTickClock: { [Player]: number } = {}
local requestDedup = InputValidator.createRequestDeduplicator(32)
local isShuttingDown = false
local started = false

local function notifyPlayer(player: Player, level: string, message: string)
	if player.Parent ~= Players then
		return
	end
	local notifyEvent = RemoteRegistry.getEvent(RemotesSchema.Events.Notify)
	notifyEvent:FireClient(player, {
		level = level,
		message = message,
	})
end

local function emitAutoRollState(player: Player, active: boolean, reason: string?)
	if player.Parent ~= Players then
		return
	end
	local stateEvent = RemoteRegistry.getEvent(RemotesSchema.Events.AutoRollStateChanged)
	stateEvent:FireClient(player, active, reason)
end

local function getAutoRollInterval(player: Player): number?
	local snapshot = PlayerDataService.getProfileSnapshot(player)
	if not snapshot then
		return nil
	end
	if not snapshot.unlocks.autoRoll or snapshot.upgrades.autoRoll < 1 then
		return nil
	end
	local spec = EconomyConfig.AUTO_ROLL_LEVELS[snapshot.upgrades.autoRoll]
	if not spec or not spec.intervalSeconds then
		return nil
	end
	local preserve = EconomyService.getActivePreserveBuff(snapshot.cellarBuffs)
	local speedMult = if preserve then preserve.autoRollSpeedMultiplier else 1.0
	return math.max(0.45, spec.intervalSeconds * speedMult)
end

--- Stops automated rolling for `player` immediately and cleans up its active loop thread.
function AutoRollService.stopForPlayer(player: Player, reason: string?, notifyClient: boolean?)
	local wasActive = activePlayers[player] == true
	activePlayers[player] = nil
	loopGenerations[player] = (loopGenerations[player] or 0) + 1

	local existingThread = loopThreads[player]
	if existingThread then
		loopThreads[player] = nil
		if existingThread ~= coroutine.running() then
			pcall(task.cancel, existingThread)
		end
	end

	if wasActive then
		emitAutoRollState(player, false, reason)
		if notifyClient and reason and STOP_REASONS_TEXT[reason] then
			notifyPlayer(player, "Warning", STOP_REASONS_TEXT[reason])
		end
	end
end

local function runLoopForPlayer(player: Player, generation: number)
	while
		not isShuttingDown
		and activePlayers[player] == true
		and loopGenerations[player] == generation
		and player.Parent == Players
		and PlayerDataService.isProfileReady(player)
	do
		local interval = getAutoRollInterval(player)
		if not interval then
			AutoRollService.stopForPlayer(player, "AutoRollLocked", true)
			break
		end

		-- Enforce remaining cooldown since the previous auto-roll tick so rapid stop/start cannot speed up rolls
		local lastTime = lastTickClock[player] or 0
		local elapsed = os.clock() - lastTime
		local waitSeconds = math.max(0.25, interval - elapsed)
		task.wait(waitSeconds)

		if
			isShuttingDown
			or activePlayers[player] ~= true
			or loopGenerations[player] ~= generation
			or player.Parent ~= Players
			or not PlayerDataService.isProfileReady(player)
		then
			break
		end

		local ok, result = pcall(PlateRollService.executeAutoRollCycle, player)
		if not ok then
			warn(`[AutoRollService] Critical cycle error for {player.Name}: {result}`)
			AutoRollService.stopForPlayer(player, "CriticalError", true)
			break
		end

		if result.ok then
			lastTickClock[player] = os.clock()
			if player.Parent == Players then
				local tickEvent = RemoteRegistry.getEvent(RemotesSchema.Events.AutoRollTick)
				tickEvent:FireClient(player, result)
			end
		else
			local errCode = result.error or "CriticalError"
			if errCode == "RollInProgress" then
				-- Transient overlap with a manual click; skip this cycle without disabling automation
				lastTickClock[player] = os.clock()
			else
				AutoRollService.stopForPlayer(player, errCode, true)
				break
			end
		end
	end
end

--- Enables or disables automated rolling for `player` during the active online session.
function AutoRollService.setEnabled(player: Player, enabled: boolean): ToggleAutoRollResult
	if typeof(enabled) ~= "boolean" then
		return { ok = false, error = "InvalidEnabledFlag" }
	end

	if isShuttingDown then
		return { ok = false, error = "ServerShuttingDown" }
	end

	if not enabled then
		AutoRollService.stopForPlayer(player, "UserDisabled", false)
		return { ok = true, active = false }
	end

	if activePlayers[player] == true then
		return { ok = true, active = true }
	end

	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end

	local snapshot = PlayerDataService.getProfileSnapshot(player)
	if not snapshot or not snapshot.unlocks.autoRoll or snapshot.upgrades.autoRoll < 1 then
		return { ok = false, error = "AutoRollLocked" }
	end

	local batchCount = math.clamp(snapshot.automation.selectedRollCount, 1, snapshot.upgrades.multiRoll)
	local preserve = EconomyService.getActivePreserveBuff(snapshot.cellarBuffs)
	local costMult = if preserve then preserve.rollCostMultiplier else 1.0
	local requiredCost = EconomyConfig.getRollCost(batchCount, costMult) or EconomyConfig.ROLL_COST
	if snapshot.balance < requiredCost then
		return { ok = false, error = "InsufficientFunds" }
	end

	if #snapshot.plates + batchCount > ProfileConfig.MAX_COLLECTION_SIZE then
		return { ok = false, error = "CollectionFull" }
	end

	local nextGen = (loopGenerations[player] or 0) + 1
	loopGenerations[player] = nextGen
	activePlayers[player] = true

	emitAutoRollState(player, true, nil)

	local thread = task.spawn(runLoopForPlayer, player, nextGen)
	loopThreads[player] = thread

	return { ok = true, active = true }
end

--- Returns true if automated rolling is currently running for `player`.
function AutoRollService.isAutoRollActive(player: Player): boolean
	return activePlayers[player] == true
end

--- Starts RemoteFunction handler and lifecycle shutdown/cleanup hooks.
function AutoRollService.start()
	if started then
		return
	end
	started = true

	RemoteRegistry.init()

	local setAutoRollFn = RemoteRegistry.getFunction(RemotesSchema.Functions.SetAutoRollEnabled)
	setAutoRollFn.OnServerInvoke = function(
		player: Player,
		enabledRaw: unknown,
		requestIdRaw: unknown
	): ToggleAutoRollResult
		local requestId = InputValidator.sanitizeRequestId(requestIdRaw, 64)
		if not requestId then
			return { ok = false, error = "InvalidRequestId" }
		end
		if requestDedup:isDuplicate(player, requestId) then
			return { ok = false, error = "DuplicateRequest", requestId = requestId }
		end
		if not toggleLimiter:allow(player) then
			return { ok = false, error = "RateLimited", requestId = requestId }
		end
		if typeof(enabledRaw) ~= "boolean" then
			return { ok = false, error = "InvalidEnabledFlag", requestId = requestId }
		end

		-- Turning ON requires standing at their own garage laptop; turning OFF is allowed anytime
		if enabledRaw == true then
			local ownedGarage = GarageOwnershipService.getPlayerGarage(player)
			if not InputValidator.isNearOwnGarageComputer(player, ownedGarage, MAX_COMPUTER_DISTANCE_STUDS) then
				return { ok = false, error = "NotAtGarageComputer", requestId = requestId }
			end
		end

		local res = AutoRollService.setEnabled(player, enabledRaw)
		res.requestId = requestId
		return res
	end

	PlayerDataService.onProfileUnloading(function(player: Player)
		AutoRollService.stopForPlayer(player, "ProfileUnloading", false)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		AutoRollService.stopForPlayer(player, "PlayerRemoving", false)
		toggleLimiter:clearPlayer(player)
		lastTickClock[player] = nil
		requestDedup:clearPlayer(player)
	end)

	game:BindToClose(function()
		isShuttingDown = true
		local playersToStop: { Player } = {}
		for player, _ in activePlayers do
			table.insert(playersToStop, player)
		end
		for _, player in playersToStop do
			AutoRollService.stopForPlayer(player, "ServerShutdown", false)
		end
	end)
end

return AutoRollService
