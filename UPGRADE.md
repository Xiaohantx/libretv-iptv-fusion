# LibreTV + akiralereal/iptv 融合版维护与升级指南

## 目录结构（最小侵入设计）

本项目基于 `LibreSpark/LibreTV`（`upstream` 远程）构建，所有定制改动尽量收口到独立文件，原仓库文件仅保留极少量引入点：

- **独立皮肤层**：
  - `src/styles/custom-theme.css`（Apple TV+ 影院毛玻璃深/浅双主题、圆角卡片与动效）
  - `src/app/layout.tsx`（仅追加 1 行 `import '@/styles/custom-theme.css';`）
- **IPTV 融合模块**：
  - `src/app/api/iptv/yangshipin/route.ts`（央视频 Cookie 转交接口）
  - `src/app/api/iptv/status/route.ts`（内置 IPTV 状态探测接口）
  - `src/components/custom/iptv-panel.tsx`（设置抽屉中的「内置 IPTV」面板）
  - `src/lib/client-api.ts`、`src/components/source-manager.tsx`（最小挂接点）
- **单容器融合网关**：
  - `Dockerfile`（多阶段构建 LibreTV standalone + `akiralereal/iptv:<IPTV_TAG>` + Nginx 单端口入口；原上游文件备份于 `Dockerfile.libretv-upstream`）
  - `fusion/entrypoint.sh`、`fusion/nginx.conf`、`fusion/default-sources.json`

## 同步上游 LibreTV 更新

```bash
git fetch upstream --tags
git merge v2.25.0   # 替换为最新 tag
```

如遇到冲突，通常只会发生在 `src/app/layout.tsx`、`src/lib/client-api.ts` 或 `src/components/source-manager.tsx` 的 1~3 行引入处，按需保留双方引入即可。

## 升级内置 akiralereal/iptv 版本

修改 `Dockerfile` 首行 `ARG IPTV_TAG=5.5.0`（或构建时传 `--build-arg IPTV_TAG=x.y.z`）即可拉取新版官方镜像重新打包。

## Zenavo / Docker 环境变量说明

| 变量名 | 必填 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `PASSWORD` | 是 | - | LibreTV 访问密码（未设置时登录接口返回 503） |
| `IPTV_PASS` | 推荐 | 空 | 启用后可通过 `/<IPTV_PASS>/admin` 安全访问 IPTV 管理后台，且自动保护 `/<IPTV_PASS>/interface.m3u` |
| `mhost` / `PUBLIC_URL` | 推荐 | 自动识别请求头 | 绑定的公网域名（例如 `https://tv.example.com`），用于生成绝对订阅链接 |
| `PORT` | 否 | `8080` | 对外暴露的单容器统一端口 |
| `DEFAULT_SOURCES` | 否 | 内置 `fusion/default-sources.json` | 自定义初始点播源 JSON 数组 |
| `DEFAULT_LIVE_SOURCES` | 否 | 自动指向内置 IPTV | 自定义初始直播源 JSON 数组 |

持久化挂载目录：`/iptv/data`（保存 IPTV 频道缓存、台标缓存、EPG 与央视频登录态）。
