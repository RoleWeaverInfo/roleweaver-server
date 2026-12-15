// Disposable demo only. Report after the slot refresh at the end of tick six.
void Report()
{
    object m=GetModule();
    int tick=GetLocalInt(m,"rw_tick");
    if(tick<6 || (tick==6 && GetLocalInt(m,"test_refresh")<6))
    {
        int waits=GetLocalInt(m,"test_waits")+1;
        if(waits>400)
        {
            WriteTimestampedLogEntry("RW_TICK_TEST FAIL timed out");
            return;
        }
        SetLocalInt(m,"test_waits",waits);
        DelayCommand(0.05,Report());
        return;
    }
    object n=GetLocalObject(m,"rw_slot_0");
    int states=GetLocalInt(m,"test_state");
    int rows=JsonGetLength(JsonParse(GetLocalString(n,"rw_perception_rows")));
    int commands=GetLocalInt(m,"test_ack");
    int hello=GetLocalInt(m,"test_hello");
    int reads=GetLocalInt(m,"test_reads");
    WriteTimestampedLogEntry("RW_TICK_TEST heartbeat="+IntToString(hello)+" tick="+IntToString(tick)
        +" states="+IntToString(states)+" rows="+IntToString(rows)
        +" commands="+IntToString(commands)+" reads="+IntToString(reads));
    // One interrupted actor. Odd ticks have a full queue, even ticks an empty one.
    if(tick!=6 || hello!=6 || states!=191 || rows<150 || commands!=48 || reads!=51
        || GetLocalInt(m,"test_slot_status")!=1 || GetLocalInt(m,"test_refresh")!=6)
        WriteTimestampedLogEntry("RW_TICK_TEST FAIL");
    WriteTimestampedLogEntry("RW_TICK_TEST FINISHED");
}

void Populate()
{
    object m=GetModule();
    location point=GetLocation(GetObjectByTag("rw_arr_forest"));
    string chest=GetResRef(GetObjectByTag("rq_testchest"));
    int i;
    for(i=0;i<200;i++)
    {
        vector pos=GetPositionFromLocation(point)+Vector(IntToFloat(i%16-8)*0.50,IntToFloat(i/16-6)*0.50,0.0);
        location p=Location(GetAreaFromLocation(point),pos,0.0);
        if(i>=32)
        {
            CreateObject(OBJECT_TYPE_PLACEABLE,chest,p,FALSE,"crowd");
            continue;
        }
        object n=CreateObject(OBJECT_TYPE_CREATURE,"rw_base",p);
        SetEventScript(n,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT,"");
        string id="s"+IntToString(i);
        SetLocalString(n,"rw_id",id);
        SetLocalInt(n,"rw_slot_index",i);
        SetLocalObject(m,"rw_npc_"+id,n);
        SetLocalObject(m,"rw_slot_"+IntToString(i),n);
    }
    SetLocalInt(m,"rw_count",32);
    DelayCommand(1.0,ExecuteScript("rw_tick",m));
    DelayCommand(6.0,Report());
}

void main()
{
    DelayCommand(0.3,Populate());
}
