#include "rw_inc"
#include "nwnx_chat"
#include "nwnx_events"
void main()
{
    object m = GetModule();
    if (GetLocalInt(m, "rw_started")) return;
    SetLocalInt(m, "rw_started", 1);
    SetLocalString(m, "rw_session", IntToString(Random(2000000000)) + "_" + IntToString(Random(2000000000)));
    if (RW_REGISTERS_CHAT) NWNX_Chat_RegisterChatScript("rw_chat");
    NWNX_Events_SubscribeEvent("NWNX_ON_DM_POSSESS_BEFORE", "rw_possess");
    NWNX_Events_SubscribeEvent("NWNX_ON_DM_POSSESS_FULL_POWER_BEFORE", "rw_possess");
    NWNX_Events_SubscribeEvent("NWNX_ON_STORE_REQUEST_BUY_BEFORE","rw_shop_evt");
    NWNX_Events_SubscribeEvent("NWNX_ON_STORE_REQUEST_BUY_AFTER","rw_shop_evt");
    NWNX_Events_SubscribeEvent("NWNX_ON_STORE_REQUEST_SELL_BEFORE","rw_shop_evt");
    NWNX_Events_SubscribeEvent("NWNX_ON_STORE_REQUEST_SELL_AFTER","rw_shop_evt");
    NWNX_Events_SubscribeEvent("NWNX_ON_EXAMINE_OBJECT_BEFORE", "rw_tr_event");
    NWNX_Events_SubscribeEvent("NWNX_ON_CLIENT_DISCONNECT_BEFORE", "rw_tr_event");
    // Observe death and the player's Respawn choice without replacing world scripts.
    NWNX_Events_SubscribeEvent("NWNX_ON_RUN_EVENT_SCRIPT_BEFORE","rw_party_death");
    NWNX_Events_AddIDToWhitelist("NWNX_ON_RUN_EVENT_SCRIPT",EVENT_SCRIPT_MODULE_ON_PLAYER_DEATH);
    NWNX_Events_AddIDToWhitelist("NWNX_ON_RUN_EVENT_SCRIPT",EVENT_SCRIPT_MODULE_ON_RESPAWN_BUTTON_PRESSED);
    NWNX_Events_SubscribeEvent("NWNX_ON_ADD_ASSOCIATE_AFTER", "rw_cp_event");
    NWNX_Events_SubscribeEvent("NWNX_ON_REMOVE_ASSOCIATE_BEFORE", "rw_cp_event");
    NWNX_Events_SubscribeEvent("NWNX_ON_POSSESS_FAMILIAR_BEFORE", "rw_cp_event");
    NWNX_Events_SubscribeEvent("NWNX_ON_UNPOSSESS_FAMILIAR_BEFORE", "rw_cp_event");
    NWNX_Events_SubscribeEvent("NWNX_ON_CLIENT_DISCONNECT_BEFORE", "rw_cp_event");
    NWNX_Events_SubscribeEvent("NWNX_ON_INVENTORY_ADD_ITEM_AFTER", "rw_cp_save");
    NWNX_Events_SubscribeEvent("NWNX_ON_INVENTORY_REMOVE_ITEM_AFTER", "rw_cp_save");
    ExecuteScript("rw_tick", m);
    WriteTimestampedLogEntry("ROLEWEAVER: bridge initialized; NPCs require explicit DM binding and resume.");
}
