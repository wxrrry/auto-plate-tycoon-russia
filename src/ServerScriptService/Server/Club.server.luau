--!strict
local players=game:GetService("Players")
local shared=game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local quests=require(shared.Config.ClubQuests)
local economy=require(shared.Config.EconomyConfig)
local luck=require(script.Parent.Services.LuckService)
local data=require(script.Parent.Services.PlayerDataService)
local registry=require(script.Parent.Net.RemoteRegistry)
local validator=require(script.Parent.Net.InputValidator)
local limit=require(script.Parent.Net.RateLimiter).new(14,2)
local requests=validator.createRequestDeduplicator(48)
registry.init()
local event=registry.getEvent("ClubUpdate")
local sessions:{[Player]:any}={}
local invites:{[Player]:Player}={}
local blocked:{[Player]:boolean}={}
local serial=0
local function close(s:any,msg:string)
 for _,p in {s.a,s.b} do
  sessions[p]=nil
  event:FireClient(p,"Closed",msg)
 end
end
local function sync(s:any)
 for _,p in {s.a,s.b} do
  local other=if p==s.a then s.b else s.a
  event:FireClient(p,"Trade",{partner=other.Name,uid=other.UserId,mine=s[p],theirs=s[other],rev=s.rev,log=s.log})
 end
end
local function act(p:Player,op:string,arg:any,rev:any):string?
 local s=sessions[p]
 if op=="mount" and type(arg)=="string" and #arg<=48 then
  local ok,reason
  if arg=="" then ok,reason=luck.UnequipPlate(p,nil,"Car")
  else ok,reason=luck.EquipPlate(p,arg,"Car") end
  return if ok then nil else reason or "Номер недоступен"
 end
 if op=="privacy" and type(arg)=="boolean" then
  blocked[p]=arg
  if arg then invites[p]=nil end
  return nil
 end
 if not s then
  if op=="quest" then
   local idx=validator.sanitizeInt(arg,1,#quests)
   if not idx then return "Неизвестная цель" end
   local q=quests[idx]
   local key="ClubQuest"..idx
   local success=data.updateProfile(p,function(d)
    local count=if q.key=="collection" then #d.plates else (d.stats :: any)[q.key]
    if d.achievements[key] or count<q.goal or d.balance+q.reward>economy.MAX_BALANCE then return false,"Unavailable" end
    d.achievements[key]=1
    d.balance+=q.reward
    return true,nil
   end)
   return if success then nil else "Награда недоступна"
  elseif op=="invite" and type(arg)=="string" and #arg<=32 then
   local target=players:FindFirstChild(arg)
   if not target or not target:IsA("Player") or target==p or blocked[target] or sessions[target] or invites[target] or not data.isProfileReady(target) then return "Игрок недоступен" end
   invites[target]=p
   event:FireClient(target,"Invite",p.Name)
   task.delay(30,function()
    if invites[target]==p then invites[target]=nil event:FireClient(target,"Expired") end
   end)
   return nil
  elseif op=="decline" then invites[p]=nil return nil
  elseif op=="join" then
   local b=invites[p]
   if not b or b.Name~=arg or sessions[b] or blocked[p] then return "Запрос истёк" end
   serial+=1
   s={a=p,b=b,rev=serial,log={}}
   for _,w in {p,b} do
    s[w]={items={},cash=0,ready=false,confirmed=false}
    invites[w]=nil
    sessions[w]=s
   end
   task.delay(180,function() if sessions[p]==s then close(s,"Время вышло") end end)
   sync(s)
   return nil
  end
  return "Обмен недоступен"
 end
 if op=="cancel" then close(s,"Обмен отменён") return nil end
 if rev~=s.rev then sync(s) return "Предложение изменилось" end
 local other=if p==s.a then s.b else s.a
 local a,b=s[p],s[other]
 if op=="item" or op=="money" then
  local d=data.getProfileSnapshot(p)
  if not d then return "Профиль недоступен" end
  if op=="money" then
   local amount=validator.sanitizeInt(arg,0,d.balance)
   if not amount then return "Проверь сумму" end
   a.cash=amount
  else
   local id=validator.sanitizeRequestId(arg,48)
   local removed=false
   for i,item in a.items do if item.id==id then table.remove(a.items,i) removed=true break end end
   if not removed then
    if #a.items>=4 then return "Можно добавить до четырёх номеров" end
    local found=false
    for _,v in d.plates do
     if v.id==id and not v.paid and not v.bound and not v.locked and not v.placement then
      for _,mounted in d.drive.mounts do if mounted==id then return "Сними номер с автомобиля" end end
      table.insert(a.items,v) found=true break
     end
    end
    if not found then return "Номер недоступен" end
   end
  end
  a.ready,b.ready=false,false
  a.confirmed,b.confirmed=false,false
 elseif op=="ready" then
  a.ready=not a.ready
  a.confirmed,b.confirmed=false,false
 elseif op=="confirm" and a.ready and b.ready then
  if #a.items+#b.items==0 then return "Добавьте номер" end
  a.confirmed=true
  if b.confirmed then
   local ok=data.swapOffers(p,other,a,b)
   close(s,if ok then "Обмен завершён" else "Обмен отменён. Проверьте места, баланс и номера")
   return nil
  end
 elseif op=="phrase" then
  local i=validator.sanitizeInt(arg,1,3)
  if not i then return "Ошибка" end
  table.insert(s.log,p.Name.."   "..({"Добавь номер","Добавь денег","Согласен"})[i])
  if #s.log>2 then table.remove(s.log,1) end
  sync(s)
  return nil
 else return "Подтвердите готовность" end
 serial+=1 s.rev=serial
 sync(s)
 return nil
end
registry.getFunction("ClubAction").OnServerInvoke=function(p:Player,op:any,arg:any,rev:any,raw:any)
 local id=validator.sanitizeRequestId(raw,64)
 if not id or not limit:allow(p) or requests:isDuplicate(p,id) or not data.isProfileReady(p) then return {ok=false,error="Повтори позже"} end
 local err=act(p,op,arg,rev)
 return {ok=err==nil,error=err}
end
players.PlayerRemoving:Connect(function(p)
 if sessions[p] then close(sessions[p],"Игрок вышел") end
 blocked[p]=nil invites[p]=nil
 for target,who in invites do if who==p then invites[target]=nil event:FireClient(target,"Expired") end end
 limit:clearPlayer(p)
 requests:clearPlayer(p)
end)
