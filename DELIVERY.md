# 小茶灵远程管家 V1 交付记录

日期：2026-11-05（北京时间）

修订 V1.0.3：按用户要求允许任意非空的短数字密码（1–256 个字符），安装器与后端哈希规则同步修改，前导零保留。错误输入改为在同一次安装中重试，不因长度或两次不一致退出安装。仍要求授权 Tailscale 用户及面板密码，保留 scrypt、限流与电源二次确认。本修订不实际执行部署或电源操作。

修订 V1.0.2：修复 Windows PowerShell 5.1 将 Tailscale 子命令数组合并为一个字符串的问题。安装器 4 处及回滚 2 处改为显式 -ArgumentList 数组，共用 Invoke-XclTailscale。6 组参数经实际 Node 子进程回报逐项比对通过，含 status/--json、Serve 查询/启用/关闭、中文空格路径。另测试原生命令失败被拒绝、生产调用位置均使用命名参数。这里只检查参数和版本，不执行 Serve 变更。本次用户报错仍发生在创建安装目录之前。

修订 V1.0.1：修复 Windows PowerShell 5.1 调用 Node.js 内联表达式时丢失引号，导致 Node 26.3.0 被误判为低版本的问题。改为直接读取 node.exe --version，并单独处理读取失败、输出异常和版本过低。安装器和测试共用同一检查函数，已在真实 Windows PowerShell 5.1 中调用本机 Node 验证。旧脚本保存在项目 backups\node-version-* 中。用户此次失败发生在创建安装目录之前；本机未发现 C:\ProgramData\XiaochalingRemote。

**当前状态：代码与安装器已完成准备；系统部署尚未完成。**

## 已完成的代码

中文手机面板、CPU/内存/磁盘/UU 状态动作、复用现有 UU 恢复任务、重启/关机二次确认、取消电源操作、微信/浏览器/工具箱固定路径启动、Taildrop 原生互传说明与接收/收件夹动作、手机桌面 manifest 与 PNG 图标、HTTPS/Tailscale 身份与密码认证、CSRF/限流、OliveTin 原生 ACL 和 exec 白名单、自启动安装与回滚脚本、AGPL 许可证及源码提供。

## 尚未完成或验证

| 项目 | 真实状态 |
| --- | --- |
| 手机访问地址 | 尚未生成，不能把 198.51.100.20:8443 当作已上线地址。安装成功后输出真实 MagicDNS HTTPS 地址。 |
| OliveTin 引擎 | 官方 3000.21.0 发行元数据、对应源码 API/config 字段与 ZIP SHA-256 已核对；本机二进制未下载，未运行。 |
| Windows 开机自动运行 | 已编写安装任务；当前未注册、未启用、未做开机实测。 |
| 真实 UU 恢复、软件启动、Taildrop | 脚本已写，真实操作未执行。 |
| 重启、关机 | 演练通过，绝未实际执行。 |
| UU 手机 App 直接唤起 | 没有验证出官方可用协议，暂为说明入口，不能宣称支持直接跳转。 |
| 手机布局与桌面安装 | 代码已提供，尚未在实际手机浏览器验收。 |

## 已通过的检查

- 13 项进程内请求处理、安全与引擎适配测试全部通过，使用执行引擎替身，没有调用真实 Windows 操作。包含短数字密码哈希和登录处理测试。
- 在 Windows PowerShell 5.1 下，1/4/6/10 位数字密码实际经过安装所用哈希脚本与验证器完成往返测试；前导零保留、空密码拒绝、两次不一致重试通过。
- 10 个白名单动作在 Windows PowerShell 5.1 演练模式通过。
- Windows PowerShell 5.1 所有脚本解析通过；JavaScript 语法检查通过。
- 实际只读状态脚本能返回结构化结果，明确标注无法读取的字段及原始错误，不伪造正常状态。

## 当前环境阻塞

当前会话进程为非管理员受限沙盒。服务访问失败（原生 sc.exe 返回 Access is denied），计划任务 CIM 不可达，Tailscale 本地 API 不可达。GitHub DNS 解析失败；TCP 回环连接报 `connect EACCES 127.0.0.1`。

这些错误不足以证明原服务未安装或故障，应在管理员 PowerShell 中重新检查，不应重装/重配现有 UU、SSH 或 Tailscale。

完整记录见 validation/environment.json、status-read.json、handler-tests.log、powershell51-tests.json、action-dry-run.json、socket-blocked.log。

## 完成部署所需的一步

在 xiaoyumi 本机、当前用户下打开管理员 PowerShell，执行本目录 Install.ps1，设置面板密码。需要可正常访问官方 GitHub 的网络，以及现有 Tailscale 帐号的 HTTPS 能力。脚本会备份现有 UU 任务和 Serve 状态，校验引擎、测试只读动作，再添加专用 Serve 入口，不实际重启/关机。

部署后，手机连接 Tailscale，用安装器打印的 HTTPS 地址登录。iPhone Safari：分享→添加到主屏幕；安卓 Chrome/Edge：菜单→添加到主屏幕/安装应用。

回滚：管理员运行 C:\ProgramData\XiaochalingRemote\Rollback.ps1，仅移除本项目任务及入口，目录改名保留，UU/SSH/原网络配置不变。
