#include "pwt_inc"
void main()
{
    object pc = GetPCSpeaker();
    object ledger = GetItemPossessedBy(pc, "pwt_ledger");
    if (!GetIsPC(pc) || PWTStage(pc) != 2 || !GetIsObjectValid(ledger)) return;
    // Mark complete before granting anything; concurrent/repeated hand-ins fail.
    SetCampaignInt(PWT_DB, "ledger", 3, pc);
    DestroyObject(ledger);
    GiveGoldToCreature(pc, 150);
    GiveXPToCreature(pc, 100);
    PWTSetStage(pc, 3);
    SendMessageToPC(pc, "The Missing Patrol Ledger: 150 gold and 100 XP awarded.");
}
