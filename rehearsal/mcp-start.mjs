import {spawn} from "node:child_process";
const [name,...cmd]=process.argv.slice(2); const p=spawn(cmd[0],cmd.slice(1),{stdio:["pipe","pipe","pipe"]});
let b="",err=""; const t0=Date.now(); const send=o=>p.stdin.write(JSON.stringify(o)+"\n");
p.stderr.on("data",d=>err+=d);
p.stdout.on("data",d=>{b+=d;let i;while((i=b.indexOf("\n"))>=0){const l=b.slice(0,i);b=b.slice(i+1);let m;try{m=JSON.parse(l)}catch{continue}
 if(m.id===1){console.log(name,"initialized in",((Date.now()-t0)/1000).toFixed(1)+"s",JSON.stringify(m.result?.serverInfo??m.error).slice(0,120));send({jsonrpc:"2.0",method:"notifications/initialized"});send({jsonrpc:"2.0",id:2,method:"tools/list"})}
 if(m.id===2){console.log(name,m.result?.tools?.length,"tools");p.kill();process.exit(0)}}});
send({jsonrpc:"2.0",id:1,method:"initialize",params:{protocolVersion:"2025-06-18",capabilities:{},clientInfo:{name:"check",version:"1"}}});
setTimeout(()=>{console.log(name,"NO ANSWER in 50s; stderr:",err.slice(-200).replace(/[A-Za-z0-9_-]{24,}/g,"<redacted>"));p.kill();process.exit(1)},50000);
