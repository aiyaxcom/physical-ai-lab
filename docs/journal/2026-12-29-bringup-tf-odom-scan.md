# bringup、完整 TF、/odom 与 /scan：感知链路首次接通

> 记录日期：2026-12-29。依据当天交接的实机结果整理；未提供的原始终端输出、截图、频率原始数据和上游版本不补写。命令中的 `~/` 均代表当前 WSL 用户的 Linux 主目录，不记录真实用户名。
>
> **后续更新**：同日晚些时候，[最小避障闭环实验](2026-12-29-obstacle-stop-minimal-loop.md)的 `obstacle_stop.py` 已实车基本验证前方 ±30°、30 cm 内触发后退、障碍移开后停止与雷达前向对齐；本文保留 bringup/感知接通当时的记录与边界，其中“最小闭环尚未实现”的描述已被该后续实验取代，但量化与完整 M1.8 验收仍未完成。

## 基本信息

- 当前里程碑：路径一 M1.3 日常操作与安全基线（仍进行中）；同时推进 M1.4 传感器接入，并记录 TF 前置任务与 EKF/SLAM/Nav2 的实际边界。
- 本次目标：在基础运动链路已通的前提下，构建并启动 `chuyun_bringup`，确认动态 TF、`/odom` 和 `/scan` 是否真的可用，再用 RViz2 检查模型与坐标关系。
- 预期结果 / 假设：如果上游 `chuyun_bringup` 已包含状态估计和机器人模型，启动后应能提供动态里程计 TF；TF 连通后，再检查传感器数据与可视化。
- 代码或文档版本：本次记录前仓库基线为 `594a07b`（2026-12-26 教程更新已推送）；`~/leap_ros_ws` 的上游 commit、依赖版本、原始构建日志和实际 TF 图文件未归档。

## 环境与准备

- 小车：出云科技 LEAP ROS 2 标准版套件（不带图传）；ESP32 与 micro-ROS 链路此前已连通。
- 上位机：Redmi Book 14，i5-12500H、16 GB，Windows 11 + WSL2；Ubuntu 24.04 + ROS 2 Jazzy，micro-ROS Agent 在 `~/microros_ws`。
- 起点：`/cmd_vel` 可驱动电机，零速度可停车；`scripts/move.sh` 的五个基本命令已在 2026-12-26 实车验证。`~/leap_ros_ws` 已拉取，`leap_interfaces` 和 `chuyun_description` 已编译；当时只启动描述包时，TF 只有 `base_footprint` 以下的静态/模型部分。
- 当次是否逐项记录旧 Agent / publisher 和架空措施：交接未提供；不补写。后续做最小避障闭环时仍需按安全底线使用低速、软质障碍和可立即操作的断电方式。

## 操作步骤

以下是当天交接中实际执行过的步骤摘要。当前可复用的启动、检查和安全边界见[每日 runbook 第 9 节](../runbooks/leap-ros2-daily.md)。

### 1. 构建 `chuyun_bringup` 及依赖

此前已分别编译 `leap_interfaces`、`chuyun_description`。当天在 `~/leap_ros_ws` 加载 ROS 2 后，构建 bringup 及其依赖：

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
colcon build --packages-up-to chuyun_bringup
source install/setup.bash
ros2 pkg list | grep -E "leap_interfaces|chuyun_description|chuyun_bringup|chuyun_joy"
```

- `chuyun_bringup` 依赖 `chuyun_joy`、`chuyun_joy_teleop`；本次用 `--packages-up-to chuyun_bringup` 一次构建 bringup 和所需依赖。
- 交接报告列出的包可见；这条命令是在前两个包已构建后的工作空间增量执行，不等于已验证上游所有包或完成一次干净环境重建。构建耗时、警告和原始日志未提供。

### 2. 启动 bringup

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
source install/setup.bash
ros2 launch chuyun_bringup chuyun_bringup.launch.py
```

交接确认 `chuyun_bringup.launch.py` 包含：

- `display.launch.py`（URDF / `robot_state_publisher`）；
- `ekf_input_adapter`（传感器协方差）；
- `ekf_filter_node`（`robot_localization`，融合轮式里程计与 IMU，发布 `odom → base_footprint`）；
- `gamepad_node` / `joy_teleop_node`（无手柄时会重连，不影响核心 TF）。

`chuyun_bringup` 是当前底盘、状态估计和 TF 的核心。做导航、建图或可视化时保持它运行；它已经包含模型显示链路，不要为同一套状态估计再单独启动重复的模型或自写 TF 发布器。无手柄时的重连日志不代表核心 TF 启动失败。

### 3. 查看完整 TF

在加载了同一 `~/leap_ros_ws` 覆盖层的另一个 WSL 终端：

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 run tf2_tools view_frames
```

当天 `view_frames` 的结果已连成完整树（按交接整理为可读示意，不是原始生成文件）：

```text
odom
└── base_footprint
    └── base_link
        ├── left_wheel_link
        ├── right_wheel_link
        ├── laser_frame
        ├── imu_link
        ├── camera_link
        ├── ultrasonic_link
        ├── battery_link
        ├── chassis_link
        ├── controller_link
        ├── drive_wheels_link
        ├── caster_link
        └── tt_motor_link
```

其中 `odom → base_footprint` 约 29 Hz，交接说明由 `ekf_filter_node` 发布。`view_frames` 原始图文件、所有 TF 边的独立频率测量和抖动数据未归档。

### 4. RViz2 检查模型与 TF

- Fixed Frame 改为 `odom`。
- Add → RobotModel 和 TF 后可显示，RobotModel 的 Status 正常，说明 URDF / mesh 可正常加载。
- 添加 TF 后模型一度显示异常、变成“管子”；取消勾选 TF 后 RobotModel 恢复正常。核心 TF 树仍可由 `view_frames` 查看，交接判断该现象不妨碍功能。

### 5. 检查 `/odom` 和 `/scan`

```bash
ros2 topic echo /odom --once
ros2 topic list | grep scan
ros2 topic hz /scan
ros2 topic echo /scan --once
```

- `/odom`：`echo --once` 有输出，`frame_id: odom`、`child_frame_id: base_link`，pose 和 twist 有数据。这里记录的是消息头字段；TF 中 `odom` 到 `base_link` 的链路经 `base_footprint`，不要把两者混写。该话题的具体发布节点和高频原始数据本次未单独归档。
- `/scan`：`topic list` 可见 `/scan`，交接报告频率稳定在约 10 Hz、数据正常；`echo --once` 得到的字段见下表。原始数组、全量日志和长时间测试数据未提供。

| `/scan` 字段 | 交接值 |
| --- | --- |
| `frame_id` | `laser_frame` |
| `angle_min` | `0.0` |
| `angle_max` | 约 `6.2657` |
| `angle_increment` | 约 `0.01745` |
| `range_min` | 约 `0.02` |
| `range_max` | `12.0` |

## 观察结果

- 构建与可见性：`chuyun_bringup` 及依赖 `chuyun_joy`、`chuyun_joy_teleop` 已构建；交接的包列表检查通过。`leap_interfaces`、`chuyun_description` 的既有构建结果仍有效。
- TF：`odom → base_footprint → base_link → 左右轮及各传感器/底盘 link` 已连通；`odom → base_footprint` 约 29 Hz，由预置 `ekf_filter_node` 提供。2026-12-26 记录的“只有 `base_footprint` 以下的模型树”不再是当前状态。
- `/odom`：有 pose/twist 数据，frame 字段如上；此前“`/odom` 是否有数据”的阻塞问题已得到肯定答复。
- `/scan`：约 10 Hz，`laser_frame`，角度与量程元数据如上；此前“雷达是否发布扫描数据”的问题已得到肯定答复。
- RViz2：RobotModel、TF 显示已实际检查；取消勾选 TF 后“管子”显示消失。没有证据表明 URDF 或核心 TF 树因此损坏，但这不等于已做性能剖析或证明不会再次出现。
- 与预期不一致的地方：同时渲染 RobotModel 与 TF 时出现显示异常，影响可视化体验，并伴随 WSL2 下软件渲染负载/发热风险；交接将其推测为 RViz2 刷新或资源竞争，尚未通过日志、性能指标或最小复现确认根因。
- 是否出现异常运动或安全隐患：交接未报告碰撞或异常运动；本次没有实车最小避障或导航运行验收，不能据此推断紧急停车能力已通过。

## 问题与定位

- 现象：早期完整 Nav2 的 `controller_server` 报 `Timed out waiting for transform from base_link to odom` / `Invalid frame ID "odom" ... frame does not exist`；2026-12-26 仅启动描述包时 TF 根为 `base_footprint`。
- 定位到哪一层：上层 TF/状态估计层缺少 `odom` 关系，而不是 `/cmd_vel` 链路本身失效。上游 bringup 实际包含 `ekf_input_adapter` 和 `ekf_filter_node`，完整启动后即观察到动态变换，因此当前不需要自写 TF 节点。
- 根因及修复：此前只验证了 URDF/静态模型部分，未启动提供状态估计的完整 bringup；本次按实际 launch 内容启动 `chuyun_bringup` 后，预置 EKF 补齐 `odom → base_footprint`。这是当前已验证的解决路径；更早试跑时具体漏了哪条启动命令未归档，不补写成当时事实。
- 已确认与未确认的边界：已确认 TF 树、`/odom` 输出和 `/scan` 首次数据；尚未完成 IMU `/imu` 独立数据/轴向验收、传感器安装外参与前方扇区映射、障碍触发停车闭环、SLAM 建图、Nav2 正式实跑以及完整 EKF 对比实验。启动成功和一次 `echo` 也不等于已通过“两传感器稳定运行 5 分钟”的里程碑过关条件。
- 修复方式（可视化的观察项，非根因定论）：在 RViz2 中只在需要时勾选 TF，降低 Frame Rate 到 10–15，关闭不必要的显示项；验证完可关闭 RViz2，需要时再开，以减少 WSL2 软件渲染负载。根因未定论，因此不把调显示设置等同于修复核心 TF。

## 结论与下一步

- 本次结论：`chuyun_bringup` 已把底盘显示、EKF 状态估计和动态 TF 串起来；完整 TF、`/odom` 数据、`/scan` 数据均已有实机证据。此前“没有动态 TF、Nav2 因此等待 `odom`”的阻塞已解除，但只是解除了这一前置阻塞，不等于完整导航已跑通。
- 是否达到里程碑过关条件：M1.3 仍进行中；M1.4 有部分实机结果（`/scan` 首次数据/频率和完整 TF 可见），但 IMU 数据与两传感器 5 分钟稳定验收仍缺；M1.5 仅有上游预置 EKF 正在运行的事实，尚无原始/融合对比实验，不能标完成；M1.6 SLAM、M1.7 Nav2 正式导航、M1.8 最小避障闭环均未完成。
- 下一步（最多 3 条，按优先级）：
  1. **先做最小安全闭环（M1.8）**：把 `/scan` 的 `laser_frame` 映射到机器人正前方扇区，使用软质障碍和低速验证“检测 → 停车 → 按设计后退”；记录检测到发零速度的延迟、实际刹停距离、误触发与漏触发。目前只有雷达数据，没有闭环实现或实车通过证据。
  2. **补完传感器与状态估计证据**：归档雷达/IMU 型号、接口、供电、安装方向与 `/imu` 实际输出；独立确认 `/scan`、`/imu`、`/odom` 的来源和 5 分钟稳定性，再做原始里程计与预置 EKF 的对比实验，不把“配置已运行”当作“实验已通过”。
  3. **最小闭环通过后再正式验证 SLAM 与 Nav2**：启动完整映射/导航并低速记录实际建图、目标点、TF/costmap、失败与恢复行为；同时收尾 M1.3 的冷启动走查、电池和 `move.sh` 定量记录。

## 需要同步更新

- [x] [ROADMAP.md](../../ROADMAP.md)（同步 TF 前置、传感器、EKF、SLAM、Nav2 与最小闭环的实际状态）
- [x] [STATUS.md](../../STATUS.md)（当前焦点、环境快照、待确认问题、风险和下一步）
- [x] [每日 runbook](../runbooks/leap-ros2-daily.md)（bringup 构建/启动、完整 TF、RViz2、`/odom`、`/scan` 与验证边界）
- [x] [故障排查](../runbooks/leap-ros2-troubleshooting.md)（解除 `odom` 阻塞的定位与处理、RViz2 显示异常和发热）
- [x] [环境记录](../setup/environment.md)、[重建手册](../setup/rebuild-wsl2-ros2-jazzy.md) 与[实验记录索引](README.md)

## 附件

- 原始证据附件：无。未归档原始终端输出、传感器全量数据、实际生成 TF 图、截图、rosbag、上游 commit、依赖锁文件或性能指标；以上是按交接整理的脱敏结论。后续补证据时只提交脱敏摘要或可复现参数，不提交真实用户名、本机绝对路径、设备标识或原始隐私画面。
