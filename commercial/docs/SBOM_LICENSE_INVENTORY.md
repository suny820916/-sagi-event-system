# Commercial V1.0 — SBOM / 依赖与资产许可证清单（初版）

日期：2026-11-30 · 方法：本地源码扫描（work/commercial-v1-dev，commercial-v1.0）· 状态：**初版，待签认**；不构成分发许可。

## 1. 运行时依赖
| 组件 | 版本 | 许可证 |  redistribute 义务 | 状态 |
|---|---|---|---|---|
| Node.js（随包 node.exe） | 22.x / 24.x win-x64 | MIT | 随包保留 LICENSE 与版权 | package-windows.ps1 已复制 runtime/LICENSE（smoke 校验存在） |
| 第三方 npm 运行时依赖 | **无** | — | — | commercial/ 无 package.json/lockfile；仅 node: 内建模块 |

## 2. 内嵌资产
| 资产 | 位置 | 来源/许可证 | 义务 | 状态 |
|---|---|---|---|---|
| SAGI 品牌标 PNG（base64） | director/broadcast-output.mjs、docs/broadcast-preview.html | 疑似自有/委托作品 | 确认所有权或授权链 | **待用户确认**（ proprietary，非第三方开源） |
| 字体 | 无 @font-face/外部字体 | 系统字体 | 无 | 不随包分发字体 |
| 音/视频/图标库 | 未发现 | — | — | 无 |
| 外部 CDN/网络资源 | 无（CSP default-src 'none'，connect-src 'self'，img-src data:） | — | — | 离线优先已强制 |

## 3. 开发/CI（不随产品 redistribute）
| 组件 | 用途 | 许可证 | 备注 |
|---|---|---|---|
| actions/checkout@v4、actions/setup-node@v4 | GitHub Actions | MIT | 仅 CI，不分发 |
| PowerShell 脚本（install/rollback/package/launch） | 自有 | 自有 | 无第三方 |
| GitHub Actions  runner OS | Windows/Ubuntu | 各自 | 仅 CI |

## 4. 结论与缺口
- 未检测到 copyleft（GPL/AGPL）或未知运行时依赖；唯一随包第三方为 Node（MIT，义务已履行）。
- **缺口**：内嵌 PNG 所有权/授权链待用户确认；若后续复用 V4.40 资产（字体/图/音/视频）须逐项扫描并保留许可文本；vendor 签名密钥管理、完整继承资产扫描、法务签认（归 M3/C）。
- 在以上缺口关闭并签认前，不得标记可销售。发布仍 **NO-GO**。