#include "rw_inc"
#include "rw_companion"
#include "rw_party"
#include "nwnx_chat"
#include "rw_actions"
#include "rw_encounter"
#include "rw_live"
#include "rw_social"
#include "rw_npcfight"
#include "rw_tr_dialog"
#include "rw_tr_names"
#include "rw_tr_nodes"
#include "rw_health"
#include "rw_import"
int RWCommitItem(object npc,json cmd)
{
    DeleteLocalInt(npc,"rw_item_ok");
    SetLocalString(npc,"rw_item_job","commit");
    SetLocalString(npc,"rw_item_cmd",JsonDump(cmd));
    ExecuteScript("rw_item_ai",npc);
    return GetLocalInt(npc,"rw_item_ok");
}
void RWFinishMove(object npc, location destination, string request, int epoch)
{
    int ok = GetIsObjectValid(npc) && !GetIsDMPossessed(npc) && GetLocalInt(npc, "rw_epoch") == epoch
        && GetArea(npc) == GetAreaFromLocation(destination) && GetDistanceBetweenLocations(GetLocation(npc), destination) < 2.0;
    if (ok) RWPlacement(npc);
    json ack = RWBase("ack", npc);
    ack = JsonObjectSet(ack, "request", JsonString(request));
    ack = JsonObjectSet(ack, "ok", JsonInt(ok));
    RWEmit(ack);
}
// Each delayed job has a separate NWScript instruction budget. Drop work
// from a previous tick if a busy server has already started the next one.
int RWTickCurrent(int tick)
{
    return GetLocalInt(GetModule(),"rw_tick")==tick;
}

void RWPlayerStep(object participant,int tick)
{
    if(!RWTickCurrent(tick) || !GetIsObjectValid(participant))return;
    RWCPTick(participant);
    RWCurrentTalk(participant);
    RWTrLoad(participant);
    // A standard dialogue NPC is not in rw_slot_, so also clean up via its player.
    RWTrDlgWatch(GetLocalObject(participant,"rw_tr_dialog_npc"));
    RWTrNamesTick(participant);
    if(!GetLocalInt(GetModule(),"rw_allow_dm_spawn") || !GetIsDM(participant)
        || GetIsDMPossessed(participant))return;
    object dm=participant;
    string token = GetLocalString(dm, "rw_dm_token");
    if (token == "") { token = IntToString(Random(2000000000)) + ObjectToString(dm); SetLocalString(dm, "rw_dm_token", token); }
    json d = RWBase("dm_available", OBJECT_INVALID);
    d = JsonObjectSet(d, "dm", JsonString(ObjectToString(dm)));
    d = JsonObjectSet(d, "token", JsonString(token));
    d = JsonObjectSet(d, "name", JsonString(GetName(dm)));
    d=JsonObjectSet(d,"live_protocol",JsonInt(1));
    object area=GetArea(dm); vector pos=GetPosition(dm);
    d=JsonObjectSet(d,"area_object",JsonString(ObjectToString(area)));
    d=JsonObjectSet(d,"area",JsonString(GetResRef(area)));
    d=JsonObjectSet(d,"area_tag",JsonString(GetTag(area)));
    d=JsonObjectSet(d,"area_name",JsonString(GetName(area)));
    d=JsonObjectSet(d,"x",JsonFloat(pos.x));
    d=JsonObjectSet(d,"y",JsonFloat(pos.y));
    d=JsonObjectSet(d,"z",JsonFloat(pos.z));
    d=JsonObjectSet(d,"facing",JsonFloat(GetFacing(dm)));
    RWEmit(d);
}

void RWAnnounce(int tick)
{
    if(!RWTickCurrent(tick))return;
    object m=GetModule();
    json hello = RWBase("hello", OBJECT_INVALID);
    hello=JsonObjectSet(hello,"slots_protocol",JsonInt(1));
    hello=JsonObjectSet(hello,"slots_revision",JsonString(GetLocalString(m,"rw_slots_revision")));
    hello=JsonObjectSet(hello,"import_activity_protocol",JsonInt(1));
    hello = JsonObjectSet(hello,"conversation_protocol",JsonInt(2));
    hello = JsonObjectSet(hello,"conversation",RWConversationPolicy());
    hello = JsonObjectSet(hello,"conversation_revision",JsonString(GetLocalString(m,"rw_talk_revision")));
    hello = JsonObjectSet(hello,"actions_protocol",JsonInt(6));
    hello=JsonObjectSet(hello,"live_protocol",JsonInt(1));
    hello=JsonObjectSet(hello,"inventory_protocol",JsonInt(NWNX_Core_PluginExists("NWNX_Item") ? 1 : 0));
    hello=JsonObjectSet(hello,"companion_protocol",JsonInt(1));
    hello=JsonObjectSet(hello,"companion_admin_protocol",JsonInt(1));
    hello=JsonObjectSet(hello,"companion_enabled",JsonInt(GetLocalInt(m,"rw_cp_enabled")));
    hello=JsonObjectSet(hello,"companion_generation",JsonString(GetLocalString(m,"rw_cpp_generation")));
    RWEmit(RWHealth(hello));
}

void RWActorStep(object npc,int slot,int tick)
{
    if(!RWTickCurrent(tick) || !GetIsObjectValid(npc)
        || GetLocalObject(GetModule(),"rw_slot_"+IntToString(slot))!=npc
        || RWFind(GetLocalString(npc,"rw_id"))!=npc)return;
    // A traveller's old sight map is invalid as soon as they change areas.
    if(GetLocalObject(npc,"rw_last_scan_area")!=GetArea(npc))
    {
        SetLocalObject(npc,"rw_last_scan_area",GetArea(npc));
        DeleteLocalInt(npc,"rw_perception_tick");
    }
    // Track actual possession separately from a dashboard DM reservation.
    if (GetIsDMPossessed(npc))
    {
        SetLocalInt(npc, "rw_was_possessed", TRUE);
        if (GetLocalString(npc, "rw_mode") != "dm") RWMode(npc, "dm");
    }
    else if (GetLocalInt(npc, "rw_was_possessed"))
    {
        DeleteLocalInt(npc, "rw_was_possessed");
        RWMode(npc, "paused");
    }
    // Process a fallen owner before ordinary associate cleanup can
    // forget who hired this actor or save the death site as a spawn.
    if(GetLocalInt(npc,"rw_recruited") && RWPartyWatch(npc,tick))return;
    RWTrDlgWatch(npc);
    RWNPCFightTick(npc);
    RWCombatTick(npc);
    RWEncounterTick(npc);
    RWActionTick(npc);
    if(GetLocalInt(npc,"rwo_busy"))ExecuteScript("rw_orders",npc);
    int offset=GetLocalInt(npc,"rw_slot_index");
    int urgent=GetIsInCombat(npc) || GetCurrentHitPoints(npc)*5<=GetMaxHitPoints(npc)*3;
    if(GetLocalInt(npc,"rw_use_pending") || (GetLocalString(npc,"rw_item_mode")=="auto"
        && tick>=GetLocalInt(npc,"rw_use_auto_after") && (tick+offset)%(urgent?3:12)==0))
        ExecuteScript("rw_item_ai",npc);
    int interacting=RWHasConversation(npc) || GetLocalString(npc,"rw_action_status")=="running";
    if((tick+offset)%(interacting?2:15)==0 && GetLocalInt(npc,"rw_inventory_enabled"))RWInvScan(npc);
    RWState(npc);
    // Travel with the player must not move the saved spawn at every stop.
    if ((tick+offset)%5==0 && !GetLocalInt(npc,"rw_recruited"))RWPlacement(npc);
    if ((tick+offset)%(interacting?5:15)==0)
    {if(GetLocalString(npc,"rw_import_profile")!=""){if(GetLocalInt(npc,"rw_native_shop"))RWEmit(RWNativeShopSnapshot(npc));}else RWShopTick(npc);}
}

// Keep the existing 16-command ceiling and FIFO order. Once the queue is
// empty the remaining batches skip Redis until the next heartbeat.
void RWCommandBatch(int tick)
{
    object m=GetModule();
    if(!RWTickCurrent(tick) || GetLocalInt(m,"rw_queue_drained")==tick)return;
    int i;
    for (i = 0; i < 4; i++)
    {
        int result = NWNX_Redis_LPOP(RWKey("commands"));
        int resultType = NWNX_Redis_GetResultType(result);
        string raw = NWNX_Redis_GetResultAsString(result);
        if (resultType == NWNX_REDIS_RESULT_NULL || raw == "")
        {
            SetLocalInt(m,"rw_queue_drained",tick);
            break;
        }
        json cmd = JsonParse(raw);
        if(RWS(cmd,"kind")=="slot_policy"){RWSlotPolicy(cmd);continue;}
        if(RWS(cmd,"kind")=="import_activity")
        {
            json areas=JsonObjectGet(cmd,"areas");int valid=JsonGetType(areas)==JSON_TYPE_ARRAY && JsonGetLength(areas)<=256,j;
            for(j=0;j<JsonGetLength(areas) && valid;j++)
                valid=JsonGetType(JsonArrayGet(areas,j))==JSON_TYPE_STRING && GetStringLength(JsonGetString(JsonArrayGet(areas,j)))<=16;
            if(valid && RWS(cmd,"world")==RWWorld() && RWS(cmd,"session")==GetLocalString(m,"rw_session")
                && RWI(cmd,"expires")>=tick && RWI(cmd,"expires")<=tick+5)
                SetLocalString(m,"rw_import_activity_areas",JsonDump(areas));
            continue;
        }
        if(RWS(cmd,"kind")=="companion_config" || RWS(cmd,"kind")=="companion_reply" || RWS(cmd,"kind")=="companion_preferences_reply" || RWS(cmd,"kind")=="companion_visit_reply"){RWCPReply(cmd);continue;}
        if(RWS(cmd,"kind")=="translation_dialogue_reply"){if(RWI(cmd,"on_demand"))RWTrNodeReply(cmd);continue;}
        if(RWS(cmd,"kind")=="translation_names_reply"){RWTrNamesReply(cmd);continue;}
        if(RWS(cmd,"kind")=="translation_reply"){RWTrReply(cmd);continue;}
        if (RWS(cmd,"kind") == "conversation_settings")
        {
            if (RWS(cmd,"world") == RWWorld() && RWS(cmd,"session") == GetLocalString(m,"rw_session")
                && RWI(cmd,"expires") >= tick && RWI(cmd,"expires") <= tick + 5)
                RWApplyConversationPolicy(JsonObjectGet(cmd,"settings"), RWS(cmd,"revision"));
            continue;
        }
        if (RWS(cmd,"kind")=="action_capture") { RWCaptureAction(cmd); continue; }
        if(RWS(cmd,"kind")=="live_spawn" || RWS(cmd,"kind")=="live_cleanup")
        {
            int liveOK=RWLiveCommand(cmd);
            json liveAck=RWBase("ack",OBJECT_INVALID);
            liveAck=JsonObjectSet(liveAck,"request",JsonString(RWS(cmd,"request")));
            liveAck=JsonObjectSet(liveAck,"ok",JsonInt(liveOK));RWEmit(liveAck);continue;
        }
        object npc = RWFind(RWS(cmd, "npc"));
        int ok = FALSE;
        if (RWS(cmd, "kind") == "spawn_dm" && GetLocalInt(m, "rw_allow_dm_spawn")
            && RWS(cmd, "session") == GetLocalString(m, "rw_session") && RWI(cmd, "expires") >= tick && RWI(cmd, "expires") <= tick + 5
            && !GetIsObjectValid(npc) && RWValidID(RWS(cmd, "npc")) && RWHasSlot()
            && (RWS(cmd, "blueprint") == "innkeeper" || RWS(cmd, "blueprint") == "rw_custom")
            && (RWS(cmd, "persistence") == "temporary" || (RWS(cmd, "persistence") == "persistent" && GetLocalInt(m, "rw_allow_persistent_spawn"))))
        {
            object dm = StringToObject(RWS(cmd, "dm"));
            if (GetIsObjectValid(dm) && GetIsDM(dm) && !GetIsDMPossessed(dm) && GetIsObjectValid(GetArea(dm))
                && GetLocalString(dm, "rw_dm_token") == RWS(cmd, "token"))
            {
                if(RWS(cmd,"blueprint")=="rw_custom") npc=RWCreateCreature(JsonObjectGet(cmd,"creature"),GetLocation(dm));
                else npc = CreateObject(OBJECT_TYPE_CREATURE, "innkeeper", GetLocation(dm));
                if (GetIsObjectValid(npc))
                {
                    SetName(npc, RWS(cmd, "name"));
                    SetTag(npc, "rw_temp_" + RWS(cmd, "npc"));
                    if (RWS(cmd, "persistence") == "persistent") SetLocalString(npc, "rw_source", "dm_persistent");
                    else SetLocalString(npc, "rw_source", "dm_temporary");
                    RWBind(npc, RWS(cmd, "npc"), dm);
                    ok = RWFind(RWS(cmd, "npc")) == npc;
                    if (!ok) DestroyObject(npc);
                }
            }
        }
        if (RWS(cmd, "kind") == "restore" && RWS(cmd, "session") == GetLocalString(m, "rw_session") && RWI(cmd, "expires") >= tick && RWI(cmd, "expires") <= tick + 5)
            ok = RWRestore(cmd);
        if (GetIsObjectValid(npc) && RWS(cmd, "session") == GetLocalString(m, "rw_session") && RWI(cmd, "epoch") == GetLocalInt(npc, "rw_epoch") && RWI(cmd, "expires") >= tick && RWI(cmd, "expires") <= tick + 5)
        {
            string kind = RWS(cmd, "kind");
            if(kind=="party_commit")ok=RWPartyCommit(npc,cmd);
            if(kind=="party_context"){RWPartyBanterPrepare(npc,cmd);continue;}
            if(kind=="field_order" && RWS(cmd,"conversation_revision")==GetLocalString(m,"rw_talk_revision")
                && (GetLocalString(npc,"rw_import_profile")=="" || RWS(cmd,"import_revision")==GetLocalString(npc,"rw_import_revision")))
            {
                SetLocalString(npc,"rwo_cmd",JsonDump(cmd));SetLocalString(npc,"rwo_job","start");
                ExecuteScript("rw_orders",npc);ok=GetLocalInt(npc,"rwo_busy")!=0;
            }
            if(kind=="item_order" && RWS(cmd,"conversation_revision")==GetLocalString(m,"rw_talk_revision")
                && (GetLocalString(npc,"rw_import_profile")=="" || RWS(cmd,"import_revision")==GetLocalString(npc,"rw_import_revision")))
                ok=RWCommitItem(npc,cmd);
            if(kind=="interaction_setup")ok=RWInteractionSetup(npc,cmd);
            if(kind=="payment_offer")
            {
                ok=RWPaymentOffer(npc,cmd);
                if(ok)
                {
                    object payer=StringToObject(RWS(cmd,"listener"));
                    ok=RWInvExchange(npc,payer);
                    if(!ok)DeleteLocalString(payer,"rw_pay_offer");
                }
            }
            if(kind=="npc_attack")ok=RWNPCStartFight(npc,cmd);
            if (kind=="merchant_setup" && RWS(cmd,"world")==RWWorld() && (RWI(cmd,"enabled")==0 || RWI(cmd,"enabled")==1))
            {if(RWApplyMerchantRules(npc,JsonObjectGet(cmd,"rules"),RWS(cmd,"rules_revision"))){SetLocalInt(npc,"rw_merchant_enabled",RWI(cmd,"enabled"));RWShopTick(npc);ok=TRUE;}}
            if(kind=="merchant_stock_edit" && RWStockEdit(npc,cmd))continue;
            if (kind=="encounter_release" && RWS(cmd,"world")==RWWorld() && RWS(cmd,"token")==GetLocalString(npc,"rw_combat_token")) {RWCombatRelease(npc);ok=TRUE;}
            if (kind=="social_setup") ok=RWSocialSetup(npc,cmd);
            if (kind=="social_roll") ok=RWSocialRoll(npc,cmd);
            if (kind=="encounter_end") ok=RWEncounterEnd(npc,cmd);
            if (kind=="encounter_arm") ok=RWEncounterArm(npc,cmd);
            if (kind=="inventory_setup" && RWS(cmd,"world")==RWWorld())ok=RWInvSetup(npc,cmd);
            if (kind=="controlled_action") ok=RWStartAction(npc,cmd);
            if (kind=="controlled_stop" && !GetIsDMPossessed(npc)) { RWMode(npc,GetLocalString(npc,"rw_mode")); ok=TRUE; }
            string source = GetLocalString(npc, "rw_source");
            int managed = GetLocalInt(m, "rw_allow_dm_spawn") && (source == "dm_persistent" || source == "dm_temporary");
            if (managed && !GetIsDMPossessed(npc))
            {
                if (kind == "persistence" && (RWS(cmd, "persistence") == "temporary" ||
                    (RWS(cmd, "persistence") == "persistent" && GetLocalInt(m, "rw_allow_persistent_spawn"))))
                {
                    string updatedSource = "dm_temporary";
                    if (RWS(cmd, "persistence") == "persistent") updatedSource = "dm_persistent";
                    SetLocalString(npc, "rw_source", updatedSource);
                    RWMode(npc, "paused"); RWPlacement(npc); ok = TRUE;
                }
                if (kind == "despawn" && (RWS(cmd, "return_mode") == "never" ||
                    (RWS(cmd, "return_mode") == "restart" && source == "dm_persistent")))
                {
                    RWMode(npc, "paused");
                    if (RWS(cmd, "return_mode") == "restart") RWPlacement(npc);
                    ExecuteScript("rw_unbind", npc);
                    DestroyObject(npc); ok = TRUE;
                }
                if (kind == "move_dm" && !GetIsDead(npc))
                {
                    object targetDM = StringToObject(RWS(cmd, "dm"));
                    if (GetIsObjectValid(targetDM) && GetIsDM(targetDM) && !GetIsDMPossessed(targetDM)
                        && GetIsObjectValid(GetArea(targetDM)) && GetLocalString(targetDM, "rw_dm_token") == RWS(cmd, "token"))
                    {
                        location destination = GetLocation(targetDM);
                        RWMode(npc, "paused");
                        AssignCommand(npc, ClearAllActions(TRUE));
                        AssignCommand(npc, JumpToLocation(destination));
                        DelayCommand(0.5, RWFinishMove(npc, destination, RWS(cmd, "request"), GetLocalInt(npc, "rw_epoch")));
                        continue;
                    }
                }
            }
            if (kind == "delete")
            {
                ExecuteScript("rw_unbind", npc);
                ok = GetLocalString(npc, "rw_id") == "";
            }
            if(kind=="import_mode" && GetLocalString(npc,"rw_import_profile")!="")
            {
                ok=RWApplyImportMode(npc,RWS(cmd,"dialogue_mode"),RWS(cmd,"import_revision"));
                if(ok){ok=RWNativeShopConfigure(npc,JsonObjectGet(cmd,"native_merchant"));RWState(npc);RWEmit(RWNativeShopSnapshot(npc));}
            }
            if (kind == "mode")
            {
                string mode = RWS(cmd, "mode");
                if ((mode == "auto" || mode == "paused" || mode == "dm") && !(mode == "auto" && GetIsDMPossessed(npc)))
                { RWMode(npc, mode); ok = TRUE; }
            }
            if (kind == "checkin_say" && RWS(cmd,"world")==RWWorld())
            {
                object peer=RWFind(RWS(cmd,"peer"));
                string speech=RWS(cmd,"text");
                int scene=RWS(cmd,"encounter")!="";
                if(GetLocalString(npc,"rw_dialog_mode")!="original" && GetLocalString(peer,"rw_dialog_mode")!="original" && GetIsObjectValid(peer) && peer!=npc && !GetIsPC(peer) && !GetIsPC(npc)
                    && GetLocalString(npc,"rw_mode")=="auto" && GetLocalString(peer,"rw_mode")=="auto"
                    && !GetIsDMPossessed(npc) && !GetIsDMPossessed(peer) && !GetIsDead(npc) && !GetIsDead(peer)
                    && !GetIsInCombat(npc) && !GetIsInCombat(peer)
                    && ((scene && RWSceneSpeech(npc,peer,cmd)) || (!scene && !RWHasConversation(npc) && !RWHasConversation(peer)))
                    && GetLocalInt(peer,"rw_epoch")==RWI(cmd,"peer_epoch") && GetArea(peer)==GetArea(npc)
                    && GetDistanceBetween(npc,peer)<=(scene?15.0:6.0) && LineOfSightObject(npc,peer)
                    && RWAreaCreatureVisible(npc,peer) && RWAreaCreatureVisible(peer,npc)
                    && GetLocalString(npc,"rw_action_status")!="running" && GetLocalString(peer,"rw_action_status")!="running"
                    && (!RWI(cmd,"party") || RWPartyBanterCurrent(npc,peer,cmd))
                    && RWS(cmd,"request")!=GetLocalString(npc,"rw_checkin_last") && GetStringLength(speech)>0 && GetStringLength(speech)<=1000)
                {
                    SetLocalString(npc,"rw_checkin_last",RWS(cmd,"request"));
                    ok=RWPublicSpeak(speech,npc);
                }
            }
            if (kind == "say" && GetLocalString(npc,"rw_dialog_mode")!="original" && (GetLocalString(npc,"rw_import_profile")=="" || RWS(cmd,"import_revision")==GetLocalString(npc,"rw_import_revision")) && GetLocalString(npc, "rw_mode") == "auto" && !GetIsDMPossessed(npc) && !GetIsDead(npc) && !GetIsInCombat(npc))
            {
                string speech = RWS(cmd, "text");
                object listener = StringToObject(RWS(cmd, "listener"));
                if(RWS(cmd,"price_stamp")!="" && RWS(cmd,"price_stamp")!=RWShopPriceStamp(npc,listener))
                    {SendMessageToPC(listener,"Shop prices changed while the merchant was answering. Please ask again.");speech="";}
                if (GetIsObjectValid(listener) && RWCanHear(listener, npc, RWHearingRange()) && RWS(cmd,"conversation_revision") == GetLocalString(m,"rw_talk_revision") && GetStringLength(speech) > 0 && GetStringLength(speech) <= 1000)
                {
                    ok = RWPublicSpeak(speech,npc);
                    if(ok && RWS(cmd,"order_action")!="")
                    {
                        SetLocalString(npc,"rwo_cmd",JsonDump(cmd));SetLocalString(npc,"rwo_job","start");
                        ExecuteScript("rw_orders",npc);
                    }
                    if(ok && RWS(cmd,"party_action")!="")RWPartyPrompt(npc,listener,cmd);
                    if(ok && RWS(cmd,"item_action")!="")RWCommitItem(npc,cmd);
                    if(ok && RWS(cmd,"encounter_choice")!="")
                    {
                        if(!RWEncounterDecision(npc,listener,cmd))
                        {
                            // Do not change encounter state merely to log a rejected decision.
                            json rejected=RWBase("encounter_event",npc);
                            rejected=JsonObjectSet(rejected,"encounter",JsonString(RWS(cmd,"encounter")));
                            rejected=JsonObjectSet(rejected,"token",JsonString(RWS(cmd,"token")));
                            rejected=JsonObjectSet(rejected,"status",JsonString("decision_rejected"));RWEmit(rejected);
                        }
                    }
                    // Commit a story proposal only after its reviewed speech reached the game.
                    string hook=GetLocalString(m,"rw_story_reply_hook");
                    if(ok && RWS(cmd,"story_action")=="story:rw_party_inventory")
                    {
                        if(!RWPartyInventoryReply(npc,listener,cmd))SendMessageToPC(listener,"Your companion's inventory is unavailable. Approach them outside combat and ask again.");
                    }
                    else if(ok && hook!="" && RWS(cmd,"story_action")!="")
                    {
                        SetLocalString(npc,"rw_story_reply",JsonDump(cmd));
                        ExecuteScript(hook,npc);
                        DeleteLocalString(npc,"rw_story_reply");
                    }
                }
            }
        }
        json ack = RWBase("ack", npc);
        ack = JsonObjectSet(ack, "request", JsonString(RWS(cmd, "request")));
        ack = JsonObjectSet(ack, "ok", JsonInt(ok));
        if (RWS(cmd, "kind") == "restore" && !ok)
            ack = JsonObjectSet(ack, "reason", JsonString(GetLocalString(m, "rw_restore_error")));
        RWEmit(ack);
    }
}

void RWRefreshSlots(int tick)
{
    if(!RWTickCurrent(tick))return;
    // Apply queued protection leases before retirement or reassignment.
    RWImportNearby();
}

void main()
{
    object m=GetModule();
    if(OBJECT_SELF!=m)return;
    // Arm the next heartbeat before doing any work that can fail. Never
    // run an area scan, Redis call or world hook in this scheduling script.
    DelayCommand(1.0, ExecuteScript("rw_tick", m));
    int tick=GetLocalInt(m,"rw_tick")+1;
    SetLocalInt(m,"rw_tick",tick);
    DelayCommand(0.0,RWAnnounce(tick));

    int i=0;
    object pc=GetFirstPC();
    while(GetIsObjectValid(pc) && i<128)
    {
        SetLocalInt(pc,"rw_party_seen",tick);
        DelayCommand(0.01+0.01*IntToFloat(i%32),RWPlayerStep(pc,tick));
        pc=GetNextPC();
        i++;
    }
    int count=GetLocalInt(m,"rw_count");
    for(i=0;i<count && i<32;i++)
    {
        object npc=GetLocalObject(m,"rw_slot_"+IntToString(i));
        if(GetIsObjectValid(npc))
            DelayCommand(0.02+0.015*IntToFloat(i),RWActorStep(npc,i,tick));
    }
    if(tick%5==0)DelayCommand(0.50,RWSlotReport());
    for(i=0;i<4;i++)DelayCommand(0.54+0.05*IntToFloat(i),RWCommandBatch(tick));
    DelayCommand(0.78,RWRefreshSlots(tick));
}
