--!strict
local A=require(script.Parent.Kit)
local K,T,L,button=A.K,A.T,A.L,A.button
local E=require(A.config.EconomyConfig)
local Rules=require(A.config.AutoSale)
local function field(host:Instance,w:number,y:number,title:string,value:string,set:(string)->())
 K.text(host,12,y,w-144,44,title,K.white,16).TextWrapped=true
 local frame=K.box(host,w-128,y,116,44,T.Club.Ink,8,K.line)
 local box=Instance.new("TextBox")
 box.Size=UDim2.fromScale(1,1)
 box.BackgroundTransparency=1
 box.Text=value
 box.PlaceholderText="Любой"
 box.PlaceholderColor3=K.muted
 box.Font=T.Fonts.Bold
 box.TextColor3=K.gold
 box.TextSize=17
 box.ClearTextOnFocus=false
 box:GetPropertyChangedSignal("Text"):Connect(function() set(box.Text) end)
 box.Parent=frame
end
return function(c:any):number
 local q,s,w,p=c.q,c.s,c.w,c.host
 local level=s.upgrades.autoSell
 local spec=E.AUTO_SELL_LEVELS[level]
 if not q.sales then
  local a=s.automation
  q.sales={level=level,on=a.autoSellEnabled,map=table.clone(a.autoSellRarities),patterns=a.keepPatterns,
    region=a.keepRegion,limit=tostring(a.autoSellLimit)}
 end
 local d=q.sales
 local compact=w<650
 local width=if compact then w else math.floor((w-10)/2)
 local panel=K.surface(p,0,0,width,324)
 A.art(panel,"money",10,8,46,46,2)
 K.text(panel,62,7,width-70,25,"АВТОПРОДАЖА   /   "..level.." из "..E.MAX_AUTO_SELL_LEVEL,K.gold,19)
 q.salesInfo=K.text(panel,62,33,width-70,21,"Продано  "..s.stats.autoSold.."    /    "..A.cash(s.stats.autoRevenue),K.mint,14)
 button(panel,10,64,width-20,46,if d.on then "Включена" else "Выключена",if d.on then A.c.Success else K.raised,nil,function()
  d.on=not d.on c.draw()
 end,if level==0 then "Сначала открой автопродажу" else nil)
 for i,id in {"Common","Uncommon","Rare"} do
  local can=Rules.allowed(level,id)
  local selected=can and d.map[id]==true
  local y=119+(i-1)*50
  K.text(panel,12,y,width-139,44,E.RARITIES[id].displayName,T.getReadableRarityTextColor(id,K.base),17)
  button(panel,width-124,y,114,44,if not can then "Ур. "..(if id=="Rare" then 2 else 1) elseif selected then "Продавать" else "Оставлять",if selected then A.c.Success else K.raised,nil,function()
   d.map[id]=not d.map[id] c.draw()
  end,if can then nil else "Повысь уровень в мастерской")
 end
 K.text(panel,10,270,width-20,44,"Эпические, легендарные и мифические номера всегда остаются у тебя.",K.ice,15,true).TextWrapped=true
 local top=if compact then 334 else 0
 local rules=K.surface(p,w-width,top,width,324)
 A.head(rules,6,width,"ЗАЩИТА НОМЕРОВ","icon_lock")
 field(rules,width,50,"Продавать до, ₽",d.limit,function(v) d.limit=v end)
 field(rules,width,102,"Оставлять регион",d.region,function(v) d.region=v end)
 K.text(rules,12,152,width-24,36,"0 ₽ снимает лимит. Цена учитывает бонусы. Пустой регион снимает защиту региона.",K.muted,14,true).TextWrapped=true
 button(rules,10,195,width-20,46,if d.patterns then "Защита комбинаций включена" else "Защита комбинаций выключена",if d.patterns then A.c.Success else K.raised,nil,function() d.patterns=not d.patterns c.draw() end)
 K.text(rules,12,244,width-24,34,"Сохранять зеркальные 121, тройные 777, серии 00X и X00.",K.white,14,true).TextWrapped=true
 K.text(rules,10,283,width-20,27,"Бонус автопродажи   +"..math.round(spec.bonusMultiplier*100).."%",K.mint,17,true)
 local y=top+334
 local cost=E.getUpgradeCost("autoSell",level+1)
 button(p,0,y,w,L.Tab,if cost then "Мастерская   /   Ур. "..(level+1).." за "..A.cash(cost) else "Мастерская   /   Максимум",K.raised,"bench",function() c.nav("Equipment") end)
 y+=56
 K.text(p,4,y,w-8,38,"Изменения действуют после сохранения только на новые крутки. Номера из коллекции не продаются.",K.muted,15,true).TextWrapped=true
 y+=46
 local half=math.floor((w-8)/2)
 button(p,0,y,half,L.Tab,"Отменить",K.raised,nil,function() q.sales=nil c.draw() end)
 button(p,half+8,y,half,L.Tab,"Сохранить",A.c.Success,nil,function()
  local patch={autoSellEnabled=d.on,autoSellRarities=table.clone(d.map),autoSellLimit=tonumber(d.limit) or -1,keepRegion=d.region,keepPatterns=d.patterns}
  local ok,err=Rules.apply(table.clone(s.automation),level,patch)
  if not ok then c.toast(false,if err=="AutoSellLevelTooLowForRarity" then "Повысь уровень автопродажи" else err or "Проверь настройки") return end
  if not c.ensureDesk(true) then return end
  c.run(function() return c.api.updateAutomationSettings(patch) end,"Автопродажа настроена")
 end,if level==0 then "Открой автопродажу" else nil)
 button(p,0,y+56,w,L.Touch,"< Назад",K.raised,nil,function() c.nav("Equipment") end)
 return y+100
end
