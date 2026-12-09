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
