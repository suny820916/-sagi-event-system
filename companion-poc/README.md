# SAGI Companion POC V1

状态：旁路 POC。**不修改现有 SAGI Bridge，不接管比分/计时/比赛状态。**

## 目标

先验证 Bitfocus Companion 是否适合作为 SAGI 的“设备执行层”。

第一阶段只验证：

- CAM1
- CAM2
- CAM3
- 最近回放
- 回主画面
- 测试 Overlay 开
- 测试 Overlay 关

核心原则：

```
SAGI 决定发生什么
Companion 负责设备怎么执行
vMix 负责最终制作
```

## 安全结构

```
SAGI Companion POC
       |
       +--> Companion (127.0.0.1:8000)
       |        |
       |        +--> StudioCoast vMix Connection
       |
       +--> vMix Direct Fallback (127.0.0.1:8088)
```

- Companion 和 vMix 都只通过本机地址访问。
- 不需要外网。
- 不需要腾讯云。
- 不开放 Companion HTTP Remote Control 到公网。
- Companion 失败时，配置了 fallback 的命令可以直接调用 vMix API。
- POC 不写比赛比分、计时、红黄牌或球员事件。

## Companion POC 页面约定

默认使用 **Page 99 / Row 0**：

| API 位置 | SAGI 命令 | 行为 |
|---|---|---|
| 99/0/0 | SAGI.CAM.1 | CUT CAM1 |
| 99/0/1 | SAGI.CAM.2 | CUT CAM2 |
| 99/0/2 | SAGI.CAM.3 | CUT CAM3 |
| 99/0/3 | SAGI.REPLAY.PLAY | 播放最近回放到 Output |
| 99/0/4 | SAGI.REPLAY.RETURN | 回主画面 |
| 99/0/5 | SAGI.OVERLAY.TEST.ON | 测试 Overlay 开 |
| 99/0/6 | SAGI.OVERLAY.TEST.OFF | 测试 Overlay 关 |

位置可在 `config.json` 修改。

## 电脑端准备

1. 安装 Bitfocus Companion 5.1.x。
2. Companion → Connections → 添加 **StudioCoast · vMix**。
3. Companion 的 vMix 连接使用：Target host `127.0.0.1`，TCP Port `8099`（StudioCoast vMix 模块使用 vMix TCP 端口，不是 Web Controller 端口）。
4. vMix Web Controller/API 继续保持 `8088`，仅供 SAGI 备用直连 fallback 使用；不要把 Web Controller 改成 8099。
5. Companion → Settings → Protocols → 开启 **HTTP API**。
6. 在 Companion Page 99 建立上表 7 个按钮。
7. 不要把 Companion 8000 端口做公网端口映射。

## 首次运行

双击：

`START_SAGI_COMPANION_POC.bat`

脚本首次会把 `config.example.json` 复制为 `config.json`。

默认假设：

- CAM1 = vMix Input 1
- CAM2 = vMix Input 2
- CAM3 = vMix Input 3
- 回主画面 = vMix Input 1

如果实际工程不同，先改 `config.json`。

实际控制前必须在控制台输入：

`TEST`

然后才能触发按钮。

## 路由结果

每次执行都会明确显示：

- `route=companion`：Companion 成功执行。
- `route=vmix-direct-fallback`：Companion 不可用，已走 vMix 备用链。
- `route=failed`：两条链均失败。
- `route=dry-run`：仅结构测试，没有控制设备。

## 验收门槛

在真实 vMix 电脑上完成：

1. Companion 与 vMix Connection 显示正常。
2. CAM1/2/3 各连续触发 30 次，无错切。
3. Replay + Return 连续 20 次，无卡死。
4. Overlay 开/关连续 20 次，状态一致。
5. 关闭 Companion 后：
   - CAM1/2/3 能自动走 vMix fallback。
   - Replay/Return 能按配置走 fallback。
6. 重新启动 Companion 后恢复正常 route=companion。
7. 断外网后重复上述测试，结果不受影响。

**没有完成真实 vMix 验收前，不进入 GOAL 宏，不接 MATCH ENGINE/UTC。**


## 实机验收记录

- 2026-12-08：Companion v5.1.4 + StudioCoast vMix module v5.0.6
- vMix connection: 127.0.0.1 / TCP 8099
- CAM1 / PGM 1 实机 Test：PASS（用户确认主输出成功切到 Input 1）
- CAM2 / PGM 2 实机 Test：PASS（用户确认主输出成功切到 Input 2）
- CAM3 / PGM 3 实机 Test：PASS（用户确认主输出成功切到 Input 3）
- Replay / Play Last Event to Output（Channel A）实机 Test：PASS
- Return / Send Input 1 to Program 实机 Test：PASS（Replay 后成功回到主画面 Input 1）
- Overlay 1 / 比分牌图文开：PASS（可持续显示）
- Overlay 1 / 图文关：PASS（可正常关闭）
- 当前状态：CAM1/CAM2/CAM3 + Replay + Return + Overlay 开/关已实机通过；仅 fallback 尚待验收。


- 2026-12-08 正常链路批量测试：PASS
  - Companion HTTP API：OK
  - vMix Web API 8088：OK
  - 主机位 / 2号机位 / 3号机位 / 回主画面：全部 route=companion PASS


- 2026-12-08 fallback V3 实机验证：PASS
  - Companion HTTP API：UNREACHABLE（Companion 已完全退出）
  - vMix Web API 8088：OK
  - 主机位：route=vmix-direct-fallback active=1
  - 2号机位：route=vmix-direct-fallback active=2
  - 3号机位：route=vmix-direct-fallback active=3
  - 回主画面：route=vmix-direct-fallback active=1
  - 用户确认 vMix Program 实际机位同步切换
  - 结论：Companion 不是 SAGI 现场单点故障；vMix 8088 直连备用链可用
