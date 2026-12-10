// Isolated Briarford fixture OnModuleLoad regression. No players or AI calls.
#include "rw_inc"
void Check(int ok,string label)
{
    if(!ok){SetLocalInt(GetModule(),"rw_test_failed",TRUE);WriteTimestampedLogEntry("RW_TEST_FAIL "+label);}
}
void main()
{
    object npc=GetObjectByTag("pwt_oren"),store=GetObjectByTag("pwt_store");
    Check(GetIsObjectValid(npc) && GetObjectType(store)==OBJECT_TYPE_STORE,"native merchant/store fixture exists");
    SetLocalString(npc,"rw_import_profile","mi_test");SetLocalString(npc,"rw_import_revision","111111111111111111111111");
    SetLocalString(npc,"rw_id","mi_test");SetLocalString(npc,"rw_mode","auto");SetLocalString(npc,"rw_dialog_mode","both");
    json config=JsonParse("{\"enabled\":1,\"tag\":\"pwt_store\",\"buy_adjust\":0,\"sell_adjust\":0}");
    Check(RWNativeShopConfigure(npc,config) && RWNativeStore(npc)==store,"native store is reused");
    json snap=RWNativeShopSnapshot(npc);json items=JsonObjectGet(snap,"items");
    Check(RWS(snap,"status")=="ready" && JsonGetLength(items)==4,"snapshot has exactly four original goods");
    int i;int sword=FALSE;for(i=0;i<JsonGetLength(items);i++)
    {
        json row=JsonArrayGet(items,i);
        if(RWS(row,"resref")=="pwt_sword")sword=TRUE;
        Check(RWI(row,"infinite"),"native infinite stock flag retained");
        Check(JsonGetType(JsonObjectGet(row,"price"))==JSON_TYPE_NULL,"no invented native prices");
    }
    Check(sword,"original short sword present");
    Check(!GetIsObjectValid(RWShopEnsure(npc)),"cannot generate replacement shop");
    RWShopDetach(npc);Check(GetIsObjectValid(store) && RWNativeStore(npc)==store,"unbinding never destroys native store");
    Check(!RWStockEdit(npc,JsonObject()),"native stock is not edited by Addon");
    Check(!RWNativeShopOpen(npc,npc,"111111111111111111111111"),"non-player cannot open native store");
    SetLocalString(npc,"rw_dialog_mode","original");
    Check(RWS(RWNativeShopSnapshot(npc),"status")=="disabled","original mode disables AI stock");
    SetLocalString(npc,"rw_dialog_mode","both");
    object duplicate=CreateObject(OBJECT_TYPE_STORE,"pwt_store",GetLocation(npc));
    Check(!GetIsObjectValid(RWNativeStore(npc)),"ambiguous store tag refused");
    SetTag(duplicate,"different_shop");
    Check(RWNativeStore(npc)==store,"unique store restored");
    config=JsonObjectSet(config,"enabled",JsonInt(FALSE));RWNativeShopConfigure(npc,config);
    Check(!GetIsObjectValid(RWNativeStore(npc)),"review toggle disables native store access");
    if(!GetLocalInt(GetModule(),"rw_test_failed"))WriteTimestampedLogEntry("RW_TEST_PASS native imported merchants");
}
