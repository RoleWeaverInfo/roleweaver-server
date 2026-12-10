#include "pwt_inc"
void main()
{
    object pc = GetPCSpeaker();
    // The dialogue action parameter must survive conversion's action wrapper.
    if (!GetIsPC(pc) || GetScriptParam("quest") != "pwt_ledger") return;
    if (PWTStage(pc) == 0) PWTSetStage(pc, 1);
}
