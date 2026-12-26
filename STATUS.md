# 当前状态

> 最后更新：2026-12-26
> 当前里程碑：**路径一 · M1.3 日常操作与安全基线（进行中）**
> 下一个里程碑：**M1.4 传感器接入：激光雷达与 IMU**
> 路线与过关标准：[ROADMAP.md](ROADMAP.md)

## 一分钟结论

路径一已经打通“WSL2 + ROS 2 Jazzy + micro-ROS Agent + ESP32 → `/cmd_vel` 驱动 → 零速度停车”的控制链路。小车电机、编码器、USB 串口和 micro-ROS 通信均正常。

重复操作已经固化为五个脚本：Ubuntu 启动、USB 映射、Agent 启动、只读状态/电池检查，以及快捷点动。Ubuntu 启动脚本已在本机 WSL 实测；其余四个已通过本地/模拟验证（其中 `move.sh` 仅在模拟 `ros2` 发布环境验证，尚未向实车发布速度命令），还需要用实车完整走查一次，确认 USB 转发、Agent 连接、电池数据，以及点动方向、时长和补零停车，形成可重复的安全基线；然后才进入激光雷达 / IMU、EKF、SLAM、Nav2 和 30 cm 障碍急停闭环。

**当前不做**：不接 SLAM / Nav2 前先不碰它们；不提前买机械臂或独立主机；不同时调多个子系统。

## 当前焦点

- [x] 将学习计划整理为项目文档（README、路线图、状态、runbook、排障、环境记录）。
- [x] 将新电脑重建 WSL2 / Ubuntu 24.04 / ROS 2 Jazzy / micro-ROS Agent 的完整流程归档到[新电脑重建手册](docs/setup/rebuild-wsl2-ros2-jazzy.md)。
- [x] 把安全启动顺序写入每日 runbook：WSL → 清理旧会话 → 映射 USB → 确认串口 → Agent → 零速度 → 测试。
- [x] 把重复操作固化为 `scripts/` 下的 Ubuntu 启动、USB 映射、Agent 启动和只读状态/电池检查脚本；Ubuntu 启动脚本已在本机 WSL 实测，其余完成本地模拟验证。
- [x] 新增快捷点动脚本 `scripts/move.sh`：不依赖 Nav2、TF 或雷达，用限时的 `/cmd_vel` 发布验证小车响应，并在结束时尽力补发零速度；已通过语法检查和模拟发布验证，尚未实车验证。
- [ ] 按[每日 runbook](docs/runbooks/leap-ros2-daily.md)（优先使用脚本）从冷启动完整走查至少一次，确认 USB 转发、Agent 连接、电池数据并记录结果。
- [ ] 盘点激光雷达和 IMU 的型号、供电、接口与 ROS 2 驱动方式。
- [ ] 接入传感器，先验证数据稳定，再进入 EKF / SLAM。

## 下一步（按顺序）

1. **冷启动走查**：架空车轮，按每日 runbook 的脚本流程从干净会话启动，确认 USB 转发、Agent 连接、`/odom`、电池数据和零速度能停车；再在车轮架空或场地安全时确认 `move.sh` 的点动方向、时长与补零停车。记录实际输出和异常。
2. **补一条实验记录**：记录日期、命令/脚本、输出、电池读数和结论，使用[实验记录模板](docs/templates/session-log.md)。
3. **传感器盘点**：确认激光雷达和 IMU 的型号、接口、供电、安装位置和可用的 ROS 2 包。
4. **激光雷达接入**：先只验证 `/scan` 稳定、频率正常、数据合理。
5. **IMU 接入**：确认 `/imu`、坐标轴方向和数据质量。
6. **进入 M1.5**：有了可信传感器数据后，再做 EKF。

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

### 日常脚本与电池

- `scripts/start_ubuntu.bat`：从 Windows 启动 WSL 中的 Ubuntu 交互终端并进入仓库根目录；默认 `Ubuntu-24.04`，可用参数或 `UBUNTU_WSL_DISTRO` 指定已安装的发行版，支持 `--help`。启动前校验名称并确认发行版可进入仓库，退出时透传 WSL 会话的退出码。只打开终端，不映射 USB、不启动 Agent、不发送速度命令。
- `scripts/attach_leap_usb.bat`：自动识别 CH340 / CP210x / USB Serial 设备，校验 Connected 状态，需要时通过 UAC 执行 bind，唤醒默认 WSL 后 attach 并确认状态；支持显式传入 BUSID。
- `scripts/start_agent.sh`：识别唯一串口，检查/处理旧 Agent（`--replace`），加载 ROS 2 Jazzy 与 `~/microros_ws`，然后在前台启动 Agent；支持 `--dev`、`--baud`、`--ws`。不发送速度命令。
- `scripts/check_leap_status.sh`：只读显示串口、Agent、残留的 `/cmd_vel` 命令行发布进程、电池、`/odom` 速度、话题、节点和订阅；不启动/停止 Agent，也不发送零速度。电池默认读取 `/battery_state`（`sensor_msgs/msg/BatteryState`），可用 `--battery-topic` 覆盖。
- `scripts/move.sh`：用 `timeout` + `ros2 topic pub` 向 `/cmd_vel` 发布限时开环点动，支持 `forward` / `backward` / `left` / `right` / `stop`，不依赖 Nav2、TF 或雷达，也不检查 `/leap_ros` 是否在线。运动时长默认 0.5 秒、上限 5 秒；线速度默认 0.2 m/s、上限 0.5 m/s；角速度默认 1.0 rad/s、上限 2.0 rad/s；发布频率默认 10 Hz、范围 1–50 Hz。正常结束、发布异常或中断时尽力补发一次零速度，补零失败会报错并返回非零；不清理旧 publisher，也不能保证实际停车。
- 根据上游固件源码，电池话题为 `/battery_state`，`percentage` 是 0–1 比例；脚本会将 `percentage` 换算为百分比，并显示 `voltage`、`power_supply_status` 和 `power_supply_health`。实车是否持续发布、字段是否有效及刷新周期仍待确认。
- 验证范围：`start_ubuntu.bat` 已在本机通过 `cmd.exe` 实测启动 `Ubuntu-24.04`、进入仓库根目录、透传退出码，并验证帮助、名称校验和无效发行版提示；`attach_leap_usb.bat` 通过 8 个模拟 `usbipd` 场景和无设备真实路径；Agent 脚本通过语法、帮助和无设备检查；状态脚本通过模拟 `BatteryState` 与 `/odom` 数据验证；`move.sh` 通过 `bash -n`、参数校验和模拟 `ros2` 发布验证，覆盖五种命令、默认值与环境变量覆盖、安全上限、发布异常以及 SIGINT/SIGTERM 时补零。`move.sh` 尚未向实车发布速度命令，其余机器人侧脚本也尚未完成实车全流程走查；Ubuntu 启动脚本尚未在资源管理器双击和真实交互窗口里人工走查。

## 当前环境快照

| 项目 | 当前信息 |
| --- | --- |
| 工作区 | 本仓库目录（不记录本机绝对路径） |
| 小车 | 出云科技 LEAP ROS 2 标准版套件（不带图传） |
| 上位机 | Windows + WSL2 |
| WSL 发行版 | `Ubuntu-24.04` |
| Ubuntu 终端入口 | `scripts/start_ubuntu.bat`（默认 `Ubuntu-24.04`；已在本机 WSL 实测） |
| Ubuntu | 24.04.3 LTS（noble） |
| WSL 用户 | 本地创建，不写入仓库 |
| ROS 2 | Jazzy |
| micro-ROS 工作空间 | `~/microros_ws` |
| Agent 启动方式 | `scripts/start_agent.sh`；手动回退到源码编译后的 `ros2 run micro_ros_agent ...` |
| USB 转发 | `scripts/attach_leap_usb.bat`（默认 WSL）；手动回退到 usbipd-win，进入 WSL 后为 `/dev/ttyUSB0` |
| 串口参数 | `/dev/ttyUSB0`，921600 baud |
| 电池 | 状态脚本默认读取 `/battery_state`（BatteryState）；实车数据待确认 |
| 传感器 | 激光雷达、IMU 尚未接入 |
| SLAM / Nav2 | 尚未接入 |
| 主机 | 暂用现有 Windows + WSL2；独立主机未购买 |

## 待确认的问题

- USB 映射、Agent 启动、状态检查和快捷点动四个机器人侧日常脚本在实车冷启动时是否全部符合预期？重点确认非管理员用户的 UAC bind 路径、默认 WSL 转发和 Agent 实际连接；`move.sh` 还需确认架空车轮时的前后左右方向、实际时长与响应、以及正常结束或中断后能否补零停车。
- `/battery_state` 在实车上是否持续发布？`percentage` / `voltage` 是否有效？刷新周期和低电量表现如何？
- 激光雷达的具体型号、接口（USB / 串口 / 其他）、供电方式和 ROS 2 驱动包是什么？
- IMU 的具体型号、接口和 ROS 2 发布方式是什么？安装方向与坐标轴如何约定？
- 小车实机低速测试的安全速度和最大速度是多少？从发零速度到实际停车的表现如何？
- 激光雷达安装后，前方 30 cm 扇区如何映射到 `/scan` 的角度范围？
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
- **WSL2 实时性**：当前够用来做功能验证，但不保证硬实时；若后续导航控制抖动明显，按[路线图](ROADMAP.md)的主机触发条件决策。
- **安全**：异常运动先切断小车电源；不要用手阻挡；测试用软质障碍并保持低速。

## 更新规则

- 每次实践结束：更新本文件的“当前焦点 / 下一步 / 待确认的问题”。
- 完成一个里程碑的过关条件：同时更新 [ROADMAP.md](ROADMAP.md) 中的状态和证据链接。
- 新验证的命令/脚本用法：写入[每日 runbook](docs/runbooks/leap-ros2-daily.md)，并注明模拟验证还是实车验证。
- 新增或修改脚本：同步更新 README、每日 runbook 和本文件的验证状态。
- 新发现的故障：写入[故障排查](docs/runbooks/leap-ros2-troubleshooting.md)。
