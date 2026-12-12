--!strict
local P={}
P.plateLuck={Common=.005,Uncommon=.01,Rare=.025,Epic=.05,Legendary=.08,Mythic=.12} :: {[string]:number}
P.collections={
 {title="Столица",regions={"77","97","777"},luck=.06},
 {title="Северная столица",regions={"78","98","178"},luck=.055},
 {title="На юг",regions={"23","61","93"},luck=.04},
}
P.daily={
 {id="roll",label="Выбей номера",goal=5,parts=4,stars=1,duration=1200},
 {id="sell",label="Продай номера",goal=3,parts=6,stars=2,duration=1800},
}
P.dailyBonus=.12
P.seasons={
 {title="Зимний гараж",luck=.05},
 {title="Весенний старт",luck=.035},
 {title="Летний заезд",luck=.04},
 {title="Осенний кубок",luck=.045},
}
P.masteryStep=25
P.masteryBonus=.005
P.maxMastery=30
P.rollParts=1
P.starInterval=8
P.passRewards={{goal=3,parts=6,stars=1},{goal=15,parts=15,stars=2},{goal=45,parts=30,stars=4},{goal=100,parts=55,stars=7}}
function P.day(now:number):number return math.floor((now+10800)/86400) end
function P.season(now:number):(number,number)
 local d=os.date("!*t",now+10800) :: any
 local n=math.floor(d.month%12/3)+1
 return n,(d.year+(if d.month==12 then 1 else 0))*10+n
end
function P.mastery(total:number):number return math.min(P.maxMastery,math.floor(total/P.masteryStep)) end
function P.regions(profile:any):{[string]:boolean}
 local result:{[string]:boolean}={}
 for _,p in profile.plates do result[p.region]=true end
 for _,c in profile.basementCrates or {} do
  for _,p in c.plates do result[p.region]=true end
 end
 return result
end
function P.describe(plate:any):string
 local points=(plate.luck or P.plateLuck[plate.rarity] or 0)*100
 return string.format("На стене +%g%%   •   На авто +%g%%",points,points*2)
end
return table.freeze(P)
