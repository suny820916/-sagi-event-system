# SAGI BROADCAST Commercial Lite V1.0 — Release Board

分支：`commercial-lite-v1`（自 commercial-v1.0 @843cdf8）。V4.40 Stable 与 main 永久保护，不在此开发。
状态分级：IMPLEMENTED / AUTOMATED VERIFIED / REAL HARDWARE VERIFIED。仅真机通过才标 RELEASE READY。

| Phase | 范围 | 状态 |
|---|---|---|
| 0 | 真实基线 + V4.40/Commercial 审计 | AUTOMATED VERIFIED（27 自测） |
| 1 | 建立 commercial-lite-v1 | IMPLEMENTED |
| 2 | V4.40 核心复用（图形/队徽/队色/GOAL/牌/点球/回放包装） | AUTOMATED VERIFIED（复用 commercial 包装，真机待 M2） |
| 3 | 比赛状态+时间+补时+点球 | AUTOMATED VERIFIED（半场时长/累计/每半场清零/补时不自动结束/校正/清零二次确认/点球突然死亡） |
| 4 | 手机 V2 | AUTOMATED VERIFIED（V2 精修+回归；真机 Safari 待 M2） |
| 5 | vMix Camera+Replay+Graphics | AUTOMATED VERIFIED（一键回放返回回放前 Program+readback；真机待 M2） |
| 6 | 离线/恢复/稳定性 | AUTOMATED VERIFIED（journal/snapshot/幂等/重连；4h soak/断电待 M1） |
| 7 | Windows 商业 Shell | IMPLEMENTED（GUI 比赛/手机/vMix/Replay/Camera/License/状态/诊断+高级；自动 LAN/vMix 识别+自动建 Broadcast Input） |
| 8 | License | IMPLEMENTED（设备身份+离线验证+grace；不中断直播待验证） |
| 9 | Installer/Upgrade/Rollback | AUTOMATED VERIFIED（install/upgrade/rollback/uninstall，用户数据保留；签名净机待 M3） |
| 10 | Diagnostics/Export | AUTOMATED VERIFIED（export + 一键诊断包，不含密钥） |
| 11 | 完整自动测试 | AUTOMATED VERIFIED（27 自测） |
| 12 | Release Candidate | 未进入（FEATURE FREEZE 后只修缺陷） |

## RELEASE BLOCKER 修复（9b3161f，28 自测 PASS）
- UTF-8：Desktop↔Node 管道强制 UTF-8（修 zh-CN GBK 乱码）；固定 UTF-8 回归（皇家马德里/巴塞罗那/塔城/阿勒泰青年/乌苏叶克奋/SAGI FC/塔城 U13）。
- 唯一权威 TEAM IDENTITY：SET_TEAMS 一次定义 name/shortName/logo/primaryColor/secondaryColor；Desktop 写→Engine/Store→LAN→Mobile/Broadcast 读；重启/重连恢复；旧比赛兼容默认色。
- Desktop 球队设置面板（名称/简称/Logo/主副色+保存）；Logo 以 data-URL 存入权威状态（持久、不依赖原路径）；浅/深自动对比。
- 全链路测试 team-identity-chain-selftest（E2E+持久化+恢复+UTF-8）。

## CONVENIENCE FIRST 增量（方便优先，只减复杂度）
- LOCAL TEAM LIBRARY：`team-library.json` 持久化 name/简称/Logo/主副色；SET_TEAMS 自动入库；队名输入失焦按名自动加载（一次建立、按名复用）；team-library-selftest + desktop-host 三次重启回归。
- 色板色块：主/客各 6 色块一键取色；HEX 输入仅保留在高级设置。
- 比赛模板：标准 45×2 / 青少年 30×2 / 七人制 20×2 / 自定义；仅新比赛自动应用；未完成比赛自动恢复并提示比分。
- 回放就绪检测：vMix 未连接时手机「回放未就绪」禁用，避免无效点击；电脑端「自动创建 vMix 输入」兜底。
- 人话错误：Desktop 协议码映射中文提示；手机状态全中文。
- 测试命令：`commercial/tools/run-selftests.ps1 -NodePath <node.exe>`（29 自测）。

## 待办（最高优先）
1. 真机 M1/M2/M3（按 REAL_HARDWARE_ACCEPTANCE_CHECKLIST）→ RELEASE READY。
2. 真机复测 TEAM IDENTITY（CASE1-7）确认乱码/同步/Logo/颜色在真实设备通过。