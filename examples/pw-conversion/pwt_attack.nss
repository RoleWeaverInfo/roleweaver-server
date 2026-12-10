void main()
{
    object pc = GetPCSpeaker();
    if (GetIsPC(pc))
    {
        SetIsTemporaryEnemy(pc, OBJECT_SELF, FALSE);
        DelayCommand(0.5, ActionAttack(pc));
    }
}
