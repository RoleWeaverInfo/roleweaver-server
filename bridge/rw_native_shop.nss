// Converted merchants use the world's store. Never create, save, restock,
// retag, modify prices/hooks, or destroy it through the Addon's shop system.
#include "rw_core"
#include "nwnx_player"

object RWNativeStore(object npc)
{
    string tag=GetLocalString(npc,"rw_native_store");
    if(GetLocalString(npc,"rw_import_profile")=="" || !GetLocalInt(npc,"rw_native_shop") || tag=="")return OBJECT_INVALID;
    object shop=GetObjectByTag(tag);
    if(!GetIsObjectValid(shop) || GetObjectType(shop)!=OBJECT_TYPE_STORE || GetIsObjectValid(GetObjectByTag(tag,1)))return OBJECT_INVALID;
    return shop;
}

int RWNativeShopConfigure(object npc,json config)
{
    string tag=RWS(config,"tag");int enabled=RWI(config,"enabled");
    int buy=RWI(config,"buy_adjust"),sell=RWI(config,"sell_adjust");
    if((enabled!=0 && enabled!=1) || GetStringLength(tag)>64 || (enabled && tag=="") || buy < -100 || buy > 100 || sell < -100 || sell > 100)return FALSE;
    SetLocalInt(npc,"rw_native_shop",enabled);SetLocalString(npc,"rw_native_store",tag);
    SetLocalInt(npc,"rw_native_buy",buy);SetLocalInt(npc,"rw_native_sell",sell);
    return TRUE;
}

json RWNativeShopSnapshot(object npc)
{
    json v=RWBase("merchant_stock",npc);object shop=RWNativeStore(npc);
    v=JsonObjectSet(v,"native",JsonInt(TRUE));
    v=JsonObjectSet(v,"store_tag",JsonString(GetLocalString(npc,"rw_native_store")));
    v=JsonObjectSet(v,"rules_revision",JsonString(GetLocalString(npc,"rw_import_revision")));
    v=JsonObjectSet(v,"stock_revision",JsonString(ObjectToString(shop)));
    string status="disabled";
    if(GetLocalInt(npc,"rw_native_shop"))status=GetIsObjectValid(shop)?"ready":"native store unavailable or ambiguous";
    if(GetLocalString(npc,"rw_dialog_mode")=="original")status="disabled";
    json items=JsonArray();int count=0;object item=OBJECT_INVALID;
    if(status=="ready")item=GetFirstItemInInventory(shop);
    while(GetIsObjectValid(item) && count<100)
    {
        json row=JsonObject();row=JsonObjectSet(row,"name",JsonString(GetName(item)));
        row=JsonObjectSet(row,"quantity",JsonInt(GetItemStackSize(item)));
        row=JsonObjectSet(row,"infinite",JsonInt(GetInfiniteFlag(item)));
        row=JsonObjectSet(row,"resref",JsonString(GetResRef(item)));
        items=JsonArrayInsert(items,row);count++;item=GetNextItemInInventory(shop);
    }
    // Native barter, markups and OnOpenStore rules determine actual prices.
    v=JsonObjectSet(v,"truncated",JsonInt(GetIsObjectValid(item)));
    v=JsonObjectSet(v,"status",JsonString(status));return JsonObjectSet(v,"items",items);
}

int RWNativeShopCustomer(object npc,object pc)
{
    return GetIsPC(pc) && !GetIsDM(pc) && !GetIsDMPossessed(pc) && !GetIsDead(pc) && !GetIsInCombat(pc)
        && GetLocalString(npc,"rw_mode")=="auto" && !GetIsDMPossessed(npc) && !GetIsDead(npc) && !GetIsInCombat(npc)
        && !GetIsEnemy(pc,npc) && RWCurrentTalk(pc)==npc && RWCanHear(pc,npc,6.0)
        && GetLocalString(npc,"rw_import_revision")!="" && GetIsObjectValid(RWNativeStore(npc));
}

void RWNativeShopFinish(object npc,object pc,object store,int epoch,int ticket,string session,string revision)
{
    if(!RWNativeShopCustomer(npc,pc) || RWNativeStore(npc)!=store || GetLocalInt(npc,"rw_epoch")!=epoch
        || GetLocalInt(pc,"rw_shop_open_ticket")!=ticket || GetLocalString(GetModule(),"rw_session")!=session
        || GetLocalString(npc,"rw_import_revision")!=revision)return;
    // Administrator-installed world adapter. The player/model cannot select a
    // script. All normal live-customer, revision and unique-store checks above
    // still apply; the adapter owns custom restocking/appraisal rules.
    string hook=GetLocalString(GetModule(),"rw_native_shop_hook");
    if(hook!="")
    {
        object m=GetModule();
        SetLocalObject(m,"rw_native_customer",pc);
        SetLocalObject(m,"rw_native_merchant",npc);
        SetLocalObject(m,"rw_native_store_object",store);
        ExecuteScript(hook,m);
        DeleteLocalObject(m,"rw_native_customer");
        DeleteLocalObject(m,"rw_native_merchant");
        DeleteLocalObject(m,"rw_native_store_object");
    }
    else OpenStore(store,pc,GetLocalInt(npc,"rw_native_buy"),GetLocalInt(npc,"rw_native_sell"));
}

int RWNativeShopOpen(object npc,object pc,string revision)
{
    if(!RWNativeShopCustomer(npc,pc) || revision!=GetLocalString(npc,"rw_import_revision"))return FALSE;
    SetLocalInt(npc,"rw_slot_trade_until",GetLocalInt(GetModule(),"rw_tick")+3);
    NWNX_Player_CloseStore(pc);
    int ticket=GetLocalInt(pc,"rw_shop_open_ticket")+1;SetLocalInt(pc,"rw_shop_open_ticket",ticket);
    DelayCommand(0.5,RWNativeShopFinish(npc,pc,RWNativeStore(npc),GetLocalInt(npc,"rw_epoch"),ticket,GetLocalString(GetModule(),"rw_session"),revision));
    return TRUE;
}
