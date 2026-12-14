// Shared scheduler for every converted PW. Creature identity survives slot retirement.
#include "rw_inc"

int RWSlotSetting(string key,int fallback)
{
    if(GetLocalString(GetModule(),"rw_slots_revision")=="")return fallback;
    return GetLocalInt(GetModule(),"rw_slots_"+key);
}
int RWSlotUsed()
{
    int i,used=0;object m=GetModule();
    for(i=0;i<32;i++)if(GetIsObjectValid(GetLocalObject(m,"rw_slot_"+IntToString(i))))used++;
    return used;
}
int RWSlotAreaBackground(object area)
{
    int i,used=0;object m=GetModule();
    for(i=0;i<32;i++)
    {
        object npc=GetLocalObject(m,"rw_slot_"+IntToString(i));
        if(GetIsObjectValid(npc) && GetArea(npc)==area && GetLocalInt(npc,"rw_slot_background"))used++;
    }
    return used;
}
string RWSlotReason(object npc)
{
    object m=GetModule();int tick=GetLocalInt(m,"rw_tick");
    if(GetLocalString(npc,"rw_import_profile")=="" || GetLocalInt(npc,"rw_slot_manual"))return "Administrator binding";
    if(GetIsDMPossessed(npc) || GetLocalString(npc,"rw_mode")=="dm")return "DM control";
    if(GetLocalString(npc,"rw_mode")!="auto")return "Paused by administrator";
    if(GetIsPC(GetMaster(npc)))return "Recruited companion";
    if(GetIsInCombat(npc))return "Combat";
    if(GetLocalInt(npc,"rw_use_pending"))return "Item use";
    if(IsInConversation(npc) || RWHasConversation(npc))return "Conversation";
    string activity=GetLocalString(npc,"rw_action_status");
    if(activity=="running" || activity=="waiting for player")return "Action in progress";
    if(GetLocalInt(npc,"rw_slot_hold_until")>tick)return "AI reply or exchange pending";
    if(GetLocalInt(npc,"rw_slot_trade_until")>tick)return "Opening store";
    object shop=RWNativeStore(npc);
    if(GetIsObjectValid(shop) && NWNX_Core_PluginExists("NWNX_Player"))
    {
        object pc=GetFirstPC();int checked=0;
        while(GetIsObjectValid(pc) && checked<128)
        {
            if(NWNX_Player_GetOpenStore(pc)==shop)return "Trading";
            pc=GetNextPC();checked++;
        }
    }
    return "";
}
int RWSlotOccupied(object area)
{
    object pc=GetFirstPC();int checked=0;
    while(GetIsObjectValid(pc) && checked<128)
    {if(GetArea(pc)==area)return TRUE;pc=GetNextPC();checked++;}
    return FALSE;
}
void RWSlotRetire()
{
    object m=GetModule();int tick=GetLocalInt(m,"rw_tick"),i;
    for(i=0;i<32;i++)
    {
        object npc=GetLocalObject(m,"rw_slot_"+IntToString(i));
        if(!GetIsObjectValid(npc) || RWSlotReason(npc)!="")continue;
        int idle=tick-GetLocalInt(npc,"rw_import_last");
        int background=GetLocalInt(npc,"rw_slot_background");
        int rotate=background && (!RWSlotSetting("background_enabled",TRUE)
            || tick-GetLocalInt(npc,"rw_slot_since")>=RWSlotSetting("rotation_seconds",60)
            || RWSlotUsed()>32-RWSlotSetting("reserved",4)
            || RWSlotAreaBackground(GetArea(npc))>RWSlotSetting("background_per_area",4));
        if(rotate || (idle>=RWSlotSetting("idle_seconds",30) && !RWSlotOccupied(GetArea(npc))))
        {
            SetLocalInt(npc,"rw_slot_cooldown",tick+RWSlotSetting("rotation_seconds",60)/2);
            ExecuteScript("rw_unbind",npc);
        }
    }
}
int RWSlotMakeRoom()
{
    if(RWHasSlot())return TRUE;
    object m=GetModule(),victim=OBJECT_INVALID;int i,best=-1,tick=GetLocalInt(m,"rw_tick");
    for(i=0;i<32;i++)
    {
        object npc=GetLocalObject(m,"rw_slot_"+IntToString(i));
        if(!GetIsObjectValid(npc) || RWSlotReason(npc)!="")continue;
        int idle=tick-GetLocalInt(npc,"rw_import_last");
        int background=GetLocalInt(npc,"rw_slot_background");
        if(!background && idle<RWSlotSetting("idle_seconds",30))continue;
        int score=idle+(background?1000000:0);
        if(score>best){best=score;victim=npc;}
    }
    if(GetIsObjectValid(victim))
    {
        SetLocalInt(victim,"rw_slot_cooldown",tick+30);
        ExecuteScript("rw_unbind",victim);
    }
    return RWHasSlot();
}
int RWSlotBind(object npc,int background=FALSE)
{
    if(!GetIsObjectValid(npc) || GetLocalString(npc,"rw_import_profile")=="" || GetIsPC(npc) || GetIsDMPossessed(npc))return FALSE;
    if(GetLocalInt(npc,"rw_import_social") && GetLocalInt(npc,"random_spawn"))return FALSE;
    object m=GetModule();int tick=GetLocalInt(m,"rw_tick");
    if(GetLocalString(npc,"rw_id")!="")
    {
        if(!background){SetLocalInt(npc,"rw_import_last",tick);DeleteLocalInt(npc,"rw_slot_background");}
        return TRUE;
    }
    string scope=GetLocalString(npc,"rw_import_scope");
    if(scope!="" && FindSubString(scope,","+GetResRef(GetArea(npc))+",")==-1 && !GetIsPC(GetMaster(npc)))return FALSE;
    if(background)
    {
        if(!RWSlotSetting("background_enabled",TRUE) || RWSlotUsed()>=32-RWSlotSetting("reserved",4)
            || RWSlotAreaBackground(GetArea(npc))>=RWSlotSetting("background_per_area",4)
            || GetLocalInt(npc,"rw_slot_cooldown")>tick)return FALSE;
    }
    else
    {
        // New arrivals must not jump ahead of an existing player request.
        if(!GetLocalInt(m,"rw_slot_serving"))
        {
            int q;for(q=0;q<32;q++)
            {
                object pc=GetLocalObject(m,"rw_slot_wait_"+IntToString(q));
                if(GetIsObjectValid(pc) && GetIsObjectValid(GetLocalObject(pc,"rw_slot_wait_target"))
                    && GetLocalInt(pc,"rw_slot_wait_until")>tick)return FALSE;
            }
        }
        if(!RWSlotMakeRoom())return FALSE;
    }
    string id=GetLocalString(npc,"rw_import_instance");
    if(id=="")
    {
        id=GetLocalString(npc,"rw_import_profile");
        if(GetLocalInt(npc,"rw_import_template"))id+="_"+IntToString(Random(2000000000));
        SetLocalString(npc,"rw_import_instance",id);
    }
    RWBind(npc,id,OBJECT_INVALID);
    if(GetLocalString(npc,"rw_id")=="")return FALSE;
    SetLocalInt(npc,"rw_slot_background",background);SetLocalInt(npc,"rw_slot_since",tick);
    SetLocalInt(npc,"rw_import_last",tick);RWMode(npc,"auto");
    return TRUE;
}
int RWSlotReachable(object pc,object npc,float range)
{
    // RWCanHear deliberately requires an existing binding. Admission cannot.
    return GetIsObjectValid(pc) && GetIsObjectValid(npc) && GetIsObjectValid(GetArea(pc))
        && GetArea(pc)==GetArea(npc) && GetDistanceBetween(pc,npc)<=range
        && (!RWRequireSight() || LineOfSightObject(pc,npc));
}
int RWSlotEligible(object pc,object npc)
{
    return GetIsObjectValid(pc) && GetIsPC(pc) && !GetIsDM(pc) && !GetIsDead(pc)
        && !GetIsDMPossessed(pc) && !GetIsPossessedFamiliar(pc) && GetIsObjectValid(npc)
        && !GetIsDead(npc) && !GetIsDMPossessed(npc) && !GetIsInCombat(pc) && !GetIsInCombat(npc)
        && !GetIsEnemy(pc,npc) && GetLocalString(npc,"rw_import_profile")!=""
        && !(GetLocalInt(npc,"rw_import_social") && GetLocalInt(npc,"random_spawn"))
        && GetLocalString(npc,"rw_dialog_mode")!="original" && RWSlotReachable(pc,npc,RWHearingRange());
}
void RWSlotCancel(object pc)
{
    DeleteLocalObject(pc,"rw_slot_wait_target");DeleteLocalInt(pc,"rw_slot_wait_until");
    DeleteLocalString(pc,"rw_slot_wait_session");
}
int RWSlotEnqueue(object pc,object npc)
{
    if(!RWSlotEligible(pc,npc))return FALSE;
    object m=GetModule();int i,free=-1,tick=GetLocalInt(m,"rw_tick");
    for(i=0;i<32;i++)
    {
        object waiting=GetLocalObject(m,"rw_slot_wait_"+IntToString(i));
        if(waiting==pc){free=i;break;}
        if(free<0 && (!GetIsObjectValid(waiting) || !GetIsObjectValid(GetLocalObject(waiting,"rw_slot_wait_target"))))free=i;
    }
    if(free<0){SendMessageToPC(pc,"Role Weaver: AI is busy. Please try again shortly. Native dialogue remains available.");return FALSE;}
    if(GetLocalObject(pc,"rw_slot_wait_target")!=npc)
    {
        int seq=GetLocalInt(m,"rw_slot_wait_sequence")+1;SetLocalInt(m,"rw_slot_wait_sequence",seq);
        SetLocalInt(pc,"rw_slot_wait_sequence",seq);SetLocalInt(pc,"rw_slot_wait_until",tick+RWSlotSetting("wait_seconds",20));
        SendMessageToPC(pc,"Role Weaver: waiting for an AI conversation with "+GetName(npc)+". Stay nearby and close the dialogue menu. Type /rw end to cancel.");
    }
    SetLocalObject(m,"rw_slot_wait_"+IntToString(free),pc);SetLocalObject(pc,"rw_slot_wait_target",npc);
    SetLocalString(pc,"rw_slot_wait_session",GetLocalString(m,"rw_session"));
    return TRUE;
}
void RWSlotQueueTick()
{
    object m=GetModule(),first=OBJECT_INVALID;int i,sequence=2147483647,tick=GetLocalInt(m,"rw_tick");
    for(i=0;i<32;i++)
    {
        object pc=GetLocalObject(m,"rw_slot_wait_"+IntToString(i)),npc=GetLocalObject(pc,"rw_slot_wait_target");
        if(!GetIsObjectValid(pc) || !GetIsObjectValid(npc))continue;
        if(!RWSlotEligible(pc,npc) || GetLocalInt(pc,"rw_slot_wait_until")<=tick
            || GetLocalString(pc,"rw_slot_wait_session")!=GetLocalString(m,"rw_session"))
        {
            SendMessageToPC(pc,"Role Weaver: AI waiting request ended. You can try again or use native dialogue.");RWSlotCancel(pc);continue;
        }
        if(IsInConversation(pc) || IsInConversation(npc))continue;
        if(GetLocalInt(pc,"rw_slot_wait_sequence")<sequence){sequence=GetLocalInt(pc,"rw_slot_wait_sequence");first=pc;}
    }
    if(!GetIsObjectValid(first))return;
    object target=GetLocalObject(first,"rw_slot_wait_target");
    SetLocalInt(m,"rw_slot_serving",TRUE);
    int bound=RWSlotBind(target);DeleteLocalInt(m,"rw_slot_serving");
    if(bound && RWBeginTalk(first,target))
    {
        RWSlotCancel(first);SendMessageToPC(first,"Role Weaver: "+GetName(target)+" is ready. Please say your question in Talk.");
    }
}
void RWSlotNearby()
{
    object m=GetModule();int tick=GetLocalInt(m,"rw_tick");
    RWSlotQueueTick();
    if(tick%10)return;
    RWSlotRetire();
    if(!RWSlotSetting("background_enabled",TRUE) || RWSlotUsed()>=32-RWSlotSetting("reserved",4))return;
    json areas=JsonParse(GetLocalString(m,"rw_import_activity_areas"));
    if(JsonGetType(areas)!=JSON_TYPE_ARRAY || !JsonGetLength(areas))return;
    // Bounded player roster, a rotating start, one enrolment per area per pass.
    int count=0,offset,i,added=0,inspected=0;object pc=GetFirstPC();
    while(GetIsObjectValid(pc) && count<128)
    {SetLocalObject(m,"rw_slot_player_"+IntToString(count),pc);count++;pc=GetNextPC();}
    if(!count)return;
    offset=GetLocalInt(m,"rw_slot_player_cursor")%count;
    for(i=0;i<count && inspected<4 && added<4 && RWSlotUsed()<32-RWSlotSetting("reserved",4);i++)
    {
        pc=GetLocalObject(m,"rw_slot_player_"+IntToString((offset+i)%count));object area=GetArea(pc);
        int enabled=FALSE,j;
        for(j=0;j<JsonGetLength(areas);j++)if(JsonGetString(JsonArrayGet(areas,j))==GetResRef(area))enabled=TRUE;
        if(!enabled || GetIsDM(pc) || GetIsDead(pc) || GetLocalInt(area,"rw_slot_pass")==tick)continue;
        inspected++;
        SetLocalInt(area,"rw_slot_pass",tick);
        int cursor=GetLocalInt(pc,"rw_slot_near_cursor")%32;
        for(j=0;j<32;j++)
        {
            int nth=(cursor+j)%32+1;object npc=GetNearestObject(OBJECT_TYPE_CREATURE,pc,nth);
            if(!GetIsObjectValid(npc) || GetDistanceBetween(pc,npc)>20.0)continue;
            if(GetLocalString(npc,"rw_id")=="" && RWSlotEligible(pc,npc) && !IsInConversation(npc)
                && LineOfSightObject(pc,npc) && RWAreaCreatureVisible(pc,npc) && RWSlotBind(npc,TRUE))
            {added++;SetLocalInt(pc,"rw_slot_near_cursor",nth);break;}
        }
    }
    SetLocalInt(m,"rw_slot_player_cursor",(offset+(inspected>=4?i:1))%count);
}
int RWSlotPolicy(json cmd)
{
    object m=GetModule();int tick=GetLocalInt(m,"rw_tick"),i;json p=JsonObjectGet(cmd,"settings"),holds=JsonObjectGet(cmd,"holds");
    if(RWS(cmd,"world")!=RWWorld() || RWS(cmd,"session")!=GetLocalString(m,"rw_session")
        || RWI(cmd,"expires")<tick || RWI(cmd,"expires")>tick+5 || GetStringLength(RWS(cmd,"revision"))!=24
        || JsonGetType(holds)!=JSON_TYPE_ARRAY || JsonGetLength(holds)>32 || JsonGetType(p)!=JSON_TYPE_OBJECT || JsonGetLength(p)!=6)return FALSE;
    // Validate all fields before changing any live setting.
    json names=JsonParse("[\"reserved\",\"background_per_area\",\"idle_seconds\",\"rotation_seconds\",\"wait_seconds\",\"background_enabled\"]");
    for(i=0;i<6;i++)if(JsonGetType(JsonObjectGet(p,JsonGetString(JsonArrayGet(names,i))))!=JSON_TYPE_INTEGER)return FALSE;
    if(RWI(p,"reserved")<1 || RWI(p,"reserved")>16 || RWI(p,"background_per_area")<1 || RWI(p,"background_per_area")>16
        || RWI(p,"idle_seconds")<10 || RWI(p,"idle_seconds")>300 || RWI(p,"rotation_seconds")<30 || RWI(p,"rotation_seconds")>300
        || RWI(p,"wait_seconds")<5 || RWI(p,"wait_seconds")>60 || RWI(p,"background_enabled")<0 || RWI(p,"background_enabled")>1)return FALSE;
    for(i=0;i<6;i++){string key=JsonGetString(JsonArrayGet(names,i));SetLocalInt(m,"rw_slots_"+key,RWI(p,key));}
    SetLocalString(m,"rw_slots_revision",RWS(cmd,"revision"));
    for(i=0;i<JsonGetLength(holds);i++)
    {
        json hold=JsonArrayGet(holds,i);object npc=RWFind(RWS(hold,"npc"));
        if(GetIsObjectValid(npc) && GetLocalInt(npc,"rw_epoch")==RWI(hold,"epoch"))SetLocalInt(npc,"rw_slot_hold_until",tick+6);
    }
    return TRUE;
}
void RWSlotReport()
{
    object m=GetModule();int tick=GetLocalInt(m,"rw_tick"),i;json rows=JsonArray(),waiting=JsonArray();
    for(i=0;i<32;i++)
    {
        object npc=GetLocalObject(m,"rw_slot_"+IntToString(i));
        if(GetIsObjectValid(npc))
        {
            json row=JsonObject();string reason=RWSlotReason(npc);
            row=JsonObjectSet(row,"npc",JsonString(GetLocalString(npc,"rw_id")));
            row=JsonObjectSet(row,"name",JsonString(GetStringLeft(GetName(npc),100)));
            row=JsonObjectSet(row,"area",JsonString(GetStringLeft(GetName(GetArea(npc)),100)));
            row=JsonObjectSet(row,"kind",JsonString(GetLocalInt(npc,"rw_slot_background")?"Background":"Player / administrator"));
            row=JsonObjectSet(row,"reason",JsonString(reason==""?"Idle, can release":reason));
            row=JsonObjectSet(row,"idle",JsonInt(tick-GetLocalInt(npc,"rw_import_last")));rows=JsonArrayInsert(rows,row);
        }
        object pc=GetLocalObject(m,"rw_slot_wait_"+IntToString(i));npc=GetLocalObject(pc,"rw_slot_wait_target");
        if(GetIsObjectValid(pc) && GetIsObjectValid(npc))
        {
            json row=JsonObject();row=JsonObjectSet(row,"name",JsonString(GetStringLeft(GetName(npc),100)));
            row=JsonObjectSet(row,"area",JsonString(GetStringLeft(GetName(GetArea(npc)),100)));
            row=JsonObjectSet(row,"seconds",JsonInt(GetLocalInt(pc,"rw_slot_wait_until")-tick));waiting=JsonArrayInsert(waiting,row);
        }
    }
    json message=RWBase("slot_status",OBJECT_INVALID);message=JsonObjectSet(message,"rows",rows);message=JsonObjectSet(message,"waiting",waiting);RWEmit(message);
}
