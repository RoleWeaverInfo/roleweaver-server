#include "pwt_inc"
int StartingConditional()
{
    int stage = PWTStage(GetPCSpeaker());
    return stage == 1 || stage == 2;
}
