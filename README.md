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

### 日常流程：3 个脚本

> 脚本已做本地/模拟验证；首次实车使用仍需按每日 runbook 完整走查一次。

1. **Windows：接上小车 USB 数据线，映射到 WSL**

   ```powershell
   scripts\attach_leap_usb.bat
   ```

   也可以在资源管理器中双击。脚本会自动识别当前已连接的 CH340 / CP210x / USB Serial 设备，在需要时执行 `usbipd bind`（请求管理员权限）并完成 `usbipd attach`。多个串口同时存在时，需显式传入 BUSID：

   ```powershell
   scripts\attach_leap_usb.bat <BUSID>
   ```

   出现“已确认: 设备已转发到默认 WSL”后再进入下一步。脚本只完成 USB 映射，不会启动 Agent。它默认转发到**默认 WSL 发行版**；当前环境是 `Ubuntu-24.04`，可用 `wsl -l -v` 确认。

2. **WSL 终端 A：启动 micro-ROS Agent**

   ```bash
   cd <仓库目录>
   bash scripts/start_agent.sh
   ```

   在 WSL 中进入本仓库根目录（Windows 盘上的仓库可用 `/mnt/<盘符>/.../physical-ai-lab` 访问）。脚本会识别唯一的 `/dev/ttyUSB*` 或 `/dev/ttyACM*`，检查旧 Agent，加载 ROS 2 Jazzy 和 `~/microros_ws`，然后在前台启动 Agent。等待日志出现 `session established` / `participant created`。若已有旧 Agent，可加 `--replace` 让脚本结束它。

3. **WSL 终端 B：查看状态和电量**

   ```bash
   bash scripts/check_leap_status.sh
   ```

   脚本只读显示串口、Agent、残留的 `/cmd_vel` 命令行发布进程、电池（默认 `/battery_state`）、`/odom` 速度、话题和节点。它不会发送速度命令，也不会自动停车。

4. **连接后先发零速度，再低速测试**

   ```bash
   source /opt/ros/jazzy/setup.bash
   ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}"
   ```

   确认场地安全后，才发小速度；测试结束再发一次零速度：

   ```bash
   # 确认安全后
   ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.1}, angular: {z: 0.0}}"

   # 立刻停车
   ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}"
   ```

   脚本刻意不自动发速度，避免隐藏控制动作。小车“上电就走”通常是上一次 `/cmd_vel` 的残留速度，不要用新的运动命令去覆盖未知状态。

电池信息由固件发布到 `/battery_state`（`sensor_msgs/msg/BatteryState`）。状态脚本显示电量百分比、电压、电源状态和健康状态，电量不高于 20% 时给出警告。若没有数据，先确认 Agent 已连接且该话题存在；话题名不同可用 `--battery-topic <话题>` 指定。

需要理解每个环节或脚本失败时，按[每日 runbook](docs/runbooks/leap-ros2-daily.md)执行手动流程：清场 → 开 WSL → `usbipd list/attach` → 确认串口 → 启动 Agent → 发零速度 → 测试。

## 项目地图

```text
physical-ai-lab/
├── README.md                         # 入口与最短操作路径
├── ROADMAP.md                        # 三阶段路线、里程碑与过关标准
├── STATUS.md                         # 当前进度、环境、下一步和待确认问题
├── scripts/
│   ├── attach_leap_usb.bat           # Windows：映射小车 USB 到默认 WSL
│   ├── start_agent.sh                # WSL：检查串口并启动 micro-ROS Agent
│   └── check_leap_status.sh          # WSL：只读查看串口、Agent、话题与电池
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
- 只从低速、小命令开始；不在有人或易损物附近做首次运动测试。
- 任何异常运动：**先切断小车电源**，然后才排查 Agent、Topic 和残留进程。
- 结束测试前先发零速度，再关闭 Agent 和小车电源。
- 同时只保留一个 micro-ROS Agent 和一个可信的 `/cmd_vel` 发布源。

## 长期定位

不做纯算法研究路线。核心杠杆是软件工程经验：分布式系统、通信、性能、架构和故障排查。长期聚焦机器人系统软件、中间件、Runtime、仿真评测与可观测性，把物理世界的不确定性抽象成可靠、可观测、可复现的软件系统。
