# 新电脑重建手册：WSL2 + Ubuntu 24.04 + ROS 2 Jazzy + micro-ROS Agent

> 适用场景：在新电脑上从零重建 Windows + WSL2 上位机环境。
>
> 来源：根据 2026-12-26 新电脑实际配置流程总结（最终版 v3）整理。
>
> 相关文档：[环境与重建记录](environment.md) · [每日 runbook](<../runbooks/leap-ros2-daily.md>) · [故障排查](<../runbooks/leap-ros2-troubleshooting.md>) · [项目状态](<../../STATUS.md>)

## 使用说明

- 本文是**新电脑从零重建**手册；环境已经可用时，日常启动直接看[每日 runbook](<../runbooks/leap-ros2-daily.md>)，不需要重复安装。
- Windows 步骤在 PowerShell 中执行，建议全程使用管理员 PowerShell；Ubuntu 步骤在 WSL 终端中执行。
- 尖括号内容是占位符：`<BUSID>`、`<镜像目录>`、`<安装目录>` 等要按新电脑的实际情况替换，不要把真实用户名、主机名或本机绝对路径写进仓库。
- 本文保留本次重建的备用方案。镜像、代理和第三方下载源只在对应网络问题出现时使用；官方源可用时优先官方源。
- **安全底线**：涉及小车的测试必须先架空车轮、清场并确认可立即切断电源；异常运动先断电，再排查软件。

## 0. 前置确认

- Windows 11，任务管理器 → 性能 → CPU → 虚拟化：已启用。
- 准备一根能传数据的 USB 线。
- 建议全程使用管理员 PowerShell。

## 1. 修复虚拟化组件

WSL2 依赖 Windows 虚拟化功能。先确认 `vmcompute` 服务是否存在。

### 1.1 检查服务

```powershell
Get-Service vmcompute
```

如果提示“找不到服务”，或者 WSL 启动报 `HCS_E_SERVICE_NOT_AVAILABLE`，继续下面步骤。

### 1.2 通过“启用或关闭 Windows 功能”重新勾选

按 `Win + R`，输入 `optionalfeatures.exe`，回车。找到并勾选：

- **虚拟机平台**（Virtual Machine Platform）
- **Windows 虚拟机监控程序平台**（Windows Hypervisor Platform）

如果已经勾选，先取消勾选，点确定并重启；重启后再次打开 `optionalfeatures.exe`，重新勾选这两个选项，点确定并再次重启。

### 1.3 验证

```powershell
Get-Service vmcompute
Get-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform
Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Windows-Subsystem-Linux
```

预期：`vmcompute` 的状态为 `Running`，两个 OptionalFeature 均为 `Enabled`。

### 1.4 如仍缺失，补 DISM 和 Hypervisor 启动类型

```powershell
dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart
dism.exe /online /enable-feature /featurename:Microsoft-Windows-Subsystem-Linux /all /norestart
dism.exe /online /enable-feature /featurename:HypervisorPlatform /all /norestart
```

重启 Windows，然后检查 Hypervisor 启动类型：

```powershell
bcdedit /enum | findstr -i hypervisorlaunchtype
```

如果无输出或显示 `Off`：

```powershell
bcdedit /set hypervisorlaunchtype Auto
```

再次重启 Windows。

## 2. 安装 WSL 运行时

```powershell
wsl --update
wsl --set-default-version 2
```

如果 `wsl --update` 很慢或失败，可从 [microsoft/WSL Releases](https://github.com/microsoft/WSL/releases) 下载最新的 `wsl.*.msi` 手动安装。

## 3. 安装 Ubuntu 24.04

优先在线安装：

```powershell
wsl --install -d Ubuntu-24.04
```

如果卡住或失败，改走离线镜像：

```powershell
Invoke-WebRequest -Uri "https://releases.ubuntu.com/24.04/ubuntu-24.04.3-wsl-amd64.wsl" -OutFile "<镜像目录>\ubuntu-24.04.wsl"
wsl --install --from-file "<镜像目录>\ubuntu-24.04.wsl" --location "<安装目录>\Ubuntu2404" --name Ubuntu-24.04
```

启动 Ubuntu：

```powershell
wsl -d Ubuntu-24.04
```

按提示创建 Linux 用户和密码（用户名只保留在本机，不写入仓库）。进入后验证：

```bash
lsb_release -a
```

看到 `Ubuntu 24.04` 即可。项目脚本默认使用发行版名 `Ubuntu-24.04`，如无特殊需要不要改名。

## 4. 配置 WSL 内存上限（建议）

在 Windows 用户目录的 `.wslconfig`（即 `%USERPROFILE%\.wslconfig`）中写入：

```ini
[wsl2]
memory=8GB
processors=8
swap=8GB
```

以上是建议起始值，按新电脑的实际内存和 CPU 调整。保存后执行：

```powershell
wsl --shutdown
```

`wsl --shutdown` 会关闭所有正在运行的 WSL 实例，执行前先保存工作；之后重新启动 Ubuntu 使配置生效。

## 5. 安装 ROS 2 Jazzy

### 5.1 准备系统依赖、locale 和 universe 源

```bash
cd ~
sudo apt update && sudo apt upgrade -y
sudo apt install -y locales curl gnupg lsb-release software-properties-common
sudo locale-gen en_US en_US.UTF-8
sudo update-locale LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8

sudo add-apt-repository universe -y
```

### 5.2 下载 ROS GPG key

优先使用官方地址：

```bash
sudo curl -sSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key -o /usr/share/keyrings/ros-archive-keyring.gpg
```

如果报 `curl: (28) SSL connection timeout`，可换用以下任一地址下载同一个 key（完整替换整条命令）：

```bash
# Gitee 镜像
sudo curl -sSL https://gitee.com/ohhuo/rosdistro/raw/master/ros.key -o /usr/share/keyrings/ros-archive-keyring.gpg

# ghproxy.net 加速前缀
sudo curl -sSL https://ghproxy.net/https://raw.githubusercontent.com/ros/rosdistro/master/ros.key -o /usr/share/keyrings/ros-archive-keyring.gpg

# ghfast.top 加速前缀
sudo curl -sSL https://ghfast.top/https://raw.githubusercontent.com/ros/rosdistro/master/ros.key -o /usr/share/keyrings/ros-archive-keyring.gpg
```

> 这些镜像或加速服务由第三方维护，可用性和可信度不受本项目保证；仅在官方地址超时时作为备用。

### 5.3 写入清华 ROS 2 源并安装

```bash
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/ros-archive-keyring.gpg] https://mirrors.tuna.tsinghua.edu.cn/ros2/ubuntu noble main" | sudo tee /etc/apt/sources.list.d/ros2.list > /dev/null
sudo apt update
sudo apt install -y ros-jazzy-desktop
```

验证 talker 和 listener。第一个终端：

```bash
source /opt/ros/jazzy/setup.bash
ros2 run demo_nodes_cpp talker
```

另开一个 Ubuntu 终端：

```bash
source /opt/ros/jazzy/setup.bash
ros2 run demo_nodes_py listener
```

看到发布和订阅正常往来即通过；验证后可用 `Ctrl+C` 结束。此时每次新开终端仍需手动 `source`，第 9 节会配置自动加载。

## 6. 安装 USB 转发工具

在 Windows 管理员 PowerShell 中安装 usbipd-win：

```powershell
winget install usbipd
```

重启 PowerShell，插上小车 USB 数据线，然后执行：

```powershell
usbipd list
usbipd bind --busid <BUSID>
usbipd attach --wsl --busid <BUSID>
```

`<BUSID>` 用 `usbipd list` 中实际看到的编号替换；设备未共享时先执行一次 `bind`。日常也可以使用项目脚本 `scripts\attach_leap_usb.bat`。

在 Ubuntu 中确认串口并授予当前用户串口访问权限：

```bash
ls -l /dev/ttyUSB0
sudo usermod -aG dialout $USER
```

重新打开 Ubuntu 终端使 `dialout` 组生效。**每次拔插 USB 或重启 WSL 后，都要重新 `usbipd attach`**；`/dev/ttyUSB0` 不存在时不要反复启动 Agent。

## 7. rosdep 与 GitHub 超时处理

先确认 `rosdep` 是否可用：

```bash
which rosdep
```

如果找不到：

```bash
sudo apt install -y python3-rosdep
```

初始化：

```bash
sudo rosdep init
rosdep update
```

如果 `rosdep update` 超时，改用北外镜像。下面的 `rm` 只清理 rosdep 的源列表目录：

```bash
sudo rm -rf /etc/ros/rosdep/sources.list.d/*
sudo curl -o /etc/ros/rosdep/sources.list.d/20-default.list -L \
  https://mirrors.bfsu.edu.cn/github-raw/ros/rosdistro/master/rosdep/sources.list.d/20-default.list
export ROSDISTRO_INDEX_URL=https://mirrors.bfsu.edu.cn/rosdistro/index-v4.yaml
rosdep update
```

把索引镜像写入 `~/.bashrc`，以后新开终端继续生效：

```bash
echo 'export ROSDISTRO_INDEX_URL=https://mirrors.bfsu.edu.cn/rosdistro/index-v4.yaml' >> ~/.bashrc
```

`rosdepc` 也可作为备选方案；本流程使用的是北外镜像。

## 8. 编译 micro-ROS Agent

Ubuntu 24.04 的 ROS 2 官方源没有可直接安装的 `ros-jazzy-micro-ros-agent`，需要从源码编译。工作空间放在 Linux 主目录 `~/microros_ws`，不要在 `/mnt/c` 下编译。

### 8.1 安装依赖并编译 `micro_ros_setup`

```bash
sudo apt install -y git python3-vcstool python3-colcon-common-extensions build-essential libcurl4-openssl-dev

mkdir -p ~/microros_ws/src
cd ~/microros_ws/src
git clone -b jazzy https://github.com/micro-ROS/micro_ros_setup.git

cd ~/microros_ws
source /opt/ros/jazzy/setup.bash
rosdep install --from-paths src --ignore-src -y
colcon build
source install/local_setup.bash
```

### 8.2 生成并编译 Agent 工作空间

```bash
ros2 run micro_ros_setup create_agent_ws.sh
ros2 run micro_ros_setup build_agent.sh
source install/local_setup.bash
```

如果 `create_agent_ws.sh` 因 rosdep 失败（包括退出码 28 / 网络超时），先补齐依赖并让北外镜像生效，再重试：

```bash
sudo apt install -y libcurl4-openssl-dev
export ROSDISTRO_INDEX_URL=https://mirrors.bfsu.edu.cn/rosdistro/index-v4.yaml
ros2 run micro_ros_setup create_agent_ws.sh
```

如仍失败，确认依赖已经装齐后，可按上游脚本生成的工作空间手动执行 `colcon build`，跳过重复的 rosdep 步骤。

### 8.3 验证 Agent 可执行文件

```bash
source /opt/ros/jazzy/setup.bash
source ~/microros_ws/install/local_setup.bash
ros2 run micro_ros_agent micro_ros_agent --help
```

能输出帮助信息即说明 Agent 已编译并安装到工作空间。

## 9. 自动加载环境

先确认工作空间安装文件存在：

```bash
ls ~/microros_ws/install/local_setup.bash
```

写入 `~/.bashrc`：

```bash
echo "source /opt/ros/jazzy/setup.bash" >> ~/.bashrc
echo "source ~/microros_ws/install/local_setup.bash" >> ~/.bashrc
source ~/.bashrc
```

以后新开 Ubuntu 终端无需手动 `source` 即可使用 `ros2` 和 `micro_ros_agent`。`>>` 是追加操作，重复执行会重复追加；再次执行前可先检查 `~/.bashrc` 中是否已有这两行。

## 10. 启动 Agent 并连接小车

> 首次验证电机前先架空车轮并清场，确认可以立即切断小车电源。异常运动时先断电，不要用手或身体阻挡。

环境自动加载后，在 Ubuntu 终端中启动 Agent：

```bash
ros2 run micro_ros_agent micro_ros_agent serial --dev /dev/ttyUSB0 -b 921600
```

看到 `session established`、`participant created` 即表示 Agent 已连接小车。若串口存在但 Agent 一直等待，可按一下 ESP32 的 EN 复位键后观察。

另开一个 Ubuntu 终端，只读检查话题和数据：

```bash
ros2 topic list
ros2 topic echo /odom --once
ros2 topic echo /imu --once
```

以实际固件发布的话题为准；如果某个话题不存在或一直无数据，先回到 Agent 和串口层排查，不要继续做运动测试。

### 10.1 安全运动测试

> 以下命令会让小车运动。先架空车轮，确认场地安全；只做低速点动并立即补发零速度。任何异常先切断小车电源。

连接后先发零速度，确认可以安全停车：

```bash
ros2 topic pub /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}" --once
```

确认安全后，才做一次低速前进并立即停车：

```bash
ros2 topic pub /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.1}, angular: {z: 0.0}}" --once
ros2 topic pub /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}" --once
```

“小车一上电就走”通常与上一次速度命令残留有关。先确认没有旧的速度发布源，再按安全流程发零速度；不要用新的运动命令覆盖未知状态。

## 11. 常见问题速查

| 现象 | 处理 |
| --- | --- |
| `HCS_E_SERVICE_NOT_AVAILABLE` | 运行 `optionalfeatures.exe`，取消再重新勾选“虚拟机平台”和“Windows 虚拟机监控程序平台”，两次重启；确认 `Get-Service vmcompute` 为 `Running` |
| 找不到 `vmcompute` | 同上；必要时再通过 DISM 重新启用相关 Windows 功能并重启 |
| 下载 ROS key 报 `curl: (28) SSL connection timeout` | 换用 Gitee、`ghproxy.net` 或 `ghfast.top` 的备用地址，见第 5.2 节 |
| `rosdep` 未初始化 | 执行 `sudo rosdep init`；找不到命令时先 `sudo apt install -y python3-rosdep` |
| `rosdep update` 超时 | 改用北外镜像并设置 `ROSDISTRO_INDEX_URL`，或评估 `rosdepc` 作为替代，见第 7 节 |
| `create_agent_ws.sh` 退出码 28 / rosdep 失败 | 安装 `libcurl4-openssl-dev`，确认北外镜像生效后重试；必要时在依赖已装齐时跳过重复 rosdep，直接 `colcon build` |
| `Package 'micro_ros_agent' not found` | 确认已加载 `/opt/ros/jazzy/setup.bash` 和 `~/microros_ws/install/local_setup.bash`，并按第 9 节写入 `~/.bashrc` |
| `Serial port not found` 或 `/dev/ttyUSB0` 消失 | 重新执行 `usbipd attach`，再确认 WSL 中的 `/dev/ttyUSB0` |
| Agent 一直等待 | 确认串口和波特率后，按 ESP32 的 EN 复位键重试 |
| 小车一上电就走 | 先确保物理安全和旧发布源已清理，按安全流程先发零速度；异常时先切断电源 |
| RViz2 发热或占用过高 | 把 Frame Rate 调到 10–15，关闭不必要的显示项 |
| 每次拔插 USB 或重启 WSL 后串口不可用 | 必须重新执行 `usbipd attach` |
| 直接编译 `chuyun_description` 失败或找不到 `leap_interfaces` | 先在 `~/leap_ros_ws` 构建 `leap_interfaces` 并 source，再构建 `chuyun_description`，见第 12 节 |
| Nav2 `controller_server` 报 `odom` 不存在或等待 `base_link` 到 `odom` 超时 | 先分层查 TF：URDF 静态树有数据但缺 `odom → base_footprint`；按第 12 节及[每日 runbook 第 9 节](<../runbooks/leap-ros2-daily.md>)，先确认 `/odom` 和上游 bringup，再补动态 TF 与 `/scan` |

更多日常故障的分层定位见[故障排查](<../runbooks/leap-ros2-troubleshooting.md>)。

## 12. 可选：编译 `leap_ros_ws` 并检查 URDF / 静态 TF

这一节是 2026-12-26 为解除 Nav2 的 TF 阻塞而做的机器人描述前置验证，**不是每次仅手动点动都必需的步骤**。只编译并验证下面两个包，不把其他包或完整导航当成已完成。

在 WSL 中执行（工作空间用 `~/` 占位，公开机器不记录真实用户名）：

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

先 `leap_interfaces`、再 `chuyun_description`，每步构建后都 source 覆盖层；顺序颠倒可能因接口包尚未生成而失败。本次上游 commit、原始构建日志与其他包状态未归档。

启动模型与查看 TF（终端 A 启动模型，终端 B 查询；两者都加载相同环境）：

```bash
# 终端 A
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 launch chuyun_description display.launch.py

# 终端 B
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 run tf2_tools view_frames
```

2026-12-26 重建检查时已实机看到 RViz2 模型正常显示，`view_frames` 不再是空树：

```text
base_footprint
└── base_link
    ├── left_wheel_link / right_wheel_link
    ├── laser_frame / imu_link / camera_link / ultrasonic_link / battery_link
    └── chassis_link / controller_link / drive_wheels_link / caster_link / tt_motor_link
```

（上面为便于阅读合并了同类分支的示意，逐项清单见每日 runbook 第 9 节。）这只证明 `robot_state_publisher` 与 URDF 已工作。**动态 TF 尚未补齐**：根是 `base_footprint`，尚无 `odom → base_footprint`；`/odom` 是否有数据、`chuyun_bringup.launch.py` 是否已有 TF 发布节点、`/scan` 是否可用仍待确认。直接试跑完整 Nav2 时 `controller_server` 实测报 `Timed out waiting for transform from base_link to odom` 与 `Invalid frame ID "odom" ... frame does not exist`，所以先不要反复重启完整 Nav2。

下一步顺序：**P0** 用 `ros2 topic info /odom -v`、`ros2 topic echo /odom --once` 并查看 `~/leap_ros_ws/chuyun_bringup/launch/chuyun_bringup.launch.py`；**P1–P2** 若上游已有发布者则复用，否则写最小节点订阅 `/odom` 发布 `odom → base_footprint`（先确认消息是位姿还是速度，节点当前未实现，避免重复发布），再用 `view_frames` 验证完整树；**P3** 确认 `/scan`，先做低速软障碍“前方 30 cm → 停车/后退”；**P4** 最后再回到完整 Nav2。详细命令、边界与安全要求见[每日 runbook 第 9 节](<../runbooks/leap-ros2-daily.md>)及[故障排查第 15、16 条](<../runbooks/leap-ros2-troubleshooting.md>)。

## 重建验收清单

- [ ] `vmcompute` 为 `Running`，所需 Windows 功能和 Hypervisor 启动类型正确
- [ ] WSL2 运行时安装完成，`Ubuntu-24.04` 可以启动
- [ ] `lsb_release -a` 显示 Ubuntu 24.04
- [ ] 按需写入 `%USERPROFILE%\.wslconfig` 并重启 WSL 验证资源限制
- [ ] ROS 2 Jazzy Desktop 安装完成，talker/listener 可以互通
- [ ] usbipd-win 已安装，小车串口已 attach 到 WSL，`/dev/ttyUSB0` 可见且当前用户在 `dialout` 组
- [ ] rosdep 可初始化并更新（必要时使用北外镜像和 `ROSDISTRO_INDEX_URL`）
- [ ] `~/microros_ws` 编译完成，`ros2 run micro_ros_agent micro_ros_agent --help` 可用
- [ ] 新开 Ubuntu 终端自动加载 ROS 2 和 micro-ROS 工作空间
- [ ] Agent 日志出现 `session established`、`participant created`
- [ ] 只读确认话题和消息（按实际固件发布的 `/odom`、`/imu` 等）
- [ ] 在安全条件下完成零速度 → 低速点动 → 零速度，并能说明异常时如何断电
- [ ] （可选，需要机器人模型时）`~/leap_ros_ws` 按顺序编译 `leap_interfaces`、`chuyun_description`，RViz2 模型与 `view_frames` 静态树可见；动态 `odom` TF、上游 bringup 与 `/scan` 仍未确认，导航前必须先补齐并验证完整 TF

重建完成后，日常启动、USB 映射和 Agent 启动使用 [README 的最短路径](<../../README.md#小车启动最短路径>) 或[每日 runbook](<../runbooks/leap-ros2-daily.md>)。`scripts/move.sh` 的五个基本命令已于 2026-12-26 实车验证；若在全新环境重建，仍先架空、确认方向和停车条件，并保留其他脚本尚未整套实车走查的边界。环境事实和镜像踩坑摘要见[环境与重建记录](environment.md)。
