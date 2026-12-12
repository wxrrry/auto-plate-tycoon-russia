--!strict
local config=game:GetService("ReplicatedStorage").Shared.Config
local Progress=require(config.ClubProgression)
local Workshop=require(config.Workshop)
local Levels=require(config.LevelConfig)
local Shop=require(config.ShopConfig)
local Basement=require(config.BasementConfig)
local Economy=require(config.EconomyConfig)
local Players=game:GetService("Players")
local Luck={}
local data:any
local inventory:any
local event:RemoteEvent
local function probabilities(rare:number,elite:number):{[string]:number}
 local total=0
 local weights:{[string]:number}={}
 for _,id in Economy.RARITY_ORDER do
  local factor=if id=="Rare" then rare elseif (Economy.RARITY_RANK[id] or 0)>=4 then elite else 1
  local weight=Economy.RARITIES[id].weight*factor
  weights[id]=weight
  total+=weight
 end
 for id,weight in weights do weights[id]=100*weight/total end
 return weights
end
function Luck.calculate(profile:any,now:number):any
 local drive=profile.drive
 local mounted:{[string]:boolean}={}
 for _,id in drive.mounts do mounted[id]=true end
 local wall,car=0,0
 for _,p in profile.plates do
  local points=Progress.plateLuck[p.rarity] or 0
  if mounted[p.id] then car+=points*2
  elseif p.placement and p.placement.kind=="Wall" then wall+=points end
 end
 local regions=Progress.regions(profile)
 local sets=0
 for _,spec in Progress.collections do
  local complete=true
  for _,code in spec.regions do if not regions[code] then complete=false break end end
  if complete then sets+=spec.luck end
 end
 local tea=0
 for _,b in profile.activeShopBuffs do
  local spec=Shop.getItem(b.itemId)
  if b.expiresAt>now and spec and spec.effectKind=="luck" then tea=math.max(tea,spec.value or 0) end
 end
 local rareJar,eliteJar=0,0
 local cellar=profile.cellarBuffs
 if cellar.activeId and cellar.expiresAt>now then
  local jar=Basement.getPreserve(cellar.activeId)
  if jar then rareJar=math.max(0,jar.rareWeightMultiplier-1) eliteJar=math.max(0,jar.eliteWeightMultiplier-1) end
 end
 local season=Progress.season(now)
 local seasonBonus=Progress.seasons[season].luck
 local mastery=Progress.mastery(profile.stats.totalRolled)*Progress.masteryBonus
 local level=Levels.getBonusesForLevel(profile.level).luckBonus
 local daily=if drive.dailyUntil>now then Progress.dailyBonus else 0
 local night=if Basement.isNightHour(((now+10800)%86400)/3600) then Basement.NIGHT_LUCK_MULTIPLIER else 1
 local boost=if drive.boostAllowed and drive.boostUntil>now then 2 else 1
 local lighting=Workshop.get(profile,"light")
 local sum=1+car+wall+sets+tea+level+daily+seasonBonus+mastery+lighting
 local rare=(sum+rareJar)*night
 local elite=(sum+eliteJar)*night
 return {base=1,lighting=lighting,wall=wall,car=car,sets=sets,tea=tea,level=level,jar=rareJar,eliteJar=eliteJar,
  season=seasonBonus,mastery=mastery,daily=daily,night=night,boost=boost,total=rare*boost,elite=elite*boost,
  odds=probabilities(rare*boost,elite*boost),boostedOdds=probabilities(rare*2,elite*2),time=now}
end
function Luck.GetLuck(player:Player):(number,any)
 local d=data.getProfileSnapshot(player)
 if not d then return 1,nil end
 local result=Luck.calculate(d,os.time())
 return result.total,result
end
function Luck.EquipPlate(player:Player,id:string,target:string,slot:number?):(boolean,string?)
 if target=="Wall" then
  local profile=data.getProfileSnapshot(player)
  if not profile then return false,"ProfileNotReady" end
  for _,mounted in profile.drive.mounts do if mounted==id then return false,"PlateMounted" end end
  local onRack=false
  for _,plate in profile.plates do
   if plate.id==id and plate.placement and plate.placement.kind=="Rack" then onRack=true break end
  end
  local r=if onRack then inventory.movePlate(player,id,target,slot) else inventory.placePlate(player,id,target,slot)
  return r.ok,r.error
 end
 if target~="Car" then return false,"Неизвестное место" end
 return data.updateProfile(player,function(profile:any)
  local d=profile.drive
  if not d.cars[d.selected] then return false,"Сначала выбери автомобиль в гараже" end
  for _,p in profile.plates do
   if p.id~=id then continue end
   if p.placement and p.placement.kind=="Wall" then return false,"Сначала сними номер со стены" end
   for car,plateId in d.mounts do
    if plateId==id then d.mounts[car]=nil end
   end
   d.mounts[d.selected]=id
   return true,nil
  end
  return false,"Номер не найден"
 end)
end
function Luck.UnequipPlate(player:Player,id:string?,target:string?):(boolean,string?)
 if target=="Wall" and id then
  local profile=data.getProfileSnapshot(player)
  if not profile then return false,"ProfileNotReady" end
  local found=false
  for _,mounted in profile.wallPlacements do if mounted==id then found=true break end end
  if not found then return false,"Номер не на стене" end
  local r=inventory.removePlateFromGarage(player,id)
  return r.ok,r.error
 end
 if target and target~="Car" then return false,"Неизвестное место" end
 return data.updateProfile(player,function(profile:any)
  local d=profile.drive
  for car,mounted in d.mounts do
   if (id and mounted==id) or (not id and car==d.selected) then
    d.mounts[car]=nil
    return true,nil
   end
  end
  return false,"На машине нет номера"
 end)
end
local seen:{[Player]:string}={}
local function publish(player:Player,profile:any)
 if not player.Parent then return end
 local info=Luck.calculate(profile,os.time())
 local sig=table.concat({Progress.day(info.time),info.total,info.elite,info.car,info.wall,info.tea,info.daily,info.night,info.boost,info.season},":")
 if seen[player]~=sig then
  seen[player]=sig
  event:FireClient(player,info)
 end
end
function Luck.start(store:any,plates:any,changed:RemoteEvent)
 data=store
 inventory=plates
 event=changed
 data.onProfileLoaded(publish)
 data.onProfileChanged(publish)
 Players.PlayerRemoving:Connect(function(player) seen[player]=nil end)
 task.spawn(function()
  while task.wait(3) do
   for _,p in Players:GetPlayers() do
    local snap=data.getProfileSnapshot(p)
    if snap then publish(p,snap) end
   end
  end
 end)
end
return Luck
