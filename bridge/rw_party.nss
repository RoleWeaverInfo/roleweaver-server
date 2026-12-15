// Invitations apply only to Role Weaver spawns. Never replace a PW's own hiring logic.
#include "rw_inc"
#include "nw_inc_nui"

// The character UUID survives a relog on a server vault. Pair it with
// the account, never a display name. Keep this private to the running game.
string RWPartyIdentity(object pc)
{
    if(!GetIsObjectValid(pc) || !GetIsPC(pc) || GetIsDM(pc)
        || GetIsDMPossessed(pc) || GetIsPossessedFamiliar(pc))return "";
    string id=GetObjectUUID(pc), account=GetPCPublicCDKey(pc);
    if(id=="" || account=="")return "";
    return account+":"+id;
}

int RWPartyListed(object npc,object pc)
{
    if(!GetIsObjectValid(pc) || !GetIsObjectValid(npc) || GetMaster(npc)!=pc
        || GetAssociateType(npc)!=ASSOCIATE_TYPE_HENCHMAN)return FALSE;
    int i,limit=GetMaxHenchmen();
    for(i=1;i<=limit;i++)
    {
        object member=GetHenchman(pc,i);
        if(member==npc)return TRUE;
        if(!GetIsObjectValid(member))break;
    }
    return FALSE;
}

string RWPartyOption(object npc, object pc)
{
    if(!RWPartySpawn(npc) || GetLocalInt(npc,"rw_party_return") || GetLocalInt(npc,"rw_party_until")
        || GetLocalInt(npc,"rw_party_fallen")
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
            && RWPartyListed(npc,pc))return "dismiss";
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

// A death keeps the party together. Only a confirmed disconnect while
// dead, or being left behind after a respawn, starts the return trip.
void RWPartyClearFall(object npc)
{
    DeleteLocalInt(npc,"rw_party_fallen");
    DeleteLocalInt(npc,"rw_party_arrival_by");
}

// Stock Role Weaver spawns use the ambient AI heartbeat. Give them NWN's
// associate follow/stand-ground behaviour while hired. Leave custom AI alone.
void RWPartyRelease(object npc)
{
    if(GetLocalInt(npc,"rw_recruit_stock_ai")
        && GetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT)=="nw_ch_ac1")
        SetEventScript(npc,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT,"nw_c2_default1");
    RWPartyClearFall(npc);
    DeleteLocalInt(npc,"rw_recruit_stock_ai");
    DeleteLocalInt(npc,"rw_party_return");
    DeleteLocalInt(npc,"rw_party_retry");
    DeleteLocalInt(npc,"rw_party_until");
    DeleteLocalObject(npc,"rw_party_arriving");
    DeleteLocalString(npc,"rw_party_identity");
    DeleteLocalInt(npc,"rw_recruited");
    DeleteLocalObject(npc,"rw_recruit_owner");
}

void RWPartyCancelOrders(object npc)
{
    DeleteLocalInt(npc,"rwo_busy");
    DeleteLocalString(npc,"rwo_turn");
    DeleteLocalString(npc,"rw_enc_chat_event");
    DeleteLocalInt(npc,"rw_use_pending");
}

// Disconnect before NWN discards the PC. Invalidate outstanding commands
// immediately, but leave expensive perception and state work to the tick.
void RWPartyWait(object npc,int tick)
{
    if(GetLocalInt(npc,"rw_party_until") || GetLocalInt(npc,"rw_party_return"))return;
    object owner=GetLocalObject(npc,"rw_recruit_owner");
    SetLocalInt(npc,"rw_party_until",tick+600);
    SetLocalInt(npc,"rw_party_retry",tick+3);
    RWPartyCancelOrders(npc);
    SetLocalInt(npc,"rw_epoch",GetLocalInt(npc,"rw_epoch")+1);
    if(!GetIsDMPossessed(npc))
    {
        if(GetIsObjectValid(owner) && GetMaster(npc)==owner
            && GetAssociateType(npc)==ASSOCIATE_TYPE_HENCHMAN)RemoveHenchman(owner,npc);
        if(!GetIsInCombat(npc))AssignCommand(npc,ClearAllActions(TRUE));
    }
}

int RWPartyOwnerDead(object npc,object pc)
{
    // GetIsDead also covers bleeding out. Require a death event or lethal HP.
    return GetIsObjectValid(pc) && GetIsDead(pc)
        && (GetLocalInt(npc,"rw_party_fallen") || GetCurrentHitPoints(pc)<=-10);
}

void RWPartyDisconnect(object pc)
{
    if(!GetIsObjectValid(pc))return;
    object m=GetModule();
    int i,count=GetLocalInt(m,"rw_count"),tick=GetLocalInt(m,"rw_tick");
    for(i=0;i<count && i<32;i++)
    {
        object npc=GetLocalObject(m,"rw_slot_"+IntToString(i));
        if(!GetIsObjectValid(npc) || !GetLocalInt(npc,"rw_recruited")
            || GetLocalInt(npc,"rw_party_return") || GetLocalInt(npc,"rw_party_until")
            || GetLocalObject(npc,"rw_recruit_owner")!=pc || !RWPartySpawn(npc))continue;
        object master=GetMaster(npc);
        if(GetIsObjectValid(master) && (master!=pc || GetAssociateType(npc)!=ASSOCIATE_TYPE_HENCHMAN))continue;
        int fallen=RWPartyOwnerDead(npc,pc);
        RWPartyWait(npc,tick);
        RWPartyClearFall(npc);
        if(fallen)
        {
            // Detach while we still have the owner. Let the actor tick move
            // the same NPC instead of reserving it for a normal reconnect.
            DeleteLocalInt(npc,"rw_party_until");
            DeleteLocalInt(npc,"rw_party_retry");
            SetLocalInt(npc,"rw_party_return",1);
        }
    }
}

// Only look for a reconnecting PC while a recruit is waiting. Each actor
// retries at most once every three ticks, within its own instruction budget.
object RWPartyOnline(string identity)
{
    if(identity=="")return OBJECT_INVALID;
    object pc=GetFirstPC();
    while(GetIsObjectValid(pc))
    {
        if(RWPartyIdentity(pc)==identity)return pc;
        pc=GetNextPC();
    }
    return OBJECT_INVALID;
}

void RWPartyResume(object npc,int tick)
{
    if(tick<GetLocalInt(npc,"rw_party_retry") || GetIsDMPossessed(npc))return;
    SetLocalInt(npc,"rw_party_retry",tick+3);
    object pc=RWPartyOnline(GetLocalString(npc,"rw_party_identity"));
    object master=GetMaster(npc);
    if(GetIsObjectValid(master) && master!=pc)
    {
        if(master==GetLocalObject(npc,"rw_recruit_owner"))RemoveHenchman(master,npc);
        return;
    }
    if(!GetIsObjectValid(pc) || !GetIsObjectValid(GetArea(pc))
        || GetIsDead(pc) || GetIsInCombat(pc) || GetIsInCombat(npc)
        || GetIsEnemy(pc,npc) || GetIsEnemy(npc,pc)
        || GetLocalString(npc,"rw_mode")!="auto" || !GetLocalInt(GetModule(),"rw_cp_enabled"))return;
    // Allow login scripts to finish restoring the world's own associates first.
    if(GetLocalObject(npc,"rw_party_arriving")!=pc)
    {
        SetLocalObject(npc,"rw_party_arriving",pc);
        return;
    }
    if(!RWPartyListed(npc,pc))
    {
        if(master==pc)RemoveHenchman(pc,npc);
        int limit=GetMaxHenchmen();
        if(GetIsObjectValid(GetMaster(npc)) || GetAssociateType(npc)!=ASSOCIATE_TYPE_NONE
            || limit<=0 || GetIsObjectValid(GetHenchman(pc,limit)))return;
        AddHenchman(pc,npc);
        if(!RWPartyListed(npc,pc))
        {
            if(GetMaster(npc)==pc)RemoveHenchman(pc,npc);
            return;
        }
    }
    SetLocalObject(npc,"rw_recruit_owner",pc);
    DeleteLocalObject(npc,"rw_party_arriving");
    DeleteLocalInt(npc,"rw_party_until");
    DeleteLocalInt(npc,"rw_party_retry");
    AssignCommand(npc,ClearAllActions(TRUE));
    AssignCommand(npc,ActionForceFollowObject(pc,3.0));
    RWInstallTalk(npc);
    RWMode(npc,"auto");
    SendMessageToPC(pc,GetName(npc)+" rejoins your party.");
}

// Remember the exact owner even if NWN detaches a henchman during death.
// Only inspect the existing bound slots. No area or creature search.
void RWPartyFallen(object pc,int respawn=FALSE)
{
    object m=GetModule();
    int i,count=GetLocalInt(m,"rw_count");
    for(i=0;i<count && i<32;i++)
    {
        object npc=GetLocalObject(m,"rw_slot_"+IntToString(i));
        if(GetIsObjectValid(npc) && GetLocalInt(npc,"rw_recruited")
            && GetLocalObject(npc,"rw_recruit_owner")==pc && !GetLocalInt(npc,"rw_party_return")
            && !GetLocalInt(npc,"rw_party_until"))
        {
            SetLocalInt(npc,"rw_party_fallen",respawn?2:1);
            DeleteLocalInt(npc,"rw_party_arrival_by");
        }
    }
}

// TRUE skips regular activity while this actor is returning. Keep the same
// object, inventory, spell uses and health. Never create a second recruit.
int RWPartyWatch(object npc, int tick)
{
    object owner=GetLocalObject(npc,"rw_recruit_owner"), master=GetMaster(npc);
    int stage=GetLocalInt(npc,"rw_party_return");
    int until=GetLocalInt(npc,"rw_party_until");
    string identity=GetLocalString(npc,"rw_party_identity");
    if(GetIsObjectValid(master) && (GetAssociateType(npc)!=ASSOCIATE_TYPE_HENCHMAN
        || (master!=owner && (!until || identity=="" || RWPartyIdentity(master)!=identity))))
    {
        // Never detach a recruit that another system has already reassigned.
        RWPartyRelease(npc);
        return FALSE;
    }
    if(!stage && !until)
    {
        int fall=GetLocalInt(npc,"rw_party_fallen");
        if(RWPartyOwnerDead(npc,owner))
        {
            // Allow normal AI and the world's ally revival scripts to run.
            // Preserve ownership even if the engine temporarily detaches us.
            if(!fall)SetLocalInt(npc,"rw_party_fallen",1);
            return FALSE;
        }
        if(fall)
        {
            if(!GetIsObjectValid(owner))stage=1; // Missed disconnect hook.
            else if(fall==2)
            {
                // The button event precedes the PW's resurrection and jump.
                // Only count time once the player is alive and in an area.
                if(!GetIsObjectValid(GetArea(owner)))return FALSE;
                int deadline=GetLocalInt(npc,"rw_party_arrival_by");
                if(!deadline)
                {
                    SetLocalInt(npc,"rw_party_arrival_by",tick+8);
                    return FALSE;
                }
                if(tick<deadline-6)return FALSE;
                if(GetArea(npc)!=GetArea(owner) || GetDistanceBetween(npc,owner)>30.0)
                {
                    if(tick<deadline)return FALSE;
                    stage=1;
                }
            }
            RWPartyClearFall(npc);
            if(stage)SetLocalInt(npc,"rw_party_return",stage);
            else if(!GetIsObjectValid(master) && identity!="")
            {
                // Reuse the existing identity and slot checks after revival.
                RWPartyWait(npc,tick);
                return TRUE;
            }
        }
    }
    // A disappearing PC is different from a connected player dismissing
    // their henchman. The scheduler marks the current roster before actor jobs.
    if(!stage && !until && identity!="" && !GetIsDMPossessed(npc)
        && (!GetIsObjectValid(owner) || GetLocalInt(owner,"rw_party_seen")!=tick
            || (GetIsObjectValid(master) && !RWPartyListed(npc,owner))))
    {
        RWPartyWait(npc,tick);
        return TRUE;
    }
    if(!stage && until)
    {
        if(GetIsDead(npc) || !RWPartySpawn(npc) || RWFind(GetLocalString(npc,"rw_id"))!=npc)
        {
            RWPartyRelease(npc);
            return FALSE;
        }
        if(tick<until && identity!="")
        {
            RWPartyResume(npc,tick);
            return TRUE;
        }
        stage=1;
        SetLocalInt(npc,"rw_party_return",stage);
    }
    if(!stage)
    {
        if(!GetIsObjectValid(master))RWPartyRelease(npc);
        return FALSE;
    }
    DeleteLocalInt(npc,"rw_party_until");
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
        RWPartyCancelOrders(npc);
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
            ok=RWPartyListed(npc,pc);
            if(!ok && GetMaster(npc)==pc)RemoveHenchman(pc,npc);
            if(ok)
            {
                SetLocalString(npc,"rw_party_identity",RWPartyIdentity(pc));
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
