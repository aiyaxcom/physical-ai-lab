# SLAM 建图链路：编译导航包、处理 launch 硬编码并确认 `/map`

> 记录日期：2027-01-01。依据当天交接的进展总结整理；未提供的原始日志、地图文件、建图面积/质量数据、截图和性能指标不补写。
>
> **后续更新（2027-01-01 晚间）**：本文保留当天较早时“最小链路已通、尚未走图保存”的历史状态。晚间已调低 `mapper_params_online_async_1hz.yaml` 触发阈值、重建并重启，地图随低速移动更新，完成一圈回环并保存 `maps/leap_lab_v1.{pgm,yaml}` 与 `config/leap_slam.rviz`；`start_rviz2.sh` 经实机验证正常显示 RobotModel。地图质量/重载与 Nav2 仍未验收，最新记录见[SLAM 实车建图、回环存图与 RViz2 环境封装](2027-01-01-slam-map-save-and-rviz.md)。

## 基本信息

- 当前里程碑：路径一 M1.3 日常操作与安全基线（仍进行中）、M1.4 传感器接入（进行中）、M1.8 最小闭环（基本行为已实车验证，量化和安全验收未完成）；本次进入 **M1.6 SLAM 建图（进行中）**。
- 本次目标：把已有的 `/scan`、`/odom` 和完整 TF 接到 SLAM，确认 `slam_toolbox` 能启动并发布地图与 `map → odom`。
- 预期结果 / 假设：加载 `leap_ros_ws` 覆盖层后启动 `chuyun_navigation2` 的建图 launch，应出现 `/slam_toolbox` 节点、`/map` 与 `map → odom`；这一步只验证建图链路，不等于完成建图、保存后重载或 Nav2 导航。
- 代码或文档版本：当天交接前的文档基线为 `a48e5ae`（`docs: record obstacle-stop validation progress`）；`~/leap_ros_ws` 的上游 commit、构建日志和 launch 修改 diff 未归档。记录整理时还新增了一键启动脚本和本批文档。

## 环境与准备

- 小车：出云科技 LEAP ROS 2 标准版套件（不带图传）；上位机 Redmi Book 14，i5-12500H、16 GB，Windows 11 + WSL2 + Ubuntu 24.04 + ROS 2 Jazzy。
- 起点：`micro-ROS Agent` 已连接并可驱动 `/cmd_vel`；`scripts/move.sh` 已实车验证，零速度可停车，残留速度风险已有记录；`chuyun_bringup` 可启动，预置 EKF 发布 `odom → base_footprint`，完整 TF、`/odom` 与约 10 Hz 的 `/scan`（`frame_id: laser_frame`）已有实机证据；`obstacle_stop.py` 最小避障响应已实车基本验证。
- 文档整理时在 WSL 检查到 `tmux 3.4`，并用 `ros2 pkg prefix --share chuyun_navigation2` 确认导航包在当前工作空间可定位；这不等同于当天所有 launch 结果都有原始附件。
- 安全：启动整套栈前先清场并确认旧 `/cmd_vel` 发布源；低速遥控、远离易损物并保留可立即断电的手段。不要同时运行 `move.sh`、`obstacle_stop.py`、手柄遥操或其他速度发布源。

## 操作步骤

以下为交接记录中成功执行的构建、启动与检查方式。

### 1. 构建导航包

```bash
cd ~/leap_ros_ws
source /opt/ros/jazzy/setup.bash
source install/setup.bash
colcon build --packages-select chuyun_navigation2
source install/setup.bash
```

`chuyun_navigation2` 在当前工作空间构建完成；无需据此声称所有其他导航组件或完整 Nav2 已通过验收。

### 2. 处理建图 launch 的硬编码路径

直接启动时出现：

```text
RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash
```

原因是 `slam_toolbox_mapping.launch.py` 中保留了作者本机的检查：它要求 `get_package_prefix('slam_toolbox')` 的真实路径等于 `/root/slam_ws/install/slam_toolbox`。当前环境不是该前缀时，即使 `slam_toolbox` 能定位，也会被这段检查拦截。

交接的实际处理是删除或注释这段检查，使当前工作空间中的应用能启动。可修改 `install` 里的部署副本，或修改源码后重新 `colcon build`；但只改部署副本的改动静止以重新构建为界。当前已操作的完整路径是工作空间内的 `install/chuyun_navigation2/share/chuyun_navigation2/launch/slam_toolbox_mapping.launch.py`。上游源码副本在本机的准确位置、修改前后的完整 diff 和上游是否已修复均未归档；新机器从干净 clone 重建时仍需检查，不能默认补丁会跟随工作空间。

### 3. 启动 SLAM 建图

确认 Agent 与 `chuyun_bringup` 正在运行，且没有重复的 TF、里程计或 `/cmd_vel` 发布源。在另开的 WSL 终端中：

```bash
source /opt/ros/jazzy/setup.bash
source ~/leap_ros_ws/install/setup.bash
ros2 launch chuyun_navigation2 slam_toolbox_mapping.launch.py
```

### 4. 验证节点、话题与 TF

```bash
ros2 node list | grep slam
ros2 topic list | grep -E "map|scan|odom"
ros2 run tf2_ros tf2_echo map odom
```

本次交接报告的观测结果：

- 节点列表包含 `/slam_toolbox`。
- 话题列表包含 `/map`、`/map_metadata`、`/odom`、`/odom/ekf_input`、`/odometry/filtered`、`/scan`、`/slam_toolbox/scan_visualization`。
- `tf2_echo map odom` 观察到 `map → odom`，且 `/map` 已出现。

### 5. 一键启动封装（当日上午旧版记录；更深夜已更名并更新默认策略）

当日上午根据交接建议新增 `scripts/start_leap_stack.sh`（位于仓库根目录运行），用 tmux 的 `agent`、`bringup`、`mapping` 三个窗口依次启动 Agent、bringup 与上述 SLAM launch。2027-01-01 更深夜该脚本经 `git mv` 更名为 `scripts/start_leap_mapping.sh`，并改为同名会话默认重建、`--no-replace` 保护旧会话；**当前实际入口、默认行为、测试和未实车边界以[更深夜的启动封装记录](2027-01-01-mapping-nav2-launchers.md)及每日 runbook 第 11.6、11.7 节为准**，下面保留上午旧版的历史记录：

```bash
# 仅在 WSL 里还没有 tmux 时需要安装
sudo apt install -y tmux

bash scripts/start_leap_mapping.sh
tmux attach -t leap

# 只查看窗口或结束整套会话
tmux list-windows -t leap
tmux kill-session -t leap
```

- 默认串口 `/dev/ttyUSB0`、波特率 `921600`、tmux 会话 `leap`、工作空间 `~/microros_ws` 与 `~/leap_ros_ws`；可用 `--dev`、`--baud`、`--session`、`LEAP_PORT`、`LEAP_BAUD`、`LEAP_STACK_SESSION`、`MICROROS_WS`、`LEAP_ROS_WS` 和 `LEAP_ROS_SETUP` 调整，完整参数见 `bash scripts/start_leap_mapping.sh --help`。
- **当日上午旧版**不带 `--replace` 时遇到同名 tmux 会话会拒绝覆盖；更深夜已改为默认结束重建，`--no-replace` 才拒绝覆盖并保留旧会话。无论新旧，`--replace` 都不检查或停止其他终端中的 Agent、bringup、mapping、手柄或 `obstacle_stop.py`，也不会让小车物理停车。脚本只操作指定同名会话，不发送零速度，也不保证三个进程已健康连接；创建后须 attach 查看日志，连接后再用 `move.sh stop` 补零并确认 `/scan`、`/odom`、TF 与 `map → odom`。
- 不想用 tmux 时，`bash scripts/start_leap_mapping.sh --print` 只打印三个终端的手动命令，不检查串口/工作空间，也不启动进程。
- **验证范围**：当日上午旧版通过 `bash -n`、权限设置与隔离 tmux/模拟 ROS 的本地测试（58 项，覆盖帮助、参数、缺工具/工作空间/包、会话已存在与 `--replace`、串口权限、命令下发顺序和失败清理等）。更深夜更名并加入 Nav2 新脚本后，两入口通过 WSL 静态核对与 14 组隔离行为回归，仍未用封装一次性启动真实三进程，也未验证真实缺包/串口占用或 Nav2 launch 参数；当天实机链路打通依据的是上文手动构建与启动交接，不是本地模拟测试。

## 观察结果

- 构建成功并重新加载覆盖层后，`slam_toolbox_mapping.launch.py` 可启动；`/slam_toolbox` 节点运行中。
- 地图、SLAM 相关话题已发布，`map → odom` TF 已出现；这证明从传感器/里程计/已有 TF 到 SLAM 输出 `map` 与 `map → odom` 的数据链路已接通。
- 原有 `/odom`、`/odometry/filtered`、`/scan` 等话题仍在；本次没有归档 `/map` 的尺寸、分辨率、占用栅格内容、更新频率、地图面积、闭环次数、CPU/内存占用或建图耗时。
- 尚未记录实际遥控走图过程、是否完成完整房间地图、地图在 RViz2 中的最终画面，也未执行保存后重新加载的验收。

## 问题与定位

- 现象：执行建图 launch 后立即报 `RuntimeError: Source SLAM Toolbox required; source /root/slam_ws/install/local_setup.bash`，没有进入正常建图。
- 定位层：不是串口、micro-ROS、雷达驱动或 TF 断链，而是 `chuyun_navigation2` 的 Python launch 文件在启动阶段执行了作者本机路径等式检查。
- 根因：`source_prefix` 硬编码为 `/root/slam_ws/install/slam_toolbox`；当前环境的 `slam_toolbox` 包前缀不同，检查抛出异常。
- 修复与验证：去掉当前工作空间 launch 中的该硬编码检查后能启动，随后以 `/slam_toolbox` 节点、地图相关话题和 `map → odom` 验证链路。该做法只解决当前环境的启动拦截，并未修改上游源码仓库或验证其发布物。

## 结论与下一步

- 本次结论：**SLAM 建图链路已打通**：`/scan` + `/odom` + TF → `slam_toolbox` → `/map` + `map → odom`。`chuyun_bringup` 仍是底盘、状态估计和 TF 核心，应保持单套运行；`chuyun_navigation2` 的建图 launch 需要上述本机路径兼容修复。
- 是否达到里程碑过关条件：**否，M1.6 仅为进行中。** 节点/话题/TF 出现是最小链路证据；尚未证明地图质量与一致性、覆盖完整环境、闭环、长期运行、地图保存和重启加载。M1.7 Nav2 导航未从此前的未验收状态转为通过；M1.8 的量化与安全边界仍未补齐，M1.4/M1.5 也不因此完成。
- RViz2 看地图建议：Fixed Frame 设为 `map`，Map 的 QoS 使用 `Transient Local`，LaserScan 使用 `Best Effort`；WSL2 下验证完可关闭 RViz2，减轻软件渲染负载。
- 下一步（最多 3 条，按优先级）：
  1. 先在 RViz2 查看 `/map` 与 `/scan`，在清场与低速条件下遥控小车走一圈，观察栅格、前向方向与闭环表现；本次尚未归档实际走图结果。
  2. 建图完成后保存地图到 `~/physical-ai-lab/maps/`，再做重启加载和一致性检查。参考入口是 `ros2 run nav2_map_server map_saver_cli -f ~/physical-ai-lab/maps/<map_name>`；具体参数与结果本次未执行、未验证，先确认 `map_saver_cli` 可用和目录存在。
  3. 地图保存/加载通过后再进入 P3：Nav2 导航。与此同时保留 M1.8 配置化/重复测试与停距量化、M1.4 外参、IMU/EKF 对比等待办，不把 SLAM 链路打通写成安全验收或完整导航通过。

## 需要同步更新

- [x] [ROADMAP.md](../../ROADMAP.md)（M1.6 进行中，保留 M1.7/M1.8 未验收边界）
- [x] [STATUS.md](../../STATUS.md)（当前焦点、下一步、脚本、环境快照、待确认与风险）
- [x] [每日 runbook](../runbooks/leap-ros2-daily.md)（第 11 节 SLAM 建图、一键栈与检查清单）
- [x] [故障排查](../runbooks/leap-ros2-troubleshooting.md)（硬编码路径与 tmux 栈问题）
- [x] [环境记录](../setup/environment.md)、[重建手册](../setup/rebuild-wsl2-ros2-jazzy.md)、[README](../../README.md) 与[实验记录索引](README.md)

## 附件

- 原始证据附件：无。未提供原始终端日志、完整 launch 文件 diff、`view_frames`/TF 图、地图文件、截图或录屏、性能/质量量化数据；本记录只保存交接中可复核的命令、异常文本、观察结论与明确未验证的边界。
