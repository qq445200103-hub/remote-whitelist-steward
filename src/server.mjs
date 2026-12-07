import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {ACTIONS,Sessions,LoginLimiter,verifyPassword} from './core.mjs';
import {OliveTinEngine} from './engine.mjs';

const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const PUBLIC=path.join(root,'public');
const files=new Map([
  ['/', ['index.html','text/html; charset=utf-8']],['/app.js',['app.js','text/javascript; charset=utf-8']],
  ['/style.css',['style.css','text/css; charset=utf-8']],['/manifest.webmanifest',['manifest.webmanifest','application/manifest+json']],
  ['/icon.svg',['icon.svg','image/svg+xml']],['/icon-192.png',['icon-192.png','image/png']],['/icon-512.png',['icon-512.png','image/png']],
  ['/sw.js',['sw.js','text/javascript; charset=utf-8']],['/license.txt',['../LICENSE.txt','text/plain; charset=utf-8']]
]);
class HttpError extends Error {constructor(status,message){super(message);this.status=status;}}
const fail=(status,message)=>{throw new HttpError(status,message);};
async function jsonBody(req) {
  if(!req.headers['content-type']?.startsWith('application/json'))fail(415,'请使用 JSON 请求');
  let data='';for await(const chunk of req){data+=chunk;if(Buffer.byteLength(data)>8192)fail(413,'请求过大');}
  try{return JSON.parse(data);}catch{fail(400,'JSON 格式错误');}
}
export function createPanel(config,engine=new OliveTinEngine(config),audit=()=>{}) {
  if(!config.preview && (!config.publicOrigin?.startsWith('https://') || !config.allowedLogins?.length))throw new Error('缺少 HTTPS 地址或授权用户，拒绝启动');
  const sessions=new Sessions(),limiter=new LoginLimiter();let busy=false;let cachedStatus=null;let cachedAt=0;
  const server=http.createServer(async(req,res)=>{
    const send=(status,obj)=>{res.writeHead(status,{'Content-Type':'application/json; charset=utf-8'});res.end(JSON.stringify(obj));};
    res.setHeader('Cache-Control','no-store');res.setHeader('X-Content-Type-Options','nosniff');res.setHeader('X-Frame-Options','DENY');
    res.setHeader('Referrer-Policy','no-referrer');res.setHeader('Content-Security-Policy',"default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'; object-src 'none'");
    try {
      const host=req.headers.host||'';
      if(host!==new URL(config.publicOrigin).host)fail(403,'访问地址不匹配');
      const route=new URL(req.url,'http://localhost').pathname;
      if(route==='/healthz' && req.method==='GET'){send(200,{ok:true,mode:config.preview?'preview':'production'});return;}
      let identity;
      if(config.preview){if(req.headers['tailscale-user-login'])fail(403,'本地预览不接受代理身份');identity='local-preview';}
      else {identity=req.headers['tailscale-user-login'];if(typeof identity!=='string'||!config.allowedLogins.includes(identity))fail(403,'请使用已授权的 Tailscale 设备连接');}
      if(req.method==='GET' && files.has(route)){
        const [file,type]=files.get(route);const full=path.join(PUBLIC,file);if(!fs.existsSync(full))fail(404,'文件尚未准备');res.writeHead(200,{'Content-Type':type});fs.createReadStream(full).on('error',()=>res.destroy()).pipe(res);return;
      }
      if(req.method==='POST' && req.headers.origin!==config.publicOrigin)fail(403,'请求来源不匹配');
      if(route==='/api/login' && req.method==='POST') {
        if(limiter.blocked(identity))fail(429,'错误次数过多，请 15 分钟后再试');
        const body=await jsonBody(req);
        if(body.username!==config.username || !verifyPassword(body.password,config.password)){limiter.fail(identity);audit({event:'login-failed',identity});fail(401,'账号或密码错误');}
        limiter.clear(identity);const {id,session}=sessions.create(identity);
        res.setHeader('Set-Cookie',`xcl_session=${id}; HttpOnly; SameSite=Strict; Path=/; Max-Age=28800${config.preview?'':'; Secure'}`);
        audit({event:'login',identity});send(200,{csrf:session.csrf});return;
      }
      const sid=req.headers.cookie?.split(';').map(x=>x.trim()).find(x=>x.startsWith('xcl_session='))?.slice(12);
      const session=sessions.get(sid,identity);if(!session)fail(401,'请先登录');
      if(req.method==='POST' && req.headers['x-csrf-token']!==session.csrf)fail(403,'验证已失效，请重新登录');
      if(route==='/api/session' && req.method==='GET'){send(200,{csrf:session.csrf,preview:!!config.preview,identity,actions:Object.entries(ACTIONS).filter(([k])=>k!=='status').map(([id,a])=>({id,...a})),uuDeepLinkVerified:false});return;}
      if(route==='/api/logout' && req.method==='POST'){sessions.items.delete(sid);res.setHeader('Set-Cookie','xcl_session=; HttpOnly; SameSite=Strict; Path=/; Max-Age=0');send(200,{ok:true});return;}
      if(route==='/api/status' && req.method==='GET'){
        if(Date.now()-cachedAt<5000 && cachedStatus){send(200,cachedStatus);return;}
        const value=await engine.run('status');cachedStatus=value;cachedAt=Date.now();send(200,value);return;
      }
      if(route==='/api/confirm' && req.method==='POST'){
        const body=await jsonBody(req);if(!Object.hasOwn(ACTIONS,body.action)||!ACTIONS[body.action].dangerous)fail(400,'无效的操作');
        send(200,{token:sessions.challenge(session,body.action),phrase:ACTIONS[body.action].phrase,expiresIn:30});return;
      }
      if(route==='/api/action' && req.method==='POST') {
        const body=await jsonBody(req);
        if(!Object.hasOwn(ACTIONS,body.action)||body.action==='status')fail(400,'该操作不在白名单中');
        if(config.preview)fail(403,'本地预览已禁用所有电脑操作');
        if(Object.keys(body).some(k=>!['action','token','phrase'].includes(k)))fail(400,'不允许传入额外命令参数');
        if(ACTIONS[body.action].dangerous && !sessions.consume(session,body.action,body.token,body.phrase))fail(403,'请重新确认操作');
        if(busy)fail(409,'上一项操作还在执行');busy=true;
        audit({event:'action-start',identity,action:body.action});
        try{const result=await engine.run(body.action);cachedAt=0;audit({event:'action-finish',identity,action:body.action,ok:true});send(200,result);}
        catch(error){audit({event:'action-finish',identity,action:body.action,ok:false,error:error.message});throw error;}
        finally{busy=false;}return;
      }
      if(route==='/api/source'&&req.method==='GET'){
        const source=path.join(root,'source','xiaochaling-source.zip');
        if(!fs.existsSync(source))fail(404,'源码包尚未生成');
        res.writeHead(200,{'Content-Type':'application/zip','Content-Disposition':'attachment; filename="xiaochaling-source.zip"'});fs.createReadStream(source).pipe(res);return;
      }
      fail(404,'地址不存在');
    }catch(error){if(!res.headersSent)send(error.status||502,{ok:false,error:error.message});else res.destroy();}
  });
  server.requestTimeout=15000;server.headersTimeout=10000;return server;
}
if(process.argv[1] && path.resolve(process.argv[1])===fileURLToPath(import.meta.url)) {
  const configPath=process.env.XCL_CONFIG || path.join(root,'private','settings.json');
  const config=JSON.parse(fs.readFileSync(configPath,'utf8').replace(/^\uFEFF/,''));
  const audit=entry=>{fs.mkdirSync(path.join(root,'logs'),{recursive:true});const file=path.join(root,'logs',`audit-${new Date().toISOString().slice(0,10)}.jsonl`);fs.appendFileSync(file,JSON.stringify({at:new Date().toISOString(),...entry})+'\n');};
  const server=createPanel(config,undefined,audit);
  server.listen(config.port||17401,'127.0.0.1',()=>console.log(`小茶灵远程管家 ${config.preview?'本地预览':'生产'}: ${config.publicOrigin}`));
}
