void main()
{
    if (GetLocalInt(GetModule(), "pwt_loaded")) return;
    SetLocalInt(GetModule(), "pwt_loaded", TRUE);
    object marker = GetWaypointByTag("pwt_jory_spawn");
    if (GetIsObjectValid(marker) && !GetIsObjectValid(GetObjectByTag("pwt_jory")))
        CreateObject(OBJECT_TYPE_CREATURE, "pwt_jory", GetLocation(marker));
    ExecuteScript("pwt_respawn", GetModule());
}
