#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="$(basename "$0")"
ROS_SETUP="${LEAP_ROS_SETUP:-/opt/ros/jazzy/setup.bash}"
LEAP_WS="${LEAP_ROS_WS:-$HOME/leap_ros_ws}"
MICROROS_WS="${MICROROS_WS:-$HOME/microros_ws}"
DEV="${LEAP_PORT:-/dev/ttyUSB0}"
BAUD="${LEAP_BAUD:-921600}"
SESSION="${LEAP_STACK_SESSION:-leap}"
MAP_YAML="${LEAP_MAP_YAML:-$HOME/physical-ai-lab/maps/leap_lab_v1.yaml}"
MAP_SET=0
REPLACE=1
PRINT_ONLY=0

usage() {
  cat <<'EOF'
用法: start_leap_nav2.sh [选项] [地图 YAML]

在 WSL 中用一个 tmux 会话启动 Nav2 导航所需的三个进程：
  agent    micro-ROS Agent（连接 ESP32）
  bringup  chuyun_bringup（机器人模型、EKF、TF、里程计与雷达驱动）
  nav2     chuyun_navigation2 的 navigation2.launch.py（加载已保存地图）

选项:
  --map <路径>       要加载的地图 YAML（默认 ~/physical-ai-lab/maps/leap_lab_v1.yaml，
                     也可用 LEAP_MAP_YAML 设置，或作为唯一的非选项位置参数传入）
  --dev <路径>       串口（默认 /dev/ttyUSB0，也可用 LEAP_PORT 设置）
  --baud <波特率>    Agent 串口波特率（默认 921600，也可用 LEAP_BAUD 设置）
  --session <名称>   tmux 会话名，只能含字母、数字、下划线和连字符
                     （默认 leap，也可用 LEAP_STACK_SESSION 设置）
  --replace          若同名 tmux 会话已存在，先停止它再重新创建（默认行为）
  --no-replace       若同名 tmux 会话已存在，拒绝覆盖并退出
  --print            只打印三个终端的手动命令；不检查串口/工作空间，也不启动进程
  -h, --help         显示本帮助

环境变量:
  LEAP_PORT           同 --dev
  LEAP_BAUD           同 --baud
  LEAP_STACK_SESSION  同 --session
  LEAP_MAP_YAML       同 --map
  LEAP_ROS_WS         leap_ros_ws 目录（默认 ~/leap_ros_ws）
  MICROROS_WS         micro-ROS 工作空间（默认 ~/microros_ws）

安全说明:
  脚本只创建并管理指定的 tmux 会话，不会结束其他终端里的旧 Agent、bringup、
  Nav2 或遥控节点，也不会发送零速度。启动前须保存好地图/配置、清场、架空车轮或
  留出安全空间，确认没有旧的 /cmd_vel 发布源；一次只保留一套 Agent/bringup/Nav2。
  默认会先停止同名 tmux 会话再重建；被终止的进程可能仍在驱动电机，不代表小车
  已停车或物理急停。需要保留正在运行的会话时请加 --no-replace。

启动后:
  tmux attach -t <会话名>            查看日志（Ctrl+b 然后 n/p 切换窗口）
  tmux kill-session -t <会话名>      结束该会话中的三个进程（不等同于急停）
EOF
}

while (($# > 0)); do
  case "$1" in
    --dev)
      [[ $# -ge 2 ]] || { echo "错误: --dev 需要一个路径参数。" >&2; exit 2; }
      DEV="$2"
      shift 2
      ;;
    --dev=*)
      DEV="${1#*=}"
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
    --map)
      [[ $# -ge 2 ]] || { echo "错误: --map 需要一个地图 YAML 路径。" >&2; exit 2; }
      if ((MAP_SET)); then
        echo "错误: 地图路径只能指定一次。" >&2
        exit 2
      fi
      MAP_YAML="$2"
      MAP_SET=1
      shift 2
      ;;
    --map=*)
      if ((MAP_SET)); then
        echo "错误: 地图路径只能指定一次。" >&2
        exit 2
      fi
      MAP_YAML="${1#*=}"
      MAP_SET=1
      shift
      ;;
    --session)
      [[ $# -ge 2 ]] || { echo "错误: --session 需要一个名称参数。" >&2; exit 2; }
      SESSION="$2"
      shift 2
      ;;
    --session=*)
      SESSION="${1#*=}"
      shift
      ;;
    --replace)
      REPLACE=1
      shift
      ;;
    --no-replace)
      REPLACE=0
      shift
      ;;
    --print)
      PRINT_ONLY=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    -*)
      echo "错误: 未知参数 '$1'。" >&2
      echo "运行 'bash $SCRIPT_NAME --help' 查看用法。" >&2
      exit 2
      ;;
    *)
      if ((MAP_SET)); then
        echo "错误: 地图路径只能指定一次。" >&2
        exit 2
      fi
      MAP_YAML="$1"
      MAP_SET=1
      shift
      ;;
  esac
done

if [[ ! "$BAUD" =~ ^[0-9]+$ ]]; then
  echo "错误: 波特率 '$BAUD' 不是数字。" >&2
  exit 2
fi

if [[ ! "$SESSION" =~ ^[A-Za-z0-9_-]+$ ]]; then
  echo "错误: tmux 会话名 '$SESSION' 不合法；只能包含字母、数字、下划线和连字符。" >&2
  exit 2
fi

if [[ -z "$DEV" ]]; then
  echo "错误: 串口路径不能为空。" >&2
  exit 2
fi

if [[ -z "$LEAP_WS" || -z "$MICROROS_WS" ]]; then
  echo "错误: 工作空间目录不能为空。" >&2
  exit 2
fi

if [[ -z "$MAP_YAML" ]]; then
  echo "错误: 地图 YAML 路径不能为空。" >&2
  exit 2
fi

MICRO_SETUP="$MICROROS_WS/install/local_setup.bash"
LEAP_SETUP="$LEAP_WS/install/setup.bash"

quote() {
  printf '%q' "$1"
}

ROS_SETUP_QUOTED="$(quote "$ROS_SETUP")"
MICRO_SETUP_QUOTED="$(quote "$MICRO_SETUP")"
LEAP_SETUP_QUOTED="$(quote "$LEAP_SETUP")"
DEV_QUOTED="$(quote "$DEV")"
BAUD_QUOTED="$(quote "$BAUD")"
MAP_ARG_QUOTED="$(quote "map:=$MAP_YAML")"

AGENT_CMD="source $ROS_SETUP_QUOTED && source $MICRO_SETUP_QUOTED && ros2 run micro_ros_agent micro_ros_agent serial --dev $DEV_QUOTED -b $BAUD_QUOTED"
BRINGUP_CMD="source $ROS_SETUP_QUOTED && source $LEAP_SETUP_QUOTED && ros2 launch chuyun_bringup chuyun_bringup.launch.py"
NAV2_CMD="source $ROS_SETUP_QUOTED && source $LEAP_SETUP_QUOTED && ros2 launch chuyun_navigation2 navigation2.launch.py $MAP_ARG_QUOTED"

if ((PRINT_ONLY)); then
  cat <<EOF
不使用 tmux 时，请分别打开三个 WSL 终端执行：

终端 1（agent）:
$AGENT_CMD

终端 2（bringup）:
$BRINGUP_CMD

终端 3（nav2）:
$NAV2_CMD
EOF
  exit 0
fi

echo "=== LEAP Nav2 导航栈启动 ==="
echo "[1/3] 检查 tmux、ROS 2 与两个工作空间..."

if ! command -v tmux >/dev/null 2>&1; then
  echo "[错误] 找不到 tmux。请先在 WSL 中运行: sudo apt install -y tmux" >&2
  echo "不想安装 tmux 时，可用 'bash $SCRIPT_NAME --print' 打印三个终端的手动命令。" >&2
  exit 1
fi

if [[ ! -f "$ROS_SETUP" ]]; then
  echo "[错误] 找不到 $ROS_SETUP。请先安装 ROS 2 Jazzy，并在 WSL 中运行本脚本。" >&2
  exit 1
fi

if [[ ! -f "$MICRO_SETUP" ]]; then
  echo "[错误] 找不到 micro-ROS 安装脚本: $MICRO_SETUP" >&2
  echo "确认 micro-ROS 工作空间已编译；如果不在默认位置，用 MICROROS_WS 指定。" >&2
  exit 1
fi

if [[ ! -f "$LEAP_SETUP" ]]; then
  echo "[错误] 找不到机器人工作空间安装脚本: $LEAP_SETUP" >&2
  echo "请先编译 chuyun_bringup 与 chuyun_navigation2；如果工作空间不在默认位置，用 LEAP_ROS_WS 指定。" >&2
  exit 1
fi

package_available() (
  set +u
  source "$ROS_SETUP" >/dev/null 2>&1 || exit 1
  source "$1" >/dev/null 2>&1 || exit 1
  command -v ros2 >/dev/null 2>&1 || exit 1
  ros2 pkg prefix "$2" >/dev/null 2>&1
)

if ! package_available "$MICRO_SETUP" micro_ros_agent; then
  echo "[错误] 加载 ROS 2 与 $MICRO_SETUP 后找不到 micro_ros_agent 包。" >&2
  echo "请确认 MICROROS_WS 指向已成功编译的 micro-ROS 工作空间。" >&2
  exit 1
fi

if ! package_available "$LEAP_SETUP" chuyun_bringup; then
  echo "[错误] 加载 ROS 2 与 $LEAP_SETUP 后找不到 chuyun_bringup 包。" >&2
  echo "请确认 LEAP_ROS_WS 指向已成功编译的工作空间。" >&2
  exit 1
fi

if ! package_available "$LEAP_SETUP" chuyun_navigation2; then
  echo "[错误] 加载 ROS 2 与 $LEAP_SETUP 后找不到 chuyun_navigation2 包。" >&2
  echo "请先在 WSL 中构建: cd \"\$HOME/leap_ros_ws\" && colcon build --packages-select chuyun_navigation2" >&2
  exit 1
fi

echo "micro-ROS 工作空间: $MICROROS_WS"
echo "机器人工作空间: $LEAP_WS"
echo "串口: $DEV   波特率: $BAUD   tmux 会话: $SESSION"
echo "地图 YAML: $MAP_YAML"

echo "[2/3] 检查串口与地图..."
if [[ ! -e "$DEV" ]]; then
  echo "[错误] 串口不存在: $DEV" >&2
  echo "请检查小车供电/USB 线，在 Windows 中运行 scripts\\attach_leap_usb.bat，再用 'ls -l /dev/ttyUSB*' 确认设备名。" >&2
  exit 1
fi

if [[ ! -c "$DEV" ]]; then
  echo "[错误] 这不是串口字符设备: $DEV" >&2
  exit 1
fi

if [[ ! -r "$DEV" || ! -w "$DEV" ]]; then
  echo "[错误] 当前用户没有读写 $DEV 的权限。" >&2
  echo "将当前用户加入 dialout 组（只需一次，然后重新登录 WSL）：" >&2
  echo "  sudo usermod -aG dialout \"\$USER\"" >&2
  exit 1
fi

if command -v fuser >/dev/null 2>&1 && fuser "$DEV" >/dev/null 2>&1; then
  echo "[错误] 串口被其他进程占用: $DEV" >&2
  fuser -v "$DEV" 2>&1 || true
  echo "可能是其他终端里的旧 Agent。先停止它，再重新运行本脚本。" >&2
  exit 1
fi

if [[ ! -f "$MAP_YAML" ]]; then
  echo "[错误] 地图文件不存在: $MAP_YAML" >&2
  echo "请先保存地图，或用 --map 指定要加载的 YAML。" >&2
  exit 1
fi

if [[ ! -r "$MAP_YAML" ]]; then
  echo "[错误] 当前用户无法读取地图文件: $MAP_YAML" >&2
  exit 1
fi

# tmux 窗口可能从其他工作目录启动，交给 launch 的路径必须是绝对路径。
MAP_YAML="$(realpath -- "$MAP_YAML")"
MAP_ARG_QUOTED="$(quote "map:=$MAP_YAML")"
NAV2_CMD="source $ROS_SETUP_QUOTED && source $LEAP_SETUP_QUOTED && ros2 launch chuyun_navigation2 navigation2.launch.py $MAP_ARG_QUOTED"

echo "[3/3] 检查同名 tmux 会话并启动..."
session_exists() {
  tmux has-session -t "=$SESSION" 2>/dev/null
}

if session_exists; then
  if ((REPLACE)); then
    echo "检测到已有 tmux 会话 '$SESSION'，将先停止并重建（可用 --no-replace 拒绝覆盖）..."
    if ! tmux kill-session -t "=$SESSION"; then
      echo "[错误] 无法停止旧 tmux 会话 '$SESSION'。请先手动检查 'tmux list-sessions'。" >&2
      exit 1
    fi
    for _ in {1..25}; do
      session_exists || break
      sleep 0.2
    done
    if session_exists; then
      echo "[错误] 旧 tmux 会话 '$SESSION' 仍未退出，请手动检查后再试。" >&2
      exit 1
    fi
    # 给会话中的进程一点时间响应 SIGHUP 并释放串口。
    sleep 0.5
  else
    echo "[错误] tmux 会话 '$SESSION' 已存在，--no-replace 不允许覆盖正在运行的栈。" >&2
    echo "查看现有会话: tmux attach -t '$SESSION'" >&2
    echo "确认可停掉它时: 去掉 --no-replace 后重试。" >&2
    exit 1
  fi
fi

cleanup_incomplete_start() {
  echo "[错误] 创建或下发窗口命令失败，正在清理本次创建的 tmux 会话 '$SESSION'。" >&2
  tmux kill-session -t "=$SESSION" >/dev/null 2>&1 || true
  exit 1
}

if ! tmux new-session -d -s "$SESSION" -n agent; then
  echo "[错误] 无法创建 tmux 会话 '$SESSION'。" >&2
  exit 1
fi

if ! tmux new-window -d -t "=$SESSION" -n bringup; then
  cleanup_incomplete_start
fi
if ! tmux new-window -d -t "=$SESSION" -n nav2; then
  cleanup_incomplete_start
fi

send_command() {
  local window="$1"
  local command="$2"
  if ! tmux send-keys -t "=$SESSION:$window" -l "$command"; then
    cleanup_incomplete_start
  fi
  if ! tmux send-keys -t "=$SESSION:$window" C-m; then
    cleanup_incomplete_start
  fi
}

# 先启动 Agent，再启动依赖它的 bringup 与 nav2。
send_command agent "$AGENT_CMD"
send_command bringup "$BRINGUP_CMD"
send_command nav2 "$NAV2_CMD"

cat <<EOF

已启动 tmux 会话 '$SESSION'，窗口如下：
  agent    micro-ROS Agent（$DEV @ $BAUD）
  bringup  chuyun_bringup
  nav2     chuyun_navigation2 / navigation2.launch.py（地图: $MAP_YAML）

查看日志: tmux attach -t $SESSION
切换窗口: Ctrl+b 然后 n / p；只列出窗口: tmux list-windows -t $SESSION
停止整套栈: tmux kill-session -t $SESSION

注意: 脚本已返回，但三个进程在 tmux 中继续后台运行。请 attach 检查三个窗口日志；
      确认地图加载、定位、TF 与 /cmd_vel 无冲突后再发目标。封装只做启动前检查，
      不验证地图质量、导航是否成功，也不会自动发零速度或停车；退出 tmux 不等于急停。
EOF
