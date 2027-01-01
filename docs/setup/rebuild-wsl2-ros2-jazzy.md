# 新电脑重建手册：WSL2 + Ubuntu 24.04 + ROS 2 Jazzy + micro-ROS Agent

> 适用场景：在新电脑上从零重建 Windows + WSL2 上位机环境。
>
> 来源：根据 2026-12-26 新电脑实际配置流程总结（最终版 v3）整理；2026-12-29 按实机进展更新第 12 节、速查表与验收清单（`chuyun_bringup`、完整 TF、`/odom`、`/scan` 首次验证）。2027-01-01 再增补 `chuyun_navigation2` 构建、SLAM 建图 launch 硬编码处理与最小链路验证；未验收边界不变。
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
| RViz2 报 `package://` 资源失败，或找不到 `rviz2` / `chuyun_description` | 关闭旧窗口，从仓库根目录用 `bash scripts/start_rviz2.sh`（其他工作空间可加 `--ws <目录>`）重新加载并校验环境；它只启动显示层，不替代 bringup/SLAM。先读每日 runbook 第 9.4 节与故障排查第 21 条，别把缺包或资源路径问题都归咎于没 source |
| 每次拔插 USB 或重启 WSL 后串口不可用 | 必须重新执行 `usbipd attach` |
| 直接编译 `chuyun_description` 失败或找不到 `leap_interfaces`，或需要 bringup | 先在 `~/leap_ros_ws` 构建 `leap_interfaces` 并 source，再构建 `chuyun_description`；bringup 及依赖用 `colcon build --packages-up-to chuyun_bringup`，加载覆盖层后启动 `chuyun_bringup.launch.py`，见第 12 节 |
| Nav2 报 `odom` 不存在或等待 `base_link` 到 `odom` 超时 | 若只启动描述包则缺 `odom → base_footprint`；2026-12-29 已确认 `chuyun_bringup` 的预置 EKF 提供完整 TF。先按第 12 节确认 bringup 正在运行且未重复发布，查 `view_frames`、`/odom`、日志与发布者；不要自写重复 TF。早期阻塞已解除，但修复后完整 Nav2 尚未正式验收；最小避障基本响应已实车验证，先补 M1.8 过关证据 |
| 建图 launch 报 `RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash` | 2027-01-01 定位到 `slam_toolbox_mapping.launch.py` 把期望前缀硬编码为 `/root/slam_ws/install/slam_toolbox`。按第 12.6 节删除/注释检查，注意 `install` 副本重建可能被覆盖；当前补丁源码位置未归档。先核对 `chuyun_navigation2` 已构建、环境已加载；缺包报错另查 |
| `start_leap_stack.sh` 启动的 tmux 栈看不到 `/map` 或反复失败 | 该脚本仅便利封装、只有本地模拟验证且不等健康就绪；先读故障排查第 20 条与每日 runbook 第 11.6 节。用 tmux 查看各窗口、检查串口和硬编码报错，不把 `--replace` 当清场/急停 |

更多日常故障的分层定位见[故障排查](<../runbooks/leap-ros2-troubleshooting.md>)。

## 12. 可选：恢复 `~/leap_ros_ws`、启动 `chuyun_bringup` 并验证 TF、感知与 SLAM（2027-01-01 更新）

这一节用于需要机器人模型、状态估计、雷达/里程计、建图或导航的环境；**不是每次仅手动点动都必需**。2026-12-26 首次验证了描述包、RViz2 模型与静态树；2026-12-29 实机增量构建并启动 `chuyun_bringup`，预置 EKF 补齐完整动态 TF，`/odom`、`/scan` 首次确认有数据；`obstacle_stop.py` 的最小“前方近场触发后退、障碍移开后停止”响应已实车基本验证。2027-01-01 增量构建 `chuyun_navigation2`，处理建图 launch 的 `/root/slam_ws` 硬编码后手动启动，观察到 `/slam_toolbox`、`/map`、`/map_metadata` 与 `map → odom`，SLAM 最小链路已打通；仍没有地图质量/覆盖/闭环、实拍 RViz、保存/重载或完整导航验收记录。新增 `scripts/start_rviz2.sh` 每次重新加载并校验环境后前台启动 RViz2；已修复初版 `AMENT_PREFIX_PATH` 精确匹配误报，修复后以仅替换 `exec` 行的副本通过真实 WSL 只读预检（到启动边界），并在隔离模拟（含包级 AMENT 条目）下通过 77 项回归断言，**尚未通过它实际打开真实 GUI**。**完整 Nav2、M1.8 完整过关（配置化、量化与失败边界）、原始/融合 EKF 对比、IMU 独立数据/安装外参和长期稳定性尚未验收**。见[每日 runbook 第 9、10、11 节](<../runbooks/leap-ros2-daily.md>)、[SLAM 建图链路记录](<../journal/2027-01-01-slam-mapping-link.md>)、[bringup 与感知记录](<../journal/2026-12-29-bringup-tf-odom-scan.md>)及[最小避障闭环记录](<../journal/2026-12-29-obstacle-stop-minimal-loop.md>)。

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

交接报告该命令构建成功，当前覆盖层随后能启动建图 launch。它是当前工作空间的增量记录，不是干净环境重建：`slam_toolbox` 等依赖的独立安装来源、上游 commit、构建耗时/警告和全部包的安装清单未归档。新机缺 `slam_toolbox` 时要另查安装，不能用修改硬编码替代装包。下文保留手动命令作为理解和回退；本机若已用 tmux，可按[每日 runbook 第 11.6 节](<../runbooks/leap-ros2-daily.md>)使用 `scripts/start_leap_stack.sh`（仅本地模拟，尚未整套实机走查）。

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

- **优先用 `bash scripts/start_rviz2.sh` 启动显示层**（仓库根目录；其他工作空间可加 `--ws <目录>`）：封装每次在子 shell 中重新 source `/opt/ros/jazzy/setup.bash` 与所选 `~/leap_ros_ws/install/setup.bash`，确认 `ROS_DISTRO=jazzy`、`rviz2` 可执行、`ros2 pkg prefix rviz2` 成功、`chuyun_description` 来自所选工作空间的 `install` 后才 `exec rviz2`，其余参数原样透传（封装自己的帮助用 `--help`，向 RViz2 透传 `--help` 用 `-- --help`）。`AMENT_PREFIX_PATH` 只打印作诊断，不再要求包含裸 `install`（真实值通常是包级前缀；2027-01-01 修复了该误报）。它只启动可视化，不启动或清理 Agent/bringup/SLAM、不发速度；若报 `package://` 或包来源错误，先读故障排查第 21 条。
- Fixed Frame 设 `odom`，Add → RobotModel、TF 并检查状态；交接报告 RobotModel 的 Status 正常，说明 URDF / mesh 可加载。
- 同时勾选 TF 时模型一度显示成“管子”，取消勾选 TF 后恢复正常；根因没有定论，交接推测为 WSL2 软件渲染下同时渲染 RobotModel 与 TF 的刷新/资源竞争，不代表核心 TF 丢失，不要先重装 URDF。
- TF 仅在需要时勾选，把 Frame Rate 调到 10–15，关闭不必要显示项；验证完即可关闭 RViz2，需要时再开，减少 WSL2 软件渲染负载和发热。交接未报告或归档 RViz2 LaserScan 显示、性能指标或复现视频。
- 日常故障分层见[故障排查第 14、17、21 条](<../runbooks/leap-ros2-troubleshooting.md>)。
- **验证边界**：`start_rviz2.sh` 已通过 WSL 语法/可执行/帮助检查；误报修复后以仅替换最后 `exec` 行的副本在真实 WSL 环境预检到启动边界，与隔离模拟的 77 项回归断言（含包级 AMENT 条目）均通过；这些验证不等于已用封装打开真实 RViz2 窗口。真实开窗、参数透传、`package://` 模型显示与关闭仍待走查；以前手动实机模型检查也不自动转记为封装验收。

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
- `/imu`：预置 EKF 配置以 IMU 为输入，但没有独立话题频率/数值、轴向、安装外参或型号接口的验收记录；不能把 `imu_link` 或 EKF 配置当作 IMU 已单独验证。

### 12.6 SLAM 建图最小链路：构建、处理硬编码并验证 `map → odom`（2027-01-01）

**用途与前置**：这一小节只帮助你复现已报告的建图最小链路，不是地图质量验收或完整 Nav2 教程。`chuyun_bringup` 与 micro-ROS 基础链路按本节前述步骤/实际启动顺序准备好；先完成 12.1 的 `chuyun_navigation2` 增量构建，后续终端都加载 `/opt/ros/jazzy/setup.bash` 和 `~/leap_ros_ws/install/setup.bash`，不要重复启动第二个 TF 发布者。

**已知错误与兼容处理**：直接启动建图时曾报：

```text
RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash
```

原因是 `slam_toolbox_mapping.launch.py` 把作者的 `/root/slam_ws/install/slam_toolbox` 写成期望前缀，并比较 `os.path.realpath(get_package_prefix('slam_toolbox'))`。2027-01-01 交接记录通过删除或注释该检查解决。当前已知生效位置是部署副本：

```text
~/leap_ros_ws/install/chuyun_navigation2/share/chuyun_navigation2/launch/slam_toolbox_mapping.launch.py
```

可直接检查该副本，或先定位源码后修改再重建；上游源码准确位置/commit 与补丁 diff 未归档。用 `colcon build` 重建可能覆盖 install 副本，之后先确认补丁是否仍生效。处理硬编码的前提是环境里确实有 `slam_toolbox`；如果缺包，应按实际缺失的包解决安装并核对 overlay，不能把路径检查失败当作已修复。不要直接照搬到不认识的 launch 中，也不要把自己机器的次要修改提交给上游而不核实。

**手动启动并验证**：bringup 已有完整 TF 后，在另一个终端：

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 launch chuyun_navigation2 slam_toolbox_mapping.launch.py
```

保持它运行，在另一终端（同样加载环境）只读检查：

```bash
ros2 node list | grep slam
ros2 topic list | grep -E "map|scan|odom"
ros2 run tf2_ros tf2_echo map odom
```

2027-01-01 交接观察到节点 `/slam_toolbox`，话题 `/map`、`/map_metadata`、`/odom`、`/odom/ekf_input`、`/odometry/filtered`、`/scan`、`/slam_toolbox/scan_visualization`，以及 `map → odom` 动态 TF；这证明 `/scan` + `/odom` + TF → `slam_toolbox` → `/map` + `map → odom` 的最小链路成立。原始输出、`/map` 频率/尺寸/覆盖率、闭环、资源消耗与地图质量数据未归档。

**RViz2 与下一步走图**：需要 RViz2 时从仓库根目录用 `bash scripts/start_rviz2.sh` 启动（它不会替你启动 bringup 或 SLAM mapping；环境校验/参数/验证边界见 12.4 与每日 runbook 第 9.4 节）。Fixed Frame 用 `map`，Map 的 QoS 用 `Transient Local`，LaserScan 用 `Best Effort`；这是操作指导，未归档实际画面/地图效果。验证完关掉 RViz2，减少 WSL2 软件渲染负担。下一步是低速遥控走一圈，观察建图并评估质量，再保存与重载；不能把当前状态写成“地图已验收”。计划使用的地图目录是 `~/physical-ai-lab/maps/`，建议先 `mkdir -p ~/physical-ai-lab/maps`；交接给出的存图命令以下，但保存/文件生成/重载尚未实际验证，`<地图名>` 需替换为安全文件名：

```bash
ros2 run nav2_map_server map_saver_cli -f ~/physical-ai-lab/maps/<地图名>
```

**一键启动栈**：本机可用 `scripts/start_leap_stack.sh` 在 tmux 的 `agent`、`bringup`、`mapping` 三个窗口分别启动当前三条命令，用法与安全边界见[每日 runbook 第 11.6 节](<../runbooks/leap-ros2-daily.md>)和[故障排查第 20 条](<../runbooks/leap-ros2-troubleshooting.md>)。脚本只通过隔离模拟测试，尚未整套实机走查；它不清旧发布者、不发零速度、不判定就绪，不能替代上述手动核对。

### 12.7 接下来做什么

1. **SLAM 从最小链路走到可验证地图**：RViz2 看 `/map` 与 `/scan`，低速遥控走一圈，评估地图的覆盖/形状/漂移与闭合理想情况，保存到 `~/physical-ai-lab/maps/`，再验证重载与定位用途。交接仅有节点、话题和 `map → odom` 的出现证据，地图质量、保存与重载均未完成。
2. **保留并补齐 M1.8 最小安全闭环的过关证据**：2026-12-29 的 `experiments/01-leap-ros2/obstacle_stop.py` 已实车基本验证：`BEST_EFFORT` 订阅 `/scan`，只看正前方 ±30°，最近有效距离小于 30 cm 时以 10 Hz 发布 `/cmd_vel`、以 `-0.10 m/s` 后退并刷新 0.5 秒窗口，障碍移开后停止；确认了后退方向、停车行为和雷达前向对齐。运行与边界见[每日 runbook 第 10 节](<../runbooks/leap-ros2-daily.md>)。参数仍硬编码、仅前向、不看车后、无独立扫描丢失 watchdog；检测到零速度的延迟、实际刹停距离/后退总位移、重复性、误/漏触发、失败模式与退出补零的独立实车证据尚未补。先低速、软质障碍、车后净空并可立即断电，不要用手或身体阻挡；补齐配置化、带时间戳的重复测试和安全边界，不能把基本响应写成完整避障。SLAM 最小链路可独立推进，不勾销 M1.8。
3. **然后进入 Nav2 正式运行验收**：早期 `controller_server` 报 `Timed out waiting for transform from base_link to odom`、`Invalid frame ID "odom" ... frame does not exist`，当时只到静态树；2026-12-29 启动 bringup 后该前置阻塞解除，2027-01-01 又有 `map → odom`，但尚未正式跑完整导航。完成地图保存/重载与安全准备后，低速验证生命周期、TF、costmap、定位、规划与导航，切勿跳过安全项；不要反复重启或调参掩盖其他层问题。
4. **补证据与脚本实机走查**：传感器型号/接口/供电/安装方向与外参，`/imu` 与 `/odom` 来源和频率，激光雷达与 IMU 两传感器至少 5 分钟稳定性，原始轮式里程计 vs 预置 EKF 对比，RViz2 性能/根因和 LaserScan/扇区标定；另在真实串口/车体条件下走查 `start_leap_stack.sh` 的三窗口启动、退出与串口释放，并在真实 WSL 图形会话走查 `start_rviz2.sh` 的开窗、参数透传、`package://` 模型显示与关闭。交接未提供的原始日志、图、性能数字、延迟与刹停距离不要写成已归档。

完整命令边界见[每日 runbook 第 9、10、11 节](<../runbooks/leap-ros2-daily.md>)、[故障排查第 15–21 条](<../runbooks/leap-ros2-troubleshooting.md>)、[最小避障闭环记录](<../journal/2026-12-29-obstacle-stop-minimal-loop.md>)与 [SLAM 建图链路记录](<../journal/2027-01-01-slam-mapping-link.md>)；状态见[STATUS](../../STATUS.md) 与 [ROADMAP](../../ROADMAP.md)。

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
- [x] （2027-01-01 当前机器最小链路报告）增量构建 `chuyun_navigation2`，处理建图 launch 的 `/root/slam_ws` 硬编码后手动启动，观察到 `/slam_toolbox`、`/map`、`/map_metadata` 与 `map → odom`；交接未提供原始输出、补丁 diff、地图质量或保存/重载证据，不能据此勾选完整建图与导航验收
- [x] （2027-01-01 本机代码/模拟验证）新增可执行 `scripts/start_rviz2.sh`；修复 `AMENT_PREFIX_PATH` 精确匹配误报后，通过语法/帮助、真实 WSL 只读预检（到 `exec` 前）及隔离模拟回归 77 项断言；只算启动封装本地验证，真实 GUI 开窗另列待验收
- [ ] （在新环境继续验收）确认 `/scan` 正前方扇区与安装外参、`/imu` 独立数据/轴向、至少 5 分钟稳定性、原始轮式里程计与预置 EKF 对比；为最小后退/停止节点补配置化、扫描丢失处理、带时间戳的重复测试、检测到零速度的延迟、实际刹停距离/后退总位移、误/漏触发、失败模式与退出补零的独立实车证据；完成 SLAM 低速走图、地图质量评估、保存/重载、完整 Nav2 验收与一键栈实机走查；目前不能勾选为已通过

重建完成后，日常启动、USB 映射和 Agent 启动使用 [README 的最短路径](<../../README.md#小车启动最短路径>) 或[每日 runbook](<../runbooks/leap-ros2-daily.md>)。`scripts/move.sh` 的五个基本命令已于 2026-12-26 实车验证；`scripts/check_leap_status.sh` 只读、`scripts/start_agent.sh`、`start_leap_bringup.sh` 等已有本地测试/修复记录，`start_leap_stack.sh` 在 2027-01-01 通过 58 项隔离模拟但尚未整套实机启动；`start_rviz2.sh` 已修复 AMENT 误报，并通过本机 WSL 只读预检（到 `exec` 前）和隔离模拟回归 77 项断言，但尚未通过它实际打开 GUI。若在全新环境重建，仍先架空、确认方向和停车条件，不要把这些边界写成全部实车验收。环境事实和镜像踩坑摘要见[环境与重建记录](environment.md)。
