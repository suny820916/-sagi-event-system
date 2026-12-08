# SAGI MATCH ENGINE · GOAL MACRO V1

状态：独立 POC。**不修改现有 BROADCAST 稳定核心。**

## 目标

把“主队进球 / 客队进球”从单纯按钮升级为足球业务命令：

```
SAGI.GOAL.HOME / SAGI.GOAL.AWAY
       |
       +--> 先提交比赛事实（比分 +1）
       +--> SAGI 图形状态通道更新比分
       +--> GOAL + 球员卡
       +--> Companion 执行最近回放
       +--> Companion 执行回主画面
```

原则：

- 比赛事实先落地，再做设备动作。
- Companion 只负责设备执行，不保存比分。
- Companion 不可用时，Replay / Return 继续使用已验收的 vMix 8088 fallback。
- GOAL 宏失败时不回滚已经发生的进球事实；设备层失败只标记为 degraded。
- 使用独占锁防止双击重复加分。
- 每次状态发布都生成新的 `commandId`，让现有 vMix Graphics 能识别更新。

## 复用现有稳定资产

GOAL V1 不重做图形。直接复用现有 SAGI BROADCAST 的：

- `/api/matchday`
- 比分牌更新
- GOAL 展开动画
- 球员照片 / 姓名 / 号码卡
- CLEAR_EVENT
- Overlay 1
- Companion Replay / Return

## 实机测试顺序

1. 先启动现有 SAGI BROADCAST / Bridge。
2. vMix 保持打开。
3. Companion 正常运行，HTTP API 开启。
4. 复制 `goal-macro.example.json` 为 `goal-macro.json`。
5. 确保 `../companion-poc/config.json` 存在。
6. 先运行 `CHECK_ENV.ps1`，确认当前比赛和比分，不修改任何数据。
7. 再运行 `TEST_GOAL_DRY_RUN.ps1`。
8. 最后才运行 `TEST_GOAL_HOME_LIVE.ps1`。

## V1 不做

- 不替换 RC2 / R8.33 稳定版本。
- 不改比分牌视觉。
- 不重做球员数据库。
- 不把 n8n 放进实时链。
- 不自动猜球员。
- 不在 Companion 内保存比分。


## RC2 / APEX verified endpoint

2026-12-08 实机只读检查确认：
- Base: `http://127.0.0.1:28190`
- `GET /health`: 200
- `GET /api/matchday`: 200
- `GET /api/state`: 200
- 当前 APEX 可直接作为 GOAL V1 的比赛状态源。
- 不再扫描旧 8100-8120 Bridge 端口。


## DEVICE EXECUTION PHYSICAL PASS — 2026-12-08

Physical validation on the live Windows/vMix workstation:

- PowerShell/HTTP -> Companion -> vMix CAM2: PASS
- PowerShell/HTTP -> Companion -> vMix RETURN MAIN: PASS
- PowerShell/HTTP -> Companion -> vMix GRAPHICS ON: PASS
- PowerShell/HTTP -> Companion -> vMix PLAY LAST REPLAY: PASS

Conclusion: Companion v5.1.4 and the StudioCoast vMix connection are not the current GOAL-macro failure point. The remaining issue is the APEX event/state commit sequence. Device execution is frozen as a verified baseline.


## OPERATOR FLOW DECISION — 2026-12-08

Current SAGI RC2/APEX intentionally separates two operator actions:

1. **GOAL PLAYER CARD** — choose HOME/AWAY + player, then show only the GOAL player card.
2. **ONE-TOUCH GOAL REPLAY** — score +1 -> play last replay -> return to main.

These must remain separate in MATCH ENGINE / SAGI UTC. Do not re-couple them into one mandatory macro.

### Physical validation
- V10 score commit: PASS
- Companion replay trigger: PASS
- Companion return-to-main: PASS
- Undo to pre-test score: PASS
- No forced second graphics overlay: PASS

V10 is therefore frozen as the **one-touch goal replay baseline**, not as a player-card macro.

Next work item: build and validate the independent GOAL PLAYER CARD command using the existing SAGI player-card asset/flow.


## CORRECTION — ONE-TOUCH GOAL REPLAY CHAIN

The previously frozen V10 flow was incomplete because it played the latest replay event without first creating a new replay event.

Correct operator macro:

**CREATE REPLAY EVENT -> SCORE +1 -> PLAY THAT NEW REPLAY -> AUTO RETURN TO MAIN**

Implementation principle:
- Reuse current RC2 replay-generation settings where available.
- vMix native event creation should use ReplayMarkInOut / ReplayMarkInOutLive with the existing configured replay window.
- Only after the new event exists should ReplayPlayLastEventToOutput run.
- V10 remains a useful partial baseline for score + playback + return, but is NOT the final one-touch goal replay baseline.


## RC2 REPLAY CONTRACT VERIFIED — 2026-12-08

Read-only inspection of the live RC2/APEX runtime confirmed:

- supported replay windows: 5 / 8 / 12 seconds
- default replay window: 8 seconds
- ensure recording: ReplayStartRecording -> ReplayLive
- create a real new replay event: ReplayMarkInOutLive(value=seconds)
- wait ~450 ms after mark
- select Replay A before playback
- playback uses the latest event
- end with ReplayStopEvents on channel A, then return to main

Correct one-touch goal replay order is now:

**GENERATE NEW REPLAY EVENT -> SCORE +1 -> PLAY JUST-GENERATED REPLAY -> STOP REPLAY -> RETURN MAIN**

Safety:
- replay generation failure => do not change score
- score commit failure => do not start playback
- playback failure after score commit => keep the real football fact; mark device path degraded
- GOAL player card remains a separate operator action

V12 physical-test package implements this order with an 8-second window.


## PHYSICAL PASS — SAGI GOAL REPLAY V13 — 2026-12-08

**STATUS: FULL END-TO-END PHYSICAL PASS**

Validated on the live Windows/vMix/Companion/APEX setup.

Verified physical sequence:
1. Create a new Instant Replay event from the previous 8 seconds
   - ReplayStartRecording
   - ReplayLive
   - ReplayMarkInOutLive(Value=8)
2. Commit HOME score +1 in APEX
3. Submit normal GOAL event in the same score update
   - displayOnly=false
   - no player-card requirement
4. Existing SAGI GOAL animation is allowed to complete
5. Clear GOAL event without rolling back the score
6. Play the just-generated Replay A event
7. Stop Replay A
8. Auto return to main camera through Companion
9. Undo test successfully restores the pre-test score

Observed test:
- baseline: 8:12
- live test: 9:12
- final test state: 9:12
- undo: restored to 8:12

### Frozen operator behavior

**ONE-TOUCH GOAL REPLAY**
CREATE REPLAY EVENT -> SCORE +1 -> GOAL ANIMATION -> PLAY JUST-CREATED REPLAY -> AUTO RETURN MAIN

**GOAL PLAYER CARD remains a separate operator action**
Choose HOME/AWAY + player -> show GOAL player card only.

Do not re-couple the player-card action into the one-touch replay macro.

### Baseline decision

V13 is now the verified physical baseline for the HOME one-touch goal replay chain.
Do not modify its validated sequence casually. Future work should be incremental:
- wire the validated chain into MATCH ENGINE / SAGI UTC
- add AWAY goal replay using the same contract
- add duplicate-press/idempotency protection
- preserve Companion/vMix fallback behavior
- keep player-card flow independent
