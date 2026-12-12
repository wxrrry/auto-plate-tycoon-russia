--!strict
local config=script.Parent
local Workshop=require(config.Workshop)
local Plates=require(config.PlateConfig)
local G={}
G.regions=Plates.REGIONS
G.steps={
 {title="Выбей первый номер",note="В гараже открой компьютер и нажми «Выбить».",icon="roll",route="Travel",label="К компьютеру",reward=1000},
 {title="Продай один номер",note="В инвентаре выбери ненужный номер и продай его.",icon="money",route="Inventory",label="Инвентарь",reward=1500},
 {title="Обнови бокс",note="Начни с фасада. Он увеличит доход гаража.",icon="garage",route="Workshop",label="В бокс",reward=1000},
 {title="Выбей пять номеров",note="Оставь лучшие для коллекции и тюнинга.",icon="number",route="Roll",label="Выбить",reward=2500},
}
G.milestones={{goal=5,reward=2500},{goal=15,reward=7500},{goal=30,reward=20000},{goal=#G.regions,reward=100000}}
function G.done(p:any,i:number):boolean
 if i==1 then return p.stats.totalRolled>=1 end
 if i==2 then return p.stats.totalSold>=1 end
 if i==3 then return Workshop.total(p.drive.workshop)>0 end
 return i==4 and p.stats.totalRolled>=5
end
function G.count(p:any):number
 local total=0
 for _,r in G.regions do
  if p.achievements["Region_"..r.code]==1 then total+=1 end
 end
 return total
end
function G.active(p:any):boolean
 if p.achievements.SkipGuide==1 then return false end
 for i in G.steps do if not p.achievements["Guide_"..i] then return true end end
 return false
end
return table.freeze(G)
