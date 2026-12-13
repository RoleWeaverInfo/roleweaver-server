const assert=require('node:assert/strict');
const fs=require('node:fs');const vm=require('node:vm');
class Element{
 constructor(){this.value='';this.dataset={};this.children=[];this.textContent='';}
 replaceChildren(...children){this.children=children;}
}
const elements=Object.fromEntries(['npc-area-filter','npc-name-filter','npc-roster-count','npcs'].map(id=>[id,new Element()]));
const context={document:{createElement:()=>new Element()},$:id=>elements[id],selected:'a',edit:()=>{}};
vm.createContext(context);
const html=fs.readFileSync('roleweaver/static/index.html','utf8');
vm.runInContext(html.slice(html.indexOf('let rosterState='),html.indexOf('async function refresh(){')),context);
const s={npcs:[{id:'a',name:'Mira'},{id:'b',name:'Oren'},{id:'c',name:'Template'}],states:{a:{connected:true,area_resref:'market',area:'Market'}},npc_areas:{a:[{resref:'keep',name:'Keep'}],b:[{resref:'keep',name:'Keep'}]}};
context.renderNpcRoster(s);
assert.equal(elements.npcs.children.length,3);
context.renderNpcRoster({...s,excluded_profile_count:12});
assert.match(elements['npc-roster-count'].textContent,/12 excluded profiles/);
context.renderNpcRoster(s);
assert.doesNotMatch(elements['npc-roster-count'].textContent,/excluded profiles/);
elements['npc-area-filter'].value='keep';elements['npc-area-filter'].onchange();
assert.equal(elements.npcs.children.length,1);assert.equal(elements.npcs.children[0].textContent,'Oren');
assert.match(elements.npcs.children[0].title,/unconfirmed/);
elements['npc-area-filter'].value='market';elements['npc-area-filter'].onchange();
assert.equal(elements.npcs.children[0].textContent,'Mira');assert.match(elements.npcs.children[0].title,/Present/);
const prior=elements.npcs.children[0];context.renderNpcRoster(s);assert.equal(elements.npcs.children[0],prior);
elements['npc-name-filter'].value='missing';elements['npc-name-filter'].oninput();assert.equal(elements.npcs.children.length,0);
elements['npc-name-filter'].value='';elements['npc-area-filter'].value='__unknown';elements['npc-area-filter'].onchange();assert.equal(elements.npcs.children[0].textContent,'Template');
console.log('NPC roster: current area, imported assignment, search and stable refresh passed.');

// Exercise the review picker with retained native-only rows alongside AI NPCs.
const conversion = fs.readFileSync('roleweaver/static/module-conversion.js', 'utf8');
const ui = {};
function field(id) {
  return ui[id] ||= {
    value:'', checked:false, disabled:false,
    querySelector:()=>({}),
    replaceChildren(...items){this.children=items;this.value=items[0]?.value||'';}
  };
}
const base = {kind:'placed',source:'hall.git',area:'Great Hall',issues:[],ai_only_blockers:[],profile:{},mode:'inherit'};
const picker = {
  $:field, fields:[], Option:function(label,value){this.text=label;this.value=value;},
  report:{counts:{},dialogues:[]},
  review:{default_mode:'both',npcs:[
    {...base,id:'monster',name:'Zombie',enabled:false,eligibility:{eligible:false,reasons:['Hostile']}},
    {...base,id:'friend',name:'Mira',enabled:true},
    {...base,id:'native',name:'Oren',enabled:true,mode:'original'}
  ]}
};
vm.createContext(picker);
vm.runInContext(conversion.slice(conversion.indexOf('const excluded ='),conversion.indexOf('async function open(')),picker);
picker.current=()=>picker.review.npcs.find(row=>row.id===field('npc').value);
picker.characters();
picker.counts();
assert.equal(field('npc').children.length,2);
assert.match(field('counts').textContent,/Selected for AI: 1 · Original dialogue only: 1 · Excluded: 1/);
field('filter').value='zombie';
picker.characters();
assert.equal(field('character').hidden,true);
field('show-excluded').checked=true;
picker.characters();
assert.equal(field('enabled').checked,false);
assert.equal(field('enabled').disabled,true);
assert.equal(field('mode').value,'original');
assert.equal(field('mode').disabled,true);
assert.match(field('blockers').textContent,/Hostile/);
field('filter').value='Mira';
picker.characters();
assert.equal(field('enabled').disabled,false);
assert.equal(field('mode').disabled,false);
console.log('Review picker: excluded profiles stay native and visible only on request.');
