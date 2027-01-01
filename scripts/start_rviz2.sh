#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="$(basename "$0")"
ROS_SETUP="/opt/ros/jazzy/setup.bash"
ROS_PREFIX="/opt/ros/jazzy"
WS="${LEAP_ROS_WS:-$HOME/leap_ros_ws}"
RVIZ_ARGS=()

usage() {
  cat <<'EOF'
用法: start_rviz2.sh [封装选项] [rviz2 参数...]

每次运行都先加载 ROS 2 Jazzy 与 leap_ros_ws，确认两者都在 AMENT_PREFIX_PATH
中、rviz2 可找到且 chuyun_description 来自指定工作空间后，在前台启动 RViz2。
其余参数原样传给 rviz2，例如：

  bash scripts/start_rviz2.sh -d ~/my.rviz
  bash scripts/start_rviz2.sh -f map

选项:
  --ws <目录>   机器人工作空间（默认 ~/leap_ros_ws，也可用 LEAP_ROS_WS 设置）
  -h, --help    显示本帮助
  --            停止解析封装选项，其后的参数全部原样传给 rviz2

环境变量:
  LEAP_ROS_WS   同 --ws；设置后仍可被 --ws 覆盖

说明:
  脚本只负责加载环境、检查包解析并启动 RViz2，不启动 bringup、SLAM 或
  Agent，也不改变小车状态。RViz2 的 Fixed Frame、Map QoS 与显示项仍需按
  每日 runbook 设置；WSL2 软件渲染较耗资源，验证完关闭窗口或按 Ctrl+C。
EOF
}

ament_has_prefix() {
  local expected="$1"
  local entry
  local -a entries=()
  IFS=':' read -r -a entries <<< "${AMENT_PREFIX_PATH:-}"
  for entry in "${entries[@]}"; do
    [[ -n "$entry" ]] || continue
    if [[ "$(realpath -m -- "$entry")" == "$expected" ]]; then
      return 0
    fi
  done
  return 1
}

while (($# > 0)); do
  case "$1" in
    --ws)
      [[ $# -ge 2 ]] || { echo "错误: --ws 需要一个目录参数。" >&2; exit 2; }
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
      RVIZ_ARGS+=("$@")
      break
      ;;
    *)
      RVIZ_ARGS+=("$1")
      shift
      ;;
  esac
done

if [[ -z "$WS" ]]; then
  echo "错误: 工作空间目录不能为空。" >&2
  exit 2
fi

echo "=== LEAP RViz2 启动 ==="
echo "[1/4] 检查 ROS 2 Jazzy 与 leap_ros_ws 安装..."

if [[ ! -f "$ROS_SETUP" ]]; then
  echo "[错误] 找不到 $ROS_SETUP。请先按环境记录安装 ROS 2 Jazzy，并在 WSL 中运行本脚本。" >&2
  exit 1
fi

if [[ ! -f "$WS/install/setup.bash" ]]; then
  echo "[错误] 找不到工作空间的安装脚本: $WS/install/setup.bash" >&2
  echo "请确认已成功编译 leap_ros_ws（至少包含 chuyun_description）；如果工作空间不在默认位置，用 --ws <目录> 或 LEAP_ROS_WS 指定。" >&2
  exit 1
fi

WS_INSTALL_REAL="$(realpath -m -- "$WS/install")"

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

if ! ament_has_prefix "$(realpath -m -- "$ROS_PREFIX")" || ! ament_has_prefix "$WS_INSTALL_REAL"; then
  echo "[错误] source 后 AMENT_PREFIX_PATH 未同时包含 $ROS_PREFIX 与 $WS_INSTALL_REAL，环境不完整。" >&2
  echo "当前 AMENT_PREFIX_PATH=${AMENT_PREFIX_PATH:-<未设置>}" >&2
  exit 1
fi

echo "[3/4] 验证 RViz2 与 chuyun_description 的包解析..."

if ! command -v ros2 >/dev/null 2>&1; then
  echo "[错误] 找不到 ros2 命令。确认 ROS 2 Jazzy 安装完整后重试。" >&2
  exit 1
fi

RVIZ_BIN="$(command -v rviz2 || true)"
if [[ -z "$RVIZ_BIN" ]]; then
  echo "[错误] 找不到 rviz2 命令。请确认已安装 ROS 2 Jazzy 的桌面组件（含 RViz2）。" >&2
  exit 1
fi

if ! ros2 pkg prefix rviz2 >/dev/null 2>&1; then
  echo "[错误] ros2 无法解析 rviz2 包。确认 ROS 2 Jazzy 安装完整且环境已正确加载。" >&2
  exit 1
fi

if ! DESCRIPTION_PREFIX="$(ros2 pkg prefix chuyun_description 2>/dev/null)"; then
  echo "[错误] 找不到 chuyun_description 包。确认 $WS 已成功编译 chuyun_description，并且 --ws 指向正确的工作空间。" >&2
  exit 1
fi

DESCRIPTION_PREFIX_REAL="$(realpath -m -- "$DESCRIPTION_PREFIX")"
case "$DESCRIPTION_PREFIX_REAL/" in
  "$WS_INSTALL_REAL"/*) ;;
  *)
    echo "[错误] chuyun_description 解析到了 $DESCRIPTION_PREFIX_REAL，不在指定工作空间的 install 目录 $WS_INSTALL_REAL 下。" >&2
    echo "请重新 source 正确的安装环境，确认没有其他覆盖层遮蔽 $WS。" >&2
    exit 1
    ;;
esac

echo "AMENT_PREFIX_PATH=$AMENT_PREFIX_PATH"
echo "rviz2=$RVIZ_BIN"
echo "chuyun_description=$DESCRIPTION_PREFIX"

echo "[4/4] 启动 RViz2。关闭窗口或按 Ctrl+C 结束；WSL2 软件渲染验证完可及时关闭。"
exec "$RVIZ_BIN" "${RVIZ_ARGS[@]}"
