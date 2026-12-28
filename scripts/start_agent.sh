#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="$(basename "$0")"

usage() {
  cat <<'EOF'
用法: start_agent.sh [选项]

在 WSL 中检查 LEAP 小车串口，加载 ROS 2 Jazzy 与 micro-ROS 工作空间，
并在前台启动 micro-ROS Agent。按 Ctrl+C 结束 Agent。

选项:
  --dev <路径>     指定串口（默认自动识别唯一的 /dev/ttyUSB* 或 /dev/ttyACM*）
  --baud <波特率>  串口波特率（默认 921600，也可用 LEAP_BAUD 设置）
  --ws <目录>      micro-ROS 工作空间（默认 ~/microros_ws，也可用 MICROROS_WS 设置）
  --replace        自动结束已有的 micro-ROS Agent 后再继续
  -h, --help       显示本帮助

环境变量:
  LEAP_PORT       同 --dev；设置后仍可被 --dev 覆盖
  LEAP_BAUD       同 --baud
  MICROROS_WS     同 --ws

说明:
  脚本不会自动发送零速度。Agent 连接成功后，请在另一个已加载 ROS 2 环境的终端里
  先发送零速度，再开始测试。
EOF
}

PORT="${LEAP_PORT:-}"
BAUD="${LEAP_BAUD:-921600}"
WS="${MICROROS_WS:-$HOME/microros_ws}"
REPLACE=0

while (($# > 0)); do
  case "$1" in
    --dev)
      [[ $# -ge 2 ]] || { echo "错误: --dev 需要一个路径参数。" >&2; exit 2; }
      PORT="$2"
      shift 2
      ;;
    --dev=*)
      PORT="${1#*=}"
      shift
      ;;
    --baud)
      [[ $# -ge 2 ]] || { echo "错误: --baud 需要一个波特率参数。" >&2; exit 2; }
      BAUD="$2"
      shift 2
      ;;
    --baud=*)
      BAUD="${1#*=}"
      shift
      ;;
    --ws)
      [[ $# -ge 2 ]] || { echo "错误: --ws 需要一个目录参数。" >&2; exit 2; }
      WS="$2"
      shift 2
      ;;
    --ws=*)
      WS="${1#*=}"
      shift
      ;;
    --replace)
      REPLACE=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "错误: 未知参数 '$1'。" >&2
      echo "运行 'bash $SCRIPT_NAME --help' 查看用法。" >&2
      exit 2
      ;;
  esac
done

if [[ ! "$BAUD" =~ ^[0-9]+$ ]]; then
  echo "错误: 波特率 '$BAUD' 不是数字。" >&2
  exit 2
fi

AGENT_REGEX='(^|/| )micro_ros_agent( |$)'

find_agent_pids() {
  pgrep -f "$AGENT_REGEX" 2>/dev/null || true
}

stop_existing_agents() {
  local -a pids=()
  mapfile -t pids < <(find_agent_pids)

  if ((${#pids[@]} == 0)); then
    return 0
  fi

  echo "发送 SIGINT 给旧 Agent: ${pids[*]}"
  kill -INT "${pids[@]}" 2>/dev/null || true

  for _ in {1..15}; do
    sleep 0.2
    if ! find_agent_pids >/dev/null 2>&1; then
      echo "旧 Agent 已停止。"
      return 0
    fi
  done

  mapfile -t pids < <(find_agent_pids)
  if ((${#pids[@]} == 0)); then
    echo "旧 Agent 已停止。"
    return 0
  fi

  echo "SIGINT 未能停止，发送 SIGTERM: ${pids[*]}"
  kill -TERM "${pids[@]}" 2>/dev/null || true

  for _ in {1..10}; do
    sleep 0.2
    if ! find_agent_pids >/dev/null 2>&1; then
      echo "旧 Agent 已停止。"
      return 0
    fi
  done

  echo "错误: 无法停止旧的 micro-ROS Agent，请回到它的终端按 Ctrl+C。" >&2
  return 1
}

echo "=== LEAP micro-ROS Agent 启动 ==="

# 1. 找到唯一的串口设备。
if [[ -z "$PORT" ]]; then
  shopt -s nullglob
  ports=(/dev/ttyUSB* /dev/ttyACM*)
  shopt -u nullglob

  if ((${#ports[@]} == 0)); then
    cat >&2 <<'EOF'
[错误] 在 WSL 中找不到 /dev/ttyUSB* 或 /dev/ttyACM* 串口设备。
请检查：
  1. 小车已上电，并且使用能传数据的 USB 线；
  2. WSL 已启动；
  3. Windows 侧已执行 scripts\attach_leap_usb.bat；
  4. 设备在 Windows 设备管理器中显示为 COM 口。
EOF
    exit 1
  fi

  if ((${#ports[@]} > 1)); then
    echo "[错误] 发现多个串口设备，无法自动选择：" >&2
    printf '  %s\n' "${ports[@]}" >&2
    echo "请用 --dev <路径> 指定小车串口，例如：" >&2
    echo "  bash $SCRIPT_NAME --dev ${ports[0]}" >&2
    exit 1
  fi

  PORT="${ports[0]}"
fi

if [[ ! -e "$PORT" ]]; then
  echo "[错误] 串口不存在: $PORT" >&2
  echo "请在 Windows 中运行 scripts\\attach_leap_usb.bat，或在 WSL 中用 'ls -l /dev/ttyUSB*' 确认设备名。" >&2
  exit 1
fi

if [[ ! -c "$PORT" ]]; then
  echo "[错误] 这不是串口字符设备: $PORT" >&2
  exit 1
fi

if [[ ! -r "$PORT" || ! -w "$PORT" ]]; then
  echo "[错误] 当前用户没有读写 $PORT 的权限。" >&2
  echo "将当前用户加入 dialout 组（只需一次，然后重新登录 WSL）：" >&2
  echo "  sudo usermod -aG dialout \"\$USER\"" >&2
  exit 1
fi

echo "[1/4] 串口: $PORT   波特率: $BAUD"

# 2. 检查旧 Agent，避免两个 Agent 抢同一个串口。
echo "[2/4] 检查已有的 micro-ROS Agent..."

existing_agents="$(find_agent_pids | xargs -r ps -o pid=,args= -p 2>/dev/null || true)"
if [[ -n "$existing_agents" ]]; then
  echo "发现已有 Agent："
  printf '%s\n' "$existing_agents" | sed 's/^/  /'

  if ((REPLACE)); then
    echo "已指定 --replace，准备停止旧 Agent。"
    stop_existing_agents
  elif [[ -t 0 ]]; then
    read -r -p "是否停止以上 Agent 并继续？[y/N] " reply || reply=""
    case "$reply" in
      y | Y | yes | YES)
        stop_existing_agents
        ;;
      *)
        echo "已取消。请先正确处理旧 Agent，再重新运行本脚本。"
        exit 1
        ;;
    esac
  else
    echo "[错误] 当前不是交互终端，无法询问是否停止旧 Agent。" >&2
    echo "请加 --replace 自动停止，或先手动清理旧 Agent。" >&2
    exit 1
  fi
else
  echo "没有发现旧 Agent。"
fi

# 3. 加载 ROS 2 和 micro-ROS 环境。
echo "[3/4] 加载 ROS 2 Jazzy 与 micro-ROS 环境..."

if [[ ! -f /opt/ros/jazzy/setup.bash ]]; then
  echo "[错误] 找不到 /opt/ros/jazzy/setup.bash。先按环境记录安装 ROS 2 Jazzy。" >&2
  exit 1
fi

if [[ ! -f "$WS/install/local_setup.bash" ]]; then
  echo "[错误] 找不到 $WS/install/local_setup.bash。" >&2
  echo "确认 micro-ROS Agent 工作空间已经编译；可用 --ws 指定工作空间。" >&2
  exit 1
fi

set +u
if ! source /opt/ros/jazzy/setup.bash; then
  set -u
  echo "[错误] 加载 ROS 2 环境失败。" >&2
  exit 1
fi
if ! source "$WS/install/local_setup.bash"; then
  set -u
  echo "[错误] 加载 $WS/install/local_setup.bash 失败。" >&2
  exit 1
fi
set -u

if ! command -v ros2 >/dev/null 2>&1; then
  echo "[错误] 找不到 ros2 命令。" >&2
  exit 1
fi

if ! ros2 pkg prefix micro_ros_agent >/dev/null 2>&1; then
  echo "[错误] 找不到 micro_ros_agent 包。确认 $WS 编译成功且工作空间路径正确。" >&2
  exit 1
fi

if command -v fuser >/dev/null 2>&1 && fuser "$PORT" >/dev/null 2>&1; then
  echo "[错误] 串口仍被其他进程占用：" >&2
  fuser -v "$PORT" 2>&1 || true
  echo "请先停止占用该串口的进程。" >&2
  exit 1
fi

# 4. 前台运行 Agent。
echo "[4/4] 启动 Agent。保持此终端运行，按 Ctrl+C 停止。"
echo "等待日志出现 session established / participant created ..."
exec ros2 run micro_ros_agent micro_ros_agent serial --dev "$PORT" -b "$BAUD"
