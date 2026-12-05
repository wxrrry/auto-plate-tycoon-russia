--!strict
--[[
	RemoteRegistry: Creates and exposes ReplicatedStorage/Remotes/Events and
	ReplicatedStorage/Remotes/Functions defined in RemotesSchema.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local NetFolder = Shared:WaitForChild("Net")
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

local RemoteRegistry = {}

local events: { [string]: RemoteEvent } = {}
local functions: { [string]: RemoteFunction } = {}
local initialized = false

local function getOrCreateFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

--- Initializes all Remotes in ReplicatedStorage before player/client sync starts.
function RemoteRegistry.init()
	if initialized then
		return
	end
	initialized = true

	local root = getOrCreateFolder(ReplicatedStorage, RemotesSchema.ROOT_FOLDER_NAME)
	local eventsFolder = getOrCreateFolder(root, RemotesSchema.EVENTS_FOLDER_NAME)
	local functionsFolder = getOrCreateFolder(root, RemotesSchema.FUNCTIONS_FOLDER_NAME)

	for _, eventName in RemotesSchema.Events do
		local existing = eventsFolder:FindFirstChild(eventName)
		local remoteEvent: RemoteEvent
		if existing and existing:IsA("RemoteEvent") then
			remoteEvent = existing
		else
			remoteEvent = Instance.new("RemoteEvent")
			remoteEvent.Name = eventName
			remoteEvent.Parent = eventsFolder
		end
		events[eventName] = remoteEvent
	end

	for _, funcName in RemotesSchema.Functions do
		local existing = functionsFolder:FindFirstChild(funcName)
		local remoteFunc: RemoteFunction
		if existing and existing:IsA("RemoteFunction") then
			remoteFunc = existing
		else
			remoteFunc = Instance.new("RemoteFunction")
			remoteFunc.Name = funcName
			remoteFunc.Parent = functionsFolder
		end
		functions[funcName] = remoteFunc
	end
end

--- Returns a registered RemoteEvent by schema name.
function RemoteRegistry.getEvent(name: string): RemoteEvent
	if not initialized then
		RemoteRegistry.init()
	end
	local event = events[name]
	if not event then
		error(`[RemoteRegistry] Unknown RemoteEvent '{name}'`)
	end
	return event
end

--- Returns a registered RemoteFunction by schema name.
function RemoteRegistry.getFunction(name: string): RemoteFunction
	if not initialized then
		RemoteRegistry.init()
	end
	local func = functions[name]
	if not func then
		error(`[RemoteRegistry] Unknown RemoteFunction '{name}'`)
	end
	return func
end

return RemoteRegistry
