// Disposable engine fixture for the shared scheduler, independent of any PW content.
#include "rw_slots"
void Check(int ok,string label){WriteTimestampedLogEntry("RW_SLOT_TEST "+(ok?"PASS ":"FAIL ")+label);}
object Resident(string id,object area)
{
    object npc=CreateObject(OBJECT_TYPE_CREATURE,"rw_base",Location(area,Vector(10.0,10.0,0.0),0.0));
    SetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT,"");
    SetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_DIALOGUE,"nw_c2_default4");
    SetLocalString(npc,"rw_import_profile",id);SetLocalString(npc,"rw_dialog_mode","both");return npc;
}
void ClearSlots()
{
    int i;for(i=0;i<32;i++){object npc=GetLocalObject(GetModule(),"rw_slot_"+IntToString(i));if(GetIsObjectValid(npc))ExecuteScript("rw_unbind",npc);}
}
void main()
{
    object m=GetModule(),area=GetFirstArea();SetLocalInt(m,"rw_tick",1000);SetLocalString(m,"rw_session","slot-fixture");
    Check(RWSlotUsed()==0 && RWSlotSetting("reserved",4)==4,"default 32-slot pool with four reserved");
    object first=Resident("slot_first",area);Check(RWSlotBind(first,TRUE),"background resident acquires slot");
    string instance=GetLocalString(first,"rw_import_instance");
    int i;for(i=0;i<3;i++)Check(RWSlotBind(Resident("slot_bg"+IntToString(i),area),TRUE),"background within area quota");
    Check(!RWSlotBind(Resident("slot_over",area),TRUE),"area background cap enforced");
    for(i=0;i<28;i++)Check(RWSlotBind(Resident("slot_direct"+IntToString(i),area)),"direct interactions fill available pool");
    Check(RWSlotUsed()==32 && !RWHasSlot(),"pool never exceeds 32");
    object request=Resident("slot_request",area);
    Check(RWSlotReachable(first,request,10.0),"dormant resident is reachable before binding");
    Check(!RWCanHear(first,request,10.0),"active hearing still requires a bound NPC");
    Check(RWSlotBind(request),"direct request immediately preempts idle background");
    Check(RWSlotUsed()==32 && GetLocalString(first,"rw_id")=="","background slot reused without destroying resident");
    Check(GetLocalString(first,"rw_import_instance")==instance && GetEventScript(first,EVENT_SCRIPT_CREATURE_ON_DIALOGUE)=="nw_c2_default4","identity and original dialogue preserved");
    for(i=0;i<32;i++)SetLocalString(GetLocalObject(m,"rw_slot_"+IntToString(i)),"rw_mode","dm");
    Check(!RWSlotBind(first),"all protected slots reject preemption");
    Check(RWSlotUsed()==32,"failed request does not exceed capacity");
    Check(!RWSlotEnqueue(first,request),"non-player cannot join conversation queue");
    ClearSlots();Check(RWSlotUsed()==0,"actual occupancy ignores high-water count");
    Check(RWSlotBind(first),"retired resident rebinds");
    Check(GetLocalString(first,"rw_id")==instance,"same identity restored");
    SetLocalInt(first,"rw_import_last",0);SetLocalString(first,"rw_action_status","running");RWSlotRetire();
    Check(GetLocalString(first,"rw_id")!="","running action protects slot");
    DeleteLocalString(first,"rw_action_status");SetLocalInt(first,"rw_slot_hold_until",1006);RWSlotRetire();
    Check(GetLocalString(first,"rw_id")!="","in-flight reply protects slot");
    SetLocalInt(m,"rw_tick",1007);SetLocalInt(first,"rw_slot_trade_until",1010);RWSlotRetire();
    Check(GetLocalString(first,"rw_id")!="","opening trade protects slot");
    SetLocalInt(first,"rw_slot_manual",TRUE);SetLocalInt(m,"rw_tick",1020);RWSlotRetire();
    Check(GetLocalString(first,"rw_id")!="","manual binding protects converted NPC");
    DeleteLocalInt(first,"rw_slot_manual");RWSlotRetire();Check(GetLocalString(first,"rw_id")=="","expired holds release idle empty-area resident");
    json cmd=JsonObject();cmd=JsonObjectSet(cmd,"world",JsonString(RWWorld()));cmd=JsonObjectSet(cmd,"session",JsonString("slot-fixture"));
    cmd=JsonObjectSet(cmd,"expires",JsonInt(1025));cmd=JsonObjectSet(cmd,"revision",JsonString("123456789012345678901234"));cmd=JsonObjectSet(cmd,"holds",JsonArray());
    json policy=JsonParse("{\"reserved\":8,\"background_per_area\":3,\"idle_seconds\":20,\"rotation_seconds\":45,\"wait_seconds\":10,\"background_enabled\":1}");
    cmd=JsonObjectSet(cmd,"settings",policy);Check(RWSlotPolicy(cmd),"valid shared policy applied");
    Check(RWSlotSetting("reserved",4)==8,"dashboard reserve reaches game");
    json bad=JsonObjectSet(cmd,"settings",JsonObjectSet(policy,"reserved",JsonInt(0)));
    Check(!RWSlotPolicy(bad) && RWSlotSetting("reserved",4)==8,"invalid policy rejected atomically");
    Check(!RWSlotPolicy(JsonObjectSet(cmd,"world",JsonString("other"))),"wrong world rejected");
    Check(!RWSlotPolicy(JsonObjectSet(cmd,"session",JsonString("old"))),"stale session rejected");
    Check(!RWSlotPolicy(JsonObjectSet(cmd,"expires",JsonInt(1019))),"expired policy rejected");
    SetLocalInt(m,"rw_tick",1060);
    Check(RWSlotBind(first,TRUE),"background rebind after cooldown");SetLocalInt(first,"rw_slot_since",900);
    RWSlotRetire();Check(GetLocalString(first,"rw_id")=="","background lease rotates");
    Check(!RWSlotBind(first,TRUE),"cooldown prevents background churn");
    Check(RWSlotBind(first),"player request bypasses background cooldown");
    RWSlotReport();ClearSlots();WriteTimestampedLogEntry("RW_SLOT_TEST FINISHED");
}
