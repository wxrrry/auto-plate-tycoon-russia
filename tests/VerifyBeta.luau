--!strict
local cfg=game:GetService("ReplicatedStorage").Shared.Config
local services=game:GetService("ServerScriptService").Server.Services
local G=require(cfg.LaunchGuide)
local Economy=require(cfg.EconomyConfig)
local Schema=require(services.ProfileSchema)
local Service=require(services.VehicleService)
local now=os.time()
local p:any=Schema.createDefault(now)
local function claim(op:string,i:number):boolean
 local ok=Service.apply(p,op,"","",i)
 return ok
end
assert(G.active(p) and G.count(p)==0)
assert(not claim("guide",0) and not claim("album",100))
for i in G.steps do assert(not claim("guide",i)) end
for i in G.milestones do assert(not claim("album",i)) end
p.stats.totalRolled=5
p.stats.totalSold=1
p.drive.workshop.front=1
local expected=p.balance
for i,step in G.steps do
 assert(claim("guide",i) and not claim("guide",i))
 expected+=step.reward
 assert(p.balance==expected)
end
assert(not G.active(p))
for i,r in G.regions do
 p.achievements["Region_"..r.code]=1
 assert(G.count(p)==i)
 for j,m in G.milestones do
  if i==m.goal then
   p.balance=Economy.MAX_BALANCE
   assert(not claim("album",j))
   p.balance=expected
   assert(claim("album",j) and not claim("album",j))
   expected+=m.reward
   assert(p.balance==expected)
  elseif i<m.goal then assert(not claim("album",j)) end
 end
end
p=Schema.reconcileAndSanitize(p,now+1)
assert(G.count(p)==#G.regions and p.balance==expected and not G.active(p))
assert(not claim("album",1) and not claim("guide",1))
p=Schema.createDefault(now)
assert(claim("skipGuide",0) and not G.active(p) and not claim("guide",1))
print("Guide and album OK",#G.regions)
return true
