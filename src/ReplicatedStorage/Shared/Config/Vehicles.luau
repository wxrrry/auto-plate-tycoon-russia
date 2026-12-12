--!strict
-- All stat deltas are applied on top of base values. Mass is measured in kg.
local V={}
export type Car={id:string,title:string,icon:string,rarity:string,cost:number,paint:number,base:{number},body:string,product:string?}
export type Branch={id:string,title:string,stat:number,delta:number,cost:number,gate:number,prereq:{[number]:{[string]:number}},visual:string}
export type Build={paint:number,levels:{[string]:number}}
export type Garage={selected:string,cars:{[string]:Build},parts:number,stars:number}
V.cars={
 {id="classic",title="Классика 07",icon="sedan",rarity="Common",cost=1200,paint=1,base={148,56,48,1060},body="sedan"},
 {id="sport",title="Спутник GT",icon="hatch",rarity="Rare",cost=98000,paint=4,base={182,72,65,950},body="hatch"},
 {id="trail",title="Тайга 4×4",icon="suv",rarity="Epic",cost=1250000,paint=5,base={162,81,61,1250},body="suv"},
 {id="touring",title="Волна RS",icon="sedan",rarity="Legendary",cost=8900000,paint=2,base={218,85,87,1170},body="touring"},
 {id="rally",title="Спутник R",icon="hatch",rarity="Epic",cost=0,paint=6,base={190,76,72,955},body="rally",product="rally"},
} :: {Car}
V.paints={"D93424","E4EAF4","19212D","1862C4","367043","ECA724","A951CE"}
V.paintNames={"Рубин","Жемчуг","Графит","Кобальт","Тайга","Янтарь","Аметист"}
V.stats={"Скорость","Управление","Ускорение","Масса"}
V.units={" км/ч"," бал."," бал."," кг"}
V.maxStats={320,152,152,1500}
V.tierNames={"I","II","III","IV","V","VI"}
V.factors={1,3,11,45,165,620}
V.parts={0,1,3,6,10,16}
V.stars={0,0,0,0,1,2}
V.branches={
 {id="engine",title="Двигатель",stat=1,delta=4,cost=800,gate=0,prereq={},visual="Воздухозаборники"},
 {id="turbo",title="Турбо",stat=3,delta=3,cost=1200,gate=0,prereq={[2]={engine=2}},visual="Спортивный выхлоп"},
 {id="grip",title="Сцепление",stat=2,delta=3,cost=650,gate=0,prereq={},visual="Диски и шины"},
 {id="nitro",title="Нитро",stat=3,delta=2,cost=1700,gate=0,prereq={[3]={turbo=3,transmission=2}},visual="Синие сопла"},
 {id="suspension",title="Подвеска",stat=4,delta=-15,cost=950,gate=0,prereq={[4]={grip=3}},visual="Клиренс"},
 {id="transmission",title="Трансмиссия",stat=1,delta=3,cost=1050,gate=0,prereq={[3]={engine=2}},visual="Пороги"},
 {id="aero",title="Аэродинамика",stat=1,delta=4,cost=2250,gate=14,prereq={[1]={engine=3,grip=2}},visual="Спойлер"},
 {id="electronics",title="Электроника",stat=2,delta=3,cost=2650,gate=21,prereq={[1]={transmission=3}},visual="Светодиоды"},
 {id="special",title="Спецмодули",stat=3,delta=3,cost=3400,gate=30,prereq={[1]={aero=2,electronics=2},[6]={nitro=5,turbo=5}},visual="Гоночные полосы"},
} :: {Branch}
V.byId={} :: {[string]:Car}
V.byBranch={} :: {[string]:Branch}
for _,car in V.cars do V.byId[car.id]=car end
for _,branch in V.branches do V.byBranch[branch.id]=branch end
function V.total(build:Build?):number
 local total=0
 if build then for _,lvl in build.levels do total+=lvl end end
 return total
end
function V.statsFor(car:Car,build:Build?):{number}
 local values=table.clone(car.base)
 if build then
  for _,branch in V.branches do values[branch.stat]+=branch.delta*(build.levels[branch.id] or 0) end
 end
 return values
end
function V.cost(branch:Branch,tier:number):(number,number,number)
 return math.round(branch.cost*V.factors[tier]),V.parts[tier],V.stars[tier]
end
function V.lockReason(build:Build?,branch:Branch,tier:number):string?
 if not build then return "Купи машину, чтобы открыть прокачку" end
 local current=build.levels[branch.id] or 0
 if current>=#V.factors then return "Ветка завершена" end
 if current>=tier then return "Уже установлено" end
 if current+1~=tier then return "Сначала нужен предыдущий уровень" end
 if V.total(build)<branch.gate then return "Установи улучшения на эту машину: "..V.total(build).." / "..branch.gate end
 local missing={}
 for id,n in branch.prereq[tier] or {} do
  if (build.levels[id] or 0)<n then table.insert(missing,V.byBranch[id].title.." "..V.tierNames[n]) end
 end
 return if #missing>0 then "Требуется: "..table.concat(missing," + ") else nil
end
function V.preview(car:Car):Build
 return {paint=car.paint,levels={}}
end
return table.freeze(V)
