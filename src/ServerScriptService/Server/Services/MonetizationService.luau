--!strict
local Market=game:GetService("MarketplaceService")
local Players=game:GetService("Players")
local Policy=game:GetService("PolicyService")
local Shared=game:GetService("ReplicatedStorage").Shared
local Catalog=require(Shared.Config.DonationShop)
local Cars=require(Shared.Config.Vehicles)
local Progress=require(Shared.Config.ClubProgression)
local Capacity=require(Shared.Config.ProfileConfig)
local Evaluator=require(Shared.Plates.PlateEvaluator)
local Store=require(script.Parent.PlayerDataService)
local Registry=require(script.Parent.Parent.Net.RemoteRegistry)
local Service={}
local notice:RemoteEvent
local function message(player:Player,success:boolean,str:string)
 if player.Parent==Players then notice:FireClient(player,success,str) end
end
function Service.collectPlate(profile:any):(boolean,string?)
 local d=profile.drive
 if d.pendingPlates<1 then return false,"Нет заказов" end
 if #profile.plates>=Capacity.MAX_COLLECTION_SIZE then return false,"Освободи место в коллекции" end
 local spec=Catalog.directPlate
 local rarity=Evaluator.evaluate(spec.letters,spec.digits,spec.region).rarity
 local plate={id="p_"..profile.nextPlateSeq,letters=spec.letters,digits=spec.digits,region=spec.region,
  paid=true,locked=true,luck=Progress.plateLuck[rarity],rarity=rarity,rolledAt=os.time(),priceVariance=0}
 profile.nextPlateSeq+=1
 table.insert(profile.plates,plate)
 d.pendingPlates-=1
 return true,nil
end
function Service.grant(p:any,item:Catalog.Item,receipt:string,now:number):(boolean,string?)
 if p.receipts[receipt] then return false,"Duplicate" end
 local d=p.drive
 if item.key=="tokens" then d.tokens+=item.amount
 elseif item.key=="pro" then d.parts+=item.amount d.stars+=60
 elseif item.key=="parts" then d.parts+=item.amount
 elseif item.key=="stars" then d.stars+=item.amount
 elseif item.key=="starter" then d.parts+=item.amount d.stars+=3
 elseif item.key=="bundle" then
  d.tokens+=Catalog.bundleTokens
  d.parts+=item.amount
  d.stars+=Catalog.bundleStars
 elseif item.key=="plate" then
  d.pendingPlates+=1
  if #p.plates<Capacity.MAX_COLLECTION_SIZE then Service.collectPlate(p) end
 elseif item.key=="boost" then d.boostUntil=math.max(now,d.boostUntil)+item.amount
 else return false,"UnknownProduct" end
 p.receipts[receipt]=true
 return true,nil
end
local function process(r:any):Enum.ProductPurchaseDecision
 local retry=Enum.ProductPurchaseDecision.NotProcessedYet
 local item=Catalog.products[r.ProductId]
 local p=Players:GetPlayerByUserId(r.PlayerId)
 if not p or not item or not Store.isProfileReady(p) or type(r.PurchaseId)~="string" or r.PurchaseId=="" then return retry end
 local key=r.PurchaseId
 local ok,reason=Store.updateProfile(p,function(profile)
  return Service.grant(profile,item,key,os.time())
 end)
 if not ok and reason~="Duplicate" then return retry end
 if not Store.saveReceipt(p,key) then
  message(p,false,"Заказ ждёт сохранения. Покупать повторно не нужно.")
  return retry
 end
 if ok then message(p,true,"Куплено: "..item.title) end
 return Enum.ProductPurchaseDecision.PurchaseGranted
end
local function verifyPass(player:Player,item:Catalog.Item,notify:boolean)
 local ok,owns=pcall(function() return Market:UserOwnsGamePassAsync(player.UserId,item.id) end)
 if not ok then
  message(player,false,"Roblox не ответил при проверке пропуска")
  return
 end
 local changed=Store.updateProfile(player,function(p)
  local d=p.drive
  if owns then
   d.passes[item.key]=true
   if item.key=="rally" and not d.cars.rally then d.cars.rally=Cars.preview(Cars.byId.rally) end
  else
   d.passes[item.key]=nil
   if item.key=="rally" then
    if d.selected=="rally" then d.selected="" end
    d.mounts.rally=nil
   elseif item.key=="paint" and not d.paintOwned then
    for id,build in d.cars do if build.paint==Catalog.specialPaint then build.paint=Cars.byId[id].paint end end
   end
  end
  return true,nil
 end)
 if notify then
  if changed and owns then message(player,true,"Куплено: "..item.title)
  else message(player,false,"Проверка покупки ещё не завершена. Перезайди в игру.") end
 end
end
function Service.start()
 notice=Registry.getEvent("PurchaseNotice")
 Market.ProcessReceipt=function(receipt)
  local ok,decision=pcall(process,receipt)
  if not ok then warn("Ошибка сохранения покупки",decision) return Enum.ProductPurchaseDecision.NotProcessedYet end
  return decision
 end
 Market.PromptGamePassPurchaseFinished:Connect(function(player,id,bought)
  if bought and Catalog.passes[id] then verifyPass(player,Catalog.passes[id],true) end
 end)
 Store.onProfileLoaded(function(p)
  for _,pass in Catalog.passes do task.spawn(verifyPass,p,pass,false) end
  if Catalog.byKey.boost.id>0 then
   local ok,policy=pcall(function() return Policy:GetPolicyInfoForPlayerAsync(p) end)
   local allowed=ok and policy.ArePaidRandomItemsRestricted==false
   if p.Parent then
    p:SetAttribute("PaidLuckAllowed",allowed)
    Store.updateProfile(p,function(profile)
     profile.drive.boostAllowed=allowed
     return true,nil
    end)
   end
  end
 end)
end
return Service
