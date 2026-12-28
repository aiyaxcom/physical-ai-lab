# LEAP ROS 2 小车：每日 bring-up 与安全测试

> 适用环境：Windows + WSL2 `Ubuntu-24.04` + ROS 2 Jazzy + `~/microros_ws` + usbipd-win；第 9 节的机器人描述使用 `~/leap_ros_ws`。
>
> 文档状态（2026-12-26）：手动控制、`start_ubuntu.bat` 和 `move.sh` 的实车基本动作已验证；`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍为本地/模拟验证，整套实车冷启动走查未完成。当天已实机验证机器人模型和静态 TF；`/odom`、`chuyun_bringup`、动态 TF、`/scan` 与最小避障仍是待办，按验证范围区分。
>
> 相关文档：[项目状态](<../../STATUS.md>) · [故障排查](leap-ros2-troubleshooting.md) · [实验记录模板](<../templates/session-log.md>)

## 开始前的安全底线

- 首次测试、改固件、改控制逻辑后，**先架空车轮**。确认方向、速度、停车都正确，再落地。
- 测试时车边准备好可以立刻操作的电源开关或急停方式，使用软质障碍物。
- 不要用手、脚或身体阻挡小车。
- 异常运动：**先切断小车电源**，再查 Agent、Topic、速度残留和进程。
- 同一时间只保留一个 micro-ROS Agent 和一个可信的 `/cmd_vel` 发布源。
- 结束测试前先发零速度，再关 Agent 和小车电源。

## 核心原则：先清场，再上电测试

“清场”是清掉上一次残留的**旧 Agent、旧 publisher 和旧 USB 映射**，不是清屏。

> `clear` 只是清空终端显示。它不会停止小车，也不会结束正在发布 `/cmd_vel` 的进程。

小车“上电就走”通常来自前一次 `/cmd_vel` 的残留速度或仍在运行的 publisher。正确的处理顺序是先处理旧进程，再建立新连接，连接后第一时间发零速度；不要用另一条运动命令去覆盖未知状态。

## 日常推荐：用脚本连接、检查和快捷点动

> 验证范围：`start_ubuntu.bat` 已在本机通过 `cmd.exe` 实测启动 `Ubuntu-24.04`、进入仓库根目录、透传退出码，并验证帮助、名称校验和无效发行版提示；`attach_leap_usb.bat` 通过模拟 `usbipd` 场景验证；Agent 脚本通过语法、帮助和无设备检查；状态脚本通过模拟 `BatteryState` 与 `/odom` 数据验证；`move.sh` 通过 `bash -n`、参数校验和模拟 `ros2` 发布测试，覆盖默认值与环境变量、安全上限、发布异常以及 SIGINT/SIGTERM 补零。**2026-12-26 实车验证 `move.sh` 的 `forward`、`backward`、`left`、`right`、`stop`，动作方向和停车均符合预期**；实际时长、位移、时延和长时间稳定性尚无定量记录，故障注入测试不等同于实车验证。`start_ubuntu.bat` 尚未在资源管理器双击和真实交互窗口里人工走查；`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍**尚未在实车上完成整套冷启动走查**。补齐后请把结果记录到 STATUS 和实验记录，并更新这里的验证状态。
>
> `start_ubuntu.bat`、`attach_leap_usb.bat`、`start_agent.sh` 和 `check_leap_status.sh` 不会清理旧的 `/cmd_vel` publisher，也不会自动发速度或停车。`move.sh` 只在你显式运行时发布 `/cmd_vel`；运动结束、发布失败或中断时会尽力补发一次零速度，但不清理旧 publisher，也不能保证实际停车。请先按第 0 节清场，Agent 连接后再按第 5 节发零速度。

1. **Windows：启动 Ubuntu（WSL）**

   在仓库根目录的 PowerShell 中执行，或在资源管理器中双击：

   ```powershell
   scripts\start_ubuntu.bat
   ```

   脚本默认启动 `Ubuntu-24.04`，确认发行版可用后进入仓库根目录并打开交互终端。需要其他已安装的发行版时可传入名称（仅字母、数字、点、下划线和连字符，不含空格），可用环境变量 `UBUNTU_WSL_DISTRO` 指定默认发行版（传入的参数优先），详情见 `scripts\start_ubuntu.bat --help`。需要多个 WSL 终端时，可在另一个 Windows 终端中再次运行本脚本。它只打开 Ubuntu 终端，不映射 USB、不启动 Agent，也不发送速度命令。

2. **Windows：另开 PowerShell，映射 USB**

   保持第 1 步的 Ubuntu 终端打开，接上小车 USB 数据线，另开一个 PowerShell 窗口并进入仓库根目录后运行（也可以在资源管理器中双击）：

   ```powershell
   scripts\attach_leap_usb.bat
   ```

   脚本自动识别当前已连接的 CH340 / CP210x / USB Serial 设备，需要时请求管理员权限执行 `usbipd bind`，然后执行 `usbipd attach --wsl` 到默认 WSL（本项目为 `Ubuntu-24.04`）。出现“已确认: 设备已转发到默认 WSL”后再继续。多个串口同时存在时，必须显式传入 BUSID：

   ```powershell
   scripts\attach_leap_usb.bat <BUSID>
   ```

   如果默认 WSL 不是 `Ubuntu-24.04`，按第 2 节手动指定发行版。

3. **WSL 终端 A：启动 micro-ROS Agent**

   切回第 1 步打开的 WSL 终端 A（已在仓库根目录），然后：

   ```bash
   bash scripts/start_agent.sh
   ```

   脚本自动识别唯一的 `/dev/ttyUSB*` 或 `/dev/ttyACM*`，检查旧 Agent，加载 ROS 2 Jazzy 与 `~/microros_ws`，并在前台启动 Agent。发现旧 Agent 时会询问是否停止；非交互终端使用 `--replace`。串口不是自动识别的那个时，用 `--dev <路径>` 指定；也可用 `--baud`、`--ws` 覆盖默认值。等待日志出现 `session established` / `participant created`。

4. **WSL 终端 B：只读查看状态和电池**

   另开一个 WSL 终端 B（可在另一个 Windows 终端中再次运行 `scripts\start_ubuntu.bat`），进入仓库根目录后运行：

   ```bash
   bash scripts/check_leap_status.sh
   ```

   脚本只读显示串口、Agent、残留的 `/cmd_vel` 命令行发布进程、电池（默认 `/battery_state`）、`/odom` 速度、话题、节点和 `/cmd_vel` 订阅信息。电量显示为百分比，电压和电源/健康状态来自 `sensor_msgs/msg/BatteryState`；电量不高于 20% 时给出警告。电池话题不同可用 `--battery-topic <话题>` 指定。

5. **WSL 终端 B：先发零速度，再按需快捷点动**

   确认状态后，先发送零速度（例如 `bash scripts/move.sh stop`）。确认车轮已架空，或场地、速度和断电条件都安全后，可再用快捷脚本获取物理反馈：

   ```bash
   bash scripts/move.sh forward 0.5
   ```

   还可使用 `backward`、`left`、`right`、`stop`。脚本会自己加载 ROS 2 环境；默认线速度 `0.2` m/s、角速度 `1.0` rad/s、时长 `0.5` 秒、发布频率 `10` Hz。2026-12-26 这些基本动作与停车已在实车验证；定量响应与故障边界仍待实测。完整用法、参数上限、环境变量覆盖、手动回退和异常处理见第 7 节。`move.sh` 只在你显式运行时发布 `/cmd_vel`，并尽力在结束时补零；它不替代清场或物理断电。

## 0. 清场：关闭旧会话

> 以下 0–8 节是脚本背后的手动步骤，也是脚本失败时的排查路径。

在 WSL 中检查：

```bash
pgrep -af 'micro_ros_agent|ros2 topic pub'
```

- 如果看到旧 Agent 或旧 publisher：回到原来的终端按 `Ctrl+C`，然后重新检查。
- 找不到对应终端：用 `kill <PID>` 精确结束该进程，再检查一次。
- 不要不加辨认地使用宽泛的 `pkill` / `killall`，以免结束其他 ROS 工具或无关进程。

如果状态不清楚，或者存在多个无法辨认的旧进程，做一次**彻底重置**：

1. 先切断小车电源。
2. 在 Windows PowerShell 中执行：

   ```powershell
   wsl --shutdown
   ```

3. 从本文件第 1 步重新开始。彻底重置会结束**所有** WSL 发行版，使用前确认没有其他 WSL 任务。

## 1. 打开 WSL

在 Windows PowerShell 中：

```powershell
wsl -d Ubuntu-24.04
```

后面的 Linux 命令都在这个 WSL 终端中运行。先打开 WSL，再映射 USB，避免 `usbipd attach` 时 WSL 尚未运行。

## 2. 映射 USB 串口

先给小车接上数据和电源，使用确认过的**数据线**。然后在另一个 Windows PowerShell 中查看设备：

```powershell
usbipd list
```

找到 ESP32 / USB 串口设备对应的 `BUSID`，例如 `4-4`。每次拔插 USB 或重启 WSL 后都要重新附加：

```powershell
usbipd attach --wsl --busid <BUSID>
```

如果设备状态还不是 Shared，先在**管理员 PowerShell**中执行一次：

```powershell
usbipd bind --busid <BUSID>
```

然后重新 attach。再执行 `usbipd list`，确认状态为 Attached。

> 板子亮灯不代表电脑已识别。若 Windows 看不到设备，先换一根确认能传数据的线。

## 3. 确认串口

回到 WSL：

```bash
ls -l /dev/ttyUSB0
```

如果实际设备是 `/dev/ttyUSB1` 或其他编号，以实际输出为准，后续命令相应替换。若 `/dev/ttyUSB0` 不存在，不要直接启动 Agent，转到[故障排查](leap-ros2-troubleshooting.md)。

## 4. 启动 micro-ROS Agent

在**终端 A**中：

```bash
cd ~/microros_ws
source /opt/ros/jazzy/setup.bash
source install/local_setup.bash
ros2 run micro_ros_agent micro_ros_agent serial --dev /dev/ttyUSB0 -b 921600
```

等待日志中出现：

- `session established`
- `participant created`

保持终端 A 运行。不要在另一个终端再启动第二个 Agent。

如果一直看不到 `session established`：检查小车电源、USB attach、`/dev/ttyUSB0`、是否已有旧 Agent，以及下位机固件状态。

## 5. 第一时间发零速度

在**终端 B**中：

```bash
source /opt/ros/jazzy/setup.bash
ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}"
```

这是每次启动后的第一个 `/cmd_vel` 命令。即使车辆看起来静止，也要先发零速度，清掉可能残留的速度状态。

如果命令一直等待不返回，先用 `Ctrl+C` 中断，确认 Agent 已连接、ROS 2 环境已 source，再重试。

## 6. 验证 ROS 2 链路

仍在终端 B：

```bash
ros2 topic list

ros2 topic echo /odom --once

ros2 topic hz /odom
```

检查内容：

- `/cmd_vel` 和 `/odom` 是否出现（实际 Topic 列表取决于固件，不要求与这里完全一致）。
- `/odom` 是否持续有数据，数据是否在合理范围内。
- 有无重复节点、异常 Topic 或报错。

也可以检查 `/cmd_vel` 的订阅者：

```bash
ros2 topic info /cmd_vel -v
```

## 7. 安全运动测试

先确认车轮已架空，或场地安全、速度足够低且车边有停车手段。

### 用 move.sh 快捷点动

确认 Agent 已连接，并按第 5 节先发过零速度后，可用快捷脚本快速获得小车的物理反馈。它不依赖 Nav2、TF 或雷达，只需要 `/cmd_vel` 发布链路正常，也不检查 `/leap_ros` 是否在线。脚本会加载 ROS 2 Jazzy 环境；若 `MICROROS_WS`（默认 `~/microros_ws`）下存在已编译的 `install/local_setup.bash`，会一并加载。

```bash
# 连接后先确认能发送零速度
bash scripts/move.sh stop

# 确认车轮已架空或场地安全后，再短时低速点动
bash scripts/move.sh forward 0.5
bash scripts/move.sh backward 0.5
bash scripts/move.sh left 0.5
bash scripts/move.sh right 0.5
bash scripts/move.sh stop
```

- `forward` / `backward` 只发布线速度 `x = ±LINEAR_SPEED`，`left` / `right` 分别发布正 / 负角速度 `z`，`stop` 发布全零 `Twist`。省略命令时等同 `stop`。
- 运动命令省略时长时默认 `0.5` 秒；`stop` 不接受时长。默认前进 0.5 秒的理论位移约 `0.1` 米，左转 0.5 秒约 `0.5` 弧度（约 `28.6°`）；实际结果受地面摩擦、电量、打滑影响，不能当作精确控制。
- 可用环境变量临时覆盖默认值，例如：

  ```bash
  LINEAR_SPEED=0.1 bash scripts/move.sh forward 1.0
  ANGULAR_SPEED=0.5 RATE=20 bash scripts/move.sh left 0.5
  ```

安全上限是为开环点动设置的保守值，非法参数会被直接拒绝（退出码 2），不会进入 ROS 发布：

| 参数 | 默认值 | 允许范围 | 说明 |
| --- | --- | --- | --- |
| 运动时长 `duration` | 0.5 秒 | `(0, 5]` | `forward` / `backward` / `left` / `right` 的第二个位置参数 |
| `LINEAR_SPEED` | 0.2 m/s | `(0, 0.5]` | 只影响并校验 `forward` / `backward` |
| `ANGULAR_SPEED` | 1.0 rad/s | `(0, 2.0]` | 只影响并校验 `left` / `right` |
| `RATE` | 10 Hz | 1–50 的整数 | 运动期间的发布频率 |

运动期间脚本用 `timeout` 限时循环发布 `/cmd_vel`（默认 10 Hz），到时退出后补发一次零速度；正常结束、发布异常或收到 `Ctrl+C` / `SIGTERM` 时都会尝试补零，最多等待 5 秒。补零失败会报错并返回非零状态，此时立即切断小车电源并检查 Agent、ROS 2 和 `/cmd_vel` 链路。脚本不会结束其他 publisher，也不能保证小车实际停下；异常时仍先物理断电。2026-12-26 **实车基本验证通过**：`forward`、`backward`、`left`、`right`、`stop` 的动作方向和停车符合预期。实际持续时间、位移、响应时延、不同地面/电量下的重复性、中断或补零失败时能否安全停车仍待定量记录或故障演练；首次在新环境使用或改动脚本后仍先架空车轮。

### 手动点动（脚本失败时的回退）

以下是脚本背后的手动操作。先确认车轮已架空，或场地安全、速度足够低且车边有停车手段。

```bash
# 再次确认零速度
ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}"

# 给一次小速度，确认方向
ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.1}, angular: {z: 0.0}}"

# 马上停车
ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}"
```

建议把停车命令留在单独终端，或使用终端历史快速重发。首次只测低速、短时；确认停车可靠后再扩大测试范围。

不要手动运行没有超时和自动补零的持续循环 `ros2 topic pub` 做首次测试；日常点动优先用上面的 `move.sh`（它有硬超时并尝试补发零速度，但同样不保证实际停车）。若必须手动循环发布，按 `Ctrl+C` 后仍要立即补发一次零速度，并准备随时断电。

异常处理：

- 车没有按预期停车，或出现持续运动：立即切断小车电源，再排查。
- `/odom` 不动或跳变：先停在原地，不要继续加控制逻辑。
- 发零速度后仍运动：优先怀疑旧 publisher 仍在运行，或通信/固件问题；先断电，再清场。

## 8. 收尾

1. 发零速度：

   ```bash
   ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}"
   ```

2. 在终端 A 按 `Ctrl+C` 停止 Agent。
3. 关闭所有速度发布终端。
4. 关闭小车电源。
5. 可选：在 Windows PowerShell 中断开 USB：

   ```powershell
   usbipd detach --busid <BUSID>
   ```

6. 记录本次结果（用了哪条命令、观察到了什么、有没有异常）。模板见[实验记录模板](<../templates/session-log.md>)。

## 9. 模型、URDF 与静态 TF 检查（2026-12-26 已实机通过）

这一节承接完整 Nav2 试跑中的 TF 报错，先验证机器人描述和原始里程计。它只涉及模型显示、坐标变换和只读检查；不代替运动测试的安全底线。以下“已实机验证”只覆盖模型显示、静态 TF 和两个包的构建，**不把后续 P0–P4 待办写成已通过**。

### 9.1 已验证：先编译接口，再编译描述

`~/leap_ros_ws` 是独立于本项目仓库的 WSL 工作空间，说明见[环境记录](../setup/environment.md)。本次从上游仓库 `https://github.com/czu963889306-dev/leap_ros_ws.git` 拉取后，只按下面顺序编译两个包；上游 commit 与其他包的可用性尚未归档。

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

`chuyun_description` 依赖 `leap_interfaces`；先构建并 source 后者，再构建前者。只看到 ROS 自带包或第一次就同时编译两个包，可能因接口包尚未生成而失败。`chuyun_bringup` 等其余包本次未编译、未验证。

### 9.2 已验证：模型可显示，静态 TF 非空

终端 A：

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 launch chuyun_description display.launch.py
```

当天结果：RViz2 模型正常显示。另开一个已加载同一工作空间的 WSL 终端 B：

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 run tf2_tools view_frames
```

当天从 `view_frames` 看到的坐标关系（按交接整理为树形文本，并非原始生成文件）：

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

这说明 `robot_state_publisher` 和 URDF 已工作：模型可见、部件之间有静态坐标关系。但 TF 的根是 `base_footprint`，**没有 `odom → base_footprint` 的动态关系**。`laser_frame`、`imu_link` 出现只说明 URDF 定义了 frame，不能推出激光雷达/IMU 驱动已启动、`/scan` 或 `/imu` 有数据、坐标轴与外参已校准。

早期完整 Nav2 试跑时，`controller_server` 实测报：

```text
Timed out waiting for transform from base_link to odom
Invalid frame ID "odom" ... frame does not exist
```

当时 TF 树为空；现在模型树已通，但动态 `odom` 关系仍缺失。排查顺序是先确认原始里程计与上游 bringup，而不是先调导航参数或反复重启完整 Nav2。完整 Nav2 的具体启动命令当次未归档，不在此处写成已验证步骤。

### 9.3 P0：确认 `/odom` 与 `chuyun_bringup`（待执行）

在加载了 `~/leap_ros_ws` 覆盖层的终端执行只读检查：

```bash
ros2 topic list -t
ros2 topic info /odom -v
ros2 topic echo /odom --once
cat ~/leap_ros_ws/chuyun_bringup/launch/chuyun_bringup.launch.py
```

- 记录 `/odom` 是否存在、有没有发布者与订阅者、消息类型、是否实际输出、数值是否合理。**尚未确认是否持续发布**；`echo --once` 一直等待时用 `Ctrl+C`，不要据此编造数据。
- 检查 `chuyun_bringup.launch.py` 是否已经包含里程计或 TF 发布节点。当前只是待查看的文件，**不能断言上游已有或没有**。可搜索 `odom`、`tf`、`robot_state_publisher` 等关键字，并结合 `ros2 topic info -v` 与 `view_frames` 验证，不只看 launch 文件名字。

### 9.4 P1–P2：复用或补齐动态 TF，再验证完整树（待执行）

- **若上游 bringup 已提供所需节点**：优先复用它，避免另写节点重复发布 `odom` 变换。当前尚未验证 `chuyun_bringup` 能构建；确认包可构建后再尝试其 bringup 启动，例如（仅示意，**未实机验证**）：

  ```bash
  ros2 launch chuyun_bringup chuyun_bringup.launch.py
  ```

  先看实际 launch 参数与节点清单，避免同时重复启动冲突的模型/传感器节点；若与 `chuyun_description display.launch.py` 重复，只保留一套 `robot_state_publisher` 和同一 TF 的唯一发布者。
- **若上游没有提供发布者**：计划在仓库 `experiments/01-leap-ros2/` 中放置最小 Python 节点，订阅 `/odom`，把原始位姿/速度转换为 TF 并发布 `odom → base_footprint`。**该节点目前尚未实现，也没有实车通过记录。** 先以 P0 确认的消息类型和语义为准：若已经是带位姿的 Odometry 就以时间戳对齐其 pose；若只是 Twist 速度，则需要在节点内按时间积分得到位姿，不能把速度直接当成变换。还要注意 frame 命名、时间戳、积分漂移以及不可与上游重复发布；不要先写死参数假定原始里程计完美。
- 补齐后启动所需节点，再运行 `ros2 run tf2_tools view_frames`，目标是看到 `odom → base_footprint → base_link → laser_frame / imu_link / ...` 全部连通。只有实测查看后才能把 P1–P2 勾为完成；本文件更新时间点仍是“动态 TF 缺失”。

### 9.5 P3：确认 `/scan`，做最小避障闭环（待执行）

TF 链补齐后，先只验证激光雷达数据，再实现最小近场安全逻辑；这些都应先于重新跑完整 Nav2。

```bash
ros2 topic list -t
ros2 topic echo /scan --once
ros2 topic hz /scan
```

- 检查 `/scan` 是否存在、消息类型、是否持续有数据、频率/量程/角度是否符合预期；在 RViz2 添加 LaserScan 显示并选择实际话题与可用 Fixed Frame，确认方向和数据合理。当前这些尚未确认。
- 最小闭环节点尚未实现或实车验证。计划读取正前方扇区，设置起始阈值 30 cm，低速、用软质障碍验证“检测到障碍 → 停车 → 按设计后退 → 停车/等待”。不要用手或身体阻挡，也不要在没有低速停车/断电保证前实跑。
- 记录检测到发布零速度的延迟、实际刹停距离、误触发与漏触发；若低速刹停距离超过阈值，应降速或提前触发，而不是只改阈值掩盖问题。

### 9.6 P4：最后再回到完整 Nav2（暂缓）

只有完整 TF、`/scan` 数据、原始里程计与最小停车/后退闭环有实车证据后，才重新启动完整 Nav2，检查 `controller_server` 不再报 `odom` 缺失，再做低速导航测试。当前状态是**早期试跑失败、暂缓**，不是导航已可用。最新进展与证据缺口同步在 [STATUS](../../STATUS.md) 和[本次实验记录](../journal/2026-12-26-first-motion-and-static-tf.md)。

## 一页 Checklists

**启动前**

- [ ] 车轮已架空，或场地与速度安全条件已确认
- [ ] 上次的 Agent / publisher 已清理
- [ ] 小车 USB 使用数据线
- [ ] WSL 已启动
- [ ] `usbipd list` 中设备为 Attached
- [ ] `/dev/ttyUSB0` 存在
- [ ] Agent 已出现 `session established`
- [ ] 已通过状态脚本确认电池电量和电压（不显示时先排查电池话题）

**测试前**

- [ ] 已发送零速度
- [ ] `/odom` 有持续数据且合理
- [ ] 确认没有旧的 `/cmd_vel` 发布源
- [ ] 车边有可立即操作的断电或急停方式

**收尾**

- [ ] 已发送零速度
- [ ] Agent 已停止
- [ ] 运动终端已关闭
- [ ] 小车已断电
- [ ] 已记录本次结果

**调试 URDF / TF 时增加**

- [ ] 已加载 `/opt/ros/jazzy/setup.bash` 与 `~/leap_ros_ws/install/setup.bash`
- [ ] 已确认 TF 发布者唯一，没有重复的 `robot_state_publisher` 或重复 `odom` 变换
- [ ] 若 `view_frames` 中已有 `odom → base_footprint → base_link → ...`，再做导航；只看到模型树不算通过

## 待补充

- 激光雷达、IMU 的启动步骤。
- EKF、SLAM、Nav2 的启动顺序和安全检查。
- 30 cm 障碍急停闭环的测试步骤。
- 继续实车走查 `attach_leap_usb.bat`（UAC bind、默认 WSL 转发）、`start_agent.sh`、`check_leap_status.sh` 和电池显示；当前仍为本地/模拟验证。`move.sh` 基本动作已实车通过，还需补实际时长、位移、响应、重复性和中断/补零失败的定量或故障记录。
- 在资源管理器双击 `start_ubuntu.bat`，在真实交互终端窗口中人工确认使用体验（当前仅通过 `cmd.exe` 自动化验证）。
- 确认 `/battery_state` 的实车电量、电压字段是否有效，以及刷新周期和低电量表现。
- 归档 `~/leap_ros_ws` 上游 commit、原始构建日志脱敏摘要和实际 `view_frames` 图；当前只有交接的模型/静态树结果，P0 的 `/odom` 与 `chuyun_bringup` 仍未确认。
- 补 `/odom` 原始数据/动态 TF 实车证据、`/scan` 与 `/imu` 数据验证；动态 TF 发布节点、30 cm 最小障碍停车/后退节点和完整 Nav2 恢复步骤均尚未实现或尚未验证。
- 完整流程（脚本或手动）冷启动验证后，把结果和日期记录到 [STATUS.md](<../../STATUS.md>) 和实验记录。
