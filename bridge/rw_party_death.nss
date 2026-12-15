// Observe player choices before the PW handles them. The actor tick waits
// for the result, including delayed resurrection and area transitions.
#include "nwnx_events"
#include "rw_party"
void main()
{
    if(OBJECT_SELF!=GetModule())return;
    int eventType=StringToInt(NWNX_Events_GetEventData("EVENT_TYPE"));
    int respawn=eventType==EVENT_SCRIPT_MODULE_ON_RESPAWN_BUTTON_PRESSED;
    if(!respawn && eventType!=EVENT_SCRIPT_MODULE_ON_PLAYER_DEATH)return;
    object pc=respawn?GetLastRespawnButtonPresser():GetLastPlayerDied();
    if(GetIsPC(pc) && !GetIsDM(pc) && (!respawn || GetIsDead(pc)))RWPartyFallen(pc,respawn);
}
