--!strict
-- Offline copies only. Never accesses a live player's save.
local services = game:GetService("ServerScriptService").Server.Services
local cfg = game:GetService("ReplicatedStorage").Shared.Config
local W = require(cfg.Workshop)
local Schema = require(services.ProfileSchema)
local Vehicles = require(services.VehicleService)
local Economy = require(services.EconomyService)
local now = os.time()
local p: any = Schema.createDefault(now)
local levels = p.drive.workshop
local function buy(id: string, tier: number): boolean
	local ok = Vehicles.apply(p, "renovate", "", id, tier)
	return ok
end
assert(W.rank(levels) == 1 and W.total(levels) == 0)
assert(W.income(p) == 5)
local clean = W.clean({front=88, bench=-3, light=0/0, lift="yes", floor=1.6, extra=5})
assert(clean.front==3 and clean.bench==0 and clean.light==0 and clean.lift==0 and clean.floor==1 and not clean.extra)
local old: any = Schema.deepClone(p)
old.drive.workshop = nil
local ok, migrated = Schema.migrateAndSanitize(old, now)
assert(ok and migrated and W.total(migrated.drive.workshop)==0 and migrated.drive.workshop.front==0)
p.balance = 0
assert(not buy("front",1) and levels.front==0)
p.balance = 10000000
assert(not buy("fake",1) and not buy("lift",1) and not buy("floor",2))
assert(buy("front",1) and W.income(p)==8)
assert(not buy("front",2) and not buy("front",1))
assert(p.balance==10000000-W.index.front.costs[1])
assert(Vehicles.apply(p,"buy","classic","",0))
local base = Economy.getCombinedModifiers(p, now)
for tier=1,3 do
	for _, zone in W.zones do
		local id = zone.id
		if levels[id] == tier then continue end
		local amount, spent = p.balance, p.stats.totalSpent
		assert(buy(id,tier))
		assert(not buy(id,tier) and levels[id]==tier)
		assert(p.balance == amount-zone.costs[tier] and p.stats.totalSpent == spent+zone.costs[tier])
		if W.total(levels)==7 then assert(not buy("front",3)) end
	end
end
assert(not buy("front",4))
assert(W.total(levels)==18 and W.rank(levels)==7)
local after = Economy.getCombinedModifiers(p, now)
assert(after.rareLuckMultiplier > base.rareLuckMultiplier and after.eliteLuckMultiplier > base.eliteLuckMultiplier)
assert(math.abs(base.rollCostMultiplier-after.rollCostMultiplier-.07)<.00001)
assert(math.abs(after.sellBonusMultiplier-base.sellBonusMultiplier-.1)<.00001)
assert(W.income(p)==67)
local saved, copy = Schema.migrateAndSanitize(Schema.deepClone(p),now)
assert(saved and copy and W.total(copy.drive.workshop)==18 and W.income(copy)==67)
assert(copy and Schema.toClientSnapshot(copy).drive.workshop.lift==3)
p.plates={{rarity="Common",placement={kind="Wall"}},{rarity="Mythic",placement={kind="Car"}}}
local sum, garage, wall = W.income(p)
assert(garage==67 and sum==garage+wall and math.abs(wall-2.6)<.00001)
p.upgrades.secondFloor=1
assert(math.abs(W.income(p)-70.1)<.00001)
return true
