#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="$(basename "$0")"
ROS_SETUP="/opt/ros/jazzy/setup.bash"
WS="${LEAP_ROS_WS:-$HOME/leap_ros_ws}"

usage() {
  cat <<'EOF'
用法: start_leap_bringup.sh [选项]

在 WSL 中加载 ROS 2 Jazzy 与 leap_ros_ws，然后在前台启动 chuyun_bringup。
保持此终端运行；按 Ctrl+C 停止 bringup。

选项:
  --ws <目录>   机器人工作空间（默认 ~/leap_ros_ws，也可用 LEAP_ROS_WS 设置）
  -h, --help    显示本帮助

环境变量:
  LEAP_ROS_WS   同 --ws；设置后仍可被 --ws 覆盖

说明:
  脚本负责检查安装、加载环境并启动 chuyun_bringup，不映射 USB，也不启动
  micro-ROS Agent。它不会停止旧节点，脚本自身也不调用 ros2 topic pub；
  但 bringup 包含手柄遥操节点，启动前仍须清场并确认无旧的 /cmd_vel 残留，
  且没有重复的 bringup、robot_state_publisher、EKF 或其他 TF / 速度发布源。
EOF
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
    *)
      echo "错误: 未知参数 '$1'。" >&2
      echo "运行 'bash $SCRIPT_NAME --help' 查看用法。" >&2
      exit 2
      ;;
  esac
done

if [[ -z "$WS" ]]; then
  echo "错误: 工作空间目录不能为空。" >&2
  exit 2
fi

echo "=== LEAP chuyun_bringup 启动 ==="
echo "[1/3] 检查 ROS 2 Jazzy 与 leap_ros_ws 安装..."

if [[ ! -f "$ROS_SETUP" ]]; then
  echo "[错误] 找不到 $ROS_SETUP。请先按环境记录安装 ROS 2 Jazzy，并在 WSL 中运行本脚本。" >&2
  exit 1
fi

if [[ ! -f "$WS/install/setup.bash" ]]; then
  echo "[错误] 找不到工作空间的安装脚本: $WS/install/setup.bash" >&2
  echo "请确认已编译 chuyun_bringup，而不是只拉取了源码；如果工作空间不在默认位置，用 --ws <目录> 或 LEAP_ROS_WS 指定。" >&2
  exit 1
fi

echo "[2/3] 加载 ROS 2 Jazzy 与 leap_ros_ws 环境..."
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

if ! command -v ros2 >/dev/null 2>&1; then
  echo "[错误] 找不到 ros2 命令。确认 ROS 2 Jazzy 安装完整后重试。" >&2
  exit 1
fi

if ! ros2 pkg prefix chuyun_bringup >/dev/null 2>&1; then
  echo "[错误] 找不到 chuyun_bringup 包。确认 $WS 已成功编译，并且 --ws 指向正确的工作空间。" >&2
  exit 1
fi

echo "[3/3] 启动 chuyun_bringup。保持此终端运行，按 Ctrl+C 停止。"
echo "等待 launch 日志；TF、/odom 与 /scan 请用另一个终端验证，详见每日 runbook 第 9 节。"

exec ros2 launch chuyun_bringup chuyun_bringup.launch.py
