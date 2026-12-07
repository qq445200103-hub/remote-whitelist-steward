import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {randomBytes} from 'node:crypto';
import {createPanel} from './server.mjs';
import {hashPassword} from './core.mjs';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const privateDir=path.join(root,'private');fs.mkdirSync(privateDir,{recursive:true});
const password=randomBytes(15).toString('base64url');
fs.writeFileSync(path.join(privateDir,'preview-login.txt'),`仅本机预览\n地址：http://localhost:17401\n账号：admin\n密码：${password}\n全部控制操作已禁用。\n`);
const config={preview:true,publicOrigin:'http://localhost:17401',username:'admin',password:hashPassword(password)};
const engine={run:async()=>{
  const first=os.cpus().map(x=>x.times);await new Promise(r=>setTimeout(r,200));const last=os.cpus().map(x=>x.times);let total=0,idle=0;
  for(let i=0;i<first.length;i++){for(const k of Object.keys(first[i]))total+=last[i][k]-first[i][k];idle+=last[i].idle-first[i].idle;}
  const disks=[];for(const drive of ['C:\\','D:\\','E:\\']){try{const s=fs.statfsSync(drive);disks.push({name:drive,totalGB:Math.round(s.blocks*s.bsize/2**30),freeGB:Math.round(s.bavail*s.bsize/2**30),usedPercent:Math.round((1-s.bavail/s.blocks)*100)});}catch{}}
  return {ok:true,computer:os.hostname(),cpuPercent:total?Math.round((1-idle/total)*100):null,memoryPercent:Math.round((1-os.freemem()/os.totalmem())*100),uuService:'Unknown',disks,warnings:['本地预览：服务和 Tailscale 接口受限，UU 状态未读取。所有控制操作已禁用。']};
}};
const server=createPanel(config,engine);
server.listen(17401,'127.0.0.1',()=>console.log('本地预览已启动 http://localhost:17401；凭据见 private/preview-login.txt；电脑操作已禁用'));
