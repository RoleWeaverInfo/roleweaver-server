void main()
{
    object pc = GetLastRespawnButtonPresser();
    if (!GetIsPC(pc)) return;
    ApplyEffectToObject(DURATION_TYPE_INSTANT, EffectResurrection(), pc);
    ApplyEffectToObject(DURATION_TYPE_INSTANT, EffectHeal(GetMaxHitPoints(pc)), pc);
    AssignCommand(pc, JumpToLocation(GetLocation(GetWaypointByTag("pwt_start"))));
}
