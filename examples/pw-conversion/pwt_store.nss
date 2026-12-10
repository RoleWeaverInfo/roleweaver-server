void main()
{
    object pc = GetPCSpeaker();
    object store = GetObjectByTag("pwt_store");
    if (GetIsPC(pc) && GetIsObjectValid(store)) OpenStore(store, pc);
}
