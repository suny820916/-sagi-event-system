# SAGI TRAINING / FOOTBALL IQ · 中国大陆稳定访问（Caddy）

正式入口目标：`https://training.sagisports.cn`
复用现有国内服务器的 Docker/Caddy/HTTPS 环境，不重复购买、不重建。Render（`https://sagi-training-football-iq.onrender.com`）保留为测试/备用，不删除。
隔离：仅 `training/**`；不修改 main、SAGI 官网、EVENT、BROADCAST。

## 前置（需服务器/域名管理权）
1. **DNS**：在 sagisports.cn 解析处创建 A 记录 `training.sagisports.cn` → 国内服务器公网 IP。
2. **ICP 备案**：国内服务器以 80/443 对外 serving 自定义域名需 ICP 备案。请先确认 `sagisports.cn` 备案状态（本套件不猜测）；若未备案，需先备案或改用已备案域名/境外港服 CN2 线路，否则 80/443 会被拦截。
3. **SSH**：能 SSH 登录该服务器（部署用）。
4. **现有 Caddy**：服务器已有 Caddy（如 `sagi-local-china-caddy` 容器）监听 80/443。

## 部署步骤
1. 把本目录 `Caddyfile` 中的 `training.sagisports.cn { ... }` 站点块**合并**进服务器现有 Caddyfile（与现有站点并列，Caddy 按域名分流，互不影响）。
2. 确保 Caddy 容器能读取 `/srv/training`（如以 volume 挂载：`- /srv/training:/srv/training:ro`）。
3. 在本机 `training/china-deploy/` 运行：
   ```bash
   SSH_TARGET=user@服务器IP ./deploy.sh
   ```
   脚本把静态壳（index.html/iq.html/sw.js/manifest/icon.svg/apple-touch-icon.png）scp 到 `/srv/training` 并 reload Caddy。
4. Caddy 自动为 `training.sagisports.cn` 申请 HTTPS 证书（Let's Encrypt，需 DNS 已解析 + 80/443 可达）。
5. 验证：`https://training.sagisports.cn/`、`/iq.html`、`/manifest.webmanifest`、`/sw.js`、`/apple-touch-icon.png`。

## 验收
- iPhone Safari 打开 `https://training.sagisports.cn/iq.html` 正常。
- 刷新 / 退出重进正常（网络优先 SW）。
- 添加到主屏幕 → 独立启动（PNG 图标）。
- 飞行模式 → 主屏幕图标 → 离线缓存壳加载。
- 大陆普通网络无 VPN 可达。

## 备注
- 静态壳与 Render 部署内容一致（commit ee15903 起）；后续训练更新先推 training-v1，再 `deploy.sh` 同步到国内服务器。
- MIME/缓存头与 Render 一致（manifest=application/manifest+json，sw.js charset=utf-8，壳 no-cache）。