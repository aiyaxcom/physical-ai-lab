# 当前状态

> 最后更新：2026-12-26
> 当前焦点：**路径一 · M1.3 日常操作与安全基线（进行中）＋机器人描述/TF 前置（静态已通、动态待补）**
> 下一步：确认 `/odom` 与 `chuyun_bringup`，补齐 `odom → base_footprint` 动态 TF，再验证 `/scan`、最小避障闭环并回到 Nav2
> 路线与过关标准：[ROADMAP.md](ROADMAP.md)

## 一分钟结论

路径一已经打通“WSL2 + ROS 2 Jazzy + micro-ROS Agent + ESP32 → `/cmd_vel` 驱动 → 零速度停车”的控制链路。小车电机、编码器、USB 串口和 micro-ROS 通信均正常。2026-12-26，`scripts/move.sh` 已在实车实际验证 `forward`、`backward`、`left`、`right`、`stop`：前进、后退、转向和停车均符合预期，快捷点动不再是仅模拟验证。

同一天已拉取 `~/leap_ros_ws`，按顺序编译 `leap_interfaces`、`chuyun_description`。启动 `chuyun_description display.launch.py` 后 RViz2 模型正常显示，`tf2_tools view_frames` 也能看到 URDF 的坐标关系，说明 `robot_state_publisher` 和机器人描述已工作。**但当前 TF 根节点是 `base_footprint`，没有 `odom → base_footprint` 动态 TF**；`/odom` 是否有数据、`chuyun_bringup` 是否已包含里程计 TF 发布节点、`/scan` 是否可用都尚未确认。完整 Nav2 的 `controller_server` 因此报 `Timed out waiting for transform from base_link to odom` 和 `Invalid frame ID "odom" ... frame does not exist`，当前不能直接跑导航。

重复操作已经固化为五个脚本：Ubuntu 启动、USB 映射、Agent 启动、只读状态/电池检查，以及快捷点动。`start_ubuntu.bat` 已在本机 WSL 实测，`move.sh` 已完成实车动作验证；`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍为本地/模拟验证，尚未完成整套实车冷启动走查，`move.sh` 的定量时长、位移、时延与异常中断表现也待记录。

**当前不做**：动态 TF 未补齐前不反复重启或参数化完整 Nav2；不急着上 EKF / SLAM；不提前买机械臂或独立主机；不同时调多个子系统。

## 当前焦点

- [x] 将学习计划整理为项目文档（README、路线图、状态、runbook、排障、环境记录）。
- [x] 将新电脑重建 WSL2 / Ubuntu 24.04 / ROS 2 Jazzy / micro-ROS Agent 的完整流程归档到[新电脑重建手册](docs/setup/rebuild-wsl2-ros2-jazzy.md)。
- [x] 把安全启动顺序写入每日 runbook：WSL → 清理旧会话 → 映射 USB → 确认串口 → Agent → 零速度 → 测试。
- [x] 把重复操作固化为 `scripts/` 下的 Ubuntu 启动、USB 映射、Agent 启动和只读状态/电池检查脚本；Ubuntu 启动脚本已在本机 WSL 实测，其余完成本地模拟验证。
- [x] 新增并实车验证快捷点动脚本 `scripts/move.sh`：不依赖 Nav2、TF 或雷达，用限时 `/cmd_vel` 发布验证小车响应，并在结束时尽力补发零速度；五种命令的动作方向和停车已实际通过。
- [x] 拉取 `~/leap_ros_ws`，先编译 `leap_interfaces`，再编译 `chuyun_description`；本次只完成这两个包的编译。
- [x] 启动 `chuyun_description display.launch.py`，RViz2 模型可见，`view_frames` 显示 `base_footprint → base_link → 轮子/传感器/底盘等 link` 的 URDF 坐标关系。
- [ ] **P0**：确认 `/odom` 是否有数据，并检查 `chuyun_bringup` 是否已有里程计 TF 发布节点。
- [ ] **P1–P2**：用上游 bringup 或最小节点补齐 `odom → base_footprint` 动态 TF，再用 `view_frames` 验证完整 TF 链。
- [ ] **P3–P4**：确认 `/scan`，先做最小“前方障碍 → 停车/后退”闭环，再回到完整 Nav2。
- [ ] 按[每日 runbook](docs/runbooks/leap-ros2-daily.md)从冷启动走查剩余三个机器人侧脚本，确认 USB 转发、Agent 连接、电池数据并记录；补 `move.sh` 的实际时长、响应和停车表现。
- [ ] 盘点并接入激光雷达、IMU，先验证数据稳定，再进入 EKF / SLAM。

## 下一步（按优先级）

1. **P0：确认 `/odom` 与 `chuyun_bringup`**：只读检查 `/odom` 是否有数据，并查看 `~/leap_ros_ws/chuyun_bringup/launch/chuyun_bringup.launch.py` 是否已包含里程计 TF 发布节点。详细命令见[每日 runbook 第 9 节](docs/runbooks/leap-ros2-daily.md)。
2. **P1：补 `odom → base_footprint` 动态 TF**：如果 bringup 已包含发布节点，优先复用；如果没有，编写最小 Python 节点订阅 `/odom` 并发布 TF，代码计划放入 `experiments/01-leap-ros2/`。当前尚未实现，注意不要与 bringup 重复发布同一变换。
3. **P2：验证完整 TF 树**：`view_frames` 应能看到 `odom → base_footprint → base_link → laser_frame / imu_link / ...`，而不只是现有的模型坐标关系。
4. **P3：回接激光雷达与最小避障**：确认 `/scan` 有数据并在 RViz2 显示，再写“前方 30 cm 障碍 → 停车/后退”的最小节点。
5. **P4：再跑完整 Nav2**：只有动态 TF、`/scan` 与低速安全验证完成后，才重新启动 Nav2 并检查 `controller_server` 不再报 `odom` 不存在。
6. **并行收尾 M1.3**：按 runbook 补齐剩余三个日常脚本的实车冷启动走查、电池数据以及 `move.sh` 的定量记录；新实验统一记入[实验记录模板](docs/templates/session-log.md)并补索引。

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

### 机器人描述、URDF 与静态 TF

- 2026-12-26 拉取 `~/leap_ros_ws`，先编译 `leap_interfaces`，再编译 `chuyun_description`；`ros2 pkg list` 可见这两个包。本次只验证这两个包的编译，其他包尚未验证。
- `ros2 launch chuyun_description display.launch.py` 后 RViz2 模型正常显示；`ros2 run tf2_tools view_frames` 可见 `base_footprint → base_link → 左右轮、激光雷达、IMU、相机、超声波、电池、底盘等 link`。`robot_state_publisher` 和 URDF 已工作。
- 这是**机器人描述和静态骨架**，不代表传感器驱动、里程计或导航已通。当前 TF 根节点是 `base_footprint`，尚无 `odom → base_footprint` 动态 TF；完整 Nav2 的 `controller_server` 实测报 `Timed out waiting for transform from base_link to odom` 和 `Invalid frame ID "odom" ... frame does not exist`。`/odom` 是否有数据、`chuyun_bringup` 是否已有里程计 TF 发布节点、`/scan` 是否可用仍待确认，动态 TF 发布节点尚未实现。

### 日常脚本与电池

- `scripts/start_ubuntu.bat`：从 Windows 启动 WSL 中的 Ubuntu 交互终端并进入仓库根目录；默认 `Ubuntu-24.04`，可用参数或 `UBUNTU_WSL_DISTRO` 指定已安装的发行版，支持 `--help`。启动前校验名称并确认发行版可进入仓库，退出时透传 WSL 会话的退出码。只打开终端，不映射 USB、不启动 Agent、不发送速度命令。
- `scripts/attach_leap_usb.bat`：自动识别 CH340 / CP210x / USB Serial 设备，校验 Connected 状态，需要时通过 UAC 执行 bind，唤醒默认 WSL 后 attach 并确认状态；支持显式传入 BUSID。
- `scripts/start_agent.sh`：识别唯一串口，检查/处理旧 Agent（`--replace`），加载 ROS 2 Jazzy 与 `~/microros_ws`，然后在前台启动 Agent；支持 `--dev`、`--baud`、`--ws`。不发送速度命令。
- `scripts/check_leap_status.sh`：只读显示串口、Agent、残留的 `/cmd_vel` 命令行发布进程、电池、`/odom` 速度、话题、节点和订阅；不启动/停止 Agent，也不发送零速度。电池默认读取 `/battery_state`（`sensor_msgs/msg/BatteryState`），可用 `--battery-topic` 覆盖。
- `scripts/move.sh`：用 `timeout` + `ros2 topic pub` 向 `/cmd_vel` 发布限时开环点动，支持 `forward` / `backward` / `left` / `right` / `stop`，不依赖 Nav2、TF 或雷达，也不检查 `/leap_ros` 是否在线；只要 micro-ROS Agent 和 `/leap_ros` 在跑即可使用。运动时长默认 0.5 秒、上限 5 秒；线速度默认 0.2 m/s、上限 0.5 m/s；角速度默认 1.0 rad/s、上限 2.0 rad/s；发布频率默认 10 Hz、范围 1–50 Hz。正常结束、发布异常或中断时尽力补发一次零速度，补零失败会报错并返回非零；不清理旧 publisher，也不能保证实际停车。**2026-12-26 实车基本验证通过**：前进、后退、左转、右转和停车均符合预期。
- 根据上游固件源码，电池话题为 `/battery_state`，`percentage` 是 0–1 比例；脚本会将 `percentage` 换算为百分比，并显示 `voltage`、`power_supply_status` 和 `power_supply_health`。实车是否持续发布、字段是否有效及刷新周期仍待确认。
- 验证范围：`start_ubuntu.bat` 已在本机通过 `cmd.exe` 实测启动 `Ubuntu-24.04`、进入仓库根目录、透传退出码，并验证帮助、名称校验和无效发行版提示；`attach_leap_usb.bat` 通过 8 个模拟 `usbipd` 场景和无设备真实路径；Agent 脚本通过语法、帮助和无设备检查；状态脚本通过模拟 `BatteryState` 与 `/odom` 数据验证。`move.sh` 已于 2026-12-26 在实车验证 `forward`、`backward`、`left`、`right`、`stop` 的动作方向和停车，并通过 `bash -n`、参数校验与模拟 `ros2` 故障注入（默认值与环境变量覆盖、安全上限、发布异常、SIGINT/SIGTERM 补零）；实际时长、位移、时延和长时间稳定性尚无定量记录，故障注入不等同于实车验证。`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍只有本地/模拟验证，尚未完成整套实车冷启动走查；Ubuntu 启动脚本尚未在资源管理器双击和真实交互窗口里人工走查。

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
| 机器人工作空间 | `~/leap_ros_ws`（已拉取；本次只编译 `leap_interfaces`、`chuyun_description`） |
| Agent 启动方式 | `scripts/start_agent.sh`；手动回退到源码编译后的 `ros2 run micro_ros_agent ...` |
| USB 转发 | `scripts/attach_leap_usb.bat`（默认 WSL）；手动回退到 usbipd-win，进入 WSL 后为 `/dev/ttyUSB0` |
| 串口参数 | `/dev/ttyUSB0`，921600 baud |
| 电池 | 状态脚本默认读取 `/battery_state`（BatteryState）；实车数据待确认 |
| 机器人描述与静态 TF | `chuyun_description` 的 RViz2 模型和 `view_frames` 已实机验证；TF 根为 `base_footprint` |
| 原始里程计与动态 TF | 尚缺 `odom → base_footprint`；`/odom` 是否有数据、`chuyun_bringup` 是否已包含发布节点待确认 |
| 传感器 | 已确认 URDF 含传感器 frame；驱动、实际数据、安装外参尚未确认，雷达 `/scan` 待查 |
| EKF / SLAM / Nav2 | 未完成；原始动态 TF 和 `/scan` 未验证前不跑完整 Nav2 |

## 待确认的问题

- `/odom` 在实车上是否有数据？`chuyun_bringup` 的 launch 文件是否已经包含里程计 / `odom → base_footprint` 的 TF 发布节点？它能否和 `chuyun_description` 一起正常启动？确认前不要假定驱动一定不提供里程计，也不要重复发布同一 TF。
- `move.sh` 的实际持续时间、位移、响应时延、不同地面/电量下的表现，以及发布失败、被中断或补零失败时实车是否安全停车？基本动作和停车已验证，这些定量与故障边界仍待测。
- `attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 在实车冷启动时是否全部符合预期？重点确认非管理员用户的 UAC bind 路径、默认 WSL 转发、Agent 实际连接以及电池数据。`start_ubuntu.bat` 仍需补资源管理器双击和真实交互窗口人工走查。
- `/battery_state` 在实车上是否持续发布？`percentage` / `voltage` 是否有效？刷新周期和低电量表现如何？
- 激光雷达的具体型号、接口（USB / 串口 / 其他）、供电方式和 ROS 2 驱动包是什么？
- `/scan` 是否有数据、频率是否稳定、在 RViz2 中方向和量程是否合理？从机器人坐标看，前方 30 cm 障碍如何映射到 `/scan` 的角度范围？
- IMU 的具体型号、接口和 ROS 2 发布方式是什么？安装方向与坐标轴如何约定？
- 小车实机低速测试的安全速度和最大速度是多少？从发零速度到实际停车的表现如何？
- 当前 Windows 主机是否满足后续 LeRobot 训练需求？是否已有可用 GPU？
- WSL2 在接上传感器、Agent 和导航后，是否出现资源竞争或实时性问题？用测量数据判断，不靠猜测。
- 后续采购预算和可投入时间：SO-101 套件、LeRobot 环境、独立主机、显卡的优先级如何？

## 风险与注意事项

- **残留速度**：上一次 `/cmd_vel` 或一个未关闭的 publisher 都可能让车在重新上电后运动。启动后先发零速度；清场时先处理旧 publisher，再做测试。
- **脚本不是自动清场**：`scripts/start_agent.sh` 只处理 Agent，不会清理 `/cmd_vel` publisher；`check_leap_status.sh` 只读，也不会自动停车。`move.sh` 只在你显式运行时发布 `/cmd_vel`，结束、发布异常或中断时会尽力补零（补零失败会告警并返回非零），但同样不清理旧 publisher，也不能保证实际停车。每次启动后仍要按 runbook 清场并发零速度。
- **USB 映射易丢失**：拔插 USB 或重启 WSL 后，日常运行 `scripts/attach_leap_usb.bat` 重新映射；脚本失败时回退到 `usbipd list/attach`。`/dev/ttyUSB0` 不存在时不要反复启动 Agent。
- **不要依赖 `clear`**：它只清屏，不停止进程，也不改变小车的速度。
- **构建位置**：不要在 `/mnt/c` 下编译 ROS 工作空间；在 Linux 主目录操作。
- **链路分层**：ESP32 负责实时反射，上位机负责 ROS 2 决策；排查时先分层，不要一上来重装环境。
- **TF 也要分层**：URDF / `robot_state_publisher` 提供 `base_footprint → base_link → sensors` 的静态描述；完整的移动机器人 TF 还需要里程计提供 `odom → base_footprint` 的动态关系。看到模型或 `view_frames` 非空不等于可以导航。先确认 `/odom` 与上游 bringup，再补缺失的一层；若上游已发布同一变换，不要重复发布。动态 TF 未补齐前，不把完整 Nav2 的报错当作新的导航算法问题。
- **WSL2 实时性**：当前够用来做功能验证，但不保证硬实时；若后续导航控制抖动明显，按[路线图](ROADMAP.md)的主机触发条件决策。
- **安全**：异常运动先切断小车电源；不要用手阻挡；测试用软质障碍并保持低速。

## 更新规则

- 每次实践结束：更新本文件的“当前焦点 / 下一步 / 待确认的问题”。
- 完成一个里程碑的过关条件：同时更新 [ROADMAP.md](ROADMAP.md) 中的状态和证据链接。
- 新验证的命令/脚本用法：写入[每日 runbook](docs/runbooks/leap-ros2-daily.md)，并注明模拟验证还是实车验证。
- 新增或修改脚本：同步更新 README、每日 runbook 和本文件的验证状态。
- 新发现的故障：写入[故障排查](docs/runbooks/leap-ros2-troubleshooting.md)。
