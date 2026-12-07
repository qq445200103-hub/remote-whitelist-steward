import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {spawn} from 'node:child_process';
import net from 'node:net';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
fs.mkdirSync(path.join(root,'logs'),{recursive:true});
let stopping=false;const children=new Set();
function supervise(name,file,args,cwd){
  const log=fs.openSync(path.join(root,'logs',`${name}.log`),'a');
  const p=spawn(file,args,{cwd,windowsHide:true,stdio:['ignore',log,log],env:process.env});fs.closeSync(log);children.add(p);
  p.on('error',e=>{fs.appendFileSync(path.join(root,'logs','supervisor.log'),`${new Date().toISOString()} ${name}: ${e.message}\n`);});
  p.on('close',code=>{children.delete(p);if(!stopping){fs.appendFileSync(path.join(root,'logs','supervisor.log'),`${new Date().toISOString()} ${name} exited ${code}; restarting in 5 seconds\n`);setTimeout(()=>supervise(name,file,args,cwd),5000);}});
}
// An OS-owned named pipe avoids stale PID files preventing startup after reboot.
const singleton=net.createServer(socket=>socket.destroy());
singleton.on('error',error=>{if(error.code==='EADDRINUSE')process.exit(0);console.error(error);process.exit(1);});
singleton.listen('\\\\.\\pipe\\XiaochalingRemote-Supervisor-V1',()=>{
  supervise('olivetin',path.join(root,'vendor','OliveTin.exe'),['-configdir',path.join(root,'private')],path.join(root,'vendor'));
  supervise('panel',process.execPath,[path.join(root,'src','server.mjs')],root);
});
function stop(){stopping=true;for(const p of children)p.kill();singleton.close();setTimeout(()=>process.exit(0),300);}
process.on('SIGINT',stop);process.on('SIGTERM',stop);
