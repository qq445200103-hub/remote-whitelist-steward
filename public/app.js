const $=s=>document.querySelector(s);let csrf='',preview=false,working=false,confirmation=null;
const notice=(text,isPreview=false)=>{const el=$('#notice');el.textContent=text;el.classList.toggle('preview',isPreview);el.hidden=!text;};
async function api(route,body) {
  const response=await fetch('/api/'+route,{method:body?'POST':'GET',credentials:'same-origin',headers:body?{'Content-Type':'application/json','X-CSRF-Token':csrf}:{},body:body?JSON.stringify(body):undefined,signal:AbortSignal.timeout(50000)});
  const data=await response.json();if(!response.ok){if(response.status===401 && route!=='login')showLogin();throw new Error(data.error||'连接失败');}return data;
}
function showLogin(){$('#login').hidden=false;$('#dashboard').hidden=true;$('#logout').hidden=true;csrf='';}
async function loadSession(){const s=await api('session');csrf=s.csrf;preview=s.preview;$('#login').hidden=true;$('#dashboard').hidden=false;$('#logout').hidden=false;if(preview)notice('本地预览：所有电脑操作已禁用，状态显示实际可读取的数据。',true);await refresh();}
async function refresh(){try{const s=await api('status');$('#online').textContent='电脑在线';$('#cpu').textContent=s.cpuPercent==null?'未读取':s.cpuPercent+'%';$('#memory').textContent=s.memoryPercent==null?'未读取':s.memoryPercent+'%';$('#uu').textContent=s.uuService==='Running'?'运行中':s.uuService==='Stopped'?'已停止':'未读取';$('#last-update').textContent='最后更新 '+new Date().toLocaleTimeString('zh-CN');const disks=$('#disks');disks.replaceChildren();for(const d of s.disks||[]){const el=document.createElement('div');el.className='disk';el.textContent=`${d.name}  可用 ${d.freeGB} GB / 共 ${d.totalGB} GB`;const bar=document.createElement('progress');bar.max=100;bar.value=d.usedPercent;el.append(bar);disks.append(el);}if(s.warnings?.length)notice(s.warnings.join('；'));}catch(e){$('#online').textContent='连接中断';$('#last-update').textContent='上次数据已过期';$('#cpu').textContent='—';$('#memory').textContent='—';$('#uu').textContent='—';notice(e.message);}}
function help(title,paragraphs){$('#help-title').textContent=title;const box=$('#help-body');box.replaceChildren(...paragraphs.map(t=>{const p=document.createElement('p');p.textContent=t;return p;}));$('#help-dialog').showModal();}
$('#login-form').addEventListener('submit',async e=>{e.preventDefault();const b=e.submitter;b.disabled=true;try{const f=new FormData(e.target);await api('login',{username:f.get('username'),password:f.get('password')});e.target.password.value='';notice('');await loadSession();}catch(e){notice(e.message);}finally{b.disabled=false;}});
$('#logout').onclick=async()=>{try{await api('logout',{});}finally{showLogin();}};$('#refresh').onclick=refresh;
const names={'uu-recover':'恢复 UU 远程','restart':'重启电脑','shutdown':'关闭电脑','cancel-power':'取消重启 / 关机','open-wechat':'打开微信','open-browser':'打开浏览器','open-toolbox':'打开小茶灵工具箱','taildrop-receive':'接收手机文件','open-inbox':'打开接收文件夹'};
async function execute(body){if(working)return;working=true;document.querySelectorAll('[data-action]').forEach(b=>b.disabled=true);$('#result').textContent='正在执行，请稍候…';try{const s=await api('action',body);$('#result').textContent=s.message||JSON.stringify(s,null,2);$('#result-time').textContent=new Date().toLocaleTimeString('zh-CN');}catch(e){$('#result').textContent=e.message;}finally{working=false;document.querySelectorAll('[data-action]').forEach(b=>b.disabled=false);}}
for(const button of document.querySelectorAll('[data-action]'))button.onclick=async()=>{
  const action=button.dataset.action;if(preview){notice('本地预览已禁用电脑操作。');return;}
  try{if(['restart','shutdown'].includes(action)){const c=await api('confirm',{action});confirmation={action,...c};$('#confirm-title').textContent=names[action];$('#confirm-description').textContent=`电脑将在 120 秒后${action==='restart'?'重启':'关闭'}，远程连接会中断。Windows 可能强制关闭未保存的程序，请先保存文件。30 秒内输入“${c.phrase}”确认。`;$('#confirm-phrase').value='';$('#confirm-phrase').placeholder=c.phrase;$('#confirm-run').disabled=true;$('#confirm-dialog').showModal();$('#confirm-phrase').focus();}
  else if(action==='uu-recover'){if(confirm('确定运行已有的 UU 恢复任务吗？恢复时远程连接可能短暂中断。'))await execute({action});}
  else await execute({action});}catch(e){notice(e.message);}
};
$('#confirm-phrase').oninput=()=>{$('#confirm-run').disabled=$('#confirm-phrase').value!==confirmation?.phrase;};
$('#confirm-dialog').addEventListener('close',()=>{if($('#confirm-dialog').returnValue==='run'&&confirmation){const c=confirmation;confirmation=null;execute({action:c.action,token:c.token,phrase:$('#confirm-phrase').value});}});
$('#uu-mobile').onclick=()=>help('打开 UU 手机 App',['暂未验证到可用的官方网页跳转协议，本按钮不会伪造“已打开”结果。','请返回手机桌面，打开已经安装的 UU 远程 App，选择 xiaoyumi。电脑异常时，可先在本页点击“恢复 UU 远程”。']);
$('#install-help').onclick=()=>help('添加到手机桌面',['iPhone / iPad：用 Safari 打开管家 HTTPS 地址，点击分享，选择“添加到主屏幕”。','安卓手机：用 Chrome 或 Edge 打开管家 HTTPS 地址，点菜单，选择“添加到主屏幕”或“安装应用”。','使用前保持手机 Tailscale 已连接。电脑关机后网页会显示连接中断。']);
$('#help-close').onclick=()=>$('#help-dialog').close();
if('serviceWorker'in navigator)navigator.serviceWorker.register('/sw.js').catch(()=>{});
setInterval(()=>{if(!$('#dashboard').hidden&&!document.hidden&&!working)refresh();},20000);
loadSession().catch(()=>showLogin());
