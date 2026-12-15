// Shared by party members and familiar errands. Only native skill actions
// may change a lock or a trap. Never substitute a roll or fire a script by hand.
#include "rw_cp_pack"

int RWFieldEnabled()
{
    return GetLocalInt(GetModule(),"rw_cpi_field") && RWCPIEnabled();
}
int RWFieldVisible(object n,object o)
{
    return GetIsObjectValid(o) && !GetLocalInt(o,"rw_no_companion") && GetArea(n)==GetArea(o)
        && GetDistanceBetween(n,o)<=RWCPIRadius() && LineOfSightObject(n,o);
}
// Opt in by script resref. The legacy module local remains independent of
// the service list. Only the nearby player may interact with a scripted chest.
int RWFieldHandler(string hook)
{
    if(hook=="")return FALSE;
    if(GetLocalInt(GetModule(),"rw_party_use_"+hook)==1)return TRUE;
    json handlers=JsonParse(GetLocalString(GetModule(),"rw_cpi_handlers"));int i;
    for(i=0;i<JsonGetLength(handlers);i++)
        if(JsonGetString(JsonArrayGet(handlers,i))==GetStringLowerCase(hook))return TRUE;
    return FALSE;
}
int RWFieldPersonal(object o)
{
    if(GetObjectType(o)!=OBJECT_TYPE_PLACEABLE)return FALSE;
    string used=GetEventScript(o,EVENT_SCRIPT_PLACEABLE_ON_USED);
    string opened=GetEventScript(o,EVENT_SCRIPT_PLACEABLE_ON_OPEN);
    return (used!="" || opened!="") && (used=="" || RWFieldHandler(used))
        && (opened=="" || RWFieldHandler(opened));
}
int RWFieldTarget(object n,object o)
{
    if(!RWFieldEnabled() || !RWFieldVisible(n,o))return FALSE;
    int personal=RWFieldPersonal(o);
    if(GetPlotFlag(o) && !personal)return FALSE;
    if(GetObjectType(o)==OBJECT_TYPE_TRIGGER)
        return GetIsTrapped(o) && GetTrapActive(o) && GetTrapDetectedBy(o,n);
    if(GetObjectType(o)==OBJECT_TYPE_DOOR)return !GetIsObjectValid(GetTransitionTarget(o));
    return GetObjectType(o)==OBJECT_TYPE_PLACEABLE && GetUseableFlag(o)
        && (personal || RWFieldPlain(o)) && RWCPITagAllowed(o);
}
int RWFieldTrap(object o){return GetIsTrapped(o) && GetTrapActive(o);}
int RWFieldKnownTrap(object n,object pc,object o)
{return RWFieldTrap(o) && (GetTrapDetectedBy(o,n) || GetTrapDetectedBy(o,pc));}

object RWFieldTools(object n)
{
    object t=GetFirstItemInInventory(n);int i;
    while(GetIsObjectValid(t) && i<96)
    {
        if(GetBaseItemType(t)==BASE_ITEM_THIEVESTOOLS && !GetLocalInt(t,"rw_no_item_use")
            && !GetPlotFlag(t) && !GetItemCursedFlag(t) && GetIdentified(t))return t;
        t=GetNextItemInInventory(n);i++;
    }
    return OBJECT_INVALID;
}
// One attempt per stage. Empty means pending. A separate result is returned
// only after the engine reports the changed state or the attempt times out.
string RWFieldStep(object n,object pc,object o,string verb)
{
    int tick=GetLocalInt(GetModule(),"rw_tick"),phase=GetLocalInt(n,"rw_field_phase");
    int elapsed=tick-GetLocalInt(n,"rw_field_at");
    if(verb=="disarm" && phase==1 && GetIsObjectValid(o) && !RWFieldTrap(o))
        return "There's no active trap there now.";
    if(!RWFieldTarget(n,o) || (verb!="disarm" && GetDistanceBetween(n,o)>2.5))return "I can't reach it from here.";
    if(RWFieldTrap(o))
    {
        if(phase==1)return elapsed>=10?"I couldn't disarm it. Stand clear.":"";
        int known=RWFieldKnownTrap(n,pc,o);
        if(verb!="disarm")return known?"It's trapped. Shall I try to disarm it first?":"I can't safely work on that one.";
        // The leader can point out an already discovered trap. Otherwise a
        // specific request to check a visible chest needs a real Search roll.
        if(!known && (GetObjectType(o)!=OBJECT_TYPE_PLACEABLE || GetDistanceBetween(n,o)>2.5
            || !GetTrapDetectable(o) || !GetIsSkillSuccessful(n,SKILL_SEARCH,GetTrapDetectDC(o))))
            return "I couldn't find a trap on it.";
        if(!GetTrapDisarmable(o))return "I can't disarm that trap.";
        if(GetSkillRank(SKILL_DISABLE_TRAP,n,TRUE)<1)return "I haven't learned how to disarm traps.";
        if(phase==0)
        {
            SetLocalInt(n,"rw_field_phase",1);SetLocalInt(n,"rw_field_at",tick);
            AssignCommand(n,ClearAllActions(TRUE));AssignCommand(n,ActionUseSkill(SKILL_DISABLE_TRAP,o));
        }
        return "";
    }
    if(GetObjectType(o)==OBJECT_TYPE_TRIGGER)return "I'll leave that alone.";
    if(verb=="disarm")return "I couldn't find a trap on it.";
    if(GetLocked(o))
    {
        // Dynamically locked treasure may not support re-locking. NWN can
        // still resolve Open Lock against its current lock and DC.
        if(GetLockKeyRequired(o) || (!GetLockLockable(o) && !RWFieldPersonal(o)))return "That lock needs a key.";
        if(GetSkillRank(SKILL_OPEN_LOCK,n,TRUE)<1)return "I haven't learned to pick locks.";
        if(phase==0)
        {
            object tools=RWFieldTools(n);
            SetLocalInt(n,"rw_field_phase",2);SetLocalInt(n,"rw_field_at",tick);
            AssignCommand(n,ClearAllActions(TRUE));AssignCommand(n,ActionUseSkill(SKILL_OPEN_LOCK,o,0,tools));
        }
        else if(phase!=2 || elapsed>=10 || (elapsed>=2 && GetCurrentAction(n)==ACTION_INVALID))
            return "I couldn't get the lock to turn.";
        return "";
    }
    if(verb=="unlock")return "It's unlocked.";
    if(RWFieldPersonal(o))
    {
        // Only the opening player can claim personal loot. OnUsed may never
        // mark this object open. Do not force a GUI or inspect any private bag.
        if(phase==4)return "The lock is clear. The contents are yours to check.";
        if(GetDistanceBetween(pc,o)>2.0 || !LineOfSightObject(pc,o))
            return "It's unlocked. Come stand beside the chest and ask me to open it again.";
        if(GetCurrentAction(pc)!=ACTION_INVALID || IsInConversation(pc) || NWNX_Creature_GetIsBartering(pc))
            return "It's unlocked. Finish what you're doing and try opening it.";
        SetLocalInt(n,"rw_field_phase",4);
        AssignCommand(pc,ActionInteractObject(o));return "";
    }
    if(GetIsOpen(o))return "open";
    if(phase==3)return elapsed>=6?"It didn't open. You may have to try it yourself.":"";
    SetLocalInt(n,"rw_field_phase",3);SetLocalInt(n,"rw_field_at",tick);
    if(GetObjectType(o)==OBJECT_TYPE_DOOR)
    {
        AssignCommand(n,ClearAllActions(TRUE));AssignCommand(n,ActionOpenDoor(o));
    }
    else if(RWFieldPlain(o))AssignCommand(o,ActionPlayAnimation(ANIMATION_PLACEABLE_OPEN));
    else return "You'll need to open that yourself.";
    return "";
}
