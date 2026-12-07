import { randomBytes, scryptSync, timingSafeEqual } from 'node:crypto';

export const ACTIONS = Object.freeze({
  status: {title:'刷新电脑状态'},
  'uu-recover': {title:'恢复 UU 远程'},
  restart: {title:'重启电脑', phrase:'确认重启', dangerous:true},
  shutdown: {title:'关闭电脑', phrase:'确认关机', dangerous:true},
  'cancel-power': {title:'取消重启 / 关机'},
  'open-wechat': {title:'打开微信'},
  'open-browser': {title:'打开浏览器'},
  'open-toolbox': {title:'打开小茶灵工具箱'},
  'taildrop-receive': {title:'接收 Taildrop 文件'},
  'open-inbox': {title:'打开接收文件夹'}
});
export function hashPassword(password, salt=randomBytes(16).toString('hex')) {
  if (typeof password !== 'string' || password.length < 1 || password.length > 256) throw new Error('密码不能为空，最多 256 个字符');
  return {salt, hash:scryptSync(password,salt,64).toString('hex')};
}
export function verifyPassword(password, stored) {
  if (typeof password !== 'string' || password.length < 1 || password.length > 256) return false;
  const actual=scryptSync(password,stored.salt,64); const expected=Buffer.from(stored.hash,'hex');
  return actual.length === expected.length && timingSafeEqual(actual,expected);
}
export class Sessions {
  constructor(now=()=>Date.now()) { this.now=now; this.items=new Map(); }
  create(identity) {
    this.sweep();
    const id=randomBytes(32).toString('hex');
    const session={identity,csrf:randomBytes(24).toString('hex'),expires:this.now()+8*3600e3,challenges:new Map()};
    this.items.set(id,session); return {id,session};
  }
  get(id,identity) { const s=this.items.get(id); if (!s || s.identity!==identity || s.expires<=this.now()) {this.items.delete(id); return null;} return s; }
  sweep() { for (const [k,v] of this.items) if(v.expires<=this.now())this.items.delete(k); }
  challenge(s,action) {
    if(!Object.hasOwn(ACTIONS,action) || !ACTIONS[action].dangerous)throw new Error('操作不支持确认');
    const token=randomBytes(24).toString('hex'); s.challenges.clear(); s.challenges.set(token,{action,expires:this.now()+30e3}); return token;
  }
  consume(s,action,token,phrase) {
    const c=s.challenges.get(token); s.challenges.delete(token);
    return !!c && c.action===action && c.expires>this.now() && ACTIONS[action].phrase===phrase;
  }
}
export class LoginLimiter {
  constructor(now=()=>Date.now()) {this.now=now;this.entries=new Map();}
  blocked(key) { const e=this.entries.get(key); return !!e && e.until>this.now() && e.count>=5; }
  fail(key) { for(const[k,v]of this.entries)if(v.until<=this.now())this.entries.delete(k); const e=this.entries.get(key); this.entries.set(key,{count:e&&e.until>this.now()?e.count+1:1,until:this.now()+15*60e3}); }
  clear(key) {this.entries.delete(key);}
}
