import {ethers} from 'ethers'; import fs from 'fs';
const p=new ethers.JsonRpcProvider('http://127.0.0.1:8546'); 
const art=n=>JSON.parse(fs.readFileSync(`/tmp/orig/out/${n==="MyTourEscrow"?"TourEscrow":n}.sol/${n}.json`));
const w0=ethers.Wallet.fromPhrase('test test test test test test test test test test test junk').connect(p); const w=new ethers.NonceManager(w0);
const accts=[...Array(8)].map((_,i)=>ethers.HDNodeWallet.fromPhrase('test test test test test test test test test test test junk',undefined,`m/44'/60'/0'/0/${i}`).connect(p)).map(x=>x);
const dep=async(n,s=w)=>{const a=art(n);const c=await new ethers.ContractFactory(a.abi,a.bytecode.object,s).deploy();await c.waitForDeployment();return c;};
const st=a=>{a.sort((x,y)=>x-y);const m=a.reduce((s,x)=>s+x,0)/a.length;return {n:a.length,mean:+m.toFixed(1),min:a[0],max:a[a.length-1]};};
const out={};
const res=await dep('SmartReservation'), tr=await dep('TraceabilityTransaction');
let g=[];for(let i=0;i<30;i++){const id='BK-'+i;const r=await (await res.makeReservation(id,'Wisatawan '+i,'2026-12-0'+(1+i%9),'Hotel Palembang '+(i%10))).wait();g.push(Number(r.gasUsed));} out.makeReservation=st(g);
g=[];for(let i=0;i<30;i++){const r=await (await tr.recordTransaction('SETTLEMENT','node-'+(i%6),1000+i,ethers.id('BK-'+i))).wait();g.push(Number(r.gasUsed));} out.recordTransaction=st(g);
g=[];let gs=[];for(let i=0;i<30;i++){const t=accts[1+(i%6)];const c=await dep('TourPackageEscrow');const ms=[accts[7].address,ethers.Wallet.createRandom().address,ethers.Wallet.createRandom().address,ethers.Wallet.createRandom().address];
 const r0=await (await c.setPackage(ms,Array(4).fill(ethers.parseEther('0.001')),t.address,{value:ethers.parseEther('0.004')})).wait();gs.push(Number(r0.gasUsed));
 const r=await (await c.connect(new ethers.NonceManager(t)).completeActivity(i%4)).wait();g.push(Number(r.gasUsed));} out.completeActivity=st(g); out.setPackage_4vendor=st(gs);
const m=await dep('MyTourEscrow'); try{await m.triggerEvent.staticCall(0);out.MyTourEscrow='executable'}catch(e){out.MyTourEscrow_triggerEvent='REVERT: '+(e.reason||e.shortMessage)}
console.log(JSON.stringify(out,null,1)); fs.writeFileSync('/home/user/workspace/gas_kontrak_asli.json',JSON.stringify(out,null,1));
