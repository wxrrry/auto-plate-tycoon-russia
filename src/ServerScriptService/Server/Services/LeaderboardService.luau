--!strict
--[[
	LeaderboardService: Global (OrderedDataStore) and Server leaderboards across
	3 categories: Balance (₽), Level (level + XP tiebreaker), and Collection Score
	(weighted value of all plates in garage and basement crates).
	Gracefully falls back to live server rankings when DataStore API is disabled (Studio).
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local NetFolder = Shared:WaitForChild("Net")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

local ServerFolder = script.Parent.Parent
local NetServerFolder = ServerFolder:WaitForChild("Net")
local ServicesFolder = ServerFolder:WaitForChild("Services")

local RemoteRegistry = require(NetServerFolder:WaitForChild("RemoteRegistry") :: ModuleScript)
local RateLimiter = require(NetServerFolder:WaitForChild("RateLimiter") :: ModuleScript)
local PlayerDataService = require(ServicesFolder:WaitForChild("PlayerDataService") :: ModuleScript)

type PlayerProfile = GameTypes.PlayerProfile
type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord
type LeaderboardScope = GameTypes.LeaderboardScope
type LeaderboardCategory = GameTypes.LeaderboardCategory
type LeaderboardEntry = GameTypes.LeaderboardEntry
type LeaderboardResponse = GameTypes.LeaderboardResponse

local STORE_NAMES: { [LeaderboardCategory]: string } = {
	Balance = "APTR_LB_Balance_v1",
	Level = "APTR_LB_Level_v1",
	Collection = "APTR_LB_Collection_v1",
}

local COLLECTION_RARITY_WEIGHTS: { [string]: number } = {
	Common = 1,
	Uncommon = 4,
	Rare = 15,
	Epic = 60,
	Legendary = 250,
	Mythic = 1200,
}

local LEVEL_PACK_MULTIPLIER = 1_000_000
local TOP_LIMIT = 100
local SYNC_INTERVAL_SECONDS = 60

local LeaderboardService = {}

local queryLimiter = RateLimiter.new(12, 3.0)
local orderedStores: { [LeaderboardCategory]: OrderedDataStore } = {}
local globalCache: { [LeaderboardCategory]: { LeaderboardEntry } } = {
	Balance = {},
	Level = {},
	Collection = {},
}
local lastGlobalUpdatedAt: { [LeaderboardCategory]: number } = {}
local globalStoreHealthy = true
local nameCache: { [number]: string } = {}
local started = false

local function resolveDisplayName(userId: number): string
	local online = Players:GetPlayerByUserId(userId)
	if online then
		nameCache[userId] = online.DisplayName
		return online.DisplayName
	end
	if nameCache[userId] then
		return nameCache[userId]
	end
	local ok, resolved = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	if ok and typeof(resolved) == "string" and #resolved > 0 then
		nameCache[userId] = resolved
		return resolved
	end
	return `Игрок #{userId}`
end

local function initStores()
	for cat, storeName in STORE_NAMES do
		local ok, store = pcall(function()
			return DataStoreService:GetOrderedDataStore(storeName)
		end)
		if ok and store then
			orderedStores[cat] = store
		else
			globalStoreHealthy = false
		end
	end
end

--- Computes total weighted collection score across garage plates and all 4 basement crates.
function LeaderboardService.computeCollectionScore(profile: PlayerProfile | ProfileSnapshot): number
	local total = 0
	for _, plate in profile.plates do
		total += COLLECTION_RARITY_WEIGHTS[plate.rarity] or 1
	end
	if profile.basementCrates then
		for _, crate in profile.basementCrates do
			if crate and crate.plates then
				for _, plate in crate.plates do
					total += COLLECTION_RARITY_WEIGHTS[plate.rarity] or 1
				end
			end
		end
	end
	return math.floor(total)
end

local function computeCategoryMetrics(
	profile: PlayerProfile | ProfileSnapshot,
	category: LeaderboardCategory
): (number, number, string?)
	if category == "Balance" then
		local bal = math.max(0, math.floor(profile.balance or 0))
		return bal, bal, nil
	elseif category == "Level" then
		local lvl = math.max(1, math.floor(profile.level or 1))
		local xp = math.max(0, math.floor(profile.xp or 0))
		local packed = lvl * LEVEL_PACK_MULTIPLIER + math.min(LEVEL_PACK_MULTIPLIER - 1, xp)
		return packed, lvl, `{xp} XP`
	else
		local score = LeaderboardService.computeCollectionScore(profile)
		local totalPlates = #profile.plates
		if profile.basementCrates then
			for _, crate in profile.basementCrates do
				if crate and crate.plates then
					totalPlates += #crate.plates
				end
			end
		end
		return score, score, `{totalPlates} ном.`
	end
end

local function buildServerLeaderboard(player: Player?, category: LeaderboardCategory): LeaderboardResponse
	type RawRow = {
		userId: number,
		displayName: string,
		sortScore: number,
		displayValue: number,
		extraText: string?,
	}

	local rows: { RawRow } = {}
	for _, p in Players:GetPlayers() do
		local snap = PlayerDataService.getProfileSnapshot(p)
		if snap then
			local sortScore, displayVal, extra = computeCategoryMetrics(snap, category)
			nameCache[p.UserId] = p.DisplayName
			table.insert(rows, {
				userId = p.UserId,
				displayName = p.DisplayName,
				sortScore = sortScore,
				displayValue = displayVal,
				extraText = extra,
			})
		end
	end

	table.sort(rows, function(a, b)
		if a.sortScore ~= b.sortScore then
			return a.sortScore > b.sortScore
		end
		return a.userId < b.userId
	end)

	local entries: { LeaderboardEntry } = {}
	local myRank: number? = nil
	local myValue: number? = nil

	for idx, r in rows do
		if player and r.userId == player.UserId then
			myRank = idx
			myValue = r.displayValue
		end
		if idx <= TOP_LIMIT then
			table.insert(entries, {
				rank = idx,
				userId = r.userId,
				displayName = r.displayName,
				value = r.displayValue,
				extraText = r.extraText,
			})
		end
	end

	return {
		ok = true,
		scope = "Server",
		category = category,
		entries = entries,
		myRank = myRank,
		myValue = myValue,
		isFallback = false,
		updatedAt = os.time(),
	}
end

local function decodeGlobalEntry(rank: number, keyStr: string, rawVal: number, category: LeaderboardCategory): LeaderboardEntry
	local userId = tonumber(keyStr) or 0
	local displayName = if userId > 0 then resolveDisplayName(userId) else keyStr
	if category == "Level" then
		local lvl = math.max(1, math.floor(rawVal / LEVEL_PACK_MULTIPLIER))
		local remXp = rawVal % LEVEL_PACK_MULTIPLIER
		return {
			rank = rank,
			userId = userId,
			displayName = displayName,
			value = lvl,
			extraText = `{remXp} XP`,
		}
	elseif category == "Balance" then
		return {
			rank = rank,
			userId = userId,
			displayName = displayName,
			value = rawVal,
			extraText = nil,
		}
	else
		return {
			rank = rank,
			userId = userId,
			displayName = displayName,
			value = rawVal,
			extraText = `{rawVal} очк.`,
		}
	end
end

local function refreshGlobalCategory(category: LeaderboardCategory): boolean
	local store = orderedStores[category]
	if not store then
		return false
	end

	local ok, pages = pcall(function()
		return store:GetSortedAsync(false, TOP_LIMIT)
	end)
	if not ok or not pages then
		globalStoreHealthy = false
		return false
	end

	local okPage, rawList = pcall(function()
		return pages:GetCurrentPage()
	end)
	if not okPage or typeof(rawList) ~= "table" then
		return false
	end

	globalStoreHealthy = true
	local nextEntries: { LeaderboardEntry } = {}
	for idx, item in rawList :: { { key: string, value: number } } do
		table.insert(nextEntries, decodeGlobalEntry(idx, tostring(item.key), tonumber(item.value) or 0, category))
	end
	globalCache[category] = nextEntries
	lastGlobalUpdatedAt[category] = os.time()
	return true
end

local function savePlayerScoresToStores(player: Player)
	if not globalStoreHealthy or player.UserId <= 0 then
		return
	end
	local snap = PlayerDataService.getProfileSnapshot(player)
	if not snap then
		return
	end

	local key = tostring(player.UserId)
	for cat, store in orderedStores do
		local sortScore, _, _ = computeCategoryMetrics(snap, cat)
		local ok = pcall(function()
			store:SetAsync(key, math.max(0, math.floor(sortScore)))
		end)
		if not ok then
			globalStoreHealthy = false
			break
		end
	end
end

--- Queries leaderboard data for `player` across `"Global"` / `"Server"` and category.
function LeaderboardService.getLeaderboard(
	player: Player?,
	scopeRaw: unknown,
	categoryRaw: unknown
): LeaderboardResponse
	local scope: LeaderboardScope = if scopeRaw == "Server" then "Server" else "Global"
	local category: LeaderboardCategory = if categoryRaw == "Balance" or categoryRaw == "Level" or categoryRaw == "Collection"
		then categoryRaw
		else "Collection"

	if scope == "Server" then
		return buildServerLeaderboard(player, category)
	end

	local cached = globalCache[category]
	if not globalStoreHealthy or #cached == 0 then
		local fallback = buildServerLeaderboard(player, category)
		fallback.scope = "Global"
		fallback.isFallback = true
		return fallback
	end

	local myRank: number? = nil
	local myValue: number? = nil
	if player then
		for _, entry in cached do
			if entry.userId == player.UserId then
				myRank = entry.rank
				myValue = entry.value
				break
			end
		end
		if myValue == nil then
			local snap = PlayerDataService.getProfileSnapshot(player)
			if snap then
				local _, dispVal, _ = computeCategoryMetrics(snap, category)
				myValue = dispVal
			end
		end
	end

	return {
		ok = true,
		scope = "Global",
		category = category,
		entries = cached,
		myRank = myRank,
		myValue = myValue,
		isFallback = false,
		updatedAt = lastGlobalUpdatedAt[category],
	}
end

--- Returns top entries for the 3D World Leaderboard Stand (Global with server fallback).
function LeaderboardService.getStandEntries(category: LeaderboardCategory, limit: number): ({ LeaderboardEntry }, boolean)
	local resp = LeaderboardService.getLeaderboard(nil, "Global", category)
	local sliced: { LeaderboardEntry } = {}
	for i = 1, math.min(limit, #resp.entries) do
		table.insert(sliced, resp.entries[i])
	end
	return sliced, not (resp.isFallback == true)
end

--- Initializes OrderedDataStores, periodic sync loop, and GetLeaderboard RemoteFunction.
function LeaderboardService.start()
	if started then
		return
	end
	started = true

	RemoteRegistry.init()
	initStores()

	local getLeaderboardFn = RemoteRegistry.getFunction(RemotesSchema.Functions.GetLeaderboard)
	getLeaderboardFn.OnServerInvoke = function(player: Player, scopeRaw: unknown, categoryRaw: unknown): LeaderboardResponse
		if not queryLimiter:allow(player) then
			return {
				ok = false,
				error = "RateLimited",
				scope = "Global",
				category = "Collection",
				entries = {},
			}
		end
		return LeaderboardService.getLeaderboard(player, scopeRaw, categoryRaw)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		queryLimiter:clearPlayer(player)
		task.spawn(savePlayerScoresToStores, player)
	end)

	-- Initial global fetch + periodic 60s sync
	task.spawn(function()
		for cat in STORE_NAMES do
			refreshGlobalCategory(cat)
		end
		while started do
			task.wait(SYNC_INTERVAL_SECONDS)
			if not started then
				break
			end
			for _, player in Players:GetPlayers() do
				if PlayerDataService.isProfileReady(player) then
					savePlayerScoresToStores(player)
				end
			end
			for cat in STORE_NAMES do
				refreshGlobalCategory(cat)
			end
		end
	end)
end

return LeaderboardService
