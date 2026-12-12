--!strict
local shared=game:GetService("ReplicatedStorage").Shared
local Config=require(shared.Config.Vehicles)
local Workshop=require(shared.Config.Workshop)
local Shop=require(shared.Config.DonationShop)
local Progress=require(script.Parent.DriveProgress)
local Store=require(script.Parent.PlayerDataService)
local Monetization=require(script.Parent.MonetizationService)
local Luck=require(script.Parent.LuckService)
local net=script.Parent.Parent.Net
local Registry=require(net.RemoteRegistry)
local Check=require(net.InputValidator)
local limit=require(net.RateLimiter).new(10,2)
local requests=Check.createRequestDeduplicator(64)
local Guide=require(shared.Config.LaunchGuide)
local Economy=require(shared.Config.EconomyConfig)
local Service={}
function Service.canPrestige(build:Config.Build):boolean
 return Config.total(build)==#Config.branches*#Config.factors
end
local function charge(p:any,sum:number):boolean
 if sum>p.balance then return false end
 p.balance-=sum
 p.stats.totalSpent+=sum
 return true
end
function Service.apply(p:any,op:string,id:string,key:string,n:number):(boolean,string?)
 local d=p.drive
 if op=="skipGuide" then p.achievements.SkipGuide=1 return true,nil end
 if op=="guide" or op=="album" then
  local flag=(if op=="guide" then "Guide_" else "Album_")..n
  if p.achievements[flag] then return false,"Уже получено" end
  local reward=0
  if op=="guide" then
   local goal=Guide.steps[n]
   if not goal or not Guide.done(p,n) then return false,"Сначала выполни задание" end
   reward=goal.reward
  else
   local milestone=Guide.milestones[n]
   if not milestone or Guide.count(p)<milestone.goal then return false,"Собери больше регионов" end
   reward=milestone.reward
  end
  if p.balance+reward>Economy.MAX_BALANCE then return false,"Достигнут лимит баланса" end
  p.achievements[flag]=1
  p.balance+=reward
  return true,nil
 end
 if op=="renovate" then
  local err=Workshop.reason(d,key,n)
  if err then return false,err end
  local cost=Workshop.index[key].costs[n]
  if not charge(p,cost) then return false,"Недостаточно рублей" end
  d.workshop[key]=n
  return true,nil
 end
 if op=="daily" or op=="season" then return Progress.claim(d,n,op=="season",os.time()) end
 if op=="collect" then
  return Monetization.collectPlate(p)
 end
 local car=Config.byId[id]
 if not car then return false,"Машина не найдена" end
 local build=d.cars[id]
 if op=="buy" then
  if build then return false,"Машина уже куплена" end
  if car.product then return false,"Нужен пропуск" end
  if not charge(p,car.cost) then return false,"Недостаточно рублей" end
  d.cars[id]=Config.preview(car)
  if Config.paints[n] and (n~=Shop.specialPaint or d.paintOwned or d.passes.paint) then d.cars[id].paint=n end
  d.selected=id
  return true,nil
 end
 if not build then return false,"Купи машину, чтобы открыть прокачку" end
 if car.product and not d.passes[car.product] then return false,"Пропуск не подтверждён" end
 if op=="select" then d.selected=id return true,nil end
 if op=="paint" and Config.paints[n] then
  if n==Shop.specialPaint and not d.paintOwned and not d.passes.paint then
   if key~="confirm" or d.tokens<Shop.paintPrice then return false,"Недостаточно жетонов" end
   d.tokens-=Shop.paintPrice
   d.paintOwned=true
  end
  build.paint=n
  return true,nil
 end
 if op=="upgrade" then
  local branch=Config.byBranch[key]
  if not branch or not Config.factors[n] then return false,"Неизвестный уровень" end
  local reason=Config.lockReason(build,branch,n)
  if reason then return false,reason end
  local cost,parts,stars=Config.cost(branch,n)
  if d.parts<parts or d.stars<stars then return false,"Недостаточно деталей или звёзд" end
  if not charge(p,cost) then return false,"Недостаточно рублей" end
  d.parts-=parts
  d.stars-=stars
  build.levels[key]=n
  return true,nil
 end
 return false,"Недоступное действие"
end
function Service.start()
 local remote=Registry.getFunction("DriveAction")
 remote.OnServerInvoke=function(player:Player,op:any,id:any,key:any,raw:any,rid:any)
  local request=Check.sanitizeRequestId(rid,64)
  local n=Check.sanitizeInt(raw,0,100)
  if not limit:allow(player) or not request or not n or requests:isDuplicate(player,request)
    or type(op)~="string" or #op>24 or type(id)~="string" or #id>48 or type(key)~="string" or #key>24 then
   return {ok=false,error="Проверь действие и повтори позже"}
  end
  if op=="unmount" then
   local ok,err=Luck.UnequipPlate(player,id,"Car")
   return {ok=ok,error=err}
  end
  local ok,err=Store.updateProfile(player,function(p) return Service.apply(p,op,id,key,n) end)
  return {ok=ok,error=err}
 end
 game:GetService("Players").PlayerRemoving:Connect(function(player)
  limit:clearPlayer(player)
  requests:clearPlayer(player)
 end)
end
return Service
