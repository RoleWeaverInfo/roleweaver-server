// Player-directed field work for bound party members, including imported NPCs.
// Run once on directed chat, again on accepted speech, then only while busy.
#include "rw_locks"
#include "rw_cast"

int RWOReady(object n,object pc,int allowFight=FALSE)
{
    string status=GetLocalString(n,"rw_action_status");
    return RWFieldEnabled() && GetIsPC(pc) && GetIsPC(GetMaster(n)) && RWInvLeader(n)==pc
        && !GetLocalInt(n,"rw_no_companion") && !GetLocalInt(n,"rw_combat_active")
        && GetLocalString(n,"rw_id")!="" && GetLocalObject(GetModule(),"rw_npc_"+GetLocalString(n,"rw_id"))==n
        && !GetIsPC(n) && GetLocalString(n,"rw_dialog_mode")!="original" && GetCommandable(n)
        && GetLocalString(n,"rw_mode")=="auto" && !GetIsDMPossessed(n) && !GetIsDead(n)
        && !GetIsDM(pc) && !GetIsDMPossessed(pc) && !GetIsDead(pc)
        && (allowFight || (!GetIsInCombat(n) && !GetIsInCombat(pc))) && !IsInConversation(n) && !IsInConversation(pc)
        && !GetIsPossessedFamiliar(n) && !GetIsPossessedFamiliar(pc) && !GetIsEnemy(n,pc)
        && GetArea(n)==GetArea(pc) && GetDistanceBetween(n,pc)<=RWCPIRadius()+2.0
        && !GetLocalInt(n,"rw_use_pending") && status!="running" && status!="waiting for player";
}
int RWOItem(object item,object origin)
{
    return !GetLocalInt(item,"rw_no_companion") && RWInvSafe(item,origin,RWCPIMaximum());
}
int RWOBox(object n,object pc,object box,int tick)
{
    return GetIsObjectValid(box) && GetLocalObject(n,"rwo_box")==box && GetLocalObject(n,"rwo_inspector")==pc
        && GetLocalInt(n,"rwo_expiry")>=tick && RWFieldTarget(n,box) && RWFieldPlain(box)
        && GetIsOpen(box) && !GetLocked(box) && !GetIsTrapped(box);
}
json RWOAdd(object n,json rows,string kind,object o,object box=OBJECT_INVALID)
{
    string id=IntToString(JsonGetLength(rows));object target=GetIsObjectValid(box)?box:o;
    SetLocalObject(n,"rwo_ref"+id,o);SetLocalObject(n,"rwo_src"+id,box);
    SetLocalString(n,"rwo_type"+id,kind);
    json row=JsonObject();row=JsonObjectSet(row,"kind",JsonString(kind));
    row=JsonObjectSet(row,"name",JsonString(GetStringLeft(GetName(o),64)));
    row=JsonObjectSet(row,"metres",JsonInt(FloatToInt(GetDistanceBetween(n,target)+0.5)));
    if(GetIsObjectValid(box))row=JsonObjectSet(row,"container",JsonString(GetStringLeft(GetName(box),64)));
    if(kind=="trap")row=JsonObjectSet(row,"name",JsonString("Floor trap"));
    if(kind=="chest" || kind=="door" || kind=="trap")
    {
        if(GetLocalObject(n,"rwo_focus")==o && GetLocalObject(n,"rwo_focus_pc")==GetLocalObject(n,"rw_enc_chat_pc")
            && GetLocalInt(n,"rwo_focus_until")>=GetLocalInt(GetModule(),"rw_tick"))
            row=JsonObjectSet(row,"focused",JsonInt(1));
        if(RWFieldPersonal(o))row=JsonObjectSet(row,"personal",JsonInt(1));
        row=JsonObjectSet(row,"open",JsonInt(GetIsOpen(o)));
        row=JsonObjectSet(row,"trap",JsonInt(RWFieldKnownTrap(n,GetLocalObject(n,"rw_enc_chat_pc"),o)));
    }
    return JsonArrayInsert(rows,row);
}
void RWOOffer(object n,object pc,int tick)
{
    DeleteLocalString(n,"rwo_turn");DeleteLocalString(n,"rwo_view");
    if(!RWOReady(n,pc,TRUE))return;
    json view=JsonObject(),rows=JsonArray();
    if(GetLocalObject(n,"rwo_report_to")==pc && tick<=GetLocalInt(n,"rwo_report_until"))
        view=JsonObjectSet(view,"result",JsonString(GetLocalString(n,"rwo_report")));
    if(GetLocalInt(n,"rwo_busy"))
    {
        view=JsonObjectSet(view,"result",JsonString("Still working on your previous request."));
        SetLocalString(n,"rwo_view",JsonDump(view));return;
    }
    view=RWCView(n,pc,view);
    object box=GetLocalObject(n,"rwo_box");int i;
    if(!RWI(view,"combat") && RWOBox(n,pc,box,tick))
    {
        object item=GetFirstItemInInventory(box);
        while(GetIsObjectValid(item) && i<64 && JsonGetLength(rows)<12)
        {
            if(RWOItem(item,box))rows=RWOAdd(n,rows,"inside",item,box);
            item=GetNextItemInInventory(box);i++;
        }
    }
    // Separate caps keep a pile of dropped items from hiding nearby doors.
    int doors=0,chests=0,ground=0,traps=0;
    for(i=1;!RWI(view,"combat") && i<=64;i++)
    {
        object o=GetNearestObject(OBJECT_TYPE_DOOR|OBJECT_TYPE_PLACEABLE|OBJECT_TYPE_ITEM|OBJECT_TYPE_TRIGGER,n,i);
        if(!GetIsObjectValid(o) || GetDistanceBetween(n,o)>RWCPIRadius())break;
        int type=GetObjectType(o);
        if(type==OBJECT_TYPE_ITEM)
        {
            if(ground<8 && RWCPIGround(n,o)){rows=RWOAdd(n,rows,"ground",o);ground++;}
        }
        else if(type==OBJECT_TYPE_TRIGGER && traps<4 && RWFieldTarget(n,o))
        {rows=RWOAdd(n,rows,"trap",o);traps++;}
        else if(type==OBJECT_TYPE_DOOR && doors<5 && RWFieldTarget(n,o))
        {rows=RWOAdd(n,rows,"door",o);doors++;}
        else if(type==OBJECT_TYPE_PLACEABLE && chests<6 && RWFieldTarget(n,o))
        {rows=RWOAdd(n,rows,"chest",o);chests++;}
    }
    SetLocalInt(n,"rwo_count",JsonGetLength(rows));
    SetLocalInt(n,"rwo_expires",tick+45);
    SetLocalInt(n,"rwo_revision",GetLocalInt(GetModule(),"rw_cpi_revision"));
    SetLocalObject(n,"rwo_master",GetMaster(n));
    SetLocalString(n,"rwo_turn",GetLocalString(n,"rw_enc_chat_event"));
    view=JsonObjectSet(view,"targets",rows);SetLocalString(n,"rwo_view",JsonDump(view));
}
void RWOEnd(object n,object pc,string result,int restore=TRUE)
{
    DeleteLocalInt(n,"rwo_busy");
    if(restore)
    {
        AssignCommand(n,ClearAllActions(TRUE));
        object enemy=GetLocalObject(n,"rwc_resume");DeleteLocalObject(n,"rwc_resume");
        if(GetLocalInt(n,"rwo_stage")==3 && GetIsObjectValid(enemy) && !GetIsDead(enemy)
            && GetArea(n)==GetArea(enemy) && GetIsEnemy(enemy,n))AssignCommand(n,ActionAttack(enemy));
        else if(GetLocalInt(n,"rwo_follow") && !GetIsInCombat(n))AssignCommand(n,ActionForceFollowObject(GetMaster(n),3.0));
    }
    if(result!="" && GetIsPC(pc))
    {
        SetLocalObject(n,"rwo_report_to",pc);SetLocalString(n,"rwo_report",result);
        SetLocalInt(n,"rwo_report_until",GetLocalInt(GetModule(),"rw_tick")+120);
        SendMessageToPC(pc,GetName(n)+": "+result);
    }
}
string RWOInspect(object n,object pc,object box,int tick)
{
    if(!RWFieldPlain(box))return "It's open.";
    SetLocalObject(n,"rwo_box",box);SetLocalObject(n,"rwo_inspector",pc);SetLocalInt(n,"rwo_expiry",tick+120);
    string contents="";object item=GetFirstItemInInventory(box);int i,count;
    while(GetIsObjectValid(item) && i<64 && count<8)
    {
        if(RWOItem(item,box))
        {
            if(count)contents+=", ";
            contents+=GetStringLeft(GetName(item),48);
            if(GetItemStackSize(item)>1)contents+=" x"+IntToString(GetItemStackSize(item));
            count++;
        }
        item=GetNextItemInInventory(box);i++;
    }
    if(!count)return "It's open. I see nothing I can bring you.";
    return "It's open. I can bring you "+contents+(GetIsObjectValid(item)?" and possibly more.":".");
}
void RWOTick(object n,int tick)
{
    object pc=GetLocalObject(n,"rwo_pc");
    int casting=GetLocalInt(n,"rwo_stage")==3;
    if(!RWOReady(n,pc,casting) || GetMaster(n)!=GetLocalObject(n,"rwo_master")
        || GetLocalInt(n,"rw_epoch")!=GetLocalInt(n,"rwo_epoch")
        || GetLocalString(GetModule(),"rw_session")!=GetLocalString(n,"rwo_session")
        || GetLocalInt(GetModule(),"rw_cpi_revision")!=GetLocalInt(n,"rwo_revision")
        || GetLastAssociateCommand(n)!=GetLocalInt(n,"rwo_prior"))
    {
        // Do not clear a player's newer order, possession or combat queue.
        if(GetLastAssociateCommand(n)==GetLocalInt(n,"rwo_prior") && !GetIsInCombat(n)
            && !GetIsDMPossessed(n) && !GetIsPossessedFamiliar(n) && GetLocalString(n,"rw_mode")=="auto")
            AssignCommand(n,ClearAllActions(TRUE));
        RWOEnd(n,pc,"",FALSE);return;
    }
    if(casting)
    {
        string outcome=RWCResult(n,pc,tick);
        if(outcome!="")RWOEnd(n,pc,outcome);
        return;
    }
    if(tick>=GetLocalInt(n,"rwo_busy")){RWOEnd(n,pc,"I couldn't finish that errand.");return;}
    object target=GetLocalObject(n,"rwo_target"),item=GetLocalObject(n,"rwo_item");
    string verb=GetLocalString(n,"rwo_verb");int stage=GetLocalInt(n,"rwo_stage");
    if(stage==1)
    {
        if(!GetIsObjectValid(item) || GetItemPossessor(item)!=n)
        {
            if(!GetIsObjectValid(item) || tick>=GetLocalInt(n,"rwo_pick_until"))
                RWOEnd(n,pc,"I lost track of that item. Check my pack in case it joined a stack.");
            return;
        }
        if(verb=="take"){RWOEnd(n,pc,"I've got it in my pack.");return;}
        SetLocalInt(n,"rwo_stage",2);AssignCommand(n,ActionMoveToObject(pc,TRUE,1.5));return;
    }
    if(stage==2)
    {
        if(GetDistanceBetween(n,pc)>2.5)return;
        if(!LineOfSightObject(n,pc) || !RWOItem(item,n) || NWNX_Creature_GetIsBartering(pc)
            || !NWNX_Item_MoveTo(item,pc)){RWOEnd(n,pc,"I couldn't hand it over. Check my pack.");return;}
        RWCPISave(pc);RWOEnd(n,pc,"Here you are.");return;
    }
    if(verb=="disarm" && GetLocalInt(n,"rw_field_phase")==1 && !GetIsObjectValid(target))
    {RWOEnd(n,pc,"The trap is gone now.");return;}
    if(!RWFieldVisible(n,target)){RWOEnd(n,pc,"I've lost sight of it.");return;}
    if((verb!="disarm" || GetObjectType(target)==OBJECT_TYPE_PLACEABLE) && GetDistanceBetween(n,target)>2.5)return;
    if(verb=="fetch" || verb=="take")
    {
        if(item==target)
        {
            if(!RWCPIGround(n,item)){RWOEnd(n,pc,"That item isn't there anymore.");return;}
            AssignCommand(n,ClearAllActions(TRUE));AssignCommand(n,ActionPickUpItem(item));
        }
        else if(!RWOBox(n,pc,target,tick) || !RWOItem(item,target) || !NWNX_Item_MoveTo(item,n))
        {RWOEnd(n,pc,"I couldn't take that. Let me check the chest again.");return;}
        SetLocalInt(n,"rwo_stage",1);SetLocalInt(n,"rwo_pick_until",tick+6);return;
    }
    string result=RWFieldStep(n,pc,target,verb);
    if(result=="")return;
    if(result=="open")result=RWOInspect(n,pc,target,tick);
    RWOEnd(n,pc,result);
}
void RWOStart(object n,object pc,int tick,json cmd)
{
    string turn=RWS(cmd,"order_event"),choice=RWS(cmd,"order_action");
    int casting=GetStringLeft(choice,11)=="order:cast:" || GetStringLeft(choice,10)=="order:kit:";
    if(turn=="" || turn!=GetLocalString(n,"rwo_turn") || turn!=GetLocalString(n,"rw_enc_chat_event")
        || pc!=GetLocalObject(n,"rw_enc_chat_pc") || !RWOReady(n,pc,casting) || GetLocalInt(n,"rwo_busy")
        || GetLocalObject(n,"rwo_master")!=GetMaster(n) || tick>GetLocalInt(n,"rwo_expires")
        || GetLocalInt(GetModule(),"rw_cpi_revision")!=GetLocalInt(n,"rwo_revision"))return;
    DeleteLocalString(n,"rwo_turn");
    if(casting)
    {
        if(!RWCStart(n,pc,choice,tick))SendMessageToPC(pc,GetName(n)+": I can't do that right now.");
        return;
    }
    int i;
    for(i=0;i<GetLocalInt(n,"rwo_count");i++)
    {
        string k=IntToString(i),prefix="order:"+k+":";
        if(GetStringLeft(choice,GetStringLength(prefix))!=prefix)continue;
        string verb=GetStringRight(choice,GetStringLength(choice)-GetStringLength(prefix));
        object o=GetLocalObject(n,"rwo_ref"+k),box=GetLocalObject(n,"rwo_src"+k),target=o;
        string kind=GetLocalString(n,"rwo_type"+k);
        if(kind=="inside" || kind=="ground")
        {
            if(verb!="take" && verb!="fetch")return;
            if(kind=="inside")
            {
                if(!RWOBox(n,pc,box,tick) || !RWOItem(o,box))break;
                target=box;
            }
            else if(!RWCPIGround(n,o))break;
        }
        else
        {
            if(verb!="open" && verb!="unlock" && verb!="disarm")return;
            if(kind=="trap" && verb!="disarm")return;
            if(!RWFieldTarget(n,o) || (verb=="disarm" && kind!="chest" && !RWFieldKnownTrap(n,pc,o)))break;
        }
        int current=GetCurrentAction(n);
        if(current!=ACTION_INVALID && current!=ACTION_FOLLOW && current!=ACTION_MOVETOPOINT
            && current!=ACTION_RANDOMWALK){SendMessageToPC(pc,GetName(n)+": Give me a moment first.");return;}
        if(kind=="chest" || kind=="door")
        {
            SetLocalObject(n,"rwo_focus",o);SetLocalObject(n,"rwo_focus_pc",pc);
            SetLocalInt(n,"rwo_focus_until",tick+90);
        }
        SetLocalInt(n,"rwo_busy",tick+30);SetLocalInt(n,"rwo_stage",0);SetLocalInt(n,"rw_field_phase",0);
        SetLocalInt(n,"rwo_epoch",GetLocalInt(n,"rw_epoch"));SetLocalString(n,"rwo_session",GetLocalString(GetModule(),"rw_session"));
        SetLocalInt(n,"rwo_prior",GetLastAssociateCommand(n));SetLocalInt(n,"rwo_follow",current==ACTION_FOLLOW);
        SetLocalObject(n,"rwo_pc",pc);SetLocalObject(n,"rwo_target",target);
        SetLocalObject(n,"rwo_item",o);SetLocalString(n,"rwo_verb",verb);
        AssignCommand(n,ClearAllActions(TRUE));
        // Native disarm approaches the near edge. Never send the rogue to the centre of a trap.
        if(verb!="disarm" || kind=="chest")AssignCommand(n,ActionMoveToObject(target,TRUE,1.5));
        return;
    }
    SendMessageToPC(pc,GetName(n)+": I can't reach that now.");
}
void main()
{
    object n=OBJECT_SELF;int tick=GetLocalInt(GetModule(),"rw_tick");
    string job=GetLocalString(n,"rwo_job");DeleteLocalString(n,"rwo_job");
    if(job=="offer")RWOOffer(n,GetLocalObject(n,"rw_enc_chat_pc"),tick);
    else if(job=="start")
    {
        json cmd=JsonParse(GetLocalString(n,"rwo_cmd"));DeleteLocalString(n,"rwo_cmd");
        RWOStart(n,StringToObject(RWS(cmd,"listener")),tick,cmd);
    }
    else if(GetLocalInt(n,"rwo_busy"))RWOTick(n,tick);
}
