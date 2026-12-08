# SAGI COMMAND BUS V1 — POC Contract

这是 SAGI COMMAND BUS 的命令命名基线。Companion POC 已通过实机验收；GOAL V1 开始由 MATCH ENGINE 编排。

## 命名原则

- 使用稳定的业务命令，不暴露 Companion Page/Button 编号给上层。
- MATCH ENGINE / UTC 以后只认识 `SAGI.*` 命令。
- Companion 位置、vMix Input 编号属于设备映射，可替换。
- 当前 POC 禁止比分、计时、球员事件等状态写入。

## V1 POC 命令

- `SAGI.CAM.1`
- `SAGI.CAM.2`
- `SAGI.CAM.3`
- `SAGI.REPLAY.PLAY`
- `SAGI.REPLAY.RETURN`
- `SAGI.OVERLAY.TEST.ON`
- `SAGI.OVERLAY.TEST.OFF`
- `SAGI.GRAPHICS.ON`（语义别名，当前映射到 1/0/6）
- `SAGI.GRAPHICS.OFF`（语义别名，当前映射到 1/0/7）

## MATCH ENGINE V13 · 正式语义命令

当前正式命令：

- `SAGI.GOAL.REPLAY.HOME` — 主队一键进球回放（V13 HOME 已实机通过）
- `SAGI.GOAL.REPLAY.AWAY` — 客队一键进球回放（同合同，待单独实机验收）

兼容别名：

- `SAGI.GOAL.HOME`
- `SAGI.GOAL.AWAY`

这不是单一 Companion 按钮，而是 MATCH ENGINE 业务宏。

V13 顺序：

`生成真实 Replay event → 比分 +1 + 正常 GOAL 动画 → 播放刚生成 Replay A → 停止回放 → 自动回主`

“仅播进球球员卡”保持独立，不包含在一键进球回放命令中。

## 下一阶段

计划扩展：
- `SAGI.CARD.YELLOW.HOME`
- `SAGI.CARD.YELLOW.AWAY`
- `SAGI.CARD.RED.HOME`
- `SAGI.CARD.RED.AWAY`
- `SAGI.SUB.HOME`
- `SAGI.SUB.AWAY`

比赛事实仍由 MATCH ENGINE 保存；Companion 只负责执行设备动作。
