// Only occupied areas, no scan of the world's creatures and no LLM requests.
void main()
{
    object m=GetModule();int epoch=GetLocalInt(m,"rw_tfn_pulse")+1;
    SetLocalInt(m,"rw_tfn_pulse",epoch);object pc=GetFirstPC();int count=0;
    while(GetIsObjectValid(pc) && count<32)
    {
        count++;object area=GetArea(pc);
        if(!GetIsDM(pc) && GetIsObjectValid(area) && GetLocalInt(area,"rw_tfn_pulse")!=epoch)
        {SetLocalInt(area,"rw_tfn_pulse",epoch);ExecuteScript("rw_tfn_bind",area);}
        pc=GetNextPC();
    }
    DelayCommand(5.0,ExecuteScript("rw_tfn_pulse",m));
}
