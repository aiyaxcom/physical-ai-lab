# 当前状态

> 最后更新：2027-01-01 更深夜（旧栈脚本更名为 `start_leap_mapping.sh`，新增 `start_leap_nav2.sh` 启动封装；SLAM/Nav2 实车结论不变）
> 当前焦点：**路径一 · M1.3 日常操作与安全基线（进行中）＋ M1.4 传感器接入（进行中）＋ M1.6 SLAM 实车一次走图/回环/存图已完成（重载与重复验收待补）＋ M1.8 最小避障闭环基本行为已实车验证**
> 下一步：**P3 / M1.7 Nav2 尚未启动**——可先 `bash scripts/start_leap_nav2.sh` 预热 Agent/bringup/Nav2 三窗口（只经隔离模拟，默认重建同名 `leap` 会话，`--no-replace` 可保护旧会话），再 `tmux attach -t leap` 查日志；用 `start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz` 打开 RViz2，发 `2D Goal Pose` 并记录路径、代价地图、恢复行为和失败模式；同时补 M1.6 地图重载/重复建图/质量量化，以及 M1.8 配置化/量化/安全、M1.4 外参与 IMU、M1.5 对比证据
> 路线与过关标准：[ROADMAP.md](ROADMAP.md)

## 一分钟结论

路径一已经打通“WSL2 + ROS 2 Jazzy + micro-ROS Agent + ESP32 → `/cmd_vel` 驱动 → 零速度停车”的控制链路。小车电机、编码器、USB 串口和 micro-ROS 通信均正常。2026-12-26，`scripts/move.sh` 已在实车实际验证 `forward`、`backward`、`left`、`right`、`stop`：前进、后退、转向和停车均符合预期，快捷点动不再是仅模拟验证。

2026-12-26 拉取 `~/leap_ros_ws` 并先编译 `leap_interfaces`、`chuyun_description`；仅启动描述包时 RViz2 模型和静态模型树可见，但 TF 根为 `base_footprint`，早期 Nav2 试跑报 `Timed out waiting for transform from base_link to odom` 和 `Invalid frame ID "odom" ... frame does not exist`。**2026-12-29 已更新基线**：增量构建并启动 `chuyun_bringup` 及依赖后，预置 `ekf_filter_node`（融合轮式里程计与 IMU）发布 `odom → base_footprint`，`view_frames` 看到完整 TF，约 29 Hz。`/odom` 有 pose/twist 数据，`/scan` 存在且约 10 Hz、`frame_id: laser_frame`，RViz2 的 RobotModel/TF 已检查。早先 `odom` 缺失的阻塞已解除，但尚未正式跑通完整导航。

**2026-12-29 最小避障闭环更新**：实验节点 `experiments/01-leap-ros2/obstacle_stop.py` 已编写并实车基本验证。节点用 `BEST_EFFORT` 订阅 `/scan`，只看前方 ±30°；有有效读数且最近距离小于 30 cm 时，以 10 Hz 发布 `/cmd_vel`，以 `-0.10 m/s` 后退并不断刷新 0.5 秒窗口；障碍移开且窗口到期后发布零速度。交接实测确认小车后退、方向正确、障碍移开后停止、雷达前方角度对齐。这是“近场触发后退保护”的基本闭环，不是完整避障：参数硬编码、不看车后、无独立扫描丢失 watchdog，延迟、刹停距离、重复性、误/漏触发及退出补零的独立实车证据仍待补，因此 M1.8 尚未全部过关。

**2027-01-01 上午 SLAM 进展**：已编译 `chuyun_navigation2`。直接启动 `chuyun_navigation2 slam_toolbox_mapping.launch.py` 曾报 `RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash`，原因是 launch 硬编码要求 `slam_toolbox` 前缀为 `/root/slam_ws/install/slam_toolbox`。本机删除/注释当前工作空间中的该检查后手动启动成功，确认 `/slam_toolbox` 运行、`/map` 与 `map → odom` 已出现，打通 `/scan + /odom + TF → slam_toolbox → /map + map → odom` 最小链路；上游源码/补丁 diff 未归档，干净重建仍需复查。

**2027-01-01 晚间 SLAM 与实车存图更新**：RViz2 的 `Could not load mesh resource 'package://chuyun_description/...'` 已定位为启动终端未完整 source `~/leap_ros_ws/install/setup.bash`；使用 `scripts/start_rviz2.sh` 重新加载并校验环境后实机正常显示 RobotModel。RViz2 中已看到 `/map`、`/scan`、RobotModel，Fixed Frame `map`、Frame Rate 10。为定位地图不更新，核对了 `/slam_toolbox`、`/map` 约 1 Hz、`/odom` 23–25 Hz、`/imu` 27–28 Hz、`/odometry/filtered` 随移动变化、`/scan` 约 10 Hz 且 `BEST_EFFORT` 与订阅兼容、TF 链与时间戳；根因是 `mapper_params_online_async_1hz.yaml` 触发阈值过高。把 `minimum_travel_distance`、`minimum_travel_heading`、`minimum_time_interval` 从 0.5 降到 0.2，`transform_timeout` 从 0.2 调到 0.5，`map_update_interval` 从 1.0 降到 0.5，重新 `colcon build --packages-select chuyun_navigation2`、source 并重启 mapping 后，`map → odom` 与 RViz2 地图随小车移动更新。低速走完一圈并回起点附近完成回环，地图已保存为 `maps/leap_lab_v1.{pgm,yaml}`，RViz2 配置已保存为 `config/leap_slam.rviz`（提交 `13c00a6`）。实际保存命令/原始日志/长时资源未归档；重启重载、重复建图、地图质量/一致性/资源量化尚未验收，因此 **M1.6 仍进行中**。**Nav2 尚未启动验证，当前唯一主线下一步是 P3**；M1.8 的量化/安全边界与 M1.4/M1.5 待办仍保留。

重复操作已经固化为十一个脚本：Ubuntu 启动与停止、USB 映射、Agent 启动、bringup 快捷启动、SLAM 三进程一键栈、Nav2 三进程一键栈、RViz2 快捷启动、低速键盘遥控、只读状态/电池检查，以及快捷点动。`start_ubuntu.bat` 已在本机 WSL 实测；`move.sh` 已实车验证五种命令的方向与停车，但定量时长/位移/时延仍待测。`start_rviz2.sh` 每次重新加载并校验 ROS 2 Jazzy 与所选 `~/leap_ros_ws`，已通过真实 WSL 只读预检和隔离模拟回归 77 项，**2027-01-01 晚间已实机经该封装正常显示 RobotModel 并用于建图**；其参数透传、关闭流程和完整地图画面质量未单独验收。`start_leap_bringup.sh` 已通过语法、错误分支和模拟 `ros2` 验证，尚未用该封装实机启动；`start_leap_mapping.sh`（2027-01-01 更深夜由 `start_leap_stack.sh` 更名并调整默认会话策略）与新增的 `start_leap_nav2.sh` 仅通过 WSL 语法/帮助/打印核对和 14 组隔离行为回归，尚未整套实车走查，本次实机建图依据手动 build/launch；Nav2 实车尚未启动。`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍为本地/模拟验证，尚未完成整套实车冷启动走查。`start_teleop.sh` 已补齐为低速键盘遥控封装（默认 `speed=0.15`、`turn=0.5`，前台启动并重新加载环境），通过 WSL 语法、包可见性与 69 项隔离模拟，**尚未实车验证**。`stop_ubuntu.bat` 关闭指定 WSL 发行版（默认 `Ubuntu-24.04`，交互确认或 `-y`），通过 47 项 Windows 隔离模拟和真实 WSL 的不存在发行版错误路径，**未对真实 Ubuntu 执行终止**；它执行 `wsl --terminate` 强制终止，不是正常关机或急停，不会停车或保存工作。

**当前不做**：不重复编写上游已提供的动态 TF/EKF；不把“TF 已通”“最小闭环基本动作已通过”“`/map` 出现”“一次走图/回环并存图”或“一键脚本模拟通过”当成 M1.6/M1.7/M1.8 完整过关或导航验收；不为追赶导航进展而抹去 M1.6 重载/重复性、M1.8 量化/安全、M1.4 外参和 IMU/EKF 待办；不提前买机械臂或独立主机；不同时调多个子系统。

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
- [x] **P3（基本闭环）**：新增 `experiments/01-leap-ros2/obstacle_stop.py`，把 `/scan` 前方 ±30°、30 cm 阈值接到 `/cmd_vel`：低速后退、障碍移开后停止。交接的实车结果确认动作方向正确、停止行为和雷达前向对齐；节点已在提交 `eb62f9e` 中归档并同步远端。
- [ ] **P3（M1.8 完整过关）**：补有记录的重复测试和量化指标（检测→发零延迟、实际刹停/后退距离、误/漏触发、成功率），核对阈值与刹停距离；将硬编码参数可配置，补前向外的安全边界、扫描新鲜度/丢失处理、日志限频及退出补零实测。测试时的软障碍材质、速度档、断电措施和完整原始日志本次未归档，不补写。
- [ ] **P4 / Nav2（下一主线）**：`odom` TF 阻塞已解除，SLAM 已发布 `/map` 与 `map → odom` 并实车完成一次走图/回环/存图；地图重载、重复/质量/资源量化仍待补，但当前先进入 P3：停掉 mapping，加载已保存地图并启动 Nav2，再发 `2D Goal Pose` 记录路径、代价地图、恢复行为与失败模式。尚未启动验证，不记为导航通过；M1.8 的量化与安全过关证据仍待补。
- [ ] 按[每日 runbook](docs/runbooks/leap-ros2-daily.md)从冷启动走查剩余三个机器人侧脚本，确认 USB 转发、Agent 连接、电池数据并记录；补 `move.sh` 的实际时长、响应和停车表现。
- [ ] M1.4 收尾：补雷达/IMU 型号、接口、供电、安装方向与外参、`/imu` 独立数据及两传感器 5 分钟稳定验收；`/scan` 首次数据已确认。EKF/SLAM/Nav2 不能因预设 bringup 已启动而标为完成。
- [x] 新增 `scripts/start_leap_bringup.sh`：默认加载 ROS 2 Jazzy 与 `~/leap_ros_ws/install/setup.bash`，检查 `chuyun_bringup` 包可见后在前台 `exec ros2 launch chuyun_bringup chuyun_bringup.launch.py`；支持 `--ws`、`LEAP_ROS_WS`、`-h/--help`。已通过本地语法、错误分支与模拟 `ros2` 调用验证，尚未用该封装做真实 bringup 启动走查。
- [x] 2027-01-01 在 `~/leap_ros_ws` 执行 `colcon build --packages-select chuyun_navigation2` 并重新加载安装环境；手动启动建图 launch 前处理了其中要求 `slam_toolbox` 位于 `/root/slam_ws/install/slam_toolbox` 的硬编码检查。源码位置、原始构建日志和补丁完整 diff 未归档。
- [x] 2027-01-01 建图最小链路实机确认：`/slam_toolbox` 节点运行；`/map`、`/map_metadata`、`/odom`、`/odom/ekf_input`、`/odometry/filtered`、`/scan`、`/slam_toolbox/scan_visualization` 在话题列表中；`ros2 run tf2_ros tf2_echo map odom` 看到 `map → odom`。这证明 SLAM 已输出地图与 TF，不代表地图完整、质量合格或可重载。
- [x] 2027-01-01 更深夜整理 `scripts/start_leap_mapping.sh`（由 `scripts/start_leap_stack.sh` 更名）：WSL tmux 会话默认 `leap`，三窗口 `agent`/`bringup`/`mapping` 依次下发 Agent、`chuyun_bringup` 和 SLAM launch；支持 `--dev`、`--baud`、`--session`、`--no-replace`、`--replace`、`--print`、`--help` 及环境变量覆盖。工具、安装、包和串口检查先于会话处理；同名会话**默认结束重建**，`--no-replace` 拒绝覆盖并保留旧会话（`--replace` 保留为显式兼容选项，后出现者生效）。预检失败不会杀旧会话；只管理同名会话，不发零速度、不等健康就绪。通过 WSL 语法/帮助/打印核对及 14 组隔离行为回归，**尚未实机整套启动**。
- [x] 新增并实机验证 `scripts/start_rviz2.sh`：每次重新 source `/opt/ros/jazzy/setup.bash` 与 `~/leap_ros_ws/install/setup.bash`，校验 `ROS_DISTRO=jazzy`、`ros2`/`rviz2` 可找到、`ros2 pkg prefix chuyun_description` 位于所选工作空间 `install` 下，再以 `exec rviz2` 前台启动；支持 `--ws <目录>`（优先于 `LEAP_ROS_WS`）、`-h/--help`、`--` 及 rviz2 参数透传。`AMENT_PREFIX_PATH` 只用于打印诊断，不再做裸 `install` 精确匹配（第 21 条误报已修复）。通过语法/帮助/可执行、真实 WSL 只读预检和隔离模拟回归 77 项；**2027-01-01 晚间已实机通过该封装正常显示 RobotModel 并用于建图**，缺少的是参数透传/关闭流程/完整地图画面质量的单独验收。
- [x] 2027-01-01 深夜新增 `scripts/start_teleop.sh`：重新加载 ROS 2 Jazzy 与所选工作空间，校验包和可执行后前台运行已安装的 `teleop_twist_keyboard`，默认 `speed=0.15 m/s`、`turn=0.5 rad/s`；支持 `--speed`、`--turn`、`--ws`、环境变量覆盖和 `--` 透传。通过 WSL `bash -n`、帮助与真实 WSL 包可见性检查及 69 项隔离模拟；**尚未实车遥控验收**。它只启动遥控节点，仍是速度发布源，须先清场并先发零速度，离开前按 `k`/空格停稳再 `Ctrl+C`。
- [x] 2027-01-01 深夜新增 `scripts/stop_ubuntu.bat`：确认后仅对指定 WSL 发行版执行 `wsl --terminate`，默认 `Ubuntu-24.04`，支持发行版名称、`-y/--yes`、`UBUNTU_WSL_DISTRO`、`--help`；通过 47 项隔离模拟和真实 WSL 不存在发行版错误路径，**未真实终止运行中的 Ubuntu**。强制终止会立即结束全部终端/节点/进程，不保证停车、不发零速度、不保存地图/配置；只在安全收尾后使用，不能当急停或 `wsl --shutdown` 的替代。
- [x] **M1.6 阶段进展（不是全部过关）**：2027-01-01 晚间实车低速走完一圈并回环，`map → odom` 与 RViz2 地图随移动更新，保存 `maps/leap_lab_v1.{pgm,yaml}` 与 `config/leap_slam.rviz`。下一步先重启加载核对地图，再做重复建图、闭环/质量/资源量化；实际保存原始日志与长时数据未归档。
- [ ] **M1.6 完整验收**：重启后用 `map_server` 加载核对初始定位和一致性，并在不同轮次验证同一环境地图可重复、地图质量/覆盖/资源稳定；一次存图成功不能替代这些验收。

## 下一步（按优先级）

1. **P3 / M1.7 Nav2（当前唯一主线下一步，尚未启动）**：停掉 tmux 的 `mapping` 窗口（`Ctrl+C`），确认单套 Agent/bringup 与可信速度源。用 `chuyun_navigation2/navigation2.launch.py` 加载 `~/physical-ai-lab/maps/leap_lab_v1` 并启动 Nav2；具体 launch 参数未归档，先核对用法。用 `bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz` 打开已保存配置，在 RViz2 用 `2D Goal Pose` 发目标，观察并记录路径、代价地图、定位漂移、规划失败、恢复行为、TF 延迟和 `/cmd_vel` 冲突。开始时保持清场、低速、软障碍和可立即断电；地图保存成功不等于重载/定位/Nav2 已通过。
2. **最小闭环加固与 M1.8 过关证据（仍然待办）**：基本响应已由 `obstacle_stop.py` 实车验证，SLAM 链路先行打通没有让这项自动通过。接下来保持 bringup 运行，在安全条件下做带时间戳的重复测试并记录检测到零速度的延迟、实际刹停距离/后退总位移、误触发/漏触发、成功率和失败模式，不补写成已有数据。先用架空/低速、软质障碍和可立即断电的条件走查，不要用手或身体阻挡。再考虑把 30 cm 阈值、±30° 前向角、`-0.10 m/s`、0.5 秒窗口做成可配置参数，补 `/scan` 新鲜度检查/丢失告警、日志限频以及车后不可见的安全边界；目前没有这些能力或验证。
3. **补完传感器与 EKF 证据**：归档雷达/IMU 型号、接口、供电、安装、坐标轴与外参；独立确认 `/imu` 实际数据、`/odom` 原始表现以及两传感器至少 5 分钟的稳定性。预置 `ekf_filter_node` 已随 bringup 运行，但原始里程计与融合输出的对比、误差和异常场景仍属 M1.5，不能写成实验通过。
4. **并行收尾 M1.3 与 M1.6 验收**：按 runbook 补齐剩余日常脚本的实车冷启动走查、电池数据以及 `move.sh` 的定量记录；继续走查 `start_leap_mapping.sh` 与 `start_leap_nav2.sh` 的真实三窗口启动、日志、退出、默认重建和 `--no-replace` 保护，以及 `start_rviz2.sh` 的参数透传、显示/关闭与完整地图画面质量。地图这边补重启重载/一致性、重复走图与回环、质量/资源量化。RViz2 只在需要时开启验证，减轻 WSL2 渲染负载。新实验统一记入[实验记录模板](docs/templates/session-log.md)并补索引。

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
- RViz2 设 Fixed Frame 为 `odom` 时 RobotModel/TF 已检查正常；同时添加 TF 曾显示成“管子”，取消 TF 恢复，交接推测刷新/资源竞争，根因未通过性能数据确认。2027-01-01 晚间接手了 `package://chuyun_description/...` mesh 加载失败：确认真实 STL 存在，根因是启动 RViz2 的终端漏 source `~/leap_ros_ws/install/setup.bash`。`scripts/start_rviz2.sh` 每次重新加载并校验环境，**已实机通过封装正常显示 RobotModel 并用于 SLAM 建图**；显示层修复不等于传感器标定或定位精度验收。
- 预置 EKF 已在运行，但 M1.5 的原始/融合对比、误差与异常场景没有做；M1.6 已进一步完成一次实车建图/回环/存图，重载/重复验收仍待补；M1.7 Nav2 尚未正式启动验证。最小“障碍触发停车/后退”节点已在下面单独记录，不能把它扩大成完整避障或导航已通过。

### 最小避障闭环（2026-12-29 实车基本验证）

- `experiments/01-leap-ros2/obstacle_stop.py` 已新增并由用户在 WSL 实车运行；Windows 工作区和远端 `main` 已同步到含该文件的提交 `eb62f9e`。它是仓库里的实验节点，运行方式是 `python3 experiments/01-leap-ros2/obstacle_stop.py`，不是 `scripts/` 下的第六个日常封装，也不是可 `ros2 run` 的已安装包。
- 节点机制：`rclpy` 节点用 `BEST_EFFORT` QoS 订阅 `/scan`（`LaserScan`）；遍历有限且在 `range_min`–`range_max` 内的读数，按 `angle_min + i * angle_increment` 筛出正前方 ±30°；若无有效前向读数则回调返回。最小值严格小于 30 cm 时打印 `Obstacle at … m, stopping/backing` WARN，把 `back_until` 设为当前时刻加 0.5 秒。100 ms 定时器始终发布 `/cmd_vel`（`Twist`）：窗口内 `linear.x = -0.10 m/s`，否则 `0.0`，`angular.z = 0`；障碍持续存在会不断刷新窗口，不是固定只后退一次。
- 实车观察：启动日志 `[INFO] obstacle_stop started`；样例有 `[WARN] Obstacle at 0.16 m, stopping/backing`、0.15 m、0.13 m 三行。交接确认小车确实在后退、方向正确、障碍移开后停止、雷达前方角度对齐。它把此前“`/scan` 仅有数据”推进成有方向与停止反馈的真实控制闭环。
- 退出与边界：`KeyboardInterrupt` 后 `finally` 尝试发布一次全零速度，再销毁节点；未提供独立实测退出补零、强杀、DDS 或断电场景的证据。控制器只监测前向 ±30°，后退时不看车后；不包含自主前进、转向或路径规划。阈值、角度、速度、窗口目前是硬编码常量。对无效前向读数直接返回，没有独立的扫描定时/丢失告警、迟滞或 watchdog。持续触发会不断续期：理论单窗口位移 `0.5 × 0.10 = 0.05 m` 只是单次触发的名义值，既不是总位移上限，也不是实测刹停距离。软件补零是尽力而为，异常先物理断电。
- 证据边界：交接仅有三条样例日志和上述行为结论；无时间戳、完整原始日志、视频、重复次数、成功率、检测/停车延迟、实际刹停距离、误/漏触发数据，也未说明障碍材质、是否架空、速度档或断电安排。日志中的距离不能当作连续轨迹或刹停指标。测试时应保证只有一个可信 `/cmd_vel` 发布源，避免与 `move.sh`、手柄遥操或旧 publisher 同时发送。
- 里程碑判断：**基本闭环已实车验证；不等同于 M1.8 全部过关。** 参数可配置、完整状态机、可重复测试记录、时延与刹停距离量化、阈值与风险关系、误/漏触发及失败模式清单仍待补。详细交接记录见[最小避障闭环实验记录](docs/journal/2026-12-29-obstacle-stop-minimal-loop.md)。

### SLAM 实车建图、存图与 RViz2 修复（2027-01-01）

- **前置与启动**：`~/leap_ros_ws` 中 `chuyun_navigation2` 已编译并 source；直接启动 `ros2 launch chuyun_navigation2 slam_toolbox_mapping.launch.py` 曾报 `RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash`，因 launch 硬编码要求 `/root/slam_ws/install/slam_toolbox`。本机删除/注释当前工作空间中的该检查后手动启动成功；上游源码/补丁完整 diff/原始构建日志未归档，重新构建可能覆盖安装副本补丁。
- **上午最小链路**：确认 `/slam_toolbox` 运行，`/map`、`/map_metadata` 与 SLAM 话题出现，`tf2_echo map odom` 观察到 `map → odom`。这只证明链路打通，不等于地图可用或已保存。
- **RViz2 模型解析修复**：确认 STL 位于 `install/chuyun_description/share/chuyun_description/meshes/leap_ros/`，失败根因是终端漏 source `~/leap_ros_ws/install/setup.bash`；通过 `scripts/start_rviz2.sh` 重新加载并校验环境后 RobotModel 正常显示。RViz2 中可见 `/map`、`/scan`、RobotModel，加载 `config/leap_slam.rviz` 时 Fixed Frame `map`、Frame Rate 10、Map 用 Transient Local/Reliable、LaserScan 用 Reliable。
- **地图不更新的证据链**：`/slam_toolbox` 运行、`/map` 约 1 Hz、`/map_metadata` 发布；`/odom` 约 23–25 Hz、`/imu` 约 27–28 Hz、`/odometry/filtered` 随移动明显变化、EKF `frequency: 30.0`；`/scan` 约 10 Hz、`frame_id: laser_frame`、`BEST_EFFORT` 且 slam_toolbox 订阅也为 `BEST_EFFORT`；TF `odom → base_footprint → base_link → laser_frame` 完整，`/scan` 时间戳与系统时间无持续大偏差。慢速手动走图时 `map → odom` 冻结，日志有 `Message Filter dropping message: frame 'laser_frame' ... queue is full`；不能仅凭一条日志归因 QoS/TF。
- **配置与重建**：调整 `chuyun_navigation2/config/mapper_params_online_async_1hz.yaml`（并核对 `install` 副本）的 `minimum_time_interval: 0.2`、`transform_timeout: 0.5`、`minimum_travel_distance: 0.2`、`minimum_travel_heading: 0.2`、`map_update_interval: 0.5`；`colcon build --packages-select chuyun_navigation2`、source 并重启 mapping 后，小车移动时 `map → odom` 和地图开始更新。日志告警是否仍偶发或长时资源表现未量化。
- **实车结果与产物**：低速键盘遥控（`speed:=0.15`、`turn:=0.5`）走完一圈，回到起点附近完成回环，地图随移动更新；已保存并核对 `maps/leap_lab_v1.yaml`（trinary、resolution 0.050、origin `[-0.894, -1.225, 0]`、阈值 0.65/0.196）、`maps/leap_lab_v1.pgm`（P5、126×186、max 255）、`config/leap_slam.rviz`（提交 `13c00a6`）。实际保存命令、原始日志、视频未归档；当时交接提到的 `start_teleop.sh` 经检查在仓库与 WSL 均不存在，因此实车走图使用的是 `ros2 run teleop_twist_keyboard ...` 手动入口。**2027-01-01 深夜已随后补齐** `scripts/start_teleop.sh`（默认 `speed=0.15`、`turn=0.5`，WSL 语法/包可见性与 69 项隔离模拟，尚未实车使用）及收尾用 `scripts/stop_ubuntu.bat`，见[键盘遥控与关闭 Ubuntu 脚本记录](docs/journal/2027-01-01-teleop-wrapper-and-stop-ubuntu.md)；这不改变上述 SLAM 实车证据的归属。
- **证据边界与下一步**：一次完整走图/回环/存图已完成，M1.6 仍进行中；未验证重启后 `map_server` 重载、初始定位/一致性、重复建图、地图质量/资源量化。`start_leap_mapping.sh` 仍仅本地隔离模拟，本机 tmux 3.4；本次手动启动。**Nav2 尚未启动，下一动作是 P3**：停 mapping，加载已保存地图运行 `navigation2.launch.py`，用 `start_rviz2.sh -d ...` 打开配置并发 `2D Goal Pose` 记录路径/代价地图/恢复与失败模式。详细经过见[实车建图与存图记录](docs/journal/2027-01-01-slam-map-save-and-rviz.md)和[每日 runbook 第 11、12 节](docs/runbooks/leap-ros2-daily.md)。

### RViz2 启动封装与实机显示（2027-01-01）

- 新增并设可执行 `scripts/start_rviz2.sh`，默认 `WS=~/leap_ros_ws`，支持 `--ws <目录>`（优先）或 `LEAP_ROS_WS`、`-h/--help`、`--` 及普通参数原样透传，最后前台 `exec "$RVIZ_BIN" "${RVIZ_ARGS[@]}"`。脚本每次重新 source `/opt/ros/jazzy/setup.bash` 与 `$WS/install/setup.bash`，确认 `ROS_DISTRO` 为 `jazzy`、`ros2`/`rviz2` 可找到、`ros2 pkg prefix rviz2` 成功且 `ros2 pkg prefix chuyun_description` 位于所选工作空间 `install` 下；失败给中文错误并未启动 RViz2。
- 初版曾把 `AMENT_PREFIX_PATH` 冒号条目与裸 `<ws>/install` 精确比较导致误报，已改为宽松的包前缀校验（见故障排查第 21 条）；`AMENT_PREFIX_PATH` 仅打印诊断。它只负责显示层，不启动/停止 Agent、bringup、SLAM，不发速度或零速度，也不替代清场。
- **实机验证**：通过脚本重新加载并校验环境后 RViz2 正常显示 RobotModel，原 `package://chuyun_description/...` mesh 加载失败消失；晚间用 `bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz` 用于建图，看到 `/map`、`/scan` 与模型更新。此前的 `bash -n`/帮助、真实 WSL 只读预检（到 `exec` 前）与 77 项隔离模拟回归仍保留；参数透传、关闭流程和完整地图画面质量的单独验收未归档。

### 日常脚本与电池

- `scripts/start_ubuntu.bat`：从 Windows 启动 WSL 中的 Ubuntu 交互终端并进入仓库根目录；默认 `Ubuntu-24.04`，可用参数或 `UBUNTU_WSL_DISTRO` 指定已安装的发行版，支持 `--help`。启动前校验名称并确认发行版可进入仓库，退出时透传 WSL 会话的退出码。只打开终端，不映射 USB、不启动 Agent、不发送速度命令。
- `scripts/attach_leap_usb.bat`：自动识别 CH340 / CP210x / USB Serial 设备，校验 Connected 状态，需要时通过 UAC 执行 bind，唤醒默认 WSL 后 attach 并确认状态；支持显式传入 BUSID。
- `scripts/start_agent.sh`：识别唯一串口，检查/处理旧 Agent（`--replace`），加载 ROS 2 Jazzy 与 `~/microros_ws`，然后在前台启动 Agent；支持 `--dev`、`--baud`、`--ws`。不发送速度命令。
- `scripts/start_leap_bringup.sh`：在仓库根目录的 WSL 终端运行，默认加载 `/opt/ros/jazzy/setup.bash` 与 `$HOME/leap_ros_ws/install/setup.bash`，确认 `chuyun_bringup` 包可见后，用 `exec ros2 launch chuyun_bringup chuyun_bringup.launch.py` 在前台启动。支持 `--ws <目录>`（优先）与环境变量 `LEAP_ROS_WS` 覆盖默认工作空间、`-h/--help`；缺失 ROS/工作空间安装脚本、覆盖层加载失败、找不到 `ros2` 或 `chuyun_bringup` 时给出中文错误并非零退出。只检查安装、加载环境并启动 bringup，不映射 USB、不启动 Agent、自身不调用 `ros2 topic pub`，也不停止旧节点；bringup 内含手柄遥操节点，仍应先清场并确认没有旧 `/cmd_vel` 残留或重复发布者。
- `scripts/start_rviz2.sh`：每次重新加载 `/opt/ros/jazzy/setup.bash` 与所选 `~/leap_ros_ws/install/setup.bash`，校验环境与包来源后在前台 `exec rviz2`，其余参数透传；用法为 `bash scripts/start_rviz2.sh [-f map 等 rviz2 参数]`，`bash scripts/start_rviz2.sh --help` 看封装帮助，向 RViz2 传它自己的 `--help` 须写成 `bash scripts/start_rviz2.sh -- --help`。它只启动可视化，不启动 Agent、bringup 或 SLAM，不清理旧发布者、不发速度/零速度；Fixed Frame `odom`（模型/TF）或 `map`（SLAM）、QoS 和显示项仍须手动设置。详见上面的“RViz2 启动封装”。
- `scripts/start_leap_mapping.sh`：由旧 `start_leap_stack.sh` 更名，WSL 建图三进程栈；默认使用 `/opt/ros/jazzy/setup.bash`、`~/microros_ws`、`~/leap_ros_ws`、`/dev/ttyUSB0`、`921600` baud 和 tmux 会话 `leap`。支持 `--dev`、`--baud`、`--session`、`--no-replace`、`--replace`、`--print`、`-h/--help` 以及 `LEAP_PORT`、`LEAP_BAUD`、`LEAP_STACK_SESSION`、`LEAP_ROS_WS`、`MICROROS_WS`、`LEAP_ROS_SETUP`。它先检查 tmux、ROS/两套安装脚本、`micro_ros_agent`/`chuyun_bringup`/`chuyun_navigation2` 包可见性和串口存在/字符设备/读写权限/占用，再处理会话：**同名会话默认先结束再重建；`--no-replace` 则拒绝覆盖并保留旧会话**。预检失败不会杀旧会话；正常时依次创建 `agent`、`bringup`、`mapping` 三窗口并发送加载环境、Agent 和两条 launch 命令；创建/下发失败会尽力清理本次所建会话。只操作指定同名 tmux 会话，不检查或停止其他终端/会话里的旧节点，不保证小车停车；脚本不发零速度，不等待三个进程健康就绪。`--print` 只输出三个终端手动命令，不检查环境不启动。建议 tmux 缺失时在 WSL 执行 `sudo apt install -y tmux`（本机 `tmux -V` 为 3.4）。使用 `tmux attach -t leap` 看日志、`tmux kill-session -t leap` 仅结束该会话；结束会话不等于物理急停。
- `scripts/start_leap_nav2.sh`：新增的 WSL Nav2 三进程栈；同样的三套环境、Agent 和 bringup 检查，另确认地图存在可读；地图默认 `~/physical-ai-lab/maps/leap_lab_v1.yaml`，可用位置参数、`--map <路径>`、`--map=<路径>` 或 `LEAP_MAP_YAML` 覆盖（冲突、空值、未知选项退出 2）。支持 `--dev`、`--baud`、`--session`、`--no-replace`、`--replace`、`--print`、`-h/--help`。相对地图路径会规范化为绝对路径，带空格路径作为单个 launch 参数下发；`--print` 仅打印 `agent`/`bringup`/`nav2` 三个终端的手动命令，不检查地图也不启动。预检先于会话处理，同名会话**默认重建**，`--no-replace` 保留旧会话；失败不误杀旧会话，创建/下发失败尽力清理本次所建会话。只管理同名 tmux 会话，不启动 RViz2、不发零速度、不等健康就绪，**未启动真实 Nav2 或实车验证**。
- `scripts/check_leap_status.sh`：只读显示串口、Agent、残留的 `/cmd_vel` 命令行发布进程、电池、`/odom` 速度、话题、节点和订阅；不启动/停止 Agent，也不发送零速度。电池默认读取 `/battery_state`（`sensor_msgs/msg/BatteryState`），可用 `--battery-topic` 覆盖。
- `scripts/move.sh`：用 `timeout` + `ros2 topic pub` 向 `/cmd_vel` 发布限时开环点动，支持 `forward` / `backward` / `left` / `right` / `stop`，不依赖 Nav2、TF 或雷达，也不检查 `/leap_ros` 是否在线；只要 micro-ROS Agent 和 `/leap_ros` 在跑即可使用。运动时长默认 0.5 秒、上限 5 秒；线速度默认 0.2 m/s、上限 0.5 m/s；角速度默认 1.0 rad/s、上限 2.0 rad/s；发布频率默认 10 Hz、范围 1–50 Hz。正常结束、发布异常或中断时尽力补发一次零速度，补零失败会报错并返回非零；不清理旧 publisher，也不能保证实际停车。**2026-12-26 实车基本验证通过**：前进、后退、左转、右转和停车均符合预期。
- 根据上游固件源码，电池话题为 `/battery_state`，`percentage` 是 0–1 比例；脚本会将 `percentage` 换算为百分比，并显示 `voltage`、`power_supply_status` 和 `power_supply_health`。实车是否持续发布、字段是否有效及刷新周期仍待确认。
- 验证范围：`start_ubuntu.bat` 已在本机通过 `cmd.exe` 实测启动 `Ubuntu-24.04`、进入仓库根目录、透传退出码，并验证帮助、名称校验和无效发行版提示；`attach_leap_usb.bat` 通过 8 个模拟 `usbipd` 场景和无设备真实路径；Agent 脚本通过语法、帮助和无设备检查；状态脚本通过模拟 `BatteryState` 与 `/odom` 数据验证。`move.sh` 已于 2026-12-26 在实车验证 `forward`、`backward`、`left`、`right`、`stop` 的动作方向和停车，并通过 `bash -n`、参数校验与模拟 `ros2` 故障注入（默认值与环境变量覆盖、安全上限、发布异常、SIGINT/SIGTERM 补零）；实际时长、位移、时延和长时间稳定性尚无定量记录，故障注入不等同于实车验证。`start_leap_bringup.sh` 通过 `bash -n`、帮助/未知与缺失参数、工作空间安装脚本缺失、覆盖层加载失败、找不到 `ros2` 或 `chuyun_bringup` 的失败分支，以及模拟 `ros2` 测试（默认 `~/leap_ros_ws`、`LEAP_ROS_WS`/`--ws` 覆盖、带空格路径、正确 launch 参数、退出码透传）；**尚未用该封装脚本实机启动 bringup**。新版 `start_leap_mapping.sh` 与 `start_leap_nav2.sh` 在 WSL 中通过 `bash -n`、帮助/打印核对并设置可执行权限，在**临时隔离 tmux socket 与 mock `ros2`/`fuser`** 下通过 14 组隔离行为回归（两脚本参数与帮助、Nav2 默认/位置/含空格/环境变量地图、三窗口名称与命令、默认重建、`--no-replace` 保护、预检失败不杀旧会话、缺地图/串口错误、清理本次会话等）；测试不接触真实串口或真实 ROS 栈，**尚未用任一封装整套实机启动**，更不能证明真实 Nav2 健康。`start_rviz2.sh` 在 WSL 中通过 `bash -n`、帮助、可执行权限；初版 AMENT 精确匹配误报已修复，修复后用仅替换最后 `exec` 行的副本在真实 WSL 环境预检到启动边界，并在隔离模拟 ROS/RViz2（含包级 `AMENT_PREFIX_PATH`）下通过 77 项回归断言（默认/覆盖工作空间、含空格路径、参数透传、退出码及失败分支）；**2027-01-01 晚间已实机通过该封装正常显示 RobotModel 并用于建图**；参数透传、关闭流程与完整地图画面质量的单独验收未归档。手动 `ros2 launch` 的实机结果见上文。`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍只有本地/模拟验证，尚未完成整套实车冷启动走查；Ubuntu 启动脚本尚未在资源管理器双击和真实交互窗口里人工走查。

## 当前环境快照

| 项目 | 当前信息 |
| --- | --- |
| 工作区 | 本仓库目录（不记录本机绝对路径） |
| 小车 | 出云科技 LEAP ROS 2 标准版套件（不带图传） |
| 上位机 | Redmi Book 14（i5-12500H、16 GB），Windows 11 + WSL2；独立主机未购买 |
| WSL 发行版 | `Ubuntu-24.04` |
| Ubuntu 终端入口 | `scripts/start_ubuntu.bat`（默认 `Ubuntu-24.04`；已在本机 WSL 实测） |
| Ubuntu 收尾入口 | `scripts/stop_ubuntu.bat`（默认 `Ubuntu-24.04`；确认后仅 `wsl --terminate` 指定发行版；47 项隔离模拟及不存在发行版真实错误路径，未对真实 Ubuntu 执行终止；不是停车或急停） |
| Ubuntu | 24.04.3 LTS（noble） |
| WSL 用户 | 本地创建，不写入仓库 |
| ROS 2 | Jazzy |
| micro-ROS 工作空间 | `~/microros_ws` |
| 机器人工作空间 | `~/leap_ros_ws`（已拉取；已构建 `leap_interfaces`、`chuyun_description`、`chuyun_bringup` 及依赖 `chuyun_joy`、`chuyun_joy_teleop`；2027-01-01 又构建 `chuyun_navigation2`。当前部署副本的建图 launch 已处理 `/root/slam_ws` 硬编码检查，上游源码/补丁 diff 未归档） |
| Agent 启动方式 | `scripts/start_agent.sh`；手动回退到源码编译后的 `ros2 run micro_ros_agent ...` |
| bringup 快捷入口 | `scripts/start_leap_bringup.sh`（默认 `~/leap_ros_ws`，支持 `--ws`/`LEAP_ROS_WS`；本地错误分支与模拟验证，尚未用该封装实机启动） |
| SLAM 一键启动栈 | `scripts/start_leap_mapping.sh`（旧 `start_leap_stack.sh` 更名；WSL tmux 三窗口 Agent/bringup/mapping；同名会话默认重建、`--no-replace` 保护旧会话，预检先于会话处理；支持 `--print` 等。14 组隔离行为回归通过，尚未整套实车走查；本机已有 tmux 3.4） |
| Nav2 一键启动栈 | `scripts/start_leap_nav2.sh`（WSL tmux 三窗口 Agent/bringup/nav2；默认加载 `~/physical-ai-lab/maps/leap_lab_v1.yaml`，地图可用位置参数、`--map` 或 `LEAP_MAP_YAML` 覆盖；同名会话默认重建、`--no-replace` 保护旧会话，`--print` 仅打印；14 组隔离行为回归通过，**未启动真实 Nav2、未实车验证**） |
| USB 转发 | `scripts/attach_leap_usb.bat`（默认 WSL）；手动回退到 usbipd-win，进入 WSL 后为 `/dev/ttyUSB0` |
| 串口参数 | `/dev/ttyUSB0`，921600 baud |
| 电池 | 状态脚本默认读取 `/battery_state`（BatteryState）；实车数据待确认 |
| bringup、TF 与状态估计 | `chuyun_bringup` 已实机启动；预置 EKF 融合轮式里程计 + IMU，发布约 29 Hz 的 `odom → base_footprint`；`view_frames` 已见完整树，RViz2 RobotModel/TF 已验证 |
| `/odom` | `echo --once` 有 pose/twist，`frame_id: odom`、`child_frame_id: base_link`；具体发布节点、频率与漂移未量化 |
| 激光雷达 `/scan` | 存在并约 10 Hz，`frame_id: laser_frame`，角度约 `0.0–6.2657`、增量约 `0.01745`、量程约 `0.02–12.0`；节点按 ±30° 前向扇形触发，实车障碍试验确认雷达前方角度对齐；型号/接口/供电/外参、角度映射误差及 5 分钟稳定性待补 |
| IMU | 预置 EKF 配置以轮式里程计 + IMU 为输入；`/imu` 独立实际数据、频率、型号、安装方向/轴向尚未单独归档 |
| RViz2 | `scripts/start_rviz2.sh` 重新加载并校验环境后前台启动；2027-01-01 晚间已**实机经封装正常显示 RobotModel** 并用于建图。`config/leap_slam.rviz` 已保存（Fixed Frame `map`、Frame Rate 10、RobotModel/TF/Map/LaserScan、Map Transient Local/Reliable、LaserScan Reliable）；早期同显 RobotModel 与 TF 偶现“管子”，根因未确认，WSL2 软件渲染负载需注意 |
| 低速键盘遥控 | `scripts/start_teleop.sh` 重新加载环境并在前台启动 `teleop_twist_keyboard`，默认 `speed=0.15`、`turn=0.5`，支持 `--speed`、`--turn`、`--ws` 与环境变量覆盖；WSL 语法/帮助/包可见性及 69 项隔离模拟通过，**尚未实车验证**。节点启动后持续按键会持续发布，按 `k`/空格停稳再 `Ctrl+C`；不清理其他发布源 |
| 最小避障实验节点 | `experiments/01-leap-ros2/obstacle_stop.py`：±30°、30 cm 内以 `-0.10 m/s` 后退并刷新 0.5 秒窗口，障碍移开后归零；实车确认后退、方向、停止与雷达前向对齐。硬编码、无后向保护/独立丢失 watchdog，量化与重复证据待补 |
| SLAM 建图 | 2027-01-01 已编译 `chuyun_navigation2`、处理 launch 的 `/root/slam_ws` 硬编码并调低 slam_toolbox 阈值；实车低速走完一圈并回环，地图随移动更新。`maps/leap_lab_v1.{pgm,yaml}`（trinary、0.050 m/px、126×186）与 `config/leap_slam.rviz` 已保存并经文件/配置核对；上游补丁 diff/原始日志、重载/定位一致性、重复建图、质量/资源量化未验收，M1.6 进行中 |
| EKF 对比 / Nav2 | 预置 EKF 已运行但未做对比实验；**Nav2 尚未启动验证，M1.7 未验收**。早期 `odom` TF 阻塞已解除，SLAM 已跑通并保存过一次地图；下一步 P3：停 mapping，加载已保存地图启动 Nav2，再发 `2D Goal Pose` 记录路径/代价地图/恢复与失败模式 |

## 待确认的问题

- `/odom` 的具体发布节点、持续频率、原始里程计漂移，以及预置 EKF 的输入/输出 topic、参数与融合效果是什么？`echo --once` 已确认 pose/twist 与 frame 字段，但不能据此完成 M1.5 对比实验。
- `move.sh` 的实际持续时间、位移、响应时延、不同地面/电量下的表现，以及发布失败、被中断或补零失败时实车是否安全停车？基本动作和停车已验证，这些定量与故障边界仍待测。
- `attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 在实车冷启动时是否全部符合预期？重点确认非管理员用户 UAC bind 路径、默认 WSL 转发、Agent 实际连接以及电池数据。`start_ubuntu.bat` 仍需补资源管理器双击和真实交互窗口人工走查。`start_leap_bringup.sh` 尚未用该封装实机启动，需走查启动、`Ctrl+C` 退出和与手动命令的等价性；`start_leap_mapping.sh` 改名后的默认重建及 `--no-replace` 分支也仍需实车走查；`start_leap_nav2.sh` 尚未验证真实启动或地图加载。`start_rviz2.sh` 已实机经封装显示 RobotModel，参数透传、关闭流程与完整地图画面质量的单独记录仍待补。
- `/battery_state` 在实车上是否持续发布？`percentage` / `voltage` 是否有效？刷新周期和低电量表现如何？
- 激光雷达的具体型号、接口（USB / 串口 / 其他）、供电方式、安装外参是什么？`/scan` 已实测约 10 Hz，`obstacle_stop.py` 已按 ±30° 前向触发并确认方向对齐，晚间 SLAM/RViz2 也使用扫描并完成一次建图；原始数组、角度映射误差、至少 5 分钟的持续稳定性及完整 LaserScan 可视化效果/量化仍未验收。
- `obstacle_stop.py` 在测试速度/地面/电量下的检测到发布零速度延迟、实际刹停距离、障碍移开后的停止延迟、后退总位移、重复成功率和误/漏触发率是多少？当前只有三条样例距离日志和定性行为结论，不能从硬编码时长/速度推算实测刹停距离。
- `obstacle_stop.py` 在 `/scan` 延迟、停止或只有无效读数，以及车后出现障碍时会怎样？代码没有独立扫描丢失告警/watchdog 或后向检测；中止、SIGKILL、DDS/供电失效时也只承诺尽力补零，需故障演练或改造后再评价安全边界。
- SLAM 硬编码检查被去除后，当前源码副本究竟在何处、安装副本的补丁完整 diff 是什么、从干净 clone 重建后是否重现同样错误、上游是否已修复？目前只归档了报错文本、处理方向和当前可启动的结果，不能假设重构建后补丁自动保留。
- 已保存的 `maps/leap_lab_v1` 对完整环境的覆盖、分辨率/尺寸/占用是否合理、有无明显漂移/重影或回环错误？低速一圈能出图已确认，但“走一圈所需时间/速度/地面/光照/障碍条件”和地图质量指标、重复建图一致性仍需记录后才能评价 M1.6 全部过关。
- 重启后已保存地图能否由 `map_server`/Nav2 加载、初始定位与 YAML 路径是否正确、与建图结果是否一致？本次只保存并核对了文件与配置，尚未执行重载；实际 `map_saver_cli`/Nav2 launch 参数与原始保存命令需现场确认或由交接补充，不编造已验证命令。
- `start_leap_mapping.sh` 在真实 WSL + Agent + bringup + mapping 上一次性启动是否稳定？三窗口日志、Agent 连接时序、缺串口权限/占用、已有旧节点或其它 tmux 会话、`Ctrl+C`/`kill-session` 后进程退出和串口释放、第二次运行是否按预期重建、`--no-replace` 是否保留旧会话都仍需实车走查。当前 14 组均是隔离行为回归，不证明真实导航栈健康；`start_leap_nav2.sh` 能否真正加载已保存地图并启动 Nav2 也尚未验证。
- `start_teleop.sh` 在实车上的方向、速度、停车、持续按键和异常退出是否安全可控？目前只做静态、真实 WSL 包检查与隔离模拟，尚未实车验证。`stop_ubuntu.bat` 的交互窗口、强制终止后进程/挂载清理，以及误操作/无保存导致任务丢失的风险，仍需保存工作后人工走查；它不会代替安全停车。
- IMU 的具体型号、接口和 ROS 2 发布方式是什么？`/imu` 是否有持续有效数据，安装方向、坐标轴和量纲如何约定？预置 EKF 以 IMU 为输入不等于这些项目已验收。
- RViz2 同时显示 RobotModel 与 TF 时短暂变成“管子”，是否确由渲染刷新/资源竞争引起？目前只有观察与推测，需要时可设 Frame Rate 10–15、关掉不必要显示项，并记录是否可重复及其对 CPU/渲染负载的影响。
- 小车实机低速测试的安全速度和最大速度是多少？从发零速度到实际停车的表现如何？
- 当前 Windows 主机是否满足后续 LeRobot 训练需求？是否已有可用 GPU？
- WSL2 在运行 `chuyun_bringup`、RViz2、Agent 与 `slam_toolbox` 全栈以及后续 Nav2 时是否出现资源竞争、掉帧、建图延迟或实时性问题？目前有 RViz2 负载/发热和显示异常线索，SLAM 全栈资源使用尚未测量，需用数据判断，不靠猜测。
- 后续采购预算和可投入时间：SO-101 套件、LeRobot 环境、独立主机、显卡的优先级如何？

## 风险与注意事项

- **残留速度**：上一次 `/cmd_vel` 或一个未关闭的 publisher 都可能让车在重新上电后运动。启动后先发零速度；清场时先处理旧 publisher，再做测试。`obstacle_stop.py` 每次运行都会成为持续发布 `/cmd_vel` 的节点（无触发时每 0.1 秒发零），不要在测试结束后让它与 `move.sh`、手柄遥操或旧发布源并存。
- **关闭 Ubuntu 不是急停**：`scripts/stop_ubuntu.bat` 仅强制终止指定 WSL 发行版，可能丢失未保存工作，不会先发零速度、停止电机或确认小车停稳。先按安全收尾流程停车、结束速度源并保存；异常运动先物理断电。`scripts/start_teleop.sh` 启动后就是持续速度源之一，只在清场并确认单源后使用，持续按键会持续移动，先停稳再退出。
- **脚本不是自动清场**：`scripts/start_agent.sh` 只处理 Agent，不会清理 `/cmd_vel` publisher；`check_leap_status.sh` 只读，也不会自动停车。`start_leap_bringup.sh` 只加载环境并启动 bringup，自身不发布速度、也不会处理旧节点；bringup 内含手柄遥操节点，仍须先确认无旧速度残留和重复发布者。`start_rviz2.sh` 只重新加载/校验环境并启动显示层，不启动或停止 Agent/bringup/SLAM，也不发速度或补零。`move.sh` 只在你显式运行时发布 `/cmd_vel`，结束、发布异常或中断时会尽力补零（补零失败会告警并返回非零），但同样不清理旧 publisher，也不能保证实际停车。每次启动后仍要按 runbook 清场并发零速度。
- **最小避障是反应式后退，不是防撞保证**：`experiments/01-leap-ros2/obstacle_stop.py` 只监测前方 ±30° 的有效测距，阈值/速度/窗口硬编码为 30 cm/±30°、`-0.10 m/s`、0.5 秒。障碍存在会不断刷新窗口并持续后退，车后没有检测；无有效前向读数时直接返回，没有独立扫描丢失告警/watchdog。先架空或确保低速、软障碍、车后净空并有可立即操作的断电手段；不要依赖它替代物理急停。`Ctrl+C` 的 `finally` 补零只是尽力而为，强杀、系统/供电或通信异常时先物理断电再排查。
- **实车存图不等于建图验收或导航可用**：已保存一次地图并完成一圈/回环，但重载、定位一致性、重复性与质量/资源量化未验收，M1.6 仍进行中，Nav2 尚未启动。实车走图须清场、低速、软障碍且可立即断电，避免同时运行 `obstacle_stop.py`、`move.sh`、手柄等多个速度源；RViz2 帧率保持 10 避免渲染负载拖慢/发热。建图 launch 与阈值调整不是已归档的上游修复，重新构建后要复查，不能据一次成功放弃边界记录。
- **一键 tmux 栈不是安全清理器**：`start_leap_mapping.sh` 与 `start_leap_nav2.sh` 只管理指定同名会话的三个窗口，**默认会先结束同名会话再重建**；启动前先 `tmux ls` 辨认，不确定就停手或改用 `--no-replace`。它们不等待 Agent/bringup/SLAM/Nav2 就绪，不发零速度，也不停止其他终端或其他会话里的旧 Agent、bringup、mapping、Nav2、RViz，也不会停止遥控/避障发布源。启动前确认单套栈并清场；Agent 连接后先 `move.sh stop` 再验证话题/TF，再低速开始。重建/`--replace`/`kill-session` 只结束指定 tmux 会话中的进程，不等同于急停或物理断电；退出 tmux、热插拔 USB 或 WSL 异常后都先确认车是否停稳，再处理残留进程。
- **USB 映射易丢失**：拔插 USB 或重启 WSL 后，日常运行 `scripts/attach_leap_usb.bat` 重新映射；脚本失败时回退到 `usbipd list/attach`。`/dev/ttyUSB0` 不存在时不要反复启动 Agent。
- **不要依赖 `clear`**：它只清屏，不停止进程，也不改变小车的速度。
- **构建位置**：不要在 `/mnt/c` 下编译 ROS 工作空间；在 Linux 主目录操作。
- **链路分层**：ESP32 负责实时反射，上位机负责 ROS 2 决策；排查时先分层，不要一上来重装环境。
- **TF 基线已更新，但别重复发布**：`chuyun_bringup` 已包含 `display.launch.py` 与预置 EKF，运行时会同时提供模型和动态 `odom → base_footprint`。做导航/建图/可视化时保持它运行，不要另外重复启动模型/状态估计或按旧计划自写 TF 节点。`odom → base_footprint` 约 29 Hz、完整树可见是当前事实，但只代表前置关系打通，不等于 SLAM/Nav2 已验收。
- **RViz2 是显示层线索**：需要时从仓库根目录用 `bash scripts/start_rviz2.sh` 在重新加载并校验的环境中启动，避免漏 source 的 `package://` 解析问题；若检查已通过仍报资源失败，再查 URDF/mesh 路径，不能一概归因环境。同时渲染 RobotModel 与 TF 时曾出现“管子”，取消 TF 就恢复；推测与刷新/资源竞争有关，尚未定论。需要时只开 TF、降低 Frame Rate 到 10–15、关闭无必要显示，验证完关闭 RViz2，以减轻 WSL2 软件渲染负载与发热；不要为显示异常先重装 URDF/TF。
- **预置 EKF 已运行不等于 M1.5 已完成**：它能提供动态 TF，但原始里程计与融合结果差异、参数、失败场景未测量；后续验证用数据说话，不把“有 `odom` 变换”当作定位可靠性的证明。
- **WSL2 实时性**：当前够用来做功能验证，但不保证硬实时；预置 EKF、RViz2、Agent 与 `slam_toolbox` 全栈同时运行时需留意 CPU/渲染负载与日志，若后续建图或导航控制抖动明显，按[路线图](ROADMAP.md)的主机触发条件用证据决策。
- **安全**：异常运动先切断小车电源；不要用手阻挡；测试用软质障碍并保持低速。

## 更新规则

- 每次实践结束：更新本文件的“当前焦点 / 下一步 / 待确认的问题”。
- 完成一个里程碑的过关条件：同时更新 [ROADMAP.md](ROADMAP.md) 中的状态和证据链接。
- 新验证的命令/脚本用法：写入[每日 runbook](docs/runbooks/leap-ros2-daily.md)，并注明模拟验证还是实车验证。
- 新增或修改脚本：同步更新 README、每日 runbook 和本文件的验证状态。
- 新发现的故障：写入[故障排查](docs/runbooks/leap-ros2-troubleshooting.md)。
