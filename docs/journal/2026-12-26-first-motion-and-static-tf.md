# 实车点动与 URDF/静态 TF：从能运动到看见模型

> 记录日期：2026-12-26。依据当天交接的实机结果整理；未提供的原始日志、截图和量化数据不补写。命令中的 `~/` 均代表当前 WSL 用户的 Linux 主目录，不记录真实用户名。
>
> **后续进展（2026-12-29）**：先增量构建并启动 `chuyun_bringup`，预置 EKF 提供约 29 Hz 的 `odom → base_footprint`，完整 TF、`/odom` 与约 10 Hz 的 `/scan` 首次确认有数据（[bringup 与感知记录](2026-12-29-bringup-tf-odom-scan.md)）。随后同日的[最小避障闭环实验](2026-12-29-obstacle-stop-minimal-loop.md)用 `experiments/01-leap-ros2/obstacle_stop.py` 实车基本验证了正前方 ±30°、30 cm 内触发低速后退，以及障碍移开后的停止和雷达前向对齐。早期缺 `odom` 的前置阻塞已解除，不再需要自写动态 TF；最小闭环已有基本物理反馈，但仍只做硬编码、仅前向的反应式后退，量化/重复性/失败模式未补，**不等于 M1.8 全部过关**。IMU/外参、EKF 对比、SLAM 与正式 Nav2 仍未完成。本页以下保留为当天历史，不再代表当前状态。

## 基本信息

- 当前里程碑：路径一 M1.3 日常操作与安全基线（仍进行中）；同时完成了完整 Nav2 之前的一项 TF 前置检查（静态描述已通、动态里程计 TF 待补）。
- 本次目标：先让小车按最短路径对指令作出物理响应，再用机器人描述检查 TF 阻塞；不追求一次跑通完整导航。
- 预期结果 / 假设：如果 `/cmd_vel` 驱动链路正常，直接限时发布速度即可看到动作；如果完整 Nav2 报缺少 `odom`，应先检查 TF 树，区分 URDF 静态坐标和里程计动态坐标。
- 代码或文档版本：更新前仓库基线为 `a4a513b`；本记录随 2026-12-26 文档更新提交。`~/leap_ros_ws` 的上游 commit 未记录，未归档原始构建日志。

## 环境与准备

- 小车：出云科技 LEAP ROS 2 标准版套件（不带图传）；ESP32 固件与 micro-ROS 链路此前已连通，`/cmd_vel` 能驱动电机、零速度能停车。
- 上位机：Redmi Book 14，i5-12500H、16 GB，Windows 11 + WSL2；Ubuntu 24.04 + ROS 2 Jazzy，micro-ROS Agent 在 `~/microros_ws`。
- 是否有旧 Agent 或 publisher：当次交接没有记录每次测试前的进程清单。已确认“一上电就走”是残留 `/cmd_vel` 速度导致，启动后先发零速度；`move.sh` 不清理旧 publisher。
- 安全措施：快捷点动只做短时、限幅的开环速度发布，并尽力补零；具体每次是否架空、急停位置和场地清场记录未归档。后续仍先确认电源开关、低速、清场，再用软质障碍测试，不用手或身体阻挡。

## 操作步骤

以下是当天交接中实际执行过的步骤摘要。`move.sh` 的具体命令、参数边界与故障说明见[每日 runbook](../runbooks/leap-ros2-daily.md)。

### 1. 先用快捷点动取得物理反馈

完整 Nav2 早期试跑受 TF 缺失阻塞后，切换为不依赖 Nav2、TF 或雷达的 `/cmd_vel` 点动。`~/physical-ai-lab/scripts/move.sh` 已创建：

```bash
bash ~/physical-ai-lab/scripts/move.sh forward 0.5
bash ~/physical-ai-lab/scripts/move.sh backward 0.5
bash ~/physical-ai-lab/scripts/move.sh left 0.5
bash ~/physical-ai-lab/scripts/move.sh right 0.5
bash ~/physical-ai-lab/scripts/move.sh stop
```

脚本用 `timeout` 限时、`ros2 topic pub -r 10` 循环发布 `/cmd_vel` 的 `geometry_msgs/msg/Twist`，运动结束、发布异常或中断时尽力补发一次零速度。默认线速度 0.2 m/s、角速度 1.0 rad/s、时长 0.5 秒，均可通过参数或环境变量调整；它只要求 micro-ROS Agent 与 `/leap_ros` 在跑，不主动检查在线状态。这里的“约 0.1 米 / 28.6°”是理想开环估算，不是本次实测值。

### 2. 拉取工作空间并分两次编译

```bash
git clone https://github.com/czu963889306-dev/leap_ros_ws.git ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
cd ~/leap_ros_ws
colcon build --packages-select leap_interfaces
source install/setup.bash
colcon build --packages-select chuyun_description
source install/setup.bash
ros2 pkg list | grep -E "leap_interfaces|chuyun_description"
```

必须先构建 `leap_interfaces` 并 source 覆盖层，再构建依赖它的 `chuyun_description`。当天只完成了这两个包的构建验证，不把其他包视为已编译或可用。

### 3. 启动模型并查看 TF

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 launch chuyun_description display.launch.py
```

在已加载同一覆盖层的另一个 WSL 终端：

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 run tf2_tools view_frames
```

当天完整 Nav2 试跑的具体启动命令未归档；交接只提供了 `controller_server` 的失败现象，不能据此反推或声称某个完整 bringup 命令已经验证。

## 观察结果

- `move.sh`：`forward`、`backward`、`left`、`right`、`stop` 均已实车验证，动作方向和停车符合预期。
- 实车定量指标：实际持续时间、位移、响应时延、多次重复的一致性、不同地面/电量表现、故障注入和长时间稳定性均未记录。默认参数与模拟测试结果不能代替这些实车数据。
- 构建与包发现：`leap_interfaces`、`chuyun_description` 按上述顺序构建成功，`ros2 pkg list` 可发现两包；其余包与上游版本待补。
- RViz2：`chuyun_description display.launch.py` 启动后机器人模型正常显示。
- 静态 TF：`view_frames` 不再为空，当天看到的坐标关系为：

```text
base_footprint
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

- 完整 Nav2 早期试跑：`controller_server` 报 `Timed out waiting for transform from base_link to odom` 和 `Invalid frame ID "odom" ... frame does not exist`。
- 与预期不一致的地方：RViz2 已经能看见模型、TF 查询也有数据，但完整 Nav2 仍不能启动。模型可见只表示 URDF/静态骨架存在，不等于已有的 `odom → base_footprint` 动态 TF。
- 是否出现异常运动或安全隐患：交接未报告当天碰撞或异常运动；这不是完整安全验收。残留速度风险和软件补零失败风险仍需保留。

## 问题与定位

- 现象：手动 `/cmd_vel` 已能控制，但完整 Nav2 报缺少 `odom`。
- 定位到哪一层：控制链路本身可用，阻塞在 TF/状态估计层，不是先重装 ROS 或反复更换运动命令。
- 根因及判断过程：起初 TF 树为空，没有节点发布所需的里程计坐标关系；进一步启动 `chuyun_description` 后已有 `base_footprint → base_link → 各部件` 的静态树，根节点仍是 `base_footprint`，缺少 `odom → base_footprint`（或 `odom → base_link`），因此 Nav2 控制器等不到从 `base_link` 到 `odom` 的变换。
- 已确认与未确认的边界：已确认 URDF/`robot_state_publisher` 工作、已观察树缺少 `odom`；**尚未确认** `/odom` 是否有数据、`chuyun_bringup.launch.py` 是否已经包含让上游提供动态 TF 的节点，也未确认 `/scan` 是否有数据。不能因为当前没有 `odom` 就说雷达没有发布、驱动永不提供里程计或传感器已接入。
- 修复方式：运动侧采用独立的最小点动脚本快速取得反馈；导航侧暂缓完整 Nav2，转为先确认原始里程计与上游 bringup，必要时加最小 TF 发布节点，再接 `/scan` 与最低限度的避障闭环。
- 如何验证修复：点动已由五个实车命令的实际动作和停车表现验证基本通过。动态 TF 尚未修复，计划用 `view_frames` 检查完整链路；`/odom`、`/scan` 与最小避障节点都还没有完成的实车证据。

## 结论与下一步

- 本次结论：从“能按 `/cmd_vel` 动”推进到“URDF/静态 TF 可见”，并明确了下一处缺口。快捷点动已实际可用；`~/leap_ros_ws` 的两个包构建可用；完整移动机器人 TF 还缺原始动态关系，Nav2 暂不可用。
- 是否达到里程碑过关条件：M1.3 的整套冷启动、电池数据、剩余脚本走查和定量记录未补齐，仍进行中；M1.4 传感器接入仅做到静态 frame 存在，不能算完成；未进入 EKF、SLAM 或可用的完整 Nav2。
- 下一步（按优先级分组，保持 P0–P4 顺序）：
  1. **P0→P2**：只读执行 `ros2 topic echo /odom --once` 并检查 `~/leap_ros_ws/chuyun_bringup/launch/chuyun_bringup.launch.py`。确认 `/odom` 是否有数据、上游是否已有 TF 发布者；有则复用，没有则实现最小节点订阅 `/odom` 发布 `odom → base_footprint`，避免重复发布，再用 `view_frames` 验证完整树。
  2. **P3**：确认 `/scan` 有数据并在 RViz2 正常显示，再做低速、软质障碍下的“前方 30 cm → 停车/后退”最小闭环；在此之前不反复重启完整 Nav2。
  3. **P4 与 M1.3 收尾**：完整 TF 和 `/scan` 验证、最小安全闭环通过后，才回到完整 Nav2；并行补齐剩余三个日常脚本的实车冷启动、电池数据、`/odom` 原始链路以及 `move.sh` 的时长、位移、时延和异常停车记录。

## 需要同步更新

- [x] [ROADMAP.md](../../ROADMAP.md)（记录 TF 前置任务与执行顺序调整，阶段状态如实保留）
- [x] [STATUS.md](../../STATUS.md)（当前焦点、验证范围、环境快照、待确认问题与风险）
- [x] [每日 runbook](../runbooks/leap-ros2-daily.md)（`move.sh` 实车结果、URDF/静态 TF 检查与 P0–P4 待办）
- [x] [故障排查](../runbooks/leap-ros2-troubleshooting.md)（分两次构建与缺 `odom` TF 的排查入口）
- [x] [环境记录](../setup/environment.md)、[重建手册](../setup/rebuild-wsl2-ros2-jazzy.md) 与[实验记录索引](README.md)

## 附件

- 原始证据附件：无。未归档构建原始日志、TF 图文件、截图、rosbag、上游 commit 或定量测试数据；后续补做时只保存脱敏后的结论与可复现参数，不提交真实用户名、绝对路径或设备标识。上文的 TF 树是按交接列出的关系重组的可读示意，不是 `view_frames` 生成的原文文件。
