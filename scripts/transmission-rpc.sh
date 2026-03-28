#!/bin/bash
# Transmission RPC 辅助脚本
# 用法: ./transmission-rpc.sh <config_path> <action> [args]

CONFIG_PATH="$1"
ACTION="$2"
shift 2

# 读取配置
if [ ! -f "$CONFIG_PATH" ]; then
  echo "错误: 配置文件不存在: $CONFIG_PATH"
  exit 1
fi

TRANS_HOST=$(jq -r '.transmission.host // "localhost"' "$CONFIG_PATH")
TRANS_PORT=$(jq -r '.transmission.port // "9091"' "$CONFIG_PATH")
TRANS_USER=$(jq -r '.transmission.user // empty' "$CONFIG_PATH")
TRANS_PASS=$(jq -r '.transmission.password // empty' "$CONFIG_PATH")

# 构建 Transmission URL
TRANS_URL="http://${TRANS_HOST}:${TRANS_PORT}/transmission/rpc"

# 获取 Session ID
get_session_id() {
  local headers=$(curl -s -I "$TRANS_URL" 2>&1)
  echo "$headers" | grep -i "X-Transmission-Session-Id:" | sed 's/.*: //' | tr -d '\r'
}

# 调用 Transmission RPC
transmission_rpc() {
  local method="$1"
  local params="$2"
  local session_id

  # 尝试请求，如果遇到 409 则重试（需要 session ID）
  for i in {1..3}; do
    session_id=$(get_session_id)

    local auth_args=""
    if [ -n "$TRANS_USER" ] && [ -n "$TRANS_PASS" ]; then
      auth_args="-u ${TRANS_USER}:${TRANS_PASS}"
    fi

    local response=$(curl -s -X POST \
      -H "X-Transmission-Session-Id: ${session_id}" \
      -H "Content-Type: application/json" \
      $auth_args \
      -d "{\"method\":\"${method}\",\"arguments\":${params}}" \
      "$TRANS_URL")

    # 检查是否成功
    if echo "$response" | jq -e '.result == "success"' > /dev/null 2>&1; then
      echo "$response"
      return 0
    fi

    # 如果不是 409 错误，直接返回
    if ! echo "$response" | grep -q "409.*Conflict"; then
      echo "$response"
      return 1
    fi

    # 等待后重试
    sleep 1
  done

  echo "$response"
  return 1
}

# 添加 torrent（通过 base64 编码的 metainfo）
add_torrent() {
  local metainfo="$1"  # base64 编码的 torrent 内容
  local download_dir="$2"  # 可选：下载目录

  local dir_param=""
  if [ -n "$download_dir" ]; then
    dir_param=",\"download-dir\":\"${download_dir}\""
  fi

  local params="{\"metainfo\":\"${metainfo}\"${dir_param}}"
  transmission_rpc "torrent-add" "$params"
}

# 获取所有 torrent 信息
list_torrents() {
  local fields='["id","name","hashString","status","progress","downloadDir","sizeWhenDone"]'
  transmission_rpc "torrent-get" "{\"fields\":${fields}}"
}

# 根据 hash 删除 torrent
remove_torrent() {
  local hash_string="$1"
  local delete_data="${2:-false}"  # 是否同时删除数据

  local method="torrent-remove"
  local params="{\"ids\":[\"${hash_string}\"],\"delete-local-data\":${delete_data}}"

  transmission_rpc "$method" "$params"
}

# 执行请求
case "$ACTION" in
  add)
    add_torrent "$@"
    ;;
  list)
    list_torrents
    ;;
  remove)
    remove_torrent "$@"
    ;;
  session-id)
    get_session_id
    ;;
  *)
    echo "用法: $0 <config_path> <add|list|remove|session-id> [args]"
    echo "示例:"
    echo "  $0 config.json add \"base64_metainfo\" \"/path/to/download/dir\""
    echo "  $0 config.json list"
    echo "  $0 config.json remove \"hash-string\" true"
    echo "  $0 config.json session-id"
    exit 1
    ;;
esac
