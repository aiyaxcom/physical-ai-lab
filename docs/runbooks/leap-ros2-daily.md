# LEAP ROS 2 小车：每日 bring-up 与安全测试

> 适用环境：Windows + WSL2 `Ubuntu-24.04` + ROS 2 Jazzy + `~/microros_ws` + usbipd-win；第 9 节的机器人描述使用 `~/leap_ros_ws`。
>
> 文档状态（2027-01-01 晚间）：手动控制、`start_ubuntu.bat`（经 `cmd.exe`）和 `move.sh` 的实车基本动作已验证；`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh` 仍只做本地/模拟验证，整套实车冷启动走查未完成。`chuyun_bringup` 的预置 EKF 已实机确认 TF、`/odom`、`/scan` 等链路；当晚交接又报告 `/imu`、`/odometry/filtered` 有正常频率。`obstacle_stop.py` 的最小响应已实车基本验证，但参数量化与完整安全验收未完成（M1.8 尚未全部过关）；IMU 独立驱动、轴向与安装外参仍未验收。`start_leap_bringup.sh`、`start_leap_mapping.sh`、`start_leap_nav2.sh` 仍只有本地校验或隔离模拟，尚未用封装完成整套实车走查。
>
> 2027-01-01 晚间 SLAM 进展：修复 `start_rviz2.sh` 的 AMENT 误报后，已实机通过封装打开 RViz2 并正常显示 RobotModel；`package://` mesh 报错的根因是启动环境未完整 source `~/leap_ros_ws/install/setup.bash`。`slam_toolbox` 已实机低速走图并回到起点附近做回环，调低配置触发阈值后地图随小车移动更新；地图已保存为 `maps/leap_lab_v1.pgm` / `maps/leap_lab_v1.yaml`，RViz2 配置已保存为 `config/leap_slam.rviz`。保存文件存在，但尚未验收重启后的地图重载一致性、覆盖质量、闭环可重复性或资源/频率定量数据。**Nav2 尚未启动验证，下一主线是 P3 导航。** 详见第 9、10、11 节。
>
> 2027-01-01 深夜补充：仓库已新增 `scripts/start_teleop.sh`（重新加载并校验环境后前台启动低速键盘遥控，默认 `speed=0.15 m/s`、`turn=0.5 rad/s`）和 Windows 侧 `scripts/stop_ubuntu.bat`（确认后仅对指定发行版执行 `wsl --terminate`）。前者通过 WSL 语法、包可见性与 69 项隔离模拟，**未实车遥控验收**；后者通过 47 项 Windows 隔离模拟及真实 WSL 不存在发行版错误路径，**未真实终止运行中的 Ubuntu**。两者不替代清场、发零速度、物理急停或第 8 节收尾；`stop_ubuntu` 会强制结束该发行版全部进程且不保证停车/保存。详见[本次记录](../journal/2027-01-01-teleop-wrapper-and-stop-ubuntu.md)。
>
> 2027-01-01 更深夜补充：`start_leap_stack.sh` 已更名为 `scripts/start_leap_mapping.sh`，并新增 `scripts/start_leap_nav2.sh`（Agent/bringup/Nav2 三窗口，默认地图 `~/physical-ai-lab/maps/leap_lab_v1.yaml`）。两脚本同名会话默认结束重建，`--no-replace` 拒绝覆盖，预检先于会话处理；仅通过 WSL 语法/帮助/打印核对与 14 组隔离行为回归，**未启动真实栈、未实车验证**。见第 11.6、11.7 节与[启动封装记录](../journal/2027-01-01-mapping-nav2-launchers.md)。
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

> 验证范围：`start_ubuntu.bat` 已在本机通过 `cmd.exe` 实测启动 `Ubuntu-24.04`、进入仓库根目录、透传退出码，并验证帮助、名称校验和无效发行版提示；`attach_leap_usb.bat` 通过模拟 `usbipd` 场景验证；`start_agent.sh` 通过语法、帮助和无设备检查；`check_leap_status.sh` 通过模拟 `BatteryState` 与 `/odom` 数据验证；`move.sh` 通过 `bash -n`、参数校验和模拟 `ros2` 发布测试，覆盖默认值与环境变量、安全上限、发布异常以及 SIGINT/SIGTERM 补零，**2026-12-26 实车验证 `forward`、`backward`、`left`、`right`、`stop` 的方向与停车正确**，但实际时长、位移、时延和长时间稳定性仍无定量记录。`start_leap_bringup.sh` 通过语法、帮助/参数校验及模拟启动验证（默认与覆盖工作空间、launch 参数、退出码透传），尚未用它完成整套实车走查。新版 `start_leap_mapping.sh` 与新增 `start_leap_nav2.sh` 仅通过 WSL 语法/帮助/打印核对，以及在独立 tmux socket、mock ROS/fuser 下的 14 组隔离行为回归，尚未用封装完成整套实机启动；详见第 11.6、11.7 节。`start_rviz2.sh` 通过语法、可执行、帮助与真实 WSL 环境预检；修复 AMENT 误报后，隔离模拟 ROS/RViz2 通过 77 项回归断言。**2027-01-01 晚间实机已通过该封装打开 RViz2，RobotModel 正常显示，并用于观察 SLAM；未归档全量 GUI 交互、参数透传、关闭行为或原始日志，因此不把一次实机使用扩大为全部分支的实机验收**，详见第 9.4 节。`start_teleop.sh` 通过 WSL `bash -n`/可执行、真实 WSL 的包与可执行可见性检查和 69 项隔离模拟，**尚未实车验证**；`stop_ubuntu.bat` 通过 47 项 Windows 隔离模拟及真实 WSL 的不存在发行版错误路径，**未真实终止运行中的 Ubuntu**。
>
> `scripts/start_teleop.sh` 与 `scripts/stop_ubuntu.bat` 已于 2027-01-01 深夜补齐。低速键盘遥控优先用 `bash scripts/start_teleop.sh`（也可手动运行已安装的 `ros2 run teleop_twist_keyboard ...`，见第 11.5.2 节）；关闭 WSL 的说明见第 8 节。两者目前只有隔离模拟与上述非实车检查，不能写成实车验收通过。
>
> `start_ubuntu.bat`、`attach_leap_usb.bat`、`start_agent.sh`、`check_leap_status.sh`、`start_leap_bringup.sh`、`start_leap_mapping.sh`、`start_leap_nav2.sh`、`start_rviz2.sh` 和 `start_teleop.sh` 不会清理旧的 `/cmd_vel` publisher，也不会自动发速度或停车。`start_leap_bringup.sh` 只加载环境并启动 bringup，自身不调用 `ros2 topic pub`；bringup 内含手柄遥操节点，仍须先清场并确认没有旧速度残留或重复发布源。`start_leap_mapping.sh` 与 `start_leap_nav2.sh` 也不会等进程健康就绪或代替第 5 节的零速度；同名 tmux 会话默认重建，`--no-replace` 保留旧会话，预检在所有会话处理之前完成。它们只管理指定同名 tmux 会话并发送各窗口命令，不会清理其他终端里的旧 Agent、bringup、mapper、Nav2 或速度发布源，详见第 11.6、11.7 节。`start_rviz2.sh` 只重新加载/检查环境并前台启动 RViz2（显示层），不会停止或启动其他节点；它不能替代 bringup、SLAM 或第 5 节的零速度。`start_teleop.sh` 只重新加载/校验环境并在前台启动 `teleop_twist_keyboard`，不会清场、发初始零速度或停止其他节点；节点运行后按键会驱动 `/cmd_vel`，必须确认它是唯一可信速度源，先按第 5 节发零速度、清场并准备物理断电。`stop_ubuntu.bat` 只在 Windows 侧确认后强制终止指定 WSL 发行版，不是正常关机、发零速度、保证停车或保存工作的工具。`move.sh` 只在你显式运行时发布 `/cmd_vel`；运动结束、发布失败或中断时会尽力补发一次零速度，但不清理旧 publisher，也不能保证实际停车。请先按第 0 节清场，Agent 连接后再按第 5 节发零速度。
>
> 实验节点 `experiments/01-leap-ros2/obstacle_stop.py` 不在上述十一个日常脚本内：它会持续发布 `/cmd_vel`（触发后后退、无触发时发零），仅用于第 10 节的近场闭环测试，不能和 `move.sh`、`start_teleop.sh`、手柄遥操或其他发布源同时使用。
>
> 想用一个 tmux 会话拉起 Agent、bringup 和 SLAM mapping，可按第 11.6 节使用 `start_leap_mapping.sh`；要预热 Agent、bringup 和 Nav2，可按第 11.7 节使用 `start_leap_nav2.sh`。它们不会替代这里的清场、安全底线或首次实车走查。需要 RViz2 看图时，按第 9.4 节用 `start_rviz2.sh` 在重新加载并校验过的环境中启动显示层。

1. **Windows：启动 Ubuntu（WSL）**

   在仓库根目录的 PowerShell 中执行，或在资源管理器中双击：

   ```powershell
   scripts\start_ubuntu.bat
   ```

   脚本默认启动 `Ubuntu-24.04`，确认发行版可用后进入仓库根目录并打开交互终端。需要其他已安装的发行版时可传入名称（仅字母、数字、点、下划线和连字符，不含空格），可用环境变量 `UBUNTU_WSL_DISTRO` 指定默认发行版（传入的参数优先），详情见 `scripts\start_ubuntu.bat --help`。需要多个 WSL 终端时，可在另一个 Windows 终端中再次运行本脚本。它只打开 Ubuntu 终端，不映射 USB、不启动 Agent，也不发送速度命令。

   全部测试结束、按第 8 节确认小车已停稳或断电并保存工作后，可在 Windows 仓库根目录运行 `scripts\stop_ubuntu.bat` 关闭 WSL；它默认只针对 `Ubuntu-24.04`，会显示强制终止警告并要求输入 `y`，确认已保存后可传 `-y`/`--yes`。`--help` 可查看其他发行版与 `UBUNTU_WSL_DISTRO` 用法。它执行 `wsl --terminate` 而非 `wsl --shutdown`，只结束指定发行版内全部终端、节点和进程；**不是正常关机、停车或急停，不会先发零速度或保存工作**。详细安全边界见第 8 节。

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
5. 可选（Windows，结束 WSL）：确认小车已停稳或已断电，速度源、Agent 和需要保存的工作都已妥善结束，然后在仓库根目录运行 `scripts\stop_ubuntu.bat`。默认目标是 `Ubuntu-24.04`；它会先显示警告并要求输入 `y`，确认已保存后可传 `-y`/`--yes` 跳过确认，其他已安装发行版可传名称或设置 `UBUNTU_WSL_DISTRO`，`--help` 看完整用法。脚本仅调用 `wsl --terminate <发行版>`（不是 `wsl --shutdown`），会**强制结束该发行版中全部终端、节点和进程**，不保证它们优雅退出或保存当前工作，更不会保证小车停车或发零速度。仅在正常安全收尾之后使用；不确定车是否停稳或仍有异常运动时，先物理断电，不要把关闭 WSL 当急停。验证范围：47 项 Windows 隔离模拟与真实 WSL 不存在发行版错误路径，未真实终止运行中的 Ubuntu。
6. 可选：在 Windows PowerShell 中断开 USB：

   ```powershell
   usbipd detach --busid <BUSID>
   ```

7. 记录本次结果（用了哪条命令、观察到了什么、有没有异常）。模板见[实验记录模板](<../templates/session-log.md>)。

## 9. 机器人 bringup、完整 TF 与感知检查（2026-12-29 更新）

这一节记录 `~/leap_ros_ws` 从模型显示到动态 TF、里程计与雷达首次接通的结果。它不代替运动测试的安全底线：涉及实车运动、避障或导航时仍先清场、架空或确认低速安全条件，异常先切断小车电源。

**截至 2027-01-01 晚间交接已实机确认**：`chuyun_bringup` 及依赖构建、启动；`view_frames` 完整 TF；`/odom` 的 `echo --once` 有 pose/twist；`/scan` 存在、约 10 Hz、`echo --once` 字段合理；RViz2 RobotModel/TF 已检查，随后又通过 `start_rviz2.sh` 实机正常显示模型并用于建图。`obstacle_stop.py` 已实车确认最小前向触发后退与障碍移开后停止，见第 10 节。SLAM 已实机低速走图、回环并保存一次地图，见第 11.5 节。**仍未完成**：IMU 独立驱动/外参、两传感器 5 分钟稳定验收、原始与融合对比、最小闭环节点的量化/重复性与完整安全验收、保存地图的重启重载/重复性/质量定量验收、完整 Nav2 正式实跑。预置 EKF 运行不等于 M1.5 实验通过。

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

为避免新终端漏加载环境导致 `package://` 解析失败，仓库新增了启动封装。先确保所需的 Agent/bringup（以及建图时的 SLAM mapping）已经运行，再从仓库根目录执行：

```bash
bash scripts/start_rviz2.sh
bash scripts/start_rviz2.sh -d ~/my.rviz   # 其余参数原样传给 rviz2
bash scripts/start_rviz2.sh -- --help      # 向 rviz2 透传 --help，而不是显示封装帮助
```

脚本默认每次重新 `source /opt/ros/jazzy/setup.bash` 与 `~/leap_ros_ws/install/setup.bash`，然后检查 `ROS_DISTRO` 为 `jazzy`、`ros2`/`rviz2` 可找到、`ros2 pkg prefix rviz2` 成功，且 `ros2 pkg prefix chuyun_description` 的前缀位于指定工作空间的 `install` 内；全部通过才前台 `exec rviz2`。`AMENT_PREFIX_PATH` 仅打印作诊断，不再要求包含裸 `install` 根目录（2027-01-01 修复该误报）。支持 `--ws <目录>`（优先）或 `LEAP_ROS_WS` 覆盖默认工作空间。`bash scripts/start_rviz2.sh --help` 看封装帮助；`--` 之后停止封装选项解析并全部透传。该封装只负责显示层，不启动 Agent/bringup/SLAM、不清理旧节点、不发速度命令，不能替代 bringup 或清场；若它报环境/缺包/错误覆盖层，先按[故障排查第 21 条](leap-ros2-troubleshooting.md)处理。

**验证边界**：初版 AMENT 精确匹配误报已修复，修复后在真实 WSL 环境只读预检到 `exec` 前，并在隔离模拟 ROS/RViz2（含包级 `AMENT_PREFIX_PATH`）下通过 77 项回归断言，覆盖两层 source、默认/覆盖与含空格工作空间、参数和退出码透传、帮助/缺值/环境/缺包/错误 overlay 失败分支。**2027-01-01 晚间实机已通过 `bash scripts/start_rviz2.sh` 打开 RViz2，RobotModel 正常显示**；此前 `package://chuyun_description/...` mesh 加载失败的根因是启动终端环境未完整 source `~/leap_ros_ws/install/setup.bash`，封装每次重新 source 两层并检查 `chuyun_description` 包前缀后解决。实机使用同时验证了显示层可正常启动；未归档完整 GUI 交互、所有 `--` 参数组合、关闭/退出码或原始日志，这些分支仍只算隔离模拟回归，不用一次使用替代完整 GUI 验收。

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

频率与数据正常来自交接报告；2027-01-01 晚间又报告 `/scan` 约 10 Hz、`BEST_EFFORT`，与 `slam_toolbox` 的 `BEST_EFFORT` 订阅兼容；`/odom` 约 23–25 Hz、`/imu` 约 27–28 Hz、EKF `frequency: 30.0`，`/scan` 与系统时间对齐。原始测距数组、带时间戳的原始日志、至少 5 分钟的连续记录和异常仍未归档；晚间 RViz2 中可见 `/map`、`/scan` 与 RobotModel。`obstacle_stop.py` 实车试验确认了雷达前方角度与车体动作方向对齐，但雷达型号、接口、供电、安装外参和映射误差仍未归档，不能只凭 `range_max: 12.0` 推断安全范围。

**IMU 的边界**：预置 `ekf_filter_node` 配置以轮式里程计与 IMU 为输入，但交接未给出 `/imu` 独立话题数据、频率、量纲、轴向或安装外参的验收记录；静态 `imu_link` 或 EKF 使用 IMU 配置不等于已完成 M1.4。

### 9.7 从最小闭环到 SLAM 与 Nav2 的下一步

- **早期报错现在如何定位**：2026-12-26 的 `controller_server` 报 `Timed out waiting for transform from base_link to odom` 和 `Invalid frame ID "odom" ... frame does not exist`，当时只到静态树；2026-12-29 用 `chuyun_bringup` 启动预置 EKF 后已提供动态 `odom → base_footprint`，这个前置阻塞解除。2027-01-01 晚间确认 `map → odom → base_footprint → base_link → laser_frame` 完整，但 **Nav2 本身仍未正式启动验证**；不能把 TF 或 SLAM 证据写成导航已可用，也不能写成导航启动中的所有报错都已消失。
- **最小安全闭环（M1.8）基本行为已实车验证，完整过关条件未齐**：第 10 节的 `obstacle_stop.py` 用正前方 ±30°、30 cm 阈值触发 `-0.10 m/s` 后退并刷新 0.5 秒窗口，实车确认后退方向正确、障碍移开后停止、雷达前方对齐。参数仍硬编码，仅前向、无后向保护、无独立扫描丢失告警；尚未记录检测到发布零速度的延迟、实际刹停距离、后退总位移、重复性、误/漏触发和失败模式。下一步先补齐这些量化与工程化证据；若刹停距离超过阈值，先降速或提前触发，不能只改阈值。测试用低速、软质障碍、车后净空、可立即操作的物理断电方式，不用手或身体阻挡。
- **SLAM 已于 2027-01-01 晚间完成一次实机走图、回环与存图，Nav2 仍待启动验证**：第 11 节记录编译 `chuyun_navigation2`、处理 launch 硬编码、手动确认 `/map` 与 `map → odom`，以及随后把 `slam_toolbox` 配置中的触发阈值调低后，地图随低速遥控移动更新并保存到 `maps/leap_lab_v1.{pgm,yaml}`。这解决的是“阈值过高导致慢速走图不触发 scan matching”的一次实机阻塞，不等于地图质量、定位漂移、重影、闭环可重复性、重启重载或资源消耗已通过验收。M1.8 的量化、重复性和安全缺口仍保留为独立待办；下一步停掉 mapping，用保存地图启动 Nav2，检查生命周期、TF、costmap 与失败恢复，不靠反复重启或调参代替验证。
- **并行补证据**：传感器型号/接口/供电/安装方向与外参、`/imu` 与 `/odom` 来源/频率/数值、两传感器 5 分钟稳定性、原始里程计 vs 预置 EKF 对比、RViz2 显示/负载的量化观察。交接没有给出的原始日志、图文件和性能指标不补写。

完整经过与边界见[2026-12-29 bringup 实验记录](../journal/2026-12-29-bringup-tf-odom-scan.md)、[最小避障闭环实验记录](../journal/2026-12-29-obstacle-stop-minimal-loop.md)、[SLAM、存图与 RViz2 实验记录](../journal/2027-01-01-slam-map-save-and-rviz.md)、[STATUS](../../STATUS.md) 与[ROADMAP](../../ROADMAP.md)。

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
3. 继续补 IMU/安装外参/两传感器稳定性/EKF 对比；SLAM 已完成一次低速走图、回环和存图，按第 11.5 节保留其证据边界并继续做重启重载、重复性与质量量化。M1.8 的量化与安全验收不被 SLAM 进展替代；完整 Nav2 导航尚未启动验证，不能把建图或存图写成导航通过。

## 11. SLAM 建图、存图与 RViz2 配置（2027-01-01 晚间走图、回环与保存一次完成；重载与质量验收待补）

这一节记录 2027-01-01 从 `slam_toolbox` 最小链路到低速遥控走图、回显地图更新、回环与保存地图的过程。晚间交接确认 TF 与实际传感器数据正常，RViz2 已由 `start_rviz2.sh` 正常启动；通过调低 `slam_toolbox` 配置阈值，令慢速移动时也能触发 scan matching，`map → odom` 开始变化且 RViz2 地图随移动更新。已保存 `maps/leap_lab_v1.{pgm,yaml}` 与 `config/leap_slam.rviz`，但**保存后的重启重载、地图质量/覆盖/漂移/重影/闭环重复性、资源与频率长期稳定性仍未验收；Nav2 尚未启动，M1.7 未通过。** 完整经过、证据边界与后续待办见[2027-01-01 SLAM 建图、存图与 RViz2 实验记录](../journal/2027-01-01-slam-map-save-and-rviz.md)，最早最小链路记录保留为[SLAM 建图链路](../journal/2027-01-01-slam-mapping-link.md)。

### 11.1 构建导航包并处理本机硬编码检查

在 WSL 中进入机器人工作空间，确保 ROS 2 Jazzy 已加载，构建 `chuyun_navigation2` 后重新加载覆盖层：

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
source install/setup.bash
colcon build --packages-select chuyun_navigation2
source install/setup.bash
```

2027-01-01 按此命令报告构建成功，当前覆盖层随后能启动建图 launch。它是交接的增量构建记录，不是干净机重建、耗时或全部依赖的验收；`chuyun_bringup` 及基础包仍需按第 9.1 节先具备。

首次启动 `slam_toolbox_mapping.launch.py` 出现的报错为：

```text
RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash
```

原因是上游 launch 把 SLAM Toolbox 的安装前缀写死为作者本机路径，并检查当前真实前缀是否完全相等。交接定位到的逻辑相当于：

```python
source_prefix = '/root/slam_ws/install/slam_toolbox'
if os.path.realpath(get_package_prefix('slam_toolbox')) != source_prefix:
    raise RuntimeError(...)
```

当前 ROS 2 的 `slam_toolbox` 不在 `/root/slam_ws`，所以这个检查是部署兼容性问题，不是要求在当前 WSL 再复制一份 `/root/slam_ws`。交接的实际处理是删除或注释 launch 中这段检查，然后启动；可直接改安装空间副本：

```text
~/leap_ros_ws/install/chuyun_navigation2/share/chuyun_navigation2/launch/slam_toolbox_mapping.launch.py
```

也可找到当前源码中的同名文件修改后重新执行 `colcon build --packages-select chuyun_navigation2`。**本次只确认安装副本路径确实存在，源码准确位置和完整补丁 diff 未归档。只改 `install` 副本不是持久修复，重新构建可能覆盖；改源码不重新构建则不会更新安装副本。**重新构建、切换覆盖层或升级上游后先复查检查块是否还在；更长期的方案是回馈上游，用参数/真实前缀替代硬编码，不把这种本机修改当作上游已修复。若用 `ros2 pkg prefix chuyun_navigation2` 查目录，先加载与运行 mapping 相同的环境。

### 11.2 手动启动建图

保持 `chuyun_bringup` 运行，先确认 `/odom` 与 `/scan` 正常并清场。在另一个加载同一覆盖层的 WSL 终端执行：

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 launch chuyun_navigation2 slam_toolbox_mapping.launch.py
```

保持前台运行看日志。启动 mapping 不等于自动建好完整地图；不要同时运行 `move.sh`、`obstacle_stop.py` 或手柄遥操，先决定由哪一个可信速度源驱动小车。若这里报找不到包、TF、串口或地图参数，不要直接反复重启；结合第 9 节和[故障排查](leap-ros2-troubleshooting.md)排查。

### 11.3 确认节点、消息与 `map → odom`

在另一个加载相同覆盖层的 WSL 终端只读检查：

```bash
ros2 node list | grep slam
ros2 topic list | grep -E "map|scan|odom"
ros2 run tf2_tools view_frames
ros2 run tf2_ros tf2_echo map odom
```

2027-01-01 交接结果：

- 节点列表能看到 `/slam_toolbox`。
- 话题列表出现 `/map`、`/map_metadata`、`/odom`、`/odom/ekf_input`、`/odometry/filtered`、`/scan` 和 `/slam_toolbox/scan_visualization`。
- `tf2_echo map odom` 观察到 `map → odom` 变换，`/map` 已发布，结合此前 `odom → base_footprint → base_link → ...` 与 `/scan`，最小建图链路 `/scan` + `/odom` + TF → `slam_toolbox` → `/map` + `map → odom` 成立。

证据边界：以上节点、话题、TF 与频率是交接报告的观察，原始命令输出未全部归档。最早只验证 `/map` 发布时没有地图质量数据；晚间保存的 `maps/leap_lab_v1.yaml` 已在仓库中，可核对 `mode: trinary`、`resolution: 0.050`、`origin: [-0.894, -1.225, 0]` 等元数据，PGM 文件也存在；这证明保存了什么配置，不证明地图覆盖完整、定位准确或闭环可重复。仍缺带时间戳原始日志、闭环触发记录、重影/漂移指标、CPU/内存/地图频率长期样本；`/map` 有发布、能随动扩展或存在文件都不等于可直接安全导航。

### 11.4 在 RViz2 看地图（2027-01-01 晚间已实机显示）

先确认 bringup 与 SLAM mapping 已运行，再从仓库根目录用已重新加载并校验环境的封装启动；已保存的配置可用 `-d` 直接加载：

```bash
bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz
```

封装用法、环境校验与验证边界见第 9.4 节；它只打开 RViz2，不负责启动建图。打开后可按以下设置检查（初始做法仍适用于其他 `.rviz` 配置）：

1. 将 Fixed Frame 从 bringup 检查模型时的 `odom` 改为 `map`。
2. Add → Map，Topic 选择 `/map`，QoS 选择 `Transient Local`；否则可能看不到后到的地图。
3. 添加 LaserScan（Topic `/scan`）时使用 `Best Effort`；添加 RobotModel 可查看车体，必要时检查 TF。
4. WSL2 软件渲染负载较高：只在需要看图时打开，降低 Frame Rate 至 10–15、关闭不必要显示项，验证完关闭，不要长时间挂机渲染。

**晚间实机结果**：RobotModel 经封装正常显示，`/map`、`/scan` 可见，低速移动时地图实时更新、扩展；随后用 `start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz` 的保存配置作为后续导航的查看入口。**边界**：原始截图、地图格子清晰度、地图更新时延、TF 同时显示的“管子”现象是否复现或性能负载均未量化归档；显示成功不能替代第 11.5 节的覆盖与重载验收。

### 11.5 实机走图、回环、保存与下一步 Nav2（2027-01-01 晚间交接）

这一节记录当晚完成的一次实车建图流程；它替代此前“仅有最小链路、未走图、未存图”的状态。证据来自交接报告和已保存到仓库的文件；交接未提供的原始日志、截图、完整命令输出和质量指标不补写。

#### 11.5.1 先解决“车在动但地图不更新”

现象：小车可被遥控移动，`/odom` 和 `/odometry/filtered` 明显变化，但 `map → odom` 一度长期冻结，RViz2 地图不扩展；mapping 日志出现 `Message Filter dropping message: frame 'laser_frame' ... queue is full`。核对 `/scan` 的 `BEST_EFFORT` 与 `slam_toolbox` 订阅匹配、`/scan` 约 10 Hz 且时间戳与系统对齐、`/odom` 约 23–25 Hz、`/imu` 约 27–28 Hz、EKF `frequency: 30.0`，以及完整 TF 链 `map → odom → base_footprint → base_link → laser_frame` 后，交接确认直接原因是慢速走图时触发阈值过高，scan matching 未被及时触发；不是已确认的 TF、QoS 或 EKF 故障。

在源码的 `chuyun_navigation2/config/mapper_params_online_async_1hz.yaml` 调整：

| 参数 | 调整前 | 调整后 |
| --- | ---: | ---: |
| `minimum_time_interval` | 0.5 | 0.2 |
| `transform_timeout` | 0.2 | 0.5 |
| `minimum_travel_distance` | 0.5 | 0.2 |
| `minimum_travel_heading` | 0.5 | 0.2 |
| `map_update_interval` | 1.0 | 0.5 |

然后重新构建导航包并重新加载覆盖层，重启 mapping：

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
colcon build --packages-select chuyun_navigation2
source install/setup.bash
```

**结果**：低速移动小车时 `map → odom` 开始变化，RViz2 地图随小车移动更新和扩展，随后完成一次低速走图并回到起点附近做回环。上述频率、回环和原因是交接观察，尚无原始 rosbag/日志与重复试验统计。重新构建可能覆盖 `install` 中此前为 launch 硬编码所做的本机修改（见第 11.1 节），重建后要复查；这些是仓库外 `~/leap_ros_ws` 的修改，未随本项目提交。

#### 11.5.2 低速遥控与保存结果

交接指出键盘遥控默认速度偏快，建议用低速参数。当时仓库没有交接提到的 `start_teleop.sh`，因此实车走图使用的是已安装包的手动入口：

```bash
ros2 run teleop_twist_keyboard teleop_twist_keyboard --ros-args -p speed:=0.15 -p turn:=0.5
```

2027-01-01 深夜已补齐 `scripts/start_teleop.sh`，后续优先在仓库根目录用封装入口；默认值同样是保守的 `speed=0.15 m/s`、`turn=0.5 rad/s`：

```bash
bash scripts/start_teleop.sh
bash scripts/start_teleop.sh --speed 0.1 --turn 0.4   # 可选：本次覆盖
bash scripts/start_teleop.sh --help
```

- 封装每次重新加载 `/opt/ros/jazzy/setup.bash` 与所选工作空间的 `install/setup.bash`，确认 ROS 发行版、`teleop_twist_keyboard` 包和可执行文件后，在前台启动已安装节点并透传退出码。支持 `--speed`（`(0,0.5]`）、`--turn`（`(0,1.0]`）、`--ws`、环境变量 `TELEOP_SPEED`/`TELEOP_TURN`/`LEAP_ROS_WS`；`--` 后的参数追加到预设 ROS 参数后。它不启动/停止 Agent、bringup、SLAM、Nav2，也不检查 `/leap_ros` 是否在线。
- 启动前先按第 0、5 节清场、发零速度；节点运行后 `i/j/k/l` 等按键驱动，**持续按键会持续发布速度**。先架空或在安全场地低速短时确认方向；离开前先按 `k` 或空格发零速度并看小车停稳，再按 `Ctrl+C`。出现异常先物理断电。它已通过 WSL 语法、真实 WSL 的包可见性检查和 69 项隔离模拟，**尚未用封装实车驱动小车**；上文的实车走图证据仍属于手动入口，等价回退命令继续保留。
- 安全边界：`start_teleop.sh` 启动后就是 `/cmd_vel` 速度源，不能和 `move.sh`、`obstacle_stop.py`、手柄遥操或旧 publisher 同时驱动；软件停车/退出不等于物理急停。完整用法、测试项与关闭 WSL 的警告见[键盘遥控与关闭 Ubuntu 记录](../journal/2027-01-01-teleop-wrapper-and-stop-ubuntu.md)。

- 已用低速遥控走完一圈并回到起点附近做 loop closure；走图时只保留一个可信速度源，先清场并保持车后/周边净空。
- 已保存地图到 `~/physical-ai-lab/maps/leap_lab_v1`，仓库实际文件为 `maps/leap_lab_v1.pgm`（23,451 字节）与 `maps/leap_lab_v1.yaml`（133 字节）；YAML 显示 `mode: trinary`、`resolution: 0.050`、`origin: [-0.894, -1.225, 0]`、`negate: 0`、`occupied_thresh: 0.65`、`free_thresh: 0.196`。
- 已保存 RViz2 配置到 `~/physical-ai-lab/config/leap_slam.rviz`（仓库文件 8,932 字节），查看时可用 `bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz`。
- 实际执行的地图保存命令、CLI 参数、完整输出未归档，不把计划的命令形态写成实际执行记录；已核对的是保存后的仓库文件及 YAML 元数据。

#### 11.5.3 尚未验收与下一步 P3

- **M1.6 保持进行中**：一次走图、回环、存图已完成；仍需重启/地图服务器重载并核对 YAML、分辨率、原点、初始定位与显示一致性，评估覆盖完整度、障碍轮廓、漂移/重影、闭环可重复性及资源/频率长期稳定性。保存文件存在不等于地图质量通过。
- **M1.7 / P3 尚未启动**：当前唯一的主线待办是启动 Nav2 导航。交接给出的起点动作是先停掉旧 tmux `mapping` 窗口或整栈，再用 `chuyun_navigation2/navigation2.launch.py` 加载已保存地图并启动 Nav2。`start_leap_nav2.sh` 按交接草案使用 `map:=<YAML路径>`，但真实 launch 参数、地图 YAML 支持、生命周期与是否可直接启动尚未验证；可先用第 11.7 节脚本预热三窗口（仅隔离模拟过），或核对 launch 用法后手动启动，确认没有第二个 map server/AMCL 冲突。
- 随后用 `bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz` 打开 RViz2，在 `2D Goal Pose` 发目标，观察路径、代价地图、定位和恢复行为。记录失败模式：定位漂移、规划失败、恢复行为触发、TF 延迟、`/cmd_vel` 冲突；未实跑前不把 Nav2 写成可用。
- 安全边界不变：导航或遥控时只留一个 `/cmd_vel` 权威发布源；`obstacle_stop.py` 不是完整避障或防撞认证，M1.8 的量化、重复性与安全验收仍是独立待办，不被 SLAM/Nav2 进展替代。

### 11.6 建图一键 tmux 栈：`start_leap_mapping.sh`（默认重建、`--no-replace` 保护）

WSL 下不必依赖 `gnome-terminal`。`scripts/start_leap_mapping.sh`（旧 `start_leap_stack.sh` 更名而来）用 tmux 在**同一个 shell 会话**里启动三个具名窗口：

| 窗口 | 默认行为 |
| --- | --- |
| `agent` | 加载 ROS 2 与 `~/microros_ws/install/local_setup.bash`，前台运行 `ros2 run micro_ros_agent micro_ros_agent serial --dev /dev/ttyUSB0 -b 921600` |
| `bringup` | 加载 ROS 2 与 `~/leap_ros_ws/install/setup.bash`，运行 `ros2 launch chuyun_bringup chuyun_bringup.launch.py` |
| `mapping` | 加载 ROS 2 与 `~/leap_ros_ws/install/setup.bash`，运行 `ros2 launch chuyun_navigation2 slam_toolbox_mapping.launch.py` |

在 WSL 中确认已映射 USB 并清场后运行：

```bash
cd ~/physical-ai-lab
bash scripts/start_leap_mapping.sh
tmux attach -t leap
```

脚本先检查 tmux、ROS/两个覆盖层、三个包是否可见，以及串口是否存在、为字符设备、可读写且未被占用；这些检查先于任何会话操作。随后发现同名 tmux 会话时默认结束并重建（`--no-replace` 才拒绝覆盖并保留旧会话），再创建会话，三个命令分别在各自窗口持续运行。tmux 缺失时的安装建议是在 WSL 执行 `sudo apt install -y tmux`；当前实机已有 tmux 3.4，本机未执行安装。进入会话后 `Ctrl+b` 再按 `n` / `p` 切换窗口，`Ctrl+b` 再按 `d` 可分离但进程继续；查看日志后再做 `move.sh stop` 和只读验证。**脚本只发启动命令，不等待 Agent 建连、EKF/TF 或 SLAM 就绪，不检查 `/cmd_vel` 残留，也不发零速度；不要刚返回就以为车已安全。**

可用选项：

```bash
bash scripts/start_leap_mapping.sh --help
bash scripts/start_leap_mapping.sh --dev /dev/ttyUSB0 --baud 921600 --session leap
bash scripts/start_leap_mapping.sh --no-replace
bash scripts/start_leap_mapping.sh --print
```

- `--dev <路径>`（或 `LEAP_PORT`）与 `--baud <波特率>`（或 `LEAP_BAUD`）覆盖串口参数；`--session <名称>`（或 `LEAP_STACK_SESSION`）只接受字母、数字、下划线和连字符，默认 `leap`。`LEAP_ROS_WS`、`MICROROS_WS` 可覆盖工作空间，`LEAP_ROS_SETUP` 可覆盖基础 ROS setup 路径。
- **同名会话默认会被结束并重建**；运行前先用 `tmux ls` 辨认，若是别的重要任务就停手或改用 `--no-replace`。`--no-replace` 只拒绝启动、保留旧会话；`--replace` 保留为显式兼容选项，两者同时出现以后者为准。即使重建也只结束**指定同名 tmux 会话**，不会搜索或停止其它终端/会话里的旧 Agent、bringup、mapper、RViz、Nav2 或遥控发布源，也不保证车已停车；预检失败不会先杀旧会话。
- `--print` 只打印三个终端可直接执行的手动命令，不检查串口/环境也不创建会话，适合不想装 tmux 的回退；手动执行时仍需自己检查工作空间、串口与安全条件。脚本本身缺少 tmux/环境/缺包/串口权限或占用时会中文报错并非零退出；创建或发送命令失败会尽力只清理本次新建的会话。
- 收尾时先在安全的运动终端结束速度源、按第 8 节确认停车/停止 Agent，再 `tmux kill-session -t <会话名>`（默认 `leap`）关闭剩余窗口。`kill-session`、关闭 WSL 或拔出 USB 都**不是物理急停**；异常先切断小车电源再检查残留。

**验证边界**：新版脚本通过 WSL `bash -n`、帮助/打印核对并设置可执行权限；与 Nav2 新脚本一起在独立 tmux socket、mock `ros2`/`fuser` 下通过 14 组隔离行为回归，覆盖三窗口/命令、默认重建、`--no-replace`、预检失败不杀旧会话、缺套件/串口错误与清理本次创建等。这些测试不接触真实串口或真实 ROS 栈，**不能替代整套实机走查**；尚未验证真实三窗口健康、Agent 建连时序、`Ctrl+C`/会话清理后进程退出与串口释放。

完整经过、命令和证据边界见[2027-01-01 SLAM 建图、存图与 RViz2 实验记录](../journal/2027-01-01-slam-map-save-and-rviz.md)；最早的最小建图链路见[SLAM 建图链路记录](../journal/2027-01-01-slam-mapping-link.md)。

### 11.7 Nav2 一键 tmux 栈：`start_leap_nav2.sh`

`scripts/start_leap_nav2.sh` 用 tmux 会话 `leap` 预热三个具名窗口；它**不停止旧 mapping 会话的其他进程，只按同名会话规则处理**：

| 窗口 | 默认行为 |
| --- | --- |
| `agent` | 加载 Jazzy 与 `~/microros_ws/install/local_setup.bash`，启动 micro-ROS Agent（默认 `/dev/ttyUSB0`、`921600`） |
| `bringup` | 加载 Jazzy 与 `~/leap_ros_ws/install/setup.bash`，启动 `chuyun_bringup` |
| `nav2` | 加载 Jazzy 与 `~/leap_ros_ws/install/setup.bash`，运行 `ros2 launch chuyun_navigation2 navigation2.launch.py map:=<绝对地图 YAML>` |

先辨认并停掉旧 mapping、确认单套栈和物理安全条件，再运行：

```bash
cd ~/physical-ai-lab
bash scripts/start_leap_nav2.sh
# 指定其他已保存地图；带空格路径要加引号
bash scripts/start_leap_nav2.sh --map "$HOME/physical-ai-lab/maps/my map.yaml"
LEAP_MAP_YAML="$HOME/physical-ai-lab/maps/my map.yaml" bash scripts/start_leap_nav2.sh
bash scripts/start_leap_nav2.sh --print   # 只打印三终端命令，不检查文件也不启动
tmux attach -t leap
```

- 默认地图 `~/physical-ai-lab/maps/leap_lab_v1.yaml`；也可用唯一位置参数、`--map <路径>`、`--map=<路径>` 或 `LEAP_MAP_YAML`。重复/空地图、未知选项、非法会话名会报错退出；相对路径会规范化为绝对路径，带空格路径作为单个 launch 参数。
- 检查 tmux、环境、三包、串口（存在/字符设备/读写/占用）、地图存在可读，全部在会话处理之前。**默认结束并重建同名 `leap` 会话；`--no-replace` 拒绝覆盖并保留旧会话**，`--replace` 是显式兼容选项；预检失败不动旧会话。`agent` 与 `bringup` 窗口及 `--dev`/`--baud`/`--session` 等选项与 11.6 一致。
- 只负责预热三窗口，不启动 RViz2、不发零速度、不等待健康就绪、不验证定位/导航成功。启动后先 `tmux attach` 看日志，另开终端用 `bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz`，确认 `/map`、定位、TF 与 `cmd_vel` 单源后再按 P3 发 `2D Goal Pose`。`nav2` 窗口立即报错或地图/定位未就绪时不要反复重启或发目标。
- **验证边界**：与 mapping 一起通过 WSL `bash -n`/帮助/打印核对与 14 组隔离行为回归（含默认替换、`--no-replace`、缺地图/串口错误不杀旧会话、地图参数与相对/空格路径）；**未启动真实 Nav2、未加载真实地图、未实车验证**。详见[启动封装记录](../journal/2027-01-01-mapping-nav2-launchers.md)。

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
- [ ] 如需关闭 WSL：仅在以上安全收尾后运行 `scripts\stop_ubuntu.bat`，明白它只强制终止指定发行版且不保证停车/保存；异常先物理断电

**启动 `chuyun_bringup` / 检查 TF 与感知时增加**

- [ ] 已加载 `/opt/ros/jazzy/setup.bash` 与 `~/leap_ros_ws/install/setup.bash`
- [ ] 用 `bash scripts/start_leap_bringup.sh` 或等价的手动 `ros2 launch chuyun_bringup chuyun_bringup.launch.py` 启动；未重复启动 `robot_state_publisher`、EKF 或自写的 `odom` TF 发布者
- [ ] 没有额外启动重复发布，且 `view_frames` 能看到 `odom → base_footprint → base_link → ...`，不是只有模型树；需要时再用 `ros2 topic info /tf -v` 核对发布者
- [ ] `/odom` 的 `echo --once` 有 pose/twist；`/scan` 存在且 `echo --once` 字段合理（仅数据检查，不会触发避障）
- [ ] 做避障/导航前已核对 `/scan` 正前方扇区、速度与安全距离；RViz2 需要时才开：用 `bash scripts/start_rviz2.sh` 在重新加载的环境中启动，看 RobotModel/TF 时 Fixed Frame 为 `odom`，看 SLAM 地图时用 `map`、加载已保存的 `config/leap_slam.rviz`（Map 为 `Transient Local`/`Reliable`，手动添加 LaserScan 时按 `/scan` 的 `BEST_EFFORT` 发布端 QoS 选择），完成关闭以减轻 WSL2 软件渲染负载

**运行 `experiments/01-leap-ros2/obstacle_stop.py` 时增加**

- [ ] Agent 与 `chuyun_bringup` 正常运行，终端已加载 ROS 2 Jazzy 和 `~/leap_ros_ws/install/setup.bash`；在仓库根目录用 `python3 experiments/01-leap-ros2/obstacle_stop.py` 启动
- [ ] `/cmd_vel` 只有这个可信发布源，没有 `move.sh`、手柄遥操、手动 publisher 或旧节点同时驱动；测试结束先按 `Ctrl+C` 再确认停车
- [ ] 清楚它只有 ±30°/30 cm 前向触发、`-0.10 m/s`、0.5 秒续期窗口：不是完整避障，后退时不看车后，持续触发会持续后退，参数硬编码且无独立扫描 watchdog
- [ ] 已准备低速、软质障碍、车后净空和可立即操作的物理断电；首次或异常时先架空/断电，不依赖软件补零保证安全
- [ ] 记录量化证据时同步保存带时间戳的日志、测试条件和重复结果；不把 0.5 秒×0.10 m/s 的名义值当成实测刹停距离

**启动 SLAM mapping、走图/存图或 `start_leap_mapping.sh` 时增加**

- [ ] 已按第 11.1 节编译 `chuyun_navigation2`，并确认本机 `slam_toolbox_mapping.launch.py` 不再检查 `/root/slam_ws/install/slam_toolbox`；若重新构建，已复查 launch 补丁是否保留
- [ ] 已按第 11.5 节确认实际生效的 `mapper_params_online_async_1hz.yaml` 阈值适合慢速走图（`minimum_travel_distance` / `minimum_travel_heading` / `minimum_time_interval` 为 0.2、`transform_timeout` 为 0.5、`map_update_interval` 为 0.5），重新构建后已重启 mapping 并确认 `map → odom` 会随移动变化
- [ ] 已确认 `chuyun_bringup`、`/odom`、`/imu`、`/scan` 正常；先运行 `bash scripts/move.sh stop`，走图时只留一个速度源，不同时开 `move.sh`、`obstacle_stop.py` 或手柄遥操
- [ ] 手动执行 `ros2 launch chuyun_navigation2 slam_toolbox_mapping.launch.py`，或用 `bash scripts/start_leap_mapping.sh` 后 `tmux attach -t leap` 查看 `agent`、`bringup`、`mapping` 三个窗口日志；如 `leap` 已存在先辨认来源：脚本默认重建同名会话，不确定时先停手或用 `--no-replace` 保留旧会话。`start_leap_mapping.sh` 新版仅做过隔离行为回归，不等于整套实车走查通过
- [ ] `ros2 node list` 可见 `/slam_toolbox`，`ros2 topic list` 可见 `/map`（及 `/map_metadata`），`ros2 run tf2_ros tf2_echo map odom` 能看到 `map → odom`，`ros2 topic hz /map` 有持续发布；不只凭 tmux 窗口仍在就认定栈健康
- [ ] RViz2 用 `bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz` 启动（它不代替 mapping）；已保存配置使用 Fixed Frame `map`、Map `Transient Local`/`Reliable`、LaserScan `Volatile`/`Reliable`（手动添加 LaserScan 时按 `/scan` 的 `BEST_EFFORT` 发布端 QoS 选择）；慢速移动时确认地图实际更新/扩展，完成关闭以减轻 WSL2 软件渲染负载
- [ ] 已清场并确认低速、软障碍、车后净空和可立即操作的断电条件；键盘遥控优先用 `bash scripts/start_teleop.sh`（默认 `speed=0.15`、`turn=0.5`；尚未实车验证该封装），或手动运行 `ros2 run teleop_twist_keyboard teleop_twist_keyboard --ros-args -p speed:=0.15 -p turn:=0.5`；持续按键会持续发布，先按 `k`/空格停稳再退出。如评估 `obstacle_stop.py` 与建图组合，明确它只前向触发且会续期后退，不能当走图防撞保证
- [ ] 完成走图、回环后保存地图并检查 `maps/leap_lab_v1.pgm` 与 `.yaml`；保存/配置存在不等于重载通过。一次走图/存图已完成，仍需实跑重启重载、记录质量与重复性；Nav2 尚未验证，下一步按 P3 停旧 mapping 后加载已保存地图启动 Nav2；可先用 `bash scripts/start_leap_nav2.sh` 预热三窗口（仅隔离模拟过），真实结果必须现场核对

## 待补充

- 补齐激光雷达型号/接口/供电/安装外参，以及 IMU 独立驱动、数据、轴向与安装外参；记录 60 秒稳定性与 5 分钟稳定验收。
- 整理预置 EKF 的参数、输入/输出 topic、协方差来源；补原始轮式里程计与融合结果对比，检查是否只有单一 TF 发布者。
- 已由 `obstacle_stop.py` 实车基本验证 ±30°/30 cm 前向触发、`-0.10 m/s` 后退、障碍移开后停止与雷达前向对齐；继续补可配置参数、带时间戳的重复测试、检测→零速度延迟、实际刹停/后退距离、误/漏触发、持续续期、车后不可见、扫描丢失/无效及退出补零的失败模式验证，M1.8 尚未全部过关。
- SLAM 已于 2027-01-01 晚间完成一次实机低速走图、回环与保存：`maps/leap_lab_v1.pgm`、`maps/leap_lab_v1.yaml` 和 `config/leap_slam.rviz` 已在仓库；仍需补齐 `install`/源码补丁位置的完整 diff 与上游核对，保存/复核实际 `slam_toolbox` 参数、原始日志与回环事件，并实跑重启后的地图重载。继续记录 `/map` 的尺寸、分辨率、覆盖/占用质量、漂移/重影、闭环可重复性与资源/频率。**下一步按 P3 加载已保存地图启动 Nav2；重载/质量验收与导航验证并行保留为待办，Nav2 尚未启动，不能把一次建图或存图写成导航通过。**
- 继续实车走查 `attach_leap_usb.bat`（UAC bind、默认 WSL 转发）、`start_agent.sh`、`check_leap_status.sh` 和电池显示；当前仍为本地/模拟验证。`start_leap_bringup.sh` 还需实车走查参数覆盖、前台启动、`Ctrl+C` 退出并与手动命令等价；`start_leap_mapping.sh` 新版与 `start_leap_nav2.sh` 仍需实机走查三窗口时序、Agent/串口/地图错误、默认重建与 `--no-replace`/清理，当前都不记为整套实车走查通过；Nav2 真实启动另行验收。`start_rviz2.sh` 已在 2027-01-01 晚间实机通过封装正常打开并显示 RobotModel，但仍需归档可复现的 GUI 日志/截图、参数透传与关闭行为证据；其余失败分支目前为静态/隔离模拟验证。`move.sh` 基本动作已实车通过，还需补实际时长、位移、响应、重复性和中断/补零失败的定量或故障记录。`start_teleop.sh` 目前在 WSL 语法/帮助、真实 WSL 的包可见性与 69 项隔离模拟通过，仍需实车验证低速方向、按键停车、持续按键与 `Ctrl+C`；`stop_ubuntu.bat` 通过 47 项 Windows 隔离模拟和真实 WSL 不存在发行版的错误路径，仍需保存工作后对真实交互确认与强制终止影响做人工走查，不把关闭 WSL 当急停。
- 在资源管理器双击 `start_ubuntu.bat`，在真实交互终端窗口中人工确认使用体验（当前仅通过 `cmd.exe` 自动化验证）。
- 确认 `/battery_state` 的实车电量、电压字段是否有效，以及刷新周期和低电量表现。
- 归档 `~/leap_ros_ws` 上游 commit、原始构建日志/警告脱敏摘要、实际 `view_frames` 生成文件和 TF 各边频率；不要把交接整理图当原始文件。
- 归档 `/odom`、`/scan`、`/imu` 与 `/odometry/filtered` 的原始带时间戳数据和至少 5 分钟连续记录；晚间交接已报告部分频率（`/odom` 约 23–25 Hz、`/imu` 约 27–28 Hz、`/scan` 约 10 Hz、EKF 30 Hz）及 `/scan` 与系统时间对齐，但原始日志与长期稳定性样本未归档，不能替代连续验收。
- 仍待完成：EKF 原始/融合对比、30 cm 最小闭环的量化/重复性/完整安全验收、SLAM 保存地图的重启重载一致性/覆盖质量/闭环与频率重复性、RViz2 “管子”现象的复现与性能。**Nav2 已具备完整 TF 与已保存地图，但尚未启动验证；下一步是 P3 点对点导航、生命周期、costmap、失败恢复与安全验证。** 不要把基本避障、出现 `/map`、一次走图存图或 RViz2 显示正常写成上述验收全部通过。
- 完整流程（脚本或手动）冷启动验证后，把结果和日期记录到 [STATUS.md](<../../STATUS.md>) 和实验记录。
