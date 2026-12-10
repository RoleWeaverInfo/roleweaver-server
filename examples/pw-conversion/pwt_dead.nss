void main()
{
    // Preserve stock death processing. The timer belongs to the module, not the corpse.
    ExecuteScript("nw_c2_default7", OBJECT_SELF);
    AssignCommand(GetModule(), DelayCommand(120.0, ExecuteScript("pwt_respawn", GetModule())));
}
