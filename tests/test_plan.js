// Run: node tests/test_plan.js [summary.json]
const fs=require('fs'),path=require('path'),A=require('assert');
const src=fs.readFileSync(path.join(__dirname,'../web/index.html'),'utf8').split('/*PLAN*/')[1].split('/*END*/')[0];
const {makePlan,STYLE}=new Function(src+';return {makePlan,STYLE}')();
// By hand: 20% of 50 sales = 10 units. 4 at 1g + 6 at 1g 20s = 11g 20s. Sells 10 at 2g less 5% = 19g.
const s={cut:5,vendor:{},depth:{1:[[10000,4],[12000,100]]},items:[{id:1,typical:20000,sold24:50}],chances:[{strat:'deal',id:1,sell:20000}],crafts:[]};
let p=makePlan(s,100,'Balanced');A.equal(p.rows[0].n,10);A.equal(p.spent,112000);A.equal(Math.round(p.profit),78000);
p=makePlan(s,10,'Balanced');A.ok(p.spent<=25000);            // 25% of 10g in one item
A.equal(makePlan({...s,chances:[]},100,'Bold').rows.length,0);
// Two gloves that break into the same dust, 100 dust a day: a fifth between them, not each.
const dz=(id,c)=>({verdict:'Disenchant',product:id,qty:1,sell:8000,daily:100,main:16204,parts:[{id:1,n:c}]});
p=makePlan({cut:5,vendor:{1:1000},depth:{},items:[],chances:[],crafts:[dz(3,2),dz(4,3)]},1000,'Balanced');A.equal(p.rows.reduce((a,r)=>a+r.n,0),20);A.equal(p.rows[0].income,160000);
if(process.argv[2]){const d=JSON.parse(fs.readFileSync(process.argv[2]));
 for(const g of [1,20,100,1000,50000])for(const k in STYLE){const t=Date.now(),p=makePlan(d,g,k),o=STYLE[k];
  A.ok(p.spent<=g*1e4*(1-o.keep)+1);A.ok(p.rows.every(r=>r.cost<=g*1e4*o.each+1&&r.income>r.cost));
  for(const x of p.shop)if(d.vendor[x.id]==null){const have=d.depth[x.id];A.ok(x.n<=have.reduce((a,l)=>a+l[1],0));let n=x.n,c=0;for(const [q,u] of have){const t=Math.min(n,u);c+=t*q;n-=t}A.equal(c,x.paid)}
  console.log(g+'g',k,'rows',p.rows.length,'spent',(p.spent/1e4).toFixed(1),'profit',(p.profit/1e4).toFixed(1),'-15%',(p.bad/1e4).toFixed(1),Date.now()-t+'ms')}}
const g=fs.readFileSync(path.join(__dirname,'../web/index.html'),'utf8').split('/*GOLD*/')[1].split('/*ENDGOLD*/')[0];
const G=new Function(g+';return {readLog,results,worth,verdict}')();
const W={names:{1:'Herb',2:'Vial',3:'Potion'},items:[{id:1,typical:150},{id:3}],vendor:{2:50},recipes:[[3,1,[[1,2],[2,1]]]]};
// Saved by the addon as Lua. Buys 20 herbs at 100, resells 10 at 200, crafts 5 potions from the other 10, sells them at 500.
const lua=`MarketTraderDB = {\n["log"] = {\n"B|1797000000|Me|1|Herb|20|2000|deal",\n"V|1797000100|Me|2|Vial|5|250",\n"S|1797086400|Me|0|Herb|10|2000|30|100",\n"P|1797090000|Me|3|Potion|10|500|80",\n"X|1797100000|Me|3|Potion|5",\n"S|1797172800|Me|3|Potion|5|2500|0|125",\n"S|1797172900|Me|9|Gem|1|999|0|49",\n"N|1797000000|Me|5000|1:10|3:2:500|100",\n"N|1797000900|Me|6000|1:10|3:2:500|100",\n},\n}`;
const L=G.readLog(lua),R=G.results(L,W);A.equal(L.length,8);A.equal(G.readLog(lua,L).length,8);
const by=Object.fromEntries(R.byStrat.map(x=>[x.key,x]));
A.equal(by.deal.profit,900);A.equal(by.craft.profit,2375-1250);A.equal(R.other,950);A.equal(R.lost,40);A.equal(R.profit,900+1125-40);A.equal(R.stock.length,0);
A.deepEqual(G.worth(L,(i)=>({1:100,3:400})[i],.95).map(x=>x.total),[6000+950+760+100]);
const two=G.worth(G.readLog('"N|1797000000|A|1000|||0" "N|1797090000|Bank|9000|||0" "N|1797180000|A|1500|||0"'),()=>0,.95);
A.deepEqual(two.map(x=>x.total),[10000,10000,10500]);A.deepEqual([two[2].chars.A.gold,two[2].chars.Bank.ts],[1500,1797090000]);
A.equal(G.verdict({n:2})[0],'Too early');A.equal(G.verdict({n:9,profit:-5,cost:9})[0],'Not working');A.equal(G.verdict({n:10,wins:8,profit:30,cost:100})[0],'Working');
const q=fs.readFileSync(path.join(__dirname,'../web/index.html'),'utf8').split('/*GEAR*/')[1].split('/*ENDGEAR*/')[0];
const K=new Function('money',q+';return {readGear,gearIndex,gearCall}')(c=>c+'c');
const list=K.readGear(`Slot\tItem\tSource
Head\tLionheart Helm\tBlacksmithing
BiS\tEdgemaster's Handguards\tWorld drop
Rank | Item | Source
- Waist: Warbelt (BiS)
Ring 1: Band of Doom
1. Master’s Robe
https://www.wowhead.com/forever/item=12640/lionheart-helm
Howler's Furs Howler's Furs

Robe of the Archmage`);
A.deepEqual(list.map(x=>[x.slot,x.name,x.id]),[['Head','Lionheart Helm',0],['',"Edgemaster's Handguards",0],['Waist','Warbelt',0],['Ring 1','Band of Doom',0],['','Master’s Robe',0],['','',12640],['',"Howler's Furs",0],['','Robe of the Archmage',0]]);
const find=K.gearIndex({items:[[1,'Helm',1000,2,1,950],[2,"Master's Robe of Magic",500,1,3,null],[3,'Dear Cloak',900,1,1,600],[4,'Belt',1000,1,1,null]],crafts:[[1,'Helm','blacksmithing',980,1,[[9,'Bar',1,980,'buy']]],[4,'Belt','leatherworking',700,1,[]],[5,'Gloves','tailoring',null,1,[[8,'Bolt',2,null,null]]]]});
const call=(n,w)=>{const c=K.gearCall({name:n},find,w);return [c.kind,c.cost]};
A.deepEqual(call('helm'),['buy',1000]);A.deepEqual(call('Belt'),['craft',700]);A.deepEqual(call('Dear Cloak'),['wait',900]);A.deepEqual(call('Master’s Robe'),['buy',500]);
A.deepEqual(call('Gloves'),['craft',null]);A.equal(call('Nothing')[0],'none');A.equal(call('Belt',[{id:4,name:'x'}])[0],'have');A.match(K.gearCall({name:"Master's Robe"},find).why,/3 versions/);
const wn=new Function(fs.readFileSync(path.join(__dirname,'../web/index.html'),'utf8').split('/*WHEN*/')[1].split('/*ENDWHEN*/')[0]+";const money=n=>n+'c';return sellWhen")();
const cv=Array.from({length:24},(_,h)=>h>18&&h<22?1100:980);
A.deepEqual(wn({min:7300,typical:7000,timing:{curve:cv}},0),['wait','Usually 12% higher around 19:00']);A.equal(wn({min:7300,typical:7000,timing:{curve:cv}},20)[0],'now');
A.deepEqual(wn({min:7300,typical:7000,hold:[9000,3,90]},0),['hold','It usually reaches 9000c within 3 days']);A.deepEqual(wn({min:7300,typical:8600},0),['hold','15% under its usual price']);A.equal(wn({min:9000,typical:7000,timing:{curve:cv}},0)[0],'now');
const E={names:{1:'Herb'},items:[{id:1}],vendor:{},recipes:[]};
A.equal(G.readLog('"S|1797000000|A|1|Herb|1|100|0|5",\n"S|1797000000|A|1|Herb|1|100|0|5|#2"').length,2);
A.equal(G.results(G.readLog('W|1797000000|A|5|Junk|1|50'),E).sales,0);
A.equal(G.results(G.readLog('B|1797000000|A|77|Odd Gem|1|50|\nS|1797000900|A|0|Odd Gem|1|100|0|5'),E).profit,45);
A.equal(G.results(G.readLog('B|1797000000|A|77|Odd Gem|2|50||#2'),E).stock[0].name,'Odd Gem');
const other=K.gearIndex({items:[[1,'Band of Flesh',100,1,1,null],[2,'Plain Hood',70,1,1,null]],crafts:[]});
A.equal(K.gearCall({name:'Band of Accuria'},other).kind,'none');A.equal(K.gearCall({name:'Plain Hood of the Owl'},other).kind,'buy');
// Disenchanting: gloves bought at 1000 become 2 dust (worth 300 each) and an essence (600). The cost follows the value.
const X={names:{16204:'Dust',16203:'Essence',3:'Gloves',1:'Hide'},items:[{id:16204,typical:300},{id:16203,typical:600},{id:1,typical:100}],vendor:{},recipes:[[3,1,[[1,4]]]]};
let d=G.results(G.readLog('B|1797000000|A|3|Gloves|1|1000|\nD|1797000900|A|3|Gloves|1|16204:2:Dust,16203:1:Essence\nS|1797086400|A|16204|Dust|2|700|0|35'),X);
A.equal(d.profit,700-35-500);A.equal(d.byStrat[0].key,'disenchant');A.deepEqual(d.stock.map(x=>[x.id,x.n]),[[16203,1]]);
d=G.results(G.readLog('B|1797000000|A|1|Hide|4|400|\nD|1797000900|A|3|Gloves|1|16204:2:Dust\nS|1797086400|A|16204|Dust|2|700|0|35'),X);A.equal(d.profit,665-400);A.equal(d.stock.length,0);
d=G.results(G.readLog('D|1797000900|A|3|Gloves|1|16204:2:Dust\nS|1797086400|A|16204|Dust|2|700|0|35'),X);A.equal(d.byStrat.length,0);A.equal(d.other,665);          // found gear: no known cost
const H=G.readLog('H|1797000010|A|1:5:Hide|||\nH|1797000020|A|1:7:Hide|||1:2:Hide');A.equal(H.length,1);A.equal(G.readLog('H|1797000015|A|1:6:Hide|||',H)[0],'H|1797000020|A|1:7:Hide|||1:2:Hide');
const st=fs.readFileSync(path.join(__dirname,'../web/index.html'),'utf8').split('/*STOCK*/')[1].split('/*ENDSTOCK*/')[0];
const Z=new Function(st+';return {whoHolds,myAuctions,aheadOf,undercutAdvice,postPrice}')(),m=c=>c+'c';
const C={A:{name:'A',ts:1e6,hold:{ts:1,bags:[{id:1,n:5,name:'Hide'}],bank:[{id:1,n:2,name:'Hide'}],mail:[],up:[{id:1,n:3,name:'Hide'}]},bags:{1:7},auctions:[[1,3,100],[1,1,100],[1,2,80]]},B:{name:'B',ts:1e6-90000,bags:{1:4},auctions:[[1,9,90]]}};
A.deepEqual(Z.whoHolds(C)[0].who,{A:{total:10,bags:5,bank:2,'on auction':3},B:{total:13,'bags and bank':4,'on auction':9}});
const au=Z.myAuctions(C,()=>70,1e6+10);A.equal(au.old,1);A.deepEqual(au.rows.map(r=>[r.n,r.p,r.under]),[[2,80,true],[4,100,true]]);
const ah=Z.aheadOf(au.rows[1],[[70,10],[80,2],[100,4]],au.rows);A.deepEqual(ah,{n:10,more:false});
A.match(Z.undercutAdvice(au.rows[1],ah,0,m),/Relist at 70c/);A.match(Z.undercutAdvice(au.rows[1],ah,0,m,100),/^Hold. The price is 30% under/);A.match(Z.undercutAdvice(au.rows[1],ah,90,m),/lose money/);A.match(Z.undercutAdvice(au.rows[1],{n:0,more:false},0,m),/Only your own/);
// The same pricing cases the addon is tested with.
for(const c of JSON.parse(fs.readFileSync(path.join(__dirname,'pricing.json'),'utf8'))){const r=Z.postPrice(c.levels,c.rate,c.usual,c.below),got={price:r.price,base:r.base,skip:r.skip};if(r.most)got.most=r.most;if(r.wait)got.wait=true;if(r.buy)got.gain=r.buy.gain;A.deepEqual(got,{skip:0,...c.want},c.name)}
// 3 cheap ones that sell in an hour don't count; 300 do.
const led=n=>Z.myAuctions({A:{name:'A',ts:1e6,auctions:[[1,4,100]]}},()=>70,1e6+10,{1:[[70,n,0],[100,400,0]]},()=>({rate:100,typical:100})).rows[0];
A.equal(led(3).under,false);A.match(Z.undercutAdvice(led(3),null,0,m,100),/The 3 cheaper ones should be gone soon/);A.equal(led(300).under,true);A.match(Z.undercutAdvice(led(300),null,0,m,100),/^Hold/);
// Only a little cheaper, but gone within two hours: cancelling would waste the deposit.
const near=n=>Z.myAuctions({A:{name:'A',ts:1e6,auctions:[[1,4,100]]}},()=>95,1e6+10,{1:[[95,n,0],[100,400,0]]},()=>({rate:100,typical:100})).rows[0];A.equal(near(5).under,false);A.equal(near(5).plan.skip,5);A.equal(near(50).under,true);
const J=new Function(fs.readFileSync(path.join(__dirname,'../web/index.html'),'utf8').split('/*LOAD*/')[1].split('/*ENDLOAD*/')[0]+';return join')();
A.deepEqual(J({id:1,h:[[1],[2]]},{h:[[2],[3]],ladder:[[9,1,null]]}),{id:1,h:[[1],[2],[3]],ladder:[[9,1,null]]});A.deepEqual(J({h:[[1]]},undefined),{h:[[1]],ladder:[]});
const Q=new Function(fs.readFileSync(path.join(__dirname,'../web/index.html'),'utf8').split('/*RECIPES*/')[1].split('/*ENDRECIPES*/')[0]+';return {gameSources,recipeState,recipeFrom}')();
const kl=G.readLog('K|1797000000|A|tailoring|5,6\nK|1797000100|A|tailoring|5,6,7\nK|1797000000|A|cooking|9\nR|1797000000|tailoring|8~Vendor: Nergal. Cost: 1g^9~Drop: Boss');A.equal(kl.length,3);
A.deepEqual(Q.gameSources(kl),{8:'Vendor: Nergal. Cost: 1g',9:'Drop: Boss'});A.equal(G.results(kl,W).sales,0);
const who=[{name:'A',profs:{tailoring:260},known:{tailoring:new Set([7])}},{name:'B',profs:{tailoring:300}}],cr=(product,skill)=>({prof:'tailoring',product,learn:{skill}});
A.deepEqual(Q.recipeState(cr(7,300),who),{is:'known',who:'A'});A.deepEqual(Q.recipeState(cr(8,250),who),{is:'learn',who:'A'});A.deepEqual(Q.recipeState(cr(8,300),who),{is:'unread',who:'B'});
A.deepEqual(Q.recipeState(cr(8,300),who,'A'),{is:'skill',who:'A',rank:260});A.equal(Q.recipeState({prof:'cooking',product:1},who).is,'none');
A.deepEqual([...Q.recipeFrom({learn:{from:'Drop',auction:5}},'Vendor: X. Faction: Thorium Brotherhood')],['Vendor','Reputation','Auction house']);A.deepEqual([...Q.recipeFrom({learn:{from:'Drop'}},'')],['Drop']);A.deepEqual([...Q.recipeFrom({},'')],['Unknown']);
// The Daily, 3 days and Weekly filters.
const tm=fs.readFileSync(path.join(__dirname,'../web/index.html'),'utf8').split('/*TIMED*/')[1].split('/*ENDTIMED*/')[0],M=new Function(tm+';return {readMoney,timedList}')();
for(const [t,v] of [['50s',5000],['2g',20000],['1g 20s',12000],['1.5g',15000],['7c',7],['',null],['lots',null],['5',null],['0s',null]])A.equal(M.readMoney(t),v,t);
const tl=[{days:1,id:1,cost:100,each:50,profit:500,hit:90},{days:1,id:2,cost:9000,each:900,profit:900,hit:80},{days:3,id:3,cost:100,each:50,profit:500,hit:99}],ids=(d,f)=>M.timedList(tl,d,f).map(c=>c.id).join();
A.equal(ids(1,{}),'2,1');A.equal(ids(3,{}),'3');A.equal(ids(1,{low:200}),'2');A.equal(ids(1,{high:200}),'1');A.equal(ids(1,{each:100}),'2');A.equal(ids(1,{total:501}),'2');A.equal(ids(1,{sort:'price'}),'1,2');A.equal(ids(1,{sort:'hit',low:null}),'1,2');
console.log('plan, gold, gear and timing ok');
