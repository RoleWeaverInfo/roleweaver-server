// Imported PW characters retain native handlers, factions and quest scripts.
#include "rw_slots"

int RWImportBound(object npc){return RWSlotBind(npc);}

int RWImportCanChat(object npc)
{
    return GetLocalString(npc,"rw_import_profile")!=""
        && !(GetLocalInt(npc,"rw_import_social") && (GetLocalInt(npc,"random_spawn") || (GetIsPC(GetPCSpeaker()) && GetIsEnemy(GetPCSpeaker(),npc))))
        && GetLocalString(npc,"rw_dialog_mode")!="original"
        && (GetLocalString(npc,"rw_id")=="" || GetLocalString(npc,"rw_mode")=="auto")
        && !GetIsDead(npc) && !GetIsDMPossessed(npc);
}

// Compatibility entry points shared by all converted modules.
int RWImportUsedSlots(){return RWSlotUsed();}
void RWImportRetireDistant(){RWSlotRetire();}
void RWImportNearby(){RWSlotNearby();}

void RWImportStartAI(object pc, object npc)
{
    if(GetLocalInt(npc,"rw_import_social") && (GetLocalInt(npc,"random_spawn") || GetIsEnemy(pc,npc)))return;
    if(GetIsPC(pc) && RWImportCanChat(npc) && !RWImportBound(npc))
    {RWSlotEnqueue(pc,npc);return;}
    RWSlotCancel(pc);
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
    if(GetLocalInt(npc,"rw_import_social") && (GetLocalInt(npc,"random_spawn") || GetIsEnemy(pc,npc)))
    {if(original!="" && original!="rw_talk")ExecuteScript(original,npc);
     else if(conversation!="")AssignCommand(npc,ActionStartConversation(pc,conversation));return;}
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
    if(GetLocalInt(npc,"rw_import_social") && (GetLocalInt(npc,"random_spawn") || GetIsEnemy(pc,npc)))return;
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
