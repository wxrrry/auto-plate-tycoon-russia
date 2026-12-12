--!strict
--[[
	StateController: Client-side read-only state cache synchronized with the
	authoritative server via GetInitialState, StateUpdated, AutoRollStateChanged,
	and AutoRollTick (plus manual roll recording from LaptopApi).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local NetFolder = Shared:WaitForChild("Net")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

export type ProfileSnapshot = GameTypes.ProfileSnapshot

export type LastDropEntry = {
	plate: GameTypes.PlateRecord,
	autoSold: boolean,
	soldPrice: number?,
}

type StateListener = (snapshot: ProfileSnapshot) -> ()
type AutoRollListener = (active: boolean, reason: string?) -> ()
type LastDropListener = (entries: { LastDropEntry }) -> ()

local MAX_LAST_DROP_COUNT = 2

local StateController = {}

local currentSnapshot: ProfileSnapshot? = nil
local autoRollActive = false
local lastAutoRollReason: string? = nil
local lastDrop: { LastDropEntry } = {}
local hasLiveLastDrop = false

local stateListeners: { StateListener } = {}
local autoRollListeners: { AutoRollListener } = {}
local lastDropListeners: { LastDropListener } = {}
local connections: { RBXScriptConnection } = {}
local initialized = false

local function emitState(snapshot: ProfileSnapshot)
	for _, listener in table.clone(stateListeners) do
		task.spawn(listener, snapshot)
	end
end

local function emitAutoRoll(active: boolean, reason: string?)
	for _, listener in table.clone(autoRollListeners) do
		task.spawn(listener, active, reason)
	end
end

local function emitLastDrop()
	local copy = table.clone(lastDrop)
	for _, listener in table.clone(lastDropListeners) do
		task.spawn(listener, copy)
	end
end

local function entriesMatch(a: { LastDropEntry }, b: { LastDropEntry }): boolean
	if #a ~= #b then
		return false
	end
	for i = 1, #a do
		if a[i].plate.id ~= b[i].plate.id or a[i].autoSold ~= b[i].autoSold or a[i].soldPrice ~= b[i].soldPrice then
			return false
		end
	end
	return true
end

local function extractFromRollResult(result: { [string]: any }): { LastDropEntry }
	local entries: { LastDropEntry } = {}
	if typeof(result.plates) ~= "table" then
		return entries
	end

	local autoSoldPrices: { [string]: number } = {}
	if typeof(result.autoSoldPlates) == "table" then
		for _, item in result.autoSoldPlates :: { any } do
			if typeof(item) == "table" and typeof(item.plate) == "table" and typeof(item.plate.id) == "string" then
				local price = if typeof(item.soldPrice) == "number" then (item.soldPrice :: number) else 0
				autoSoldPrices[item.plate.id :: string] = price
			end
		end
	end

	local plates = result.plates :: { any }
	local startIdx = #plates
	local stopIdx = math.max(1, startIdx - MAX_LAST_DROP_COUNT + 1)
	for i = startIdx, stopIdx, -1 do
		local plateRaw = plates[i]
		if typeof(plateRaw) == "table" and typeof(plateRaw.id) == "string" then
			local plate = plateRaw :: GameTypes.PlateRecord
			local soldPrice = autoSoldPrices[plate.id]
			table.insert(entries, {
				plate = plate,
				autoSold = soldPrice ~= nil,
				soldPrice = soldPrice,
			})
		end
	end

	return entries
end

local function applyRollResult(result: { [string]: any })
	local entries = extractFromRollResult(result)
	if #entries > 0 then
		lastDrop = entries
		hasLiveLastDrop = true
		emitLastDrop()
	end
end

local function seedFromSnapshot(snapshot: ProfileSnapshot)
	if snapshot.stats.totalRolled <= 0 then
		if #lastDrop > 0 or hasLiveLastDrop then
			lastDrop = {}
			hasLiveLastDrop = false
			emitLastDrop()
		end
		return
	end

	if hasLiveLastDrop then
		return
	end

	local seeded: { LastDropEntry } = {}
	local plates = snapshot.plates
	local startIdx = #plates
	local stopIdx = math.max(1, startIdx - MAX_LAST_DROP_COUNT + 1)
	for i = startIdx, stopIdx, -1 do
		local plate = plates[i]
		if plate and typeof(plate.id) == "string" then
			table.insert(seeded, {
				plate = plate,
				autoSold = false,
				soldPrice = nil,
			})
		end
	end

	if not entriesMatch(lastDrop, seeded) then
		lastDrop = seeded
		emitLastDrop()
	end
end

--- Initializes network listeners and fetches the initial server profile snapshot.
function StateController.init()
	if initialized then
		return
	end
	initialized = true

	local remotesRoot = ReplicatedStorage:WaitForChild(RemotesSchema.ROOT_FOLDER_NAME)
	local eventsFolder = remotesRoot:WaitForChild(RemotesSchema.EVENTS_FOLDER_NAME)
	local functionsFolder = remotesRoot:WaitForChild(RemotesSchema.FUNCTIONS_FOLDER_NAME)

	local luckChanged=eventsFolder:WaitForChild(RemotesSchema.Events.LuckChanged) :: RemoteEvent
	table.insert(connections,luckChanged.OnClientEvent:Connect(function(info:any)
		local snap=currentSnapshot
		if not snap or type(info)~="table" then return end
		if snap.luckInfo and snap.luckInfo.time>info.time then return end
		snap.luckInfo=info
		emitState(snap)
	end))
	local stateUpdatedEvent = eventsFolder:WaitForChild(RemotesSchema.Events.StateUpdated) :: RemoteEvent
	local autoRollStateEvent = eventsFolder:WaitForChild(RemotesSchema.Events.AutoRollStateChanged) :: RemoteEvent
	local autoRollTickEvent = eventsFolder:WaitForChild(RemotesSchema.Events.AutoRollTick) :: RemoteEvent
	local getInitialStateFn = functionsFolder:WaitForChild(RemotesSchema.Functions.GetInitialState) :: RemoteFunction

	table.insert(
		connections,
		stateUpdatedEvent.OnClientEvent:Connect(function(snapshot: unknown)
			if typeof(snapshot) == "table" then
				currentSnapshot = snapshot :: ProfileSnapshot
				seedFromSnapshot(currentSnapshot :: ProfileSnapshot)
				emitState(currentSnapshot :: ProfileSnapshot)
			end
		end)
	)

	table.insert(
		connections,
		autoRollStateEvent.OnClientEvent:Connect(function(active: unknown, reason: unknown)
			if typeof(active) == "boolean" then
				autoRollActive = active :: boolean
				lastAutoRollReason = if typeof(reason) == "string" then (reason :: string) else nil
				emitAutoRoll(autoRollActive, lastAutoRollReason)
			end
		end)
	)

	table.insert(
		connections,
		autoRollTickEvent.OnClientEvent:Connect(function(tickResult: unknown)
			if typeof(tickResult) == "table" then
				local res = tickResult :: { [string]: any }
				if res.ok == true then
					applyRollResult(res)
				end
			end
		end)
	)

	-- Fetch initial snapshot asynchronously without blocking other client setup
	task.spawn(function()
		for attempt = 1, 3 do
			local ok, result = pcall(function()
				return getInitialStateFn:InvokeServer()
			end)
			if ok and typeof(result) == "table" then
				currentSnapshot = result :: ProfileSnapshot
				seedFromSnapshot(currentSnapshot :: ProfileSnapshot)
				emitState(currentSnapshot :: ProfileSnapshot)
				emitAutoRoll(autoRollActive, lastAutoRollReason)
				return
			end
			if attempt < 3 then
				task.wait(1)
			end
		end
		warn("[StateController] Failed to fetch initial profile state from server.")
	end)
end

--- Records a successful manual RollPlates result into the live lastDrop cache.
function StateController.recordManualRoll(result: { [string]: any })
	if typeof(result) == "table" and result.ok == true then
		applyRollResult(result)
	end
end

--- Returns up to 2 newest rolled plates (with auto-sell metadata).
function StateController.getLastDrop(): { LastDropEntry }
	return table.clone(lastDrop)
end

--- Returns the latest cached read-only ProfileSnapshot from the server, if loaded.
function StateController.getSnapshot(): ProfileSnapshot?
	return currentSnapshot
end

--- Returns whether server auto-roll is currently active for this client.
function StateController.isAutoRollActive(): boolean
	return autoRollActive
end

--- Returns the last stop/status reason received for auto-roll, if any.
function StateController.getLastAutoRollReason(): string?
	return lastAutoRollReason
end

--- Subscribes to server state updates; immediately calls `listener` if snapshot is already cached.
function StateController.onStateChanged(listener: StateListener): () -> ()
	table.insert(stateListeners, listener)
	if currentSnapshot then
		task.spawn(listener, currentSnapshot)
	end
	return function()
		local idx = table.find(stateListeners, listener)
		if idx then
			table.remove(stateListeners, idx)
		end
	end
end

--- Subscribes to auto-roll state changes; immediately calls `listener` with current state.
function StateController.onAutoRollStateChanged(listener: AutoRollListener): () -> ()
	table.insert(autoRollListeners, listener)
	task.spawn(listener, autoRollActive, lastAutoRollReason)
	return function()
		local idx = table.find(autoRollListeners, listener)
		if idx then
			table.remove(autoRollListeners, idx)
		end
	end
end

--- Subscribes to live last-drop updates; immediately calls `listener` if data is available.
function StateController.onLastDropChanged(listener: LastDropListener): () -> ()
	table.insert(lastDropListeners, listener)
	if currentSnapshot ~= nil or hasLiveLastDrop then
		task.spawn(listener, table.clone(lastDrop))
	end
	return function()
		local idx = table.find(lastDropListeners, listener)
		if idx then
			table.remove(lastDropListeners, idx)
		end
	end
end

return StateController
