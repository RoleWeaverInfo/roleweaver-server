const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
class Element{constructor(){this.value='';this.children=[];this.innerHTML='';this.textContent='';}append(...items){this.children.push(...items)}replaceChildren(){this.children=[]}}
const nodes={},get=id=>nodes[id]??=new Element();let timer,sent=[],answer={limit:32,settings:{reserved:4,background_per_area:4,idle_seconds:30,rotation_seconds:60,wait_seconds:20,background_enabled:true},revision:'v1',status:'applied',report:{rows:[{name:'<img src=x>',area:'Market',kind:'Background',reason:'Idle'}],waiting:[]}};
const context={document:{getElementById:get,createElement:()=>new Element(),hidden:false},location:{hash:'#npc-slots'},confirm:()=>true,setInterval:f=>timer=f,fetch:async(url,options)=>{if(options?.method){const b=JSON.parse(options.body);sent.push(b);if(b.revision!==answer.revision)return {ok:false,json:async()=>({error:'Settings changed'})};answer={...answer,settings:b.settings,revision:'v3'}}return {ok:true,json:async()=>structuredClone(answer)}}};
vm.runInNewContext(fs.readFileSync('roleweaver/static/npc-slots.js','utf8'),context);
const flush=()=>new Promise(resolve=>setImmediate(resolve));
(async()=>{await flush();assert.equal(get('slots-reserved').value,4);assert.equal(get('slots-rows').children[0].children[0].textContent,'<img src=x>');
const row=get('slots-rows').children[0];timer();await flush();assert.equal(get('slots-rows').children[0],row,'poll must not rebuild unchanged table');
get('slots-reserved').value='8';get('slots-form').oninput();answer={...answer,revision:'v2',settings:{...answer.settings,reserved:6}};timer();await flush();assert.equal(get('slots-reserved').value,'8','poll preserves draft');
await get('slots-form').onsubmit({preventDefault(){}});assert.equal(sent[0].revision,'v1');assert.equal(sent[0].settings.reserved,8);assert.match(get('slots-notice').textContent,/changed/);
get('slots-reload').onclick();await flush();assert.equal(get('slots-reserved').value,6);
get('slots-background_enabled').checked=false;get('slots-form').oninput();await get('slots-form').onsubmit({preventDefault(){}});assert.equal(answer.settings.background_enabled,false);assert.equal(get('slots-save').disabled,false);
console.log('NPC capacity dashboard: drafts, conflict handling, stable refresh and settings save passed.');})().catch(e=>{console.error(e);process.exitCode=1});
