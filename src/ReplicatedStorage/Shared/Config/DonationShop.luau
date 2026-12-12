--!strict
-- Zero denotes an unconfigured SKU. Configure published IDs here only.
local Shop={}
export type Item={key:string,category:number,icon:string,title:string,description:string,id:number,kind:string,amount:number,badge:string?}
Shop.categories={"Валюта","Авто","Косметика","Номера","Бусты","Пропуск","Наборы"}
Shop.items={
 {key="starter",category=7,icon="crate",title="Набор новичка",description="25 деталей и 3 звезды для первых улучшений автомобиля.",id=0,kind="Product",amount=25},
 {key="parts",category=7,icon="engine",title="Ящик деталей",description="250 деталей для дерева тюнинга. Не заменяет рубли и звёзды.",id=0,kind="Product",amount=250},
 {key="stars",category=7,icon="trophy",title="Звёзды мастера",description="30 звёзд для старших ступеней тюнинга.",id=0,kind="Product",amount=30},
 {key="pro",category=7,icon="special",title="Набор PRO",description="600 деталей и 60 звёзд для тюнинга. Не включает автомобиль.",id=0,kind="Product",amount=600},
 {key="tokens",category=1,icon="money",title="100 жетонов",description="Для особой краски в гараже. Жетоны нельзя тратить на розыгрыши.",id=0,kind="Product",amount=100},
 {key="rally",category=2,icon="hatch",title="Спутник R",description="Постоянный доступ к раллийному хэтчбеку и его дереву.",id=0,kind="Pass",amount=1},
 {key="paint",category=3,icon="spray",title="Аметист",description="Постоянный цвет кузова для всех машин.",id=0,kind="Pass",amount=1},
 {key="plate",category=4,icon="number",title="Серия А 777 АА 77",description="Один конкретный номер, без розыгрыша. Обмен и продажа недоступны.",id=0,kind="Product",amount=1},
 {key="boost",category=5,icon="clover",title="Удача ×2",description="Удвоенный вес редких и более ценных серий на 30 минут. Время суммируется.",id=0,kind="Product",amount=1800},
 {key="pass",category=6,icon="pass",title="Клубный пропуск",description="Постоянный доступ к премиальным наградам каждого сезона.",id=0,kind="Pass",amount=1},
 {key="bundle",category=7,icon="rewards",title="Набор механика",description="80 деталей, 10 звёзд и 50 жетонов покраски.",id=0,kind="Product",amount=80},
} :: {Item}
Shop.planned = {starter=39,parts=249,stars=179,pro=599,tokens=29,rally=349,paint=149,plate=299,boost=59,pass=449,bundle=129}
Shop.bundleStars=10
Shop.bundleTokens=50
Shop.paintPrice=50
Shop.specialPaint=7
Shop.directPlate={letters="ААА",digits="777",region="77"}
Shop.byKey={} :: {[string]:Item}
Shop.products={} :: {[number]:Item}
Shop.passes={} :: {[number]:Item}
for _,item in Shop.items do
 Shop.byKey[item.key]=item
 if item.id>0 then
  local index=if item.kind=="Pass" then Shop.passes else Shop.products
  assert(not index[item.id],"Повтор ID в DonationShop")
  index[item.id]=item
 end
end
return table.freeze(Shop)
