# LEAP ROS 2 小车：每日 bring-up 与安全测试

> 适用环境：Windows + WSL2 `Ubuntu-24.04` + ROS 2 Jazzy + `~/microros_ws` + usbipd-win；第 9 节的机器人描述使用 `~/leap_ros_ws`。
>
> 文档状态（2026-12-29）：手动控制、`start_ubuntu.bat` 和 `move.sh` 的实车基本动作已验证；`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍为本地/模拟验证，整套实车冷启动走查未完成。`chuyun_bringup` 已实机启动，预置 EKF 发布完整 TF，`/odom` 与 `/scan` 已首次确认有数据；实验节点 `obstacle_stop.py` 的最小“前向近场触发后退、障碍移开后停止”响应已实车基本验证，参数硬编码、量化与失败模式验证未完成，M1.8 尚未全部验收；IMU 独立验证、安装外参、SLAM 与完整 Nav2 尚未验收。详见第 9、10 节。新增的 `start_leap_bringup.sh` 已完成本地校验与模拟调用，尚未用该封装做实车启动走查，详见第 9.2 节。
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

> 验证范围：`start_ubuntu.bat` 已在本机通过 `cmd.exe` 实测启动 `Ubuntu-24.04`、进入仓库根目录、透传退出码，并验证帮助、名称校验和无效发行版提示；`attach_leap_usb.bat` 通过模拟 `usbipd` 场景验证；Agent 脚本通过语法、帮助和无设备检查；状态脚本通过模拟 `BatteryState` 与 `/odom` 数据验证；`move.sh` 通过 `bash -n`、参数校验和模拟 `ros2` 发布测试，覆盖默认值与环境变量、安全上限、发布异常以及 SIGINT/SIGTERM 补零。**2026-12-26 实车验证 `move.sh` 的 `forward`、`backward`、`left`、`right`、`stop`，动作方向和停车均符合预期**；实际时长、位移、时延和长时间稳定性尚无定量记录，故障注入测试不等同于实车验证。`start_leap_bringup.sh` 已通过 `bash -n`、帮助与参数校验、安装脚本缺失/覆盖层加载失败/找不到 `ros2` 或 `chuyun_bringup` 的错误分支以及模拟 `ros2` 调用验证（默认与覆盖工作空间、launch 参数和退出码透传），**尚未用该脚本实机启动 bringup**。`start_ubuntu.bat` 尚未在资源管理器双击和真实交互窗口里人工走查；`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍**尚未在实车上完成整套冷启动走查**。补齐后请把结果记录到 STATUS 和实验记录，并更新这里的验证状态。
>
> `start_ubuntu.bat`、`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 和 `start_leap_bringup.sh` 不会清理旧的 `/cmd_vel` publisher，也不会自动发速度或停车。`start_leap_bringup.sh` 只加载环境并启动 bringup，自身不调用 `ros2 topic pub`；bringup 内含手柄遥操节点，仍须先清场并确认没有旧速度残留或重复发布源。`move.sh` 只在你显式运行时发布 `/cmd_vel`；运动结束、发布失败或中断时会尽力补发一次零速度，但不清理旧 publisher，也不能保证实际停车。请先按第 0 节清场，Agent 连接后再按第 5 节发零速度。
>
> 实验节点 `experiments/01-leap-ros2/obstacle_stop.py` 不在上述六个日常脚本内：它会持续发布 `/cmd_vel`（触发后后退、无触发时发零），仅用于第 10 节的近场闭环测试，不能和 `move.sh`、手柄遥操或其他发布源同时使用。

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

## 9. 机器人 bringup、完整 TF 与感知检查（2026-12-29 更新）

这一节记录 `~/leap_ros_ws` 从模型显示到动态 TF、里程计与雷达首次接通的结果。它不代替运动测试的安全底线：涉及实车运动、避障或导航时仍先清场、架空或确认低速安全条件，异常先切断小车电源。

**截至最新交接已实机确认**：`chuyun_bringup` 及依赖构建、启动；`view_frames` 完整 TF；`/odom` 的 `echo --once` 有 pose/twist；`/scan` 存在、约 10 Hz、`echo --once` 字段合理；RViz2 RobotModel/TF 已检查。后续同一日期又由 `obstacle_stop.py` 实车确认了最小前向触发后退与障碍移开后停止，见第 10 节。**仍未完成**：IMU 独立数据/外参、两传感器 5 分钟稳定验收、原始与融合对比、最小闭环节点的量化/重复性与完整安全验收、SLAM 建图、完整 Nav2 正式实跑。预置 EKF 运行不等于 M1.5 实验通过。

### 9.1 已验证：构建 bringup 及依赖

`~/leap_ros_ws` 是独立于本项目仓库的 WSL 工作空间，来源为上游 `https://github.com/czu963889306-dev/leap_ros_ws.git`。2026-12-26 已先编译 `leap_interfaces`、`chuyun_description`；2026-12-29 在同一工作空间增量构建 bringup 及依赖。当前可复用的增量命令：

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
colcon build --packages-up-to chuyun_bringup
source install/setup.bash
ros2 pkg list | grep -E "leap_interfaces|chuyun_description|chuyun_bringup|chuyun_joy"
```

- `chuyun_bringup` 依赖 `chuyun_joy`、`chuyun_joy_teleop`；本次用 `--packages-up-to chuyun_bringup` 一次构建 bringup 和所需依赖。交接的包可见性检查通过。
- 这不等同于一次干净环境重建或验证了上游所有包；上游 commit、构建耗时/警告和原始日志未归档。从新机器重建的已验证分步顺序见[重建手册第 12 节](../setup/rebuild-wsl2-ros2-jazzy.md)。

### 9.2 启动 `chuyun_bringup`（手动命令已验证；可用快捷脚本）

2026-12-29 新增快捷封装。在仓库根目录的 WSL 终端（如果还开着小车 Agent，可另开一个终端）执行：

```bash
bash scripts/start_leap_bringup.sh
```

脚本默认加载 `/opt/ros/jazzy/setup.bash` 与 `$HOME/leap_ros_ws/install/setup.bash`，确认 `chuyun_bringup` 包可见后，用 `exec ros2 launch chuyun_bringup chuyun_bringup.launch.py` 在前台启动。工作空间默认是 `~/leap_ros_ws`，可用 `--ws <目录>` 或环境变量 `LEAP_ROS_WS` 覆盖（`--ws` 优先）；`bash scripts/start_leap_bringup.sh --help` 查看完整说明。保持终端运行，按 `Ctrl+C` 停止。脚本不映射 USB、不启动 Agent、自身不调用 `ros2 topic pub`，也不会停止旧节点；bringup 内含手柄遥操节点，启动前仍应先清场并确认无旧 `/cmd_vel` 残留或重复的 bringup、`robot_state_publisher`、EKF、TF/速度发布源。

该封装的帮助、参数校验、安装脚本缺失、覆盖层加载失败、找不到 `ros2` 或 `chuyun_bringup` 的失败分支，以及工作空间默认值/覆盖、launch 参数和退出码透传已通过本地模拟验证；**尚未用这个封装脚本实车启动 bringup**。下面保留此前已经实机验证的手动等价命令，供理解步骤或排查回退：

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
source install/setup.bash
ros2 launch chuyun_bringup chuyun_bringup.launch.py
```

交接确认该 launch 包含：

- `display.launch.py`（URDF / `robot_state_publisher`）；
- `ekf_input_adapter`（传感器协方差）；
- `ekf_filter_node`（`robot_localization`，融合轮式里程计 + IMU，发布 `odom → base_footprint`）；
- `gamepad_node` / `joy_teleop_node`（无手柄时会重连，不影响核心 TF）。

`chuyun_bringup` 是当前底盘 + 状态估计 + TF 的核心；做导航、建图或可视化时应保持运行。它已经包含模型/状态估计部分，不要同时再单独启动 `chuyun_description display.launch.py` 造成重复发布，也不要按 2026-12-26 的旧计划自写动态 TF 节点。只启动描述包只能得到 `base_footprint` 以下的模型树，不是完整 TF 的启动命令。无手柄时的重连日志不能单独判为核心 TF 失败。

### 9.3 已验证：`view_frames` 完整 TF

另开 WSL 终端，加载 ROS 2 与同一 `~/leap_ros_ws` 覆盖层，然后查看：

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 run tf2_tools view_frames
```

2026-12-29 交接看到的完整树（按关系整理为可读示意，不是原始生成文件）：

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

- `odom → base_footprint` 约 29 Hz，交接说明由 `ekf_filter_node` 发布。
- 2026-12-26 仅看到 `base_footprint → base_link → ...` 的情况已过时；当前完整树已连通，不再需要自补 `odom` 变换。
- 实际 `view_frames` 生成文件、各边独立频率和抖动测量未归档。出现完整树表示 TF 前置打通，不等于 SLAM/Nav2 已验收。

### 9.4 已验证的 RViz2 检查与已知显示现象

1. Fixed Frame 改为 `odom`。
2. Add → RobotModel、TF，确认状态。交接报告 RobotModel 的 Status 正常，说明 URDF / mesh 可加载。
3. 同时勾选 TF 时，模型一度显示成“管子”；取消勾选 TF 后恢复正常。

“管子”的根因尚未定论，交接推测是 RViz2 同时渲染 RobotModel 与 TF 时的刷新/资源竞争，WSL2 下软件渲染负载较高。它不影响已通过 `view_frames` 确认的核心 TF 数据，但不能据一次取消勾选就声称根因或性能问题已经解决。可这样降低可视化负载：

- TF 仅在需要检查时勾选；
- 降低 RViz2 Frame Rate 到 10–15，关闭不必要显示项；
- 验证完关闭 RViz2，需要时再开，避免长时间软件渲染导致发热；
- 不把显示异常当成 URDF/TF 丢失，不先重装模型或状态估计。

### 9.5 `/odom` 已确认：pose/twist 有数据

在加载相同覆盖层的终端只读检查：

```bash
ros2 topic info /odom -v
ros2 topic echo /odom --once
```

2026-12-29 的 `echo --once` 已收到输出：

- `frame_id: odom`
- `child_frame_id: base_link`
- pose 和 twist 有数据。

这里保留的是 `/odom` **消息头字段**；TF 中 `odom → base_link` 的链路经过 `base_footprint`，不要把消息头与 TF 发布边混写。`/odom` 的具体发布节点、持续频率、原始漂移，以及预置 EKF 的输入/输出 topic、参数和融合效果未整理，仍属于后续 M1.5 证据。`echo --once` 只证明当次有数据，不保证连续或定位精度。

### 9.6 `/scan` 已确认：约 10 Hz、`laser_frame`

只读检查：

```bash
ros2 topic list | grep scan
ros2 topic hz /scan
ros2 topic echo /scan --once
```

2026-12-29 交接结果：

```text
/scan
average rate: ~10Hz
frame_id: laser_frame
angle_min: 0.0
angle_max: ~6.2657
angle_increment: ~0.01745
range_min: ~0.02
range_max: 12.0
```

频率与数据正常是交接报告；原始测距数组、至少 5 分钟的连续记录、异常样本和原始日志未归档。交接未报告在 RViz2 中添加 LaserScan 的验证。后续 `obstacle_stop.py` 实车试验确认了雷达前方角度与车体动作方向对齐，为前向扇形映射提供了行为证据；但雷达型号、接口、供电、安装外参和映射误差仍未归档，不能只凭 `range_max: 12.0` 推断安全范围。

**IMU 的边界**：预置 `ekf_filter_node` 配置以轮式里程计与 IMU 为输入，但交接未给出 `/imu` 独立话题数据、频率、量纲、轴向或安装外参的验收记录；静态 `imu_link` 或 EKF 使用 IMU 配置不等于已完成 M1.4。

### 9.7 最小闭环基本验证后的下一步

- **早期报错现在如何定位**：2026-12-26 的 `controller_server` 报 `Timed out waiting for transform from base_link to odom` 和 `Invalid frame ID "odom" ... frame does not exist`，当时只到静态树；2026-12-29 用 `chuyun_bringup` 启动预置 EKF 后已提供动态 `odom → base_footprint`，这个前置阻塞解除。此后没有正式复跑完整导航的报告，不能写成所有报错都已在导航启动中消失，更不能写成导航可用。
- **最小安全闭环（M1.8）基本行为已实车验证，完整过关条件未齐**：第 10 节的 `obstacle_stop.py` 用正前方 ±30°、30 cm 阈值触发 `-0.10 m/s` 后退并刷新 0.5 秒窗口，实车确认后退方向正确、障碍移开后停止、雷达前方对齐。参数仍硬编码，仅前向、无后向保护、无独立扫描丢失告警；尚未记录检测到发布零速度的延迟、实际刹停距离、后退总位移、重复性、误/漏触发和失败模式。下一步先补齐这些量化与工程化证据；若刹停距离超过阈值，先降速或提前触发，不能只改阈值。测试用低速、软质障碍、车后净空、可立即操作的物理断电方式，不用手或身体阻挡。
- **SLAM / Nav2 尚未正式验收**：M1.8 过关证据补齐后，再按先建图/保存加载地图、后点到点导航的顺序低速验证，检查生命周期节点、TF、costmap、失败和恢复行为。不要靠反复重启或调导航参数代替验证。
- **并行补证据**：传感器型号/接口/供电/安装方向与外参、`/imu` 与 `/odom` 来源/频率/数值、两传感器 5 分钟稳定性、原始里程计 vs 预置 EKF 对比、RViz2 显示/负载的量化观察。交接没有给出的原始日志、图文件和性能指标不补写。

完整经过与边界见[2026-12-29 bringup 实验记录](../journal/2026-12-29-bringup-tf-odom-scan.md)、[最小避障闭环实验记录](../journal/2026-12-29-obstacle-stop-minimal-loop.md)、[STATUS](../../STATUS.md) 与[ROADMAP](../../ROADMAP.md)。

## 10. 最小避障闭环：`obstacle_stop.py`（2026-12-29 实车基本验证）

这一节说明如何运行已实车验证的反应式近场后退节点。它把 `/scan` 和 `/cmd_vel` 接成一条真实反馈链路，**不是完整避障，也不是防撞认证**。仓库里的路径是 `experiments/01-leap-ros2/obstacle_stop.py`；它是实验脚本，不是 `scripts/` 下的日常封装，也不能用 `ros2 run` 启动。交接经过和代码边界见[最小避障闭环实验记录](../journal/2026-12-29-obstacle-stop-minimal-loop.md)。

### 10.1 运行前与启动命令

1. 保持 Agent 与 `chuyun_bringup` 运行，确认 `/scan` 有数据且 `/cmd_vel` 控制链路正常；若刚做过其他点动，先结束那些终端上的 publisher。不要同时运行 `move.sh`、手柄遥操或其他可能写 `/cmd_vel` 的节点。
2. 准备低速、软质障碍、车后净空的测试条件，并确保车边有可立即操作的断电或急停方式。首次在新环境运行先架空确认方向；不要用手、脚或身体阻挡小车。
3. 在仓库根目录的另一个 WSL 终端运行：

   ```bash
   cd ~/physical-ai-lab
   source /opt/ros/jazzy/setup.bash
   source ~/leap_ros_ws/install/setup.bash
   python3 experiments/01-leap-ros2/obstacle_stop.py
   ```

启动看到 `[INFO] obstacle_stop started`。保持前台运行；测试结束时按 `Ctrl+C`，确认零速度已发出并观察车轮停止，再按第 8 节收尾。异常运动一律先切断小车电源。

### 10.2 当前代码实际做什么

- 用 `BEST_EFFORT` QoS 订阅 `/scan`（`sensor_msgs/msg/LaserScan`），只保留有限且在 `range_min`–`range_max` 范围内、角度在正前方 ±30° 内的读数。用 `angle_min + i * angle_increment` 算角度；没有有效前向读数时回调直接返回。2026-12-29 实车确认雷达前方角度与动作方向对齐，未归档角度误差或完整外参标定。
- 前向有效最小距离**严格小于 30 cm** 时，打印 WARN `Obstacle at <距离> m, stopping/backing`，并把后退截止时间刷新为“当前时刻 + 0.5 秒”。没有障碍时不进入这个分支；已有窗口要到截止时间才过期。
- 一个 100 ms 定时器持续向 `/cmd_vel` 发布 `geometry_msgs/msg/Twist`：窗口内 `linear.x=-0.10 m/s`，否则 `linear.x=0.0`，`angular.z=0.0`。所以它触发后是低速直线后退，不会前进、转向或绕行；障碍持续存在会不断续期，窗口到期且没有新触发才恢复持续发零。

| 当前硬编码项 | 值 | 说明 |
| --- | --- | --- |
| 前向视野 | ±30° | 只在此扇区找最小有效距离 |
| 触发阈值 | 30 cm | 最小值 `< 0.30 m`；不是可配置 ROS 参数 |
| 后退速度 | `-0.10 m/s` | `linear.x` 为负 |
| 后退窗口 | 0.5 秒 | 每次触发刷新；持续触发会持续续期 |
| 发布周期 | 0.1 秒（10 Hz） | 窗口内发后退，否则发零 |

### 10.3 已实车观察到的结果

交接给出的日志样例：

```text
[INFO] obstacle_stop started
[WARN] Obstacle at 0.16 m, stopping/backing
[WARN] Obstacle at 0.15 m, stopping/backing
[WARN] Obstacle at 0.13 m, stopping/backing
```

交接实测结果：小车在后退；方向正确；障碍移开后停止；雷达前方角度对齐。基本“前方近场检测 → 低速后退 → 障碍移开后停止”的实时控制闭环已得到物理反馈。

**证据边界**：三条 WARN 是样例，没有完整原始日志或时间戳。交接未提供检测→发布零速度的延迟、实际刹停距离、障碍移开后的停止延迟、后退总位移、成功率、误/漏触发次数，也未说明当次障碍材质、速度档、是否架空/落地或断电安排；不补写这些数据。`0.5 秒 × 0.10 m/s = 0.05 m` 只是单个无续期窗口的理论位移，不是实测刹停距离，也不是持续触发时的最大后退距离。

### 10.4 安全边界与已知风险

- **只监测前方 ±30°**：小车后退时不检查车后，后方有人、易损物或其他障碍时不能依靠该节点保护；保持车后净空并准备物理断电。
- **持续触发会续期**：只要障碍仍在触发区，窗口就不断刷新，小车会继续后退，不能把 0.5 秒当作总运动时长上限。
- **没有自主前进/转向/规划**：它只是直接后退保护器，不能替代导航、避障算法或安全认证。
- **扫描健康未加固**：无有效前向读数时直接返回，没有独立的扫描丢失/过期告警或 watchdog；延迟、噪声、漏检及遮挡场景未验证。
- **退出补零是尽力而为**：代码在 `KeyboardInterrupt` 后经 `finally` 尝试发布一次全零 `Twist`，再销毁节点。没有独立实车证据证明强杀、系统故障、DDS 或供电异常时也能停车；必要时先物理断电再排查。
- **参数硬编码、日志逐次打印**：当前阈值/角度/速度/窗口没有 CLI 或 ROS 参数；持续检测会不断打印 WARN，未验证长时日志与资源影响。
- **单发布源**：`obstacle_stop.py` 即使没有触发也每 0.1 秒发布零，运行期间不要再用 `move.sh`、手柄遥操或手写 `ros2 topic pub` 驱动同一 `/cmd_vel`。测试结束后先按 `Ctrl+C` 并确认停车。

### 10.5 下一步待补（不冒称为已验证）

1. 用带时间戳的重复低速测试补 M1.8 过关证据：记录多次触发/释放、滞后、停止行为、实际刹停与后退距离、失败次数及测试条件；用软质障碍和可立即物理断电条件，不用身体阻挡。
2. 工程化实验节点：把 30 cm、±30°、`-0.10 m/s`、0.5 秒做成可配置参数；补扫描新鲜度/丢失处理或明确告警、日志限频、迟滞/状态反馈、车后安全及独立退出补零实测。
3. 继续补 IMU/安装外参/两传感器稳定性/EKF 对比；M1.8 完整过关后再正式低速验证 SLAM/Nav2，不把本次基本响应扩大成导航或完整避障通过。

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
- [ ] 需要速度反馈或导航时，已按第 9 节确认 `/odom` 有数据，并了解其当次验证范围
- [ ] 确认没有旧的 `/cmd_vel` 发布源
- [ ] 车边有可立即操作的断电或急停方式

**收尾**

- [ ] 已发送零速度
- [ ] Agent 已停止
- [ ] 运动终端已关闭
- [ ] 小车已断电
- [ ] 已记录本次结果

**启动 `chuyun_bringup` / 检查 TF 与感知时增加**

- [ ] 已加载 `/opt/ros/jazzy/setup.bash` 与 `~/leap_ros_ws/install/setup.bash`
- [ ] 用 `bash scripts/start_leap_bringup.sh` 或等价的手动 `ros2 launch chuyun_bringup chuyun_bringup.launch.py` 启动；未重复启动 `robot_state_publisher`、EKF 或自写的 `odom` TF 发布者
- [ ] 没有额外启动重复发布，且 `view_frames` 能看到 `odom → base_footprint → base_link → ...`，不是只有模型树；需要时再用 `ros2 topic info /tf -v` 核对发布者
- [ ] `/odom` 的 `echo --once` 有 pose/twist；`/scan` 存在且 `echo --once` 字段合理（仅数据检查，不会触发避障）
- [ ] 做避障/导航前已核对 `/scan` 正前方扇区、速度与安全距离；RViz2 需要时才开，Fixed Frame 为 `odom`，完成关闭以减轻 WSL2 软件渲染负载

**运行 `experiments/01-leap-ros2/obstacle_stop.py` 时增加**

- [ ] Agent 与 `chuyun_bringup` 正常运行，终端已加载 ROS 2 Jazzy 和 `~/leap_ros_ws/install/setup.bash`；在仓库根目录用 `python3 experiments/01-leap-ros2/obstacle_stop.py` 启动
- [ ] `/cmd_vel` 只有这个可信发布源，没有 `move.sh`、手柄遥操、手动 publisher 或旧节点同时驱动；测试结束先按 `Ctrl+C` 再确认停车
- [ ] 清楚它只有 ±30°/30 cm 前向触发、`-0.10 m/s`、0.5 秒续期窗口：不是完整避障，后退时不看车后，持续触发会持续后退，参数硬编码且无独立扫描 watchdog
- [ ] 已准备低速、软质障碍、车后净空和可立即操作的物理断电；首次或异常时先架空/断电，不依赖软件补零保证安全
- [ ] 记录量化证据时同步保存带时间戳的日志、测试条件和重复结果；不把 0.5 秒×0.10 m/s 的名义值当成实测刹停距离

## 待补充

- 补齐激光雷达型号/接口/供电/安装外参，以及 IMU 独立驱动、数据、轴向与安装外参；记录 60 秒稳定性与 5 分钟稳定验收。
- 整理预置 EKF 的参数、输入/输出 topic、协方差来源；补原始轮式里程计与融合结果对比，检查是否只有单一 TF 发布者。
- 已由 `obstacle_stop.py` 实车基本验证 ±30°/30 cm 前向触发、`-0.10 m/s` 后退、障碍移开后停止与雷达前向对齐；继续补可配置参数、带时间戳的重复测试、检测→零速度延迟、实际刹停/后退距离、误/漏触发、持续续期、车后不可见、扫描丢失/无效及退出补零的失败模式验证，M1.8 尚未全部过关。
- SLAM 建图/地图读写与完整 Nav2 的启动顺序、生命周期检查和安全验证；静态 TF 已补齐不再是当前待办，但没有正式实跑通过记录。
- 继续实车走查 `attach_leap_usb.bat`（UAC bind、默认 WSL 转发）、`start_agent.sh`、`check_leap_status.sh` 和电池显示；当前仍为本地/模拟验证。`start_leap_bringup.sh` 也完成本地模拟验证，还需实车走查它能否按预期启动、在 `Ctrl+C` 后退出并与手动命令等价；当前不把它记为实车验证。`move.sh` 基本动作已实车通过，还需补实际时长、位移、响应、重复性和中断/补零失败的定量或故障记录。
- 在资源管理器双击 `start_ubuntu.bat`，在真实交互终端窗口中人工确认使用体验（当前仅通过 `cmd.exe` 自动化验证）。
- 确认 `/battery_state` 的实车电量、电压字段是否有效，以及刷新周期和低电量表现。
- 归档 `~/leap_ros_ws` 上游 commit、原始构建日志/警告脱敏摘要、实际 `view_frames` 生成文件和 TF 各边频率；不要把交接整理图当原始文件。
- 归档 `/odom`、`/scan`、`/imu` 的原始数据和至少 5 分钟连续记录，补 RViz2 LaserScan 显示与正前方扇区映射；目前只有交接的当次取值/频率和一次 `echo` 观察。
- 记录 RViz2 同时开 TF 时模型变“管子”的复现条件、性能和根因；目前只有观察与软件渲染负载推测。EKF 融合对比、30 cm 最小闭环的量化/重复性/完整安全验收、SLAM/Nav2 恢复验证均尚未完成；不要把基本闭环验证写成这些项目已通过。
- 完整流程（脚本或手动）冷启动验证后，把结果和日期记录到 [STATUS.md](<../../STATUS.md>) 和实验记录。
