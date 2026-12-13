// Original world initialization runs once and retains all native systems.
#include "nwnx_chat"
void main()
{
    ExecuteScript("on_mod_load",GetModule());
    ExecuteScript("rw_tfn_allow",GetModule());
    SetLocalString(GetModule(),"rw_story_context_hook","rw_tfn_story");
    SetLocalString(GetModule(),"rw_native_shop_hook","rw_tfn_shop");
    ExecuteScript("rw_init",GetModule());
    ExecuteScript("rw_tfn_pulse",GetModule());
    NWNX_Chat_RegisterChatScript("rw_tfn_chat");
    SetEventScript(GetModule(),EVENT_SCRIPT_MODULE_ON_NUI_EVENT,"rw_tfn_nui");
}
