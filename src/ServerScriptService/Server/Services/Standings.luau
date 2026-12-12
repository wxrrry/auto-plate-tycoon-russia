local C=require(game.ReplicatedStorage.Shared.Catalog)
local data=game:GetService("DataStoreService")
local studio=game:GetService("RunService"):IsStudio()
local M={}
local cache={}
local function period(i)
 if i==1 then return "all" end
 if i==2 then return "w"..math.floor((os.time()+259200)/604800) end
 return "s"..math.floor(os.time()/2419200)
end
local function board(key,k)
 return data:GetOrderedDataStore("GarageScores2_"..key.."_"..k)
end
local function stats(d)
 local total,best=0,nil
 for _,v in d.items do
  total+=C.value(d,v)
  if not best or C.value(d,v)>C.value(d,best) then best=v end
 end
 return {total,C.level(d),d.cash},best
end
function M.track(d)
 d.records=d.records or {}
 local scores=stats(d)
 for i=1,3 do
  local id=period(i)
  local r=d.records[i]
  if not r or r.id~=id then r={id=id,high={0,0,0}} d.records[i]=r end
  for k=1,3 do r.high[k]=math.max(r.high[k],scores[k]) end
 end
end
function M.publish(p,d)
 if studio or game.GameId==0 or p.UserId<1 then return end
 M.track(d)
 for _,r in d.records do
  for k,v in r.high do
   if not r.sent or r.sent[k]~=v then
    local ok=pcall(function()
     board(r.id,k):UpdateAsync(tostring(p.UserId),function(old) return math.max(old or 0,v) end)
    end)
    if ok then r.sent=r.sent or {} r.sent[k]=v end
   end
  end
 end
end
local function top(key,k)
 if studio or game.GameId==0 then return {} end
 local name=key..k
 local saved=cache[name]
 if saved and os.time()-saved.t<90 then return saved.items end
 local entries=board(key,k):GetSortedAsync(false,100):GetCurrentPage()
 cache[name]={items=entries,t=os.time()}
 return entries
end
function M.claim(p,d)
 local prev="s"..(math.floor(os.time()/2419200)-1)
 if d.claimed==prev then return "Награда уже получена" end
 if studio or game.GameId==0 then return "Награды доступны в опубликованной игре" end
 local ok,entries=pcall(top,prev,1)
 if not ok then return "Рейтинг временно недоступен" end
 if d.claimed==prev then return "Награда уже получена" end
 for i,v in entries do
  if v.key==tostring(p.UserId) then
   local amount=if i==1 then 50000 elseif i<=3 then 25000 else 5000
   d.claimed=prev d.cash+=amount
   if i==1 then d.champion=true end
   return "Награда сезона + $"..amount
  end
 end
 return "В прошлом сезоне ты не вошёл в топ-100 коллекций"
end
function M.get(profiles,i,k)
 local result,seen={},{}
 for p,d in profiles do
  M.track(d)
  local _,best=stats(d)
  local a=d.records[i].high
  table.insert(result,{p.Name,p.UserId,a[1],a[2],a[3],best,#d.items})
  seen[p.UserId]=true
 end
 local ok,entries=pcall(top,period(i),k)
 if ok then
  local ids={}
  for _,v in entries do
   local id=tonumber(v.key)
   if id and not seen[id] then
    local row={"#"..id,id,0,0,0,false,0}
    row[3+k-1]=v.value row[8]=true
    table.insert(result,row) table.insert(ids,id)
   end
  end
  if #ids>0 then
   pcall(function()
    local names={}
    for _,info in game:GetService("UserService"):GetUserInfosByUserIdsAsync(ids) do names[info.Id]=info.Username end
    for _,row in result do row[1]=names[row[2]] or row[1] end
   end)
  end
 end
 return result,ok
end
return M
