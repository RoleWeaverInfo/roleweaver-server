// Per-message player-visible quest context and native party inventory access.
#include "rw_inc"
int RWPartyInventoryAllowed(object pc,object npc)
{
    return GetLocalInt(GetModule(),"rw_cp_enabled") && GetIsPC(pc) && !GetIsDM(pc)
        && !GetIsDMPossessed(pc) && !GetIsDead(pc) && !GetIsInCombat(pc)
        && GetIsObjectValid(npc) && GetMaster(npc)==pc
        && GetAssociateType(npc)==ASSOCIATE_TYPE_HENCHMAN
        && !GetIsDead(npc) && !GetIsInCombat(npc) && !GetIsDMPossessed(npc)
        && GetArea(pc)==GetArea(npc) && GetDistanceBetween(pc,npc)<=5.0
        && LineOfSightObject(pc,npc) && !GetLocalInt(npc,"rw_party_inventory_disabled");
}
json RWStoryContext(object pc,object npc,string turn)
{
    object m=GetModule();json value=JsonObject();string hook=GetLocalString(m,"rw_story_context_hook");
    if(hook!="")
    {
        SetLocalObject(m,"rw_story_pc",pc);SetLocalObject(m,"rw_story_npc",npc);
        SetLocalString(m,"rw_story_event",turn);DeleteLocalString(m,"rw_story_context");
        ExecuteScript(hook,m);string context=GetLocalString(m,"rw_story_context");
        if(context!="" && GetStringLength(context)<=15000)value=JsonParse(context);
        DeleteLocalString(m,"rw_story_context");DeleteLocalObject(m,"rw_story_pc");
        DeleteLocalObject(m,"rw_story_npc");DeleteLocalString(m,"rw_story_event");
    }
    if(JsonGetType(value)!=JSON_TYPE_OBJECT)value=JsonObject();
    if(RWPartyInventoryAllowed(pc,npc))
    {
        json actions=JsonObjectGet(value,"actions");if(JsonGetType(actions)!=JSON_TYPE_ARRAY)actions=JsonArray();
        json choice=JsonObject();choice=JsonObjectSet(choice,"id",JsonString("story:rw_party_inventory"));
        choice=JsonObjectSet(choice,"description",JsonString("Let your owner view your actual inventory and equipment when asked to see, trade or change your belongings. Open the native inventory; do not claim an item was transferred or equipped."));
        value=JsonObjectSet(value,"actions",JsonArrayInsert(actions,choice));
        value=JsonObjectSet(value,"protocol",JsonInt(1));value=JsonObjectSet(value,"token",JsonString(turn));
    }
    return value;
}
int RWPartyInventoryReply(object npc,object pc,json cmd)
{
    if(!RWPartyInventoryAllowed(pc,npc) || IsInConversation(pc)
        || RWS(cmd,"story_token")!=GetLocalString(npc,"rw_enc_chat_event")
        || GetLocalObject(npc,"rw_enc_chat_pc")!=pc)return FALSE;
    OpenInventory(npc,pc);return TRUE;
}

// Party journals are fetched only for a scheduled exchange, never on a heartbeat.
int RWPartyBanterAllowed(object npc,object peer,string ownerToken)
{
    object pc=GetMaster(npc);
    return GetIsObjectValid(peer) && peer!=npc && GetIsPC(pc) && !GetIsDM(pc)
        && !GetIsDead(pc) && !GetIsInCombat(pc) && !IsInConversation(pc)
        && GetMaster(peer)==pc && GetObjectUUID(pc)==ownerToken
        && GetArea(npc)==GetArea(peer) && GetArea(pc)==GetArea(npc)
        && GetDistanceBetween(npc,peer)<=6.0 && GetDistanceBetween(pc,npc)<=15.0
        && LineOfSightObject(npc,peer) && RWAreaCreatureVisible(npc,peer) && RWAreaCreatureVisible(peer,npc)
        && !GetIsDead(npc) && !GetIsDead(peer) && !GetIsInCombat(npc) && !GetIsInCombat(peer)
        && !GetIsDMPossessed(npc) && !GetIsDMPossessed(peer)
        && !RWHasConversation(npc) && !RWHasConversation(peer)
        && GetLocalString(npc,"rw_mode")=="auto" && GetLocalString(peer,"rw_mode")=="auto"
        && GetLocalString(npc,"rw_dialog_mode")!="original" && GetLocalString(peer,"rw_dialog_mode")!="original";
}
string RWPartyQuestStamp(json value)
{
    json quests=JsonObjectGet(value,"quests");
    return JsonGetType(quests)==JSON_TYPE_ARRAY?JsonDump(quests):"[]";
}
void RWPartyBanterPrepare(object npc,json cmd)
{
    object peer=RWFind(RWS(cmd,"peer"));json reply=cmd;int ok=FALSE;
    if(RWS(cmd,"world")==RWWorld() && GetLocalInt(peer,"rw_epoch")==RWI(cmd,"peer_epoch")
        && RWPartyBanterAllowed(npc,peer,RWS(cmd,"party_owner")))
    {
        json value=RWStoryContext(GetMaster(npc),npc,RWS(cmd,"checkin_id"));
        string stamp=RWPartyQuestStamp(value),id=RWS(cmd,"checkin_id");
        SetLocalString(npc,"rw_party_checkin",id);SetLocalString(peer,"rw_party_checkin",id);
        SetLocalString(npc,"rw_party_quests",stamp);SetLocalString(peer,"rw_party_quests",stamp);
        reply=JsonObjectSet(reply,"party_story",value);ok=TRUE;
        RWState(npc);RWState(peer);
    }
    reply=JsonObjectSet(reply,"kind",JsonString("ack"));
    reply=JsonObjectSet(reply,"ok",JsonInt(ok));RWEmit(reply);
}
int RWPartyBanterCurrent(object npc,object peer,json cmd)
{
    if(!RWPartyBanterAllowed(npc,peer,RWS(cmd,"party_owner"))
        || GetLocalString(npc,"rw_party_checkin")!=RWS(cmd,"checkin_id")
        || GetLocalString(peer,"rw_party_checkin")!=RWS(cmd,"checkin_id"))return FALSE;
    // Quest progression during generation invalidates the old line, not the quest.
    json current=RWStoryContext(GetMaster(npc),npc,RWS(cmd,"checkin_id"));
    return RWPartyQuestStamp(current)==GetLocalString(npc,"rw_party_quests");
}
