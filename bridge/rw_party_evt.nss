#include "rw_party"

void main()
{
    object pc=NuiGetEventPlayer();
    int token=NuiGetEventWindow();
    if(token<=0 || token!=GetLocalInt(pc,"rw_party_token"))return;
    if(NuiGetEventType()=="close")
    {
        DeleteLocalInt(pc,"rw_party_token");
        RWPartyClear(pc);
        return;
    }
    if(NuiGetEventType()!="click" || NuiGetWindowId(pc,token)!="rwpartyconfirm")return;
    if(NuiGetEventElement()=="cancel"){RWPartyClear(pc);return;}
    if(NuiGetEventElement()!="yes")return;
    object npc=GetLocalObject(pc,"rw_party_candidate");
    string offer=GetLocalString(pc,"rw_party_offer");
    if(offer=="" || !RWPartyCurrent(npc,pc,GetLocalString(pc,"rw_party_turn"),GetLocalString(pc,"rw_party_action")))
    {
        RWPartyClear(pc);
        SendMessageToPC(pc,"The invitation is no longer available. Stand nearby and ask again.");
        return;
    }
    DeleteLocalInt(pc,"rw_party_token");
    NuiDestroy(pc,token);
    SetLocalInt(pc,"rw_party_confirmed",TRUE);
    json e=RWBase("party_confirm",npc);
    e=JsonObjectSet(e,"listener",JsonString(ObjectToString(pc)));
    e=JsonObjectSet(e,"offer",JsonString(offer));
    RWEmit(e);
    AssignCommand(GetModule(),DelayCommand(8.0,RWPartyTimeout(pc,offer,TRUE)));
}
