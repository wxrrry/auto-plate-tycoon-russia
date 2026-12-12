--!strict
--[[
	PlayerDataService: Server-authoritative player profile management built on
	MadStudioRoblox/ProfileStore. Handles session locking, automatic retries,
	DataStore error & critical state diagnostics, schema reconciliation/migration,
	atomic server mutations, and safe session termination.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local Progress = require(script.Parent.DriveProgress)
local ProfileSchema = require(script.Parent:WaitForChild("ProfileSchema") :: ModuleScript)

local VendorFolder = script.Parent.Parent:WaitForChild("Vendor")
local ProfileStore = require(VendorFolder:WaitForChild("ProfileStore") :: ModuleScript) :: any

export type PlayerProfile = GameTypes.PlayerProfile
export type ProfileSnapshot = GameTypes.ProfileSnapshot

type ProfileSignal = {
	Connect: (self: ProfileSignal, callback: (...any) -> ()) -> { Disconnect: (self: any) -> () },
}

type ProfileObject = {
	Data: PlayerProfile,
	LastSavedData: PlayerProfile,
	OnSessionEnd: ProfileSignal,
	OnSave: ProfileSignal,
	OnAfterSave: ProfileSignal,
	IsActive: (self: ProfileObject) -> boolean,
	Reconcile: (self: ProfileObject) -> (),
	AddUserId: (self: ProfileObject, userId: number) -> (),
	Save: (self: ProfileObject) -> (),
	EndSession: (self: ProfileObject) -> (),
}

type ProfileStoreInstance = {
	StartSessionAsync: (
		self: ProfileStoreInstance,
		profileKey: string,
		params: { Cancel: (() -> boolean)?, Steal: boolean? }?
	) -> ProfileObject?,
}

type LoadState = "Loading" | "Loaded" | "Failed" | "Ended"

local PlayerDataService = {}

local INFINITE_MONEY_USERNAMES: { [string]: boolean } = {
	ghostfurys = true,
}

local function hasInfiniteMoney(player: Player): boolean
	return INFINITE_MONEY_USERNAMES[string.lower(player.Name)] == true
end

local playerStore: ProfileStoreInstance? = nil
local profiles: { [Player]: ProfileObject } = {}
local loadStates: { [number]: LoadState } = {}
local activeMutations: { [number]: boolean } = {}
local unloadingEmitted: { [number]: boolean } = {}
local pendingSaveTasks: { [number]: thread } = {}
local lastSaveClock: { [number]: number } = {}

local SAVE_DEBOUNCE_SECONDS = 15

local function cancelPendingSave(userId: number)
	local pending = pendingSaveTasks[userId]
	if pending then
		pendingSaveTasks[userId] = nil
		pcall(task.cancel, pending)
	end
end

local function scheduleDebouncedSave(player: Player)
	local userId = player.UserId
	local profile = profiles[player]
	if not profile or loadStates[userId] ~= "Loaded" or not profile:IsActive() then
		return
	end

	local nowClock = os.clock()
	local elapsed = nowClock - (lastSaveClock[userId] or 0)
	if elapsed >= SAVE_DEBOUNCE_SECONDS then
		cancelPendingSave(userId)
		lastSaveClock[userId] = nowClock
		profile:Save()
		return
	end

	if pendingSaveTasks[userId] then
		return
	end

	local delayTime = math.max(0.5, SAVE_DEBOUNCE_SECONDS - elapsed)
	pendingSaveTasks[userId] = task.delay(delayTime, function()
		pendingSaveTasks[userId] = nil
		local activeProfile = profiles[player]
		if activeProfile and loadStates[userId] == "Loaded" and activeProfile:IsActive() then
			lastSaveClock[userId] = os.clock()
			activeProfile:Save()
		end
	end)
end

local loadedListeners: { (player: Player, snapshot: PlayerProfile) -> () } = {}
local changedListeners: { (player: Player, snapshot: PlayerProfile) -> () } = {}
local unloadingListeners: { (player: Player) -> () } = {}

local started = false

local function getStore(): ProfileStoreInstance
	if playerStore then
		return playerStore
	end
	local created = ProfileStore.New(ProfileConfig.DATASTORE_NAME, ProfileSchema.createTemplate()) :: ProfileStoreInstance
	playerStore = created
	return created
end

local function publishStats(player: Player, profile: PlayerProfile)
	player:SetAttribute("BoardLevel", profile.level or 1)
	player:SetAttribute("BoardCount", #profile.plates)
	player:SetAttribute("BoardCash", profile.balance)
end

local function emitLoaded(player: Player, profileData: PlayerProfile)
	publishStats(player, profileData)
	for _, listener in table.clone(loadedListeners) do
		local snap = ProfileSchema.deepClone(profileData)
		task.spawn(function()
			local ok, err = pcall(listener, player, snap)
			if not ok then
				warn(`[PlayerDataService] onProfileLoaded listener error: {err}`)
			end
		end)
	end
end

local function emitChanged(player: Player, profileData: PlayerProfile)
	publishStats(player, profileData)
	for _, listener in table.clone(changedListeners) do
		local snap = ProfileSchema.deepClone(profileData)
		task.spawn(function()
			local ok, err = pcall(listener, player, snap)
			if not ok then
				warn(`[PlayerDataService] onProfileChanged listener error: {err}`)
			end
		end)
	end
end

local function emitUnloadingOnce(player: Player)
	local userId = player.UserId
	if unloadingEmitted[userId] then
		return
	end
	unloadingEmitted[userId] = true
	for _, listener in table.clone(unloadingListeners) do
		local ok, err = pcall(listener, player)
		if not ok then
			warn(`[PlayerDataService] onProfileUnloading listener error: {err}`)
		end
	end
end

local function onPlayerAdded(player: Player)
	local userId = player.UserId
	if loadStates[userId] == "Loading" or profiles[player] ~= nil then
		return
	end

	loadStates[userId] = "Loading"
	unloadingEmitted[userId] = nil

	local store = getStore()
	local profileKey = `Player_{userId}`

	local profile = store:StartSessionAsync(profileKey, {
		Cancel = function(): boolean
			return player.Parent ~= Players or ProfileStore.IsClosing == true
		end,
	})

	if profile == nil then
		-- CRITICAL: Never assign empty defaults when ProfileStore cannot start the session.
		if player.Parent == Players then
			loadStates[userId] = "Failed"
			warn(`[PlayerDataService] Could not start ProfileStore session for {player.Name} ({userId}). Kicking safely.`)
			player:Kick("Не удалось загрузить ваш профиль. Пожалуйста, перезайдите через пару минут.")
		else
			loadStates[userId] = nil
		end
		return
	end

	-- Guard against player disconnecting just as StartSessionAsync completed
	if player.Parent ~= Players then
		profile:EndSession()
		loadStates[userId] = nil
		return
	end

	-- Reject newer save schemas BEFORE Reconcile() so an older server never touches newer fields
	local rawDataVersion = (profile.Data :: any).dataVersion
	if typeof(rawDataVersion) == "number" and math.floor(rawDataVersion) > ProfileConfig.DATA_VERSION then
		warn(`[PlayerDataService] Rejecting newer save schema v{rawDataVersion} for {userId}`)
		profile:EndSession()
		loadStates[userId] = "Failed"
		player:Kick("Ваш профиль сохранён в более новой версии сервера. Перезайдите позже.")
		return
	end

	profile:AddUserId(userId)
	profile:Reconcile()

	local migratedOk, sanitizedData, migrateErr = ProfileSchema.migrateAndSanitize(profile.Data, os.time())
	if not migratedOk or not sanitizedData then
		warn(`[PlayerDataService] Schema/migration rejected for {userId}: {migrateErr}`)
		profile:EndSession()
		loadStates[userId] = "Failed"
		if player.Parent == Players then
			player:Kick("Ваш профиль сохранён в более новой версии сервера. Перезайдите позже.")
		end
		return
	end

	profile.Data = sanitizedData
	if hasInfiniteMoney(player) then
		profile.Data.balance = EconomyConfig.MAX_BALANCE
	end

	profile.OnSessionEnd:Connect(function()
		cancelPendingSave(userId)
		lastSaveClock[userId] = nil
		emitUnloadingOnce(player)
		profiles[player] = nil
		if player.Parent == Players then
			loadStates[userId] = "Ended"
			player:Kick("Игровая сессия профиля завершена. Пожалуйста, перезайдите в игру.")
		else
			loadStates[userId] = nil
			unloadingEmitted[userId] = nil
		end
	end)

	if player.Parent ~= Players or not profile:IsActive() then
		profile:EndSession()
		loadStates[userId] = "Ended"
		return
	end

	profiles[player] = profile
	loadStates[userId] = "Loaded"
	emitLoaded(player, profile.Data)
end

local function onPlayerRemoving(player: Player)
	local userId = player.UserId
	cancelPendingSave(userId)
	lastSaveClock[userId] = nil
	local profile = profiles[player]
	if profile then
		emitUnloadingOnce(player)
		profiles[player] = nil
		loadStates[userId] = "Ended"
		profile:EndSession()
	elseif loadStates[userId] == "Failed" or loadStates[userId] == "Ended" then
		loadStates[userId] = nil
		unloadingEmitted[userId] = nil
	end
end

--- Starts ProfileStore diagnostics and player lifecycle hooks.
function PlayerDataService.start()
	if started then
		return
	end
	started = true

	pcall(function()
		ProfileStore.SetConstant("AUTO_SAVE_PERIOD", 60)
	end)

	-- Initialize store early so ProfileStore template & BindToClose are registered
	getStore()

	task.delay(4, function()
		local dsState = ProfileStore.DataStoreState
		if dsState ~= "Access" and RunService:IsStudio() then
			warn(
				`[PlayerDataService] ProfileStore DataStoreState="{dsState}". `
					.. "В Studio прогресс сохраняется между перезаходами только после публикации плейса и включения Game Settings -> Security -> Enable Studio Access to API Services."
			)
		end
	end)

	game:BindToClose(function()
		local tracked: { ProfileObject } = {}
		for player, profile in table.clone(profiles) do
			cancelPendingSave(player.UserId)
			emitUnloadingOnce(player)
			profiles[player] = nil
			loadStates[player.UserId] = "Ended"
			if profile:IsActive() then
				table.insert(tracked, profile)
				profile:EndSession()
			end
		end
		local maxWait = if RunService:IsStudio() then 3.0 else 8.0
		local startedWait = os.clock()
		while os.clock() - startedWait < maxWait do
			local anyActive = false
			for _, profile in tracked do
				if profile:IsActive() then
					anyActive = true
					break
				end
			end
			if not anyActive then
				break
			end
			task.wait(0.1)
		end
	end)

	ProfileStore.OnError:Connect(function(message: string, storeName: string, profileKey: string)
		warn(`[PlayerDataService / ProfileStore] Error ({storeName} / {profileKey}): {message}`)
	end)

	ProfileStore.OnOverwrite:Connect(function(storeName: string, profileKey: string)
		warn(`[PlayerDataService / ProfileStore] Key overwritten due to invalid structure ({storeName} / {profileKey})`)
	end)

	ProfileStore.OnCriticalToggle:Connect(function(isCritical: boolean)
		if isCritical then
			warn("[PlayerDataService / ProfileStore] Entered CRITICAL DataStore state!")
		else
			warn("[PlayerDataService / ProfileStore] Recovered from CRITICAL DataStore state.")
		end
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

--- Returns true if the player's ProfileStore session is loaded and active.
function PlayerDataService.isProfileReady(player: Player): boolean
	local profile = profiles[player]
	return profile ~= nil and loadStates[player.UserId] == "Loaded" and profile:IsActive()
end

--- Yields until the player's profile is loaded (or fails/leaves/times out), returning a snapshot.
function PlayerDataService.waitForProfile(player: Player, timeoutSeconds: number?): PlayerProfile?
	local timeout = timeoutSeconds or 15
	local deadline = os.clock() + timeout
	local userId = player.UserId

	while os.clock() < deadline do
		local profile = profiles[player]
		if profile and loadStates[userId] == "Loaded" and profile:IsActive() then
			return ProfileSchema.deepClone(profile.Data)
		end
		local state = loadStates[userId]
		if state == "Failed" or state == "Ended" or player.Parent ~= Players then
			return nil
		end
		task.wait(0.05)
	end

	return nil
end

--- Returns a deep-cloned server snapshot of the player's profile.
function PlayerDataService.getProfileSnapshot(player: Player): PlayerProfile?
	local profile = profiles[player]
	if not profile or not profile:IsActive() then
		return nil
	end
	return ProfileSchema.deepClone(profile.Data)
end

--- Returns a deep-cloned client-safe snapshot of the player's profile.
function PlayerDataService.getClientSnapshot(player: Player): ProfileSnapshot?
	local profile = profiles[player]
	if not profile or not profile:IsActive() then
		return nil
	end
	return ProfileSchema.toClientSnapshot(profile.Data)
end

--- Atomically mutates an active profile on the server.
--- Mutator runs synchronously on a working copy and must NOT yield; returning false or throwing rolls back cleanly.
function PlayerDataService.updateProfile(
	player: Player,
	mutator: (profile: PlayerProfile) -> (boolean, string?)
): (boolean, string?)
	local userId = player.UserId
	local profile = profiles[player]
	if not profile or loadStates[userId] ~= "Loaded" or not profile:IsActive() then
		return false, "ProfileNotActive"
	end
	if activeMutations[userId] then
		return false, "ConcurrentMutationBlocked"
	end

	activeMutations[userId] = true
	local workingCopy = ProfileSchema.deepClone(profile.Data)
	if hasInfiniteMoney(player) then
		workingCopy.balance = EconomyConfig.MAX_BALANCE
	end

	local ok, accepted, reason = pcall(mutator, workingCopy)
	activeMutations[userId] = nil

	if not ok then
		warn(`[PlayerDataService] Mutator error for {userId}: {accepted}`)
		return false, "MutatorError"
	end

	if not accepted then
		return false, reason or "Rejected"
	end

	if hasInfiniteMoney(player) then
		workingCopy.balance = EconomyConfig.MAX_BALANCE
	end

	-- Re-verify session stayed active & validate key economic invariants before commit
	if not profile:IsActive() then
		return false, "SessionEnded"
	end
	if typeof(workingCopy.balance) ~= "number" or workingCopy.balance ~= workingCopy.balance or workingCopy.balance < 0 then
		return false, "InvalidBalanceInvariant"
	end

	local valid,invariant=Progress.finish(profile.Data,workingCopy,os.time())
	if not valid then return false,invariant end
	profile.Data = workingCopy
	emitChanged(player, profile.Data)
	scheduleDebouncedSave(player)
	return true, nil
end

--- Requests an immediate ProfileStore save for critical transactions.
function PlayerDataService.swapOffers(a:Player,b:Player,first:any,second:any):boolean
	local pa,pb=profiles[a],profiles[b]
	if a==b or not pa or not pb or not pa:IsActive() or not pb:IsActive() then return false end
	if activeMutations[a.UserId] or activeMutations[b.UserId] then return false end
	local left:PlayerProfile=ProfileSchema.deepClone(pa.Data)
	local right:PlayerProfile=ProfileSchema.deepClone(pb.Data)
	local function withdraw(profile:PlayerProfile,offer:any):{GameTypes.PlateRecord}?
		if profile.balance<offer.cash then return nil end
		local items:{GameTypes.PlateRecord}={}
		for _,p in offer.items do
			for i,v in profile.plates do
				if v.id==p.id and not v.paid and not v.bound and not v.locked and not v.placement and v.letters==p.letters and v.digits==p.digits and v.region==p.region and v.rarity==p.rarity then
					table.insert(items,table.remove(profile.plates,i))
					break
				end
			end
		end
		if #items~=#offer.items then return nil end
		profile.balance-=offer.cash
		return items
	end
	local x,y=withdraw(left,first),withdraw(right,second)
	if not x or not y then return false end
	local function deposit(profile:PlayerProfile,items:{GameTypes.PlateRecord},amount:number):boolean
		if #profile.plates+#items>ProfileConfig.MAX_COLLECTION_SIZE or profile.balance+amount>EconomyConfig.MAX_BALANCE then return false end
		for _,p in items do
			p.id=`p_{profile.nextPlateSeq}`
			profile.nextPlateSeq+=1
			table.insert(profile.plates,p)
		end
		profile.balance+=amount
		return true
	end
	if not deposit(left,y,second.cash) or not deposit(right,x,first.cash) then return false end
	-- Both copies are checked before either session changes. No yields until commit.
	if not Progress.finish(pa.Data,left,os.time()) or not Progress.finish(pb.Data,right,os.time()) then return false end
	pa.Data,pb.Data=left,right
	emitChanged(a,left)
	emitChanged(b,right)
	scheduleDebouncedSave(a)
	scheduleDebouncedSave(b)
	return true
end

-- Roblox may replay a receipt while a save is in flight. Acknowledge only
-- after ProfileStore has returned the matching marker from durable storage.
function PlayerDataService.saveReceipt(player:Player,key:string):boolean
	local profile=profiles[player]
	if not profile or not profile:IsActive() then return false end
	local function saved():boolean
		local data=profile.LastSavedData
		return data~=nil and data.receipts~=nil and data.receipts[key]==true
	end
	if saved() then return true end
	profile:Save()
	local deadline=os.clock()+15
	repeat
		task.wait(.25)
		if saved() then return true end
	until not profile:IsActive() or os.clock()>=deadline
	return false
end

function PlayerDataService.forceSave(player: Player): boolean
	local profile = profiles[player]
	if not profile or not profile:IsActive() then
		return false
	end
	local userId = player.UserId
	cancelPendingSave(userId)
	lastSaveClock[userId] = os.clock()
	profile:Save()
	return true
end

--- Subscribes to profile load completion; returns an unsubscribe function.
function PlayerDataService.onProfileLoaded(callback: (player: Player, snapshot: PlayerProfile) -> ()): () -> ()
	table.insert(loadedListeners, callback)
	return function()
		local idx = table.find(loadedListeners, callback)
		if idx then
			table.remove(loadedListeners, idx)
		end
	end
end

--- Subscribes to profile mutations; returns an unsubscribe function.
function PlayerDataService.onProfileChanged(callback: (player: Player, snapshot: PlayerProfile) -> ()): () -> ()
	table.insert(changedListeners, callback)
	return function()
		local idx = table.find(changedListeners, callback)
		if idx then
			table.remove(changedListeners, idx)
		end
	end
end

--- Subscribes to profile unloading (runs right before session end).
function PlayerDataService.onProfileUnloading(callback: (player: Player) -> ()): () -> ()
	table.insert(unloadingListeners, callback)
	return function()
		local idx = table.find(unloadingListeners, callback)
		if idx then
			table.remove(unloadingListeners, idx)
		end
	end
end

return PlayerDataService
