#!/usr/bin/env bash
# 向 LEAP 小车的 /cmd_vel 发布限时运动命令；正常结束、失败或中断时尽力补发零速度。
set -euo pipefail

SCRIPT_NAME="$(basename "$0")"

CMD="${1:-stop}"
DURATION="${2:-0.5}"
LINEAR_SPEED="${LINEAR_SPEED:-0.2}"
ANGULAR_SPEED="${ANGULAR_SPEED:-1.0}"
RATE="${RATE:-10}"

ROS_SETUP="/opt/ros/jazzy/setup.bash"
WS="${MICROROS_WS:-$HOME/microros_ws}"
STOP_TIMEOUT=5

# 开环点动的保守上限，避免参数误输入导致长时间或高速运动。
MAX_DURATION=5
MAX_LINEAR_SPEED=0.5
MAX_ANGULAR_SPEED=2.0
MAX_RATE=50

usage() {
  cat <<'EOF'
用法: move.sh <forward|backward|left|right|stop> [duration]

向 LEAP 小车的 /cmd_vel 发布限时速度命令，用于快速验证小车响应。
forward 前进、backward 后退、left 左转、right 右转、stop 发零速度。
不给命令时等同于 stop；运动命令的 duration 默认 0.5 秒。

参数:
  duration        本次运动持续时间（秒），范围 (0, 5]，默认 0.5

环境变量:
  LINEAR_SPEED    前进/后退线速度（m/s），默认 0.2，范围 (0, 0.5]
  ANGULAR_SPEED   左转/右转角速度（rad/s），默认 1.0，范围 (0, 2.0]
  RATE            运动期间的发布频率（Hz），默认 10，范围 1–50 的整数
  MICROROS_WS     micro-ROS 工作空间（默认 ~/microros_ws）
                  工作空间已编译时尝试加载其环境；/cmd_vel 发布不依赖 Agent 包

示例:
  bash scripts/move.sh stop
  bash scripts/move.sh forward 0.5
  bash scripts/move.sh backward 0.5
  bash scripts/move.sh left 0.5
  bash scripts/move.sh right 0.5
  LINEAR_SPEED=0.1 bash scripts/move.sh forward 1.0

安全提醒:
  脚本只发布 /cmd_vel，不启动 Agent，也不检查 /leap_ros 是否在线。
  先架空车轮确认方向；落地只做短时、低速测试，车边准备可立即操作的断电方式。
  正常结束、发布失败或 Ctrl+C 时，脚本都会尝试补发一次零速度；
  若补发失败会报错并返回非零。软件补零不能替代物理断电。
EOF
}

show_usage_hint() {
  echo "用法: bash $SCRIPT_NAME <forward|backward|left|right|stop> [duration]" >&2
  echo "运行 'bash $SCRIPT_NAME --help' 查看详情。" >&2
}

if [[ "$CMD" == "-h" || "$CMD" == "--help" ]]; then
  usage
  exit 0
fi

if (($# > 2)); then
  echo "[错误] 参数过多。" >&2
  show_usage_hint
  exit 2
fi

case "$CMD" in
  forward | backward | left | right) ;;
  stop)
    if (($# > 1)); then
      echo "[错误] stop 不接受时长参数。" >&2
      show_usage_hint
      exit 2
    fi
    ;;
  *)
    echo "[错误] 未知命令 '$CMD'。" >&2
    show_usage_hint
    exit 2
    ;;
esac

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

validate_rate() {
  if ! [[ "$RATE" =~ ^[1-9][0-9]*$ ]] ||
    ! LC_ALL=C awk -v value="$RATE" -v max="$MAX_RATE" \
      'BEGIN { exit !((value + 0) >= 1 && (value + 0) <= (max + 0)) }'; then
    echo "[错误] RATE='${RATE}' 无效；必须是 1–${MAX_RATE} 的整数（Hz）。" >&2
    return 1
  fi
}

case "$CMD" in
  forward | backward)
    validate_positive_decimal "运动时长" "$DURATION" "$MAX_DURATION" || exit 2
    validate_positive_decimal "LINEAR_SPEED" "$LINEAR_SPEED" "$MAX_LINEAR_SPEED" || exit 2
    validate_rate || exit 2
    ;;
  left | right)
    validate_positive_decimal "运动时长" "$DURATION" "$MAX_DURATION" || exit 2
    validate_positive_decimal "ANGULAR_SPEED" "$ANGULAR_SPEED" "$MAX_ANGULAR_SPEED" || exit 2
    validate_rate || exit 2
    ;;
  stop) ;;
esac

MOTION_ACTIVE=0

load_ros_environment() {
  if [[ ! -f "$ROS_SETUP" ]]; then
    echo "[错误] 找不到 $ROS_SETUP，无法发布 /cmd_vel。" >&2
    echo "请确认已安装 ROS 2 Jazzy，或在 WSL 的 Ubuntu-24.04 中运行本脚本。" >&2
    return 1
  fi
  if ! command -v timeout >/dev/null 2>&1; then
    echo "[错误] 找不到 timeout 命令（coreutils），无法限制发布命令的运行时间。" >&2
    return 1
  fi

  set +u
  if ! source "$ROS_SETUP"; then
    set -u
    echo "[错误] 加载 $ROS_SETUP 失败。" >&2
    return 1
  fi
  if [[ -f "$WS/install/local_setup.bash" ]]; then
    if ! source "$WS/install/local_setup.bash"; then
      set -u
      echo "[错误] 加载 $WS/install/local_setup.bash 失败。" >&2
      echo "请检查 MICROROS_WS；发布 /cmd_vel 只需要基础 ROS 2 环境。" >&2
      return 1
    fi
  fi
  set -u

  if ! command -v ros2 >/dev/null 2>&1; then
    echo "[错误] 加载 ROS 2 环境后仍找不到 ros2 命令。" >&2
    return 1
  fi
}

publish_zero() {
  local rc=0

  if timeout --signal=INT --kill-after=1s "${STOP_TIMEOUT}s" \
    ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist \
    '{linear: {x: 0.0}, angular: {z: 0.0}}' >/dev/null; then
    return 0
  else
    rc=$?
  fi

  return "$rc"
}

cleanup() {
  local rc=$?
  local stop_rc=0

  trap - EXIT INT TERM
  # 补零期间即使再次按 Ctrl+C 也先让这次发布走完（最多等 STOP_TIMEOUT 秒）。
  trap ':' INT TERM

  if ((MOTION_ACTIVE)); then
    MOTION_ACTIVE=0
    echo "运动发布已结束，正在补发零速度..."
    if publish_zero; then
      echo "已补发零速度，停车。"
    else
      stop_rc=$?
      echo "[错误] 补发零速度失败（退出码 $stop_rc）。请立即切断小车电源并检查 Agent、ROS 2 和 /cmd_vel 链路。" >&2
      if ((rc == 0)); then
        rc=1
      fi
    fi
  fi

  exit "$rc"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

run_stop() {
  local rc=0

  if publish_zero; then
    echo "已发送零速度停车命令。"
    return 0
  else
    rc=$?
  fi

  echo "[错误] 发送零速度失败（退出码 $rc）。请立即切断小车电源并检查 Agent、ROS 2 和 /cmd_vel 链路。" >&2
  return "$rc"
}

run_motion() {
  local direction="$1"
  local linear="$2"
  local angular="$3"
  local rc=0

  echo "=== LEAP 小车快捷运动 ==="
  echo "方向: $direction | 线速度: ${linear} m/s | 角速度: ${angular} rad/s"
  echo "时长: ${DURATION} s | 发布频率: ${RATE} Hz"
  echo "[安全] 确认车轮已架空或场地安全；异常时立即切断小车电源。"

  MOTION_ACTIVE=1
  if timeout --signal=INT --kill-after=1s "${DURATION}s" \
    ros2 topic pub -r "$RATE" /cmd_vel geometry_msgs/msg/Twist \
    "{linear: {x: $linear}, angular: {z: $angular}}" >/dev/null; then
    rc=0
  else
    rc=$?
  fi

  # timeout 到时后会以 124 退出；这是限时发布正常结束的方式。
  if ((rc != 124)); then
    echo "[错误] 速度发布命令异常退出（退出码 $rc），未按预期持续到设定时长。" >&2
    return 1
  fi

  echo "已达到设定时长 ${DURATION} s，停止发布并补发零速度。"
  return 0
}

if [[ "$CMD" == "stop" ]]; then
  load_ros_environment
  run_stop
else
  load_ros_environment

  case "$CMD" in
    forward)
      distance="$(LC_ALL=C awk -v speed="$LINEAR_SPEED" -v duration="$DURATION" \
        'BEGIN { printf "%.3f", speed * duration }')"
      echo "理论位移约 ${distance} m；实际位移受地面摩擦、电量和打滑影响，不是精确控制。"
      run_motion "前进" "$LINEAR_SPEED" "0"
      ;;
    backward)
      distance="$(LC_ALL=C awk -v speed="$LINEAR_SPEED" -v duration="$DURATION" \
        'BEGIN { printf "%.3f", speed * duration }')"
      echo "理论位移约 ${distance} m（反向）；实际位移受地面摩擦、电量和打滑影响，不是精确控制。"
      run_motion "后退" "-$LINEAR_SPEED" "0"
      ;;
    left)
      angle_rad="$(LC_ALL=C awk -v speed="$ANGULAR_SPEED" -v duration="$DURATION" \
        'BEGIN { printf "%.3f", speed * duration }')"
      angle_deg="$(LC_ALL=C awk -v speed="$ANGULAR_SPEED" -v duration="$DURATION" \
        'BEGIN { printf "%.1f", speed * duration * 180 / 3.141592653589793 }')"
      echo "理论转角约 ${angle_rad} rad（约 ${angle_deg}°）；实际转角受地面摩擦、电量和打滑影响，不是精确控制。"
      run_motion "左转（逆时针）" "0" "$ANGULAR_SPEED"
      ;;
    right)
      angle_rad="$(LC_ALL=C awk -v speed="$ANGULAR_SPEED" -v duration="$DURATION" \
        'BEGIN { printf "%.3f", speed * duration }')"
      angle_deg="$(LC_ALL=C awk -v speed="$ANGULAR_SPEED" -v duration="$DURATION" \
        'BEGIN { printf "%.1f", speed * duration * 180 / 3.141592653589793 }')"
      echo "理论转角约 ${angle_rad} rad（约 ${angle_deg}°）；实际转角受地面摩擦、电量和打滑影响，不是精确控制。"
      run_motion "右转（顺时针）" "0" "-$ANGULAR_SPEED"
      ;;
  esac
fi
