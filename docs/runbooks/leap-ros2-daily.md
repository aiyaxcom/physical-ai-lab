# LEAP ROS 2 小车：每日 bring-up 与安全测试

> 适用环境：Windows + WSL2 `Ubuntu-24.04` + ROS 2 Jazzy + `~/microros_ws` + usbipd-win。
>
> 文档状态：手动命令来自已跑通链路；`start_ubuntu.bat` 已在本机 WSL 实测，其余日常脚本已通过模拟验证，但尚未实车走查。补齐“冷启动 → 零速度 → 测试 → 收尾”后再更新本文和 STATUS。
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

> 验证范围：`start_ubuntu.bat` 已在本机通过 `cmd.exe` 实测启动 `Ubuntu-24.04`、进入仓库根目录、透传退出码，并验证帮助、名称校验和无效发行版提示；`attach_leap_usb.bat` 通过模拟 `usbipd` 场景验证；Agent 脚本通过语法、帮助和无设备检查；状态脚本通过模拟 `BatteryState` 与 `/odom` 数据验证；`move.sh` 通过 `bash -n`、参数校验和模拟 `ros2` 发布测试，覆盖五个命令、默认值与环境变量覆盖、安全上限、发布异常以及 SIGINT/SIGTERM 时补零。`start_ubuntu.bat` 尚未在资源管理器双击和真实交互窗口里人工走查，其余脚本**尚未在实车上完成整套冷启动走查**，`move.sh` 也尚未向实车发布过速度命令。首次实车跑通后，请把结果记录到 STATUS 和实验记录，并更新这里的验证状态。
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

   还可使用 `backward`、`left`、`right`、`stop`。脚本会自己加载 ROS 2 环境；默认线速度 `0.2` m/s、角速度 `1.0` rad/s、时长 `0.5` 秒、发布频率 `10` Hz。完整用法、参数上限、环境变量覆盖、手动回退和异常处理见第 7 节。`move.sh` 只在你显式运行时发布 `/cmd_vel`，并尽力在结束时补零；它不替代清场或物理断电。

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

运动期间脚本用 `timeout` 限时循环发布 `/cmd_vel`（默认 10 Hz），到时退出后补发一次零速度；正常结束、发布异常或收到 `Ctrl+C` / `SIGTERM` 时都会尝试补零，最多等待 5 秒。补零失败会报错并返回非零状态，此时立即切断小车电源并检查 Agent、ROS 2 和 `/cmd_vel` 链路。脚本不会结束其他 publisher，也不能保证小车实际停下；异常时仍先物理断电。当前只完成本地语法和模拟 `ros2` 发布验证，**尚未向实车发过速度命令**；首次实车测试请先架空车轮。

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

## 待补充

- 激光雷达、IMU 的启动步骤。
- EKF、SLAM、Nav2 的启动顺序和安全检查。
- 30 cm 障碍急停闭环的测试步骤。
- 实车验证四个机器人侧日常脚本：USB 映射（UAC bind、默认 WSL 转发）、Agent 启动、状态检查和电池显示，以及 `move.sh` 在架空车轮时的点动方向、实际时长与响应、补零停车；当前仅本地/模拟验证，并记录结果。
- 在资源管理器双击 `start_ubuntu.bat`，在真实交互终端窗口中人工确认使用体验（当前仅通过 `cmd.exe` 自动化验证）。
- 确认 `/battery_state` 的实车电量、电压字段是否有效，以及刷新周期和低电量表现。
- 完整流程（脚本或手动）冷启动验证后，把结果和日期记录到 [STATUS.md](<../../STATUS.md>) 和实验记录。
