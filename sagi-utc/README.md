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
