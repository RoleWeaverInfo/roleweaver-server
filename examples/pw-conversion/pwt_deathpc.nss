void main()
{
    object pc = GetLastPlayerDied();
    if (!GetIsPC(pc)) return;
    DelayCommand(2.0, PopUpDeathGUIPanel(pc, TRUE, TRUE, 0, "Respawn at Briarford Watch to continue testing."));
}
