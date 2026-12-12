--!strict
-- Run in a Studio server test environment. All operations below use isolated profile copies.
local services=game:GetService("ServerScriptService").Server.Services
local cfg=game:GetService("ReplicatedStorage").Shared.Config
local V=require(cfg.Vehicles)
local P=require(cfg.ClubProgression)
local Shop=require(cfg.DonationShop)
local Progress=require(services.DriveProgress)
local Schema=require(services.ProfileSchema)
local Luck=require(services.LuckService)
local Vehicles=require(services.VehicleService)
local Monetization=require(services.MonetizationService)
local now=os.time()
local p:any=Schema.createDefault(now)
local d=p.drive
assert(d.selected=="" and not next(d.cars))
assert(not Vehicles.apply(p,"upgrade","classic","engine",1))
assert(not Vehicles.apply(p,"buy","rally","",0))
local start=p.balance
assert(Vehicles.apply(p,"buy","classic","",0))
assert(not Vehicles.apply(p,"buy","classic","",0))
assert(p.balance==start-V.byId.classic.cost)
assert(not Vehicles.apply(p,"upgrade","classic","engine",2))
assert(not Vehicles.apply(p,"upgrade","classic","special",1))
p.balance=0
assert(not Vehicles.apply(p,"upgrade","classic","engine",1))
p.balance=100000000
assert(Vehicles.apply(p,"upgrade","classic","turbo",1))
assert(not Vehicles.apply(p,"upgrade","classic","turbo",2))
d.parts=10000 d.stars=10000
local owned=d.cars.classic
for _=1,10 do
 for _,b in V.branches do
  for i=(owned.levels[b.id] or 0)+1,#V.factors do
   if V.lockReason(owned,b,i) then break end
   local cost,parts,stars=V.cost(b,i)
   local old,stock,points=p.balance,d.parts,d.stars
   assert(Vehicles.apply(p,"upgrade","classic",b.id,i))
   assert(not Vehicles.apply(p,"upgrade","classic",b.id,i))
   assert(p.balance==old-cost and d.parts==stock-parts and d.stars==points-stars)
  end
 end
end
assert(V.total(owned)==54 and Vehicles.canPrestige(owned))
assert(V.total(Progress.clean(d).cars.classic)==54)
assert(not Vehicles.apply(p,"paint","classic","confirm",Shop.specialPaint))
assert(Monetization.grant(p,Shop.byKey.tokens,"test-token",now))
assert(not Monetization.grant(p,Shop.byKey.tokens,"test-token",now))
assert(d.tokens==100 and Vehicles.apply(p,"paint","classic","confirm",Shop.specialPaint))
assert(d.tokens==100-Shop.paintPrice)
assert(Monetization.grant(p,Shop.byKey.plate,"test-plate",now))
assert(not Monetization.grant(p,Shop.byKey.plate,"test-plate",now))
assert(#p.plates==1 and p.plates[1].paid and p.plates[1].luck>0)
local plate=p.plates[1]
local base=Luck.calculate(p,now)
local collection=Schema.deepClone(p)
for _,region in P.collections[1].regions do
 table.insert(collection.plates,{id="test-"..region,region=region,rarity="Common",letters="АМР",digits="002",rolledAt=now})
end
assert(Luck.calculate(collection,now).sets==P.collections[1].luck)
local full=Schema.deepClone(p)
full.plates=table.create(require(cfg.ProfileConfig).MAX_COLLECTION_SIZE,plate)
assert(Monetization.grant(full,Shop.byKey.plate,"purchase-full",now))
assert(full.drive.pendingPlates==1 and not Monetization.collectPlate(full))
table.remove(full.plates)
assert(Monetization.collectPlate(full) and full.drive.pendingPlates==0)
local duplicate=Schema.deepClone(p)
duplicate.drive.cars.sport=V.preview(V.byId.sport)
duplicate.drive.mounts.classic=plate.id
duplicate.drive.mounts.sport=plate.id
assert(not Progress.finish(p,duplicate,now))
plate.placement={kind="Wall",slot=1}
local wall=Luck.calculate(p,now)
assert(wall.wall==plate.luck and wall.car==0)
d.mounts.classic=plate.id
assert(not Progress.finish(p,p,now))
plate.placement=nil
assert(Progress.finish(p,p,now))
local placed=Luck.calculate(p,now)
assert(placed.wall==0 and placed.car==plate.luck*2)
assert(math.abs(placed.total-base.total-placed.car*base.night)<.00001)
local sum=0
for _,chance in placed.odds do sum+=chance end
assert(math.abs(sum-100)<.00001)
assert(Monetization.grant(p,Shop.byKey.boost,"test-boost",now))
assert(Luck.calculate(p,now).boost==1)
d.boostAllowed=true
assert(Luck.calculate(p,now).total==placed.total*2)
assert(Luck.calculate(p,d.boostUntil+1).boost==1)
local old=Schema.deepClone(p)
p.stats.totalRolled+=25 p.stats.totalSold+=3
assert(Progress.finish(old,p,now))
assert(P.mastery(p.stats.totalRolled)==1 and d.seasonRolls==25)
assert(Progress.claim(d,1,false,now) and not Progress.claim(d,1,false,now))
assert(Progress.claim(d,2,false,now) and d.dailyUntil==now+P.daily[1].duration+P.daily[2].duration)
assert(not Progress.claim(d,1,true,now))
d.passes.pass=true
assert(Progress.claim(d,1,true,now) and not Progress.claim(d,1,true,now))
local ok,copy=Schema.migrateAndSanitize(Schema.deepClone(p),now)
assert(ok and copy and copy.receipts["test-token"] and V.total(copy.drive.cars.classic)==54)
assert(copy and copy.carPlateId==plate.id and copy.plates[1].paid)
local legacy:any=Schema.deepClone(p)
legacy.dataVersion=1 legacy.drive=nil legacy.receipts=nil
local valid,migrated=Schema.migrateAndSanitize(legacy,now)
assert(valid and migrated and migrated.drive.mounts.classic==plate.id)
Progress.calendar(d,now+86400)
assert(d.roll==0 and not d.rollClaim)
return true
