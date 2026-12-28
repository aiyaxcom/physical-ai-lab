# Physical AI Lab

机器人 / 具身智能学习与实践项目。

**目标**：利用软件工程经验切入机器人系统，按“移动机器人 → 机械臂操作 → 移动操作 + 视觉 + VLA”的路径，把物理世界的复杂性变成可运行、可测量、可排查的系统。

**核心原则**：做通最小闭环，再往上叠；先固定流程，再增加能力；每个阶段都要有可验证的产物。

> **当前阶段：路径一 · M1.3 日常操作与安全基线（进行中）**
>
> 已打通 WSL2 + ROS 2 Jazzy + micro-ROS 链路，`/cmd_vel` 手动运动和 `scripts/move.sh` 的实车点动（前进、后退、左右转、停车）均已验证。已拉取并部分编译 `~/leap_ros_ws`，`chuyun_description` 的 RViz2 模型可显示，URDF/静态 TF 可发布。
>
> **当前缺口**：TF 根节点是 `base_footprint`，尚无 `odom → base_footprint` 动态 TF；`/odom` 数据和 `chuyun_bringup` 仍待确认，完整 Nav2 暂不可用。下一步先补动态 TF，再验证 `/scan`、最小避障闭环，最后回到 Nav2。
>
> 看当前进度：[STATUS.md](STATUS.md)　·　看完整路线：[ROADMAP.md](ROADMAP.md)　·　看今日记录：[实车点动与静态 TF](docs/journal/2026-12-26-first-motion-and-static-tf.md)

## 快速入口

| 你要做什么 | 打开这个 |
| --- | --- |
| 今天要启动、测试或关闭小车 | [LEAP ROS 2 每日 runbook](docs/runbooks/leap-ros2-daily.md) |
| 小车不响应、串口缺失、环境异常 | [故障排查](docs/runbooks/leap-ros2-troubleshooting.md) |
| 看现在完成了什么、下一步做什么 | [STATUS.md](STATUS.md) |
| 看三个阶段的进阶规划与过关标准 | [ROADMAP.md](ROADMAP.md) |
| 在新电脑上从零重建 WSL2 / ROS 2 Jazzy / micro-ROS Agent | [新电脑重建手册](docs/setup/rebuild-wsl2-ros2-jazzy.md) |
| 查看环境事实、镜像踩坑和关键约束 | [环境与重建记录](docs/setup/environment.md) |
| 做一次实验并留下记录 | [实验记录模板](docs/templates/session-log.md) |

## 小车启动（最短路径）

> 首次测试、改动固件或控制逻辑后，**先架空车轮**。异常运动时先切断小车电源或按急停，再查软件。
> 清场、安全测试、关机和异常流程见[每日 runbook](docs/runbooks/leap-ros2-daily.md)。

### 日常流程：5 个脚本

> `start_ubuntu.bat` 已在本机 WSL 实测；`move.sh` 已在实车验证五个命令的动作方向和停车。`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍为本地/模拟验证，尚未完成整套实车冷启动走查；`move.sh` 的精确位移、时延和长时间稳定性也尚无定量记录。首次在新环境使用仍按每日 runbook 走查。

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

### 机器人模型、URDF 与 TF（2026-12-26 新增）

物理点动打通后，今天进一步拉取 `~/leap_ros_ws`，先编译 `leap_interfaces`，再编译 `chuyun_description`（本次只完成这两个包的编译）。启动 `ros2 launch chuyun_description display.launch.py` 后，RViz2 模型正常显示，`ros2 run tf2_tools view_frames` 可见从 `base_footprint → base_link → 左右轮及传感器/底盘等 link` 的坐标关系，说明 `robot_state_publisher` 和 URDF 已工作。

**这还不是可导航的完整 TF。** 已查看到的 TF 根节点是 `base_footprint`，没有 `odom → base_footprint` 或 `odom → base_link`。完整 Nav2 的 `controller_server` 因此报 `Timed out waiting for transform from base_link to odom` 或 `Invalid frame ID "odom" ... frame does not exist`。`/odom` 是否有数据、`chuyun_bringup` 是否包含里程计 TF 发布节点、`/scan` 是否可用都尚未确认；下一步是确认它们，必要时用最小节点补动态 TF，再依次验证 `/scan`、障碍停车/后退和 Nav2。编译、启动命令与分步待办见[每日 runbook 第 9 节](docs/runbooks/leap-ros2-daily.md)。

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
│   ├── check_leap_status.sh          # WSL：只读查看串口、Agent、话题与电池
│   └── move.sh                       # WSL：限时发布 /cmd_vel 快捷点动并尝试补零
├── docs/
│   ├── runbooks/
│   │   ├── leap-ros2-daily.md        # 小车的完整每日操作流程
│   │   └── leap-ros2-troubleshooting.md
│   ├── setup/
│   │   ├── rebuild-wsl2-ros2-jazzy.md # 新电脑从零重建上位机环境
│   │   └── environment.md            # WSL / ROS 2 / micro-ROS 环境记录
│   ├── journal/
│   │   ├── README.md                 # 实验记录索引
│   │   └── 2026-12-26-first-motion-and-static-tf.md # 实车点动与静态 TF 记录
│   └── templates/
│       └── session-log.md            # 实验与踩坑记录模板
├── .gitattributes
└── .gitignore
```

本仓库保存**计划、决策、操作手册和实验结论**。ROS 工作空间位于 WSL 的 `~/microros_ws`（micro-ROS Agent）和 `~/leap_ros_ws`（机器人描述及后续里程计等工作空间），它们不是本项目的一部分，避免把构建产物和文档混在一起。当前 `~/leap_ros_ws` 只编译了 `leap_interfaces` 和 `chuyun_description`，其余包尚未验证。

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
