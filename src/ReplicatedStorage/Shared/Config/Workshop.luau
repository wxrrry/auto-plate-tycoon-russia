--!strict
-- Renovation tiers are permanent per profile, independently of the physical plot.
local Economy=require(script.Parent.EconomyConfig)
local Levels=require(script.Parent.LevelConfig)
local Shop=require(script.Parent.ShopConfig)
local Cellar=require(script.Parent.BasementConfig)
local W={}
export type LevelsMap={[string]:number}
export type Zone={
 id:string, title:string, icon:string, tiers:{string}, costs:{number}, values:{number},
 unit:string, views:{Vector3},
}
W.zones={
 {id="front",title="Фасад",icon="garage",tiers={"Стальной портал","Световой козырёк","Клубная вывеска"},
  costs={750,28800,864000},values={3,9,22},unit="₽/с от гаража",views={Vector3.new(-10,7,43),Vector3.new(0,7.6,17)}},
 {id="floor",title="Покрытие",icon="spray",tiers={"Разметка поста","Модульный пол","Гоночная разметка"},
  costs={1200,40500,1044000},values={.02,.04,.07},unit="от цены крутки",views={Vector3.new(-6.3,10.6,14),Vector3.new(.3,0,2)}},
 {id="light",title="Свет",icon="electronics",tiers={"Световые линии","Соты над постом","Контурный неон"},
  costs={2500,57000,1476000},values={.015,.035,.065},unit="к удаче",views={Vector3.new(0,4.6,14.4),Vector3.new(0,11,-2.5)}},
 {id="bench",title="Мастерская",icon="tune",tiers={"Тумба мастера","Инструментальная стена","Фрезерный станок"},
  costs={3400,72000,1710000},values={.03,.06,.1},unit="к продаже",views={Vector3.new(2,5.2,-2.8),Vector3.new(4.3,3.8,-13.2)}},
 {id="gallery",title="Витрина",icon="number",tiers={"Панель под номера","Золотая оправа","Кубки коллекционера"},
  costs={4200,90000,2016000},values={.08,.16,.3},unit="к доходу стены",views={Vector3.new(-3.2,6.1,7.6),Vector3.new(-14,6,3)}},
 {id="lift",title="Подъёмник",icon="suspension",tiers={"Заездные платформы","Гидравлика","Подъёмник PRO"},
  costs={5500,105000,2430000},values={5,16,40},unit="₽/с за авто",views={Vector3.new(-6.8,5.6,14),Vector3.new(0,3.8,0)}},
} :: {Zone}
W.interval=30
W.thresholds={0,3,8}
W.ranks={"Старт","Мастер","Эксперт","Профи","Элита","Легенда","Чемпион"}
W.index={} :: {[string]:Zone}
for _,zone in W.zones do W.index[zone.id]=zone end
function W.clean(raw:any):LevelsMap
 local result:LevelsMap={}
 for _,zone in W.zones do
  local n=if type(raw)=="table" then raw[zone.id] else nil
  result[zone.id]=if type(n)=="number" and n==n and math.abs(n)<math.huge then math.clamp(math.floor(n),0,#zone.tiers) else 0
 end
 return result
end
function W.total(levels:LevelsMap):number
 local total=0
 for _,zone in W.zones do total+=levels[zone.id] or 0 end
 return total
end
function W.rank(levels:LevelsMap):number
 return math.clamp(1+math.floor(W.total(levels)/3),1,#W.ranks)
end
function W.get(profile:any,id:string):number
 local levels=profile.drive and profile.drive.workshop
 return W.index[id].values[if levels then levels[id] or 0 else 0] or 0
end
function W.effect(zone:Zone,level:number):string
 local value=zone.values[level] or 0
 if zone.id=="front" or zone.id=="lift" then return "+"..value.." "..zone.unit end
 return string.format("%s%g%% %s",if zone.id=="floor" then "-" else "+",value*100,zone.unit)
end
function W.reason(drive:any,id:string,tier:number):string?
 local zone=W.index[id]
 if not zone or not zone.tiers[tier] then return "Уровень недоступен" end
 if drive.workshop[id]+1~=tier then return "Обнови выбранный уровень" end
 if id=="lift" and not drive.cars[drive.selected] then return "Выбери машину в гараже" end
 local count=W.total(drive.workshop)
 if count<W.thresholds[tier] then return "Нужно улучшений бокса "..count.." / "..W.thresholds[tier] end
 return nil
end
function W.discount(profile:any):number
 return W.get(profile,"floor")+Economy.equipmentBonus(profile,"supply")
end
function W.saleBonus(profile:any,now:number):number
 local buff=profile.cellarBuffs
 local preserve=if buff and buff.activeId and buff.expiresAt>now then Cellar.getPreserve(buff.activeId) else nil
 local tea=0
 for _,b in profile.activeShopBuffs or {} do
  local spec=Shop.getItem(b.itemId)
  if spec and spec.kind=="Buff" and spec.effectKind=="sell" and b.expiresAt>now then tea=math.max(tea,spec.value or 0) end
 end
 return Levels.getBonusesForLevel(profile.level or 1).sellBonus+Economy.equipmentBonus(profile,"appraisal")+W.get(profile,"bench")+tea+(if preserve then preserve.sellBonusMultiplier else 0)
end
function W.wallMultiplier(profile:any):number
 local level=Levels.getBonusesForLevel(profile.level or 1)
 return 1+level.wallIncomeBonus+(if (profile.upgrades.secondFloor or 0)>0 then .25 else 0)+W.get(profile,"gallery")+Economy.equipmentBonus(profile,"contracts")
end
function W.income(profile:any):(number,number,number)
 local d=profile.drive
 local garage=Economy.BASE_GARAGE_INCOME_PER_SECOND+W.get(profile,"front")
 if d.cars[d.selected] then garage+=W.get(profile,"lift") end
 local value=0
 for _,p in profile.plates do
  if p.placement and p.placement.kind=="Wall" then
   local spec=Economy.RARITIES[p.rarity]
   if spec then value+=spec.wallIncomePerSecond end
  end
 end
 local wall=value*W.wallMultiplier(profile)
 return garage+wall,garage,wall
end
return table.freeze(W)
