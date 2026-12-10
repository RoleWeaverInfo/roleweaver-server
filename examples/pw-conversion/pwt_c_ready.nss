#include "pwt_inc"
int StartingConditional()
{
    object pc = GetPCSpeaker();
    return PWTStage(pc) == 2 && GetIsObjectValid(GetItemPossessedBy(pc, "pwt_ledger"));
}
