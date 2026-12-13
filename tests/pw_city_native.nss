// Disposable engine fixture. No player impersonation or access to player records.
#include "rw_tfn_place"
void Check(int ok,string label){WriteTimestampedLogEntry("RW_CITY_TEST "+(ok?"PASS ":"FAIL ")+label);}
void main()
{
    object m=GetModule(),area=GetObjectByTag("acad_lobby");
    SetLocalInt(m,"rw_tick",1000);SetLocalString(m,"rw_session","city-fixture");
    location loc=Location(area,Vector(21.9,17.3,0.0),0.0);
    object npc=CreateObject(OBJECT_TYPE_CREATURE,"rw_base",loc);
    SetName(npc,"City audit resident");SetTag(npc,"city_audit_resident");
    SetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT,"");
    SetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_DIALOGUE,"nw_c2_default4");
    SetLocalString(area,"rw_tfn_build","fixture-build");SetLocalString(area,"rw_tfn_scope",",acad_lobby,");
    string key="rw_tfn_"+GetResRef(npc)+"|"+GetTag(npc)+"|"+GetName(npc);
    SetLocalString(area,key,"{\"id\":\"mi_12345678\",\"dialog\":\"\",\"safe\":1,\"social\":1}");
    RWTFNPrepare(npc,area);
    Check(GetLocalString(npc,"rw_import_profile")=="mi_12345678","reviewed database resident receives correct profile");
    Check(GetLocalString(npc,"rw_import_handler")=="nw_c2_default4","native conversation handler retained");
    Check(GetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_DIALOGUE)=="rw_tfn_talk","AI forwarding handler installed");
    SetLocalString(npc,"rw_dialog_mode","original");RWTFNPrepare(npc,area);
    Check(GetLocalString(npc,"rw_dialog_mode")=="original","repeat repair preserves conversation mode");
    object unknown=CreateObject(OBJECT_TYPE_CREATURE,"rw_base",loc);
    SetEventScript(unknown,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT,"");
    RWTFNPrepare(unknown,area);
    Check(GetLocalString(unknown,"rw_import_profile")=="","unreviewed creature is untouched");
    RWBind(npc,"city_test",OBJECT_INVALID);SetLocalInt(npc,"rw_import_last",0);
    Check(RWImportUsedSlots()==1,"one active imported slot counted");
    SetLocalString(npc,"rw_mode","dm");RWImportRetireDistant();
    Check(GetLocalString(npc,"rw_id")=="city_test","DM controlled NPC retains slot");
    SetLocalString(npc,"rw_mode","auto");SetLocalString(npc,"rw_action_status","running");
    RWImportRetireDistant();Check(GetLocalString(npc,"rw_id")=="city_test","running action retains slot");
    DeleteLocalString(npc,"rw_action_status");RWImportRetireDistant();
    Check(GetLocalString(npc,"rw_id")=="" && RWImportUsedSlots()==0,"idle resident in empty area releases slot");
    Check(GetLocalString(npc,"rw_import_profile")=="mi_12345678","retirement preserves conversion metadata");
    Check(RWImportBound(npc),"retired resident can bind again");
    ExecuteScript("rw_unbind",npc);RWBind(unknown,"manual_test",OBJECT_INVALID);
    RWImportRetireDistant();Check(GetLocalString(unknown,"rw_id")=="manual_test","manual DM binding is never evicted");
    ExecuteScript("rw_unbind",unknown);
    SetLocalInt(m,"rw_tfn_social",TRUE);
    SetLocalInt(npc,"random_spawn",TRUE);RWTFNPrepare(npc,area);
    Check(GetLocalString(npc,"rw_import_profile")=="","random spawn loses old conversion metadata");
    Check(GetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_DIALOGUE)=="nw_c2_default4","excluded creature native dialogue handler restored");
    Check(GetIsObjectValid(npc),"excluded creature remains alive and present");
    DeleteLocalInt(npc,"random_spawn");RWTFNPrepare(npc,area);
    Check(GetLocalInt(npc,"rw_import_social"),"eligible resident receives social selection policy");
    SetLocalInt(m,"rw_tfna_mi_12345678",TRUE);DeleteLocalString(area,key);
    RWTFNPrepare(npc,area);
    Check(GetLocalString(npc,"rw_import_profile")=="mi_12345678","approved travelling companion keeps its profile without a local placement mapping");
    DeleteLocalInt(m,"rw_tfna_mi_12345678");RWTFNPrepare(npc,area);
    Check(GetLocalString(npc,"rw_import_profile")=="","previously converted excluded resident returns to native control");
    SetLocalString(unknown,"rw_import_profile","mi_99999999");SetLocalInt(unknown,"rw_import_social",TRUE);
    SetLocalInt(unknown,"random_spawn",TRUE);
    Check(!RWSlotBind(unknown,FALSE),"random combat spawn cannot occupy an AI slot");
    // Generated city table and native store checks are appended by the local audit builder.
    ExecuteScript("rw_ci_tables",m);
    WriteTimestampedLogEntry("RW_CITY_TEST FINISHED");
}
