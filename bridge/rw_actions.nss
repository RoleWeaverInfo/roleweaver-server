#include "rw_inc"
#include "rw_nearby"
#include "rw_inventory"
// Fixed game-side allowlist. Dynamic targets must resolve through the observer map.
int RWActionUniqueArea(object area)
{
    int matches=0; object a=GetFirstArea();
    while(GetIsObjectValid(a)) { if(GetResRef(a)==GetResRef(area) && GetTag(a)==GetTag(area)) matches++; a=GetNextArea(); }
    return matches==1;
}
void RWActionEnd(object npc, string status)
{
    if (GetLocalString(npc,"rw_action_status") != "running" && GetLocalString(npc,"rw_action_status") != "waiting for player") return;
    SetLocalString(npc,"rw_action_status",status);
    if (!GetIsDMPossessed(npc) && !(status=="completed" && GetLocalString(npc,"rw_action_kind")=="sit")) AssignCommand(npc,ClearAllActions(TRUE));
    if (status == "completed") RWPlacement(npc);
}
void RWActionTick(object npc)
{
    if (GetLocalString(npc,"rw_action_status") != "running" && GetLocalString(npc,"rw_action_status") != "waiting for player") return;
    int tick=GetLocalInt(GetModule(),"rw_tick");
    if((GetLocalInt(npc,"rw_action_patrol") || GetLocalInt(npc,"rw_action_village")) && RWHasConversation(npc))
    { RWActionEnd(npc,"interrupted"); return; }
    if(GetLocalInt(npc,"rw_action_village") && (GetArea(npc)!=GetAreaFromLocation(GetLocalLocation(npc,"rw_village_home"))
        || GetDistanceBetweenLocations(GetLocation(npc),GetLocalLocation(npc,"rw_village_home"))>IntToFloat(GetLocalInt(npc,"rw_village_radius"))+1.0))
    {RWActionEnd(npc,"village boundary reached");return;}
    if (GetIsDMPossessed(npc) || GetIsDead(npc) || (GetIsInCombat(npc) && GetLocalString(npc,"rw_action_kind")!="retreat") || GetLocalString(npc,"rw_mode")!="auto"
        || GetLocalInt(npc,"rw_action_epoch")!=GetLocalInt(npc,"rw_epoch"))
        RWActionEnd(npc,"interrupted");
    else if(GetLocalString(npc,"rw_action_kind")=="follow")
    {
        object pc=GetLocalObject(npc,"rw_action_player");
        if(!GetIsObjectValid(pc) || !GetIsPC(pc) || GetIsDead(pc) || GetIsDM(pc) || GetArea(pc)!=GetArea(npc) || GetDistanceBetween(pc,npc)>20.0)
        {RWActionEnd(npc,"player unavailable");return;}
        if(tick>=GetLocalInt(npc,"rw_action_deadline")){RWActionEnd(npc,"completed");return;}
        if(tick>=GetLocalInt(npc,"rw_follow_update") && GetDistanceBetween(pc,npc)>3.0)
        {SetLocalInt(npc,"rw_follow_update",tick+3);AssignCommand(npc,ClearAllActions(TRUE));AssignCommand(npc,ActionMoveToLocation(GetLocation(pc),FALSE));}
    }
    else if(RWInvKind(GetLocalString(npc,"rw_action_kind")))
    { string outcome=RWInvTaskTick(npc); if(outcome!="")RWActionEnd(npc,outcome); }
    else if(RWNearbyKind(GetLocalString(npc,"rw_action_kind")))
    { string outcome=RWNearbyTick(npc); if(outcome!="")RWActionEnd(npc,outcome); }
    else if (GetLocalString(npc,"rw_action_kind")=="village" || GetLocalString(npc,"rw_action_kind")=="retreat" || GetLocalString(npc,"rw_action_kind")=="walk" || GetLocalString(npc,"rw_action_kind")=="home" || GetLocalString(npc,"rw_action_kind")=="lead")
    {
        location dest=GetLocalLocation(npc,"rw_action_destination");
        if(GetLocalString(npc,"rw_action_kind")=="lead")
        {
            object pc=GetLocalObject(npc,"rw_action_player");
            if(!GetIsObjectValid(pc) || GetIsDead(pc) || GetArea(pc)!=GetArea(npc) || GetDistanceBetween(pc,npc)>20.0)
            {RWActionEnd(npc,"player unavailable");return;}
            if(tick>=GetLocalInt(npc,"rw_action_deadline")){RWActionEnd(npc,"timed out");return;}
            if(GetDistanceBetween(pc,npc)>6.0 || !LineOfSightObject(pc,npc))
            {
                if(GetLocalString(npc,"rw_action_status")!="waiting for player")
                {
                    AssignCommand(npc,ClearAllActions(TRUE));SetLocalString(npc,"rw_action_status","waiting for player");
                    SetLocalInt(npc,"rw_action_wait_until",tick+30);
                }
                if(tick>=GetLocalInt(npc,"rw_action_wait_until"))RWActionEnd(npc,"player did not catch up");
                return;
            }
            if(GetLocalString(npc,"rw_action_status")=="waiting for player")
            {SetLocalString(npc,"rw_action_status","running");AssignCommand(npc,ActionMoveToLocation(dest,FALSE));}
        }
        if (GetArea(npc)!=GetAreaFromLocation(dest)) RWActionEnd(npc,"interrupted");
        else if (GetDistanceBetweenLocations(GetLocation(npc),dest)<=1.5) RWActionEnd(npc,"completed");
        else if (tick>=GetLocalInt(npc,"rw_action_deadline")) RWActionEnd(npc,"timed out");
    }
    else if (tick>=GetLocalInt(npc,"rw_action_deadline")) RWActionEnd(npc,"completed");
}
int RWStartAction(object npc,json cmd)
{
    object m=GetModule(); int tick=GetLocalInt(m,"rw_tick");
    string kind=RWS(cmd,"action");
    if(GetLocalInt(npc,"rwo_busy") && kind!="retreat")return FALSE;
    if(RWI(cmd,"patrol") && (kind!="walk" || RWHasConversation(npc))) return FALSE;
    if (RWS(cmd,"world")!=RWWorld() || GetLocalString(npc,"rw_mode")!="auto" || GetIsDMPossessed(npc) || GetIsDead(npc) || (kind!="retreat" && (GetIsInCombat(npc)
        || GetLocalString(npc,"rw_action_status")=="running" || GetLocalString(npc,"rw_action_status")=="waiting for player" || (kind!="shop" && !RWInvKind(kind) && tick<GetLocalInt(npc,"rw_action_next"))))
        || GetStringLength(RWS(cmd,"request"))!=24 || RWS(cmd,"request")==GetLocalString(npc,"rw_action_request")) return FALSE;
    string listener=RWS(cmd,"listener");
    if (listener!="" && (!RWCanHear(StringToObject(listener),npc,RWHearingRange())
        || RWS(cmd,"conversation_revision")!=GetLocalString(m,"rw_talk_revision"))) return FALSE;
    if(GetLocalInt(npc,"rw_combat_active") && GetLocalString(npc,"rw_combat_phase")!="fighting" && kind!="retreat")return FALSE;
    int animation=-1;
    location dest=GetLocation(npc);
    if(RWI(cmd,"village"))
    {
        if(RWHasConversation(npc) || GetIsPC(GetMaster(npc)) || GetLocalInt(npc,"rw_combat_active"))return FALSE;
        json h=JsonObjectGet(cmd,"village_home");int radius=RWI(cmd,"village_radius");object area=GetArea(npc);
        if(radius<2 || radius>12 || RWS(h,"world")!=RWWorld() || RWS(h,"area")!=GetResRef(area) || RWS(h,"area_tag")!=GetTag(area) || !RWActionUniqueArea(area))return FALSE;
        vector hp=Vector(JsonGetFloat(JsonObjectGet(h,"x")),JsonGetFloat(JsonObjectGet(h,"y")),JsonGetFloat(JsonObjectGet(h,"z")));
        location home=Location(area,hp,0.0);
        if(GetDistanceBetweenLocations(GetLocation(npc),home)>IntToFloat(radius)+1.0)return FALSE;
        SetLocalLocation(npc,"rw_village_home",home);SetLocalInt(npc,"rw_village_radius",radius);
    }
    if(kind=="village")
    {
        if(!RWI(cmd,"village"))return FALSE;
        string activity=RWS(cmd,"target");dest=GetLocalLocation(npc,"rw_village_home");
        if(activity=="wander")
        {
            float angle=IntToFloat(Random(360)), radius=IntToFloat(GetLocalInt(npc,"rw_village_radius"));
            vector point=GetPositionFromLocation(dest);float distance=radius*IntToFloat(25+Random(66))/100.0;
            point.x+=cos(angle)*distance;point.y+=sin(angle)*distance;
            // Engine pathfinding owns reachability; blocked walks time out without teleporting.
            dest=Location(GetArea(npc),point,0.0);
        }
        else if(activity=="greet")
        {
            object pc=GetFirstPC(),found=OBJECT_INVALID;
            while(GetIsObjectValid(pc))
            {
                if(!GetIsDM(pc) && !GetIsDMPossessed(pc) && !GetIsDead(pc) && !GetIsInCombat(pc) && GetArea(pc)==GetArea(npc)
                    && GetDistanceBetween(npc,pc)<=5.0 && GetObjectSeen(pc,npc) && LineOfSightObject(npc,pc)
                    && tick>=GetLocalInt(pc,"rw_village_greet_until")) {found=pc;break;}
                pc=GetNextPC();
            }
            if(!GetIsObjectValid(found))return FALSE;
            SetLocalInt(found,"rw_village_greet_until",tick+120);
            kind="gesture";animation=ANIMATION_FIREFORGET_GREETING;
        }
        else if(activity!="home")return FALSE;
    }
    else if(kind=="follow")
    {
        object pc=StringToObject(listener);
        if(RWS(cmd,"target")!="player" || !GetIsObjectValid(pc) || !GetIsPC(pc) || GetIsDM(pc) || GetIsDMPossessed(pc) || GetIsDead(pc) || GetIsEnemy(pc,npc) || !RWCanHear(pc,npc,6.0))return FALSE;
        SetLocalObject(npc,"rw_action_player",pc);
    }
    else if (kind=="retreat" || kind=="walk" || kind=="lead" || kind=="home")
    {
        json d=JsonObjectGet(cmd,"destination"); object area=GetArea(npc);
        if (RWS(d,"world")!=RWWorld() || RWS(d,"id")!=RWS(cmd,"target") || GetResRef(area)!=RWS(d,"area") || GetTag(area)!=RWS(d,"area_tag")) return FALSE;
        if (!RWActionUniqueArea(area) || JsonGetType(JsonObjectGet(d,"x"))!=JsonGetType(JsonFloat(0.0))
            || JsonGetType(JsonObjectGet(d,"y"))!=JsonGetType(JsonFloat(0.0)) || JsonGetType(JsonObjectGet(d,"z"))!=JsonGetType(JsonFloat(0.0))
            || JsonGetType(JsonObjectGet(d,"facing"))!=JsonGetType(JsonFloat(0.0))) return FALSE;
        vector v=Vector(JsonGetFloat(JsonObjectGet(d,"x")),JsonGetFloat(JsonObjectGet(d,"y")),JsonGetFloat(JsonObjectGet(d,"z")));
        dest=Location(area,v,JsonGetFloat(JsonObjectGet(d,"facing")));
        if (GetDistanceBetweenLocations(GetLocation(npc),dest)>40.0) return FALSE;
    }
    else if(RWInvKind(kind))
    {
        if(tick<GetLocalInt(npc,"rw_inventory_next") || !RWInvStart(npc,cmd))return FALSE;
        SetLocalInt(npc,"rw_inventory_next",tick+2);
        if(kind=="exchange")
        {SetLocalString(npc,"rw_action_request",RWS(cmd,"request"));SetLocalString(npc,"rw_action_kind",kind);SetLocalString(npc,"rw_action_status","exchange window opened; awaiting player confirmation");return TRUE;}
    }
    else if(RWNearbyKind(kind))
    { if(!RWNearbyStart(npc,cmd))return FALSE; }
    else if(kind=="shop")
    {
        int ok=FALSE;
        if(GetLocalString(npc,"rw_import_profile")!="")
        {if(RWS(cmd,"target")=="open")ok=RWNativeShopOpen(npc,StringToObject(listener),RWS(cmd,"import_revision"));}
        else
        {
            if(RWS(cmd,"target")=="open")ok=RWShopOpen(npc,StringToObject(listener));
            if(RWS(cmd,"target")=="haggle")ok=RWShopHaggle(npc,StringToObject(listener));
        }
        if(!ok)return FALSE;
        SetLocalString(npc,"rw_action_request",RWS(cmd,"request"));SetLocalString(npc,"rw_action_kind","shop");
        SetLocalString(npc,"rw_action_status","shop opened");return TRUE;
    }
    else if (kind=="gesture")
    {
        if (RWS(cmd,"target")=="greet") animation=ANIMATION_FIREFORGET_GREETING;
        if (RWS(cmd,"target")=="bow") animation=ANIMATION_FIREFORGET_BOW;
        if (RWS(cmd,"target")=="salute") animation=ANIMATION_FIREFORGET_SALUTE;
        if (animation<0) return FALSE;
    }
    else return FALSE;
    if(kind=="lead")
    {
        object pc=StringToObject(listener);
        if(!GetIsObjectValid(pc) || !GetIsPC(pc) || GetIsDM(pc) || GetIsDMPossessed(pc) || GetIsDead(pc) || !RWCanHear(pc,npc,6.0))return FALSE;
        SetLocalObject(npc,"rw_action_player",pc);
    }
    if(kind=="retreat")RWCombatRelease(npc);
    if(RWI(cmd,"village") && RWNearbyKind(kind))
    {
        object target=GetLocalObject(npc,"rw_nearby_target");
        if(GetDistanceBetweenLocations(GetLocation(target),GetLocalLocation(npc,"rw_village_home"))>IntToFloat(GetLocalInt(npc,"rw_village_radius")))return FALSE;
    }
    SetLocalInt(npc,"rw_action_village",RWI(cmd,"village"));
    SetLocalString(npc,"rw_action_request",RWS(cmd,"request"));
    SetLocalInt(npc,"rw_action_patrol",RWI(cmd,"patrol"));
    SetLocalString(npc,"rw_action_status","running");
    SetLocalString(npc,"rw_action_kind",kind);
    SetLocalInt(npc,"rw_action_epoch",GetLocalInt(npc,"rw_epoch"));
    SetLocalInt(npc,"rw_action_next",tick+((RWI(cmd,"village") && RWI(cmd,"village_delay")==5)?5:20));
    SetLocalInt(npc,"rw_action_deadline",tick+3);
    AssignCommand(npc,ClearAllActions(TRUE));
    if(kind=="follow")
    {
        SetLocalInt(npc,"rw_action_deadline",tick+120);
        AssignCommand(npc,ActionMoveToLocation(GetLocation(GetLocalObject(npc,"rw_action_player")),FALSE));
    }
    else if (kind=="village" || kind=="retreat" || kind=="walk" || kind=="lead" || kind=="home")
    {
        SetLocalLocation(npc,"rw_action_destination",dest);
        SetLocalInt(npc,"rw_action_deadline",tick+30);
        if(kind=="lead")SetLocalInt(npc,"rw_action_deadline",tick+120);
        AssignCommand(npc,ActionMoveToLocation(dest,kind=="retreat"));
    }
    else if(RWNearbyKind(kind))
    {
        SetLocalInt(npc,"rw_action_deadline",tick+30);
        AssignCommand(npc,ActionMoveToObject(GetLocalObject(npc,"rw_nearby_target"),FALSE,1.5));
    }
    else if(RWInvKind(kind))
    {
        SetLocalInt(npc,"rw_action_deadline",tick+120);
        AssignCommand(npc,ActionMoveToObject(GetLocalObject(npc,"rw_inventory_target"),FALSE,1.5));
    }
    else AssignCommand(npc,ActionPlayAnimation(animation,1.0,1.0));
    return TRUE;
}
void RWCaptureAction(json cmd)
{
    object m=GetModule(); int tick=GetLocalInt(m,"rw_tick");
    json result=RWBase("action_capture",OBJECT_INVALID);
    result=JsonObjectSet(result,"request",JsonString(RWS(cmd,"request")));
    int ok=FALSE;
    if (GetLocalInt(m,"rw_allow_dm_spawn") && RWS(cmd,"world")==RWWorld() && RWS(cmd,"session")==GetLocalString(m,"rw_session")
        && RWI(cmd,"expires")>=tick && RWI(cmd,"expires")<=tick+5)
    {
        object dm=StringToObject(RWS(cmd,"dm")); object area=GetArea(dm);
        if (GetIsObjectValid(dm) && GetIsDM(dm) && !GetIsDMPossessed(dm) && GetIsObjectValid(area)
            && GetLocalString(dm,"rw_dm_token")==RWS(cmd,"token"))
        {
            if(RWActionUniqueArea(area) && GetTag(area)!="")
            {
                vector p=GetPosition(dm);
                result=JsonObjectSet(result,"area",JsonString(GetResRef(area)));
                result=JsonObjectSet(result,"area_tag",JsonString(GetTag(area)));
                result=JsonObjectSet(result,"x",JsonFloat(p.x));result=JsonObjectSet(result,"y",JsonFloat(p.y));result=JsonObjectSet(result,"z",JsonFloat(p.z));
                result=JsonObjectSet(result,"facing",JsonFloat(GetFacing(dm)));ok=TRUE;
            }
        }
    }
    result=JsonObjectSet(result,"ok",JsonInt(ok));RWEmit(result);
}
