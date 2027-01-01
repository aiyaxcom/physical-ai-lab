# 键盘遥控封装与关闭 Ubuntu 脚本

## 基本信息

- 日期：2027-01-01 深夜
- 当前里程碑：M1.3 日常操作与安全基线（进行中）；SLAM/Nav2 主线状态不变
- 本次目标：补齐交接中提到的 `start_teleop.sh`，并增加安全关闭指定 WSL 发行版的 Windows 入口
- 代码或文档版本：基于 `762bd08` 的本地修改

## 起因

此前定位 RViz2 mesh 与 SLAM 建图问题时，多次发现“终端环境没有完整 source”和“交接提到的脚本实际不在仓库”。本次按用户要求把已安装的 `teleop_twist_keyboard` 固化为 `scripts/start_teleop.sh`，并在 Windows 侧提供 `scripts/stop_ubuntu.bat`。两者不改变 Agent、bringup、SLAM 或 Nav2 的启动顺序，也不把尚未完成的实车验收写成通过。

## 1. `scripts/start_teleop.sh`

每次从仓库根目录运行：

```bash
bash scripts/start_teleop.sh
```

脚本加载 `/opt/ros/jazzy/setup.bash` 和所选工作空间的 `install/setup.bash`，确认发行版为 Jazzy、`teleop_twist_keyboard` 包和可执行文件存在，然后在前台启动已安装的键盘遥控节点并透传退出码。默认 `speed=0.15 m/s`、`turn=0.5 rad/s`，低于键盘遥控原本的高默认速度；`--speed`、`--turn`、`--ws`、`TELEOP_SPEED`、`TELEOP_TURN`、`LEAP_ROS_WS` 可覆盖，`--` 后的参数追加到预设 ROS 参数之后。`--help` 列出完整用法、帮助与回退原因。

可复现的调用示例：

```bash
bash scripts/start_teleop.sh --help
bash scripts/start_teleop.sh --speed 0.1 --turn 0.4
TELEOP_SPEED=0.2 bash scripts/start_teleop.sh
bash scripts/start_teleop.sh -- -r /cmd_vel:=/cmd_vel_test
```

安全边界：脚本只启动键盘遥控节点，默认向 `/cmd_vel` 发布速度；不启动或停止 Agent、bringup、SLAM、Nav2，也不检查 `/leap_ros` 是否在线。节点启动后按 `i/j/k/l` 等键移动，持续按键会持续发布；离开前先按 `k` 或空格发零速度并观察小车停稳，再按 `Ctrl+C`。软件停车不能替代物理断电。先确认只有这一个可信速度源，不要把键盘遥控与 `move.sh`、手柄遥操、`obstacle_stop.py` 或旧 publisher 同时使用。

验证与边界：

- 通过 WSL `bash -n` 与可执行权限检查；真实 WSL 中 `ros2 pkg prefix teleop_twist_keyboard` 和包内可执行文件可找到，帮助可正常显示。
- 隔离模拟 ROS 环境验证 **69 项**：帮助与参数校验、默认值/边界/环境变量与 CLI 覆盖、工作空间覆盖及带空格路径、缺包/缺可执行/缺安装/加载失败、ROS 参数透传、重复选项后者优先、子进程退出码透传等。
- 测试环境曾因隔离不彻底误启动真实遥控节点，出现非交互终端 `termios.error: (25, 'Inappropriate ioctl for device')`；已修正测试夹具强制隔离工作空间并重新通过。该次异常没有产生运动命令，未实车测试脚本。
- **尚未实车通过该封装驱动小车**；默认速度和参数范围是保守配置，不等于已经标定或验证了实际位移/转向/停车性能。

## 2. `scripts/stop_ubuntu.bat`

收尾时先完成正常停车并保存工作，再关闭 WSL。日常在 Windows 仓库根目录运行：

```powershell
scripts\stop_ubuntu.bat
```

默认目标是 `Ubuntu-24.04`，会先显示强制终止警告并询问是否继续；只有输入 `y`/`Y` 才继续，其他输入取消。确认已保存后可传 `-y`/`--yes` 跳过确认，也可传其他已安装的发行版名称或用 `UBUNTU_WSL_DISTRO` 改默认值；完整用法见 `scripts\stop_ubuntu.bat --help`。脚本校验发行版名称和 `wsl.exe` 可用性，调用的是**仅针对指定发行版的 `wsl --terminate <名称>`**，不会执行 `wsl --shutdown`，失败会报告实际退出码/错误并以非零退出。

**这是强制终止，不是正常关机或急停。** 它会结束该发行版里的全部终端、节点和进程，不会先保存地图/配置、停止速度发布者、保证小车停车或发送零速度。关闭前先按每日 runbook 收尾：发零速度、结束速度源、正常停止 Agent 和相关进程，确认小车已停稳或已断电并保存结果。异常运动仍先物理断电，不能用关闭 WSL 代替。

验证与边界：

- Windows 隔离模拟 `wsl.exe` 回归 **47 项**：帮助、不调用 WSL 的帮助路径、默认/环境变量/参数覆盖、`-y/--yes` 跳过确认、交互输入 `Y/y/n/空`、失败退出码与提示、重复/相互冲突选项、非法发行版名及元字符注入防护、精确调用参数为 `--terminate` + 目标发行版，不带额外引号或执行 `--shutdown`。
- 在真实 WSL 上只对不存在的发行版运行 `--yes` 错误路径：退出码 1，显示实际的 `WSL_E_DISTRO_NOT_FOUND` 与中文提示；**没有对运行中的真实 Ubuntu 执行终止测试**，因此真实交互体验、强制终止后的进程/挂载清理仍需人工走查。

## 结论与下一步

- 本次结论：补齐了两个日常封装及其参数校验、帮助、可执行权限和文档入口。它们是工程便利与安全提醒，不改变任何硬件验证结论，也不代表 M1.3 已全部验收。
- 下一步（按优先级）：
  1. 在清场、架空车轮或受控低速条件下实车验证 `start_teleop.sh` 的启动、按键方向、停车和 `Ctrl+C` 退出；
  2. 保存工作后人工验证 `stop_ubuntu.bat` 的交互确认及强制终止对 WSL 进程的影响；
  3. 继续既有主线：P3 加载已保存地图启动 Nav2，并保留 M1.6 重载/质量与 M1.8 量化安全待办。

## 需要同步更新

- [x] 教程入口、项目状态、每日 runbook、环境记录、重建与排障说明
- [x] [实验记录索引](README.md)
- [x] [ROADMAP.md](<../../ROADMAP.md>) 的里程碑结论不变；仅保留本次补脚本的历史说明
