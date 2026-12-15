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
int RWFieldTarget(object n,object o)
{
    if(!RWFieldEnabled() || !RWFieldVisible(n,o) || GetPlotFlag(o))return FALSE;
    if(GetObjectType(o)==OBJECT_TYPE_TRIGGER)
        return GetIsTrapped(o) && GetTrapActive(o) && GetTrapDetectedBy(o,n);
    if(GetObjectType(o)==OBJECT_TYPE_DOOR)return !GetIsObjectValid(GetTransitionTarget(o));
    if(GetObjectType(o)!=OBJECT_TYPE_PLACEABLE || !GetHasInventory(o) || !GetUseableFlag(o))return FALSE;
    // An explicit container list always narrows access, including party orders.
    json tags=JsonParse(GetLocalString(GetModule(),"rw_cpi_containers"));int i;
    for(i=0;i<JsonGetLength(tags);i++)
        if(GetTag(o)!="" && JsonGetString(JsonArrayGet(tags,i))==GetTag(o))return TRUE;
    return JsonGetType(tags)==JSON_TYPE_ARRAY && JsonGetLength(tags)==0;
}
int RWFieldPlain(object box)
{
    return GetObjectType(box)==OBJECT_TYPE_PLACEABLE
        && GetEventScript(box,EVENT_SCRIPT_PLACEABLE_ON_OPEN)==""
        && GetEventScript(box,EVENT_SCRIPT_PLACEABLE_ON_USED)==""
        && GetEventScript(box,EVENT_SCRIPT_PLACEABLE_ON_INVENTORYDISTURBED)=="";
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
        if(!RWFieldKnownTrap(n,pc,o))return "I can't safely work on that one.";
        if(verb!="disarm")return "It's trapped. Shall I try to disarm it first?";
        if(!GetTrapDisarmable(o) || !GetTrapDetectedBy(o,n) || GetSkillRank(SKILL_DISABLE_TRAP,n,TRUE)<1)
            return "I can't disarm that trap.";
        if(phase==0)
        {
            SetLocalInt(n,"rw_field_phase",1);SetLocalInt(n,"rw_field_at",tick);
            AssignCommand(n,ClearAllActions(TRUE));AssignCommand(n,ActionUseSkill(SKILL_DISABLE_TRAP,o));
        }
        return elapsed>=10 && phase==1?"I couldn't disarm it. Stand clear.":"";
    }
    if(GetObjectType(o)==OBJECT_TYPE_TRIGGER)return "I'll leave that alone.";
    if(verb=="disarm")return "There's no active trap there now.";
    if(GetLocked(o))
    {
        if(GetLockKeyRequired(o) || !GetLockLockable(o))return "That lock needs a key.";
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
    if(GetIsOpen(o))return "open";
    if(phase==3)return elapsed>=6?"It didn't open. You may have to try it yourself.":"";
    SetLocalInt(n,"rw_field_phase",3);SetLocalInt(n,"rw_field_at",tick);
    if(GetObjectType(o)==OBJECT_TYPE_DOOR)
    {
        AssignCommand(n,ClearAllActions(TRUE));AssignCommand(n,ActionOpenDoor(o));
    }
    else if(RWFieldPlain(o))AssignCommand(o,ActionPlayAnimation(ANIMATION_PLACEABLE_OPEN));
    else
    {
        // Scripted treasure can depend on the actual player. NPC interaction
        // alone does not open a loot window. Never force the window or move a
        // distant player. Use normal interaction only for an idle, adjacent PC.
        if(GetDistanceBetween(pc,o)>2.0 || !LineOfSightObject(pc,o) || GetCurrentAction(pc)!=ACTION_INVALID
            || IsInConversation(pc) || GetEventScript(o,EVENT_SCRIPT_PLACEABLE_ON_USED)!="")
            return "It's unlocked. You'll need to open it yourself.";
        AssignCommand(pc,ActionInteractObject(o));
    }
    return "";
}
