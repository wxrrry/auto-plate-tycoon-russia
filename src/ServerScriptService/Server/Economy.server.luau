local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local C=require(RS.Shared.Catalog)
local garage=require(script.Parent.Services.GarageOwnershipService)
local display=require(script.Parent.Services.Showroom)
local http=game:GetService("HttpService")
local event=Instance.new("RemoteEvent")
event.Name="PlateActions"
local ranks=require(script.Parent.Services.Standings)
local db
if game.GameId~=0 and not game:GetService("RunService"):IsStudio() then db=game:GetService("DataStoreService"):GetDataStore("PlateGarage_v1") end
local profiles,sessions,requests,last,loading={},{},{},{},{}
local function newPlate(r)
 local function letter() local i=math.random(12) return string.sub("ABEKMHOPCTYX",i,i) end
 local a,b,c=letter(),letter(),letter()
 local n=math.random(999)
 if r==2 then n=math.random(9)*101+math.random(0,9)*10
 elseif r==3 then b,c=a,a
 elseif r==4 then b,c,n=a,a,math.random(9)*111
 elseif r==5 then a,b,c,n="E","K","X",math.random(9)*111 end
 return {id=http:GenerateGUID(false),r=r,l=1,num=string.format("%s %03d %s%s",a,n,b,c),reg=({77,777,99,199,97,163,78,50})[math.random(8)]}
end
local function fresh()
 local d={cash=75000,xp=0,u=table.create(9,0),items={},q={0,0,0,0},settings=table.clone(C.settings),used=false}
 for i=1,5 do table.insert(d.items,newPlate(({2,1,3,1,2})[i])) end
 d.items[1].mount=1
 return d
end
local function send(p,msg)
 local d=profiles[p]
 if not d then return end
 local s=sessions[p]
 local trade
 if s then
  local other=s.a==p and s.b or s.a
  trade={mine=s[p],theirs=s[other],name=other.Name,uid=other.UserId,rev=s.rev,log=s.log}
 end
 event:FireClient(p,d,msg,trade,requests[p] and requests[p].Name)
end
local function stop(p,msg)
 local s=sessions[p]
 if s then
  sessions[s.a],sessions[s.b]=nil,nil
  send(s.a,msg) send(s.b,msg)
 end
end
local function refresh(p,msg)
 display.update(garage.getPlayerGarage(p),profiles[p])
 send(p,msg)
end
local function save(p,d,release)
 if not db then return end
 local ok=pcall(function()
  db:UpdateAsync(tostring(p.UserId),function(old)
   if not old or old.owner~=game.JobId then return nil end
   return {data=d,owner=if release then "" else game.JobId,time=os.time()}
  end)
 end)
 if not ok then warn("Garage save failed",p.UserId) end
end
local function join(p)
 if loading[p] or profiles[p] then return end
 loading[p]=true
 local d=fresh()
 if db then
  local ok,res=pcall(function()
   return db:UpdateAsync(tostring(p.UserId),function(old)
    if old and old.owner~="" and old.owner~=game.JobId and os.time()-old.time<180 then return nil end
    return {data=old and old.data or d,owner=game.JobId,time=os.time()}
   end)
  end)
  if not ok or not res then p:Kick("Профиль занят или хранилище недоступно. Повторите вход.") return end
  d=res.data
 end
 loading[p]=nil
 if not p.Parent then save(p,d,true) return end
 profiles[p]=d
 send(p)
 for i=1,120 do
  if not profiles[p] then return end
  if garage.getPlayerGarage(p) then refresh(p) return end
  task.wait(.5)
 end
end
local function integer(x) return type(x)=="number" and x>=0 and x<=1e9 and x%1==0 end
local function exchange(p,d,op,x,rev)
 local s=sessions[p]
 if op=="cancel" then stop(p,"Обмен отменён") return end
 if rev~=s.rev then send(p,"Предложение изменилось") return end
 local b=if s.a==p then s.b else s.a
 local mine,other=s[p],s[b]
 if op=="offer" or op=="money" then
  if op=="money" then
   if not integer(x) or x>d.cash then send(p,"Проверь сумму") return end
   mine.cash=x
  else
   local item=C.find(d,x)
   if not item or item.mount or item.star then send(p,"Сними номер и убери его из избранного") return end
   local k=table.find(mine.ids,x)
   if k then table.remove(mine.ids,k) elseif #mine.ids<4 then table.insert(mine.ids,x) else return end
   mine.list={}
   for _,id in mine.ids do local plate=C.find(d,id) table.insert(mine.list,plate) end
  end
  mine.ready,other.ready,mine.ok,other.ok=false,false,false,false
  s.rev+=1
 elseif op=="phrase" and integer(x) and x>=1 and x<=3 then
  table.insert(s.log,p.Name.."   "..({"Добавь ещё","Согласен","Меняем номера?"})[x])
  if #s.log>2 then table.remove(s.log,1) end
 elseif op=="ready" then
  mine.ready=not mine.ready mine.ok,other.ok=false,false
  s.rev+=1
 elseif op=="accept" and mine.ready and other.ready then
  mine.ok=true
  if other.ok then
   local result={}
   for _,who in {p,b} do
    local a=profiles[who]
    local give,take=s[who],s[who==p and b or p]
    local items={}
    for _,v in a.items do if not table.find(give.ids,v.id) then table.insert(items,v) end end
    if #items+#give.ids~=#a.items or a.cash<give.cash then stop(p,"Предложение недоступно") return end
    for _,v in take.list do table.insert(items,v) end
    if #items>C.cap(a) then stop(p,"Не хватает места") return end
    result[who]=items
   end
   for who,items in result do
    local a=profiles[who]
    a.items=items a.cash+=s[who==p and b or p].cash-s[who].cash
   end
   stop(p,"Обмен завершён") refresh(p) refresh(b) return
  end
 end
 send(p) send(b)
end

local function act(p,d,op,x,y)
 if op=="sync" then return end
 if sessions[p] then exchange(p,d,op,x,y) return false end
 if op=="invite" and type(x)=="string" then
  local b=Players:FindFirstChild(x)
  if b==p or not profiles[b] or sessions[b] then return "Игрок недоступен" end
  local mode=profiles[b].settings[11]
  if mode==3 or (mode==2 and not p:IsFriendsWith(b.UserId)) then return "Обмен закрыт" end
  if not profiles[b] or sessions[b] or sessions[p] then return "Игрок занят" end
  requests[b]=p send(b,"Запрос на обмен")
  task.delay(35,function() if requests[b]==p then requests[b]=nil send(b) end end)
  return "Запрос отправлен"
 elseif op=="decline" then requests[p]=nil
 elseif op=="join" then
  local b=requests[p] requests[p]=nil
  if not profiles[b] or sessions[b] or b.Name~=x then return "Запрос истёк" end
  local s={a=p,b=b,rev=1,log={}}
  for _,w in {p,b} do
   s[w]={ids={},list={},cash=0} sessions[w]=s requests[w]=nil
  end
  task.delay(180,function() if sessions[p]==s then stop(p,"Время обмена истекло") end end)
  send(b)
 elseif op=="settings" and type(x)=="table" then
  for i=1,10 do if type(x[i])~="boolean" then return end end
  if not integer(x[11]) or x[11]<1 or x[11]>3 or not integer(x[12]) or x[12]>10 then return end
  for i=1,12 do d.settings[i]=x[i] end
  return "Настройки сохранены"
 elseif op=="code" then
  if x~="GARAGE777" or d.used then return "Код неверный или уже использован" end
  d.used=true d.cash+=10000 return "+ $10 000"
 elseif op=="quest" and integer(x) and C.quests[x] then
  if d.q[x]<C.quests[x][2] then return "Цель ещё не достигнута" end
  d.q[x]=-1 d.cash+=C.quests[x][3] return "Награда получена"
 elseif op=="buy" and integer(x) and C.perks[x] then
  if d.u[x]>=C.perks[x][5] then return "Максимальный уровень" end
  local cost=C.price(d,x)
  if cost>d.cash then return "Не хватает денег" end
  d.cash-=cost d.u[x]+=1
  if x>=4 and d.q[4]>=0 then d.q[4]+=1 end
  return C.perks[x][2].."  •  ур. "..d.u[x]
 elseif op=="reset" then
  if #d.items>25+50*d.u[4] then return "Освободи места в инвентаре" end
  for i=1,3 do
   d.cash+=C.perks[i][4]*d.u[i]*(d.u[i]+1)/2 d.u[i]=0
  end
  return "Навыки сброшены, деньги возвращены"
 elseif op=="roll" then
  local count=if x==5 and d.u[9]>0 then 5 else 1
  local cost=count*C.roll(d)
  if cost>d.cash then return "Не хватает денег" end
  if #d.items+count>C.cap(d) then return "Хранилище заполнено" end
  d.cash-=cost d.xp+=50*count
  if d.q[1]>=0 then d.q[1]+=count end
  local best
  for i=1,count do
   local n=math.random(100)
   local r=if n<=1 then 5 elseif n<=5+d.u[5]*2 then 4 elseif n<=18+d.u[5]*2 then 3 elseif n<=45+d.u[1]*6 then 2 else 1
   local v=newPlate(r)
   table.insert(d.items,v)
   if not best or v.r>best.r then best=v end
  end
  if best.r>=4 and d.settings[10] then
   for w,a in profiles do if w~=p and a.settings[4] then event:FireClient(w,nil,p.Name.."   ★   "..best.num.."  "..best.reg) end end
  end
  return "★ "..best.num.."  "..best.reg.."  •  "..C.names[best.r]
 elseif op=="home" then
  local g=garage.getPlayerGarage(p)
  if g and p.Character then p.Character:PivotTo(g:GetPivot()*CFrame.new(0,4,22)) end
 elseif op=="claim" then return ranks.claim(p,d)
 elseif op=="scores" and integer(x) and integer(y) and x>=1 and x<=3 and y>=1 and y<=3 then
  local result,ok=ranks.get(profiles,x,y)
  event:FireClient(p,nil,if ok then nil else "Доступен только текущий сервер",nil,nil,result,x,y)
  return false
 elseif op=="board" then
  local rows={}
  for w,a in profiles do
   local total,top=0,nil
   for _,v in a.items do
    total+=C.value(a,v)
    if not top or C.value(a,v)>C.value(a,top) then top=v end
   end
   table.insert(rows,{w.Name,w.UserId,total,C.level(a),a.cash,top,#a.items})
  end
  event:FireClient(p,nil,nil,nil,nil,rows) return false
 else
  local v,index=C.find(d,x)
  if not v then return end
  if op=="fav" then v.star=not v.star
  elseif op=="mount" and (y==1 or (y==2 and d.u[6]>0)) then
   local remove=v.mount==y
   for _,a in d.items do if a.mount==y then a.mount=nil end end
   if not remove then v.mount=y end
  elseif op=="sell" then
   if v.star or v.mount then return "Сними номер и убери его из избранного" end
   local price=C.value(d,v)
   table.remove(d.items,index) d.cash+=price
   if d.q[3]>=0 then d.q[3]+=1 end
   return "+ $"..price
  elseif op=="tune" then
   local cost=C.cost(d,v)
   if v.l>=5 then return "Максимальный уровень" end
   if d.cash<cost then return "Не хватает денег" end
   d.cash-=cost
   if math.random(100)>60+10*d.u[7] then return "Неудача • уровень сохранён" end
   v.l+=1 d.xp+=100
   if d.q[2]>=0 then d.q[2]+=1 end
   return "Тюнинг  •  ур. "..v.l
  end
 end
end
event.OnServerEvent:Connect(function(p,op,x,y)
 local d=profiles[p]
 if not d or os.clock()-(last[p] or -1)<.06 then return end
 last[p]=os.clock()
 local msg=act(p,d,op,x,y)
 ranks.track(d)
 if msg~=false then
  if op=="mount" or op=="buy" or op=="sell" or op=="roll" then refresh(p,msg) else send(p,msg) end
 end
end)
event.Parent=RS
Players.PlayerAdded:Connect(join)
for _,p in Players:GetPlayers() do task.spawn(join,p) end
local pending=0
local function leave(p)
 local d=profiles[p]
 if not d then return end
 stop(p,"Игрок вышел")
 profiles[p],last[p],requests[p]=nil,nil,nil
 pending+=1 save(p,d,true) ranks.publish(p,d) pending-=1
end
Players.PlayerRemoving:Connect(leave)
game:BindToClose(function()
 for p in profiles do task.spawn(leave,p) end
 while pending>0 do task.wait(.1) end
end)
while task.wait(60) do
 for p,d in profiles do
  local income=500+d.u[4]*150
  for _,v in d.items do if v.mount then income+=100*v.r*v.l end end
  d.cash+=income
  send(p,"Доход гаража  + $"..income)
  task.spawn(save,p,d,false)
  task.spawn(ranks.publish,p,d)
 end
end
