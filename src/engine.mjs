export class OliveTinEngine {
  constructor({engineUrl='http://localhost:17402',engineUser}) {
    if(!/^http:\/\/127\.0\.0\.1:\d+$/.test(engineUrl))throw new Error('OliveTin 必须仅在本机监听');
    this.url=engineUrl;this.user=engineUser;
  }
  async rpc(method,body) {
    const response=await fetch(`${this.url}/api/${method}`,{
      method:'POST',headers:{'Content-Type':'application/json','Connect-Protocol-Version':'1','X-XCL-Engine-User':this.user},
      body:JSON.stringify(body),signal:AbortSignal.timeout(45000)
    });
    const value=await response.json();
    if(!response.ok)throw new Error(`OliveTin ${response.status}: ${value.message || '请求失败'}`);
    return value;
  }
  async run(action) {
    const response=await this.rpc('StartActionAndWait',{actionId:action,arguments:[]});
    const result=response.logEntry;
    if(!result)throw new Error('OliveTin 返回格式不匹配，未确认执行结果');
    if(result.blocked || result.timedOut || !result.executionFinished)throw new Error('OliveTin 操作被阻止、超时或尚未完成，未报告成功');
    if(Number(result.exitCode||0)!==0)throw new Error((result.output||`操作失败，退出码 ${result.exitCode}`).slice(0,4000));
    const output=result.output||'';
    try { return {ok:true,...JSON.parse(output.trim())}; }catch{return {ok:true,message:output.trim()||'操作已完成'};}
  }
}
