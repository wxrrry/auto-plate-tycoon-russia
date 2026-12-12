--!strict
local config=game:GetService("ReplicatedStorage").Shared.Config
local V=require(config.Vehicles)
local Workshop=require(config.Workshop)
local P=require(config.ClubProgression)
local Shop=require(config.DonationShop)
local Progress={}
local function num(x:any,cap:number?):number
 return if type(x)=="number" and x==x and math.abs(x)<math.huge then math.clamp(math.floor(x),0,cap or 1e12) else 0
end
local function obj(x:any):any return if type(x)=="table" then x else {} end
function Progress.clean(raw:any):any
 local v=obj(raw)
 local cars:{[string]:V.Build}={}
 for _,car in V.cars do
  local src=obj(v.cars)[car.id]
  if type(src)=="table" then
   local build=V.preview(car)
   local paint=num(src.paint,#V.paints)
   if paint>0 then build.paint=paint end
   -- Replay only reachable levels. Several branches depend on each other.
   for _=1,#V.branches do
    local grew=false
    for _,branch in V.branches do
     for i=(build.levels[branch.id] or 0)+1,num(obj(src.levels)[branch.id],#V.factors) do
      if V.lockReason(build,branch,i) then break end
      build.levels[branch.id]=i
      grew=true
     end
    end
    if not grew then break end
   end
   cars[car.id]=build
  end
 end
 local passes:{[string]:boolean}={}
 for _,item in Shop.items do
  if item.kind=="Pass" and obj(v.passes)[item.key]==true then passes[item.key]=true end
 end
 local claimed:{[string]:boolean}={}
 for i in P.passRewards do
  if obj(v.claimed)[tostring(i)]==true then claimed[tostring(i)]=true end
 end
 local mounts:{[string]:string}={}
 for car,id in obj(v.mounts) do
  if cars[car] and type(id)=="string" and #id<=48 then mounts[car]=id end
 end
 return {workshop=Workshop.clean(v.workshop),cars=cars,mounts=mounts,selected=if type(v.selected)=="string" and cars[v.selected] then v.selected else "",
  parts=num(v.parts),stars=num(v.stars),tokens=num(v.tokens),passes=passes,paintOwned=v.paintOwned==true,
  boostUntil=num(v.boostUntil),dailyUntil=num(v.dailyUntil),day=num(v.day),roll=num(v.roll),sell=num(v.sell),
  rollClaim=v.rollClaim==true,sellClaim=v.sellClaim==true,season=num(v.season),seasonRolls=num(v.seasonRolls),
  claimed=claimed,pendingPlates=num(v.pendingPlates)}
end
function Progress.reconcileMounts(d:any,plates:{any},legacy:string?):string
 if legacy and legacy~="" and d.selected=="" and not next(d.cars) then
  d.selected="classic"
  d.cars.classic=V.preview(V.byId.classic)
 end
 if d.selected~="" and legacy and legacy~="" then d.mounts[d.selected]=legacy end
 local eligible:{[string]:boolean}={}
 for _,p in plates do if not p.placement or p.placement.kind~="Wall" then eligible[p.id]=true end end
 for _,car in V.cars do
  local id=d.mounts[car.id]
  if id and eligible[id] then eligible[id]=nil else d.mounts[car.id]=nil end
 end
 return d.mounts[d.selected] or ""
end
function Progress.cleanReceipts(raw:any):{[string]:boolean}
 local result:{[string]:boolean}={}
 for key,granted in obj(raw) do
  if type(key)=="string" and granted==true then result[key]=true end
 end
 return result
end
function Progress.calendar(d:any,now:number)
 local day=P.day(now)
 if day~=d.day then d.day=day d.roll=0 d.sell=0 d.rollClaim=false d.sellClaim=false end
 local _,season=P.season(now)
 if season~=d.season then d.season=season d.seasonRolls=0 d.claimed={} end
end
function Progress.finish(old:any,profile:any,now:number):(boolean,string?)
 local d=profile.drive
 Progress.calendar(d,now)
 local rolled=math.max(0,profile.stats.totalRolled-old.stats.totalRolled)
 d.roll+=rolled
 d.seasonRolls+=rolled
 d.sell+=math.max(0,profile.stats.totalSold-old.stats.totalSold)
 d.parts+=rolled*P.rollParts
 d.stars+=math.floor(profile.stats.totalRolled/P.starInterval)-math.floor(old.stats.totalRolled/P.starInterval)
 local mounted:{[string]:boolean}={}
 for car,id in d.mounts do
  if not d.cars[car] or mounted[id] then return false,"PlateMounted" end
  mounted[id]=true
 end
 for _,plate in profile.plates do
  if mounted[plate.id] then
   if plate.placement and plate.placement.kind=="Wall" then return false,"PlateMounted" end
   mounted[plate.id]=nil
  end
 end
 if next(mounted) then return false,"PlateMounted" end
 profile.carPlateId=d.mounts[d.selected] or ""
 return true,nil
end
function Progress.claim(d:any,index:number,seasonal:boolean,now:number):(boolean,string?)
 Progress.calendar(d,now)
 local q=if seasonal then P.passRewards[index] else P.daily[index]
 if not q then return false,"Цель не найдена" end
 local key=tostring(index)
 if seasonal then
  if not d.passes.pass or d.claimed[key] or d.seasonRolls<q.goal then return false,"Награда недоступна" end
  d.claimed[key]=true
 else
  if d[q.id.."Claim"] or d[q.id]<q.goal then return false,"Цель ещё не выполнена или уже получена" end
  d[q.id.."Claim"]=true
  d.dailyUntil=math.max(now,d.dailyUntil)+q.duration
 end
 d.parts+=q.parts
 d.stars+=q.stars
 return true,nil
end
return Progress
