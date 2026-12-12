// Named public conversation with someone else's familiar. Never owner actions.
#include "rw_companion"
int RWCPGuestReady(object pc,object familiar)
{
    object owner=GetMaster(familiar);
    return GetLocalInt(GetModule(),"rw_cp_social") && GetIsPC(pc) && !GetIsDM(pc)
        && pc!=owner && !GetIsDMPossessed(pc) && !GetIsPossessedFamiliar(pc)
        && !GetIsDead(pc) && !GetIsInCombat(pc) && !IsInConversation(pc)
        && RWCPReady(owner,familiar) && GetArea(pc)==GetArea(familiar)
        && GetDistanceBetween(pc,familiar)<=RWHearingRange() && LineOfSightObject(pc,familiar);
}
int RWCPGuestChat(object pc,string text)
{
    string exact=RWTrimAddress(text), address=RWAddress(text);
    if(exact=="bye" || exact=="goodbye" || exact=="farewell" || exact=="/rw end")
    {DeleteLocalObject(pc,"rw_cpg_target");return FALSE;}
    if(GetStringLeft(exact,1)=="/" || GetStringLeft(exact,1)=="!" || GetStringLeft(exact,2)=="((" || GetStringLength(text)>1000)return FALSE;
    object target=OBJECT_INVALID;int matches=0,best=0,scanned=0;
    object obj=GetFirstObjectInArea(GetArea(pc));
    while(GetIsObjectValid(obj) && scanned<512)
    {
        if(obj!=pc && GetObjectType(obj)==OBJECT_TYPE_CREATURE && GetDistanceBetween(pc,obj)<=RWHearingRange())
        {
            int score=RWNameMatch(address,exact,obj,RWTrNameAlias(pc,obj));
            if(score>best){best=score;matches=1;target=obj;}else if(score>0 && score==best)matches++;
        }
        obj=GetNextObjectInArea(GetArea(pc));scanned++;
    }
    if(best>0 && (matches!=1 || !RWCPGuestReady(pc,target)))
    {DeleteLocalObject(pc,"rw_cpg_target");return FALSE;}
    if(best==0)
    {
        if(address!="" && FindSubString(text,":")>=0){DeleteLocalObject(pc,"rw_cpg_target");return FALSE;}
        target=GetLocalObject(pc,"rw_cpg_target");
        if(GetLocalInt(pc,"rw_cpg_until")<GetLocalInt(GetModule(),"rw_tick")
            || GetLocalObject(pc,"rw_cpg_area")!=GetArea(pc) || GetDistanceBetween(pc,target)>RWCloseRange())return FALSE;
    }
    if(!RWCPGuestReady(pc,target))return FALSE;
    object owner=GetMaster(target);
    // The owner's conversation or a directed errand has priority.
    if(GetLocalInt(owner,"rw_cp_owner_pending")>GetLocalInt(GetModule(),"rw_tick") || GetLocalString(target,"rw_cpv_phase")!="")
    {SendMessageToPC(pc,"The companion is busy with its owner. Try again shortly.");return TRUE;}
    RWCPTick(owner);RWCPInvalidate(owner);RWEndTalk(pc);RWCPEndTalk(pc);
    SetLocalObject(pc,"rw_cpg_target",target);SetLocalObject(pc,"rw_cpg_area",GetArea(pc));
    SetLocalInt(pc,"rw_cpg_until",GetLocalInt(GetModule(),"rw_tick")+RWTalkTimeout());
    SetLocalString(pc,"rw_cpg_token",GetLocalString(owner,"rw_cp_token"));
    json e=RWCPEvent("companion_chat",owner,target);
    e=JsonObjectSet(e,"guest",JsonInt(1));e=JsonObjectSet(e,"listener",JsonString(ObjectToString(pc)));
    e=JsonObjectSet(e,"speaker",JsonString(RWCPOwnerKey(pc)));e=JsonObjectSet(e,"text",JsonString(text));
    e=JsonObjectSet(e,"companion_preferences",RWCPPreferences(owner));e=JsonObjectSet(e,"companion_preferences_protocol",JsonInt(2));
    RWEmit(e);return TRUE;
}
