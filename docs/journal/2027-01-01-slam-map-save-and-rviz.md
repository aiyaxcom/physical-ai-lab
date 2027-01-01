# SLAM 实车建图与存图：修复 RViz2、降低触发阈值、保存地图

> 记录日期：2027-01-01（晚间交接）。依据当天最新进展总结与仓库 `13c00a6` 中的地图、RViz2 配置文件整理；未提供的完整日志、录屏、资源占用和地图质量量化数据不补写。

## 基本信息

- 当前主线：路径一从 M1.6 SLAM 实车建图、存图推进到 **P3 / M1.7 Nav2 导航启动准备**。M1.7 尚未启动验证，更未通过点到点导航验收。
- 本次目标：让 RViz2 稳定显示车体模型，定位地图不更新的原因，完成低速走图、回环、地图保存和 RViz2 配置保存。
- 起点：`chuyun_navigation2` 已能启动，`/slam_toolbox`、`/map`、`map → odom` 已出现；此前尚未确认地图随车移动更新，也未保存地图。
- 产物版本：地图和 RViz2 配置已提交到仓库，commit `13c00a6 add config and maps`；上一文档基线为 `efaad5c`。上游工作空间 commit、完整调参 diff 与原始实机日志仍未归档。

## 环境与准备

- 小车：出云科技 LEAP ROS 2 标准版套件；上位机 Redmi Book 14（i5-12500H、16 GB），Windows 11 + WSL2 + Ubuntu 24.04 + ROS 2 Jazzy。
- 依赖：micro-ROS Agent 已连接；保持单套 `chuyun_bringup` 提供 URDF、EKF、`odom → base_footprint` 与各传感器 TF；`slam_toolbox` 由 `chuyun_navigation2` 的 mapping launch 启动。
- 安全：先确认车边有可立即操作的电源开关或急停，清场、架空或低速测试；建图走图时避免其他 `/cmd_vel` 发布源，异常运动先物理断电。RViz2 验证完可关闭，降低 WSL2 软件渲染负载和发热。

## 本次操作与观察

### 1. 修复 RViz2 的 `package://` mesh 路径问题

- 之前 RobotModel 报 `Could not load mesh resource 'package://chuyun_description/...'`。
- 核对 STL 实际存在于 `install/chuyun_description/share/chuyun_description/meshes/leap_ros/`。
- 根因是启动 RViz2 的终端没有完整加载 `~/leap_ros_ws/install/setup.bash`，不是 mesh 文件丢失。
- `scripts/start_rviz2.sh` 在脚本内重新 source `/opt/ros/jazzy/setup.bash` 与 `~/leap_ros_ws/install/setup.bash`，以 `ros2 pkg prefix chuyun_description` 的宽松包来源检查替代早先错误的 `AMENT_PREFIX_PATH` 精确匹配，再前台启动 `rviz2`。可通过 `-d <配置文件>` 等参数加载保存的 RViz2 配置。
- **结果：通过封装启动后 RobotModel 正常显示，`package://` 解析失败不再阻断建图。** 这补齐了 `start_rviz2.sh` 的实际 GUI 使用证据；封装只负责显示层，不启动 Agent、bringup 或 SLAM。

### 2. 处理 mapping launch 的硬编码检查

直接启动曾报：

```text
RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash
```

原因是 `slam_toolbox_mapping.launch.py` 要求 `slam_toolbox` 的安装前缀恰为 `/root/slam_ws/install/slam_toolbox`。本机上的处理是删除或注释该检查；可改安装目录中的 launch 副本，或改源码后重新构建。**注意：修改安装副本不是持久修复，重新构建可能覆盖；上游是否已修复与实际补丁 diff 未归档，迁移或重建后需复查。**

### 3. 确认建图链路与输入

保持 Agent 与 bringup 运行，加载 `/opt/ros/jazzy/setup.bash` 和 `~/leap_ros_ws/install/setup.bash` 后启动 `slam_toolbox_mapping.launch.py`。交接确认：

| 项目 | 观察值 | 说明 |
| --- | --- | --- |
| SLAM 节点 | `/slam_toolbox` 运行 | mapping launch 已启动 |
| `/map` | 约 1 Hz 发布 | 地图话题存在且有周期输出 |
| `/map_metadata` | 已发布 | 地图元数据话题 |
| `map → odom` | 存在，随后随车移动变化 | 起初冻结是触发阈值问题，不是 TF 断链 |
| `/scan` | 约 10 Hz，`frame_id: laser_frame`，`BEST_EFFORT` | `slam_toolbox` 订阅使用 `BEST_EFFORT`，QoS 兼容 |
| `/odom` | 约 23–25 Hz | 供 EKF 使用 |
| `/imu` | 约 27–28 Hz | 预置 EKF 输入在这一阶段观察到数据 |
| `/odometry/filtered` | 随小车移动明显变化 | EKF 输出正常更新 |
| EKF | 配置 `frequency: 30.0` | 发布 `odom → base_footprint` |
| TF 链 | `odom → base_footprint → base_link → laser_frame` | 加上 SLAM 后为 `map → odom → …` |
| 时间戳 | `/scan` 与系统时间对齐，无持续大偏差 | 排查未发现持续时戳错位 |

mapping 日志曾出现：

```text
Message Filter dropping message: frame 'laser_frame' ... queue is full
```

仅凭这条告警不能断言 TF、QoS 或 EKF 故障。逐一核对后，直接原因是触发阈值过高；调整参数并移动后已看到地图更新，支持该根因判断。原始日志未归档，告警是否仍偶发没有量化记录。

### 4. 定位并修复“地图不更新”

- 现象：小车能移动，`/odom` 与 `/odometry/filtered` 明显变化，但 `map → odom` 长期不变，RViz2 中地图不扩展。
- 根因：`slam_toolbox` 的触发阈值相对手动慢速走图过高，车的移动距离/转角不足以触发 scan matching；不是 TF、QoS 或 EKF 故障。
- 参数文件（交接给出的是源码路径）：

  `~/leap_ros_ws/src/chuyun_navigation2/config/mapper_params_online_async_1hz.yaml`

- 本机安装副本 `~/leap_ros_ws/install/chuyun_navigation2/share/chuyun_navigation2/config/mapper_params_online_async_1hz.yaml` 已核对到以下新值：

| 参数 | 原值 | 调整后 | 作用 |
| --- | ---: | ---: | --- |
| `minimum_time_interval` | 0.5 | **0.2** | 两次处理的最小时间间隔 |
| `transform_timeout` | 0.2 | **0.5** | 等待 TF 的超时 |
| `minimum_travel_distance` | 0.5 | **0.2** | 触发 scan matching 的最小平移 |
| `minimum_travel_heading` | 0.5 | **0.2** | 触发 scan matching 的最小转角 |
| `map_update_interval` | 1.0 | **0.5** | 地图更新周期 |

修改后重新构建并加载环境：

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
colcon build --packages-select chuyun_navigation2
source install/setup.bash
```

重新启动 `slam_toolbox_mapping.launch.py`。交接未提供源码副本的完整 grep/构建日志；部署用安装副本的值已只读核对。

### 5. 低速走图与闭环

- 交接确认：小车移动时 `map → odom` 开始变化，RViz2 地图随移动更新、扩展；随后低速遥控走完一圈，回到起点附近做 loop closure。
- 键盘遥控默认速度偏快，已用低速方式：

  ```bash
  ros2 run teleop_twist_keyboard teleop_twist_keyboard --ros-args -p speed:=0.15 -p turn:=0.5
  ```

- 交接提到 `scripts/start_teleop.sh`，但检查 Windows 仓库、WSL `~/physical-ai-lab/scripts/`，以及搜索 `~/physical-ai-lab`、`~/leap_ros_ws` 均未找到该封装；仓库中只有上游 `chuyun_joy_teleop` 包。因此本记录只把上面的 `ros2 run` 命令作为可参考的低速遥控方式，**不把 `start_teleop.sh` 写成已归档或已验证脚本**。若之后补入该脚本，应实测后单独更新文档。**2027-01-01 深夜补记**：随后已新增 `scripts/start_teleop.sh`，在重新加载并校验环境后前台启动相同的低速键盘遥控默认值；它目前通过 WSL 语法/可执行、帮助、真实 WSL 包可见性检查与 69 项隔离模拟，**尚未实车使用**，不把本页实车走图归为封装验收。同时新增收尾用 `scripts/stop_ubuntu.bat`（只强制终止指定 WSL 发行版，并非停车/急停）；详见[键盘遥控与关闭 Ubuntu 脚本记录](2027-01-01-teleop-wrapper-and-stop-ubuntu.md)。
- 证据边界：交接确认地图随动更新和完成回环；未提供累计行驶时间、速度曲线、地图面积、覆盖完整率、重影/漂移量化、闭环次数、CPU/内存或长时间稳定性数据，也没有原始录屏/日志。

### 6. 保存地图与 RViz2 配置

已归档到仓库并由 commit `13c00a6` 同步：

| 文件 | 已核对内容 |
| --- | --- |
| `maps/leap_lab_v1.yaml` | `image: leap_lab_v1.pgm`、`mode: trinary`、`resolution: 0.050`、`origin: [-0.894, -1.225, 0]`、`negate: 0`、`occupied_thresh: 0.65`、`free_thresh: 0.196` |
| `maps/leap_lab_v1.pgm` | 二进制 P5，`126 × 186` 像素，最大灰度值 255，23451 字节 |
| `config/leap_slam.rviz` | 固定坐标系 `map`，Frame Rate 10；包含 RobotModel、TF、Map、LaserScan；Map 订阅 `/map`（Transient Local / Reliable），LaserScan 订阅 `/scan`（Volatile / Reliable） |

保存后的启动入口：

```bash
bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz
```

本次交接未记录实际使用的 `map_saver_cli` 命令与原始输出，因此不补写保存命令参数。文件存在与字段/图像头已实际核对，说明地图和 RViz2 配置已落盘并进入版本管理；**地图尚未在重启后由 `map_server` 成功加载以验证路径、初始定位和一致性，不能把“文件已保存”写成“重载与建图可重复性已验收”。**

## 问题与定位

- RViz2 mesh 报错：根因是终端漏加载工作空间 overlay；以 `start_rviz2.sh` 完整 source 并按实际包前缀校验后解决。
- 建图启动报错：根因是上游 launch 硬编码 `/root/slam_ws`，按前文处理。
- 地图不更新：起初怀疑 QoS、TF、EKF 或时间戳，核对后均为正常；根因是 `slam_toolbox` 手动慢速走图时触发阈值偏高。降低三项触发/时间阈值并重建后，`map → odom` 与地图随动更新。
- 尚未定论：`Message Filter dropping message ... queue is full` 告警的偶发频率及对地图质量的量化影响；不能因为调参后能建图就忽略该日志。

## 结论与下一步

- 结论：**SLAM 实车建图与地图保存已完成，RViz2 能通过封装正常显示模型与地图。** 主要阻塞已从“地图不更新/未保存”推进到“准备启动 Nav2 加载已保存地图并验证导航”。
- 验收边界：M1.6 的一次完整实车建图、回环和存图已实现，地图 YAML/PGM 与 RViz2 配置已归档；严格的可重复建图、地图重载/一致性及质量量化仍未单独验收。M1.7 仍是未启动验证，不能写成导航已通过。M1.8 的量化与安全边界、M1.4/M1.5 的外参/IMU/EKF 对比较早待办不因本次进展消失。
- **下一步 P3（尚未执行或验收）**：
  1. 停掉 tmux 的 `mapping` 窗口（`Ctrl+C`）；确认只保留单套 Agent/bringup 与可信速度源，车边急停可用。
  2. 用 `chuyun_navigation2/navigation2.launch.py` 加载 `~/physical-ai-lab/maps/leap_lab_v1` 的已保存地图并启动 Nav2；具体参数未归档，启动前先核对包与 launch 用法。
  3. 用 `bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz` 启动 RViz2。
  4. 用 RViz2 `2D Goal Pose` 发目标，观察路径、代价地图与恢复行为；记录定位漂移、规划失败、恢复触发、TF 延迟、`/cmd_vel` 冲突等失败模式。

## 需要同步更新

- [x] [ROADMAP.md](../../ROADMAP.md)（M1.6 实车建图与存图、M1.7 下一步 Nav2）
- [x] [STATUS.md](../../STATUS.md)（当前焦点、下一步、环境快照、待确认与风险）
- [x] [每日 runbook](../runbooks/leap-ros2-daily.md)（第 11 节调参、存图、RViz2 与 P3 启动清单）
- [x] [故障排查](../runbooks/leap-ros2-troubleshooting.md)（mesh 解析、地图不更新与 Nav2 待验证边界）
- [x] [环境记录](../setup/environment.md)、[重建手册](../setup/rebuild-wsl2-ros2-jazzy.md)、[README](../../README.md) 与[实验记录索引](README.md)

## 附件

- 仓库产物：`maps/leap_lab_v1.pgm`、`maps/leap_lab_v1.yaml`、`config/leap_slam.rviz`（commit `13c00a6`）。
- 原始实机日志、录屏、截图、调参完整 diff、资源指标和地图质量量化数据：本次未提供/未归档。SHA256：PGM `E69886716FAFA4D9E9DE35FDD0E6B19854AFC496A2375C787D8E4757A351EC9D`；YAML `886A176B87D1EBBFD5C2EEB35B316F276F992D0D5B9FE47E594B317207C57D32`；RViz `09CD29AA35A273F6E4A3E53253AC8AF6715904AF944A6DCAB06AAEB2E056E1BF`。
