--!strict
--[[
	StateController: Client-side read-only state cache synchronized with the
	authoritative server via GetInitialState, StateUpdated, and AutoRollStateChanged.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local NetFolder = Shared:WaitForChild("Net")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

export type ProfileSnapshot = GameTypes.ProfileSnapshot

type StateListener = (snapshot: ProfileSnapshot) -> ()
type AutoRollListener = (active: boolean, reason: string?) -> ()

local StateController = {}

local currentSnapshot: ProfileSnapshot? = nil
local autoRollActive = false
local lastAutoRollReason: string? = nil

local stateListeners: { StateListener } = {}
local autoRollListeners: { AutoRollListener } = {}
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

--- Initializes network listeners and fetches the initial server profile snapshot.
function StateController.init()
	if initialized then
		return
	end
	initialized = true

	local remotesRoot = ReplicatedStorage:WaitForChild(RemotesSchema.ROOT_FOLDER_NAME)
	local eventsFolder = remotesRoot:WaitForChild(RemotesSchema.EVENTS_FOLDER_NAME)
	local functionsFolder = remotesRoot:WaitForChild(RemotesSchema.FUNCTIONS_FOLDER_NAME)

	local stateUpdatedEvent = eventsFolder:WaitForChild(RemotesSchema.Events.StateUpdated) :: RemoteEvent
	local autoRollStateEvent = eventsFolder:WaitForChild(RemotesSchema.Events.AutoRollStateChanged) :: RemoteEvent
	local getInitialStateFn = functionsFolder:WaitForChild(RemotesSchema.Functions.GetInitialState) :: RemoteFunction

	table.insert(
		connections,
		stateUpdatedEvent.OnClientEvent:Connect(function(snapshot: unknown)
			if typeof(snapshot) == "table" then
				currentSnapshot = snapshot :: ProfileSnapshot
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

	-- Fetch initial snapshot asynchronously without blocking other client setup
	task.spawn(function()
		for attempt = 1, 3 do
			local ok, result = pcall(function()
				return getInitialStateFn:InvokeServer()
			end)
			if ok and typeof(result) == "table" then
				currentSnapshot = result :: ProfileSnapshot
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

return StateController
