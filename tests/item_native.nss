// Disposable engine fixture. Supply the world's actual blueprints as
// test_cure and test_haste, or use native equivalents in the test archive.
void Check(int ok,string name)
{
    WriteTimestampedLogEntry("RW_ITEM_TEST "+name+" "+(ok?"PASS":"FAIL"));
}
object Actor()
{
    object n=CreateObject(OBJECT_TYPE_CREATURE,"rw_base",GetLocation(GetObjectByTag("rq_testchest")));
    SetLocalString(n,"rw_mode","auto");
    SetLocalString(n,"rw_id",ObjectToString(n));
    SetLocalObject(GetModule(),"rw_npc_"+ObjectToString(n),n);
    SetAILevel(n,AI_LEVEL_VERY_HIGH);
    SetEventScript(n,EVENT_SCRIPT_CREATURE_ON_HEARTBEAT,"");
    SetEventScript(n,EVENT_SCRIPT_CREATURE_ON_DAMAGED,"");
    SetEventScript(n,EVENT_SCRIPT_CREATURE_ON_MELEE_ATTACKED,"");
    SetLocalString(n,"rw_item_mode","auto");
    return n;
}
object Supply(object n,string blueprint)
{
    object item=CreateItemOnObject(blueprint,n);
    SetIdentified(item,TRUE);SetDroppableFlag(item,TRUE);
    return item;
}
void Finish(object fighter,object speed)
{
    SetLocalInt(GetModule(),"rw_tick",17);
    ExecuteScript("rw_item_ai",fighter);
    Check(!GetIsObjectValid(speed) && GetHasSpellEffect(SPELL_HASTE,fighter),"real_combat_buff");
    Check(GetCurrentAction(fighter)==ACTION_ATTACKOBJECT,"original_attack_resumed");
    WriteTimestampedLogEntry("RW_ITEM_TEST FINISHED");
}
void Fight(object fighter,object speed)
{
    Check(GetIsInCombat(fighter),"combat_started");
    ExecuteScript("rw_item_ai",fighter);
    Check(GetLocalInt(fighter,"rw_use_pending")>0,"buff_queued");
    DelayCommand(8.0,Finish(fighter,speed));
}
void Healed(object n,object potion,int hp)
{
    SetLocalInt(GetModule(),"rw_tick",7);
    ExecuteScript("rw_item_ai",n);
    Check(GetCurrentHitPoints(n)>hp,"real_healing");
    Check(!GetIsObjectValid(potion),"dose_consumed");
    Check(!GetLocalInt(n,"rw_use_pending"),"completion_observed");
    object charm=GetLocalObject(GetModule(),"test_charm");
    object h=GetLocalObject(GetModule(),"test_healer");
    ExecuteScript("rw_item_ai",h);
    Check(GetItemCharges(charm)==6,"spent_correct_charges");
    Check(GetCurrentHitPoints(h)>hp,"charged_heal");
    DestroyObject(n);DestroyObject(h);
    object fighter=Actor(),target=Actor();
    ChangeToStandardFaction(target,STANDARD_FACTION_HOSTILE);
    SetImmortal(target,TRUE);SetImmortal(fighter,TRUE);
    object speed=Supply(fighter,"test_haste");
    ExecuteScript("rw_item_ai",fighter);
    Check(!GetLocalInt(fighter,"rw_use_pending"),"no_idle_buff");
    SetIsTemporaryEnemy(target,fighter);
    SetIsTemporaryEnemy(fighter,target);
    AssignCommand(target,ActionAttack(fighter));
    AssignCommand(fighter,ActionAttack(target));
    DelayCommand(2.0,Fight(fighter,speed));
}
void Charged(object healer,object charm)
{
    SetItemCharges(charm,1);
    ExecuteScript("rw_item_ai",healer);
    Check(!GetLocalInt(healer,"rw_use_pending"),"insufficient_charges_skipped");
    SetItemCharges(charm,8);Check(GetItemCharges(charm)==8,"charged_quantity");
    ExecuteScript("rw_item_ai",healer);
    Check(GetLocalInt(healer,"rw_use_pending")>0,"charge_queued");
    ExecuteScript("rw_item_ai",healer);
}
void Begin()
{
    object n=Actor();
    object potion=Supply(n,"test_cure");
    Check(GetIsObjectValid(potion) && GetCurrentHitPoints(n)>1,"fixture");
    ExecuteScript("rw_item_ai",n);
    Check(!GetLocalInt(n,"rw_use_pending"),"no_heal_at_full_health");
    ApplyEffectToObject(DURATION_TYPE_INSTANT,EffectDamage(GetCurrentHitPoints(n)/2,DAMAGE_TYPE_MAGICAL),n);
    int hp=GetCurrentHitPoints(n);
    SetPlotFlag(potion,TRUE);
    ExecuteScript("rw_item_ai",n);
    Check(!GetLocalInt(n,"rw_use_pending"),"protected");
    SetPlotFlag(potion,FALSE);SetLocalString(n,"rw_item_mode","orders");
    ExecuteScript("rw_item_ai",n);
    Check(!GetLocalInt(n,"rw_use_pending"),"orders_only");
    SetLocalString(n,"rw_item_mode","auto");
    ExecuteScript("rw_item_ai",n);
    Check(GetLocalInt(n,"rw_use_pending")>0,"heal_queued");
    object healer=Actor();
    SetLocalObject(GetModule(),"test_healer",healer);
    object charm=Supply(healer,"test_charm");
    Check(GetIsObjectValid(charm),"charged_fixture");
    SetLocalObject(GetModule(),"test_charm",charm);
    ApplyEffectToObject(DURATION_TYPE_INSTANT,EffectDamage(GetCurrentHitPoints(healer)/2,DAMAGE_TYPE_MAGICAL),healer);
    DelayCommand(0.4,Charged(healer,charm));
    DelayCommand(7.0,Healed(n,potion,hp));
}
void main(){DelayCommand(2.0,Begin());}
