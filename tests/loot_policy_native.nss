// Run as the load script in a disposable copy of the Crownbridge demo.
// No player, NWNX plugin, database or external world adapter is needed.
#include "rw_locks"

void RWTestLoot(int passed,string label)
{
    WriteTimestampedLogEntry("RW_LOOT_TEST "+(passed?"PASS ":"FAIL ")+label);
}

void RWTestPolicy(string extra)
{
    RWCPIConfig(JsonParse("{\"inventory\":{\"enabled\":1,\"field_orders\":1,\"radius\":20,\"max_value\":10000,"+extra+"}}"));
}

void main()
{
    object box=GetObjectByTag("rq_testchest");
    RWTestLoot(GetIsObjectValid(box),"demo chest present");
    SetPlotFlag(box,FALSE);
    SetEventScript(box,EVENT_SCRIPT_PLACEABLE_ON_OPEN,"");
    SetEventScript(box,EVENT_SCRIPT_PLACEABLE_ON_USED,"");
    SetEventScript(box,EVENT_SCRIPT_PLACEABLE_ON_INVENTORYDISTURBED,"");
    RWTestPolicy("\"containers\":[]");
    RWTestLoot(GetLocalInt(GetModule(),"rw_cpi_enabled") && RWFieldPlain(box) && RWCPITagAllowed(box),"ordinary chest / earlier service");
    RWTestPolicy("\"containers\":[],\"container_access\":\"tagged\"");
    RWTestLoot(!RWCPITagAllowed(box),"empty tag list");
    RWTestPolicy("\"containers\":[\"rq_testchest\"],\"container_access\":\"tagged\"");
    RWTestLoot(RWCPITagAllowed(box),"approved tag");
    SetLocalInt(box,"rw_no_companion",TRUE);
    RWTestLoot(!RWCPITagAllowed(box),"object opt-out");
    DeleteLocalInt(box,"rw_no_companion");
    SetPlotFlag(box,TRUE);
    RWTestLoot(!RWFieldPlain(box),"tag cannot expose plot inventory");
    SetPlotFlag(box,FALSE);
    SetEventScript(box,EVENT_SCRIPT_PLACEABLE_ON_INVENTORYDISTURBED,"rq_setup");
    RWTestLoot(!RWFieldPlain(box) && !RWFieldPersonal(box),"inventory script protected");
    SetEventScript(box,EVENT_SCRIPT_PLACEABLE_ON_INVENTORYDISTURBED,"");
    SetEventScript(box,EVENT_SCRIPT_PLACEABLE_ON_USED,"rq_setup");
    RWTestLoot(!RWFieldPlain(box) && !RWFieldPersonal(box),"no implicit script approval");
    RWTestPolicy("\"containers\":[],\"personal_loot_handlers\":[\"rq_setup\"]");
    RWTestLoot(RWFieldPersonal(box) && !RWFieldPlain(box),"approved personal use");
    SetEventScript(box,EVENT_SCRIPT_PLACEABLE_ON_OPEN,"rq_enter");
    RWTestLoot(!RWFieldPersonal(box),"mixed handlers denied");
    RWTestPolicy("\"containers\":[],\"personal_loot_handlers\":[\"rq_setup\",\"rq_enter\"]");
    RWTestLoot(RWFieldPersonal(box),"both handlers approved");
    RWTestPolicy("\"containers\":[],\"personal_loot_handlers\":[\"rq_setup\",\"rq_enter\"],\"container_access\":\"off\"");
    RWTestLoot(!RWCPITagAllowed(box),"off overrides approvals");
    RWTestPolicy("\"containers\":[]");
    RWTestLoot(!RWFieldPersonal(box),"revoked on sync");
    SetLocalInt(GetModule(),"rw_party_use_rq_setup",TRUE);
    SetEventScript(box,EVENT_SCRIPT_PLACEABLE_ON_OPEN,"");
    RWTestLoot(RWFieldPersonal(box),"existing module opt-in");
    RWTestPolicy("\"containers\":[],\"personal_loot_handlers\":[\"*\"]");
    RWTestLoot(!GetLocalInt(GetModule(),"rw_cpi_enabled"),"bad configuration disables inventory");
    WriteTimestampedLogEntry("RW_LOOT_TEST FINISHED");
}
