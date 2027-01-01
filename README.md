# Physical AI Lab

机器人 / 具身智能学习与实践项目。

**目标**：利用软件工程经验切入机器人系统，按“移动机器人 → 机械臂操作 → 移动操作 + 视觉 + VLA”的路径，把物理世界的复杂性变成可运行、可测量、可排查的系统。

**核心原则**：做通最小闭环，再往上叠；先固定流程，再增加能力；每个阶段都要有可验证的产物。

> **当前阶段：路径一 · M1.3 日常操作与安全基线（进行中）＋ M1.4 传感器接入（进行中）＋ M1.6 SLAM 建图（进行中，最小链路已打通）＋ M1.8 最小闭环（基本行为已实车验证）**
>
> 已打通 WSL2 + ROS 2 Jazzy + micro-ROS 链路，`/cmd_vel` 手动运动和 `scripts/move.sh` 的实车点动（前进、后退、左右转、停车）均已验证。`~/leap_ros_ws` 已构建 `chuyun_bringup` 及依赖并启动：预置 EKF 发布 `odom → base_footprint`（约 29 Hz），`view_frames` 已看到完整 TF 树；`/odom` 有 pose/twist 数据，`/scan` 约 10 Hz、`frame_id: laser_frame`。RViz2 的 RobotModel/TF 也已检查。2026-12-29 的最小闭环实验节点 `experiments/01-leap-ros2/obstacle_stop.py` 已把 `/scan` 接到 `/cmd_vel`：前方 ±30°、30 cm 内触发低速后退，障碍移开后停止，实车确认了后退方向、停车行为和雷达前向对齐。
>
> **2027-01-01 SLAM 更新**：已编译 `chuyun_navigation2`，处理了建图 launch 中 `/root/slam_ws/install/slam_toolbox` 的本机硬编码检查，并手动启动 `slam_toolbox_mapping.launch.py`。确认 `/slam_toolbox` 运行，`/map`、`/map_metadata` 等话题发布，`tf2_echo map odom` 观察到 `map → odom`；建图最小链路 `/scan + /odom + TF → slam_toolbox → /map + map → odom` 已打通。新增 `scripts/start_leap_stack.sh` 用 tmux 组织 Agent、bringup、mapping，目前只通过本地模拟验证，尚未用该封装做整套实车走查。
>
> **当前缺口**：M1.6 目前只到节点、话题和 TF 出现；RViz2 实际看地图/低速遥控走图、地图覆盖与质量、保存到 `~/physical-ai-lab/maps/`、重启加载和长期稳定性都未验收，更不能写成 Nav2 已跑通。最小闭环仍是硬编码的反应式后退保护，仅监测正前方、后退时不看车后；可配置阈值、扫描丢失处理、量化时延/刹停距离、重复测试和失败模式验证未完成，M1.8 未全部过关。IMU 独立数据与外参、EKF 对比也未完成。下一步先在 RViz2 查看 `/map` 与 `/scan`，低速遥控走图、保存并重载地图，再进入 Nav2；同时保留最小闭环量化/安全边界及传感器/EKF 待办。
>
> 看当前进度：[STATUS.md](STATUS.md)　·　看完整路线：[ROADMAP.md](ROADMAP.md)　·　看最新记录：[SLAM 建图链路打通](docs/journal/2027-01-01-slam-mapping-link.md)

## 快速入口

| 你要做什么 | 打开这个 |
| --- | --- |
| 今天要启动、测试或关闭小车 | [LEAP ROS 2 每日 runbook](docs/runbooks/leap-ros2-daily.md) |
| 用雷达近场触发后退、障碍移开后停车 | [每日 runbook 第 10 节：最小避障闭环](docs/runbooks/leap-ros2-daily.md) |
| 编译并启动 SLAM、查看 `/map`，或用 tmux 一键拉起 Agent/bringup/mapping | [每日 runbook 第 11 节：SLAM 建图链路](docs/runbooks/leap-ros2-daily.md) |
| 小车不响应、串口缺失、环境异常 | [故障排查](docs/runbooks/leap-ros2-troubleshooting.md) |
| 看现在完成了什么、下一步做什么 | [STATUS.md](STATUS.md) |
| 看三个阶段的进阶规划与过关标准 | [ROADMAP.md](ROADMAP.md) |
| 在新电脑上从零重建 WSL2 / ROS 2 Jazzy / micro-ROS Agent | [新电脑重建手册](docs/setup/rebuild-wsl2-ros2-jazzy.md) |
| 查看环境事实、镜像踩坑和关键约束 | [环境与重建记录](docs/setup/environment.md) |
| 做一次实验并留下记录 | [实验记录模板](docs/templates/session-log.md) |

## 小车启动（最短路径）

> 首次测试、改动固件或控制逻辑后，**先架空车轮**。异常运动时先切断小车电源或按急停，再查软件。
> 清场、安全测试、关机和异常流程见[每日 runbook](docs/runbooks/leap-ros2-daily.md)。

### 日常基础运动流程（5 个脚本）

> `start_ubuntu.bat` 已在本机 WSL 实测；`move.sh` 已在实车验证五个命令的动作方向和停车。`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍为本地/模拟验证，尚未完成整套实车冷启动走查；`move.sh` 的精确位移、时延和长时间稳定性也尚无定量记录。首次在新环境使用仍按每日 runbook 走查。需要启动机器人 bringup（TF、`/odom` 与 `/scan`）时，用下方[快捷脚本](#机器人-bringup完整-tf-与感知2026-12-29-更新)；它已完成本地校验和模拟调用，尚未用该封装实车启动。需要建图时，手动 `ros2 launch` 已打通链路，也可用[SLAM 一键栈脚本](#slam-建图链路2027-01-01-已打通尚未保存重载地图)；后者仅通过本地模拟验证，未作为实车走查的启动方式。需要看 RViz2 模型或地图时，用下方[RViz2 快捷启动脚本](#rviz2-快捷启动本地验证)，避免在未加载工作空间的终端中遇到 `package://` 解析失败。

1. **Windows：启动 Ubuntu（WSL）**

   ```powershell
   scripts\start_ubuntu.bat
   ```

   脚本会启动 WSL 的 `Ubuntu-24.04` 并直接进入仓库根目录。需要时也可传入其他发行版名称（不含空格，详情见 `--help`）；需要多个 WSL 终端时，可在另一个 Windows 终端中再次运行。脚本只负责打开 Ubuntu 终端，不映射 USB、不启动 Agent，也不发送速度命令。已经在 Ubuntu 终端里且已进入仓库根目录时，可从第 2 步开始。

2. **Windows：另开 PowerShell，映射小车 USB 到 WSL**

   保持第 1 步的 Ubuntu 终端打开，接上小车 USB 数据线，另开一个 PowerShell 窗口并进入仓库根目录后运行（也可以在资源管理器中双击）：

   ```powershell
   scripts\attach_leap_usb.bat
   ```

   脚本会自动识别当前已连接的 CH340 / CP210x / USB Serial 设备，在需要时执行 `usbipd bind`（请求管理员权限）并完成 `usbipd attach`。多个串口同时存在时，需显式传入 BUSID：

   ```powershell
   scripts\attach_leap_usb.bat <BUSID>
   ```

   出现“已确认: 设备已转发到默认 WSL”后再进入下一步。脚本只完成 USB 映射，不会启动 Agent。它默认转发到**默认 WSL 发行版**；当前环境是 `Ubuntu-24.04`，可用 `wsl -l -v` 确认。

3. **WSL 终端 A：启动 micro-ROS Agent**

   切回第 1 步打开的 WSL 终端 A（已在仓库根目录），运行：

   ```bash
   bash scripts/start_agent.sh
   ```

   第 1 步的脚本已定位到仓库根目录；若从其他 WSL 终端开始，可先进入该目录（Windows 盘上的仓库可用 `/mnt/<盘符>/.../physical-ai-lab` 访问）。脚本会识别唯一的 `/dev/ttyUSB*` 或 `/dev/ttyACM*`，检查旧 Agent，加载 ROS 2 Jazzy 和 `~/microros_ws`，然后在前台启动 Agent。等待日志出现 `session established` / `participant created`。若已有旧 Agent，可加 `--replace` 让脚本结束它。

4. **WSL 终端 B：查看状态和电量**

   另开一个 WSL 终端 B（可在另一个 Windows 终端中再次运行 `scripts\start_ubuntu.bat`），进入仓库根目录后运行：

   ```bash
   bash scripts/check_leap_status.sh
   ```

   脚本只读显示串口、Agent、残留的 `/cmd_vel` 命令行发布进程、电池（默认 `/battery_state`）、`/odom` 速度、话题和节点。它不会发送速度命令，也不会自动停车。

5. **WSL 终端 B：先发零速度，再按需短时点动**

   确认状态后先发送零速度（例如 `bash scripts/move.sh stop`）。确认车轮已架空，或场地、速度和断电条件都安全后，可用快捷脚本低速点动：

   ```bash
   bash scripts/move.sh forward 0.5
   bash scripts/move.sh backward 0.5
   bash scripts/move.sh left 0.5
   bash scripts/move.sh right 0.5
   bash scripts/move.sh stop
   ```

   省略命令时等同 `stop`；运动命令省略时长时默认 `0.5` 秒，默认线速度 `0.2` m/s、角速度 `1.0` rad/s、发布频率 `10` Hz。可用 `LINEAR_SPEED`、`ANGULAR_SPEED`、`RATE` 临时覆盖，例如 `LINEAR_SPEED=0.1 bash scripts/move.sh forward 1.0`。完整用法、参数范围和上限见 `bash scripts/move.sh --help` 与[每日 runbook 第 7 节](docs/runbooks/leap-ros2-daily.md)。

   2026-12-26 实车验证：`forward`、`backward`、`left`、`right`、`stop` 均已按预期动作并可停车；定量位移、时延与长时间稳定性尚未记录。改动脚本或首次在新环境使用时仍先架空车轮。

   前面的连接和状态脚本刻意不自动发速度；`move.sh` 只在你显式运行时发布 `/cmd_vel`，不负责清理旧 publisher。它会在运动结束、发布失败或中断时尽力补发零速度，补零失败会报错并返回非零；软件补零不能替代物理断电。小车“上电就走”通常是上一次 `/cmd_vel` 的残留速度，仍应先清场，不要用新的运动命令去覆盖未知状态。

电池信息由固件发布到 `/battery_state`（`sensor_msgs/msg/BatteryState`）。状态脚本显示电量百分比、电压、电源状态和健康状态，电量不高于 20% 时给出警告。若没有数据，先确认 Agent 已连接且该话题存在；话题名不同可用 `--battery-topic <话题>` 指定。

需要理解每个环节或脚本失败时，按[每日 runbook](docs/runbooks/leap-ros2-daily.md)执行手动流程：清场 → 开 WSL → `usbipd list/attach` → 确认串口 → 启动 Agent → 发零速度 → 测试。

### 机器人 bringup、完整 TF 与感知（2026-12-29 更新）

2026-12-26 拉取 `~/leap_ros_ws` 后，先编译了 `leap_interfaces`、`chuyun_description`，只启动描述包时 RViz2 模型可见，但 TF 根节点是 `base_footprint`，没有动态 `odom` 关系，早期 Nav2 试跑因此报等待 `base_link → odom` 超时或找不到 `odom`。2026-12-29 在同一工作空间继续构建 bringup 及其依赖（`chuyun_joy`、`chuyun_joy_teleop`），并实际启动。

2026-12-29 新增快捷封装，在仓库根目录的 WSL 终端执行：

```bash
bash scripts/start_leap_bringup.sh
```

脚本加载 `/opt/ros/jazzy/setup.bash` 与 `$HOME/leap_ros_ws/install/setup.bash`，确认 `chuyun_bringup` 包可见后，用 `exec ros2 launch chuyun_bringup chuyun_bringup.launch.py` 在前台启动。默认工作空间是 `~/leap_ros_ws`，可用 `--ws <目录>` 或 `LEAP_ROS_WS` 覆盖；`bash scripts/start_leap_bringup.sh --help` 可查看帮助。保持该终端运行，按 `Ctrl+C` 停止。脚本只检查安装、加载环境并启动 bringup：**不映射 USB、不启动 micro-ROS Agent、自身不调用 `ros2 topic pub`，也不会清理旧节点**；bringup 内含手柄遥操节点，仍须先清场并确认没有旧的 `/cmd_vel` 残留或重复发布者。该封装已通过 `bash -n`、参数与缺失安装/加载失败/缺包等错误分支以及模拟 `ros2` 调用验证，尚未用该封装脚本做实车启动走查。

下方保留手动构建、加载与启动命令，作为等价操作和排障回退：

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
colcon build --packages-up-to chuyun_bringup
source install/setup.bash
ros2 launch chuyun_bringup chuyun_bringup.launch.py
```

`chuyun_bringup.launch.py` 包含 `display.launch.py`（URDF / `robot_state_publisher`）、`ekf_input_adapter`（传感器协方差）、`ekf_filter_node`（`robot_localization` 融合轮式里程计与 IMU）以及 `gamepad_node` / `joy_teleop_node`。无手柄时会出现重连，但不影响核心 TF。它是当前底盘、状态估计和 TF 的核心，做导航、建图或可视化时应保持运行；不要再单独启动一套重复的描述/状态估计或自写 TF 节点。

**当前已实机确认的结果：**

- `ros2 run tf2_tools view_frames` 已看到完整树：`odom → base_footprint → base_link → 左右轮、laser_frame、imu_link、camera_link、ultrasonic_link、battery_link、chassis_link、controller_link、drive_wheels_link、caster_link、tt_motor_link`。其中 EKF 发布的 `odom → base_footprint` 约 29 Hz。
- `ros2 topic echo /odom --once` 有输出，`frame_id: odom`、`child_frame_id: base_link`，pose/twist 有数据。这是消息头字段；TF 中 `odom` 到 `base_link` 经 `base_footprint` 连通。
- `/scan` 存在，交接报告频率稳定在约 10 Hz、数据正常；`echo --once` 给出 `frame_id: laser_frame`、`angle_min: 0.0`、`angle_max: ~6.2657`、`angle_increment: ~0.01745`、`range_min: ~0.02`、`range_max: 12.0`。
- RViz2 的 Fixed Frame 设为 `odom` 后，RobotModel 与 TF 可添加，RobotModel 状态正常。添加 TF 时模型一度变成“管子”，取消勾选 TF 后恢复。交接推测为 RViz2 同时渲染的刷新/资源竞争，根因尚未通过性能数据确认；不影响已确认的 TF 数据。需要时只开 TF、把 Frame Rate 调到 10–15、关闭不必要显示项，验证完可关闭 RViz2，减轻 WSL2 软件渲染负载与发热。

**边界与下一步：** 上游预置 EKF 已运行，`/odom` 与 `/scan` 首次实测已有结果，早期 `odom` TF 阻塞已解除；随后最小闭环已获得实车基本验证，见下一节。2027-01-01 又在此前提前打通 SLAM mapping 最小链路，见下文 SLAM 一节；地图质量、保存/重载、正式 Nav2，以及 IMU `/imu` 独立数据、安装外参与两传感器 5 分钟稳定验收仍需补证据。完整启动/验证命令、RViz2 观察及未归档项见[每日 runbook 第 9 节](docs/runbooks/leap-ros2-daily.md)和[本次实验记录](docs/journal/2026-12-29-bringup-tf-odom-scan.md)。

### 最小避障闭环（2026-12-29 实车基本验证）

保持 Agent 和 `chuyun_bringup` 运行，在仓库根目录的另一个 WSL 终端执行：

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
python3 experiments/01-leap-ros2/obstacle_stop.py
```

节点以 `BEST_EFFORT` 订阅 `/scan`，只检查正前方 ±30° 的有效测距。最小距离小于 30 cm 时，以 10 Hz 持续发布 `/cmd_vel`：障碍存在期间后退速度为 `-0.10 m/s`，并不断刷新 0.5 秒后退窗口；窗口到期且没有新触发时发布全零速度。它只负责近场后退保护，不包含前进、转向或规划。2026-12-29 交接实测确认：小车在后退、方向正确、障碍移开后停止，雷达前方角度对齐。

**不要把这次基本验证当作安全认证。** 节点参数目前硬编码，只监测前向，后退时车后没有保护；没有独立的 `/scan` 丢失告警或 watchdog，持续有障碍会持续刷新窗口（0.5 秒不是总时长上限）。收到 `Ctrl+C` 后才尽力补一次零速度，进程被强杀或通信/供电异常时不能保证停车，异常先物理断电。运行时不要同时开 `move.sh`、手柄遥操或其他 `/cmd_vel` 发布源。完整行为、示例日志、待补的量测与失败模式见[每日 runbook 第 10 节](docs/runbooks/leap-ros2-daily.md)和[本次实验记录](docs/journal/2026-12-29-obstacle-stop-minimal-loop.md)。

### SLAM 建图链路（2027-01-01 已打通，尚未保存/重载地图）

保持 Agent 与 `chuyun_bringup` 运行，先编译导航包并加载覆盖层：

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
source install/setup.bash
colcon build --packages-select chuyun_navigation2
source install/setup.bash
```

然后启动建图：

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 launch chuyun_navigation2 slam_toolbox_mapping.launch.py
```

**本机路径兼容修复**：直接启动若报 `RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash`，是上游建图 launch 硬编码要求 `slam_toolbox` 安装前缀为 `/root/slam_ws/install/slam_toolbox`。本机处理是删除/注释当前工作空间中的检查（改 `install` 副本，或改源码后重新 `colcon build`）；当前部署副本已按此启动，但上游源码是否已修、补丁 diff 和干净重建后的重现情况尚未归档，新环境仍需检查。具体命令、定位与边界见[每日 runbook 第 11 节](docs/runbooks/leap-ros2-daily.md)、[故障排查第 19 条](docs/runbooks/leap-ros2-troubleshooting.md)和 [SLAM 建图记录](docs/journal/2027-01-01-slam-mapping-link.md)。

**已实机确认**：`/slam_toolbox` 节点运行；话题含 `/map`、`/map_metadata`、`/odom`、`/odom/ekf_input`、`/odometry/filtered`、`/scan`、`/slam_toolbox/scan_visualization`；`ros2 run tf2_ros tf2_echo map odom` 已观察到 `map → odom`。这只打通了建图数据链路，不等于建图质量、地图保存重载或 Nav2 完成。

**一键启动（仅本地模拟验证）**：若 WSL 中还没有 tmux，先 `sudo apt install -y tmux`，再从仓库根目录运行：

```bash
bash scripts/start_leap_stack.sh
tmux attach -t leap        # Ctrl+b 然后 n / p 切换窗口
tmux kill-session -t leap  # 结束本次 tmux 会话
```

脚本用 `agent`、`bringup`、`mapping` 三个 tmux 窗口依次启动 Agent、`chuyun_bringup` 与 `slam_toolbox_mapping.launch.py`；默认 `/dev/ttyUSB0`、`921600` baud、会话 `leap`，可用 `--dev`、`--baud`、`--session`、`--replace` 或对应环境变量调整。同名会话已存在时默认拒绝覆盖；`--replace` **只结束指定同名 tmux 会话**，不会停止其他终端中的旧节点，不代表小车已停车。脚本不会发零速度，也不等待进程健康就绪；启动后须 `tmux attach -t leap` 查看三个窗口日志，再用 `move.sh stop` 补零并确认 `/scan`、`/odom`、TF 与 `map → odom`，确保没有额外 `/cmd_vel` 发布源。不想装 tmux 可用 `bash scripts/start_leap_stack.sh --print` 只打印三个终端的手动命令（不检查环境、不启动进程）。详细选项见 `bash scripts/start_leap_stack.sh --help`。该封装通过语法、参数/失败分支与隔离 tmux/模拟 ROS 命令的本地测试（58 项），**尚未实机整套启动**，无原始实车封装日志。

**看图和下一步**：RViz2 的 Fixed Frame 用 `map`，Map 的 QoS 用 `Transient Local`，LaserScan 用 `Best Effort`。在清场、低速、软障碍、可立即物理断电的前提下遥控走一圈，观察地图覆盖与闭环；随后将地图保存到 `~/physical-ai-lab/maps/` 并重新加载验证，再进入 Nav2。保存、重载与实际走图结果尚未归档；WSL2 下 RViz2 验证完可关闭，减轻渲染发热。

### RViz2 快捷启动（本地验证）

需要查看 RobotModel/TF 或 SLAM 地图时，**先确保已启动 bringup，需要建图时也启动 SLAM mapping**，再在仓库根目录的 WSL 终端运行：

```bash
bash scripts/start_rviz2.sh

# 其余参数原样传给 rviz2；例如使用自己的配置或先把 Fixed Frame 设为 map
bash scripts/start_rviz2.sh -d ~/my.rviz
bash scripts/start_rviz2.sh -f map
```

脚本每次都重新加载 `/opt/ros/jazzy/setup.bash` 与 `~/leap_ros_ws/install/setup.bash`，再确认 `ROS_DISTRO` 为 `jazzy`、`ros2`/`rviz2` 可找到、`ros2 pkg prefix rviz2` 成功、`ros2 pkg prefix chuyun_description` 解析出的前缀位于所选工作空间的 `install` 下，最后才在前台 `exec rviz2`。`AMENT_PREFIX_PATH` 只打印作诊断，不再要求包含裸的 `install` 根目录（colcon 通常列出 `install/<包名>` 等包级前缀）。这样不依赖之前终端里残留的环境，可避免因漏加载工作空间导致的 `package://` 解析失败。默认工作空间可用 `--ws <目录>`（优先）或 `LEAP_ROS_WS` 覆盖；`bash scripts/start_rviz2.sh --help` 看封装帮助，若要传 RViz2 自己的 `--help` 或其他冲突参数，用 `--` 停止封装选项解析，例如 `bash scripts/start_rviz2.sh -- --help`。

脚本只负责加载、校验环境并启动可视化：**不启动 micro-ROS Agent、bringup 或 SLAM，不发速度命令，也不会清理其他节点**；Fixed Frame、QoS 和显示项仍按[每日 runbook 第 9.4、11.4 节](docs/runbooks/leap-ros2-daily.md)设置，验证完及时关闭以减轻 WSL2 软件渲染负载。该脚本已通过 `bash -n`、可执行检查、帮助；初版 AMENT 精确匹配误报已修复，修复后用仅替换最后 `exec` 行的副本在真实 WSL 环境预检到启动边界，隔离模拟 ROS/RViz2（含包级 `AMENT_PREFIX_PATH`）的 77 项回归断言通过（覆盖两层 source、默认与覆盖工作空间、含空格路径、参数与退出码透传、环境/包缺失或错误 overlay）。**尚未通过该封装真实打开 RViz2 窗口，实际 GUI 显示/加载与地图画面仍待实车走查**，详见 [STATUS.md](STATUS.md) 与[故障排查第 21 条](docs/runbooks/leap-ros2-troubleshooting.md)。

## 项目地图

```text
physical-ai-lab/
├── README.md                         # 入口与最短操作路径
├── ROADMAP.md                        # 三阶段路线、里程碑与过关标准
├── STATUS.md                         # 当前进度、环境、下一步和待确认问题
├── scripts/
│   ├── start_ubuntu.bat              # Windows：启动 Ubuntu（WSL）并进入仓库根目录
│   ├── attach_leap_usb.bat           # Windows：映射小车 USB 到默认 WSL
│   ├── start_agent.sh                # WSL：检查串口并启动 micro-ROS Agent
│   ├── start_leap_bringup.sh         # WSL：加载 ROS 2 与 leap_ros_ws，前台启动 chuyun_bringup
│   ├── start_leap_stack.sh           # WSL：tmux 启动 Agent、bringup、SLAM mapping（本地模拟验证）
│   ├── start_rviz2.sh                # WSL：重新加载并校验 ROS 2/leap_ros_ws 环境，前台启动 RViz2（本地模拟验证）
│   ├── check_leap_status.sh          # WSL：只读查看串口、Agent、话题与电池
│   └── move.sh                       # WSL：限时发布 /cmd_vel 快捷点动并尝试补零
├── experiments/
│   └── 01-leap-ros2/
│       └── obstacle_stop.py          # /scan 前向近场触发 /cmd_vel 后退，障碍移开后停车
├── docs/
│   ├── runbooks/
│   │   ├── leap-ros2-daily.md        # 小车的完整每日操作流程
│   │   └── leap-ros2-troubleshooting.md
│   ├── setup/
│   │   ├── rebuild-wsl2-ros2-jazzy.md # 新电脑从零重建上位机环境
│   │   └── environment.md            # WSL / ROS 2 / micro-ROS 环境记录
│   ├── journal/
│   │   ├── README.md                 # 实验记录索引
│   │   ├── 2026-12-26-first-motion-and-static-tf.md # 实车点动与静态 TF 记录
│   │   ├── 2026-12-29-bringup-tf-odom-scan.md       # bringup、完整 TF 与感知链路记录
│   │   ├── 2026-12-29-obstacle-stop-minimal-loop.md # 最小避障闭环实车基本验证
│   │   └── 2027-01-01-slam-mapping-link.md          # SLAM 建图链路与路径兼容修复记录
│   └── templates/
│       └── session-log.md            # 实验与踩坑记录模板
├── .gitattributes
└── .gitignore
```

本仓库保存**计划、决策、操作手册和实验结论**。ROS 工作空间位于 WSL 的 `~/microros_ws`（micro-ROS Agent）和 `~/leap_ros_ws`（机器人描述、bringup、状态估计与导航等工作空间），它们不是本项目的一部分，避免把构建产物和文档混在一起。当前 `~/leap_ros_ws` 已构建 `leap_interfaces`、`chuyun_description`、`chuyun_bringup` 及其依赖 `chuyun_joy`、`chuyun_joy_teleop`，2027-01-01 又构建了 `chuyun_navigation2`；当前部署副本的建图 launch 已处理硬编码检查，但补丁未归档为上游 patch。其余上游包未逐一验证，上游 commit 与原始构建日志尚未归档。

## 维护约定

1. 每次实际动手前，先按[日常脚本](#小车启动最短路径)开始；需要理解每一步或脚本失败时，从[每日 runbook](docs/runbooks/leap-ros2-daily.md)开始。跑通了就把结果记到[实验记录模板](docs/templates/session-log.md)里。
2. 完成一个里程碑的**过关条件**后，更新 [ROADMAP.md](ROADMAP.md) 和 [STATUS.md](STATUS.md)，并附上脱敏后的命令、日志、指标或照片等证据。
3. 只有实际验证过的命令才写成“已验证步骤”；模拟验证或尚未实车验证的内容必须明确标注验证范围。排障中发现的新原因写进[故障排查](docs/runbooks/leap-ros2-troubleshooting.md)，不要只留在终端历史里。
4. 不要用“感觉差不多了”作为进入下一阶段的标准；没有通过过关条件就留在当前里程碑。
5. 提交前按下面的“公开仓库卫生”检查；不确定是否敏感的内容，默认不要进仓库。

## 公开仓库卫生

**本仓库是公开的。** 不要把以下内容提交进来：

- 密码、token、API key、私钥、证书、`id_rsa` 等凭据。
- 真实用户名、主机名、本机绝对路径、内网 IP、MAC 地址、Wi-Fi 名称或密钥。
- 设备序列号，以及 `usbipd list`、日志、截图里可能出现的其他标识信息。
- 未脱敏的终端日志、ROS bag、照片或录屏；其中可能包含用户名、主机名、摄像头画面或室内环境。

约定：

- 命令里用占位符：`<WSL_USER>`、`<BUSID>`、`<镜像目录>`、`<安装目录>`。
- 示例路径只表示结构，例如 `~/microros_ws`，不要照抄某台机器的真实目录。
- 原始证据先放在未跟踪的本地目录；只提交裁剪或脱敏后的结论。
- Git 提交身份不要使用真实邮箱，建议使用 GitHub noreply 或项目专用邮箱。
- 提交前看一眼 `git diff --cached`；若发现敏感内容，先清理工作区，再清理 Git 历史。

## 安全底线

- 先用架空轮子确认方向、速度和停车，再落地测试。
- `obstacle_stop.py` 只监测前方 ±30°，后退时不会检查车后；保持车后净空，且不要把它当作唯一停车或防撞手段。
- 只从低速、小命令开始；不在有人或易损物附近做首次运动测试。
- 任何异常运动：**先切断小车电源**，然后才排查 Agent、Topic 和残留进程。
- 结束测试前先发零速度，再关闭 Agent 和小车电源。
- 同时只保留一个 micro-ROS Agent 和一个可信的 `/cmd_vel` 发布源。

## 长期定位

不做纯算法研究路线。核心杠杆是软件工程经验：分布式系统、通信、性能、架构和故障排查。长期聚焦机器人系统软件、中间件、Runtime、仿真评测与可观测性，把物理世界的不确定性抽象成可靠、可观测、可复现的软件系统。
