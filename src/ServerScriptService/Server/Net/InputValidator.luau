--!strict
--[[
	InputValidator: Server-side sanitization and spatial/ownership validation
	helpers for RemoteEvent and RemoteFunction arguments.
]]

local InputValidator = {}

--- Validates a finite integer within [minValue, maxValue]. Rejects NaN, Inf, floats, and wrong types.
function InputValidator.sanitizeInt(value: unknown, minValue: number, maxValue: number): number?
	if typeof(value) ~= "number" then
		return nil
	end
	local n = value :: number
	if n ~= n or math.abs(n) == math.huge then
		return nil
	end
	if n ~= math.floor(n) then
		return nil
	end
	if n < minValue or n > maxValue then
		return nil
	end
	return n
end

--- Validates a non-empty UTF-8 string (e.g. client requestId), trimmed of control/whitespace-only payloads.
function InputValidator.sanitizeRequestId(value: unknown, maxLength: number?): string?
	if typeof(value) ~= "string" then
		return nil
	end
	local limit = maxLength or 64
	local str = value :: string
	if #str == 0 or #str > limit then
		return nil
	end
	if not utf8.len(str) then
		return nil
	end
	if not string.match(str, "%S") then
		return nil
	end
	return str
end

--- Verifies the player has an alive character and is within `maxDistance` studs of any target part in their owned garage.
function InputValidator.isNearOwnGaragePart(
	player: Player,
	garageModel: Model?,
	partNames: { string },
	maxDistance: number
): boolean
	if not garageModel or not garageModel.Parent then
		return false
	end
	if garageModel:GetAttribute("OwnerUserId") ~= player.UserId then
		return false
	end

	local character = player.Character
	if not character then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart or not rootPart:IsA("BasePart") then
		return false
	end

	for _, partName in partNames do
		local found = garageModel:FindFirstChild(partName, true)
		if found and found:IsA("BasePart") then
			if (rootPart.Position - found.Position).Magnitude <= maxDistance then
				return true
			end
		end
	end

	return false
end

--- Verifies the player has an alive character and is within `maxDistance` studs of their owned garage computer.
function InputValidator.isNearOwnGarageComputer(player: Player, garageModel: Model?, maxDistance: number): boolean
	if InputValidator.isNearOwnGaragePart(player, garageModel, { "MonitorScreen", "ComputerDeskTop" }, maxDistance) then
		return true
	end
	if not garageModel or not garageModel.Parent or garageModel:GetAttribute("OwnerUserId") ~= player.UserId then
		return false
	end
	if garageModel:FindFirstChild("MonitorScreen", true) or garageModel:FindFirstChild("ComputerDeskTop", true) then
		return false
	end
	local character = player.Character
	local rootPart = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if rootPart and rootPart:IsA("BasePart") then
		return (rootPart.Position - garageModel:GetPivot().Position).Magnitude <= maxDistance
	end
	return false
end

export type RequestDeduplicator = {
	isDuplicate: (self: RequestDeduplicator, player: Player, requestId: string) -> boolean,
	clearPlayer: (self: RequestDeduplicator, player: Player) -> (),
}

--- Creates a bounded per-player requestId deduplicator to block replay attacks.
function InputValidator.createRequestDeduplicator(maxRecent: number?): RequestDeduplicator
	local limit = maxRecent or 32
	local entries: { [Player]: { list: { string }, set: { [string]: boolean } } } = {}

	local dedup = {} :: RequestDeduplicator

	function dedup:isDuplicate(player: Player, requestId: string): boolean
		local entry = entries[player]
		if not entry then
			entry = { list = {}, set = {} }
			entries[player] = entry
		end
		if entry.set[requestId] then
			return true
		end
		table.insert(entry.list, requestId)
		entry.set[requestId] = true
		if #entry.list > limit then
			local evicted = table.remove(entry.list, 1)
			if evicted then
				entry.set[evicted] = nil
			end
		end
		return false
	end

	function dedup:clearPlayer(player: Player)
		entries[player] = nil
	end

	return dedup
end

return InputValidator
