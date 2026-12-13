// Restore metadata on nearby database-spawned creatures. No native AI is replaced.
#include "rw_import"
void RWTFNPrepare(object npc,object area)
{
    if(GetIsPC(npc) || GetIsDMPossessed(npc))return;
    string prior=GetLocalString(npc,"rw_import_profile");
    int social=GetLocalInt(GetModule(),"rw_tfn_social");
    if(prior!="" && GetLocalInt(GetModule(),"rw_tfna_"+prior) && !(social && GetLocalInt(npc,"random_spawn")))
    {SetLocalInt(npc,"rw_import_social",social);return;}
    string key="rw_tfn_"+GetResRef(npc)+"|"+GetTag(npc)+"|"+GetName(npc);
    json value=JsonParse(GetLocalString(area,key));string id=RWS(value,"id");
    if(id=="" || (social && GetLocalInt(npc,"random_spawn")))
    {
        // Retire metadata restored from an older, broader conversion. Keep the
        // creature, native quest scripts, equipment and service memories intact.
        if(prior!="" && GetLocalString(area,"rw_tfn_build")!="" && GetLocalString(npc,"rw_import_build")==GetLocalString(area,"rw_tfn_build"))
        {
            string original=GetLocalString(npc,"rw_import_handler");
            if(GetLocalString(npc,"rw_id")!="")ExecuteScript("rw_unbind",npc);
            if(original!="rw_talk")SetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_DIALOGUE,original);
            DeleteLocalString(npc,"rw_import_profile");DeleteLocalString(npc,"rw_import_wrapper");
            DeleteLocalString(npc,"rw_import_build");DeleteLocalString(npc,"rw_import_scope");
            DeleteLocalString(npc,"rw_import_handler");DeleteLocalString(npc,"rw_import_dialog");
            DeleteLocalInt(npc,"rw_import_template");DeleteLocalInt(npc,"rw_import_social");
        }
        return;
    }
    if(GetLocalString(npc,"rw_import_profile")!="")
    {SetLocalInt(npc,"rw_import_social",RWI(value,"social"));return;}
    SetLocalString(npc,"rw_import_profile",id);SetLocalInt(npc,"rw_import_template",TRUE);
    SetLocalString(npc,"rw_import_build",GetLocalString(area,"rw_tfn_build"));
    SetLocalString(npc,"rw_import_scope",GetLocalString(area,"rw_tfn_scope"));
    SetLocalString(npc,"rw_import_dialog",RWS(value,"dialog"));
    SetLocalInt(npc,"rw_import_ai_safe",RWI(value,"safe"));
    SetLocalInt(npc,"rw_import_social",RWI(value,"social"));
    SetLocalString(npc,"rw_dialog_mode","both");
    string original=GetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_DIALOGUE);
    if(original=="rw_talk")original=GetLocalString(npc,"rw_old_dialogue");
    SetLocalString(npc,"rw_import_handler",original);
    SetLocalString(npc,"rw_import_wrapper","rw_tfn_talk");
    SetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_DIALOGUE,"rw_tfn_talk");
}
void RWTFNNearby(object area)
{
    int i,players=0;object pc=GetFirstPC();
    while(GetIsObjectValid(pc) && players<32)
    {
        players++;
        if(GetArea(pc)==area && !GetIsDM(pc))
        for(i=1;i<=32;i++)
        {
            object npc=GetNearestObject(OBJECT_TYPE_CREATURE,pc,i);
            if(!GetIsObjectValid(npc) || GetArea(npc)!=area || GetDistanceBetween(pc,npc)>25.0)break;
            RWTFNPrepare(npc,area);
        }
        pc=GetNextPC();
    }
}
