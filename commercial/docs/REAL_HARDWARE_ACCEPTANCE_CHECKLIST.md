# SAGI BROADCAST Commercial Lite V1.0 — REAL HARDWARE ACCEPTANCE CHECKLIST

状态：READY FOR REAL-HARDWARE ACCEPTANCE（自动验证完成，27 自测 PASS；待真机）。
分支 commercial-lite-v1。仅以下真机项全部 PASS 后才可标 RELEASE READY。

环境记录：Windows 版本____ / vMix 版本____ / iPhone 型号+iOS____ / LAN 网段____ / 日期____ / 操作人____ / commit____

## A. 安装与启动
- [ ] 安装包安装后桌面出现 SAGI BROADCAST，打开即用（无需 node/npm/git）。
- [ ] 首次启动自动识别本机 LAN IP 与 vMix；失败时中文修复指引可用。
- [ ] 创建比赛、设置主/客队、颜色、队徽；创建 Broadcast Input 成功。
## B. 离线与连接
- [ ] 断开互联网（保 LAN）：Windows+iPhone+vMix 完成整场比赛。
- [ ] 手机 Safari 390/430px 竖屏/横屏、刘海/Dynamic Island、底部地址栏不挡按钮；无横向滚动。
- [ ] 手机断线：比赛继续；重连/刷新/Safari 重开后恢复权威状态。
## C. 比赛控制
- [ ] 比分/进球（+1 反馈）/黄牌/红牌/换人（Bottom Sheet）正确。
- [ ] 计时：开始/暂停/继续；自定义半场时长；累计 vs 每半场清零；时间校正/清零二次确认。
- [ ] 补时 +N 显示；达到补时不自动结束；半场/全场由操作员确认。
- [ ] 点球大战：前五轮+突然死亡+无限轮；罚进/罚失/撤销；点球比分不计入正式比分；刷新/重启恢复。
- [ ] 错误操作安全纠正（SCORE_ADJUST/撤销）不破坏状态。
## D. 导播 / vMix
- [ ] Camera 切换 + Program readback 确认。
- [ ] 一键精彩回放：确认录制→记录回放前 Program→~8s 事件→播放→自动返回回放前 Program（readback）。
- [ ] 返回主画面（紧急）有效；Replay 失败不影响比分/计时/MatchState。
- [ ] GOAL/红黄牌/换人/点球/半场全场图文正确上屏。
- [ ] vMix 重启后软件恢复连接；Browser Input 存活。
## E. 恢复 / 稳定
- [ ] SAGI 异常退出/重启后恢复比赛（journal/snapshot）。
- [ ] 物理断电后恢复，无重复事件/丢事件。
- [ ] 长时间运行（≥4h）稳定。
## F. 商业维护
- [ ] 升级失败可回滚上一稳定版；比赛数据/License/配置不丢。
- [ ] 卸载保留用户数据。
- [ ] License 离线验证+grace；授权问题不中断正在进行比赛。
- [ ] 一键诊断包生成（不含密钥）；比赛结束可导出完整数据。

失败判定：任一比分/计时/状态错误、重复事件、Replay 返回错误机位、恢复丢数据、安装/升级/回滚失败、License 中断直播 → 不通过，回修。
证据：录屏 + journal 导出 + 诊断包 + vMix readback 截图 + 版本/commit。