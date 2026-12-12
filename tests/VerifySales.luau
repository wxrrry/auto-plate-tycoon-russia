--!strict
local cfg=game:GetService("ReplicatedStorage").Shared.Config
local services=game:GetService("ServerScriptService").Server.Services
local E=require(cfg.EconomyConfig)
local Rules=require(cfg.AutoSale)
local Catalog=require(cfg.DonationShop)
local Schema=require(services.ProfileSchema)
local Payments=require(services.MonetizationService)
local Economy=require(services.EconomyService)
local U=require(cfg.UpgradeConfig)
local now=os.time()
local counts=E.drawCounts(1,1)
assert(counts.Epic==E.DRAW_SIZE/200000 and counts.Legendary==E.DRAW_SIZE/2000000 and counts.Mythic==E.DRAW_SIZE/20000000)
local boundary=0
for rank=6,1,-1 do
 local id=E.RARITY_ORDER[rank]
 assert(E.drawTier(boundary+1,counts)==id)
 boundary+=counts[id]
 assert(E.drawTier(boundary,counts)==id)
end
assert(boundary==E.DRAW_SIZE)
local doubled=E.drawCounts(2,2)
for _,id in {"Epic","Legendary","Mythic"} do assert(doubled[id]==counts[id]*2) end
for i=1,4 do assert(E.EQUIPMENT[U.UPGRADE_ORDER[i]]) end
local p:any=Schema.createDefault(now)
local a=p.automation
local patch={autoSellEnabled=true,autoSellRarities={Common=true,Rare=true},keepRegion="77",keepPatterns=true,autoSellLimit=2500}
assert(not Rules.apply(a,0,patch) and not Rules.apply(a,1,patch))
assert(not a.autoSellEnabled and Rules.apply(a,2,patch))
local plate:any={rarity="Common",digits="123",region="177"}
assert(Rules.accept(a,2,plate,2500) and not Rules.accept(a,2,plate,2501))
plate.region="77"
assert(not Rules.accept(a,2,plate,450))
plate.region="50"
for _,digits in {"001","101","777","500"} do
 plate.digits=digits
 assert(not Rules.accept(a,2,plate,300))
end
plate.digits="123"
plate.locked=true
assert(not Rules.accept(a,2,plate,300))
for _,id in {"Epic","Legendary","Mythic"} do
 assert(not Rules.apply(a,6,{autoSellRarities={[id]=true}}))
end
for _,invalid in {{autoSellLimit=-1},{autoSellLimit=0/0},{autoSellLimit=1.5},{keepRegion="1234"},{keepPatterns=0},{autoSellRarities={}}} do
 assert(not Rules.apply(a,6,invalid))
end
p.upgrades.autoSell=6
p.upgrades.autoRoll=8
p.balance=1000000000
for id,def in E.EQUIPMENT do
 for i,cost in def.costs do
  local info=U.getStatusForProfile(p,id)
  assert(info and info.nextCost==cost)
  local before=p.balance
  assert(Economy.applyUpgradeSpendToProfile(p,id,i))
  assert(p.balance==before-cost)
  p.upgrades[id]=i
 end
 assert(U.getStatusForProfile(p,id).isMaxLevel)
end
local ok,saved=Schema.migrateAndSanitize(p,now)
assert(ok and saved and saved.automation.keepRegion=="77" and saved.automation.autoSellLimit==2500 and saved.automation.keepPatterns)
assert(saved and saved.upgrades.autoSell==6 and saved.upgrades.autoRoll==8 and saved.upgrades.contracts==5)
local luck=require(services.LuckService).calculate(p,now)
assert(luck.scanner==.15)
for id,amount in E.drawCounts(luck.total,luck.elite) do
 assert(math.abs(luck.odds[id]-amount/10000000)<1e-10)
end
for _,id in {"starter","parts","stars","pro","tokens"} do
 local item=Catalog.byKey[id]
 assert(Payments.grant(p,item,id,now))
 assert(not Payments.grant(p,item,id,now))
end
assert(p.drive.parts==875 and p.drive.stars==93 and p.drive.tokens==100)
return true
