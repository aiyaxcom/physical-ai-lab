# 环境与重建记录

> 记录截至 2026-12-26 已确认的环境事实和关键踩坑。用于重建、迁移和换独立主机时少走弯路。
>
> 相关文档：[新电脑重建手册](rebuild-wsl2-ros2-jazzy.md) · [当前状态](<../../STATUS.md>) · [每日 runbook](<../runbooks/leap-ros2-daily.md>) · [故障排查](<../runbooks/leap-ros2-troubleshooting.md>)

## 当前环境快照

| 项目 | 记录 |
| --- | --- |
| 上位机形态 | Windows + WSL2；尚未迁移到独立 Linux 主机 |
| 小车 | 出云科技 LEAP ROS 2 标准版套件（不带图传） |
| WSL 发行版 | `Ubuntu-24.04` |
| Ubuntu 终端入口 | `scripts/start_ubuntu.bat`（默认 `Ubuntu-24.04`，本机 WSL 实测）；手动为 `wsl -d Ubuntu-24.04` |
| Ubuntu | 24.04.3 LTS（noble） |
| WSL 用户 | 本地创建，不写入仓库 |
| ROS 2 | Jazzy |
| micro-ROS 工作空间 | `~/microros_ws` |
| micro-ROS Agent | 日常用 `scripts/start_agent.sh`（模拟验证）；手动为源码编译后的 `ros2 run micro_ros_agent ...` |
| 串口转发 | 日常用 `scripts/attach_leap_usb.bat`；手动为 usbipd-win → `/dev/ttyUSB0`，921600 baud |
| 状态与电池 | `scripts/check_leap_status.sh`（只读）；电池默认 `/battery_state`，实车数据待确认 |
| 传感器 | 激光雷达、IMU 尚未接入 |

## Windows / WSL2

已验证要点：

- 使用 WSL2。
- `VirtualMachinePlatform` 和 `Microsoft-Windows-Subsystem-Linux` 两个 Windows 功能都必须启用。
- `hypervisorlaunchtype` 必须为 `Auto`。
- `vmcompute` 服务缺失会导致 WSL 启动报 `HCS_E_SERVICE_NOT_AVAILABLE`。
- 修改 Windows 功能后需要重启 Windows。
- 日常用 `scripts/start_ubuntu.bat` 启动 `Ubuntu-24.04` 并直接进入仓库根目录；已在本机 WSL 实测，可用发行版名称参数或 `UBUNTU_WSL_DISTRO` 覆盖默认值。它只打开终端，不映射 USB、不启动 Agent。手动等价入口：`wsl -d Ubuntu-24.04 --cd <仓库目录>`。

排查命令见[故障排查](<../runbooks/leap-ros2-troubleshooting.md>)。

## 离线导入 Ubuntu

当时成功使用的命令：

```powershell
wsl --install --from-file "<镜像目录>\ubuntu-24.04.wsl" --location "<安装目录>\Ubuntu2404" --name Ubuntu-24.04
```

要点：

- 使用离线镜像（路径按本机替换，不在仓库记录）。
- 发行版名称固定为 `Ubuntu-24.04`，后续命令依赖这个名字。
- 导入后在 Ubuntu 中创建自己的 Linux 用户；用户名不写入仓库。
- 这是已验证路径；如果镜像或 `wsl` 版本不同，先确认命令支持情况。

## ROS 2 Jazzy

已验证：

- 安装 ROS 2 Jazzy。
- talker/listener 能互通。
- `ros2 topic list` / `ros2 topic echo` 可用。
- 清华镜像地址为：

  ```text
  https://mirrors.tuna.tsinghua.edu.cn/ros2/ubuntu
  ```

  路径是 `/ros2/ubuntu`，不是 `/ros2/ros2/ubuntu`。

- rosdep 更新使用北外镜像完成；当时清华 rosdep 源返回 404。
- `rosdepc` 是 rosdep 的替代方案。

## micro-ROS Agent

已验证：

- Ubuntu 24.04 当时的官方源没有可直接安装的 `ros-jazzy-micro-ros-agent` 包。
- 通过源码编译 `micro_ros_setup`，工作空间位于 `~/microros_ws`。
- 日常启动优先用 `scripts/start_agent.sh`（自动识别串口、检查旧 Agent 并加载环境，已模拟验证但尚未实车走查）。等价的手动命令（见[每日 runbook](<../runbooks/leap-ros2-daily.md>)）：

  ```bash
  cd ~/microros_ws
  source /opt/ros/jazzy/setup.bash
  source install/local_setup.bash
  ros2 run micro_ros_agent micro_ros_agent serial --dev /dev/ttyUSB0 -b 921600
  ```

- Agent 已成功连接 ESP32，日志出现 `session established`、`participant created`。

完整的从零重建流程见[新电脑重建手册](rebuild-wsl2-ros2-jazzy.md)，包括 WSL2 虚拟化修复、Ubuntu 24.04 安装、ROS 2 Jazzy、usbipd-win、rosdep 超时处理和 micro-ROS Agent 源码编译命令。

## USB 转发

已验证要点：

- 使用 usbipd-win 将 ESP32 串口转发进 WSL。
- WSL 中设备路径为 `/dev/ttyUSB0`。
- 必须使用数据线，充电线不行。
- 日常运行 `scripts/attach_leap_usb.bat`，自动识别设备、需要时请求管理员 bind，并 attach 到默认 WSL；尚未实车走查。下面的手动命令用于理解流程或脚本失败时处理。
- 每次拔插 USB 或重启 WSL 后要重新 attach：

  ```powershell
  usbipd list
  usbipd attach --wsl --busid <BUSID>
  ```

- 如设备未共享，先执行一次 `usbipd bind --busid <BUSID>`。

## 关键约束

- 不在 `/mnt/c` 下编译 ROS 工作空间；在 Linux 主目录操作。
- ROS 工作空间与文档仓库分离：文档在本仓库，Agent 在 `~/microros_ws`。
- 小车异常运动先物理断电，再处理软件残留。
- 启动 Agent 后第一时间发零速度。
- 排查问题先分层：物理 → Windows USB → WSL 设备 → micro-ROS 会话 → ROS 2 Topic → 数据/TF → 控制时序。

## 重建检查清单

逐步命令和常见问题见[新电脑重建手册](rebuild-wsl2-ros2-jazzy.md)。

- [ ] 启用 `VirtualMachinePlatform` 与 `Microsoft-Windows-Subsystem-Linux`
- [ ] 设置 `hypervisorlaunchtype` 为 Auto
- [ ] 确认 `vmcompute` 服务存在并可启动
- [ ] 重启 Windows
- [ ] 离线导入 Ubuntu 24.04（如使用离线镜像）
- [ ] 安装并验证 ROS 2 Jazzy
- [ ] 配置可用的 ROS 2 和 rosdep 镜像
- [ ] 源码编译 micro-ROS Agent，记录完整步骤
- [ ] 安装 usbipd-win，绑定并 attach 小车串口
- [ ] 验证 `/dev/ttyUSB0` 与 Agent 连接
- [ ] 发零速度验证安全停车
- [ ] 验证 `scripts/start_ubuntu.bat` 能启动 Ubuntu 并进入仓库根目录（当前环境已实测）
- [ ] 验证 USB 映射、Agent 启动、状态检查、快捷点动四个机器人侧日常脚本和电池显示（尚未实车走查；`move.sh` 仅通过模拟发布验证）

## 迁移到独立 Ubuntu 主机

迁移时预计只需要：

1. 安装 Ubuntu 24.04 和 ROS 2 Jazzy。
2. 重新源码编译 micro-ROS Agent。
3. 用 USB 线直接连接小车，不再需要 usbipd。
4. 按本文补充的工作空间和启动流程恢复。

迁移后要重新记录：

- Agent 构建步骤和版本。
- USB 设备名（不一定是 `/dev/ttyUSB0`）。
- 实时性和延迟测量。
- 如果涉及 GPU / 视觉，再记录驱动和 CUDA 环境。

## 尚未归档

- 激光雷达、IMU 的驱动包、版本与启动方式（尚未接入）。
- LeRobot / GPU 环境（尚未进入路径二）。
- 完整的环境版本清单 / 锁文件。
- 四个机器人侧日常脚本（USB 映射、Agent 启动、状态检查、快捷点动）的实车走查结论，以及 `/battery_state` 的实车电量/电压数据。
