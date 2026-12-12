// Imported PW characters retain their native handlers, factions and quest scripts.
#include "rw_inc"

int RWImportBound(object npc)
{
    if(GetLocalString(npc,"rw_import_profile")=="" || GetIsPC(npc) || GetIsDMPossessed(npc)) return FALSE;
    if(GetLocalString(npc,"rw_id")!="") return TRUE;
    string scope=GetLocalString(npc,"rw_import_scope");
    if(scope!="" && FindSubString(scope,","+GetResRef(GetArea(npc))+",")==-1 && !GetIsPC(GetMaster(npc)))return FALSE;
    // Reuse an idle imported slot only. Administrator-bound NPCs are untouched.
    if(!RWHasSlot())
    {
        object m=GetModule(); int i;
        for(i=0;i<GetLocalInt(m,"rw_count");i++)
        {
            object old=GetLocalObject(m,"rw_slot_"+IntToString(i));
            if(!GetIsObjectValid(old) || GetLocalString(old,"rw_import_profile")==""
                || GetIsDMPossessed(old) || IsInConversation(old) || GetIsInCombat(old)
                || GetIsPC(GetMaster(old)) || RWHasConversation(old)
                || GetLocalString(old,"rw_mode")=="dm"
                || GetLocalString(old,"rw_action_status")=="running"
                || GetLocalString(old,"rw_action_status")=="waiting for player"
                || GetLocalInt(m,"rw_tick")-GetLocalInt(old,"rw_import_last")<180) continue;
            int active=FALSE; object pc=GetFirstPC();
            while(GetIsObjectValid(pc))
            {
                if(GetLocalObject(pc,"rw_talk_target")==old && GetLocalInt(pc,"rw_talk_until")>GetLocalInt(m,"rw_tick")) active=TRUE;
                pc=GetNextPC();
            }
            if(!active){ExecuteScript("rw_unbind",old);break;}
        }
    }
    string id=GetLocalString(npc,"rw_import_instance");
    if(id=="")
    {
        id=GetLocalString(npc,"rw_import_profile");
        if(GetLocalInt(npc,"rw_import_template")) id+="_"+IntToString(Random(2000000000));
        SetLocalString(npc,"rw_import_instance",id);
    }
    SetLocalInt(npc,"rw_import_last",GetLocalInt(GetModule(),"rw_tick"));
    RWBind(npc,id,OBJECT_INVALID);
    if(GetLocalString(npc,"rw_id")=="")return FALSE;
    RWMode(npc,"auto");
    return TRUE;
}

int RWImportCanChat(object npc)
{
    return GetLocalString(npc,"rw_import_profile")!=""
        && GetLocalString(npc,"rw_id")!=""
        && GetLocalString(npc,"rw_dialog_mode")!="original"
        && GetLocalString(npc,"rw_mode")=="auto"
        && !GetIsDead(npc) && !GetIsDMPossessed(npc);
}

// Only explicitly enabled Village Life areas are enrolled without a click.
// Four residents per pass, 32 nearby candidates, and four slots reserved for
// direct player conversations. Idle imported bindings in empty areas can retire.
// Only the bounded slot list is checked, never the world's creature population.
int RWImportUsedSlots()
{
    object m=GetModule();int i,used=0;
    for(i=0;i<GetLocalInt(m,"rw_count");i++)
        if(GetIsObjectValid(GetLocalObject(m,"rw_slot_"+IntToString(i))))used++;
    return used;
}
void RWImportRetireDistant()
{
    object m=GetModule();int tick=GetLocalInt(m,"rw_tick"),i;
    for(i=0;i<GetLocalInt(m,"rw_count");i++)
    {
        object npc=GetLocalObject(m,"rw_slot_"+IntToString(i));
        if(!GetIsObjectValid(npc) || GetLocalString(npc,"rw_import_profile")==""
            || GetIsPC(GetMaster(npc)) || GetIsDMPossessed(npc) || GetIsInCombat(npc)
            || IsInConversation(npc) || RWHasConversation(npc) || GetLocalString(npc,"rw_mode")=="dm"
            || GetLocalString(npc,"rw_action_status")=="running" || GetLocalString(npc,"rw_action_status")=="waiting for player"
            || tick-GetLocalInt(npc,"rw_import_last")<30)continue;
        int occupied=FALSE;object pc=GetFirstPC();
        while(GetIsObjectValid(pc))
        {if(GetArea(pc)==GetArea(npc))occupied=TRUE;pc=GetNextPC();}
        if(!occupied)ExecuteScript("rw_unbind",npc);
    }
}
void RWImportNearby()
{
    object m=GetModule();int tick=GetLocalInt(m,"rw_tick");
    if(tick%10)return;
    RWImportRetireDistant();
    if(RWImportUsedSlots()>=28)return;
    json areas=JsonParse(GetLocalString(m,"rw_import_activity_areas"));
    if(JsonGetType(areas)!=JSON_TYPE_ARRAY || !JsonGetLength(areas))return;
    int added=0,players=0;object pc=GetFirstPC();
    while(GetIsObjectValid(pc) && players<32 && added<4)
    {
        players++;int enabled=FALSE,i;
        for(i=0;i<JsonGetLength(areas);i++)
            if(JsonGetString(JsonArrayGet(areas,i))==GetResRef(GetArea(pc)))enabled=TRUE;
        if(enabled && !GetIsDM(pc) && !GetIsDead(pc))
        for(i=1;i<=32 && added<4 && RWImportUsedSlots()<28;i++)
        {
            object npc=GetNearestObject(OBJECT_TYPE_CREATURE,pc,i);
            if(!GetIsObjectValid(npc) || GetDistanceBetween(pc,npc)>20.0)break;
            if(GetLocalString(npc,"rw_import_profile")!="" && GetLocalString(npc,"rw_id")==""
                && GetLocalString(npc,"rw_dialog_mode")!="original" && !GetIsPC(npc)
                && !GetIsDMPossessed(npc) && !GetIsDead(npc) && !GetIsInCombat(npc)
                && !IsInConversation(npc) && LineOfSightObject(pc,npc) && RWAreaCreatureVisible(pc,npc))
                if(RWImportBound(npc))added++;
        }
        pc=GetNextPC();
    }
}

void RWImportStartAI(object pc, object npc)
{
    if(GetIsPC(pc) && RWImportCanChat(npc) && RWCanHear(pc,npc,RWSelectionRange()) && RWBeginTalk(pc,npc))
        SendMessageToPC(pc,"Role Weaver: speaking to "+GetName(npc)+". Close this dialogue and use Talk; /rw end finishes the conversation.");
    else if(GetIsPC(pc)) SendMessageToPC(pc,"Role Weaver: AI conversation is unavailable. Native dialogue remains available.");
}

void RWImportConversation(string original, string conversation)
{
    object npc=OBJECT_SELF; object pc=GetLastSpeaker();
    if(GetLocalString(npc,"rw_import_handler")!="") original=GetLocalString(npc,"rw_import_handler");
    // OnConversation also receives listen-pattern events from native combat AI.
    // Never bind NPC-to-NPC chatter or consume those world-owned events.
    if(!GetIsPC(pc) || GetListenPatternNumber()!=-1)
    {if(original!="" && original!="rw_talk")ExecuteScript(original,npc);return;}
    RWImportBound(npc);
    SetLocalInt(npc,"rw_import_last",GetLocalInt(GetModule(),"rw_tick"));
    if(GetLocalString(npc,"rw_dialog_mode")=="ai" && GetLocalInt(npc,"rw_import_ai_safe") && RWImportCanChat(npc))
    {RWImportStartAI(pc,npc);return;}
    // The original handler runs in the original event context, once. Never run
    // a dialogue action or quest condition merely to discover what it does.
    RWEndTalk(pc);
    if(original!="" && original!="rw_talk") ExecuteScript(original,npc);
    else if(conversation!="" && GetIsPC(pc)) AssignCommand(npc,ActionStartConversation(pc,conversation));
    else RWImportStartAI(pc,npc);
    // A converted resident with no authored dialogue still supports click-to-AI.
    if(conversation=="" && original!="" && !IsInConversation(npc)
        && !GetIsInCombat(npc) && !GetIsInCombat(pc) && !GetIsEnemy(pc,npc))
        RWImportStartAI(pc,npc);
}

void RWImportRemember(object pc, object npc, string node, string speaker, string text)
{
    if(!GetIsPC(pc) || GetIsDM(pc) || !RWImportBound(npc))return;
    object m=GetModule();
    SetLocalInt(npc,"rw_import_last",GetLocalInt(m,"rw_tick"));
    int sequence=GetLocalInt(m,"rw_sequence")+1;
    SetLocalInt(m,"rw_sequence",sequence);
    json message=RWBase("native_dialogue",npc);
    message=JsonObjectSet(message,"event_id",JsonString(GetLocalString(m,"rw_session")+":"+IntToString(sequence)));
    message=JsonObjectSet(message,"player",JsonString(GetPCPublicCDKey(pc)+":"+GetName(pc)));
    message=JsonObjectSet(message,"node",JsonString(node));
    message=JsonObjectSet(message,"speaker",JsonString(speaker));
    message=JsonObjectSet(message,"text",JsonString(text));
    RWEmit(message);
}
