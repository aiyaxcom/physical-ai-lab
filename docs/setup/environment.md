# 环境与重建记录

> 记录截至 2026-12-26 已确认的环境事实和关键踩坑。用于重建、迁移和换独立主机时少走弯路。
>
> 相关文档：[新电脑重建手册](rebuild-wsl2-ros2-jazzy.md) · [当前状态](<../../STATUS.md>) · [每日 runbook](<../runbooks/leap-ros2-daily.md>) · [故障排查](<../runbooks/leap-ros2-troubleshooting.md>)

## 当前环境快照

| 项目 | 记录 |
| --- | --- |
| 上位机形态 | Windows + WSL2；尚未迁移到独立 Linux 主机 |
| 当前主机 | Redmi Book 14，i5-12500H、16 GB 内存；独立主机未购买 |
| 小车 | 出云科技 LEAP ROS 2 标准版套件（不带图传） |
| WSL 发行版 | `Ubuntu-24.04` |
| Ubuntu 终端入口 | `scripts/start_ubuntu.bat`（默认 `Ubuntu-24.04`，本机 WSL 实测）；手动为 `wsl -d Ubuntu-24.04` |
| Ubuntu | 24.04.3 LTS（noble） |
| WSL 用户 | 本地创建，不写入仓库 |
| ROS 2 | Jazzy |
| micro-ROS 工作空间 | `~/microros_ws` |
| 机器人工作空间 | `~/leap_ros_ws`（2026-12-26 拉取；只编译 `leap_interfaces`、`chuyun_description`，其余包未验证） |
| micro-ROS Agent | 日常用 `scripts/start_agent.sh`（模拟验证）；手动为源码编译后的 `ros2 run micro_ros_agent ...` |
| 串口转发 | 日常用 `scripts/attach_leap_usb.bat`；手动为 usbipd-win → `/dev/ttyUSB0`，921600 baud |
| 状态与电池 | `scripts/check_leap_status.sh`（只读）；电池默认 `/battery_state`，实车数据待确认 |
| 快捷点动 | `scripts/move.sh`；2026-12-26 实车验证前进、后退、左转、右转、停车基本动作；定量指标待补 |
| 机器人描述与静态 TF | `chuyun_description` 的 RViz2 模型与 `view_frames` 已实机验证，TF 根为 `base_footprint` |
| 动态里程计 TF | 尚缺 `odom → base_footprint`；`/odom` 是否有数据、`chuyun_bringup` 是否已有发布节点待确认。完整 Nav2 暂不可用 |
| 传感器 | URDF 中已有 `laser_frame`、`imu_link` 等 frame，仅静态描述；激光雷达/IMU 驱动、数据与安装外参尚未验证 |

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

## 机器人描述与 TF（`~/leap_ros_ws`）

2026-12-26 的实机结果：

- 独立于本仓库和 `~/microros_ws` 的机器人工作空间位于 `~/leap_ros_ws`，从 `https://github.com/czu963889306-dev/leap_ros_ws.git` 拉取；上游 commit 未记录。
- 本次只编译 `leap_interfaces` 与 `chuyun_description`：先 `source /opt/ros/jazzy/setup.bash`，构建 `leap_interfaces` 并 source 覆盖层，再构建 `chuyun_description` 并重新 source；`ros2 pkg list` 可发现两包。`chuyun_description` 依赖 `leap_interfaces`，其他包未构建/验证。
- `ros2 launch chuyun_description display.launch.py` 后 RViz2 机器人模型正常显示；`ros2 run tf2_tools view_frames` 可见 `base_footprint → base_link → left_wheel_link / right_wheel_link / laser_frame / imu_link / camera_link / ultrasonic_link / battery_link / chassis_link / controller_link / drive_wheels_link / caster_link / tt_motor_link` 的坐标关系。这说明 `robot_state_publisher` 与 URDF 已工作。
- **缺的是动态里程计关系**：TF 根是 `base_footprint`，没有 `odom → base_footprint`（或 `odom → base_link`）。完整 Nav2 试跑时 `controller_server` 实测报 `Timed out waiting for transform from base_link to odom` 与 `Invalid frame ID "odom" ... frame does not exist`。
- `/odom` 是否有数据、`chuyun_bringup.launch.py` 是否已包含里程计/TF 发布节点、`/scan` 是否可用、`/imu` 数据是否发布都尚未确认。静态传感器 frame 不等于传感器已接入或已校准。

已验证的构建/查看命令、P0–P4 待办和边界见[每日 runbook 第 9 节](<../runbooks/leap-ros2-daily.md>)，实机经过见[本次实验记录](<../journal/2026-12-26-first-motion-and-static-tf.md>)。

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
- ROS 工作空间与文档仓库分离：文档在本仓库，Agent 在 `~/microros_ws`，机器人描述与后续里程计等开发在 `~/leap_ros_ws`。
- **静态 TF 不等于完整可导航 TF**：URDF / `robot_state_publisher` 提供 `base_footprint → base_link → 各 link`；还需要原始里程计提供 `odom → base_footprint` 动态关系。看到 RViz2 模型或 `view_frames` 非空不代表 Nav2 可运行。
- 补齐动态 TF 前先查 `/odom` 和上游 `chuyun_bringup` 是否已发布；若需要自己写节点，不能与已有发布者重复发布同一变换。原始 `/odom` 未确认前，不用 EKF 或 Nav2 复杂配置掩盖问题。
- 快捷点动已验证的只是基本动作与停车；软件补零不保证实际停车，仍按物理安全底线操作。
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
- [ ] 继续实车走查 USB 映射、Agent 启动、状态检查脚本和电池显示（仍为本地/模拟验证）；`move.sh` 的基本动作与停车已实车通过，补实际时长、位移、响应、重复性和异常停车记录
- [ ] 可选：恢复 `~/leap_ros_ws`，按顺序验证 `leap_interfaces`、`chuyun_description` 两包构建与 RViz2/静态 TF（2026-12-26 已实机通过两包构建、模型显示、`view_frames`）
- [ ] 动态 TF 尚未通过：确认 `/odom` 与 `chuyun_bringup`，补齐 `odom → base_footprint` 后，再用 `view_frames` 验证完整树；随后才确认 `/scan`、最小避障闭环与完整 Nav2

## 迁移到独立 Ubuntu 主机

迁移时预计只需要：

1. 安装 Ubuntu 24.04 和 ROS 2 Jazzy。
2. 重新源码编译 micro-ROS Agent，恢复 `~/microros_ws`。
3. 用 USB 线直接连接小车，不再需要 usbipd。
4. 恢复文档仓库和 `~/leap_ros_ws`；若需要机器人模型，先构建 `leap_interfaces` 再构建 `chuyun_description`，加载覆盖层后用 `display.launch.py` 与 `view_frames` 验证。
5. 按本文补充的启动流程恢复，重新确认串口路径与动态 TF 提供者，不直接照搬本机的 `/dev/ttyUSB0` 或未验证的 launch。

迁移后要重新记录：

- Agent 构建步骤和版本。
- `~/leap_ros_ws` 上游 commit、已验证的包清单及动态 TF 的实际提供者/启动方式。
- USB 设备名（不一定是 `/dev/ttyUSB0`）。
- 实时性和延迟测量。
- 如果涉及 GPU / 视觉，再记录驱动和 CUDA 环境。

## 尚未归档

- 激光雷达、IMU 的驱动包、版本与启动方式（尚未确认数据和接入）；仅有 URDF frame。
- LeRobot / GPU 环境（尚未进入路径二）。
- 完整的环境版本清单 / 锁文件。
- `move.sh` 的实际时长、位移、响应、重复性与异常停车记录；其余三个机器人侧日常脚本（USB 映射、Agent 启动、状态检查）的实车走查结论，以及 `/battery_state` 的实车电量/电压数据。
- `~/leap_ros_ws` 的原始构建日志摘要与上游 commit；`/odom` 实际数据/消息类型、动态 TF 的实车验证、`/scan` 与 `/imu` 数据；目前 P0 尚未执行归档。
