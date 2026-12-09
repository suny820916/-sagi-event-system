# SAGI UTC V1 · 手机控制面板

这是独立的 UTC 操作层，不修改当前 RC2 页面。

## V1 高频按钮

- 主队进球+回放 → `SAGI.GOAL.REPLAY.HOME`
- 客队进球+回放 → `SAGI.GOAL.REPLAY.AWAY`
- 主机位 → `SAGI.CAM.1`
- 2号机位 → `SAGI.CAM.2`
- 3号机位 → `SAGI.CAM.3`
- 最近回放 → `SAGI.REPLAY.PLAY`
- 回主画面 → `SAGI.REPLAY.RETURN`

## 架构

```
手机 SAGI UTC
    ↓ HTTP semantic command
MATCH ENGINE / Companion command bus
    ↓
APEX / Companion
    ↓
vMix
```

## 启动

双击：

`START_SAGI_UTC_PANEL.bat`

窗口会显示：

- 本机地址
- 手机局域网地址

手机与直播电脑连接同一局域网后，打开显示的 Phone 地址即可。

## V1 原则

- 手机一屏优先
- 不复制 MATCH ENGINE 逻辑到网页
- UTC 只发 `SAGI.*` 业务命令
- GOAL 操作二次确认
- 执行宏时锁定所有按钮，防止误触
- 不修改 RC2 稳定页面
- 关闭 PowerShell 窗口即可完全退出 UTC


## PHYSICAL PASS — UTC PHONE CONTROL V1.1

手机端局域网控制已实机验证：

- 手机成功打开 SAGI UTC 面板
- `SAGI.CAM.2`：vMix 实际切到 2号机位 PASS
- `SAGI.REPLAY.RETURN`：vMix 实际回到主画面 PASS
- UTC → Companion → vMix 手机控制链 PASS

下一项物理验收：
- `SAGI.GOAL.REPLAY.HOME` 手机端完整链路


## PHYSICAL PASS — UTC PHONE HOME GOAL REPLAY

手机端 `SAGI.GOAL.REPLAY.HOME` 已完成完整实机验收。

已确认物理链路：

1. 手机 SAGI UTC 发起 HOME GOAL
2. 生成前 8 秒真实 Replay Event
3. 主队比分 +1
4. SAGI GOAL 动画正常播放
5. 播放刚生成的 Replay A
6. Replay 结束
7. 自动回主画面

结论：

`PHONE UTC -> MATCH ENGINE -> APEX / Companion -> vMix`

HOME 一键进球回放全链路 PASS。

该 HOME 链路进入冻结基线；后续不再重构其已验证顺序，只允许增量优化。


## PHYSICAL PASS — UTC PHONE AWAY GOAL REPLAY

手机端 `SAGI.GOAL.REPLAY.AWAY` 已完成完整实机验收。

已确认物理链路：

1. 手机 SAGI UTC 发起 AWAY GOAL
2. 生成前 8 秒真实 Replay Event
3. 客队比分 +1
4. SAGI GOAL 动画正常播放
5. 播放刚生成的 Replay A
6. Replay 结束
7. 自动回主画面

结论：

`PHONE UTC -> MATCH ENGINE -> APEX / Companion -> vMix`

AWAY 一键进球回放全链路 PASS。

## UTC V1.1 PHASE-1 FREEZE

第一阶段核心控制已全部实机通过：

- 手机打开 UTC 面板：PASS
- 主机位 / 2号机位 / 3号机位语义控制架构：已接入
- 2号机位手机实机切换：PASS
- 回主画面手机实机：PASS
- HOME 一键进球回放：PASS
- AWAY 一键进球回放：PASS
- GOAL 二次确认与执行期按钮锁定：保留
- MATCH ENGINE 继续作为业务逻辑层
- UTC 不保存比分真相，不保存 Companion 按钮位置

冻结原则：
- HOME/AWAY 已验证进球回放顺序不得重构。
- 后续只允许增量增加：球员卡、黄牌、红牌、换人、比赛阶段、比分回退/纠错等独立语义命令。
- 不把已独立的球员卡重新绑回一键进球回放。


## UTC V1.2 · 独立进球球员卡

新增独立球员卡控制，保持与一键进球回放彻底分离：

`选择主/客队 -> 选择当前 active project 球员 -> 播放 GOAL 球员卡 -> 4.6 秒自动清理`

语义命令：
- `SAGI.GOAL.CARD.HOME`
- `SAGI.GOAL.CARD.AWAY`

数据原则：
- 球员名单直接读取 APEX `/api/projects` 的 `activeProjectId`
- roster 来自当前项目 `core.teams.HOME/AWAY.roster`
- 照片复用当前项目 `assets.photos`
- 不创建第二份球员数据库

安全原则：
- `displayOnly=true`
- 不修改比分
- 不生成 Replay
- 不切换机位
- 不回主画面
- 清理时只清自己的 eventId；若期间出现更新事件则跳过，避免误清真实比赛事件


## UTC V2.0 · PHASE-2 READY FOR PHYSICAL TEST

第二阶段已完成代码集成并通过 CI，尚待集中真机验收。

### 比赛页
- HOME / AWAY 一键进球回放（沿用已冻结 V13）
- HOME / AWAY 独立进球球员卡

### 事件页
- 黄牌：选队 + 选球员
- 红牌：选队 + 选球员；同步红牌计数
- 换人：选队 + 换下 + 换上

### 控制页
- 最近回放
- 回主画面
- 比赛阶段循环：1H → 2H → ET1 → ET2
- 半场：暂停计时 + 原有半场图形
- 全场：暂停计时 + 原有全场图形
- 主/客比分 +1 / -1 安全纠错
- 撤销上一比赛事件：恢复该事件之前比分与红牌状态

### 固定高频
- 主机位
- 2号机位
- 3号机位

### 安全约束
- 点球大战进行中锁定常规比分纠错与比赛阶段切换
- 红牌 / 换人 / 半场 / 全场只清理自己的 eventId，不覆盖后续新事件
- 比分纠错不触发 GOAL 动画与 Replay
- 球员卡继续 displayOnly=true，不修改比分
- 已实机通过的 HOME/AWAY 一键进球回放链未重构

CI run #51:
- Parse PowerShell PASS
- Validate JSON PASS
- Pure state tests PASS
- UTC panel contract PASS
- Independent GOAL player-card contract PASS
- UTC phase-2 match semantics PASS
- Dry plan PASS


## UTC V2.0.1 PHYSICAL TEST — GROUP A PASS

基础控制集中真机验收：
- 主机位 CAM1：PASS
- 2号机位 CAM2：PASS
- 3号机位 CAM3：PASS
- 回主画面：PASS
- 最近回放：PASS

结论：手机 UTC V2.0.1 → Companion → vMix 基础设备控制链全部实机通过。



## UTC V2.0.1 PHYSICAL TEST — FULL SYSTEM PASS

2026-12-09，UTC V2.0.1 完成集中真机联合验收。

### 已通过功能
- 主机位 CAM1：PASS
- 2号机位 CAM2：PASS
- 3号机位 CAM3：PASS
- 最近回放：PASS
- 回主画面：PASS
- HOME 一键进球回放：PASS
- AWAY 一键进球回放：PASS
- 独立 GOAL 球员卡：PASS
- 黄牌球员图形：PASS
- 红牌球员图形 + 红牌计数：PASS
- 换人图形：PASS
- 半场图形：PASS
- 全场图形：PASS
- 比赛阶段切换：PASS
- 手机 UTC 与 RC2 / vMix 比分牌阶段同步：PASS
- HOME 比分 +1 / -1 安全纠错：PASS
- AWAY 比分 +1 / -1 安全纠错：PASS
- 撤销上一比赛事件：PASS

### 本轮修复
真机发现比赛阶段存在双字段不同步：
- UTC / MATCH ENGINE 使用顶层 `period`
- RC2 比分牌实际读取 `clock.period`

已修复为阶段切换同时更新两者，并优先以当前 `clock.period` 为直播真源，避免手机与比分牌阶段分叉。

### 直播前置条件
- SAGI RC2 必须正常运行
- APEX / MATCH ENGINE 必须在线
- Companion 必须在线
- vMix 必须正常运行
- vMix Browser Graphics 图形源必须保持加载
- SAGI 比分牌本身可以隐藏；事件图形不依赖比分牌可见状态

### FREEZE — SAGI UTC V2.0.1 PHYSICAL STABLE BASELINE

当前版本正式冻结为 **SAGI UTC V2.0.1 真机稳定基准版**。

冻结原则：
- 不重构已实机通过的 HOME / AWAY 一键进球回放链
- 不重构已通过的 CAM / Replay / Return Main 控制链
- 不重构已通过的球员卡、黄牌、红牌、换人、半场、全场事件链
- 不改变已通过的比分纠错与撤销语义
- 后续仅允许基于该基准做增量开发
- 新功能必须保持 RC2 / APEX / MATCH ENGINE / Companion / vMix 现有已验证契约兼容

结论：

`PHONE UTC -> MATCH ENGINE -> APEX / Companion -> RC2 Graphics -> vMix`

完整比赛控制链已通过真机联合验收。


## UTC V2.0.1 CLOCK CONTROL FOLLOW-UP — PHYSICAL TEST PENDING

在完整联合测试后发现 UTC 手机控制页遗漏独立比赛计时按钮。原有 RC2 计时能力正常，但尚未通过 UTC 暴露。

现已增量补充以下语义控制，不修改已 PASS 的比赛链路：
- `SAGI.CLOCK.START`：开始 / 继续计时
- `SAGI.CLOCK.PAUSE`：暂停计时
- `SAGI.CLOCK.SET`：设置比赛时间，保持当前运行 / 暂停状态
- `SAGI.CLOCK.RESET`：归零并暂停
- UTC 顶部与控制页实时显示当前比赛时间

CI 已通过。以上计时控制仍需真机验收，因此 **V2.0.1 最终冻结暂缓**；计时四项 PASS 后再恢复最终冻结标记。


## UTC REPLAY WORKFLOW — PHYSICAL TEST PENDING

新增单人导播回放工作流，保持已通过的一键进球回放核心顺序不变。

### 手机“回放”页
- 生成回放：前 5 / 8 / 12 秒，只生成 Replay Event，不立即播出
- 播放最近：固定回到正常 Replay List 后播放最近事件
- 加入精彩：复制最近 SAGI Replay 到精彩专用列表
- 半场精彩：连续播放当前精彩列表
- 全场精彩：连续播放整场精彩列表
- 裁判事件：一键保存前 12 秒，不立即播出
- 最近裁判事件：显示比赛时间 / 比分，可点“回看”直接调出对应视频
- 回主画面 / 安全主机位：回放页保留紧急退出能力

### vMix Replay List 约定
- 正常 Replay：List 1
- SAGI 精彩：List 19（API index 18）
- SAGI 裁判事件：List 20（API index 19）

采用 `ReplayCopyLastEvent` 复制到专用列表，不移动原 Replay Event，因此不破坏“最近回放”和已有进球回放素材。

### 自动精彩
UTC 的 `SAGI.GOAL.REPLAY.HOME/AWAY` 在原冻结 GOAL 宏完整结束后，以 best-effort sidecar 方式把刚生成的进球 Replay 复制到精彩列表。复制失败不回滚进球、不影响原 GOAL 回放链。

### 冻结状态
以上 Replay Workflow 尚需真机验收，因此当前仍属于 **V2.0.1 冻结前增量候选**。


## UTC SINGLE-OPERATOR QUICK CONTROLS — PHYSICAL TEST PENDING

以“单人导播 1 秒内完成关键动作”为原则新增快捷控制层，不重构已通过的 GOAL / 事件 / 比分 / 阶段链。

### 底部固定四键
- 主机位：`SAGI.CAM.1`
- ★ 精彩时刻：`SAGI.REPLAY.HIGHLIGHT.CAPTURE`，默认生成前 8 秒并直接复制进精彩列表，不立即播出
- 终止回放：`SAGI.REPLAY.ABORT`，停止 Replay A 并回主画面
- 紧急回主：`SAGI.SAFE.MAIN`，停止 Replay A、清当前事件图形、切 CAM1；不改比分、时间、比赛阶段

### 回放页
- 最近裁判回看：`SAGI.REPLAY.REFEREE.LATEST`，直接播放最近一条裁判事件
- 原有裁判事件列表仍保留，可指定历史事件回看

### 控制页
- 比分牌显示 / 隐藏：`SAGI.SCOREBOARD.TOGGLE`
- 清除当前图形：`SAGI.GRAPHICS.CLEAR_CURRENT`，只清 event，不改比分 / 时间 / Replay / 阶段
- 补时：`SAGI.MATCH.STOPPAGE.SET`，快捷 +1～+5，自定义 0～30，0 表示清除
- 撤销按钮显示上一条可撤销事件的比赛时间、类型和球员 / 球队，减少误撤销

### 布局原则
- 手机页面保持四个主 Tab：比赛 / 事件 / 回放 / 控制
- 补时属于低频控制，默认折叠，避免页面变成长滚屏
- 设备 CAM1 / CAM2 / CAM3 原控制保留
- 底部固定快捷层只放比赛中最高频 / 救场动作

以上新增能力尚待真机验收，因此当前继续保持 **V2.0.1 冻结前增量候选**。
