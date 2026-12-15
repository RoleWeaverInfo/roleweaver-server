// Run only in a disposable demo. As in party_return_native.nss the PCs are
// stand-in creatures. Replace RWPartyOnline with the lookup below in the
// test copy of rw_party.nss, and count RWEmit locally instead of using Redis.
// object pc=GetLocalObject(GetModule(),"test_pc");
// if(GetIsObjectValid(pc) && GetLocalString(pc,"test_identity")==identity)return pc;
// return OBJECT_INVALID;
#include "rw_party"

void Check(int ok,string label)
{
    WriteTimestampedLogEntry("RW_REJOIN_TEST "+(ok?"PASS ":"FAIL ")+label);
}

object Actor()
{
    object n=CreateObject(OBJECT_TYPE_CREATURE,"rw_base",GetLocation(GetObjectByTag("rw_arr_cave")));
    SetAILevel(n,AI_LEVEL_VERY_HIGH);
    SetEventScript(n,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT,"");
    return n;
}

object Hire(object owner,string id)
{
    object n=Actor();
    SetLocalString(n,"rw_source","dm_persistent");
    RWBind(n,id,OBJECT_INVALID);
    SetLocalLocation(n,"rw_party_home",GetLocation(GetObjectByTag("rw_arr_forest")));
    SetLocalString(n,"rw_mode","auto");
    AddHenchman(owner,n);
    SetLocalObject(n,"rw_recruit_owner",owner);
    SetLocalInt(n,"rw_recruited",TRUE);
    SetLocalString(n,"rw_party_identity",GetLocalString(owner,"test_identity"));
    return n;
}

void WatchAll(int tick)
{
    int i;
    for(i=0;i<6;i++)
        RWPartyWatch(GetLocalObject(GetModule(),"rw_slot_"+IntToString(i)),tick);
}

void Returned(object n)
{
    RWPartyWatch(n,705);
    Check(!GetLocalInt(n,"rw_recruited") && !GetIsObjectValid(GetMaster(n))
        && GetDistanceBetween(n,GetObjectByTag("rw_arr_forest"))<2.0
        && GetLocalString(n,"rw_party_identity")=="","reservation expired at home");
    WriteTimestampedLogEntry("RW_REJOIN_TEST FINISHED");
}

void Begin()
{
    object m=GetModule(),before=Actor(),after=Actor(),other=Actor();
    SetLocalInt(m,"rw_cp_enabled",TRUE);
    SetLocalInt(m,"rw_tick",10);
    SetLocalString(before,"test_identity","account:character-a");
    SetLocalString(after,"test_identity","account:character-a");
    SetLocalString(other,"test_identity","account:character-b");
    SetMaxHenchmen(6);
    int i;
    for(i=0;i<6;i++)Hire(before,"guest"+IntToString(i));
    object peer=Hire(other,"unrelated");
    object n=RWFind("guest0");
    object item=CreateItemOnObject("nw_it_mpotion001",n);
    SetLocalInt(n,"rwo_busy",1);
    SetLocalString(n,"rw_enc_chat_event","old");
    int epoch=GetLocalInt(n,"rw_epoch");
    Check(RWPartyListed(n,before) && RWPartyListed(RWFind("guest5"),before),"initial party listed");
    RemoveHenchman(before,RWFind("guest2"));
    RWPartyDisconnect(before);
    RWPartyDisconnect(before);
    Check(!GetIsObjectValid(GetHenchman(before)) && GetLocalInt(n,"rw_party_until")==610
        && GetLocalInt(n,"rw_epoch")==epoch+1 && !GetLocalInt(n,"rwo_busy")
        && GetLocalString(n,"rw_enc_chat_event")=="","detach once and cancel stale orders");
    Check(RWPartyListed(peer,other) && !GetLocalInt(peer,"rw_party_until"),"other party intact");
    SetLocalObject(m,"test_pc",other);
    WatchAll(15);
    WatchAll(18);
    Check(!GetIsObjectValid(GetMaster(n)) && !GetIsObjectValid(GetHenchman(other,2)),"wrong character excluded");
    SetLocalObject(m,"test_pc",after);
    WatchAll(22);
    Check(!GetIsObjectValid(GetMaster(n)),"give login scripts time");
    object native=Actor();
    AddHenchman(after,native);
    WatchAll(26);
    Check(RWPartyListed(native,after) && !GetIsObjectValid(GetMaster(RWFind("guest5"))),"full roster respected");
    RemoveHenchman(after,native);
    SetLocalInt(after,"rw_party_seen",30);
    WatchAll(30);
    int attached=0;
    for(i=0;i<6;i++)
    {
        object member=RWFind("guest"+IntToString(i));
        if(RWPartyListed(member,after) && GetLocalObject(member,"rw_recruit_owner")==after
            && !GetLocalInt(member,"rw_party_until"))attached++;
    }
    Check(attached==6 && GetItemPossessor(item)==n,"same six on new roster with inventory");
    RemoveHenchman(after,RWFind("guest3"));
    SetLocalInt(after,"rw_party_seen",31);
    RWPartyWatch(RWFind("guest3"),31);
    Check(!GetLocalInt(RWFind("guest3"),"rw_recruited"),"ordinary dismissal is final");
    DeleteLocalObject(m,"test_pc");
    RWPartyWatch(n,100);
    Check(GetLocalInt(n,"rw_party_until")==700 && !GetIsObjectValid(GetMaster(n)),"missed disconnect detected");
    RWPartyWatch(n,701);
    DelayCommand(1.5,Returned(n));
}
void main(){DelayCommand(1.0,Begin());}
