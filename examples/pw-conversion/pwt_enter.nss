#include "pwt_inc"
void main()
{
    object pc = GetEnteringObject();
    if (!GetIsPC(pc) || GetIsDM(pc)) return;
    int stage = PWTStage(pc);
    if (stage > 0) AddJournalQuestEntry("pwt_ledger", stage * 10, pc, FALSE, FALSE, TRUE);
    // One starter purse per character/database, rather than one per login.
    if (!GetCampaignInt(PWT_DB, "purse", pc))
    {
        SetCampaignInt(PWT_DB, "purse", 1, pc);
        GiveGoldToCreature(pc, 75);
        ExportSingleCharacter(pc);
    }
    SendMessageToPC(pc, "Welcome to Briarford Watch. Speak to Captain Mira; Oren sells supplies. Recommended level: 3.");
}
