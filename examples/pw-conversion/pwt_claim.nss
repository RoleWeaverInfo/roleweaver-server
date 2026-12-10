#include "pwt_inc"
void main()
{
    object pc = GetLastUsedBy();
    if (!GetIsPC(pc)) return;
    int stage = PWTStage(pc);
    if (stage == 0) { SendMessageToPC(pc, "The dispatches are sealed. Speak to Captain Mira first."); return; }
    if (stage == 3) { SendMessageToPC(pc, "You have already returned your dispatches to Mira."); return; }
    object bandit = GetObjectByTag("pwt_rusk");
    if (GetIsObjectValid(bandit) && !GetIsDead(bandit))
    { SendMessageToPC(pc, "Rusk is guarding the coffer. Deal with him first."); return; }
    if (!GetIsObjectValid(GetItemPossessedBy(pc, "pwt_ledger")))
    {
        object item = CreateItemOnObject("pwt_ledger", pc);
        if (!GetIsObjectValid(item)) return;
    }
    PWTSetStage(pc, 2);
    SendMessageToPC(pc, "You recover a sealed patrol ledger. Return it to Captain Mira.");
}
