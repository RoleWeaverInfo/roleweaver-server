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
elements['npc-area-filter'].value='keep';elements['npc-area-filter'].onchange();
assert.equal(elements.npcs.children.length,1);assert.equal(elements.npcs.children[0].textContent,'Oren');
assert.match(elements.npcs.children[0].title,/unconfirmed/);
elements['npc-area-filter'].value='market';elements['npc-area-filter'].onchange();
assert.equal(elements.npcs.children[0].textContent,'Mira');assert.match(elements.npcs.children[0].title,/Present/);
const prior=elements.npcs.children[0];context.renderNpcRoster(s);assert.equal(elements.npcs.children[0],prior);
elements['npc-name-filter'].value='missing';elements['npc-name-filter'].oninput();assert.equal(elements.npcs.children.length,0);
elements['npc-name-filter'].value='';elements['npc-area-filter'].value='__unknown';elements['npc-area-filter'].onchange();assert.equal(elements.npcs.children[0].textContent,'Template');
console.log('NPC roster: current area, imported assignment, search and stable refresh passed.');
