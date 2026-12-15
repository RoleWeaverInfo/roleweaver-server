// Run on a disposable copy of the demo with its bridge includes. The actors
// stand in for two players. Simulate module death, respawn and disconnect events.
#include "rw_party"
void Check(int ok,string label)
{
    WriteTimestampedLogEntry("RW_HOME_TEST "+(ok?"PASS ":"FAIL ")+label);
}
object Actor()
{
    object n=CreateObject(OBJECT_TYPE_CREATURE,"rw_base",GetLocation(GetObjectByTag("rw_arr_cave")));
    SetAILevel(n,AI_LEVEL_VERY_HIGH);
    SetEventScript(n,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT,"");
    return n;
}
object Hire(object owner,string id,string waypoint)
{
    object n=Actor();
    SetLocalString(n,"rw_source","dm_persistent");
    RWBind(n,id,OBJECT_INVALID);
    SetLocalLocation(n,"rw_party_home",GetLocation(GetObjectByTag(waypoint)));
    SetLocalString(n,"rw_mode","auto");
    AddHenchman(owner,n);
    SetLocalObject(n,"rw_recruit_owner",owner);
    SetLocalInt(n,"rw_recruited",TRUE);
    SetLocalInt(n,"rw_recruit_stock_ai",TRUE);
    SetEventScript(n,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT,"nw_ch_ac1");
    Check(GetMaster(n)==owner && RWFind(id)==n,id+" hired");
    return n;
}
void Verify(object n,object detached,object item,object other,object peer)
{
    RWPartyWatch(n,65);
    RWPartyWatch(detached,65);
    int i;
    for(i=2;i<6;i++)
    {
        object extra=GetLocalObject(GetModule(),"rw_slot_"+IntToString(i));
        RWPartyWatch(extra,65);
        location home=GetLocalLocation(extra,"rw_party_home");
        Check(!GetLocalInt(extra,"rw_recruited") && !GetIsObjectValid(GetMaster(extra))
            && GetArea(extra)==GetAreaFromLocation(home)
            && GetDistanceBetweenLocations(GetLocation(extra),home)<2.0,"extra recruit returned "+IntToString(i));
    }
    Check(GetArea(n)==GetArea(GetObjectByTag("rw_arr_hall_w"))
        && GetDistanceBetween(n,GetObjectByTag("rw_arr_hall_w"))<2.0,"first recruit home");
    Check(GetArea(detached)==GetArea(GetObjectByTag("rw_arr_forest"))
        && GetDistanceBetween(detached,GetObjectByTag("rw_arr_forest"))<2.0,"auto-detached recruit home");
    Check(!GetIsObjectValid(GetMaster(n)) && !GetLocalInt(n,"rw_recruited")
        && !GetLocalInt(n,"rw_party_return") && !GetLocalInt(detached,"rw_recruited")
        && GetEventScript(n,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT)=="nw_c2_default1","released and available");
    Check(RWFind("first")==n && GetIsObjectValid(item) && GetItemPossessor(item)==n,"same actor and inventory");
    Check(!GetLocalInt(n,"rwo_busy") && GetLocalString(n,"rw_enc_chat_event")=="","pending orders cancelled");
    Check(GetMaster(peer)==other && GetLocalInt(peer,"rw_recruited") && !GetLocalInt(peer,"rw_party_return"),"unrelated party intact");
    RemoveHenchman(other,peer);
    RWPartyWatch(peer,66);
    Check(!GetLocalInt(peer,"rw_recruited") && GetArea(peer)==GetArea(other),"ordinary dismissal stays put");
    object newOwner=CreateObject(OBJECT_TYPE_CREATURE,"rw_base",GetLocation(n));
    AddHenchman(newOwner,n);
    Check(GetMaster(n)==newOwner,"can rejoin a party");
    WriteTimestampedLogEntry("RW_HOME_TEST FINISHED");
}
void Fall(object owner)
{
    ApplyEffectToObject(DURATION_TYPE_INSTANT,EffectDeath(FALSE,FALSE),owner);
    RWPartyFallen(owner);
    Check(GetIsDead(owner),"owner is down");
}
void Raise(object owner)
{
    ApplyEffectToObject(DURATION_TYPE_INSTANT,EffectResurrection(),owner);
    ApplyEffectToObject(DURATION_TYPE_INSTANT,EffectHeal(GetMaxHitPoints(owner)),owner);
    Check(!GetIsDead(owner),"owner raised");
}
void CheckRespawn(object owner,object n,object detached,object item,object other,object peer)
{
    object followed=RWFind("fourth");

    Check(GetArea(owner)==GetArea(followed) && GetArea(n)!=GetArea(owner),"mixed respawn destinations");
    Check(!RWPartyWatch(n,50) && !RWPartyWatch(detached,50) && !RWPartyWatch(followed,50),"allow travel");
    Check(!RWPartyWatch(n,54) && !RWPartyWatch(followed,54)
        && GetLocalInt(n,"rw_party_fallen")==2 && !GetLocalInt(followed,"rw_party_fallen"),"allow delayed companions");
    Check(RWPartyWatch(n,58),"left-behind recruit goes home");
    Check(RWPartyWatch(detached,58),"detached recruit goes home");
    Check(!RWPartyWatch(followed,59) && RWPartyListed(followed,owner),"follower stays in party");
    Check(!RWPartyWatch(peer,59),"unrelated recruit active");
    // Now disconnect while dead. All four remaining recruits should go home.
    Fall(owner);
    Check(!RWPartyWatch(followed,60) && RWPartyListed(followed,owner),"second death keeps follower");
    RWPartyDisconnect(owner);
    int i;
    for(i=2;i<6;i++)
    {
        object extra=GetLocalObject(GetModule(),"rw_slot_"+IntToString(i));
        Check(GetLocalInt(extra,"rw_party_return")==1 && !GetLocalInt(extra,"rw_party_until")
            && RWPartyWatch(extra,61),"dead disconnect bypasses reservation");
    }
    DelayCommand(1.5,Verify(n,detached,item,other,peer));
}

void Begin()
{
    object m=GetModule();
    SetLocalInt(m,"rw_allow_persistent_spawn",TRUE);
    SetMaxHenchmen(6);
    object owner=Actor(),other=Actor();
    SetEventScript(owner,EVENT_SCRIPT_CREATURE_ON_DEATH,"");
    SetPlotFlag(owner,FALSE);
    SetImmortal(owner,FALSE);
    AssignCommand(owner,SetIsDestroyable(FALSE,FALSE,FALSE));
    object n=Hire(owner,"first","rw_arr_hall_w");
    object detached=Hire(owner,"second","rw_arr_forest");
    Hire(owner,"fourth","rw_rob_stage");
    Hire(owner,"fifth","rw_rob_left");
    Hire(owner,"sixth","rw_rob_right");
    Hire(owner,"seventh","rw_rob_retreat");
    object peer=Hire(other,"third","rw_arr_hall_e");
    object item=CreateItemOnObject("nw_it_mpotion001",n);
    SetLocalInt(n,"rwo_busy",1);
    SetLocalString(n,"rw_enc_chat_event","old");
    Fall(owner);
    Check(!RWPartyWatch(n,10) && !RWPartyWatch(n,40)
        && !GetLocalInt(n,"rw_party_return") && RWPartyListed(n,owner)
        && GetLocalInt(n,"rwo_busy"),"no timer on waiting for help");
    Raise(owner);
    Check(!RWPartyWatch(n,41) && !GetLocalInt(n,"rw_party_fallen")
        && RWPartyListed(n,owner),"revival keeps the original party");
    Fall(owner);
    RemoveHenchman(owner,detached);
    Check(!RWPartyWatch(detached,42) && GetLocalInt(detached,"rw_recruited"),"hold temporarily detached recruit");
    RWPartyFallen(owner,TRUE);
    Check(!RWPartyWatch(n,43) && !GetLocalInt(n,"rw_party_arrival_by"),"do not start travel time while dead");
    Raise(owner);
    location dest=GetLocation(GetObjectByTag("rw_arr_hall_e"));
    AssignCommand(owner,ClearAllActions(TRUE));
    AssignCommand(owner,JumpToLocation(dest));
    // NWN automatically brings attached henchmen through JumpToLocation.
    // Separate one attached recruit to simulate a PW that leaves it behind.
    AssignCommand(n,DelayCommand(1.0,JumpToLocation(GetLocation(GetObjectByTag("rw_arr_cave")))));
    DelayCommand(2.0,CheckRespawn(owner,n,detached,item,other,peer));
}
void main(){DelayCommand(2.0,Begin());}
