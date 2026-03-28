# BYR 视频下载 Skill

从 BYR（北邮人PT）下载 torrent 并添加到 Transmission。

## 快速开始

### 1. 配置环境变量

在 `~/.bashrc` 或 `~/.zshrc` 中添加：

```bash
# BYR Cookie（必需）
export BYR_COOKIE="session_id=xxx; auth_token=yyy"

# Transmission（可选，有默认值）
export TRANSMISSION_HOST="localhost"
export TRANSMISSION_PORT="9091"
export TRANSMISSION_USER=""
export TRANSMISSION_PASSWORD=""
```

**获取 BYR Cookie**：查看 `BYR_COOKIE_GUIDE.md` 或 `../video-search/BYR_COOKIE_GUIDE.md`

### 2. 测试连接

**测试 Transmission 连接**：
```bash
./scripts/transmission-rpc.sh session-id
```

应该返回一个 session ID。

**列出当前下载任务**：
```bash
./scripts/transmission-rpc.sh list
```

**测试下载（需要有效的 torrent ID）**：
```bash
./scripts/byr-download.sh 123456
```

## 使用示例

### 直接下载
```bash
./scripts/byr-download.sh 123456 "盗梦空间" "[电影] 盗梦空间"
```

### 从搜索结果下载
1. 先使用 video-search skill 搜索
2. 获取 torrent ID
3. 调用下载脚本

## 错误排查

### 问题：无法连接到 Transmission
- 检查 Transmission 是否运行
- 检查 `TRANSMISSION_HOST` 和 `TRANSMISSION_PORT` 配置
- 检查防火墙设置

### 问题：下载失败
- 检查 `BYR_COOKIE` 是否过期
- 确认 torrent ID 存在

### 问题：认证失败
- 检查 `TRANSMISSION_USER` 和 `TRANSMISSION_PASSWORD`
- 确认 Transmission RPC 权限设置
