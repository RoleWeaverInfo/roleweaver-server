void main()
{
    string original=GetLocalString(OBJECT_SELF,"rw_tfn_area_enter");
    if(original!="")ExecuteScript(original,OBJECT_SELF);
    if(GetIsPC(GetEnteringObject()))
    {
        ExecuteScript("rw_tfn_bind",OBJECT_SELF);
        DelayCommand(2.0,ExecuteScript("rw_tfn_bind",OBJECT_SELF));
    }
}
