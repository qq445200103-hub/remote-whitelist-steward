import {test} from 'node:test';
import assert from 'node:assert/strict';
import {once} from 'node:events';
import {Readable,Writable} from 'node:stream';
import {createPanel} from '../src/server.mjs';
import {hashPassword,verifyPassword,Sessions} from '../src/core.mjs';
import {OliveTinEngine} from '../src/engine.mjs';

const password='测试面板-password-1234';
const origin='https://xiaoyumi.test.ts.net:8443';
async function fixture(t,extra={}) {
  const calls=[];const server=createPanel({publicOrigin:origin,username:'admin',password:hashPassword(password),allowedLogins:['owner@example.com'],...extra},{run:async(action)=>{calls.push(action);return {ok:true,message:'测试替身已完成',cpuPercent:12};}});
  const sockets=process.env.XCL_SOCKET_TESTS==='1';
  if(sockets){server.listen(0,'127.0.0.1');await once(server,'listening');t.after(()=>new Promise(r=>server.close(r)));}
  const port=server.address()?.port;
  async function request(route,{body,headers={},cookie,method}={}){
    const requestHeaders={host:new URL(extra.publicOrigin||origin).host,'tailscale-user-login':'owner@example.com',origin:extra.publicOrigin||origin,...(body?{'content-type':'application/json'}:{}),...(cookie?{cookie}:{}),...Object.fromEntries(Object.entries(headers).map(([k,v])=>[k.toLowerCase(),v]))};
    if(!sockets){
      // Exercise the real HTTP handler in process; this does not test TCP or Serve.
      const req=Readable.from(body?[JSON.stringify(body)]:[]);req.url=route;req.method=method||(body?'POST':'GET');req.headers=requestHeaders;
      const responseHeaders={};let responseBody='';
      const res=new Writable({write(chunk,encoding,callback){responseBody+=chunk.toString();callback();}});
      res.statusCode=200;res.setHeader=(k,v)=>{responseHeaders[k.toLowerCase()]=k.toLowerCase()==='set-cookie'&&typeof v==='string'?[v]:v;};res.writeHead=(status,h={})=>{res.statusCode=status;res.headersSent=true;for(const[k,v]of Object.entries(h))res.setHeader(k,v);};
      const done=once(res,'finish');server.emit('request',req,res);await done;
      let data;try{data=JSON.parse(responseBody);}catch{data=responseBody;}return {status:res.statusCode,headers:responseHeaders,data};
    }
    const http=await import('node:http');
    return new Promise((resolve,reject)=>{
      const req=http.request({hostname:'127.0.0.1',port,path:route,method:method||(body?'POST':'GET'),headers:requestHeaders},res=>{let text='';res.on('data',c=>text+=c);res.on('end',()=>{let data;try{data=JSON.parse(text);}catch{data=text;}resolve({status:res.statusCode,headers:res.headers,data});});});req.on('error',reject);req.end(body?JSON.stringify(body):undefined);
    });
  }
  async function login(){const r=await request('/api/login',{body:{username:'admin',password},headers:extra.preview?{'Tailscale-User-Login':''}:{}});assert.equal(r.status,200);return {cookie:r.headers['set-cookie'][0].split(';')[0],csrf:r.data.csrf};}
  return {request,login,calls};
}
test('密码哈希支持中文，错误密码被拒绝',()=>{const h=hashPassword(password);assert(verifyPassword(password,h));assert(!verifyPassword('bad',h));assert(!verifyPassword(null,h));});
test('任意非空短数字密码可哈希并保留前导零，空密码被拒绝',()=>{for(const p of ['0','0007','123456','0123456789']){const h=hashPassword(p);assert(verifyPassword(p,h));assert(!verifyPassword(p+'9',h));}assert.throws(()=>hashPassword(''));assert.throws(()=>hashPassword(123456));assert.throws(()=>hashPassword('1'.repeat(257)));});
test('短数字密码可通过实际登录处理，错误密码仍被拒绝',async t=>{const f=await fixture(t,{password:hashPassword('0007')});assert.equal((await f.request('/api/login',{body:{username:'admin',password:'0007'}})).status,200);assert.equal((await f.request('/api/login',{body:{username:'admin',password:'7'}})).status,401);assert.equal((await f.request('/api/login',{body:{username:'admin',password:''}})).status,401);});
test('无授权 Tailscale 身份不能访问；伪造 Host 被拒绝',async t=>{const f=await fixture(t);for(const headers of [{'Tailscale-User-Login':''},{'Tailscale-User-Login':'stranger@example.com'},{Host:'evil.example'}]){assert.equal((await f.request('/',{headers})).status,403);}assert.equal(f.calls.length,0);});
test('登录前禁止状态与操作，原生 OliveTin API 不对手机开放',async t=>{const f=await fixture(t);assert.equal((await f.request('/api/status')).status,401);assert.equal((await f.request('/api/action',{body:{action:'uu-recover'}})).status,401);const s=await f.login();assert.equal((await f.request('/olivetin.api.v1.OliveTinApiService/StartActionAndWait',{cookie:s.cookie,body:{actionId:'restart'},headers:{'X-CSRF-Token':s.csrf}})).status,404);assert.deepEqual(f.calls,[]);});
test('CSRF 与跨站来源保护，成功登录 Cookie 为 Secure/HttpOnly',async t=>{const f=await fixture(t);const l=await f.request('/api/login',{body:{username:'admin',password}});assert.match(l.headers['set-cookie'][0],/Secure/);assert.match(l.headers['set-cookie'][0],/HttpOnly/);const s=await f.login();assert.equal((await f.request('/api/action',{cookie:s.cookie,body:{action:'uu-recover'}})).status,403);assert.equal((await f.request('/api/action',{cookie:s.cookie,body:{action:'uu-recover'},headers:{'X-CSRF-Token':s.csrf,Origin:'https://evil.example'}})).status,403);assert.deepEqual(f.calls,[]);});
test('命令注入与额外参数均被拒绝；会话不能换身份',async t=>{const f=await fixture(t);const s=await f.login();for(const body of [{action:'restart; calc'},{action:'__proto__'},{action:'open-browser',command:'calc'},{action:'uu-recover',arguments:['anything']}])assert.equal((await f.request('/api/action',{cookie:s.cookie,body,headers:{'X-CSRF-Token':s.csrf}})).status,400);assert.equal((await f.request('/api/status',{cookie:s.cookie,headers:{'Tailscale-User-Login':'other@example.com'}})).status,403);assert.deepEqual(f.calls,[]);});
test('重启/关机必须确认，token 单次、绑定动作；这里只调用替身',async t=>{const f=await fixture(t);const s=await f.login();const headers={'X-CSRF-Token':s.csrf};assert.equal((await f.request('/api/action',{cookie:s.cookie,headers,body:{action:'restart'}})).status,403);const c=await f.request('/api/confirm',{cookie:s.cookie,headers,body:{action:'restart'}});assert.equal(c.status,200);const body={action:'restart',token:c.data.token,phrase:'确认重启'};assert.equal((await f.request('/api/action',{cookie:s.cookie,headers,body})).status,200);assert.equal((await f.request('/api/action',{cookie:s.cookie,headers,body})).status,403);assert.deepEqual(f.calls,['restart']);});
test('确认过期和跨动作重放被拒绝',()=>{let now=1000;const sessions=new Sessions(()=>now);const {session}=sessions.create('owner');const token=sessions.challenge(session,'restart');assert.equal(sessions.consume(session,'shutdown',token,'确认关机'),false);const token2=sessions.challenge(session,'restart');now+=31000;assert.equal(sessions.consume(session,'restart',token2,'确认重启'),false);});
test('五次错误密码后限流，合法退出后会话失效',async t=>{const f=await fixture(t);const s=await f.login();await f.request('/api/logout',{cookie:s.cookie,headers:{'X-CSRF-Token':s.csrf},body:{}});assert.equal((await f.request('/api/status',{cookie:s.cookie})).status,401);for(let i=0;i<5;i++)assert.equal((await f.request('/api/login',{body:{username:'admin',password:'wrong'}})).status,401);assert.equal((await f.request('/api/login',{body:{username:'admin',password}})).status,429);});
test('本地预览全部控制操作禁用；静态页面、PWA 和真实读取状态可用',async t=>{const f=await fixture(t,{preview:true,publicOrigin:'http://localhost:17401'});const s=await f.login();const headers={'Tailscale-User-Login':'','X-CSRF-Token':s.csrf};assert.equal((await f.request('/api/action',{cookie:s.cookie,headers,body:{action:'uu-recover'}})).status,403);for(const p of ['/','/app.js','/manifest.webmanifest','/sw.js'])assert.equal((await f.request(p,{headers})).status,200);assert.equal((await f.request('/api/status',{cookie:s.cookie,headers})).status,200);assert.deepEqual(f.calls,['status']);});
test('OliveTin 适配器拒绝非本机地址和未完成/被阻止的结果',async()=>{assert.throws(()=>new OliveTinEngine({engineUrl:'http://0.0.0.0:1337'}));const engine=new OliveTinEngine({engineUser:'test'});for(const result of [{blocked:true,executionFinished:true},{timedOut:true,executionFinished:true},{output:'queued'}]){engine.rpc=async()=>({logEntry:result});await assert.rejects(()=>engine.run('status'));}engine.rpc=async()=>({logEntry:{executionFinished:true,exitCode:0,output:'{"cpuPercent":10}'}});assert.equal((await engine.run('status')).cpuPercent,10);});
test('适配器使用已核对的 3000.21.0 前端 API 和固定身份，不转发用户命令',async t=>{let request;t.mock.method(globalThis,'fetch',async(url,options)=>{request={url,options};return {ok:true,json:async()=>({logEntry:{executionFinished:true,exitCode:0,output:'{"ok":true}'}})};});const engine=new OliveTinEngine({engineUser:'internal-test'});await engine.run('uu-recover');assert.equal(request.url,'http://localhost:17402/api/StartActionAndWait');assert.equal(request.options.headers['X-XCL-Engine-User'],'internal-test');assert.deepEqual(JSON.parse(request.options.body),{actionId:'uu-recover',arguments:[]});});
