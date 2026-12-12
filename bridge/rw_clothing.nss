// A one-time fallback after native spawn scripts have had time to equip an NPC.
#include "nwnx_creature"
void RWEnsureClothing(object npc)
{
    if(!GetIsObjectValid(npc) || GetIsPC(npc) || GetIsPC(GetMaster(npc))
        || GetIsDead(npc) || GetIsDMPossessed(npc) || GetIsInCombat(npc)
        || GetLocalInt(npc,"rw_allow_unclothed") || GetLocalInt(npc,"rw_clothing_checked")
        || GetIsObjectValid(GetItemInSlot(INVENTORY_SLOT_CHEST,npc)))return;
    // Static creatures have their own baked-in appearance; never dress animals.
    if(GetStringUpperCase(Get2DAString("appearance","MODELTYPE",GetAppearanceType(npc)))!="P")return;
    SetLocalInt(npc,"rw_clothing_checked",TRUE);
    object item=GetFirstItemInInventory(npc);int scanned=0;
    while(GetIsObjectValid(item) && scanned<128)
    {
        if(GetBaseItemType(item)==BASE_ITEM_ARMOR && !GetItemCursedFlag(item)
            && NWNX_Creature_RunEquip(npc,item,INVENTORY_SLOT_CHEST))return;
        item=GetNextItemInInventory(npc);scanned++;
    }
    string resref=GetLocalString(npc,"rw_clothing_resref");if(resref=="")resref="nw_cloth001";
    item=CreateItemOnObject(resref,npc);
    if(!GetIsObjectValid(item))return;
    SetDroppableFlag(item,FALSE);SetPickpocketableFlag(item,FALSE);
    if(!NWNX_Creature_RunEquip(npc,item,INVENTORY_SLOT_CHEST))DestroyObject(item);
}
