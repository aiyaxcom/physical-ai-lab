# Physical AI Lab

机器人 / 具身智能学习与实践项目。

**目标**：利用软件工程经验切入机器人系统，按“移动机器人 → 机械臂操作 → 移动操作 + 视觉 + VLA”的路径，把物理世界的复杂性变成可运行、可测量、可排查的系统。

**核心原则**：做通最小闭环，再往上叠；先固定流程，再增加能力；每个阶段都要有可验证的产物。

> **当前阶段：路径一 · M1.3 日常操作与安全基线（进行中）**
>
> 已完成 WSL2 + ROS 2 Jazzy + micro-ROS 链路和 `/cmd_vel` 手动运动。下一步接入激光雷达 / IMU，再完成 EKF、SLAM、Nav2 与 30 cm 障碍急停闭环。
>
> 看当前进度：[STATUS.md](STATUS.md)　·　看完整路线：[ROADMAP.md](ROADMAP.md)

## 快速入口

| 你要做什么 | 打开这个 |
| --- | --- |
| 今天要启动、测试或关闭小车 | [LEAP ROS 2 每日 runbook](docs/runbooks/leap-ros2-daily.md) |
| 小车不响应、串口缺失、环境异常 | [故障排查](docs/runbooks/leap-ros2-troubleshooting.md) |
| 看现在完成了什么、下一步做什么 | [STATUS.md](STATUS.md) |
| 看三个阶段的进阶规划与过关标准 | [ROADMAP.md](ROADMAP.md) |
| 重建 WSL / ROS 2 / micro-ROS 环境 | [环境与重建记录](docs/setup/environment.md) |
| 做一次实验并留下记录 | [实验记录模板](docs/templates/session-log.md) |

## 小车启动（最短路径）

> 首次测试、改动固件或控制逻辑后，**先架空车轮**。异常运动时先切断小车电源或按急停，再查软件。
> 清场、安全测试、关机和异常流程见[每日 runbook](docs/runbooks/leap-ros2-daily.md)。

### 1. 打开 WSL，并确认没有旧会话

在 Windows PowerShell 中：

```powershell
wsl -d Ubuntu-24.04
```

在 WSL 中检查旧 Agent / 速度发布进程：

```bash
pgrep -af 'micro_ros_agent|ros2 topic pub'
```

如果有残留，先回到对应终端按 `Ctrl+C`；找不到终端时，用 `kill <PID>` 精确结束。状态不清楚时，先给小车断电，再在 Windows PowerShell 执行 `wsl --shutdown`，然后从第 1 步重来。

`clear` 只会清屏，不会清除残留速度或后台进程。

### 2. 映射 USB（每次拔插或重启 WSL 后）

另开一个 Windows PowerShell：

```powershell
usbipd list
usbipd attach --wsl --busid <BUSID>
```

如果设备还没有共享，先在管理员 PowerShell 执行一次 `usbipd bind --busid <BUSID>`。`usbipd list` 中应能看到设备状态为 Attached。

### 3. 确认串口并启动 Agent

在 WSL 中：

```bash
ls -l /dev/ttyUSB0
```

然后在**终端 A**启动 Agent：

```bash
cd ~/microros_ws
source /opt/ros/jazzy/setup.bash
source install/local_setup.bash
ros2 run micro_ros_agent micro_ros_agent serial --dev /dev/ttyUSB0 -b 921600
```

等待日志出现 `session established` 和 `participant created`，并保持该终端运行。

### 4. 第一时间发零速度

在**终端 B**：

```bash
source /opt/ros/jazzy/setup.bash
ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}"
```

先发零速度，再测试。小车“上电就走”通常是上一次 `/cmd_vel` 的残留速度，不要用新的运动命令去覆盖它。

### 5. 验证与低速测试

```bash
ros2 topic list
ros2 topic echo /odom --once

# 确认场地安全后再给一次小速度
ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.1}, angular: {z: 0.0}}"

# 立刻停车
ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}"
```

## 项目地图

```text
physical-ai-lab/
├── README.md                         # 入口与最短操作路径
├── ROADMAP.md                        # 三阶段路线、里程碑与过关标准
├── STATUS.md                         # 当前进度、环境、下一步和待确认问题
├── docs/
│   ├── runbooks/
│   │   ├── leap-ros2-daily.md        # 小车的完整每日操作流程
│   │   └── leap-ros2-troubleshooting.md
│   ├── setup/
│   │   └── environment.md            # WSL / ROS 2 / micro-ROS 环境记录
│   ├── journal/
│   │   └── README.md                 # 实验记录索引
│   └── templates/
│       └── session-log.md            # 实验与踩坑记录模板
├── .gitattributes
└── .gitignore
```

本仓库保存**计划、决策、操作手册和实验结论**。真正的 ROS 工作空间仍在 WSL 的 `~/microros_ws`；它不是本项目的一部分，避免把构建产物和文档混在一起。

## 维护约定

1. 每次实际动手前，从[每日 runbook](docs/runbooks/leap-ros2-daily.md)开始；跑通了就把结果记到[实验记录模板](docs/templates/session-log.md)里。
2. 完成一个里程碑的**过关条件**后，更新 [ROADMAP.md](ROADMAP.md) 和 [STATUS.md](STATUS.md)，并附上脱敏后的命令、日志、指标或照片等证据。
3. 只有实际验证过的命令才写进 runbook；排障中发现的新原因写进[故障排查](docs/runbooks/leap-ros2-troubleshooting.md)，不要只留在终端历史里。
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
- 只从低速、小命令开始；不在有人或易损物附近做首次运动测试。
- 任何异常运动：**先切断小车电源**，然后才排查 Agent、Topic 和残留进程。
- 结束测试前先发零速度，再关闭 Agent 和小车电源。
- 同时只保留一个 micro-ROS Agent 和一个可信的 `/cmd_vel` 发布源。

## 长期定位

不做纯算法研究路线。核心杠杆是软件工程经验：分布式系统、通信、性能、架构和故障排查。长期聚焦机器人系统软件、中间件、Runtime、仿真评测与可观测性，把物理世界的不确定性抽象成可靠、可观测、可复现的软件系统。
