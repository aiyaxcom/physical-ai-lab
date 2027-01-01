# 环境与重建记录

> 记录截至 2027-01-01 晚间并补充深夜日常脚本，已确认的环境事实和关键踩坑。用于重建、迁移和换独立主机时少走弯路。最新实机增量是调低 slam_toolbox 触发阈值后地图随小车移动更新，完成一圈建图与回到起点附近的闭环，保存 `maps/leap_lab_v1.{pgm,yaml}` 与 `config/leap_slam.rviz`；RViz2 封装 `start_rviz2.sh` 已实机正常显示 RobotModel，`package://` mesh 报错消失。Nav2 仍待启动验证，地图质量量化、重启重载与长期资源仍未验收。
>
> 2027-01-01 深夜新增 `scripts/start_teleop.sh`（重新加载并校验环境后前台启动低速键盘遥控，默认 `speed=0.15 m/s`、`turn=0.5 rad/s`，尚未实车验证）和 `scripts/stop_ubuntu.bat`（Windows 确认后仅对指定发行版执行 `wsl --terminate`，未真实终止运行中的 Ubuntu）。**关闭 WSL 不是正常关机、停车或急停，不会先发零速度或保存工作**；先按安全收尾流程处理，异常先物理断电。详见[键盘遥控与关闭 Ubuntu 脚本记录](<../journal/2027-01-01-teleop-wrapper-and-stop-ubuntu.md>)。
>
> 2027-01-01 更深夜：`scripts/start_leap_stack.sh` 更名为 `scripts/start_leap_mapping.sh`，两封装同名 tmux 会话**默认结束重建、`--no-replace` 拒绝覆盖并保留旧会话**，预检在会话处理之前；新增 `scripts/start_leap_nav2.sh` 预热 Agent/bringup/Nav2 三窗口（默认地图 `maps/leap_lab_v1.yaml`）。仅通过 WSL 静态核对与 14 组隔离行为回归，**未启动真实栈或实车验证 Nav2**，详见[启动封装记录](<../journal/2027-01-01-mapping-nav2-launchers.md>)。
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
| Ubuntu 收尾入口 | `scripts/stop_ubuntu.bat`（默认 `Ubuntu-24.04`；确认后仅 `wsl --terminate` 指定发行版，也可传发行版名、`-y/--yes` 或环境变量 `UBUNTU_WSL_DISTRO`）。47 项 Windows 隔离模拟及真实 WSL 不存在发行版错误路径通过，未真实终止运行中的 Ubuntu；仅在所有工作安全收尾后使用，不是停车或急停 |
| Ubuntu | 24.04.3 LTS（noble） |
| WSL 用户 | 本地创建，不写入仓库 |
| ROS 2 | Jazzy |
| micro-ROS 工作空间 | `~/microros_ws` |
| 机器人工作空间 | `~/leap_ros_ws`（2026-12-26 拉取并构建 `leap_interfaces`、`chuyun_description`；2026-12-29 增量构建 `chuyun_bringup` 及其依赖 `chuyun_joy`、`chuyun_joy_teleop` 等；2027-01-01 增量构建 `chuyun_navigation2`，晚间调整 `mapper_params_online_async_1hz.yaml` 后重新 `colcon build --packages-select chuyun_navigation2`。当前部署副本的建图 launch 已移除/注释 `/root/slam_ws` 检查；源码准确位置、上游 commit、完整 diff 与原始构建日志未归档） |
| micro-ROS Agent | 日常用 `scripts/start_agent.sh`（模拟验证）；手动为源码编译后的 `ros2 run micro_ros_agent ...` |
| 串口转发 | 日常用 `scripts/attach_leap_usb.bat`；手动为 usbipd-win → `/dev/ttyUSB0`，921600 baud |
| 状态与电池 | `scripts/check_leap_status.sh`（只读）；电池默认 `/battery_state`，实车数据待确认 |
| 快捷点动 | `scripts/move.sh`；2026-12-26 实车验证前进、后退、左转、右转、停车基本动作；定量指标待补 |
| 低速键盘遥控 | `scripts/start_teleop.sh`：重新 source ROS 2 Jazzy 与所选工作空间，校验包和可执行文件后前台运行已安装的 `teleop_twist_keyboard`；默认 `speed=0.15 m/s`、`turn=0.5 rad/s`，`--speed`/`--turn` 范围分别为 `(0,0.5]`/`(0,1.0]`，支持 `--ws`、`LEAP_ROS_WS`、`TELEOP_SPEED`、`TELEOP_TURN` 及 `--` 透传。WSL 语法、帮助、真实 WSL 包可见性与 69 项隔离模拟通过，**尚未实车验证**；只负责启动遥控节点，不发初始零速度、不清理其他 publisher，持续按键会持续移动 |
| 机器人描述与 RViz2 | `chuyun_bringup` 内含 `display.launch.py`；RViz2 RobotModel 状态正常。同开 TF 时模型一度成“管子”，取消 TF 恢复；根因未定论。曾因启动环境未完整 source 导致 `package://chuyun_description/...` mesh 解析失败；改用 `bash scripts/start_rviz2.sh` 重新加载两层环境并校验包来源后，2027-01-01 晚间实机 RobotModel 正常显示。建图中 RViz2 可见 `/map`、`/scan`、RobotModel，配置已保存为 `config/leap_slam.rviz`，详见[每日 runbook 第 9.4 节](<../runbooks/leap-ros2-daily.md>)与[晚间记录](<../journal/2027-01-01-slam-map-save-and-rviz.md>) |
| 预置 EKF / 动态 TF | `chuyun_bringup` 的 `ekf_filter_node`（`robot_localization`）融合轮式里程计 + IMU，发布 `odom → base_footprint` 约 29 Hz；完整 TF 已 `view_frames` 验证，不再需要自写节点 |
| 里程计 | `/odom` 的 `echo --once` 有 pose/twist，`frame_id: odom`、`child_frame_id: base_link`；持续频率、原始漂移与 EKF 对比未归档 |
| 激光雷达 | `/scan` 存在、约 10 Hz；`echo --once` 见 `laser_frame`、`angle_min: 0.0`、`angle_max: ~6.2657`、`angle_increment: ~0.01745`、`range_min: ~0.02`、`range_max: 12.0`。`obstacle_stop.py` 已用其前向 ±30° 实车触发后退并确认雷达前向对齐；型号、外参、映射误差与长期稳定性未归档 |
| 最小避障闭环 | `experiments/01-leap-ros2/obstacle_stop.py`（commit `eb62f9e`）：`BEST_EFFORT` 订阅 `/scan`，正前方 ±30°、30 cm 内以 `-0.10 m/s` 后退并刷新 0.5 秒窗口，障碍移开后发零。实车基本验证后退方向、停止与雷达前向对齐；硬编码、仅前向/无后向保护、无独立扫描 watchdog，量化/重复与完整 M1.8 验收未完成 |
| SLAM 建图与地图 | 2027-01-01 构建 `chuyun_navigation2`，处理建图 launch 的 `/root/slam_ws/install/slam_toolbox` 硬编码后，先观察到 `/slam_toolbox`、`/map`、`/map_metadata` 与 `map → odom`。晚间确认慢速时触发阈值过高：调整 `minimum_time_interval`→0.2、`transform_timeout`→0.5、`minimum_travel_distance`→0.2、`minimum_travel_heading`→0.2、`map_update_interval`→0.5 后重建 `chuyun_navigation2`；移动时 `map → odom` 更新、地图随车扩展，低速走完一圈并回起点附近做 loop closure，保存 `maps/leap_lab_v1.pgm`（23,451 字节）与 `maps/leap_lab_v1.yaml`（配置 `resolution: 0.050`、`mode: trinary`）。可随移动更新的地图已产出；面积/精度/覆盖等量化、重启重载与长期资源未验收 |
| 一键 SLAM 建图栈 | `scripts/start_leap_mapping.sh`（由旧 `start_leap_stack.sh` 更名；WSL tmux，默认三个窗口 `agent`、`bringup`、`mapping`，可用 `--dev`/`--baud`/`--session`/`--no-replace`/`--replace`/`--print`）；本机 `tmux 3.4`。预检先于会话处理；同名会话**默认结束重建**，`--no-replace` 拒绝覆盖并保留旧会话（`--replace` 是显式兼容选项）。经 WSL 语法/帮助/打印核对与 14 组隔离行为回归，尚未整套实机启动；不等健康就绪、不发零速度，仅管理同名会话 |
| 一键 Nav2 预热栈 | `scripts/start_leap_nav2.sh`（WSL tmux，三窗口 `agent`、`bringup`、`nav2`；默认地图 `~/physical-ai-lab/maps/leap_lab_v1.yaml`，位置参数/`--map`/`LEAP_MAP_YAML` 可覆盖；默认会话 `leap`，预检和同名会话策略同建图脚本）。经 WSL 语法/帮助/打印核对与 14 组隔离行为回归，**未启动真实 Nav2、未加载真实地图做导航验证**；`map:=` 传参依据交接草案，真实 launch 参数/lifecycle 未核对。只预热三窗口，不启动 RViz2、不发零速度 |
| RViz2 快捷启动 | `scripts/start_rviz2.sh`：每次重新 source ROS 2 Jazzy 与 `~/leap_ros_ws/install/setup.bash`，校验 `ROS_DISTRO=jazzy`、`rviz2` 可执行、`ros2 pkg prefix rviz2` 与 `chuyun_description` 包来源后前台 `exec rviz2`；`AMENT_PREFIX_PATH` 仅打印诊断（2027-01-01 修复将其与裸 `install` 精确匹配的误报）；支持 `--ws`、`LEAP_ROS_WS`、`--help`、`--` 与参数透传。已通过真实 WSL 只读预检（到 `exec` 前）及隔离模拟 77 项回归断言；**晚间已实机通过它打开真实 GUI，RobotModel 正常显示且 mesh 报错消失**。只启动显示层，不启动/清理其他节点、不发速度 |
| IMU 与传感标定 | URDF 有 `imu_link` 等 frame，预置 EKF 配置以 IMU 为输入。2027-01-01 晚间交接报告 `/imu` 约 27–28 Hz、EKF `frequency: 30.0`，`/odom` 约 23–25 Hz；仍缺原始数据/日志与独立验证，型号接口、安装轴向与外参及至少 5 分钟稳定性未归档 |

## Windows / WSL2

已验证要点：

- 使用 WSL2。
- `VirtualMachinePlatform` 和 `Microsoft-Windows-Subsystem-Linux` 两个 Windows 功能都必须启用。
- `hypervisorlaunchtype` 必须为 `Auto`。
- `vmcompute` 服务缺失会导致 WSL 启动报 `HCS_E_SERVICE_NOT_AVAILABLE`。
- 修改 Windows 功能后需要重启 Windows。
- 日常用 `scripts/start_ubuntu.bat` 启动 `Ubuntu-24.04` 并直接进入仓库根目录；已在本机 WSL 实测，可用发行版名称参数或 `UBUNTU_WSL_DISTRO` 覆盖默认值。它只打开终端，不映射 USB、不启动 Agent。手动等价入口：`wsl -d Ubuntu-24.04 --cd <仓库目录>`。
- 测试结束、确认小车已停稳或断电并保存工作后，可在 Windows 仓库根目录运行 `scripts\stop_ubuntu.bat` 结束指定发行版；默认 `Ubuntu-24.04`，交互输入 `y` 才继续，确认已保存可传 `-y`/`--yes`。它只调用 `wsl --terminate <发行版>`，不是 `wsl --shutdown`，会**强制结束该发行版内全部终端、节点和进程**，不保证保存工作、发零速度或停车。**它不是急停**：异常运动先物理断电，正常收尾也先停车、结束速度源再考虑关闭 WSL。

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

## 机器人工作空间、TF 与感知（`~/leap_ros_ws`）

2026-12-26 首次验证、2026-12-29 更新，2027-01-01 再增导航包、SLAM 最小链路及晚间建图/存图/RViz2 实机结果；同日深夜另补低速键盘遥控封装与关闭 WSL 入口（不等于感知或导航验收）：

- 独立于本仓库和 `~/microros_ws` 的机器人工作空间位于 `~/leap_ros_ws`，来源 `https://github.com/czu963889306-dev/leap_ros_ws.git`；上游 commit、原始构建日志和警告未记录/归档。当前宿主仍为 Windows + WSL2 + Ubuntu 24.04 + ROS 2 Jazzy，未迁移独立 Linux。
- 2026-12-26 先 `source /opt/ros/jazzy/setup.bash`，构建 `leap_interfaces` 并 source 覆盖层，再构建依赖它的 `chuyun_description` 并重新 source；两包可发现。单独启动 `ros2 launch chuyun_description display.launch.py` 时 RobotModel 正常、`view_frames` 可见 `base_footprint → base_link → 各轮/传感器/底盘 link`，但当时根是 `base_footprint`。早期完整 Nav2 因此报 `Timed out waiting for transform from base_link to odom`、`Invalid frame ID "odom" ... frame does not exist`。
- 2026-12-29 在同一工作空间增量构建：`colcon build --packages-up-to chuyun_bringup`，一次包含 `chuyun_bringup` 和依赖 `chuyun_joy`、`chuyun_joy_teleop` 等，加载 `install/setup.bash` 后 `ros2 pkg list | grep -E "leap_interfaces|chuyun_description|chuyun_bringup|chuyun_joy"` 检查通过。只验证该构建路径，不是干净重建全部包。
- 运行 `ros2 launch chuyun_bringup chuyun_bringup.launch.py` 启动 bringup：launch 包含 `display.launch.py`（URDF/`robot_state_publisher`）、`ekf_input_adapter`、`ekf_filter_node`（`robot_localization`）、`gamepad_node`、`joy_teleop_node`。无手柄时手柄节点会重连，不影响核心 TF。它是当前底盘 + 状态估计 + TF 核心，导航/建图/可视化时应常开；不要再重复启动描述/EKF/TF，也不需要自写动态 TF 节点。
- 完整 TF 已由 `ros2 run tf2_tools view_frames` 看到：`odom → base_footprint`（约 29 Hz，预置 EKF 发布的动态边）→ `base_link` → `left_wheel_link`、`right_wheel_link`、`laser_frame`、`imu_link`、`camera_link`、`ultrasonic_link`、`battery_link`、`chassis_link`、`controller_link`、`drive_wheels_link`、`caster_link`、`tt_motor_link`。原始图文件、各边独立频率和抖动数据未归档。早期 `odom` 阻塞由此解除，但修复后未正式复跑完整 Nav2，没有导航验收通过记录。
- RViz2 早期以 `odom` 为 Fixed Frame，RobotModel Status 正常；添加 TF 后一度显示为“管子”，取消 TF 后恢复。交接推测是 WSL2 软件渲染下 TF 与 RobotModel 同时渲染的负载/资源竞争，根因未确认，不影响已通过 `view_frames` 确认的 TF。TF 仅在需要时勾选，Frame Rate 10–15，关掉不必要显示，验证完关闭 RViz2，需要时再开，以减轻发热。之后启动环境不完整曾导致 `package://chuyun_description/...` mesh 加载失败，确认 STL 位于 `install/chuyun_description/share/chuyun_description/meshes/leap_ros/`；改用 `bash scripts/start_rviz2.sh` 重新加载环境后，2027-01-01 晚间实机 RobotModel 正常显示。建图时可用 `bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz` 加载保存的显示配置；它只做显示层启动，不替代 bringup/SLAM 或安全停车。
- `/odom` 的 `ros2 topic echo /odom --once` 确认有 pose/twist，消息头 `frame_id: odom`、`child_frame_id: base_link`。`/scan` 存在、交接报告约 10 Hz 稳定且数据正常；一次 echo 取值 `frame_id: laser_frame`、`angle_min: 0.0`、`angle_max: ~6.2657`、`angle_increment: ~0.01745`、`range_min: ~0.02`、`range_max: 12.0`。2027-01-01 晚间进展报告建图期间 `/odom` 约 23–25 Hz、`/imu` 约 27–28 Hz、`/scan` 约 10 Hz（`BEST_EFFORT`，与 slam_toolbox 订阅兼容）、EKF `frequency: 30.0`，`/scan` 时间戳与系统对齐、无持续大偏差，TF 链 `odom → base_footprint → base_link → laser_frame` 完整。这些是交接报告值，原始读数、长时间记录与异常样本仍未归档；独立 `/imu` 原始数据/轴向/外参尚未验收，雷达角度映射误差与安装外参仍未标定或归档。后续实车 `obstacle_stop.py` 确认了雷达前向角度与车体动作方向对齐。
- **最小闭环的最新实车结果**：同一日期后续交接确认，`experiments/01-leap-ros2/obstacle_stop.py` 使用 `/scan` 正前方 ±30°、30 cm 触发区控制 `/cmd_vel`：确实后退、方向正确、障碍移开后停止。代码硬编码 `stop_distance=0.30`、`front_angle=30°`、`back_speed=-0.10 m/s`、`back_duration=0.5s`，每 0.1 秒发布并在障碍持续时刷新窗口；不包含前进、转向或规划，后退时不检测车后，无独立扫描丢失 watchdog，`Ctrl+C` 后仅尽力发一次零速度。基本响应已验证，不等同于 M1.8 的量化/重复性/失败模式全部过关。
- **2027-01-01 SLAM 最小链路**：在 `~/leap_ros_ws` 执行 `colcon build --packages-select chuyun_navigation2` 并重新 `source install/setup.bash` 后包可启动。直接启动建图曾报 `RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash`，原因是 launch 检查 `os.path.realpath(get_package_prefix('slam_toolbox'))` 是否等于硬编码 `/root/slam_ws/install/slam_toolbox`；交接删/注释检查解决。修改可落在 `install/chuyun_navigation2/share/chuyun_navigation2/launch/slam_toolbox_mapping.launch.py`（重新构建可能覆盖）或源码后重建；源码位置、上游是否修复与 diff 未归档。手动 `ros2 launch chuyun_navigation2 slam_toolbox_mapping.launch.py` 后，节点列表见 `/slam_toolbox`，话题见 `/map`、`/map_metadata`、`/odom`、`/odom/ekf_input`、`/odometry/filtered`、`/scan`、`/slam_toolbox/scan_visualization`，`tf2_echo map odom` 观察到 `map → odom`；最小链路 `/scan` + `/odom` + TF → `slam_toolbox` → `/map` + `map → odom` 成立。RViz2 中用 Fixed Frame `map`、Map QoS `Transient Local`、LaserScan `Best Effort`；晚间 RViz2 已可见 `/map`、`/scan`、RobotModel。
- **2027-01-01 晚间：地图随移动更新、一圈建图与保存**：最初 `/map` 约 1 Hz 发布、`map → odom` 已存在，但小车移动后 `map → odom` 长期冻结、地图不扩展，mapping 日志出现 `Message Filter dropping message: frame 'laser_frame' ... queue is full`。排查 QoS/TF/EKF/时间戳后确认触发阈值对慢速人工建图过高：调前 `minimum_time_interval: 0.5`、`transform_timeout: 0.2`、`minimum_travel_distance: 0.5`、`minimum_travel_heading: 0.5`、`map_update_interval: 1.0`。在源码 `chuyun_navigation2/config/mapper_params_online_async_1hz.yaml` 调为 `0.2`、`0.5`、`0.2`、`0.2`、`0.5`，执行 `colcon build --packages-select chuyun_navigation2` 并重新 source、重启 SLAM。之后移动时 `map → odom` 变化、RViz2 地图随车更新/扩展；当时用 `ros2 run teleop_twist_keyboard teleop_twist_keyboard --ros-args -p speed:=0.15 -p turn:=0.5` 手动入口走完一圈并回到起点附近做 loop closure。交接提到的 `start_teleop.sh` 当时在仓库与 WSL 均不存在，2027-01-01 深夜才补为封装（默认 `speed=0.15 m/s`、`turn=0.5 rad/s`，支持覆盖与透传）；该封装仅做静态/隔离模拟验证，尚未用于实车走图，不能把未来入口写成既有建图证据。地图保存为 `maps/leap_lab_v1.pgm` 与 `maps/leap_lab_v1.yaml`（读到的 YAML：`image: leap_lab_v1.pgm`、`mode: trinary`、`resolution: 0.050`、`origin: [-0.894, -1.225, 0]`、`negate: 0`、`occupied_thresh: 0.65`、`free_thresh: 0.196`）；RViz2 配置保存为 `config/leap_slam.rviz`（8,932 字节）。返回值只是交接报告与静态文件核对，没有原始 rosbag、调参前后轨迹/精度对比、地图面积/误差等量化数据或保存后重载记录。
- **仍未验收**：传感器型号/接口/供电/安装方向与外参、原始轮式里程计与预置 EKF 的收益对比、原始与融合数据的持续稳定性、最小闭环节点的配置化与量化/重复/故障边界、地图质量量化/长期运行/保存后重载，以及**尚未启动的完整 Nav2 导航**。`echo --once`、数据存在、TF 连通、EKF 运行、`/map` 发布、地图随移动扩展并保存、一次闭环物理反馈分别只是不同层次的证据；本次已确认建图与存图，不再把它写成仅最小链路或地图未保存。

已验证的构建/查看命令、当前状态与边界见[每日 runbook 第 9、10、11 节](<../runbooks/leap-ros2-daily.md>)，日常封装新增见[键盘遥控与关闭 Ubuntu 脚本记录](<../journal/2027-01-01-teleop-wrapper-and-stop-ubuntu.md>)，实机经过见 [SLAM 建图与地图保存记录](<../journal/2027-01-01-slam-map-save-and-rviz.md>)、[SLAM 最小链路记录](<../journal/2027-01-01-slam-mapping-link.md>)、[bringup 与感知记录](<../journal/2026-12-29-bringup-tf-odom-scan.md>)、[最小避障闭环记录](<../journal/2026-12-29-obstacle-stop-minimal-loop.md>)与 [2026-12-26 记录](<../journal/2026-12-26-first-motion-and-static-tf.md>)。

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
- ROS 工作空间与文档仓库分离：文档在本仓库，Agent 在 `~/microros_ws`，机器人 bringup、描述与状态估计在 `~/leap_ros_ws`。
- **完整 TF、传感器数据、SLAM 建图存图与导航验收要分开**：上游 `chuyun_bringup` 的预置 EKF 已用轮式里程计 + IMU 发布 `odom → base_footprint`，完整链为 `odom → base_footprint → base_link → 各部件 link`。不要再自写或重复启动 TF 发布者。`slam_toolbox` 已能在小车移动时更新地图并完成一圈建图/存图，但地图质量量化、重启重载、Nav2、完整避障或定位精度尚未验收。
- 复用预置 EKF 不等于完成 M1.5：参数/输入输出、原始里程计表现、传感器安装轴向外参、融合收益与稳定性仍需证据；雷达 `/scan` 有数据、`obstacle_stop.py` 有基本后退/停止反馈，也不等于完整安全验收或完整避障。M1.8 的量化、重复性与失败边界仍需补齐。SLAM 已完成基本建图并保存地图与 RViz2 配置，下一步进入 P3：用已保存地图启动 Nav2 并在 RViz2 发 `2D Goal Pose`；同时保留 M1.6 质量/重载与 M1.8 安全测试待办，两个验收不能互相替代。
- 建图 launch 的本机硬编码补丁是部署临时处理：若重构建或换环境，先核对是否仍生效；重装或迁移不能假设上游已修复。`start_leap_mapping.sh` 与 `start_leap_nav2.sh` 只管理指定同名 tmux 会话，新版仅通过静态核对与隔离行为回归，且同名会话默认重建；不要用它们替代清场、健康检查、发零速度或物理急停。`start_rviz2.sh` 只在重新加载并校验的环境前台启动 RViz2，已实机通过它正常显示 RobotModel；它不启动 Agent/bringup/SLAM、不清理其他节点、不发速度，参数透传与关闭流程的专项验收记录仍有限。`start_teleop.sh` 仅前台启动低速遥控节点，启动后即成为 `/cmd_vel` 速度源；必须清场、确认单一可信发布源并保留物理断电条件，先停稳再退出。`stop_ubuntu.bat` 仅强制结束指定 WSL 发行版，不是正常关机、停车或急停，不保证已保存工作或小车停车。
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
- [x] 恢复 `~/leap_ros_ws`：2026-12-26 两包构建、模型/静态树；2026-12-29 `colcon build --packages-up-to chuyun_bringup`、启动 bringup、`/odom` 与 `/scan` 首次数据、完整 TF 约 29 Hz 的 `odom → base_footprint` 已实机确认（原始日志/commit 归档除外）
- [x] 2026-12-29 最小避障基本响应：`obstacle_stop.py` 已实车确认前方 ±30°、30 cm 内触发 `-0.10 m/s` 后退、障碍移开后停止、雷达前向对齐
- [x] 2027-01-01 SLAM 最小链路：构建 `chuyun_navigation2`、处理建图 launch 硬编码后，观察到 `/slam_toolbox`、`/map`、`/map_metadata` 与 `map → odom`（当时证据；后续晚间地图更新见下一条）
- [x] 2027-01-01 晚间建图与保存：调低 slam_toolbox 触发阈值并重建后，低速遥控走一圈、回到起点附近做 loop closure，地图随车移动更新并扩展；保存 `maps/leap_lab_v1.pgm`、`maps/leap_lab_v1.yaml` 与 `config/leap_slam.rviz`。仍未做面积/精度等量化、保存后重启重载或完整 Nav2
- [x] 2027-01-01 RViz2 启动封装：新增 `scripts/start_rviz2.sh`，修复 `AMENT_PREFIX_PATH` 精确匹配误报后，通过语法/可执行/帮助、真实 WSL 只读预检（到 `exec` 前）与隔离模拟 77 项回归断言；晚间实机通过它正常显示 RobotModel，`package://` mesh 报错消失
- [x] 2027-01-01 深夜日常封装：新增 `scripts/start_teleop.sh`（WSL 语法/可执行、帮助、真实 WSL 包可见性、69 项隔离模拟）与 `scripts/stop_ubuntu.bat`（47 项 Windows 隔离模拟、真实 WSL 不存在发行版错误路径）；仅非实车验证，不改变导航/安全验收
- [ ] 实车走查 `start_teleop.sh` 的低速方向、停车、持续按键与 `Ctrl+C`；保存工作后人工验证 `stop_ubuntu.bat` 的确认与 `wsl --terminate` 影响，不能以关闭 WSL 代替停车或急停
- [ ] 继续验收：核对传感器接口/安装外参，补原始 `/imu`、持续稳定性与原始/预置 EKF 对比；为最小后退/停止节点补配置化、带时间戳的重复测试、延迟/实际刹停距离/误漏触发/失败模式；评估已保存地图质量并做保存后重载，同时按当前唯一主线先启动 Nav2（P3）做低速导航验证；另在真实串口/车体条件下走查新版 `start_leap_mapping.sh` 与 `start_leap_nav2.sh` 的三窗口启动、退出与串口释放（包括默认重建、`--no-replace`、地图缺失/真实 Nav2 launch 参数），以及上面的新增遥控/关闭 WSL 脚本；尚不能标为全部通过

## 迁移到独立 Ubuntu 主机

迁移时预计只需要：

1. 安装 Ubuntu 24.04 和 ROS 2 Jazzy。
2. 重新源码编译 micro-ROS Agent，恢复 `~/microros_ws`。
3. 用 USB 线直接连接小车，不再需要 usbipd。
4. 恢复文档仓库和 `~/leap_ros_ws`；先构建 `leap_interfaces`、再 `chuyun_description`，或按已验证路径用 `colcon build --packages-up-to chuyun_bringup` 构建 bringup 及依赖；需要建图/导航时再增量 `colcon build --packages-select chuyun_navigation2` 并加载覆盖层。启动 `chuyun_bringup.launch.py` 后用 `view_frames` 验证完整树，并核对建图 launch 是否仍有硬编码 `/root/slam_ws` 检查、mapper 参数是否为本机调整过的阈值。已保存的地图在 `maps/leap_lab_v1.*`，RViz2 配置在 `config/leap_slam.rviz`，可随文档仓库恢复。
5. 在新的 Linux/WSL 环境按本文补充的启动流程重新确认串口路径、USB 设备名、安装外参、传感器数据、TF 提供者和最小安全闭环，不直接照搬本机的 `/dev/ttyUSB0`、固定设备名或未验收的导航配置。

迁移后要重新记录：

- Agent 构建步骤和版本。
- `~/leap_ros_ws` 上游 commit、已验证的包清单及动态 TF 的实际提供者/启动方式。
- USB 设备名（不一定是 `/dev/ttyUSB0`）。
- 实时性和延迟测量。
- 如果涉及 GPU / 视觉，再记录驱动和 CUDA 环境。

## 尚未归档

- 激光雷达、IMU 的型号/接口/供电/驱动版本、安装方向和校准外参；`/imu` 独立数据、频率、量纲，以及 `/scan`、`/odom` 原始读数和至少 5 分钟连续稳定性记录（当前仅有首次接通与单次观察）。
- LeRobot / GPU 环境（尚未进入路径二）。
- 完整的环境版本清单 / 锁文件。
- `move.sh` 的实际时长、位移、响应、重复性与异常停车记录；尚未实车验收的日常脚本（USB 映射、Agent 启动、状态检查、bringup/一键栈/RViz2 的剩余分支，以及新增键盘遥控封装）的实车走查结论；`stop_ubuntu.bat` 的实机交互/终止影响走查，以及 `/battery_state` 的实车电量/电压数据。
- `~/leap_ros_ws` 上游 commit、原始构建日志/警告脱敏摘要、实际 `view_frames` 图与 TF 各边统计；RViz2 “管子”复现条件/性能/根因，LaserScan 显示、前向角度映射误差和完整外参标定，预置 EKF 参数/输入输出 topic 与融合对比。SLAM 已有地图更新、一圈走图与存图的交接报告及实际 map/config 文件：仍缺原始 rosbag/日志、调参前后定量对比、地图面积/精度/覆盖率/资源数据或实拍截图；保存后重载未完成，`chuyun_navigation2` 补丁源码位置/完整 diff 未归档，重构建后仍需核对。Nav2 尚未启动验证。`start_leap_mapping.sh` 新版与 `start_leap_nav2.sh` 仅通过静态核对与隔离回归，真实三窗口启动/退出/串口释放、地图参数和 Nav2 行为尚未实机走查。`start_rviz2.sh` 已实机正常显示 RobotModel 并解除 `package://` mesh 报错；详细的参数透传/关闭流程、真实屏幕截图与性能记录未归档，早期只读预检和 77 项模拟断言不替代这次 GUI 成功记录。
- `obstacle_stop.py` 的原始带时间戳日志、完整测试条件（障碍材质、速度档、是否架空/断电措施）、重复次数/成功率、检测→零速度时延、实际刹停/后退总位移、误漏触发、扫描丢失/无效与退出补零的故障演练均未归档；只有三条样例日志和基本方向/停止/前向对齐的交接结论。
