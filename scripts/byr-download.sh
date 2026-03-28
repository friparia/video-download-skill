#!/bin/bash
# BYR Torrent 下载并发送到 Transmission
# 用法: ./byr-download.sh <torrent_id> [keyword] [name]

TORRENT_ID="$1"
KEYWORD="${2:-}"
NAME="${3:-}"

# 从环境变量读取配置
BYR_COOKIE="${BYR_COOKIE:-}"
TRANS_HOST="${TRANSMISSION_HOST:-localhost}"
TRANS_PORT="${TRANSMISSION_PORT:-9091}"
TRANS_USER="${TRANSMISSION_USER:-}"
TRANS_PASS="${TRANSMISSION_PASSWORD:-}"

if [ -z "$BYR_COOKIE" ]; then
  echo "错误: 缺少环境变量 BYR_COOKIE"
  exit 1
fi

# 下载 torrent 文件
echo "📥 正在从 BYR 下载 torrent 文件 (ID: ${TORRENT_ID})..."

# 保存到临时文件
TEMP_DOWNLOAD=$(mktemp)
curl -s -k \
  -H "Host: byr.pt" \
  -H "Cookie: ${BYR_COOKIE}" \
  -o "$TEMP_DOWNLOAD" \
  "https://byr.pt/download.php?id=${TORRENT_ID}"

# 检查文件是否下载成功
if [ ! -s "$TEMP_DOWNLOAD" ]; then
  echo "❌ 下载失败：无法获取 torrent 文件"
  echo "提示：可能是 Cookie 过期或 torrent ID 不存在"
  # 输出 JSON 格式错误（方便程序解析）
  echo "{\"success\": false, \"error\": \"cookie_expired\", \"message\": \"Cookie 已过期或无效\"}"
  rm -f "$TEMP_DOWNLOAD"
  exit 1
fi

# 检查是否是有效的 torrent 文件
if ! file "$TEMP_DOWNLOAD" | grep -q "BitTorrent"; then
  # file 命令可能不准确，检查内容特征
  if ! grep -q "^d[0-9]:" "$TEMP_DOWNLOAD"; then
    echo "❌ 下载失败：返回的不是有效的 torrent 文件"
    echo "提示：可能是 Cookie 过期或 torrent ID 不存在"
    # 输出 JSON 格式错误（方便程序解析）
    echo "{\"success\": false, \"error\": \"cookie_expired\", \"message\": \"Cookie 已过期或无效\"}"
    rm -f "$TEMP_DOWNLOAD"
    exit 1
  fi
fi

# 额外检查：如果返回的是 HTML 页面，说明可能被重定向到登录页
if grep -q "<html" "$TEMP_DOWNLOAD" || grep -q "<!DOCTYPE" "$TEMP_DOWNLOAD"; then
  echo "❌ 下载失败：返回的是 HTML 页面，不是 torrent 文件"
  echo "提示：Cookie 可能已过期，请重新登录 BYR PT 并更新 Cookie"
  # 输出 JSON 格式错误（方便程序解析）
  echo "{\"success\": false, \"error\": \"cookie_expired\", \"message\": \"Cookie 已过期或无效\"}"
  rm -f "$TEMP_DOWNLOAD"
  exit 1
fi

echo "✅ Torrent 文件下载成功"

# 直接从下载文件进行 base64 编码
TEMP_METAINFO=$(mktemp)
base64 -w 0 "$TEMP_DOWNLOAD" > "$TEMP_METAINFO"
rm -f "$TEMP_DOWNLOAD"

# 构建 Transmission URL
TRANS_URL="http://${TRANS_HOST}:${TRANS_PORT}/transmission/rpc"

# 获取 Session ID
echo "🔌 连接 Transmission..."
SESSION_ID=$(curl -s -I "$TRANS_URL" 2>&1 | grep -i "X-Transmission-Session-Id:" | sed 's/.*: //' | tr -d '\r')

if [ -z "$SESSION_ID" ]; then
  echo "❌ 无法连接到 Transmission (${TRANS_URL})"
  rm -f "$TEMP_METAINFO"
  exit 1
fi

echo "✅ 已连接到 Transmission"

# 添加到 Transmission
echo "⬇️  正在添加下载任务..."

# 创建请求体临时文件
TEMP_REQUEST=$(mktemp)
echo -n '{"method":"torrent-add","arguments":{"metainfo":"' > "$TEMP_REQUEST"
cat "$TEMP_METAINFO" >> "$TEMP_REQUEST"
echo -n '"}}' >> "$TEMP_REQUEST"

# 使用 @filename 从文件读取数据
ADD_RESPONSE=$(curl -s -X POST \
  -H "X-Transmission-Session-Id: ${SESSION_ID}" \
  -H "Content-Type: application/json" \
  ${TRANS_USER:+-u "${TRANS_USER}:${TRANS_PASS}"} \
  -d @"$TEMP_REQUEST" \
  "$TRANS_URL")

# 清理临时文件
rm -f "$TEMP_METAINFO" "$TEMP_REQUEST"

# 检查结果
RESULT=$(echo "$ADD_RESPONSE" | jq -r '.result')

if [ "$RESULT" != "success" ]; then
  echo "❌ 添加失败：$RESULT"
  echo "响应: $ADD_RESPONSE"
  exit 1
fi

# 提取信息
TORRENT_NAME=$(echo "$ADD_RESPONSE" | jq -r '.arguments."torrent-added".name // .arguments."torrent-duplicate".name // empty')
TORRENT_HASH=$(echo "$ADD_RESPONSE" | jq -r '.arguments."torrent-added".hashString // .arguments."torrent-duplicate".hashString // empty')
ID=$(echo "$ADD_RESPONSE" | jq -r '.arguments."torrent-added".id // .arguments."torrent-duplicate".id // empty')

# 检查是否重复
if echo "$ADD_RESPONSE" | jq -e '.arguments."torrent-duplicate"' > /dev/null 2>&1; then
  echo "⚠️  该 torrent 已存在于 Transmission 中"
  echo "   名称: ${TORRENT_NAME}"
  echo "   Hash: ${TORRENT_HASH}"
  echo "   ID: ${ID}"
else
  echo "✅ 下载任务已添加！"
  echo "   名称: ${TORRENT_NAME}"
  echo "   Hash: ${TORRENT_HASH}"
  echo "   ID: ${ID}"
fi

# 如果提供了关键词和名称，输出信息（可选：记录到日志或数据库）
if [ -n "$KEYWORD" ] && [ -n "$NAME" ]; then
  echo ""
  echo "📝 下载信息："
  echo "   搜索关键词: ${KEYWORD}"
  echo "   资源名称: ${NAME}"
fi

# 返回 JSON 格式（方便程序解析）
echo ""
echo "{
  \"success\": true,
  \"torrent_id\": \"${TORRENT_ID}\",
  \"name\": \"${TORRENT_NAME}\",
  \"hash\": \"${TORRENT_HASH}\",
  \"id\": \"${ID}\",
  \"keyword\": \"${KEYWORD}\",
  \"description\": \"${NAME}\"
}"
