# 新电脑重建手册：WSL2 + Ubuntu 24.04 + ROS 2 Jazzy + micro-ROS Agent

> 适用场景：在新电脑上从零重建 Windows + WSL2 上位机环境。
>
> 来源：根据 2026-12-26 新电脑实际配置流程总结（最终版 v3）整理；2026-12-29 按实机进展更新第 12 节、速查表与验收清单（`chuyun_bringup`、完整 TF、`/odom`、`/scan` 首次验证）。2027-01-01 先增补 `chuyun_navigation2` 构建、建图 launch 硬编码与最小链路，晚间再更新调低 slam_toolbox 触发阈值、地图随移动更新、一圈建图与保存地图/RViz2 配置、`start_rviz2.sh` 实机显示 RobotModel；同日深夜补齐 `start_teleop.sh`（低速键盘遥控封装，尚未实车）与 `stop_ubuntu.bat`（确认后强制终止指定 WSL 发行版，未真实终止运行中的 Ubuntu）；更深夜又把旧 `start_leap_stack.sh` 更名为 `start_leap_mapping.sh`（同名 tmux 会话默认重建、`--no-replace` 保护旧会话），新增 `start_leap_nav2.sh` 预热 Agent/bringup/Nav2 三窗口（仅静态核对与 14 组隔离回归，未实车、未真实启动 Nav2）。这些是日常使用/收尾便利，不改变下一步 Nav2 以及重载、质量量化仍未验收的结论。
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

以实际固件发布的话题为准；如果某个话题不存在或一直无数据，先回到 Agent 和串口层排查，不要继续做运动测试。这里的 `/imu` 是通用只读检查项；2026-12-29 的 `chuyun_bringup` 预置 EKF 配置以 IMU 为输入，但独立 `/imu` 话题的数值/频率/轴向/外参尚未归档验证，不能仅凭配置推断该话题一定已发布或已验收。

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
| RViz2 发热或占用过高 | 把 Frame Rate 调到 10–15，关闭不必要的显示项，验证完关闭 RViz2；若同时开 TF 后模型成“管子”，先取消 TF 显示并读故障排查第 17 条，不要先重装 URDF |
| RViz2 报 `package://` 资源失败，或找不到 `rviz2` / `chuyun_description` | 关闭旧窗口，从仓库根目录用 `bash scripts/start_rviz2.sh`（其他工作空间可加 `--ws <目录>`）重新加载并校验环境；它只启动显示层，不替代 bringup/SLAM。该封装已修复 AMENT 误报并实机正常显示 RobotModel。先读每日 runbook 第 9.4 节与故障排查第 21 条，若仍失败再区分包资源路径与缺包 |
| 每次拔插 USB 或重启 WSL 后串口不可用 | 必须重新执行 `usbipd attach` |
| 直接编译 `chuyun_description` 失败或找不到 `leap_interfaces`，或需要 bringup | 先在 `~/leap_ros_ws` 构建 `leap_interfaces` 并 source，再构建 `chuyun_description`；bringup 及依赖用 `colcon build --packages-up-to chuyun_bringup`，加载覆盖层后启动 `chuyun_bringup.launch.py`，见第 12 节 |
| Nav2 报 `odom` 不存在或等待 `base_link` 到 `odom` 超时 | 若只启动描述包则缺 `odom → base_footprint`；2026-12-29 已确认 `chuyun_bringup` 的预置 EKF 提供完整 TF。先按第 12 节确认 bringup 正在运行且未重复发布，查 `view_frames`、`/odom`、日志与发布者；不要自写重复 TF。早期阻塞已解除，但修复后完整 Nav2 尚未正式验收；最小避障基本响应已实车验证，先补 M1.8 过关证据 |
| 建图 launch 报 `RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash` | 2027-01-01 定位到 `slam_toolbox_mapping.launch.py` 把期望前缀硬编码为 `/root/slam_ws/install/slam_toolbox`。按第 12.6 节删除/注释检查，注意 `install` 副本重建可能被覆盖；当前补丁源码位置未归档。先核对 `chuyun_navigation2` 已构建、环境已加载；缺包报错另查 |
| 建图节点在跑、小车在动，但 `map → odom` 冻结、地图不更新 | 先查第 12.6 节的 slam_toolbox 触发阈值（本机已定位：慢速走图未达到原阈值）；确认用了修改后的 mapper 参数、重新编译并 source，并核对 `/scan` QoS、TF、时间戳和 `Message Filter dropping ... queue is full` 日志，不要先归咎 EKF |
| `start_leap_mapping.sh` / `start_leap_nav2.sh` 启动的 tmux 栈看不到数据、窗口退出或反复失败 | 两脚本只是便利封装，仅通过静态核对与隔离回归、不等健康就绪；先读故障排查第 20 条与每日 runbook 第 11.6、11.7 节。确认同名会话默认重建策略，不把重启脚本当清场/急停；Nav2 的 `map:=` 参数与真实 launch 行为尚未验证，先看窗口日志 |

更多日常故障的分层定位见[故障排查](<../runbooks/leap-ros2-troubleshooting.md>)。

## 12. 可选：恢复 `~/leap_ros_ws`、启动 `chuyun_bringup` 并验证 TF、感知与 SLAM（2027-01-01 更新）

这一节用于需要机器人模型、状态估计、雷达/里程计、建图或导航的环境；**不是每次仅手动点动都必需**。2026-12-26 首次验证了描述包、RViz2 模型与静态树；2026-12-29 实机增量构建并启动 `chuyun_bringup`，预置 EKF 补齐完整动态 TF，`/odom`、`/scan` 首次确认有数据；`obstacle_stop.py` 的最小“前方近场触发后退、障碍移开后停止”响应已实车基本验证。2027-01-01 增量构建 `chuyun_navigation2`，处理建图 launch 的 `/root/slam_ws` 硬编码后手动启动，观察到 `/slam_toolbox`、`/map`、`/map_metadata` 与 `map → odom`。**晚间进一步解决地图不更新**：慢速走图未达到原阈值，调低 `mapper_params_online_async_1hz.yaml` 的触发阈值并重建后，移动时 `map → odom` 变化、地图随车扩展；低速走完一圈并回起点附近做 loop closure，保存 `maps/leap_lab_v1.{pgm,yaml}` 与 `config/leap_slam.rviz`。`scripts/start_rviz2.sh` 重新加载两层环境后，早期 `package://` mesh 解析失败消失，RobotModel 实机正常显示；封装也已修复 AMENT 误报、通过 WSL 只读预检与 77 项隔离模拟断言。**当前唯一主线待办是 P3：启动 Nav2 加载保存地图并在 RViz2 发目标验证**。地图质量/覆盖量化、保存后重启重载、Nav2 正式运行、M1.8 完整过关（配置化、量化与失败边界）、原始/融合 EKF 对比、IMU 独立原始数据/安装外参和长期稳定性尚未验收。见[每日 runbook 第 9、10、11 节](<../runbooks/leap-ros2-daily.md>)、[SLAM 建图与地图保存记录](<../journal/2027-01-01-slam-map-save-and-rviz.md>)、[SLAM 建图链路记录](<../journal/2027-01-01-slam-mapping-link.md>)、[bringup 与感知记录](<../journal/2026-12-29-bringup-tf-odom-scan.md>)及[最小避障闭环记录](<../journal/2026-12-29-obstacle-stop-minimal-loop.md>)。

### 12.1 拉取工作空间并按已验证顺序构建

WSL 中操作；不要放到 `/mnt/c` 或项目文档仓库里。上游地址为 `https://github.com/czu963889306-dev/leap_ros_ws.git`，上游 commit、原始构建日志/警告未归档，下列脚本可构建不代表干净环境的所有包都已回归。

**首次（2026-12-26 已验证）**先构建接口，再构建描述包：

```bash
cd ~
git clone https://github.com/czu963889306-dev/leap_ros_ws.git ~/leap_ros_ws
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
colcon build --packages-select leap_interfaces
source install/setup.bash
colcon build --packages-select chuyun_description
source install/setup.bash
ros2 pkg list | grep -E "leap_interfaces|chuyun_description"
```

先 `leap_interfaces` 后 `chuyun_description`；每步之后加载 `install/setup.bash`，否则可能找不到刚生成的接口包。已有同日工作空间时不用重复 clone，直接执行下面这次验证过的增量构建命令：

```bash
source /opt/ros/jazzy/setup.bash
cd ~/leap_ros_ws
colcon build --packages-up-to chuyun_bringup
source install/setup.bash
ros2 pkg list | grep -E "leap_interfaces|chuyun_description|chuyun_bringup|chuyun_joy"
```

`chuyun_bringup` 依赖 `chuyun_joy`、`chuyun_joy_teleop`，`--packages-up-to chuyun_bringup` 一次构建 bringup 及所需依赖。2026-12-29 交接确认构建完成、上述包可见；这不等于所有上游包、固件或导航都已验证。

**2027-01-01 增量构建导航包**（不替代前面的 bringup 构建顺序）：

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
source install/setup.bash
colcon build --packages-select chuyun_navigation2
source install/setup.bash
```

交接报告该命令构建成功，当前覆盖层随后能启动建图 launch。晚间修改映射配置后，又以 `source /opt/ros/jazzy/setup.bash && cd ~/leap_ros_ws && source install/setup.bash && colcon build --packages-select chuyun_navigation2 && source install/setup.bash` 同路径重建并重启建图。它是当前工作空间的增量记录，不是干净环境重建：`slam_toolbox` 等依赖的独立安装来源、上游 commit、构建耗时/警告和全部包的安装清单未归档。新机缺 `slam_toolbox` 时要另查安装，不能用修改硬编码替代装包。下文保留手动命令作为理解和回退；本机若已用 tmux，可按[每日 runbook 第 11.6 节](<../runbooks/leap-ros2-daily.md>)使用 `scripts/start_leap_mapping.sh`（更深夜新版仅 WSL 静态核对与隔离回归，尚未整套实车走查）。

### 12.2 启动 bringup（模型 + 预置 EKF + TF）

在 WSL 终端 A 中加载同一 `~/leap_ros_ws` 覆盖层并运行：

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

当前完整 TF 由该 bringup 提供，不需要按初版计划自己写动态 TF 节点；不要同时再单独启动 `chuyun_description display.launch.py`，也不要重复启动第二个 `robot_state_publisher` / EKF。启动后尽量保持 bringup 运行，导航/建图/可视化都依赖它。

### 12.3 确认完整 TF

在另一个已加载 ROS 2 与 `~/leap_ros_ws/install/setup.bash` 的 WSL 终端 B 中运行：

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 run tf2_tools view_frames
```

2026-12-29 交接看到的完整关系（为便于阅读整理的示意，不是原始 `view_frames` 输出；原图未归档）：

```text
odom
└── base_footprint
    └── base_link
        ├── left_wheel_link / right_wheel_link
        ├── laser_frame / imu_link / camera_link / ultrasonic_link
        ├── battery_link / chassis_link / controller_link
        └── drive_wheels_link / caster_link / tt_motor_link
```

`odom → base_footprint` 约 29 Hz，为预置 `ekf_filter_node` 发布的动态边；后面是 `base_link` 及各轮、传感器、底盘等静态关系。2026-12-26 只看到 `base_footprint → base_link → ...` 的旧状态已过时。出现完整树说明 TF 前置打通，不等于定位精度、SLAM 或 Nav2 验收通过；实际生成文件和所有边的频率/抖动尚未归档。

### 12.4 RViz2 检查与资源控制

- **优先用 `bash scripts/start_rviz2.sh` 启动显示层**（仓库根目录；其他工作空间可加 `--ws <目录>`）：封装在前台子 shell 中重新 source `/opt/ros/jazzy/setup.bash` 与所选 `~/leap_ros_ws/install/setup.bash`，确认环境、`rviz2` 与 `chuyun_description` 的包来源后 `exec rviz2 "$@"`，其余参数原样透传，并打印 `AMENT_PREFIX_PATH` 供诊断（值通常是包级前缀；早期要求包含裸 `install` 的误报已修复）。**晚间实机通过该脚本启动后 RobotModel 正常显示，`package://chuyun_description/...` mesh 报错消失**。它只启动可视化，不启动或清理 Agent/bringup/SLAM、不发速度；若报 `package://`，先确认完整环境与 STL 是否实际存在，再读故障排查第 21 条。
- RViz2 的 `Fixed Frame` 按当前视图选择：只看 bringup 的模型/TF 时用 `odom`，建图/导航看地图时用 `map`。Add → RobotModel 应显示正常模型；TF 显示和 LaserScan/Map 按需添加。STL 位于 `~/leap_ros_ws/install/chuyun_description/share/chuyun_description/meshes/leap_ros/`（交接已确认文件存在）。
- 早期交接记录：同时勾选 TF 时模型一度显示成“管子”，取消 TF 后恢复；根因没有定论，交接推测为 WSL2 软件渲染下刷新/资源竞争，不代表核心 TF 丢失，不要先重装 URDF。晚间 RobotModel 正常显示的是模型检查结果，不是该现象根因已量化。
- TF 仅在需要时勾选，把 Frame Rate 调到 10–15，关闭不必要显示项；RViz2 在 WSL2 下软件渲染负载高、容易发热，验证完即可关闭，需要时再开。**已保存本机建图显示配置** `~/physical-ai-lab/config/leap_slam.rviz`，下次可直接 `bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz`；保存了配置不等于已验收自动加载后的全部显示项。
- 日常故障分层见[故障排查第 14、17、21 条](<../runbooks/leap-ros2-troubleshooting.md>)。
- **验证边界**：`start_rviz2.sh` 修复 `AMENT_PREFIX_PATH` 精确匹配误报后，以仅替换最后 `exec` 行的副本在真实 WSL 环境预检到启动边界，隔离模拟通过 77 项回归断言；晚间交接报告实际使用后 RobotModel 正常。尚无真实屏幕截图、完整参数透传/关闭专项记录或 WSL2 渲染性能数据，不能把已完成的基本 GUI 模型显示外推为全部 GUI 测试通过。

### 12.5 只读检查 `/odom` 与 `/scan`

终端 B（已加载同一覆盖层）中运行：

```bash
ros2 topic echo /odom --once
ros2 topic list | grep scan
ros2 topic hz /scan
ros2 topic echo /scan --once
```

2026-12-29 交接结果：

- `/odom`：`frame_id: odom`、`child_frame_id: base_link`，pose/twist 有数据。这是消息头，TF 链仍为 `odom → base_footprint → base_link`；持续频率、原始漂移、EKF 输入/输出/参数与融合收益未归档。
- `/scan`：话题存在，约 10 Hz；`frame_id: laser_frame`、`angle_min: 0.0`、`angle_max: ~6.2657`、`angle_increment: ~0.01745`、`range_min: ~0.02`、`range_max: 12.0`，数据正常。原始测距数组、异常样本、至少 5 分钟连续记录和正前方扇区映射未归档。
- `/imu`：晚间交接报告约 **27–28 Hz**；预置 EKF 配置 `frequency: 30.0`，以 IMU 和轮式里程计为输入，`/odom` 约 23–25 Hz、`/odom/ekf_input` 为 EKF 输入适配后的里程计。原始 `/imu` 的数值/协方差、轴向、安装外参或型号接口仍没有验收记录，不能把频率报告或 `imu_link` 当作 IMU 已完成标定验证。

### 12.6 SLAM 建图：处理硬编码、调低阈值、走图与保存地图（2027-01-01）

**用途与前置**：`chuyun_bringup` 与 micro-ROS 基础链路正常，按 12.1 构建 `chuyun_navigation2`；后续终端都加载 `/opt/ros/jazzy/setup.bash` 和 `~/leap_ros_ws/install/setup.bash`，不要重复启动第二个 TF 发布者。早期先确认了建图最小链路，晚间再让地图随移动更新并完成一圈建图与保存。

**第一步：处理建图 launch 的硬编码前缀**。直接启动时曾报：

```text
RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash
```

原因是 `slam_toolbox_mapping.launch.py` 把作者的 `/root/slam_ws/install/slam_toolbox` 写成期望前缀，并比较 `os.path.realpath(get_package_prefix('slam_toolbox'))`。当前已知生效位置是部署副本：

```text
~/leap_ros_ws/install/chuyun_navigation2/share/chuyun_navigation2/launch/slam_toolbox_mapping.launch.py
```

交接记录通过删除或注释该硬编码检查解除误报；可检查该副本，或定位源码修改后再 `colcon build --packages-select chuyun_navigation2`。上游准确 commit 与原始补丁 diff 未归档，且重建可能覆盖 `install` 副本；**调参重建后仍要确认 launch 检查未复发**。前提是环境确实有 `slam_toolbox`；缺包应解决安装和 overlay，不能把路径检查误报当作缺包，也不要照搬到无关 launch。

**第二步：启动建图节点**。bringup 已提供完整 TF 后，在另一终端加载同一环境并运行：

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 launch chuyun_navigation2 slam_toolbox_mapping.launch.py
```

早期只读观察有 `/slam_toolbox`、`/map`、`/map_metadata`（约 1 Hz）、`map → odom`，TF 链 `map → odom → base_footprint → base_link → laser_frame` 完整；`/scan` 约 10 Hz、`frame_id: laser_frame`、QoS `BEST_EFFORT`，slam_toolbox 订阅也是 `BEST_EFFORT`，时间戳与系统时间无持续大偏差。**仅有节点、话题和 TF 出现不等于地图会在低速走图时更新**。

**第三步：地图不更新时的定位与修复**。症状是小车能移动、`/odom` 和 `/odometry/filtered` 明显变化，但 `map → odom` 长期冻结、RViz2 地图不扩展；mapping 日志可出现：

```text
Message Filter dropping message: frame 'laser_frame' ... queue is full
```

排查 QoS、TF、EKF 和时间戳后，确认直接原因是 `mapper_params_online_async_1hz.yaml` 的触发阈值对慢速建图太高；在源码 `~/leap_ros_ws/src/chuyun_navigation2/config/mapper_params_online_async_1hz.yaml` 做如下调整：

| 参数 | 原值 | 本机调整后 |
| --- | --- | --- |
| `minimum_travel_distance` | `0.5` | `0.2` |
| `minimum_travel_heading` | `0.5` | `0.2` |
| `minimum_time_interval` | `0.5` | `0.2` |
| `map_update_interval` | `1.0` | `0.5` |
| `transform_timeout` | `0.2` | `0.5` |

```yaml
# 本机调整后的相关项
minimum_time_interval: 0.2
transform_timeout: 0.5
minimum_travel_distance: 0.2
minimum_travel_heading: 0.2
map_update_interval: 0.5
```

然后重新编译并加载覆盖层，再重启 `slam_toolbox_mapping.launch.py`：

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
colcon build --packages-select chuyun_navigation2
source install/setup.bash
```

调整后，小车移动时 `map → odom` 开始变化、RViz2 地图随移动更新和扩展，证实根因是触发阈值而非 TF、QoS 或 EKF 故障。参数是本次低速场地调校值，不是普适最优；原阈值曾让手动慢速走图几乎不触发 scan matching。`Message Filter dropping` 日志本身也不能单独当作根因证据，判断依据是排查后调阈值并观察到前后行为变化。具体构建警告、调参前后定量对比和生效参数原始输出未归档。

**第四步：RViz2 低速走图、闭环与存图（已完成基本流程）**。从仓库根目录加载已保存配置启动显示层：

```bash
bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz
```

交接确认建图时在 RViz2 中可见 `/map`、`/scan` 与 RobotModel。已保存的 `config/leap_slam.rviz` 实际使用 Fixed Frame `map`、Frame Rate 10，含 RobotModel、TF、Map、LaserScan；Map 为 `Transient Local`/`Reliable`、LaserScan 为 `Volatile`/`Reliable`。直接加载该配置即可，`/scan` 节点侧的 `BEST_EFFORT` 与 slam_toolbox 订阅兼容不要混为 RViz2 配置值。`start_rviz2.sh` 在完整 source 后正常显示 RobotModel，早期 `package://` mesh 报错消失；若仍失败见 12.4 与故障排查第 21 条。键盘遥控默认速度偏快；当时建图走图用的是已安装节点的手动低速入口（当时仓库还没有 `start_teleop.sh`）：

```bash
ros2 run teleop_twist_keyboard teleop_twist_keyboard --ros-args -p speed:=0.15 -p turn:=0.5
```

2027-01-01 深夜已按交接补齐 `scripts/start_teleop.sh`，后续在仓库根目录优先用封装启动（同样默认 `speed=0.15 m/s`、`turn=0.5 rad/s`）：

```bash
bash scripts/start_teleop.sh
bash scripts/start_teleop.sh --speed 0.1 --turn 0.4   # 可选：本次覆盖
bash scripts/start_teleop.sh --help
```

封装每次重新加载 `/opt/ros/jazzy/setup.bash` 与所选工作空间（默认 `~/leap_ros_ws`，可用 `--ws` 或 `LEAP_ROS_WS` 指定）的 `install/setup.bash`，确认 ROS 发行版、`teleop_twist_keyboard` 包及可执行文件后，在前台启动已安装节点并透传退出码；速度上限为 `(0,0.5]`、转向上限为 `(0,1.0]`，还支持 `TELEOP_SPEED`、`TELEOP_TURN` 和 `--` 追加 ROS 参数。它不启动 Agent/bringup/SLAM/Nav2，也不清理旧 publisher、发初始零速度或替代物理急停。节点运行后持续按键会持续移动，仅在清场、确认单一可信速度源后使用；离开前先按 `k` 或空格停稳再 `Ctrl+C`。该封装已通过 WSL 语法/可执行、帮助、真实 WSL 的包可见性检查和 69 项隔离模拟，**尚未实车验证**，因此上面的建图实车经过仍归属于手动入口。保持 micro-ROS Agent、bringup、mapping 运行，先低速短步确认地图更新，再走完一圈并回到起点附近触发 loop closure；交接报告地图已更新、走图与闭环完成，保存到：

```text
~/physical-ai-lab/maps/leap_lab_v1.pgm
~/physical-ai-lab/maps/leap_lab_v1.yaml
~/physical-ai-lab/config/leap_slam.rviz
```

地图文件已在仓库中；如需重新保存同名地图，可使用 `ros2 run nav2_map_server map_saver_cli -f ~/physical-ai-lab/maps/leap_lab_v1`。本次只归档了地图确认与文件，不含原始 rosbag/日志、覆盖率/精度/面积量化、实拍建图截图或性能数据；**保存后重启重载与用该地图完成定位/Nav2 尚未验收**。验证完关闭 RViz2 减少 WSL2 软件渲染负载。

**关闭 WSL 的收尾入口**：全部测试结束后，先按日常 runbook 清场、发零速度、停掉速度源/Agent、确认小车已停稳或断电并保存工作；然后可在 Windows 仓库根目录运行 `scripts\stop_ubuntu.bat`（默认 `Ubuntu-24.04`，会警告并要求输入 `y`，确认已保存可传 `-y`/`--yes`，`--help` 查其他发行版与 `UBUNTU_WSL_DISTRO`）。它仅对指定发行版执行 `wsl --terminate`，不是 `wsl --shutdown`，会立即结束该发行版内全部终端、节点和进程；**不会发零速度、不会保证停车，也不会替你保存，不是正常关机或急停**。通过 47 项 Windows 隔离模拟与真实 WSL 不存在发行版错误路径，尚未真实终止运行中的 Ubuntu。日常用法与完整警告见[键盘遥控与关闭 Ubuntu 脚本记录](../journal/2027-01-01-teleop-wrapper-and-stop-ubuntu.md)。

**一键启动栈的边界**：`scripts/start_leap_mapping.sh`（旧 `start_leap_stack.sh` 更名）可在 tmux 的 `agent`、`bringup`、`mapping` 三个窗口分别启动当前命令。更深夜新版同名会话**默认结束重建**，`--no-replace` 拒绝覆盖并保留旧会话；预检先于任何会话处理。用法见[每日 runbook 第 11.6 节](<../runbooks/leap-ros2-daily.md>)与[故障排查第 20 条](<../runbooks/leap-ros2-troubleshooting.md>)。它仅通过 WSL 静态核对与 14 组隔离行为回归，尚未整套实机走查；不替你清其他终端里的旧发布者、换 mapper 配置、发零速度或判定就绪，不能替代上面的手动核对。

**Nav2 预热封装（尚未真实启动）**：停止旧 mapping、确认单套栈后，可用 `bash scripts/start_leap_nav2.sh` 在一个 tmux 会话中创建 `agent`、`bringup`、`nav2` 三窗口，默认地图为 `~/physical-ai-lab/maps/leap_lab_v1.yaml`；也可传 `--map <路径>`、`--map=<路径>` 或 `LEAP_MAP_YAML`。`--print` 只打印命令，不检查文件或启动。脚本发送的是 `ros2 launch chuyun_navigation2 navigation2.launch.py map:=<绝对 YAML 路径>`，这是交接草案，**真实 launch 参数、生命周期与导航结果未验证**；同名 `leap` 默认结束重建，`--no-replace` 才保留旧会话。它只负责预热三窗口，不启动 RViz2、不等 healthy、不发零速度、不会停掉其他终端里的旧进程；窗口报错时先看[每日 runbook 第 11.7 节](<../runbooks/leap-ros2-daily.md>)与[故障排查第 20 条](<../runbooks/leap-ros2-troubleshooting.md>)。详见[启动封装记录](<../journal/2027-01-01-mapping-nav2-launchers.md>)。

### 12.7 接下来做什么：进入 P3 Nav2 导航

1. **当前唯一主线：加载已保存地图启动 Nav2**。先安全停掉 tmux 的 `mapping` 窗口（`Ctrl+C`）并确认没有残留的旧 mapping/其他速度源；可选在清场后运行 `bash scripts/start_leap_nav2.sh` 预热 Agent/bringup/Nav2 三窗口（默认地图 `~/physical-ai-lab/maps/leap_lab_v1.yaml`，仅隔离模拟，真实结果必须现场核对），或清场后手动保留 Agent/bringup、用 `chuyun_navigation2/navigation2.launch.py` 加载同一地图启动 Nav2。再用 `bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz` 启动 RViz2，在 RViz2 用 `2D Goal Pose` 发目标，观察规划路径、代价地图与恢复行为；记录失败模式：定位漂移、规划失败、恢复行为触发、TF 延迟、`/cmd_vel` 冲突。交接的脚本草案使用 `map:=<YAML路径>`，但没有已验证的 Nav2 启动成功记录，不回填成已实跑；执行前按实际 launch 参数、地图路径、生命周期和清场情况核对。Nav2 尚未启动验证，早期 `odom` 不存在阻塞已由 bringup/EKF 与建图链路解除。
2. **补齐地图验收**：对 `leap_lab_v1` 做覆盖率/形状/漂移、闭环质量与资源评估，重启后重载 `.yaml`/`.pgm` 验证可用性，再用于 Nav2 定位与点对点导航；不要把“已保存”写成“地图质量已验收”。
3. **保留并补齐 M1.8 最小安全闭环证据**：`experiments/01-leap-ros2/obstacle_stop.py` 已实车基本验证：`BEST_EFFORT` 订阅 `/scan`，只看正前方 ±30°，最近有效距离小于 30 cm 时以 10 Hz 发布 `/cmd_vel`、以 `-0.10 m/s` 后退并刷新 0.5 秒窗口，障碍移开后停止；确认后退方向、停车与雷达前向对齐。运行与边界见[每日 runbook 第 10 节](<../runbooks/leap-ros2-daily.md>)。参数仍硬编码、仅前向、不看车后、无独立扫描丢失 watchdog；还缺配置化、检测到零速度延迟、实际刹停距离/后退总位移、重复性、误/漏触发、失败模式与退出补零的独立实车证据。先低速、软质障碍、车后净空并可立即断电，不要用手或身体阻挡。
4. **补感知与启动封装证据**：原始 `/imu` 与 `/odom`/`/odom/ekf_input`/`/odometry/filtered` 的来源和长期稳定性、原始轮式里程计 vs 预置 EKF 定量对比、雷达正前扇区角度映射/安装外参、EKF 频率 30 Hz 的实测偏差；真实串口/车体条件下走查新版 `start_leap_mapping.sh` 与 `start_leap_nav2.sh` 的三窗口启动、默认重建/`--no-replace`、退出与串口释放，以及 Nav2 真实 launch/map 参数；RViz2 性能/渲染竞争根因、参数透传/关闭专项测试与截图归档。交接报告不是原始 rosbag/日志，缺数据不要写成已归档。

完整命令边界见[每日 runbook 第 9、10、11 节](<../runbooks/leap-ros2-daily.md>)、[故障排查](<../runbooks/leap-ros2-troubleshooting.md>)、[最小避障闭环记录](<../journal/2026-12-29-obstacle-stop-minimal-loop.md>)、[SLAM 建图链路记录](<../journal/2027-01-01-slam-mapping-link.md>)与 [SLAM 建图与地图保存记录](<../journal/2027-01-01-slam-map-save-and-rviz.md>)；状态见[STATUS](../../STATUS.md) 与 [ROADMAP](../../ROADMAP.md)。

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
- [x] （2026-12-26/29 已验证的恢复路径）`~/leap_ros_ws` 构建 `leap_interfaces`、`chuyun_description`，随后 `colcon build --packages-up-to chuyun_bringup`；启动 bringup 后完整 TF `odom → base_footprint → base_link → …`、`/odom` pose/twist 和约 10 Hz 的 `/scan` 均有首次实测；原始日志、上游 commit、RViz2 “管子”根因未归档
- [x] （2026-12-29 当前机器实车基本验证）`experiments/01-leap-ros2/obstacle_stop.py` 将 `/scan` 正前方 ±30°、30 cm 内触发接到 `/cmd_vel`：以 `-0.10 m/s` 后退、障碍移开后停止；确认后退方向正确、停车与雷达前向对齐。交接未提供原始日志、时间戳或量化数据，不能据此勾选下面的完整过关项
- [x] （2027-01-01 本机 SLAM 基本建图）增量构建 `chuyun_navigation2`，处理建图 launch 硬编码后手动启动并观察最小链路；晚间调低 mapper 阈值、重建并重启后 `map → odom` 随移动变化、地图扩展，低速走一圈并回起点附近闭环，保存 `maps/leap_lab_v1.{pgm,yaml}` 与 `config/leap_slam.rviz`。这是交接报告与已保存文件的基本建图证据，尚无原始 rosbag/日志、质量量化或保存后重载，不能勾为完整 SLAM 验收通过
- [x] （2027-01-01 本机封装与 GUI 基本检查）新增可执行 `scripts/start_rviz2.sh`；修复 `AMENT_PREFIX_PATH` 精确匹配误报后，通过语法/帮助、真实 WSL 只读预检（到 `exec` 前）与隔离模拟 77 项断言；晚间实机通过封装启动后 RobotModel 正常显示、`package://` mesh 报错消失。尚缺截图、完整参数透传/关闭专项记录与性能数据
- [x] （2027-01-01 深夜日常封装，仅非实车验证）新增 `scripts/start_teleop.sh`：重新加载环境、校验包与可执行后前台运行 `teleop_twist_keyboard`，默认 `speed=0.15`、`turn=0.5`，通过 WSL 语法/帮助/真实包可见性与 69 项隔离模拟，尚未实车；新增 `scripts/stop_ubuntu.bat`：确认后仅 `wsl --terminate` 指定发行版，47 项 Windows 隔离模拟及真实 WSL 不存在发行版错误路径通过，未真实终止运行中的 Ubuntu。两者不改变 SLAM/Nav2 验收
- [ ] （在新环境继续验收）确认 `/scan` 正前方扇区与安装外参、原始 `/imu` 的轴向/数值/协方差、至少 5 分钟稳定性、原始轮式里程计与预置 EKF 定量对比；为最小后退/停止节点补配置化、扫描丢失处理、带时间戳的重复测试、检测到零速度的延迟、实际刹停距离/后退总位移、误/漏触发、失败模式与退出补零的独立实车证据；评估并验证重启重载已保存地图、做好清场与低速/急停准备后正式启动 `navigation2.launch.py` 发目标并记录失败模式；完成新版 `start_leap_mapping.sh` 与 `start_leap_nav2.sh` 实机三窗口、默认重建/会话保护、地图参数或错误分支及串口释放走查；目前不能勾为全部通过

重建完成后，日常启动、USB 映射和 Agent 启动使用 [README 的最短路径](<../../README.md#小车启动最短路径>) 或[每日 runbook](<../runbooks/leap-ros2-daily.md>)。`scripts/move.sh` 的五个基本命令已于 2026-12-26 实车验证；`scripts/check_leap_status.sh` 只读、`scripts/start_agent.sh`、`start_leap_bringup.sh` 等已有本地测试/修复记录；`start_leap_mapping.sh` 新版与新增 `start_leap_nav2.sh` 已通过 WSL 语法/帮助/打印核对与 14 组隔离行为回归，但尚未整套实机启动，Nav2 真实 launch 尚未验证；`start_rviz2.sh` 已修复 AMENT 误报，通过 WSL 只读预检与 77 项隔离回归，并已实机正常显示 RobotModel；2027-01-01 深夜补齐的 `start_teleop.sh` 通过 WSL 静态/包可见性检查与 69 项隔离模拟但尚未实车，`stop_ubuntu.bat` 通过 47 项 Windows 隔离模拟和真实 WSL 不存在发行版错误路径但未真实终止 Ubuntu，仍需实车/人工走查。若在全新环境重建，仍先架空、确认方向和停车条件，不要把这些边界写成全部实车验收。环境事实、镜像踩坑与当前资产摘要见[环境与重建记录](environment.md)。
