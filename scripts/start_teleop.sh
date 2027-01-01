#!/usr/bin/env bash
# 低速键盘遥控 LEAP 小车；每次启动前加载 ROS 2 Jazzy 与 leap_ros_ws 环境。
set -euo pipefail

SCRIPT_NAME="$(basename "$0")"
ROS_SETUP="/opt/ros/jazzy/setup.bash"
WS="${LEAP_ROS_WS:-$HOME/leap_ros_ws}"
SPEED="${TELEOP_SPEED:-0.15}"
TURN="${TELEOP_TURN:-0.5}"
PACKAGE="teleop_twist_keyboard"
EXECUTABLE="teleop_twist_keyboard"
EXTRA_ARGS=()

# 保守上限，避免误输入过高的遥控速度；默认值比节点自带默认值更慢。
MAX_SPEED="0.5"
MAX_TURN="1.0"

usage() {
  cat <<'EOF'
用法: start_teleop.sh [封装选项] [-- ROS 参数...]

每次运行都先加载 ROS 2 Jazzy 与 leap_ros_ws，确认 ROS 发行版、包和工作空间
后，在前台启动 teleop_twist_keyboard 键盘遥控。启动后按 i/j/k/l 等键移动，
空格或 k 停车；先架空车轮确认方向，落地时保持周围安全、低速短时操作。

选项:
  --speed <数值>   线速度 speed（m/s），范围 (0, 0.5]，默认 0.15
  --turn <数值>    角速度 turn（rad/s），范围 (0, 1.0]，默认 0.5
  --ws <目录>      机器人工作空间（默认 ~/leap_ros_ws，也可用 LEAP_ROS_WS 设置）
  -h, --help       显示本帮助
  --               停止解析封装选项；其后的参数追加到预设的 --ros-args 之后

环境变量:
  TELEOP_SPEED   默认 speed；可被 --speed 覆盖
  TELEOP_TURN    默认 turn；可被 --turn 覆盖
  LEAP_ROS_WS    同 --ws；设置后仍可被 --ws 覆盖

示例:
  bash scripts/start_teleop.sh
  bash scripts/start_teleop.sh --speed 0.1 --turn 0.4
  TELEOP_SPEED=0.2 bash scripts/start_teleop.sh
  bash scripts/start_teleop.sh -- -r /cmd_vel:=/cmd_vel_test

说明:
  脚本只检查并启动键盘遥控节点，默认向 /cmd_vel 发布速度；不启动 Agent、
  bringup、SLAM 或 Nav2，也不检查 /leap_ros 是否在线。需要先让底盘和
  micro-ROS 链路就绪。连续按键期间遥控节点会持续发布速度；离开前请先按 k
  或空格发送零速度并观察小车停稳，再按 Ctrl+C 退出。软件停车不能替代
  可随时操作的物理断电方式。
EOF
}

show_usage_hint() {
  echo "用法: bash $SCRIPT_NAME [--speed <数值>] [--turn <数值>] [--ws <目录>] [-- ROS 参数...]" >&2
  echo "运行 'bash $SCRIPT_NAME --help' 查看详情。" >&2
}

while (($# > 0)); do
  case "$1" in
    --speed)
      [[ $# -ge 2 ]] || { echo "[错误] --speed 需要一个数值参数。" >&2; exit 2; }
      SPEED="$2"
      shift 2
      ;;
    --speed=*)
      SPEED="${1#*=}"
      shift
      ;;
    --turn)
      [[ $# -ge 2 ]] || { echo "[错误] --turn 需要一个数值参数。" >&2; exit 2; }
      TURN="$2"
      shift 2
      ;;
    --turn=*)
      TURN="${1#*=}"
      shift
      ;;
    --ws)
      [[ $# -ge 2 ]] || { echo "[错误] --ws 需要一个目录参数。" >&2; exit 2; }
      WS="$2"
      shift 2
      ;;
    --ws=*)
      WS="${1#*=}"
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      EXTRA_ARGS+=("$@")
      break
      ;;
    -*)
      echo "[错误] 未知选项 '$1'。" >&2
      show_usage_hint
      exit 2
      ;;
    *)
      echo "[错误] 多余的参数 '$1'；传给 ros2 的参数请放在 -- 之后。" >&2
      show_usage_hint
      exit 2
      ;;
  esac
done

is_decimal() {
  [[ "$1" =~ ^(0|[1-9][0-9]*)(\.[0-9]+)?$ ]]
}

validate_positive_decimal() {
  local label="$1"
  local value="$2"
  local max="$3"

  if ! is_decimal "$value" ||
    ! LC_ALL=C awk -v value="$value" -v max="$max" \
      'BEGIN { exit !((value + 0) > 0 && (value + 0) <= (max + 0)) }'; then
    echo "[错误] ${label}='${value}' 无效；必须是 (0, ${max}] 内的十进制数字。" >&2
    return 1
  fi
}

validate_positive_decimal "speed" "$SPEED" "$MAX_SPEED" || exit 2
validate_positive_decimal "turn" "$TURN" "$MAX_TURN" || exit 2

if [[ -z "$WS" ]]; then
  echo "[错误] 工作空间目录不能为空。" >&2
  exit 2
fi

echo "=== LEAP 低速键盘遥控 ==="
echo "[1/4] 检查 ROS 2 Jazzy 与 leap_ros_ws 安装..."

if [[ ! -f "$ROS_SETUP" ]]; then
  echo "[错误] 找不到 $ROS_SETUP。请先按环境记录安装 ROS 2 Jazzy，并在 WSL 中运行本脚本。" >&2
  exit 1
fi

if [[ ! -f "$WS/install/setup.bash" ]]; then
  echo "[错误] 找不到工作空间的安装脚本: $WS/install/setup.bash" >&2
  echo "请确认已成功编译 leap_ros_ws；如果工作空间不在默认位置，用 --ws <目录> 或 LEAP_ROS_WS 指定。" >&2
  exit 1
fi

echo "[2/4] 加载 ROS 2 Jazzy 与 leap_ros_ws 环境..."
echo "工作空间: $WS"

set +u
if ! source "$ROS_SETUP"; then
  set -u
  echo "[错误] 加载 $ROS_SETUP 失败。" >&2
  exit 1
fi
if ! source "$WS/install/setup.bash"; then
  set -u
  echo "[错误] 加载 $WS/install/setup.bash 失败。" >&2
  exit 1
fi
set -u

if [[ "${ROS_DISTRO:-}" != "jazzy" ]]; then
  echo "[错误] source 后 ROS_DISTRO 不是 jazzy（当前: ${ROS_DISTRO:-<未设置>}）。请检查终端中是否混入了其他 ROS 发行版的环境。" >&2
  exit 1
fi

echo "[3/4] 验证 teleop_twist_keyboard 包和可执行文件..."

if ! command -v ros2 >/dev/null 2>&1; then
  echo "[错误] 找不到 ros2 命令。确认 ROS 2 Jazzy 安装完整后重试。" >&2
  exit 1
fi

if ! TELEOP_PREFIX="$(ros2 pkg prefix "$PACKAGE" 2>/dev/null)"; then
  echo "[错误] 找不到 $PACKAGE 包。请确认 ROS 2 Jazzy 安装完整且环境已正确加载。" >&2
  exit 1
fi

if ! ros2 pkg executables "$PACKAGE" 2>/dev/null |
  LC_ALL=C awk -v package="$PACKAGE" -v executable="$EXECUTABLE" \
    '$1 == package && $2 == executable { found = 1 } END { exit !found }'; then
  echo "[错误] 包 $PACKAGE 中没有找到可执行文件 $EXECUTABLE。请检查 ROS 2 Jazzy 的 teleop_twist_keyboard 安装。" >&2
  exit 1
fi

ROS_ARGS=(--ros-args -p "speed:=${SPEED}" -p "turn:=${TURN}")
if ((${#EXTRA_ARGS[@]} > 0)); then
  ROS_ARGS+=("${EXTRA_ARGS[@]}")
fi

echo "teleop_twist_keyboard=$TELEOP_PREFIX"
echo "speed=${SPEED} m/s, turn=${TURN} rad/s"
echo "[4/4] 启动键盘遥控。按 i/j/k/l 等键移动，空格或 k 停车，Ctrl+C 退出。"
echo "提示: 先架空车轮确认方向；离开前先按 k 或空格并观察小车停稳。"
exec ros2 run "$PACKAGE" "$EXECUTABLE" "${ROS_ARGS[@]}"
