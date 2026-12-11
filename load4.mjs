import {ethers} from 'ethers'; import fs from 'fs';
const B=JSON.parse(fs.readFileSync('build_orig.json','utf8'));
const p=process.env.WS?new ethers.WebSocketProvider('ws://127.0.0.1:8545'):(()=>{const fr=new ethers.FetchRequest('http://127.0.0.1:8545');fr.timeout=900000;const q=new ethers.JsonRpcProvider(fr,undefined,{batchMaxCount:1,cacheTimeout:-1});q.pollingInterval=200;return q;})();
const accts=await p.send('eth_accounts',[]);
const signer=i=>new ethers.JsonRpcSigner(p,accts[i]);
const fac=(n,s)=>new ethers.ContractFactory(B[n].abi,B[n].evm.bytecode.object,s);
const auto=async()=>{};
const mineUntil=async ps=>{const all=Promise.all(ps);let done=false;all.then(()=>done=true);while(!done){await p.send('evm_mine',[]);await new Promise(r=>setTimeout(r,30));}return all;};
const [res,tr]=await mineUntil([fac('SmartReservation',signer(0)).deploy().then(c=>c.waitForDeployment()),fac('TraceabilityTransaction',signer(0)).deploy().then(c=>c.waitForDeployment())]);

const RATES=[2,5,10,20,40];const W=48;const out=[];let uid=1;
let seed=20261126;const rnd=()=>{seed=(seed*1103515245+12345)%2147483648;return seed/2147483648;};
const stats=a=>{a=[...a].sort((x,y)=>x-y);const n=a.length,m=a.reduce((s,x)=>s+x,0)/n,sd=Math.sqrt(a.reduce((s,x)=>s+(x-m)**2,0)/(n-1||1));return {n,mean:m,median:n%2?a[(n-1)/2]:(a[n/2-1]+a[n/2])/2,sd,p95:a[Math.min(n-1,Math.ceil(0.95*n)-1)],min:a[0],max:a[n-1]};};
async function run(workload,rate){
  const N=rate*W;let calls=[];
  if(workload==='escrow'){const K=4;const M=Math.ceil(N/K);
    const cs=await mineUntil([...Array(M)].map((_,i)=>{const s=signer(1+(i%990));return fac('TourPackageEscrow',s).deploy().then(c=>c.waitForDeployment()).then(c=>c.setPackage([accts[999],accts[998],accts[997],accts[996]],Array(K).fill(ethers.parseEther('0.001')),s.address,{value:ethers.parseEther('0.004')}).then(t=>t.wait()).then(()=>[c,s]));}));
    for(const [c,s] of cs)for(let k=0;k<K&&calls.length<N;k++)calls.push(()=>c.connect(s).completeActivity(k));}
  else for(let i=0;i<N;i++){const s=signer(1+(i%990));const id='BK-'+(uid++);
    calls.push(workload==='reservation'?()=>res.connect(s).makeReservation(id,'Wisatawan '+i,'2026-12-0'+(1+i%9),'Hotel Palembang '+(i%10)):()=>tr.connect(s).recordTransaction('SETTLEMENT','node-'+(i%6),1000+i,ethers.id(id)));}
  const b0=await p.getBlockNumber();while(await p.getBlockNumber()===b0)await new Promise(r=>setTimeout(r,50));
  const t0=Date.now();let at=0;const sched=calls.map(()=>{at+=-Math.log(1-rnd())/rate*1000;return at;});
  const rec=await Promise.all(calls.map(async (f,i)=>{await new Promise(r=>setTimeout(r,sched[i]));const ts=Date.now();try{const tx=await f();const r=await p.waitForTransaction(tx.hash,1,300000);return {ok:r&&r.status===1,lat:Date.now()-ts,tc:Date.now(),gas:r?Number(r.gasUsed):0,blk:r?r.blockNumber:0};}catch(e){return {ok:false,err:String(e.shortMessage||e.message).slice(0,80)};}}));
  const ok=rec.filter(r=>r.ok);const tend=Math.max(...ok.map(r=>r.tc));
  const blks=[...new Set(ok.map(r=>r.blk))];let gu=[];for(const b of blks){const B=await p.getBlock(b);gu.push(Number(B.gasUsed)/Number(B.gasLimit)*100);}
  const row={workload,rate,N,offeredTps:N/(sched[N-1]/1000),success:ok.length,failed:N-ok.length,blocks:blks.length,durS:(tend-t0)/1000,tps:ok.length/((tend-t0)/1000),lat:stats(ok.map(r=>r.lat)),gas:stats(ok.map(r=>r.gas)),blockUtil:stats(gu),errs:rec.filter(r=>!r.ok).map(r=>r.err).slice(0,3)};
  console.log(JSON.stringify(row));out.push(row);
  fs.writeFileSync(process.env.OUT,JSON.stringify(out,null,1));
}
const JOBS=JSON.parse(process.env.JOBS);for(const [w,r] of JOBS)await run(w,r);
