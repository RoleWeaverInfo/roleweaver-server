// Per-message, read-only context. No world scans or SQL writes on a heartbeat.
#include "rw_core"
#include "rw_tfn_qlib"
void main()
{
    object m=GetModule();object pc=GetLocalObject(m,"rw_story_pc");object npc=GetLocalObject(m,"rw_story_npc");
    if(!GetIsPC(pc) || GetIsDM(pc) || GetArea(pc)!=GetArea(npc)
        || (GetLocalString(npc,"rw_import_profile")=="" && GetMaster(npc)!=pc))return;
    json v=JsonObject();v=JsonObjectSet(v,"protocol",JsonInt(1));
    v=JsonObjectSet(v,"token",JsonString(GetLocalString(m,"rw_story_event")));
    v=JsonObjectSet(v,"actions",JsonArray());v=JsonObjectSet(v,"read_only_quests",JsonBool(TRUE));
    object master=GetMaster(npc);
    string relationship="not recruited by this player";
    if(master==pc)relationship="currently recruited by this player; original companion commands remain available";
    else if(GetIsPC(master))relationship="travelling with someone else";
    v=JsonObjectSet(v,"companion_relationship",JsonString(relationship));
    // Never expose another owner's record when speaking to their companion.
    if(master==pc)
    {
        v=JsonObjectSet(v,"quests",RWTFNCompanionQuests(pc));
        v=JsonObjectSet(v,"knowledge_scope",JsonString("Only this player's reached journal entries. The bounded list may be incomplete; missing quests are unknown, not evidence that they do not exist. Do not reveal later stages or treat suggested next steps as completed actions."));
    }
    else if(!GetIsPC(master))v=JsonObjectSet(v,"quests",RWTFNQuests(pc,npc));
    SetLocalString(m,"rw_story_context",JsonDump(v));
}
