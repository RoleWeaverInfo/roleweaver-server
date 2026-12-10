// Native Briarford Watch quest. No Role Weaver or NWNX dependency.
// Use an isolated server user directory: this database is test-world data.
const string PWT_DB = "BriarfordTestV1";
int PWTStage(object pc) { return GetCampaignInt(PWT_DB, "ledger", pc); }
void PWTSetStage(object pc, int stage)
{
    SetCampaignInt(PWT_DB, "ledger", stage, pc);
    AddJournalQuestEntry("pwt_ledger", stage * 10, pc, FALSE, FALSE, TRUE);
    ExportSingleCharacter(pc);
}
