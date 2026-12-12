--!strict
local A=require(script.Parent.Kit)
local K,T,L,button=A.K,A.T,A.L,A.button
local P=require(A.config.ClubProgression)
local function boost(n:number):string return string.format("+%g%%",n*100) end
local function mult(n:number):string return string.format("×%.4g",n) end
local function luck(c:any):number
 local p,w,info=c.host,c.w,c.s.luckInfo
 local compact=w<700
 local width=if compact then w else math.floor((w-16)/2)
 local hero=K.surface(p,0,0,width,90)
 A.art(hero,"clover",6,4,82,82,2)
 K.text(hero,96,10,width-108,42,"УДАЧА  "..mult(info.total),K.mint,24)
 K.text(hero,96,54,width-108,24,"Эпические и выше  "..mult(info.elite),K.ice,15)
 local rows={
  {"Базовая удача",mult(info.base)},{"Номера на стене  ×1",boost(info.wall)},{"Номера на авто  ×2",boost(info.car)},
  {"Коллекции",boost(info.sets)},{"Уровень и мастерство",boost(info.level+info.mastery)},
  {"Усиление чаем",boost(info.tea)},{"Подвал  /  редкие и выше",boost(info.jar).." / "..boost(info.eliteJar)},
  {"Сканер удачи",boost(info.scanner or 0)},{"Свет в боксе",boost(info.lighting or 0)},{"Сезон",boost(info.season)},{"Ежедневные задания",boost(info.daily)},{"Ночной множитель",mult(info.night)},
  {"Буст удачи",mult(info.boost)},
 }
 local y=100
 for i,r in rows do
  local f=K.box(p,0,y,width,30,if i%2==0 then K.raised else K.base,4)
  K.text(f,10,0,width*.67,30,r[1],K.white,15)
  K.text(f,width*.7,0,width*.28,30,r[2],K.gold,16,true)
  y+=32
 end
 local panel=K.box(p,w-width,if compact then y+8 else 0,width,364,K.base,L.Radius)
 local line=A.odds(panel,0,width,info,false)
 for _,entry in {{"Inventory","Установить номера","number"},{"Progress","Мастерство и награды","pass"},{"Store","Буст удачи","clover"}} do
  if c.noProducts and entry[1]=="Store" then continue end
  button(panel,0,line,width,L.Tab,entry[2],A.c.Primary,entry[3],function()
   if entry[1]=="Store" then c.q.category=require(A.config.DonationShop).byKey.boost.category end
   c.nav(entry[1])
  end)
  line+=56
 end
 return y+(if compact then line+16 else 0)
end
local function progress(c:any):number
 local p,w,d,s=c.host,c.w,c.d,c.s
 local time=s.luckInfo.time
 local season,code=P.season(time)
 local active=P.seasons[season]
 local mastery=P.mastery(s.stats.totalRolled)
 local total=s.stats.totalRolled
 local hero=K.surface(p,0,0,w,104)
 A.art(hero,"crown",8,8,88,88,2)
 K.text(hero,106,6,w-118,32,active.title.."   "..boost(active.luck),K.gold,22)
 K.text(hero,106,42,w-118,22,"Мастерство "..mastery.."    /    "..boost(mastery*P.masteryBonus),K.white,16)
 K.text(hero,106,64,w-118,18,"Выбито "..total.."   •   "..P.rollParts.." дет. за номер, звезда за "..P.starInterval,K.muted,14)
 A.bar(hero,106,88,w-124,if mastery==P.maxMastery then 1 else total%P.masteryStep/P.masteryStep,K.mint)
 button(p,0,112,w,L.Tab,"Первые шаги   /   Альбом регионов",A.c.Primary,"passport",function() c.nav("Guide") end)
 local y=120+L.Tab
 local function reward(i:number,title:string,details:string,have:number,goal:number,claimed:boolean,seasonal:boolean)
  local panel=K.surface(p,0,y,w,84)
  local can=not claimed and have>=goal
  local need=seasonal and not d.passes.pass
  K.text(panel,8,4,w-130,24,title.."   "..math.min(goal,have).."/"..goal,K.white,17)
  K.text(panel,8,28,w-132,34,details,K.ice,14).TextWrapped=true
  A.bar(panel,10,66,w-136,have/goal,K.gold)
  button(panel,w-116,18,106,L.Tab,if claimed then "Взято" elseif need then "Пропуск" elseif can then "Забрать" else "В работе",if need then A.c.Primary else A.c.Success,nil,function()
   if need then c.q.category=require(A.config.DonationShop).byKey.pass.category c.nav("Store")
   else c.act(if seasonal then "season" else "daily","","",i) end
  end,if claimed then "Получено" elseif not need and not can then "Заверши задание" else nil)
  y+=92
 end
 A.head(p,y,w,"ЗАДАНИЯ  /  ДО 00:00 МСК","gift")
 y+=42
 for i,v in P.daily do
  local today=d.day==P.day(time)
  reward(i,v.label,v.parts.." дет.   "..v.stars.." зв.   "..boost(P.dailyBonus).." на "..(v.duration/60).." мин",if today then d[v.id] else 0,v.goal,today and d[v.id.."Claim"],false)
 end
 A.head(p,y,w,"КОЛЛЕКЦИИ РЕГИОНОВ","number")
 y+=42
 local regions=P.regions(s)
 for _,v in P.collections do
  local done=0
  local panel=K.surface(p,0,y,w,60)
  for i,id in v.regions do
   if regions[id] then done+=1 end
   K.text(panel,10+(i-1)*60,30,58,22,if regions[id] then "+ "..id else id,if regions[id] then K.mint else K.muted,15)
  end
  K.text(panel,10,6,w-94,24,v.title.."   "..done.."/"..#v.regions,K.white,17)
  K.text(panel,w-78,0,72,60,boost(v.luck),if done==#v.regions then K.mint else K.muted,17,true)
  y+=68
 end
 if not c.noProducts or d.passes.pass then
  A.head(p,y,w,"КЛУБНЫЙ ПРОПУСК","pass")
  y+=42
  for i,v in P.passRewards do
   reward(i,"Выбито",v.parts.." деталей   "..v.stars.." зв.",if code==d.season then d.seasonRolls else 0,v.goal,code==d.season and d.claimed[tostring(i)]==true,true)
  end
 end
 button(p,0,y,w,L.Tab,"Все квесты",A.c.Primary,"gift",function() c.nav("Quests") end)
 return y+56
end
return function(c:any):number
 return if c.page=="Luck" then luck(c) else progress(c)
end
