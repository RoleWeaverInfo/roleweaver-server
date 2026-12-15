// Observe the PW's death event. The regular bridge tick handles movement
// after the world's own death script runs, even if it revives the PC.
#include "nwnx_events"
#include "rw_party"
void main()
{
    if(OBJECT_SELF!=GetModule() ||
        StringToInt(NWNX_Events_GetEventData("EVENT_TYPE"))!=EVENT_SCRIPT_MODULE_ON_PLAYER_DEATH)return;
    object pc=GetLastPlayerDied();
    if(GetIsPC(pc) && !GetIsDM(pc))RWPartyFallen(pc);
}
