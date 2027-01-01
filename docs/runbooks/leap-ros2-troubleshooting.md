# LEAP ROS 2 小车：故障排查

> 原则：**先分层，再下结论。** ESP32 负责实时反射，上位机负责 ROS 2 决策。不要因为上层 Topic 没数据就重装整套环境。
>
> 最近更新：2027-01-01 更深夜（SLAM 建图已随小车移动更新并保存地图，RViz2 RobotModel 已通过 `start_rviz2.sh` 正常显示；新增第 22 条“地图不更新”的触发阈值排障，并更新第 16、19–21 条。此次把旧 `start_leap_stack.sh` 更名为 `start_leap_mapping.sh`：同名 tmux 会话**默认重建、`--no-replace` 才保留旧会话**；新增 `start_leap_nav2.sh` 预热 Agent/bringup/Nav2 三窗口。二者仅通过 WSL 静态核对与 14 组隔离行为回归，尚未用封装实机启动或验证 Nav2。Nav2 仍待启动验证，地图质量量化、重载与完整导航验收边界不变）。
>
> 相关文档：[每日 runbook](leap-ros2-daily.md) · [环境记录](<../setup/environment.md>) · [新电脑重建手册](<../setup/rebuild-wsl2-ros2-jazzy.md>) · [项目状态](<../../STATUS.md>)

## 先做的安全检查

如果小车正在异常运动或无法停下：

1. **立即切断小车电源**，不要先操作终端。
2. 确认车轮停止后，再检查旧的 `/cmd_vel` publisher 和 Agent。
3. 软件清场不能替代物理断电。

## 分层定位

按下面顺序逐层确认，前一层不通过，不要跳到下一层：

| 层 | 检查内容 | 常用命令或证据 |
| --- | --- | --- |
| 1. 物理 | 电源、急停、数据线、电机和编码器 | 指示灯、车轮是否被卡住 |
| 2. Windows USB | Windows 是否识别设备、`usbipd` 是否 Attached | `usbipd list` |
| 3. WSL 设备 | `/dev/ttyUSB0` 是否存在、权限是否正常 | `ls -l /dev/ttyUSB0` |
| 4. micro-ROS 会话 | Agent 是否连接下位机 | `session established`、`participant created` |
| 5. ROS 2 图 | 节点和 Topic 是否存在 | `ros2 node list`、`ros2 topic list` |
| 6. 数据与 TF | 消息内容、频率、坐标系是否正确 | `ros2 topic echo`、`ros2 topic hz`、`view_frames` |
| 7. 控制与时序 | 命令是否被接收、延迟是否异常 | 低速测试、时间戳、日志 |

## 已知问题

### 1. 小车一上电就走

**现象**：刚上电或刚重新启动 Agent，小车就开始运动。

**已确认原因**：上一次的 `/cmd_vel` 残留速度；不是上电随机乱动。

**处理**：

1. 异常时先切断小车电源。
2. 清掉所有旧的 `/cmd_vel` 发布进程。
3. 重新建立 Agent 连接后，**第一时间发零速度**，再做其他操作。

注意：如果旧的 publisher 还在运行，先发一次零速度很可能立刻被它重新覆盖。

### 2. 板子亮灯，但电脑识别不到 USB 设备

**原因**：用了只能充电、不能传数据的 USB 线。

**处理**：换一根确认能传数据的线；已验证可行的例子是手机原装数据线。`usbipd list` 中仍看不到设备时，不要继续折腾 ROS。

### 3. `/dev/ttyUSB0` 消失

**常见原因**：

- 拔插过小车 USB。
- 重启过 WSL。
- Windows 侧没有重新 attach。

**处理**：

```powershell
usbipd list
usbipd attach --wsl --busid <BUSID>
```

回到 WSL 后确认：

```bash
ls -l /dev/ttyUSB0
```

每次拔插 USB 或重启 WSL 后都要重新 attach。

### 4. Agent 启动失败，或一直没有 `session established`

依次检查：

- 小车是否上电，USB 是否使用数据线。
- Windows 侧设备是否为 Attached。
- WSL 中 `/dev/ttyUSB0` 是否存在。
- 是否已有另一个 Agent 占用串口。
- 串口参数是否为 `-b 921600`、设备是否为 `/dev/ttyUSB0`。
- 下位机固件是否已经烧录并运行 micro-ROS。
- 是否报 `Package 'micro_ros_agent' not found`？见下文第 13 节。

如果串口和参数都正确，Agent 仍一直等待，可按一下 ESP32 的 EN 复位键后再观察。先解决连接层，不要在这时改 ROS 2 导航参数。

### 5. WSL 无法启动或报 `HCS_E_SERVICE_NOT_AVAILABLE`

**已确认方向**：WSL2 虚拟化配置不完整，且 `vmcompute` 服务缺失会导致这个错误。

在管理员 PowerShell 中检查：

```powershell
Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Windows-Subsystem-Linux
Get-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform
bcdedit /enum '{current}' | Select-String hypervisorlaunchtype
Get-Service vmcompute
```

要求：

- `Microsoft-Windows-Subsystem-Linux` 和 `VirtualMachinePlatform` 都是 Enabled。
- `hypervisorlaunchtype` 为 Auto。
- `vmcompute` 服务存在且可以启动。
- 启用 Windows 功能后需要重启 Windows 再验证。
- 如果 `hypervisorlaunchtype` 不是 Auto，在管理员 PowerShell 中设置后重启：

  ```powershell
  bcdedit /set hypervisorlaunchtype auto
  ```

这套配置当时已经修复；若仍报 `HCS_E_SERVICE_NOT_AVAILABLE`，先确认 `vmcompute` 是否真的存在并可启动，而不是反复重装 Ubuntu。

如果 `vmcompute` 服务缺失，按[新电脑重建手册](../setup/rebuild-wsl2-ros2-jazzy.md)重新勾选“虚拟机平台”和“Windows 虚拟机监控程序平台”（已勾选时先取消、重启、再重新勾选并重启）；必要时再用 DISM 重新启用相关功能并检查 `hypervisorlaunchtype`。

### 6. Ubuntu 安装或导入失败

已验证的离线导入方式：

```powershell
wsl --install --from-file "<镜像目录>\ubuntu-24.04.wsl" --location "<安装目录>\Ubuntu2404" --name Ubuntu-24.04
```

这是当时成功过的路径形式；路径按本机替换。导入后使用自己创建的 Linux 用户名，不要将真实用户名写入公开仓库。

### 7. ROS 2 软件源报 404

**已确认原因**：清华 ROS 2 镜像路径写错。

正确地址：

```text
https://mirrors.tuna.tsinghua.edu.cn/ros2/ubuntu
```

不是：

```text
https://mirrors.tuna.tsinghua.edu.cn/ros2/ros2/ubuntu
```

### 8. rosdep update 失败或 404

- 清华 rosdep 源当时不可用（404）。
- 已改用北外镜像完成 `rosdep update`。清理旧的 rosdep 源列表后，可设置索引镜像再更新（完整命令见[新电脑重建手册](../setup/rebuild-wsl2-ros2-jazzy.md)）：

  ```bash
  export ROSDISTRO_INDEX_URL=https://mirrors.bfsu.edu.cn/rosdistro/index-v4.yaml
  rosdep update
  ```

- 需要持久化时把同一行 `export` 写入 `~/.bashrc`。
- `rosdepc` 也是可考虑的替代方案。

### 9. Ubuntu 24.04 安装不到 `ros-jazzy-micro-ros-agent`

**已确认情况**：当时 Ubuntu 24.04 的官方源中没有可直接安装的 `ros-jazzy-micro-ros-agent` 包。

**解决方式**：通过源码编译 `micro_ros_setup`，Agent 已在 `~/microros_ws` 编译成功。完整的依赖安装、源码编译和验证命令见[新电脑重建手册](../setup/rebuild-wsl2-ros2-jazzy.md)；日常启动方式见[每日 runbook](leap-ros2-daily.md)。

### 10. ROS 工作空间编译失败

**约束**：不要在 `/mnt/c` 下编译 ROS 工作空间。Windows 文件系统会带来权限、大小写、性能和符号链接等问题。

在 Linux 主目录操作，例如：

```bash
cd ~/microros_ws
```

### 11. 下载 ROS GPG key 时 curl 超时

**现象**：下载 `ros.key` 时报 `curl: (28) SSL connection timeout`。

**处理**：官方地址可用时优先官方源；如果 GitHub 超时，可按[新电脑重建手册](../setup/rebuild-wsl2-ros2-jazzy.md)改用 Gitee、`ghproxy.net` 或 `ghfast.top` 的备用下载地址，仍保存到 `/usr/share/keyrings/ros-archive-keyring.gpg`。第三方镜像或加速服务仅作备用，可用性和可信度不受本项目保证。

### 12. `create_agent_ws.sh` 因 rosdep 或网络失败

**现象**：`create_agent_ws.sh` 因 rosdep 失败，或退出码为 28。

**处理**：安装 `libcurl4-openssl-dev`，确认北外 rosdep 镜像和 `ROSDISTRO_INDEX_URL` 已生效，再重试：

```bash
sudo apt install -y libcurl4-openssl-dev
export ROSDISTRO_INDEX_URL=https://mirrors.bfsu.edu.cn/rosdistro/index-v4.yaml
ros2 run micro_ros_setup create_agent_ws.sh
```

如仍失败，确认依赖已装齐后，可在上游脚本生成的工作空间中跳过重复的 rosdep 步骤，直接执行 `colcon build`。完整编译顺序见[新电脑重建手册](../setup/rebuild-wsl2-ros2-jazzy.md)。

### 13. `Package 'micro_ros_agent' not found`

**原因方向**：没有加载 ROS 2 或 micro-ROS 工作空间的环境。

**处理**：

```bash
source /opt/ros/jazzy/setup.bash
source ~/microros_ws/install/local_setup.bash
ros2 run micro_ros_agent micro_ros_agent --help
```

如果这样才能运行，把两行 `source` 写入 `~/.bashrc` 让新终端自动加载；写法见[新电脑重建手册](../setup/rebuild-wsl2-ros2-jazzy.md)。

### 14. RViz2 发热或资源占用过高

**处理**：把 Frame Rate 调到 10–15，关闭不必要的显示项；如果仍明显卡顿，再检查 WSL 资源限制和 GPU 配置，不要先归咎于小车。验证完即可关闭 RViz2，需要时再开，避免 WSL2 软件渲染长期占用资源；下次可从仓库根目录用 `bash scripts/start_rviz2.sh` 在重新加载的环境中启动。2027-01-01 晚间已通过封装正常显示 RobotModel；若仍报 `package://`，见第 21 条，若同时开启 TF 时形状异常，见第 17 条。

### 15. `chuyun_description` 编译失败或找不到 `leap_interfaces`

**已确认的依赖关系**：`chuyun_description` 依赖 `leap_interfaces`。如果直接先编译 `chuyun_description`，或没有先加载接口包的构建覆盖层，就可能因接口包尚未生成而失败。当天具体原始报错未归档，因此这里不编造错误文本。

**处理**：在独立的 `~/leap_ros_ws` 中先加载 ROS 2，按先接口、后描述的顺序构建，并在两步之间重新 `source install/setup.bash`：

```bash
source /opt/ros/jazzy/setup.bash
cd ~/leap_ros_ws
colcon build --packages-select leap_interfaces
source install/setup.bash
colcon build --packages-select chuyun_description
source install/setup.bash
ros2 pkg list | grep -E "leap_interfaces|chuyun_description"
```

2026-12-26 这个顺序已实机验证两包可构建和发现，但当时只覆盖这两个包，上游 commit 与构建日志未归档。2026-12-29 已在同一工作空间增量构建 `chuyun_bringup` 及 `chuyun_joy`、`chuyun_joy_teleop` 等依赖：

```bash
source /opt/ros/jazzy/setup.bash
cd ~/leap_ros_ws
colcon build --packages-up-to chuyun_bringup
source install/setup.bash
```

完整步骤与未验收范围见[每日 runbook 第 9 节](leap-ros2-daily.md)和 [2026-12-29 记录](../journal/2026-12-29-bringup-tf-odom-scan.md)。

### 16. Nav2 报找不到 `odom`，或完整 TF 仍只有模型树

**现象**：直接试跑完整 Nav2 时，`controller_server` 报：

```text
Timed out waiting for transform from base_link to odom
Invalid frame ID "odom" ... frame does not exist
```

**定位层级**：控制链路 `/cmd_vel` 可用，问题在 TF / 状态估计层。2026-12-26 当时 TF 树为空；后来单独启动 `chuyun_description display.launch.py` 能显示模型并看到 `base_footprint → base_link → 左右轮、激光雷达、IMU、相机、超声波、电池、底盘等 link`，但根仍是 `base_footprint`，没有 `odom → base_footprint` 的动态关系。这是当时的故障状态，不是 2026-12-29 的现状。

**2026-12-29 已确认的修复路径**：

- `~/leap_ros_ws/chuyun_bringup/launch/chuyun_bringup.launch.py` 已实测启动，包含 `display.launch.py`、`ekf_input_adapter`、`ekf_filter_node`（`robot_localization`，融合轮式里程计 + IMU）、`gamepad_node`、`joy_teleop_node`。无手柄时手柄节点重连不影响核心 TF。
- 启动后 `view_frames` 已见 `odom → base_footprint`（约 29 Hz，EKF 发布）→ `base_link` → 轮子、`laser_frame`、`imu_link` 等传感器。`/odom` 的 `echo --once` 有 pose/twist（消息头 `frame_id: odom`、`child_frame_id: base_link`）；`/scan` 约 10 Hz、`frame_id: laser_frame`，字段合理。因此早期“缺 `odom` 动态 TF”的阻塞已经解除，不需要再自写 TF 节点。
- **仍未确认/验收**：完整 Nav2 在修复后没有正式复跑通过的报告；不能写成全部报错已在导航中消失或可点到点导航。最小闭环已由 `obstacle_stop.py` 实车基本验证前方近场触发后退、障碍移开后停止，但这是硬编码、仅前向的反应式动作，不等同于完整避障或 M1.8 全部过关；原始与融合 EKF 对比、IMU 独立数据/安装外参、长期稳定性仍在进行。2027-01-01 的 `chuyun_navigation2` 建图 launch 启动 `slam_toolbox` 后已出现 `/map` 与 `map → odom`；晚间又验证了移动时 `map → odom` 更新、地图随车扩展，并保存地图与 RViz2 配置，见第 22 条与[晚间记录](../journal/2027-01-01-slam-map-save-and-rviz.md)。这解除了建图侧“没有 `map → odom` / 地图不更新”的阻塞，但不代表重载、地图质量量化或完整 Nav2 已验收，见下方第 19、20、22 条。

**现在怎么排查**：

1. **先确认你启动的是 bringup，而不是只有模型描述**：在 `~/microros_ws` 或新终端中加载 `/opt/ros/jazzy/setup.bash` 与 `~/leap_ros_ws/install/setup.bash`，运行 `ros2 launch chuyun_bringup chuyun_bringup.launch.py`。单独 `display.launch.py` 只见模型树；不要同时再跑一份 bringup、`robot_state_publisher` 或 EKF 造成重复发布。
2. **只读核查 TF 与 Topic**：加载同一覆盖层后运行 `ros2 run tf2_tools view_frames`，确认有完整链且没有多个发布者争抢；`ros2 topic echo /odom --once` 检查 pose/twist，`ros2 topic echo /scan --once` 检查字段。`/odom` 是 `nav_msgs/Odometry` 位姿/速度消息，不是可直接当作 TF 的格式；可用 `ros2 topic info /odom -v` 核对其实际发布者，不要为补齐 TF 自写重复节点。
3. **仍报错时不要假定“多发 TF 就行”**：先记录 launch 终端日志、`ros2 node list`、`ros2 topic info /odom -v`、`ros2 topic info /tf -v` 与 `view_frames` 的时间戳，确认 bringup 是否仍在运行、是否加载了正确 install 覆盖层、是否有多个发布者/不同 ROS_DOMAIN_ID 或残留进程。具体其他根因未归档，不编造修复记录。
4. **继续 SLAM 与导航的顺序**：最小建图链路、一次低速实车走图/回环与地图保存已完成，按[每日 runbook 第 11.5 节](leap-ros2-daily.md)保留证据边界。当前进入 P3：停 mapping、保留单套 Agent/bringup，加载已保存地图启动 Nav2，验证生命周期、TF、costmap、规划与失败恢复；同时补 `map_server` 重启重载、重复建图与质量/资源量化，保存成功不等于这些验收通过。M1.8 的量化、重复性与安全缺口仍按第 10 节独立补齐，不因 SLAM 有输出而勾销；仍须避免用反复重启或先调导航参数掩盖层级问题。

命令、层次与安全说明见[每日 runbook 第 9、10、11 节](leap-ros2-daily.md)；经过见 [2026-12-29 bringup 记录](../journal/2026-12-29-bringup-tf-odom-scan.md)、[最小避障闭环记录](../journal/2026-12-29-obstacle-stop-minimal-loop.md)、[2026-12-26 记录](../journal/2026-12-26-first-motion-and-static-tf.md)和 [2027-01-01 SLAM 记录](../journal/2027-01-01-slam-mapping-link.md)。本条区分“早期缺失阻塞已解除”“最小闭环基本响应已实车验证”“建图最小链路已打通”与“地图验收/完整导航/M1.8 全部过关未验收”。

### 17. RViz2 同时勾选 TF 后模型变成“管子”

**现象**：2026-12-29 交接报告，在 WSL2 的 RViz2 中 Fixed Frame 设为 `odom`，RobotModel 状态正常；添加 TF 后模型一度显示成“管子”，取消勾选 TF 后恢复。`view_frames` 与核心 TF 仍可正常工作。

**当前判断**：尚未定位根因。交接推测是 RViz2 同时渲染 RobotModel 与 TF 的刷新/资源竞争，加上 WSL2 软件渲染负载较高；这只是线索，不是已证实结论。不要先重装 URDF、反复重启 bringup 或重写 EKF/TF 节点。

**处理**：TF 只在需要时勾选，Frame Rate 调到 10–15，关闭不必要显示；验证完关闭 RViz2，需要时再开。下次用 `bash scripts/start_rviz2.sh` 确保加载了完整工作空间环境；若随后 RobotModel 状态报错或 `view_frames` 缺少动态链，则回到第 16 条分层检查最新节点/Topic/TF，不把旧一次显示异常当当前根因。如需归档，记录 RViz2 版本、GPU/软件渲染设置、显示项组合及视频/日志；本次无这些原始材料。

### 18. `obstacle_stop.py` 不触发、方向异常或停不下来

**先分清验证范围**：该节点已实车基本验证的是“正前方 ±30°、最近有效距离小于 30 cm → `/cmd_vel` 后退；障碍移开后停止；雷达前向对齐”。它不识别车后和侧方，也没有规划、转向或前进逻辑；障碍在触发区外、在车后、读数无效或 `/scan` 没有数据时，不应期待它触发。实车运动前保持低速、车后净空并保证能立即物理断电。

**只读排查顺序**：

1. 先确认 Bringup 与雷达链路正常，按[每日 runbook 第 10 节](leap-ros2-daily.md)从仓库根目录用 `python3 experiments/01-leap-ros2/obstacle_stop.py` 启动。预期先看到 `[INFO] obstacle_stop started`，命中时看到 `[WARN] Obstacle at ... stopping/backing`。不要在 `move.sh`、手柄或旧速度发布源仍运行时测试；节点持续以 10 Hz 发布 `/cmd_vel`，障碍仍在时会刷新 0.5 秒后退窗口，障碍刚移开也可能继续倒退到窗口到期。
2. 若没有日志，先核对 `/scan` 是否仍在发布、前方障碍是否进入 ±30° 与 30 cm 内；节点用 `BEST_EFFORT` 订阅，忽略超出 `range_min`/`range_max` 或非有限的读数。雷达前向是交接实测确认的，原始扇区映射/安装外参仍未归档，不能只凭实物朝向猜测。
3. 若日志命中但轮子未按预期动作，先物理断电，再查旧 publisher、`/cmd_vel` 发布者与微 ROS/硬件链路，不要叠加新的运动命令或先改雷达参数。方向、停止或刹车距离异常时，停止继续实车试验，记录时间戳、日志和现场条件后再定位。
4. **安全边界**：它只监测正前方，后退时不看车后；无有效前向读数就直接返回，没有独立扫描丢失告警/watchdog（最后的 `back_until` 到期仍会发零）。`Ctrl+C` 的 `finally` 只尽力补发一次零速度，强杀、断电或通信异常都不保证生效。出现异常运动先切断电源；完整经过、代码边界和待补测试见[最小避障闭环记录](../journal/2026-12-29-obstacle-stop-minimal-loop.md)。

### 19. 建图 launch 报 `Source SLAM Toolbox required`（作者硬编码 `/root/slam_ws`）

**现象**：已经能启动 `chuyun_bringup`，但启动 `chuyun_navigation2` 的 `slam_toolbox_mapping.launch.py` 时出现：

```text
RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash
```

**已定位原因（2027-01-01）**：launch 中检查逻辑把期望的 SLAM Toolbox 安装前缀写死为 `/root/slam_ws/install/slam_toolbox`，并与 `get_package_prefix('slam_toolbox')` 的真实路径比较；当前机器 `slam_toolbox` 不在作者的本机路径，所以即使本机有 SLAM Toolbox 也会抛错。这不是“必须把包复制到 `/root/slam_ws`”的证据，也不是 `/cmd_vel`、串口或雷达硬件故障。

**处理**：

1. 确认 `~/leap_ros_ws` 下已经构建 `chuyun_navigation2` 并重新加载覆盖层。如果报的是 `Package 'slam_toolbox' not found` 或 launch 文件不存在，先按环境/缺包问题排查，不要和这条硬编码报错混为一谈。
2. 交接的实际修复是删除或注释 hardcode 检查。可编辑 `~/leap_ros_ws/install/chuyun_navigation2/share/chuyun_navigation2/launch/slam_toolbox_mapping.launch.py`，或找到当前源码中对应文件修改后执行 `colcon build --packages-select chuyun_navigation2` 并重新 `source install/setup.bash`。本次未归档源码准确位置、上游 commit 或补丁完整 diff。
3. **只改 install 副本可能被重新构建覆盖，改源码不重建则 install 不会更新。** 重构建、换覆盖层或更新上游后重新检查该段是否还在；长期应向维护者反馈并移除硬编码，不把本机临时补丁当成官方已修复。
4. 重启后按[每日 runbook 第 11 节](leap-ros2-daily.md)确认 `/slam_toolbox`、`/map` 与 `map → odom`。2027-01-01 晚间已实际建图并保存，但地图质量量化、重启重载和完整 Nav2 仍未验收；若节点在跑而地图不动，继续看第 22 条。

经过与证据边界见 [2027-01-01 SLAM 建图链路记录](../journal/2027-01-01-slam-mapping-link.md)。

### 20. SLAM/Nav2 一键 tmux 栈（`start_leap_mapping.sh` / `start_leap_nav2.sh`）不工作

**先看边界**：`scripts/start_leap_mapping.sh` 和 `scripts/start_leap_nav2.sh` 只是用 tmux 预热三窗口的便利封装；2027-01-01 更深夜只有 WSL 静态核对与隔离行为回归，没有整套实机走查，Nav2 也未真实启动。没有 `/map`、窗口立即退出或导航报错时，先看各窗口日志和下面的层级，不要盲目反复重启、替换会话或改导航参数。出现异常运动一律先切断小车电源，tmux 操作不是急停。

1. **脚本报找不到 tmux**：在 WSL 安装 `sudo apt install -y tmux`（当前实机已有 tmux 3.4，本机未重装验证）。不想安装时用 `bash scripts/start_leap_mapping.sh --print` 只打印三个终端的手动命令；打印模式不检查串口或环境，也不会启动任何进程。
2. **脚本发现同名会话会先结束再重建**：这是当前默认，不再是“默认拒绝”。运行前先 `tmux ls`／`tmux attach -t leap` 辨认；如果是旧栈，先按安全顺序停稳并停旧进程再启动；如果是别的重要任务，停手，或使用 `--no-replace` 让脚本拒绝启动并保留旧会话。`--replace` 保留为显式兼容选项，与 `--no-replace` 同时出现时后出现者生效。即使重建也只结束指定同名 tmux 会话（两脚本默认都叫 `leap`）；不会停止其它终端或其它会话里的旧 Agent/bringup/mapper/Nav2/publisher，也不保证车停，不能替代清场或物理急停。预检失败不会先杀旧会话；要换名称用 `--session <名称>`，但切换前仍需确认旧栈不会与控制冲突。
3. **脚本返回了，但看不到数据**：它不等待 healthy，需 `tmux attach -t leap` 后 `Ctrl+b` 再按 `n` / `p` 检查 `agent`、`bringup`、`mapping` 三窗口日志。Agent 窗口等待 `session established`/`participant created`；bringup 确认 TF/`/odom`/`/scan`；mapping 看 launch 报错（例如第 19 条硬编码）。脚本已确认 tmux、安装文件、三个包可见和串口基础条件，但不等于进程成功运行。
4. **脚本报缺 ROS、安装脚本、包或串口错误**：先在同一个 WSL 中加载脚本默认环境、确认路径、包发现与 `/dev/ttyUSB0` 存在、权限、占用；可用 `--dev`、`--baud`、`LEAP_ROS_WS`、`MICROROS_WS` 指定非默认位置。设好参数不等于允许同时跑两套 Agent 或 bringup；处理好旧进程、串口与权限后再试。
5. **mapping 窗口在跑但 RViz2 看不到地图**：先用 `bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz` 在完整 source 的环境加载已保存配置（Fixed Frame `map`，Map `Transient Local`/`Reliable`、LaserScan `Volatile`/`Reliable`）；若手动添加 LaserScan，按 `/scan` 发布端 QoS 选 `Best Effort`。确认 `/slam_toolbox`、`/map`、`map → odom` 实际存在。RViz2 软件渲染负载高时关闭不需要的显示项；不要因看不到图就推断节点没启动。若能在 RViz2 看到地图但小车移动后地图不扩展，先看第 22 条的 slam_toolbox 触发阈值，不要先改 TF、QoS 或 EKF。
6. **收尾后要确认进程与小车**：先安全停车、结束速度源和停止 Agent，再考虑 `tmux kill-session -t <会话名>`；结束时检查是否还有残留进程、串口是否释放。`Ctrl+C`/kill-session/关闭 WSL 都不能保证实际停车，异常或不确定时先物理断电。
7. **Nav2 脚本预检报地图或套件错误**：`start_leap_nav2.sh` 默认地图是 `~/physical-ai-lab/maps/leap_lab_v1.yaml`，可用 `--map <路径>` 或 `LEAP_MAP_YAML` 指定；路径会转成绝对路径并按单个 launch 参数传递。检查 tmux、ROS/两个环境、三包、串口与地图存在可读都在任何会话处理之前；缺地图先回到 SLAM 存图并核对路径，不要先用清会话掩盖。它只发送交接草案中的 `ros2 launch chuyun_navigation2 navigation2.launch.py map:=<YAML>`，**该真实参数/启动方式尚未验证**；`nav2` 窗口立即报错时先记录完整日志、核对实际 launch 参数、地图 server、定位/TF 与是否同时残留旧 mapping，不要把这当作“Nav2 已启动成功”。它也不启动 RViz2、不等待 healthy、不发零速度。

脚本功能、验证范围与手动命令见[每日 runbook 第 11.6、11.7 节](leap-ros2-daily.md)；本次封装调整见 [mapping 与 Nav2 启动封装记录](../journal/2027-01-01-mapping-nav2-launchers.md)；原始建图结果见 [SLAM 建图链路记录](../journal/2027-01-01-slam-mapping-link.md)。

### 21. RViz2 报 `package://` 资源失败，或找不到 `rviz2` / `chuyun_description`

**典型现象**：手动打开的 RViz2 中 RobotModel 或其他显示项报 `package://...` 无法加载、`Package [...] does not exist`，通常伴随当前终端没有完整 source 工作空间、`AMENT_PREFIX_PATH` 或 `PYTHONPATH` 缺层，或 `chuyun_description` 被另一个 overlay 遮蔽。

**优先处理**：关闭旧的 RViz2，在仓库根目录的 WSL 终端运行：

```bash
bash scripts/start_rviz2.sh
bash scripts/start_rviz2.sh --ws /path/to/other_leap_ros_ws   # 仅当工作空间不在默认位置
```

脚本每次重新加载 `/opt/ros/jazzy/setup.bash` 与 `~/leap_ros_ws/install/setup.bash`，确认 `ROS_DISTRO` 为 `jazzy`、`ros2`/`rviz2` 可找到、`ros2 pkg prefix rviz2` 成功、`ros2 pkg prefix chuyun_description` 解析出的前缀位于所选工作空间的 `install` 下，然后把后续参数透传给前台 `exec rviz2`。`AMENT_PREFIX_PATH` 只打印作诊断，不再要求包含裸的 `install` 根目录。默认工作空间可用 `LEAP_ROS_WS` 或 `--ws <目录>`（优先）覆盖。它只启动显示层，**不启动 Agent、bringup 或 SLAM，不清理旧节点、不发速度**；仍需先有对应节点才能看到 RobotModel/TF 或地图。

**2027-01-01 修复的环境检查误报**：初版要求 `AMENT_PREFIX_PATH` 的某个冒号条目恰好等于工作空间 `install` 根目录，但真实环境列出的是 `.../install/chuyun_bringup`、`.../install/chuyun_description` 等包级前缀（另有 `/opt/ros/jazzy`），于是完整环境被误判为“环境不完整”并在启动前退出。现已删除该精确匹配和报错分支；不要用裸 `install` 子串判断已加载工作空间，应以 `ros2 pkg prefix` 的实际解析及描述包路径归属为准。

- **提示缺少 ROS/工作空间 setup 或加载失败**：确认 `~/leap_ros_ws/install/setup.bash` 存在，且工作空间至少已构建 `chuyun_description`；用 `--ws` 指定实际路径。不要靠到另一个终端拼凑环境；让脚本在新子 shell 中重新加载。
- **找不到 `ros2` / `rviz2` 或无法解析 rviz2 包**：检查 ROS 2 Jazzy 桌面组件是否完整；本机生产脚本的只读检查已能从真实 WSL 环境解析到两者，若提示缺失说明当前主机/安装不完整，先按[新电脑重建手册](../setup/rebuild-wsl2-ros2-jazzy.md)核对安装。
- **找不到 `chuyun_description` 或它解析到别的工作空间**：确认已在该工作空间成功编译该包，且 `--ws` 指向正确目录；脚本会拒绝来自其他 overlay 的描述包，避免显示错误的 mesh/配置。脚本自己的帮助是 `bash scripts/start_rviz2.sh --help`；要传 RViz2 自己的 `--help`，用 `bash scripts/start_rviz2.sh -- --help`。
- **脚本环境检查全部通过但 `package://` 仍失败**：问题可能在该包内缺少 mesh/resource、错误的 URDF 路径或显示项配置。用 `ros2 pkg prefix <包名>` 核对被引用包实际位置，检查报错中的完整 URI；不要把它继续归因于“没 source”。WSL2 GPU/显示服务或特定 TF 显示异常则按第 14、17 条处理。

**验证边界与最新结果**：`start_rviz2.sh` 已通过 WSL 语法、可执行/帮助；修复上述误报后，以仅替换最后 `exec` 行的副本在真实 WSL 环境预检到启动边界，并让隔离模拟回归覆盖真实包级 `AMENT_PREFIX_PATH` 形态，77 项断言通过。2027-01-01 晚间实机用封装重新加载环境后，先前 `package://chuyun_description/...` mesh 加载失败消失，RobotModel 正常显示；这是真实 GUI 的显示成功记录，不等同于每个参数组合/关闭流程或所有地图显示均已逐项验收。完整用法见[每日 runbook 第 9.4、11.4 节](leap-ros2-daily.md)。

### 22. 建图节点在跑、小车在动，但 `map → odom` 冻结且 RViz2 地图不更新

**现象（2027-01-01 晚间已实车定位并修复）**：`/slam_toolbox` 在运行，`/map` 与 `map → odom` 已出现；小车能移动，`/odom` 和 `/odometry/filtered` 明显变化，但 `map → odom` 长时间不动、地图不扩展。mapping 日志出现过 `Message Filter dropping message: frame 'laser_frame' ... queue is full`。排查 QoS、TF、EKF 与时间戳后确认，直接原因是慢速走图时 `mapper_params_online_async_1hz.yaml` 的触发阈值过高，移动距离/转角不足以触发 scan matching；不要仅凭该日志就断言某个节点故障。

**已确认的阈值调整**：在源码的 `chuyun_navigation2/config/mapper_params_online_async_1hz.yaml` 中把 `minimum_time_interval` 从 `0.5` 调为 `0.2`、`transform_timeout` 从 `0.2` 调为 `0.5`、`minimum_travel_distance` 从 `0.5` 调为 `0.2`、`minimum_travel_heading` 从 `0.5` 调为 `0.2`、`map_update_interval` 从 `1.0` 调为 `0.5`；然后：

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
colcon build --packages-select chuyun_navigation2
source install/setup.bash
```

**重启建图 launch 后**：小车移动时 `map → odom` 开始变化，RViz2 地图随移动更新、扩展。键盘遥控默认速度偏快；2027-01-01 晚间实车建图时用的是已安装节点的手动低速入口（当时仓库还没有 `start_teleop.sh`）：

```bash
ros2 run teleop_twist_keyboard teleop_twist_keyboard --ros-args -p speed:=0.15 -p turn:=0.5
```

同日深夜已补齐 `scripts/start_teleop.sh`，后续优先在仓库根目录使用封装，默认同样是 `speed=0.15 m/s`、`turn=0.5 rad/s`：

```bash
bash scripts/start_teleop.sh
bash scripts/start_teleop.sh --speed 0.1 --turn 0.4   # 可选：仅本次覆盖
bash scripts/start_teleop.sh --help
```

脚本每次重新 source `/opt/ros/jazzy/setup.bash` 与所选工作空间的 `install/setup.bash`，校验 ROS 发行版、`teleop_twist_keyboard` 包和可执行文件后，在前台运行已安装节点并透传退出码；支持 `--ws`、`LEAP_ROS_WS`、`TELEOP_SPEED`、`TELEOP_TURN` 与 `--` 透传，速度范围 `(0,0.5]`、转向范围 `(0,1.0]`。它不启动 Agent/bringup/SLAM，不清理旧 publisher，也不发初始零速度；只在清场、确认唯一可信速度源后使用，持续按键会持续移动，离开前先按 `k` 或空格停稳再 `Ctrl+C`，异常先物理断电。封装已通过 WSL 语法/可执行、帮助、真实 WSL 包可见性检查与 69 项隔离模拟，**尚未实车验证**，上面的建图实车经过仍属于手动入口。若要结束 WSL，先完成安全收尾并保存工作，再用 `scripts\stop_ubuntu.bat`；它只强制终止指定发行版，不会发零速度、保证停车或保存，不是急停。完整用法、验证边界和安全警告见[键盘遥控与关闭 Ubuntu 脚本记录](../journal/2027-01-01-teleop-wrapper-and-stop-ubuntu.md)。

本次已用低速遥控完成一圈并回到起点附近做 loop closure（闭环），然后保存地图。上述速率数值来自交接实测报告；没有归档原始 rosbag、每条日志、调参前定量轨迹或调参前后的精度对比，所以不能写成已找到唯一理论根因或已完成量化地图验收。若重构建后仍不更新，先确认正在使用修改后的 install 配置（核对重建输出并重新 source），再查 `/slam_toolbox`、`/scan` QoS、TF、EKF 与时间戳；不要直接把所有阈值再压到很小。完整经过、产物与未验收项见 [SLAM 建图、地图保存与 RViz2 记录](../journal/2027-01-01-slam-map-save-and-rviz.md)。

## 不能停车的排查顺序

1. 先切断小车电源。
2. 在 WSL 中检查是否还有旧的速度发布进程：

   ```bash
   pgrep -af 'micro_ros_agent|ros2 topic pub'
   ```

3. 关闭对应终端，或精确结束 PID。
4. 重新启动 Agent 后，第一时间发送零速度。
5. 若接收端确认收到零速度后仍运动，停止继续发命令，按固件/硬件问题处理。

不要在旧 publisher 仍在运行时，用新的运动命令“试试看”。

`scripts/move.sh` 只在你显式运行时发布 `/cmd_vel`。运动发布结束、失败或收到 `Ctrl+C` / `SIGTERM` 时，它会在清理阶段尝试补发一次零速度（最多等待 5 秒）；补发失败会报错并返回非零退出码，此时应立即切断小车电源。它不会清理其他 publisher，也不保证小车实际停下。2026-12-26 已在实车验证 `forward`、`backward`、`left`、`right`、`stop` 的动作和停车符合预期；这不等于完成故障注入或保证所有异常都能停下，出现持续运动仍先物理断电。

## 清屏不等于清场

| 命令或动作 | 清屏 | 结束旧进程 | 让小车停下 |
| --- | --- | --- | --- |
| `clear` | 是 | 否 | 否 |
| `Ctrl+C` 停止桌面终端中的发布 | 可能 | 是（仅该终端） | 取决于是否补发零速度 |
| 精确 `kill <PID>` | 否 | 是（目标进程） | 不保证 |
| 发零速度 | 否 | 否 | 在链路正常时是 |
| 物理断电 | 否 | 否 | 是 |

最后一行才是异常情况下最可靠的安全手段。

## 记录新问题

问题解决后，把以下内容补到本节或[实验记录](<../templates/session-log.md>)：

- 现象和确切报错。
- 能复现问题的最小步骤。
- 分层定位到哪一层。
- 最终修复方式。
- 如何验证已修复。
- 是否需要更新每日 runbook。

不要把未经验证的猜测写成“已确认原因”。
