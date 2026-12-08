# SAGI UTC · MATCH ENGINE COMMAND ENTRY V1

这是 SAGI UTC 的第一条正式接线，不是新的直播引擎。

## 架构

```
SAGI UTC
  ↓ semantic command
MATCH ENGINE
  ↓ football truth + sequence
APEX / Companion
  ↓
vMix
```

UTC 不保存比分真相，也不保存 Companion Page/Button 编号。

## 首批正式命令

- `SAGI.GOAL.REPLAY.HOME`
- `SAGI.GOAL.REPLAY.AWAY`

HOME 命令内部复用已经实机通过的 V13 顺序：

```
生成 8 秒回放
→ 比分 +1 + GOAL 动画
→ GOAL 动画完成
→ 播放刚生成 Replay A
→ ReplayStopEvents
→ 自动回主画面
```

“仅播进球球员卡”仍然是独立动作，不属于这条命令。

## 入口

PowerShell:

```powershell
./Invoke-SagiUtcCommand.ps1 -Command SAGI.GOAL.REPLAY.HOME
```

只看执行计划：

```powershell
./Invoke-SagiUtcCommand.ps1 -Command SAGI.GOAL.REPLAY.HOME -DryRun
```

后续手机端 UTC 按钮只需要调用同一个语义命令，不重新实现直播逻辑。
