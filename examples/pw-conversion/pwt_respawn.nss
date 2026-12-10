void main()
{
    object marker = GetWaypointByTag("pwt_rusk_spawn");
    object area = GetArea(marker);
    if (!GetIsObjectValid(area)) return;
    object pc = GetFirstPC();
    while (GetIsObjectValid(pc))
    {
        if (!GetIsDM(pc) && GetArea(pc) == area)
        { DelayCommand(30.0, ExecuteScript("pwt_respawn", GetModule())); return; }
        pc = GetNextPC();
    }
    object old = GetObjectByTag("pwt_rusk");
    if (GetIsObjectValid(old) && !GetIsDead(old)) return;
    if (GetIsObjectValid(old)) DestroyObject(old);
    CreateObject(OBJECT_TYPE_CREATURE, "pwt_rusk", GetLocation(marker));
}
