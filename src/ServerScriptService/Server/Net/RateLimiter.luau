--!strict
--[[
	RateLimiter: Per-player token bucket rate limiter using os.clock() (real elapsed
	time, unaffected by server frame slowdowns) with explicit PlayerRemoving cleanup.
]]

export type Bucket = {
	tokens: number,
	lastRefill: number,
}

export type RateLimiter = {
	allow: (self: RateLimiter, player: Player) -> boolean,
	clearPlayer: (self: RateLimiter, player: Player) -> (),
}

local RateLimiter = {}
RateLimiter.__index = RateLimiter

--- Creates a token-bucket rate limiter allowing `capacity` bursts per `windowSeconds`.
function RateLimiter.new(capacity: number, windowSeconds: number): RateLimiter
	assert(capacity >= 1, "capacity must be >= 1")
	assert(windowSeconds > 0, "windowSeconds must be > 0")

	local self = {
		capacity = capacity,
		refillPerSecond = capacity / windowSeconds,
		buckets = {} :: { [number]: Bucket },
	}
	setmetatable(self, RateLimiter)
	return (self :: any) :: RateLimiter
end

--- Consumes 1 token for `player` if available; returns true if allowed, false if rate-limited.
function RateLimiter:allow(player: Player): boolean
	local userId = player.UserId
	local now = os.clock()
	local bucket = (self :: any).buckets[userId] :: Bucket?

	if not bucket then
		local newBucket: Bucket = {
			tokens = (self :: any).capacity,
			lastRefill = now,
		}
		bucket = newBucket
		local selfAny = self :: any
		selfAny.buckets[userId] = newBucket
	else
		local elapsed = math.max(0, now - bucket.lastRefill)
		bucket.tokens = math.min((self :: any).capacity, bucket.tokens + elapsed * (self :: any).refillPerSecond)
		bucket.lastRefill = now
	end

	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end

	return false
end

--- Removes stored bucket state when a player leaves.
function RateLimiter:clearPlayer(player: Player)
	local selfAny = self :: any
	selfAny.buckets[player.UserId] = nil
end

return RateLimiter
