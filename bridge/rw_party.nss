// Invitations apply only to Role Weaver spawns. Never replace a PW's own hiring logic.
#include "rw_inc"
#include "nw_inc_nui"

string RWPartyOption(object npc, object pc)
{
    if(!RWPartySpawn(npc) || GetLocalInt(npc,"rw_party_return")
        || GetIsPC(npc) || GetIsDM(npc) || !GetIsPC(pc) || GetIsDM(pc)
        || GetIsDMPossessed(pc) || GetIsPossessedFamiliar(pc) || GetIsDMPossessed(npc)
        || GetLocalString(npc,"rw_mode")!="auto" || GetLocalInt(npc,"rw_combat_active")
        || GetIsDead(pc) || GetIsDead(npc) || GetIsInCombat(pc) || GetIsInCombat(npc)
        || !GetIsObjectValid(GetArea(pc)) || GetArea(npc)!=GetArea(pc)
        || GetDistanceBetween(pc,npc)>5.0 || !LineOfSightObject(pc,npc)
        || IsInConversation(npc) || IsInConversation(pc)
        || GetLocalString(npc,"rw_action_status")=="running"
        || GetLocalString(npc,"rw_action_status")=="waiting for player")return "";

    object master=GetMaster(npc);
    if(GetIsObjectValid(master) || GetAssociateType(npc)!=ASSOCIATE_TYPE_NONE)
    {
        if(master==pc && GetLocalObject(npc,"rw_recruit_owner")==pc
            && GetAssociateType(npc)==ASSOCIATE_TYPE_HENCHMAN)return "dismiss";
        return "taken";
    }
    if(!GetLocalInt(GetModule(),"rw_cp_enabled") || GetIsEnemy(pc,npc) || GetIsEnemy(npc,pc))return "";
    int limit=GetMaxHenchmen();
    if(limit<=0 || GetIsObjectValid(GetHenchman(pc,limit)))return "full";
    return "join";
}

int RWPartyCurrent(object npc, object pc, string turn, string choice)
{
    return GetIsObjectValid(npc) && GetIsObjectValid(pc)
        && (choice=="party:join" || choice=="party:dismiss")
        && turn!="" && turn==GetLocalString(npc,"rw_enc_chat_event")
        && GetLocalObject(npc,"rw_enc_chat_pc")==pc && RWCurrentTalk(pc)==npc
        && "party:"+RWPartyOption(npc,pc)==choice;
}

// One server-owned window per player. No target or choice ever comes from a client bind.
void RWPartyClear(object pc)
{
    int token=GetLocalInt(pc,"rw_party_token");
    DeleteLocalInt(pc,"rw_party_token");
    DeleteLocalInt(pc,"rw_party_confirmed");
    DeleteLocalObject(pc,"rw_party_candidate");
    DeleteLocalString(pc,"rw_party_offer");
    DeleteLocalString(pc,"rw_party_turn");
    DeleteLocalString(pc,"rw_party_action");
    if(token>0 && NuiGetWindowId(pc,token)=="rwpartyconfirm")NuiDestroy(pc,token);
}
void RWPartyTimeout(object pc, string offer, int confirmed)
{
    if(!GetIsObjectValid(pc) || offer!=GetLocalString(pc,"rw_party_offer")
        || confirmed!=GetLocalInt(pc,"rw_party_confirmed"))return;
    RWPartyClear(pc);
    SendMessageToPC(pc,"The party invitation expired. Speak to your companion again.");
}
json RWPartyButton(string id, string label)
{
    return NuiWidth(NuiHeight(NuiId(NuiButton(JsonString(label)),id),34.0),174.0);
}
void RWPartyPrompt(object npc, object pc, json cmd)
{
    string choice=RWS(cmd,"party_action"), turn=RWS(cmd,"party_event"), offer=RWS(cmd,"request");
    if(offer=="" || !RWPartyCurrent(npc,pc,turn,choice))
    {
        SendMessageToPC(pc,"Your party could not change. Stand close and ask again outside combat.");
        return;
    }
    RWPartyClear(pc);
    int join=choice=="party:join";
    string question=(join?"Invite ":"Dismiss ")+GetName(npc)+(join?" to join your party?":" from your party?");
    json col=JsonArray(), row=JsonArray();
    col=JsonArrayInsert(col,NuiWidth(NuiHeight(NuiText(JsonString(question),FALSE,0),62.0),356.0));
    row=JsonArrayInsert(row,RWPartyButton("yes",join?"Recruit":"Dismiss"));
    row=JsonArrayInsert(row,RWPartyButton("cancel","Cancel"));
    col=JsonArrayInsert(col,NuiRow(row));
    int token=NuiCreate(pc,NuiWindow(NuiCol(col),JsonString("Party invitation"),
        NuiRect(-1.0,-1.0,406.0,182.0),JSON_FALSE,JSON_FALSE,JSON_TRUE,JSON_FALSE,JSON_TRUE),
        "rwpartyconfirm","rw_party_evt");
    if(token<=0){SendMessageToPC(pc,"Could not open the party invitation. Please ask again.");return;}
    SetLocalInt(pc,"rw_party_token",token);
    SetLocalObject(pc,"rw_party_candidate",npc);
    SetLocalString(pc,"rw_party_offer",offer);
    SetLocalString(pc,"rw_party_turn",turn);
    SetLocalString(pc,"rw_party_action",choice);
    DelayCommand(30.0,RWPartyTimeout(pc,offer,FALSE));
}

// Stock Role Weaver spawns use the ambient AI heartbeat. Give them NWN's
// associate follow/stand-ground behaviour while hired. Leave custom AI alone.
void RWPartyRelease(object npc)
{
    if(GetLocalInt(npc,"rw_recruit_stock_ai")
        && GetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT)=="nw_ch_ac1")
        SetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT,"nw_c2_default1");
    DeleteLocalInt(npc,"rw_recruit_stock_ai");
    DeleteLocalInt(npc,"rw_party_return");
    DeleteLocalInt(npc,"rw_party_retry");
    DeleteLocalInt(npc,"rw_recruited");
    DeleteLocalObject(npc,"rw_recruit_owner");
}

// Remember the exact owner even if NWN detaches a henchman during death.
// Only inspect the existing bound slots. No area or creature search.
void RWPartyFallen(object pc)
{
    object m=GetModule();
    int i,count=GetLocalInt(m,"rw_count");
    for(i=0;i<count;i++)
    {
        object npc=GetLocalObject(m,"rw_slot_"+IntToString(i));
        if(GetIsObjectValid(npc) && GetLocalInt(npc,"rw_recruited")
            && GetLocalObject(npc,"rw_recruit_owner")==pc && !GetLocalInt(npc,"rw_party_return"))
            SetLocalInt(npc,"rw_party_return",1);
    }
}

// TRUE skips regular activity while this actor is returning. Keep the same
// object, inventory, spell uses and health. Never create a second recruit.
int RWPartyWatch(object npc, int tick)
{
    object owner=GetLocalObject(npc,"rw_recruit_owner"), master=GetMaster(npc);
    int stage=GetLocalInt(npc,"rw_party_return");
    if(GetIsObjectValid(master) && (master!=owner || GetAssociateType(npc)!=ASSOCIATE_TYPE_HENCHMAN))
    {
        RWPartyRelease(npc);
        return FALSE;
    }
    // Fallback for worlds without a death script. Bleeding out is not death.
    if(!stage && GetIsObjectValid(owner) && GetIsPC(owner) && !GetIsDM(owner)
        && GetIsDead(owner) && GetCurrentHitPoints(owner)<=-10)
    {
        stage=1;
        SetLocalInt(npc,"rw_party_return",stage);
    }
    if(!stage)
    {
        if(!GetIsObjectValid(master))RWPartyRelease(npc);
        return FALSE;
    }
    if(GetIsDMPossessed(npc))return TRUE;
    location home=GetLocalLocation(npc,"rw_party_home");
    object area=GetAreaFromLocation(home);
    if(!RWPartySpawn(npc) || RWFind(GetLocalString(npc,"rw_id"))!=npc
        || !GetIsObjectValid(area) || GetIsDead(npc))
    {
        RWPartyRelease(npc);
        return FALSE;
    }
    if(stage==1)
    {
        if(GetIsObjectValid(owner) && GetLocalObject(owner,"rw_talk_target")==npc)RWEndTalk(owner);
        DeleteLocalInt(npc,"rwo_busy");
        DeleteLocalString(npc,"rwo_turn");
        DeleteLocalString(npc,"rw_enc_chat_event");
        DeleteLocalInt(npc,"rw_use_pending");
        RWMode(npc,GetLocalString(npc,"rw_mode"));
    }
    else if(!GetIsObjectValid(master) && GetArea(npc)==area
        && GetDistanceBetweenLocations(GetLocation(npc),home)<2.0)
    {
        RWPartyRelease(npc);
        RWPlacement(npc);
        RWState(npc);
        return TRUE;
    }
    if(tick<GetLocalInt(npc,"rw_party_retry"))return TRUE;
    if(stage>3)
    {
        WriteTimestampedLogEntry("Role Weaver: could not return recruit "+GetLocalString(npc,"rw_id")+" to its home.");
        RWPartyRelease(npc);
        return FALSE;
    }
    SetLocalInt(npc,"rw_party_return",stage+1);
    SetLocalInt(npc,"rw_party_retry",tick+2);
    if(GetIsObjectValid(master))RemoveHenchman(owner,npc);
    if(!GetIsObjectValid(GetMaster(npc)))
    {
        AssignCommand(npc,ClearAllActions(TRUE));
        AssignCommand(npc,JumpToLocation(home));
    }
    return TRUE;
}

// A confirmation is consumed once, and only after the service rechecks the profile.
int RWPartyCommit(object npc, json cmd)
{
    object pc=StringToObject(RWS(cmd,"listener"));
    string choice=RWS(cmd,"party_action"),turn=RWS(cmd,"party_event");
    if(!GetIsObjectValid(pc) || !GetLocalInt(pc,"rw_party_confirmed")
        || GetLocalObject(pc,"rw_party_candidate")!=npc
        || GetLocalString(pc,"rw_party_offer")!=RWS(cmd,"offer")
        || GetLocalString(pc,"rw_party_turn")!=turn || GetLocalString(pc,"rw_party_action")!=choice)return FALSE;
    RWPartyClear(pc);
    int join=choice=="party:join", ok=FALSE;
    if(RWS(cmd,"conversation_revision")==GetLocalString(GetModule(),"rw_talk_revision")
        && RWPartyCurrent(npc,pc,turn,choice))
    {
        if(join)
        {
            AddHenchman(pc,npc);
            ok=GetMaster(npc)==pc && GetAssociateType(npc)==ASSOCIATE_TYPE_HENCHMAN;
            if(ok)
            {
                SetLocalObject(npc,"rw_recruit_owner",pc);
                SetLocalInt(npc,"rw_recruited",TRUE);
                if(GetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT)=="nw_c2_default1")
                {
                    SetLocalInt(npc,"rw_recruit_stock_ai",TRUE);
                    SetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT,"nw_ch_ac1");
                }
            }
        }
        else
        {
            RemoveHenchman(pc,npc);
            ok=!GetIsObjectValid(GetMaster(npc));
            if(ok)RWPartyRelease(npc);
        }
    }
    if(!ok){SendMessageToPC(pc,"The party could not change. Check availability and try again.");return FALSE;}
    AssignCommand(npc,ClearAllActions(TRUE));
    if(join)AssignCommand(npc,ActionForceFollowObject(pc,3.0));
    RWInstallTalk(npc);
    RWMode(npc,"auto");
    RWBeginTalk(pc,npc);
    SendMessageToPC(pc,GetName(npc)+(join?" joins your party.":" leaves your party."));
    return TRUE;
}
