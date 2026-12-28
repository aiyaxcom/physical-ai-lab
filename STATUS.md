# 当前状态

> 最后更新：2026-12-29
> 当前焦点：**路径一 · M1.3 日常操作与安全基线（进行中）＋ M1.4 传感器接入（进行中）；TF 前置已打通；M1.8 最小避障闭环基本行为已实车验证**
> 下一步：为已实车验证的 `obstacle_stop.py` 补可配置参数、量化/重复证据与失败模式验证，补全传感器与预置 EKF 的证据，再正式验证 SLAM / Nav2
> 路线与过关标准：[ROADMAP.md](ROADMAP.md)

## 一分钟结论

路径一已经打通“WSL2 + ROS 2 Jazzy + micro-ROS Agent + ESP32 → `/cmd_vel` 驱动 → 零速度停车”的控制链路。小车电机、编码器、USB 串口和 micro-ROS 通信均正常。2026-12-26，`scripts/move.sh` 已在实车实际验证 `forward`、`backward`、`left`、`right`、`stop`：前进、后退、转向和停车均符合预期，快捷点动不再是仅模拟验证。

2026-12-26 拉取 `~/leap_ros_ws` 并先编译 `leap_interfaces`、`chuyun_description`；仅启动描述包时 RViz2 模型和静态模型树可见，但 TF 根为 `base_footprint`，早期 Nav2 试跑报 `Timed out waiting for transform from base_link to odom` 和 `Invalid frame ID "odom" ... frame does not exist`。**2026-12-29 已更新基线**：增量构建并启动 `chuyun_bringup` 及依赖后，预置 `ekf_filter_node`（融合轮式里程计与 IMU）发布 `odom → base_footprint`，`view_frames` 看到完整 TF，约 29 Hz。`/odom` 有 pose/twist 数据，`/scan` 存在且约 10 Hz、`frame_id: laser_frame`，RViz2 的 RobotModel/TF 已检查。早先 `odom` 缺失的阻塞已解除，但尚未正式跑通完整导航。

**2026-12-29 最小避障闭环更新**：实验节点 `experiments/01-leap-ros2/obstacle_stop.py` 已编写并实车基本验证。节点用 `BEST_EFFORT` 订阅 `/scan`，只看前方 ±30°；有有效读数且最近距离小于 30 cm 时，以 10 Hz 发布 `/cmd_vel`，以 `-0.10 m/s` 后退并不断刷新 0.5 秒窗口；障碍移开且窗口到期后发布零速度。交接实测确认小车后退、方向正确、障碍移开后停止、雷达前方角度对齐。这是“近场触发后退保护”的基本闭环，不是完整避障：参数硬编码、不看车后、无独立扫描丢失 watchdog，延迟、刹停距离、重复性、误/漏触发及退出补零的独立实车证据仍待补，因此 M1.8 尚未全部过关。

重复操作已经固化为六个脚本：Ubuntu 启动、USB 映射、Agent 启动、bringup 快捷启动、只读状态/电池检查，以及快捷点动。`start_ubuntu.bat` 已在本机 WSL 实测，`move.sh` 已完成实车动作验证，`start_leap_bringup.sh` 已通过本地语法、错误分支和模拟 `ros2` 调用验证（尚未用该封装实机启动）；`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍为本地/模拟验证，尚未完成整套实车冷启动走查，`move.sh` 的定量时长、位移、时延与异常中断表现也待记录。底层 `chuyun_bringup` 和手动 `ros2 launch` 已实机验证，见下文。

**当前不做**：不重复编写上游已提供的动态 TF/EKF；不把“TF 已通”或“最小闭环基本动作已通过”当成 M1.8 全部过关或导航验收；不跳过传感器与 EKF 证据直接堆 SLAM/Nav2；不提前买机械臂或独立主机；不同时调多个子系统。

## 当前焦点

- [x] 将学习计划整理为项目文档（README、路线图、状态、runbook、排障、环境记录）。
- [x] 将新电脑重建 WSL2 / Ubuntu 24.04 / ROS 2 Jazzy / micro-ROS Agent 的完整流程归档到[新电脑重建手册](docs/setup/rebuild-wsl2-ros2-jazzy.md)。
- [x] 把安全启动顺序写入每日 runbook：WSL → 清理旧会话 → 映射 USB → 确认串口 → Agent → 零速度 → 测试。
- [x] 把重复操作固化为 `scripts/` 下的 Ubuntu 启动、USB 映射、Agent 启动和只读状态/电池检查脚本；Ubuntu 启动脚本已在本机 WSL 实测，其余完成本地模拟验证。
- [x] 新增并实车验证快捷点动脚本 `scripts/move.sh`：不依赖 Nav2、TF 或雷达，用限时 `/cmd_vel` 发布验证小车响应，并在结束时尽力补发零速度；五种命令的动作方向和停车已实际通过。
- [x] 2026-12-26 拉取 `~/leap_ros_ws`，先编译 `leap_interfaces`，再编译 `chuyun_description`；当天只完成这两个包，并验证了 `chuyun_description display.launch.py`、RViz2 模型及 `base_footprint → base_link → 轮子/传感器/底盘等 link` 的模型树。
- [x] 2026-12-29 在同一工作空间执行 `colcon build --packages-up-to chuyun_bringup`，构建 `chuyun_bringup` 及依赖 `chuyun_joy`、`chuyun_joy_teleop`，交接的包可见性检查通过。
- [x] **P0**：确认 `/odom` 有 pose/twist 数据（`frame_id: odom`、`child_frame_id: base_link`）；`chuyun_bringup.launch.py` 包含 `ekf_input_adapter`、`ekf_filter_node`、`display.launch.py` 与手柄节点，预置 EKF 负责状态估计与动态 TF。
- [x] **P1–P2**：复用上游 bringup，不再自写 TF 节点。启动后 `view_frames` 看到 `odom → base_footprint → base_link → 各 link`，EKF 发布的 `odom → base_footprint` 约 29 Hz；`/odom` 数据已确认。
- [x] 确认 `/scan` 存在、交接报告约 10 Hz 且数据正常；`echo --once` 见 `laser_frame`、角度约 `0.0–6.2657`、增量约 `0.01745`、量程约 `0.02–12.0`。RViz2 中已检查 RobotModel/TF；没有据此声称已完成 LaserScan 可视化或正前方扇区标定。
- [x] **P3（基本闭环）**：新增 `experiments/01-leap-ros2/obstacle_stop.py`，把 `/scan` 前方 ±30°、30 cm 阈值接到 `/cmd_vel`：低速后退、障碍移开后停止。交接的实车结果确认动作方向正确、停止行为和雷达前向对齐；最新代码在远端 `eb62f9e`。
- [ ] **P3（M1.8 完整过关）**：补有记录的重复测试和量化指标（检测→发零延迟、实际刹停/后退距离、误/漏触发、成功率），核对阈值与刹停距离；将硬编码参数可配置，补前向外的安全边界、扫描新鲜度/丢失处理、日志限频及退出补零实测。测试时的软障碍材质、速度档、断电措施和完整原始日志本次未归档，不补写。
- [ ] **P4**：`odom` TF 阻塞已解除，但完整 Nav2 尚未正式复跑或完成点到点导航；先补齐 M1.8 的验收证据再正式验证。
- [ ] 按[每日 runbook](docs/runbooks/leap-ros2-daily.md)从冷启动走查剩余三个机器人侧脚本，确认 USB 转发、Agent 连接、电池数据并记录；补 `move.sh` 的实际时长、响应和停车表现。
- [ ] M1.4 收尾：补雷达/IMU 型号、接口、供电、安装方向与外参、`/imu` 独立数据及两传感器 5 分钟稳定验收；`/scan` 首次数据已确认。EKF/SLAM/Nav2 不能因预设 bringup 已启动而标为完成。
- [x] 新增 `scripts/start_leap_bringup.sh`：默认加载 ROS 2 Jazzy 与 `~/leap_ros_ws/install/setup.bash`，检查 `chuyun_bringup` 包可见后在前台 `exec ros2 launch chuyun_bringup chuyun_bringup.launch.py`；支持 `--ws`、`LEAP_ROS_WS`、`-h/--help`。已通过本地语法、错误分支与模拟 `ros2` 调用验证，尚未用该封装做真实 bringup 启动走查。

## 下一步（按优先级）

1. **最小闭环加固与 M1.8 过关证据（最高优先）**：基本响应已由 `obstacle_stop.py` 实车验证，接下来保持 bringup 运行，在安全条件下做带时间戳的重复测试并记录检测到零速度的延迟、实际刹停距离/后退总位移、误触发/漏触发、成功率和失败模式，不补写成已有数据。先用架空/低速、软质障碍和可立即断电的条件走查，不要用手或身体阻挡。再考虑把 30 cm 阈值、±30° 前向角、`-0.10 m/s`、0.5 秒窗口做成可配置参数，补 `/scan` 新鲜度检查/丢失告警、日志限频以及车后不可见的安全边界；目前没有这些能力或验证。
2. **补完传感器与 EKF 证据**：归档雷达/IMU 型号、接口、供电、安装、坐标轴与外参；独立确认 `/imu` 实际数据、`/odom` 原始表现以及两传感器至少 5 分钟的稳定性。预置 `ekf_filter_node` 已随 bringup 运行，但原始里程计与融合输出的对比、误差和异常场景仍属 M1.5，不能写成实验通过。
3. **正式验证 SLAM / Nav2**：补齐 M1.8 过关证据后，按先建图/保存加载地图、再点到点导航的顺序低速实跑，检查 TF、costmap、生命周期节点、失败与恢复行为。当前 `odom` TF 阻塞已解除且已有最小近场后退响应，但 SLAM 和完整导航都尚无正式验收记录；`controller_server` 之前的两条 `odom` 报错是历史现象，是否完全消失要由实际复跑证明。
4. **并行收尾 M1.3**：按 runbook 补齐剩余三个日常脚本的实车冷启动走查、电池数据以及 `move.sh` 的定量记录；RViz2 只在需要时开启验证，减轻 WSL2 渲染负载。新实验统一记入[实验记录模板](docs/templates/session-log.md)并补索引。

## 已完成

### 学习路线与硬件决策

- 学习路径与阶段划分已确定：LEAP ROS 2 小车 → SO-101 + LeRobot → XLeRobot + 视觉 + VLA。
- LEAP ROS 2 标准版套件（不带图传）已采购并完成上电验证。
- 放弃 700 元 A8 主机；独立主机配置方向为 i5-8400 / 8500T + 16 GB + 256/512 GB SSD，主机暂缓，先用现有 Windows + WSL2。

### 主机与 WSL2

- WSL2 虚拟化问题已修复；`VirtualMachinePlatform` 与 `Microsoft-Windows-Subsystem-Linux` 已启用，`hypervisorlaunchtype` 为 Auto；`vmcompute` 缺失导致的 `HCS_E_SERVICE_NOT_AVAILABLE` 已解决。
- Ubuntu 24.04.3 LTS（noble）通过离线镜像导入 WSL；Linux 用户名不写入仓库。

### ROS 2 与 micro-ROS

- ROS 2 Jazzy 已安装；talker/listener、`ros2 topic list/echo` 验证通过。
- 清华 ROS 2 源已修正为 `https://mirrors.tuna.tsinghua.edu.cn/ros2/ubuntu`（路径是 `/ros2/ubuntu`）。
- rosdep 使用北外镜像完成 update；清华 rosdep 源 404，`rosdepc` 可作为替代方案。
- micro-ROS Agent 已在 `~/microros_ws` 源码编译成功（Ubuntu 24.04 当前官方源没有可直接安装的 `ros-jazzy-micro-ros-agent` 包）。
- usbipd-win 已把 ESP32 串口转发进 WSL，`/dev/ttyUSB0` 可见。
- micro-ROS Agent 已成功连接 ESP32，日志出现 `session established`、`participant created`。

### 小车控制

- `/cmd_vel` 可驱动小车，零速度可停车。
- 已确认“一上电就走”是残留 `/cmd_vel` 速度导致，不是硬件随机动作。
- USB 识别问题通过更换**数据线**解决（板子亮灯不等于电脑识别）。

### 机器人 bringup、完整 TF 与感知链路

- 2026-12-26 拉取 `~/leap_ros_ws`，先编译 `leap_interfaces`、`chuyun_description`；只启动 `chuyun_description display.launch.py` 时 RViz2 模型和 `base_footprint → base_link → 各部件` 的模型树已可见，`robot_state_publisher` 与 URDF 工作。这是当时的阶段基线，不代表动态里程计 TF 已完成。
- 2026-12-29 在同一工作空间增量执行 `colcon build --packages-up-to chuyun_bringup`，构建 `chuyun_bringup` 及依赖 `chuyun_joy`、`chuyun_joy_teleop`；交接的 `ros2 pkg list` 检查通过。`leap_interfaces`、`chuyun_description` 的既有结果仍有效。上游 commit、构建耗时/警告、原始日志、所有其他包未归档或未逐一验证。
- `ros2 launch chuyun_bringup chuyun_bringup.launch.py` 已实机启动。launch 包含 `display.launch.py`（URDF / `robot_state_publisher`）、`ekf_input_adapter`（传感器协方差）、`ekf_filter_node`（`robot_localization`，融合轮式里程计 + IMU，发布 `odom → base_footprint`）、`gamepad_node` / `joy_teleop_node`；无手柄时会重连，不影响核心 TF。做导航、建图或可视化时保持它运行，不重复启动同一模型的发布者或自写 TF 节点。
- `ros2 run tf2_tools view_frames` 已看到完整树：`odom → base_footprint → base_link → left_wheel_link / right_wheel_link / laser_frame / imu_link / camera_link / ultrasonic_link / battery_link / chassis_link / controller_link / drive_wheels_link / caster_link / tt_motor_link`。`odom → base_footprint` 约 29 Hz，由预置 EKF 发布。原始图文件和全部边的独立频率/抖动数据未归档。
- `ros2 topic echo /odom --once` 有输出：`frame_id: odom`、`child_frame_id: base_link`，pose/twist 有数据。这是消息头字段；TF 中 `odom → base_link` 经 `base_footprint`。`/odom` 的具体发布节点和长期漂移/频率未归档。
- `/scan` 已确认存在，交接报告约 10 Hz 且数据正常；`echo --once` 得到 `frame_id: laser_frame`、`angle_min: 0.0`、`angle_max: ~6.2657`、`angle_increment: ~0.01745`、`range_min: ~0.02`、`range_max: 12.0`。原始数组、全量日志未归档，雷达具体型号/接口/供电、安装外参及正前方扇区映射的量化误差仍待确认；后续最小避障试验提供了前向角度对齐的行为证据。
- RViz2 设 Fixed Frame 为 `odom`，RobotModel 和 TF 已添加检查，RobotModel Status 正常。添加 TF 后模型一度变成“管子”，取消勾选 TF 后恢复；交接推测为 RViz2 刷新/资源竞争，根因未通过性能数据确认，不影响已确认的 TF 数据。建议仅在需要时开 TF、Frame Rate 10–15、关掉不必要显示项；验证完可关闭 RViz2，减少 WSL2 软件渲染负载与发热。
- 预置 EKF 已在运行，但 M1.5 的原始/融合对比、误差与异常场景没有做；SLAM 与完整 Nav2 也没有正式实际运行验收。最小“障碍触发停车/后退”节点已在下面单独记录，不能把它扩大成完整避障或导航已通过。

### 最小避障闭环（2026-12-29 实车基本验证）

- `experiments/01-leap-ros2/obstacle_stop.py` 已新增并由用户在 WSL 实车运行；Windows 工作区和远端 `main` 已同步到含该文件的提交 `eb62f9e`。它是仓库里的实验节点，运行方式是 `python3 experiments/01-leap-ros2/obstacle_stop.py`，不是 `scripts/` 下的第六个日常封装，也不是可 `ros2 run` 的已安装包。
- 节点机制：`rclpy` 节点用 `BEST_EFFORT` QoS 订阅 `/scan`（`LaserScan`）；遍历有限且在 `range_min`–`range_max` 内的读数，按 `angle_min + i * angle_increment` 筛出正前方 ±30°；若无有效前向读数则回调返回。最小值严格小于 30 cm 时打印 `Obstacle at … m, stopping/backing` WARN，把 `back_until` 设为当前时刻加 0.5 秒。100 ms 定时器始终发布 `/cmd_vel`（`Twist`）：窗口内 `linear.x = -0.10 m/s`，否则 `0.0`，`angular.z = 0`；障碍持续存在会不断刷新窗口，不是固定只后退一次。
- 实车观察：启动日志 `[INFO] obstacle_stop started`；样例有 `[WARN] Obstacle at 0.16 m, stopping/backing`、0.15 m、0.13 m 三行。交接确认小车确实在后退、方向正确、障碍移开后停止、雷达前方角度对齐。它把此前“`/scan` 仅有数据”推进成有方向与停止反馈的真实控制闭环。
- 退出与边界：`KeyboardInterrupt` 后 `finally` 尝试发布一次全零速度，再销毁节点；未提供独立实测退出补零、强杀、DDS 或断电场景的证据。控制器只监测前向 ±30°，后退时不看车后；不包含自主前进、转向或路径规划。阈值、角度、速度、窗口目前是硬编码常量。对无效前向读数直接返回，没有独立的扫描定时/丢失告警、迟滞或 watchdog。持续触发会不断续期：理论单窗口位移 `0.5 × 0.10 = 0.05 m` 只是单次触发的名义值，既不是总位移上限，也不是实测刹停距离。软件补零是尽力而为，异常先物理断电。
- 证据边界：交接仅有三条样例日志和上述行为结论；无时间戳、完整原始日志、视频、重复次数、成功率、检测/停车延迟、实际刹停距离、误/漏触发数据，也未说明障碍材质、是否架空、速度档或断电安排。日志中的距离不能当作连续轨迹或刹停指标。测试时应保证只有一个可信 `/cmd_vel` 发布源，避免与 `move.sh`、手柄遥操或旧 publisher 同时发送。
- 里程碑判断：**基本闭环已实车验证；不等同于 M1.8 全部过关。** 参数可配置、完整状态机、可重复测试记录、时延与刹停距离量化、阈值与风险关系、误/漏触发及失败模式清单仍待补。详细交接记录见[最小避障闭环实验记录](docs/journal/2026-12-29-obstacle-stop-minimal-loop.md)。

### 日常脚本与电池

- `scripts/start_ubuntu.bat`：从 Windows 启动 WSL 中的 Ubuntu 交互终端并进入仓库根目录；默认 `Ubuntu-24.04`，可用参数或 `UBUNTU_WSL_DISTRO` 指定已安装的发行版，支持 `--help`。启动前校验名称并确认发行版可进入仓库，退出时透传 WSL 会话的退出码。只打开终端，不映射 USB、不启动 Agent、不发送速度命令。
- `scripts/attach_leap_usb.bat`：自动识别 CH340 / CP210x / USB Serial 设备，校验 Connected 状态，需要时通过 UAC 执行 bind，唤醒默认 WSL 后 attach 并确认状态；支持显式传入 BUSID。
- `scripts/start_agent.sh`：识别唯一串口，检查/处理旧 Agent（`--replace`），加载 ROS 2 Jazzy 与 `~/microros_ws`，然后在前台启动 Agent；支持 `--dev`、`--baud`、`--ws`。不发送速度命令。
- `scripts/start_leap_bringup.sh`：在仓库根目录的 WSL 终端运行，默认加载 `/opt/ros/jazzy/setup.bash` 与 `$HOME/leap_ros_ws/install/setup.bash`，确认 `chuyun_bringup` 包可见后，用 `exec ros2 launch chuyun_bringup chuyun_bringup.launch.py` 在前台启动。支持 `--ws <目录>`（优先）与环境变量 `LEAP_ROS_WS` 覆盖默认工作空间、`-h/--help`；缺失 ROS/工作空间安装脚本、覆盖层加载失败、找不到 `ros2` 或 `chuyun_bringup` 时给出中文错误并非零退出。只检查安装、加载环境并启动 bringup，不映射 USB、不启动 Agent、自身不调用 `ros2 topic pub`，也不停止旧节点；bringup 内含手柄遥操节点，仍应先清场并确认没有旧 `/cmd_vel` 残留或重复发布者。
- `scripts/check_leap_status.sh`：只读显示串口、Agent、残留的 `/cmd_vel` 命令行发布进程、电池、`/odom` 速度、话题、节点和订阅；不启动/停止 Agent，也不发送零速度。电池默认读取 `/battery_state`（`sensor_msgs/msg/BatteryState`），可用 `--battery-topic` 覆盖。
- `scripts/move.sh`：用 `timeout` + `ros2 topic pub` 向 `/cmd_vel` 发布限时开环点动，支持 `forward` / `backward` / `left` / `right` / `stop`，不依赖 Nav2、TF 或雷达，也不检查 `/leap_ros` 是否在线；只要 micro-ROS Agent 和 `/leap_ros` 在跑即可使用。运动时长默认 0.5 秒、上限 5 秒；线速度默认 0.2 m/s、上限 0.5 m/s；角速度默认 1.0 rad/s、上限 2.0 rad/s；发布频率默认 10 Hz、范围 1–50 Hz。正常结束、发布异常或中断时尽力补发一次零速度，补零失败会报错并返回非零；不清理旧 publisher，也不能保证实际停车。**2026-12-26 实车基本验证通过**：前进、后退、左转、右转和停车均符合预期。
- 根据上游固件源码，电池话题为 `/battery_state`，`percentage` 是 0–1 比例；脚本会将 `percentage` 换算为百分比，并显示 `voltage`、`power_supply_status` 和 `power_supply_health`。实车是否持续发布、字段是否有效及刷新周期仍待确认。
- 验证范围：`start_ubuntu.bat` 已在本机通过 `cmd.exe` 实测启动 `Ubuntu-24.04`、进入仓库根目录、透传退出码，并验证帮助、名称校验和无效发行版提示；`attach_leap_usb.bat` 通过 8 个模拟 `usbipd` 场景和无设备真实路径；Agent 脚本通过语法、帮助和无设备检查；状态脚本通过模拟 `BatteryState` 与 `/odom` 数据验证。`move.sh` 已于 2026-12-26 在实车验证 `forward`、`backward`、`left`、`right`、`stop` 的动作方向和停车，并通过 `bash -n`、参数校验与模拟 `ros2` 故障注入（默认值与环境变量覆盖、安全上限、发布异常、SIGINT/SIGTERM 补零）；实际时长、位移、时延和长时间稳定性尚无定量记录，故障注入不等同于实车验证。`start_leap_bringup.sh` 通过 `bash -n`、帮助/未知与缺失参数、工作空间安装脚本缺失、覆盖层加载失败、找不到 `ros2` 或 `chuyun_bringup` 的失败分支，以及模拟 `ros2` 测试（默认 `~/leap_ros_ws`、`LEAP_ROS_WS`/`--ws` 覆盖、带空格路径、正确 launch 参数、退出码透传）；**尚未用该封装脚本实机启动 bringup**，手动 `ros2 launch` 的实机结果见上一节。`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍只有本地/模拟验证，尚未完成整套实车冷启动走查；Ubuntu 启动脚本尚未在资源管理器双击和真实交互窗口里人工走查。

## 当前环境快照

| 项目 | 当前信息 |
| --- | --- |
| 工作区 | 本仓库目录（不记录本机绝对路径） |
| 小车 | 出云科技 LEAP ROS 2 标准版套件（不带图传） |
| 上位机 | Redmi Book 14（i5-12500H、16 GB），Windows 11 + WSL2；独立主机未购买 |
| WSL 发行版 | `Ubuntu-24.04` |
| Ubuntu 终端入口 | `scripts/start_ubuntu.bat`（默认 `Ubuntu-24.04`；已在本机 WSL 实测） |
| Ubuntu | 24.04.3 LTS（noble） |
| WSL 用户 | 本地创建，不写入仓库 |
| ROS 2 | Jazzy |
| micro-ROS 工作空间 | `~/microros_ws` |
| 机器人工作空间 | `~/leap_ros_ws`（已拉取；已构建 `leap_interfaces`、`chuyun_description`、`chuyun_bringup` 及依赖 `chuyun_joy`、`chuyun_joy_teleop`） |
| Agent 启动方式 | `scripts/start_agent.sh`；手动回退到源码编译后的 `ros2 run micro_ros_agent ...` |
| bringup 快捷入口 | `scripts/start_leap_bringup.sh`（默认 `~/leap_ros_ws`，支持 `--ws`/`LEAP_ROS_WS`；本地错误分支与模拟验证，尚未用该封装实机启动） |
| USB 转发 | `scripts/attach_leap_usb.bat`（默认 WSL）；手动回退到 usbipd-win，进入 WSL 后为 `/dev/ttyUSB0` |
| 串口参数 | `/dev/ttyUSB0`，921600 baud |
| 电池 | 状态脚本默认读取 `/battery_state`（BatteryState）；实车数据待确认 |
| bringup、TF 与状态估计 | `chuyun_bringup` 已实机启动；预置 EKF 融合轮式里程计 + IMU，发布约 29 Hz 的 `odom → base_footprint`；`view_frames` 已见完整树，RViz2 RobotModel/TF 已验证 |
| `/odom` | `echo --once` 有 pose/twist，`frame_id: odom`、`child_frame_id: base_link`；具体发布节点、频率与漂移未量化 |
| 激光雷达 `/scan` | 存在并约 10 Hz，`frame_id: laser_frame`，角度约 `0.0–6.2657`、增量约 `0.01745`、量程约 `0.02–12.0`；节点按 ±30° 前向扇形触发，实车障碍试验确认雷达前方角度对齐；型号/接口/供电/外参、角度映射误差及 5 分钟稳定性待补 |
| IMU | 预置 EKF 配置以轮式里程计 + IMU 为输入；`/imu` 独立实际数据、频率、型号、安装方向/轴向尚未单独归档 |
| RViz2 | Fixed Frame `odom`，RobotModel 状态正常；同时添加 TF 时曾显示成“管子”，取消 TF 恢复；根因未确认，WSL2 软件渲染负载/发热仍需注意 |
| 最小避障实验节点 | `experiments/01-leap-ros2/obstacle_stop.py`：±30°、30 cm 内以 `-0.10 m/s` 后退并刷新 0.5 秒窗口，障碍移开后归零；实车确认后退、方向、停止与雷达前向对齐。硬编码、无后向保护/独立丢失 watchdog，量化与重复证据待补 |
| EKF 对比 / SLAM / Nav2 | 预置 EKF 已运行但未做对比实验；SLAM 与完整 Nav2 未正式验收。早期 `odom` TF 阻塞已解除 |

## 待确认的问题

- `/odom` 的具体发布节点、持续频率、原始里程计漂移，以及预置 EKF 的输入/输出 topic、参数与融合效果是什么？`echo --once` 已确认 pose/twist 与 frame 字段，但不能据此完成 M1.5 对比实验。
- `move.sh` 的实际持续时间、位移、响应时延、不同地面/电量下的表现，以及发布失败、被中断或补零失败时实车是否安全停车？基本动作和停车已验证，这些定量与故障边界仍待测。
- `attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 在实车冷启动时是否全部符合预期？重点确认非管理员用户的 UAC bind 路径、默认 WSL 转发、Agent 实际连接以及电池数据。`start_ubuntu.bat` 仍需补资源管理器双击和真实交互窗口人工走查。`start_leap_bringup.sh` 尚未用该封装实机启动，需走查其启动、`Ctrl+C` 退出和与手动命令的等价性。
- `/battery_state` 在实车上是否持续发布？`percentage` / `voltage` 是否有效？刷新周期和低电量表现如何？
- 激光雷达的具体型号、接口（USB / 串口 / 其他）、供电方式、安装外参是什么？`/scan` 已首次实测约 10 Hz、数据正常，`obstacle_stop.py` 已按 ±30° 前向扇形实车触发并确认方向对齐；原始数组、角度映射误差、至少 5 分钟的持续稳定性及 RViz2 LaserScan 显示效果仍待确认。
- `obstacle_stop.py` 在测试速度/地面/电量下的检测到发布零速度延迟、实际刹停距离、障碍移开后的停止延迟、后退总位移、重复成功率和误/漏触发率是多少？当前只有三条样例距离日志和定性行为结论，不能从硬编码时长/速度推算实测刹停距离。
- `obstacle_stop.py` 在 `/scan` 延迟、停止或只有无效读数，以及车后出现障碍时会怎样？代码没有独立扫描丢失告警/watchdog 或后向检测；中止、SIGKILL、DDS/供电失效时也只承诺尽力补零，需故障演练或改造后再评价安全边界。
- IMU 的具体型号、接口和 ROS 2 发布方式是什么？`/imu` 是否有持续有效数据，安装方向、坐标轴和量纲如何约定？预置 EKF 以 IMU 为输入不等于这些项目已验收。
- RViz2 同时显示 RobotModel 与 TF 时短暂变成“管子”，是否确由渲染刷新/资源竞争引起？目前只有观察与推测，需要时可设 Frame Rate 10–15、关掉不必要显示项，并记录是否可重复及其对 CPU/渲染负载的影响。
- 小车实机低速测试的安全速度和最大速度是多少？从发零速度到实际停车的表现如何？
- 当前 Windows 主机是否满足后续 LeRobot 训练需求？是否已有可用 GPU？
- WSL2 在运行 `chuyun_bringup`、RViz2、Agent 以及后续 SLAM/Nav2 时是否出现资源竞争或实时性问题？目前有 RViz2 负载/发热和显示异常线索，需用测量数据判断，不靠猜测。
- 后续采购预算和可投入时间：SO-101 套件、LeRobot 环境、独立主机、显卡的优先级如何？

## 风险与注意事项

- **残留速度**：上一次 `/cmd_vel` 或一个未关闭的 publisher 都可能让车在重新上电后运动。启动后先发零速度；清场时先处理旧 publisher，再做测试。`obstacle_stop.py` 每次运行都会成为持续发布 `/cmd_vel` 的节点（无触发时每 0.1 秒发零），不要在测试结束后让它与 `move.sh`、手柄遥操或旧发布源并存。
- **脚本不是自动清场**：`scripts/start_agent.sh` 只处理 Agent，不会清理 `/cmd_vel` publisher；`check_leap_status.sh` 只读，也不会自动停车。`start_leap_bringup.sh` 只加载环境并启动 bringup，自身不发布速度、也不会处理旧节点；bringup 内含手柄遥操节点，仍须先确认无旧速度残留和重复发布者。`move.sh` 只在你显式运行时发布 `/cmd_vel`，结束、发布异常或中断时会尽力补零（补零失败会告警并返回非零），但同样不清理旧 publisher，也不能保证实际停车。每次启动后仍要按 runbook 清场并发零速度。
- **最小避障是反应式后退，不是防撞保证**：`experiments/01-leap-ros2/obstacle_stop.py` 只监测前方 ±30° 的有效测距，阈值/速度/窗口硬编码为 30 cm/±30°、`-0.10 m/s`、0.5 秒。障碍存在会不断刷新窗口并持续后退，车后没有检测；无有效前向读数时直接返回，没有独立扫描丢失告警/watchdog。先架空或确保低速、软障碍、车后净空并有可立即操作的断电手段；不要依赖它替代物理急停。`Ctrl+C` 的 `finally` 补零只是尽力而为，强杀、系统/供电或通信异常时先物理断电再排查。
- **USB 映射易丢失**：拔插 USB 或重启 WSL 后，日常运行 `scripts/attach_leap_usb.bat` 重新映射；脚本失败时回退到 `usbipd list/attach`。`/dev/ttyUSB0` 不存在时不要反复启动 Agent。
- **不要依赖 `clear`**：它只清屏，不停止进程，也不改变小车的速度。
- **构建位置**：不要在 `/mnt/c` 下编译 ROS 工作空间；在 Linux 主目录操作。
- **链路分层**：ESP32 负责实时反射，上位机负责 ROS 2 决策；排查时先分层，不要一上来重装环境。
- **TF 基线已更新，但别重复发布**：`chuyun_bringup` 已包含 `display.launch.py` 与预置 EKF，运行时会同时提供模型和动态 `odom → base_footprint`。做导航/建图/可视化时保持它运行，不要另外重复启动模型/状态估计或按旧计划自写 TF 节点。`odom → base_footprint` 约 29 Hz、完整树可见是当前事实，但只代表前置关系打通，不等于 SLAM/Nav2 已验收。
- **RViz2 是显示层线索**：同时渲染 RobotModel 与 TF 时曾出现“管子”，取消 TF 就恢复；推测与刷新/资源竞争有关，尚未定论。需要时只开 TF、降低 Frame Rate 到 10–15、关闭无必要显示，验证完关闭 RViz2，以减轻 WSL2 软件渲染负载与发热；不要为显示异常先重装 URDF/TF。
- **预置 EKF 已运行不等于 M1.5 已完成**：它能提供动态 TF，但原始里程计与融合结果差异、参数、失败场景未测量；后续验证用数据说话，不把“有 `odom` 变换”当作定位可靠性的证明。
- **WSL2 实时性**：当前够用来做功能验证，但不保证硬实时；若后续导航控制抖动明显，按[路线图](ROADMAP.md)的主机触发条件决策。
- **安全**：异常运动先切断小车电源；不要用手阻挡；测试用软质障碍并保持低速。

## 更新规则

- 每次实践结束：更新本文件的“当前焦点 / 下一步 / 待确认的问题”。
- 完成一个里程碑的过关条件：同时更新 [ROADMAP.md](ROADMAP.md) 中的状态和证据链接。
- 新验证的命令/脚本用法：写入[每日 runbook](docs/runbooks/leap-ros2-daily.md)，并注明模拟验证还是实车验证。
- 新增或修改脚本：同步更新 README、每日 runbook 和本文件的验证状态。
- 新发现的故障：写入[故障排查](docs/runbooks/leap-ros2-troubleshooting.md)。
