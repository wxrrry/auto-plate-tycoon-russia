--!strict
-- Zero denotes an unconfigured SKU. Configure published IDs here only.
local Shop={}
export type Item={key:string,category:number,icon:string,title:string,description:string,id:number,kind:string,amount:number,badge:string?}
Shop.categories={"Валюта","Авто","Косметика","Номера","Бусты","Пропуск","Наборы"}
Shop.items={
 {key="tokens",category=1,icon="money",title="100 жетонов",description="Для особой краски в гараже. Жетоны нельзя тратить на розыгрыши.",id=0,kind="Product",amount=100},
 {key="rally",category=2,icon="hatch",title="Спутник R",description="Постоянный доступ к раллийному хэтчбеку и его дереву.",id=0,kind="Pass",amount=1},
 {key="paint",category=3,icon="spray",title="Аметист",description="Постоянный цвет кузова для всех машин.",id=0,kind="Pass",amount=1},
 {key="plate",category=4,icon="number",title="Серия А 777 АА 77",description="Один конкретный номер, без розыгрыша. Обмен и продажа недоступны.",id=0,kind="Product",amount=1},
 {key="boost",category=5,icon="clover",title="Удача ×2",description="Удвоенный вес редких и более ценных серий на 30 минут. Время суммируется.",id=0,kind="Product",amount=1800},
 {key="pass",category=6,icon="pass",title="Клубный пропуск",description="Постоянный доступ к премиальным наградам каждого сезона.",id=0,kind="Pass",amount=1},
 {key="bundle",category=7,icon="rewards",title="Набор механика",description="80 деталей, 10 звёзд и 50 жетонов покраски.",id=0,kind="Product",amount=80},
} :: {Item}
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
