// Restore metadata on nearby database-spawned creatures. No native AI is replaced.
#include "rw_import"
void RWTFNPrepare(object npc,object area)
{
    if(GetIsPC(npc) || GetIsDMPossessed(npc) || GetLocalString(npc,"rw_import_profile")!="")return;
    string key="rw_tfn_"+GetResRef(npc)+"|"+GetTag(npc)+"|"+GetName(npc);
    json value=JsonParse(GetLocalString(area,key));string id=RWS(value,"id");
    if(id=="")return;
    SetLocalString(npc,"rw_import_profile",id);SetLocalInt(npc,"rw_import_template",TRUE);
    SetLocalString(npc,"rw_import_build",GetLocalString(area,"rw_tfn_build"));
    SetLocalString(npc,"rw_import_scope",GetLocalString(area,"rw_tfn_scope"));
    SetLocalString(npc,"rw_import_dialog",RWS(value,"dialog"));
    SetLocalInt(npc,"rw_import_ai_safe",RWI(value,"safe"));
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
