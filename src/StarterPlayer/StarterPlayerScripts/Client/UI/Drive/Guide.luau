--!strict
local A=require(script.Parent.Kit)
local G=require(A.config.LaunchGuide)
local K=A.K

return function(c:any):number
 local p,w,s=c.host,c.w,c.s
 local album=c.q.album==true
 local count=G.count(s)
 local finished=0
 for i in G.steps do if G.done(s,i) then finished+=1 end end
 local header=K.surface(p,0,0,w,92)
 A.art(header,if album then "passport" else "sedan",6,6,80,80,2)
 local title=if album then "Коды регионов   "..count.." / "..#G.regions else "Первые шаги   "..finished.." / "..#G.steps
 K.text(header,90,4,w-100,32,title,K.gold,21)
 K.text(header,90,36,w-100,32,if album then "Автопродажа сохраняет отметки" else "Вернись сюда из вкладки «Сезон»",K.white,15).TextWrapped=true
 A.bar(header,90,74,w-106,if album then count/#G.regions else finished/#G.steps,K.mint)
 for i,label in {"Обучение","Альбом"} do
  A.button(p,(i-1)*(w+8)/2,100,(w-8)/2,44,label,if album==(i==2) then K.gold else K.raised,nil,function()
   c.q.album=i==2
   c.draw(true)
  end)
 end
 local y=152
 if album then
  local cols=if w>=680 then 4 elseif w>=400 then 2 else 1
  local dx=(w+8)/cols
  for i,m in G.milestones do
   local claimed=s.achievements["Album_"..i]==1
   local ready=count>=m.goal
   local tile=K.surface(p,(i-1)%cols*dx,y+math.floor((i-1)/cols)*94,dx-8,86)
   K.text(tile,4,0,dx-16,34,m.goal.." кодов   •   "..A.cash(m.reward),K.gold,16,true)
   A.button(tile,6,34,dx-20,44,if claimed then "Получено" elseif ready then "Забрать" else count.." / "..m.goal,A.c.Success,nil,function()
    c.act("album","","",i)
   end,if claimed then "Уже получено" elseif not ready then "Собери ещё коды" else nil)
  end
  y+=math.ceil(#G.milestones/cols)*94
  local columns=math.max(1,math.floor((w+8)/218))
  local step=(w+8)/columns
  for i,r in G.regions do
   local found=s.achievements["Region_"..r.code]==1
   local row=K.box(p,(i-1)%columns*step,y+math.floor((i-1)/columns)*50,step-8,44,K.raised,7,if found then K.mint else K.line)
   local badge=K.box(row,6,6,50,32,if found then K.mint else K.base,4)
   K.text(badge,0,0,50,32,r.code,if found then K.base else K.muted,20,true)
   K.text(row,64,2,step-80,40,r.name,if found then K.white else K.muted,16)
  end
  return y+math.ceil(#G.regions/columns)*50
 end
 local small=w<530
 local h=if small then 154 else 96
 for i,step in G.steps do
  local claimed=s.achievements["Guide_"..i]==1
  local ready=G.done(s,i)
  local tile=K.surface(p,0,y,w,h)
  A.art(tile,step.icon,6,8,66,66,2)
  local width=if small then w-90 else w-242
  K.text(tile,80,4,width,28,i..". "..step.title,K.white,19)
  K.text(tile,80,32,width,36,step.note,K.muted,15).TextWrapped=true
  K.text(tile,80,68,width,22,"+ "..A.cash(step.reward),K.gold,16)
  A.button(tile,if small then 8 else w-154,if small then 100 else 25,if small then w-16 else 144,46,
   if claimed then "Получено" elseif ready then "Забрать" else step.label,if ready then A.c.Success else A.c.Primary,nil,function()
    if ready then c.act("guide","","",i)
    elseif step.route=="Travel" then c.travel()
    else c.nav(step.route) end
   end,if claimed then "Уже получено" else nil)
  y+=h+8
 end
 if G.active(s) then
  A.button(p,0,y,w,44,"Не открывать при входе",K.raised,nil,function() c.act("skipGuide") end)
  y+=52
 end
 return y
end
