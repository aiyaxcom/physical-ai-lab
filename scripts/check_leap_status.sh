#!/usr/bin/env bash
# 只读检查 LEAP 小车状态：串口、Agent、ROS 2 话题/节点、电池和里程计速度。
# 本脚本不会发布 /cmd_vel，也不会启动或停止 Agent。
set -u
set -o pipefail

SCRIPT_NAME="$(basename "$0")"
BATTERY_TOPIC="${LEAP_BATTERY_TOPIC:-/battery_state}"
BATTERY_TOPIC_EXPLICIT=0
if [[ -n "${LEAP_BATTERY_TOPIC:-}" ]]; then
  BATTERY_TOPIC_EXPLICIT=1
fi
WS="${MICROROS_WS:-$HOME/microros_ws}"
AGENT_REGEX='(^|/| )micro_ros_agent( |$)'

usage() {
  cat <<'EOF'
用法: check_leap_status.sh [选项]

只读检查 LEAP 小车状态。脚本不发布任何速度命令。

选项:
  -t, --battery-topic <话题>  指定电池话题（默认 /battery_state）
  -h, --help                  显示本帮助

环境变量:
  LEAP_BATTERY_TOPIC  同 --battery-topic
  MICROROS_WS         micro-ROS 工作空间（默认 ~/microros_ws）
EOF
}

while (($# > 0)); do
  case "$1" in
    -t | --battery-topic)
      [[ $# -ge 2 ]] || { echo "错误: $1 需要一个话题参数。" >&2; exit 2; }
      BATTERY_TOPIC="$2"
      BATTERY_TOPIC_EXPLICIT=1
      shift 2
      ;;
    --battery-topic=*)
      BATTERY_TOPIC="${1#*=}"
      BATTERY_TOPIC_EXPLICIT=1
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

is_number() {
  [[ "$1" =~ ^[0-9]+([.][0-9]+)?$ ]]
}

status_name() {
  case "$1" in
    0) echo "未知" ;;
    1) echo "充电中" ;;
    2) echo "放电中" ;;
    3) echo "未充电" ;;
    4) echo "已充满" ;;
    *) echo "未知编码" ;;
  esac
}

health_name() {
  case "$1" in
    0) echo "未知" ;;
    1) echo "良好" ;;
    2) echo "过热" ;;
    3) echo "失效" ;;
    4) echo "过压" ;;
    5) echo "未指定故障" ;;
    6) echo "过冷" ;;
    7) echo "看门狗超时" ;;
    8) echo "安全定时器超时" ;;
    *) echo "未知编码" ;;
  esac
}

load_ros_environment() {
  if [[ ! -f /opt/ros/jazzy/setup.bash ]]; then
    echo "[错误] 找不到 /opt/ros/jazzy/setup.bash，无法检查 ROS 2 状态。" >&2
    return 1
  fi
  if [[ ! -f "$WS/install/local_setup.bash" ]]; then
    echo "[错误] 找不到 $WS/install/local_setup.bash。" >&2
    echo "确认 micro-ROS Agent 工作空间已经编译；可用 MICROROS_WS 指定工作空间。" >&2
    return 1
  fi
  if ! command -v timeout >/dev/null 2>&1; then
    echo "[错误] 找不到 timeout 命令（coreutils），无法安全地限制 ROS 查询时间。" >&2
    return 1
  fi

  set +u
  if ! source /opt/ros/jazzy/setup.bash; then
    set -u
    echo "[错误] 加载 ROS 2 环境失败。" >&2
    return 1
  fi
  if ! source "$WS/install/local_setup.bash"; then
    set -u
    echo "[错误] 加载 $WS/install/local_setup.bash 失败。" >&2
    return 1
  fi
  set -u

  if ! command -v ros2 >/dev/null 2>&1; then
    echo "[错误] 找不到 ros2 命令。" >&2
    return 1
  fi

  return 0
}

topic_exists() {
  [[ -n "$topics" ]] && grep -Fxq -- "$1" <<<"$topics"
}

echo "=== LEAP 小车状态 ==="
echo "时间: $(date '+%Y-%m-%d %H:%M:%S')"

# 串口设备。
echo
echo "=== 串口设备 ==="
shopt -s nullglob
ports=(/dev/ttyUSB* /dev/ttyACM*)
shopt -u nullglob
if ((${#ports[@]} == 0)); then
  echo "没有发现 /dev/ttyUSB* 或 /dev/ttyACM*。"
else
  ls -l "${ports[@]}" 2>/dev/null || true
fi

# micro-ROS Agent 进程。
echo
echo "=== micro-ROS Agent ==="
agents="$(pgrep -af "$AGENT_REGEX" 2>/dev/null || true)"
if [[ -n "$agents" ]]; then
  printf '%s\n' "$agents" | sed 's/^/  /'
else
  echo "没有发现 micro_ros_agent 进程。"
fi

# 可能导致残留速度的命令行发布进程。
echo
echo "=== 残留 /cmd_vel 命令行发布进程 ==="
pub_procs="$(pgrep -af 'ros2 topic pub.*cmd_vel' 2>/dev/null || true)"
if [[ -n "$pub_procs" ]]; then
  printf '%s\n' "$pub_procs" | sed 's/^/  /'
  echo "警告: 发现仍在运行的 /cmd_vel 发布命令，测试前先停掉或处理它们。"
else
  echo "没有发现 ros2 topic pub ... /cmd_vel 命令行进程。"
  echo "注意: 此检查只能覆盖命令行发布进程，不能保证小车固件中没有残留速度。"
fi

if ! load_ros_environment; then
  exit 1
fi

# 先采集话题列表，后续用于判断话题是否存在。
echo
echo "正在查询 ROS 2（大概几秒）..." >&2
topics="$(timeout 6s ros2 topic list --no-daemon 2>/dev/null || true)"

# 如果用户没显式指定、也没有根命名空间下的 /battery_state，
# 尝试在话题列表中找一个唯一的 .../battery_state。
if ((BATTERY_TOPIC_EXPLICIT == 0)) &&
  [[ -n "$topics" ]] &&
  ! topic_exists "$BATTERY_TOPIC"; then
  battery_candidates="$(printf '%s\n' "$topics" | grep -E '(^|/)battery_state$' || true)"
  candidate_count="$(printf '%s\n' "$battery_candidates" | grep -c . || true)"
  if [[ "$candidate_count" == "1" ]]; then
    BATTERY_TOPIC="$battery_candidates"
  fi
fi

# 电池。
battery_raw="$(timeout 5s ros2 topic echo "$BATTERY_TOPIC" sensor_msgs/msg/BatteryState --once 2>/dev/null || true)"
# ros2 在没有发布者时会把 WARNING 写到 stdout；只接受真正的 BatteryState 字段。
if [[ -n "$battery_raw" ]] && ! grep -Eq '^(percentage|voltage|power_supply_status|power_supply_health):' <<<"$battery_raw"; then
  battery_raw=""
fi

echo
echo "=== 电池（$BATTERY_TOPIC） ==="
if [[ -z "$battery_raw" ]]; then
  echo "没有收到电池数据。"
  echo "排查: 确认 Agent 已连接；用 'ros2 topic list' 查看话题；"
  echo "     用 'ros2 topic echo $BATTERY_TOPIC --once' 查看原始数据。"
else
  percentage="$(printf '%s\n' "$battery_raw" | awk -F': *' '$1 == "percentage" { print $2; exit }')"
  voltage="$(printf '%s\n' "$battery_raw" | awk -F': *' '$1 == "voltage" { print $2; exit }')"
  power_status="$(printf '%s\n' "$battery_raw" | awk -F': *' '$1 == "power_supply_status" { print $2; exit }')"
  power_health="$(printf '%s\n' "$battery_raw" | awk -F': *' '$1 == "power_supply_health" { print $2; exit }')"

  if is_number "$percentage"; then
    percent_display="$(printf '%s\n' "$percentage" | LC_ALL=C awk '{ printf "%.0f%%", $1 * 100 }')"
    percent_int="$(printf '%s\n' "$percentage" | LC_ALL=C awk '{ printf "%.0f", $1 * 100 }')"
  else
    percent_display="未知"
    percent_int=""
  fi

  if is_number "$voltage"; then
    voltage_display="$(printf '%s\n' "$voltage" | LC_ALL=C awk '{ printf "%.2f V", $1 }')"
  else
    voltage_display="未知"
  fi

  if [[ "$power_status" =~ ^[0-9]+$ ]]; then
    status_display="$(status_name "$power_status") ($power_status)"
  else
    status_display="未知"
  fi

  if [[ "$power_health" =~ ^[0-9]+$ ]]; then
    health_display="$(health_name "$power_health") ($power_health)"
  else
    health_display="未知"
  fi

  echo "电量: $percent_display"
  echo "电压: $voltage_display"
  echo "电源状态: $status_display"
  echo "健康状态: $health_display"

  if [[ -n "$percent_int" ]] && ((percent_int <= 20)); then
    echo "警告: 电量不高于 20%，先充电或缩短测试时间。"
  fi
fi

# 里程计速度（只读取 twist.twist 子字段）。
echo
echo "=== 里程计速度（/odom 的 twist.twist） ==="
odom_twist="$(timeout 4s ros2 topic echo /odom --field twist.twist --once 2>/dev/null || true)"
# ros2 在没有发布者时会把 WARNING 写到 stdout；只把真正的 Twist 字段当数据。
if [[ -n "$odom_twist" ]] && grep -Eq '^[[:space:]]*(linear|angular):' <<<"$odom_twist"; then
  printf '%s\n' "$odom_twist" | sed '/^---$/d; s/^/  /'
else
  echo "没有收到 /odom 的 twist 数据。"
fi

# 话题、节点。
echo
echo "=== ROS 2 话题 ==="
if [[ -n "$topics" ]]; then
  printf '%s\n' "$topics"
else
  echo "没有发现话题。确认 Agent 已连接，且日志出现过 session established。"
fi

echo
echo "=== ROS 2 节点 ==="
nodes="$(timeout 4s ros2 node list --no-daemon 2>/dev/null || true)"
if [[ -n "$nodes" ]]; then
  printf '%s\n' "$nodes"
else
  echo "没有发现节点。"
fi

echo
echo "=== /cmd_vel 订阅情况 ==="
if topic_exists "/cmd_vel"; then
  timeout 3s ros2 topic info /cmd_vel --no-daemon 2>/dev/null || echo "获取 /cmd_vel 信息超时。"
else
  echo "没有发现 /cmd_vel 话题。"
fi

echo
echo "提示: 该脚本是只读的，不会发送零速度。连接或重启 Agent 后，"
echo "      请在另一个已加载 ROS 2 环境的终端里先发零速度，再开始测试。"
