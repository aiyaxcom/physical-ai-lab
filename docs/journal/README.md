# 实验记录

这里按时间保存每次动手的记录，目的是让未来的自己知道：当时做了什么、为什么这样做、得到了什么结果。

## 规则

- 每次实验新建一个文件：`YYYY-MM-DD-简短主题.md`。
- 复制[实验记录模板](<../templates/session-log.md>)填写。
- 文件名用 ASCII，便于搜索和跨平台：例如 `2026-12-23-first-sensor-bringup.md`。
- 每次记录后，在下面的索引里加一行。
- 失败和踩坑也要记录；它们比成功结果更能防止重复踩坑。

## 索引

| 日期 | 主题 | 里程碑 | 结论摘要 | 记录 |
| --- | --- | --- | --- | --- |
| 2026-12-23 | 项目建档：整理计划、进度与操作手册 | 全项目 | 建立文档基线；M1.3 启动，待做冷启动走查 | 本文件所在仓库的初始版本 |
| 2026-12-26 | 实车点动与 URDF/静态 TF：从能运动到看见模型 | M1.3 进行中；TF 前置任务 | `move.sh` 五个基本命令实车通过；`leap_interfaces`、`chuyun_description` 已编译，RViz2/静态 TF 可见；仍缺 `odom → base_footprint` 动态 TF，`/odom`、bringup、`/scan` 与 P0–P4 待确认/执行 | [实车点动与静态 TF](2026-12-26-first-motion-and-static-tf.md) |
| 2026-12-29 | bringup、完整 TF、`/odom` 与 `/scan`：感知链路首次接通 | M1.3 进行中；M1.4 部分完成；TF 前置推进 | `chuyun_bringup` 构建并启动，预置 EKF 发布 `odom → base_footprint`（约 29 Hz），完整 TF 已见；`/odom` 有 pose/twist，`/scan` 约 10 Hz、`laser_frame`；`odom` 缺失阻塞解除，但当时最小避障闭环、SLAM 与正式 Nav2 验证仍未完成；同日稍后的最小闭环基本验证见下一行 | [bringup 与感知链路](2026-12-29-bringup-tf-odom-scan.md) |
| 2026-12-29 | 最小避障闭环：前方近场触发后退，障碍移开后停止 | M1.8 进行中（基本行为已实车验证）；M1.3/M1.4 进行中 | `obstacle_stop.py` 订阅 `/scan` 前向 ±30°，30 cm 内以 `-0.10 m/s` 后退并刷新 0.5 秒窗口；实车确认后退方向、障碍移开后停止、雷达前向对齐。硬编码且无后向保护/独立扫描 watchdog，量化、重复性与完整过关证据待补 | [最小避障闭环](2026-12-29-obstacle-stop-minimal-loop.md) |
| 2027-01-01 | SLAM 建图链路：编译导航包、修复 launch 硬编码并确认 `/map` | M1.6 进行中；M1.3/M1.4/M1.8 仍未完整过关 | 构建 `chuyun_navigation2`，移除建图 launch 中 `/root/slam_ws/install/slam_toolbox` 的非本机路径检查；`/slam_toolbox`、`/map`、`/map_metadata` 与 `map → odom` 已出现。新增 `start_leap_mapping.sh`（本地模拟验证，未整套实车走查）；地图质量、遥控走图、保存/重载与 Nav2 未验收 | [SLAM 建图链路](2027-01-01-slam-mapping-link.md) |
| 2027-01-01 晚间 | SLAM 实车建图、回环存图与 RViz2 环境封装 | M1.6 进行中（基本建图/存图有证据）；M1.7 待启动 | 用 `start_rviz2.sh` 完整 source 后 RobotModel 正常，解除 `package://` mesh 误报；调低 slam_toolbox 触发阈值并重建后地图随移动更新，一圈回环并保存 `maps/leap_lab_v1.{pgm,yaml}` 与 `config/leap_slam.rviz`。重载、重复性、质量量化和 Nav2 未验收 | [SLAM 地图保存与 RViz2](2027-01-01-slam-map-save-and-rviz.md) |
| 2027-01-01 深夜 | 键盘遥控封装与关闭 Ubuntu 脚本 | M1.3 进行中（补日常封装） | 新增 `start_teleop.sh`（默认 `speed=0.15`、`turn=0.5`，69 项隔离模拟，尚未实车）与 `stop_ubuntu.bat`（确认后仅 `wsl --terminate` 指定发行版，47 项 mock 及真实 WSL 不存在发行版错误路径，未真实终止运行中的 Ubuntu）；它们不是急停或停车保证，导航/安全验收不变 | [键盘遥控与关闭 Ubuntu 脚本](2027-01-01-teleop-wrapper-and-stop-ubuntu.md) |
| 2027-01-01 更深夜 | mapping 更名与 Nav2 启动封装 | M1.3 进行中（补日常封装）；M1.7 尚未启动验收 | `start_leap_stack.sh` 更名为 `start_leap_mapping.sh`；新增 `start_leap_nav2.sh`，三窗口 Agent/bringup/Nav2，默认加载 `maps/leap_lab_v1.yaml`。两脚本同名会话默认重建、`--no-replace` 保护旧会话，预检在停止会话之前；WSL 语法/帮助/打印与 14 组隔离行为回归通过，**未启动真实栈、未实车导航** | [mapping 与 Nav2 启动封装](2027-01-01-mapping-nav2-launchers.md) |

## 当前还没有完成的实验

- [ ] M1.3 每日 runbook 完整冷启动走查（剩余 USB/Agent/状态脚本与电池数据）；补 `move.sh` 定量记录和车边急停确认。
- [ ] M1.4 传感器接入：`/scan` 已首次实测（约 10 Hz）；继续归档雷达/IMU 型号、接口、供电、安装外参及 `/imu` 实际数据，并完成两传感器稳定运行 5 分钟的验收。
- [x] TF 前置：启动 `chuyun_bringup` 后，预置 EKF 已提供 `odom → base_footprint`，完整 TF 已由 `view_frames` 和 `/odom` 数据确认；不再需要自写动态 TF 节点。
- [ ] 最小安全闭环加固与 M1.8 完整过关：`obstacle_stop.py` 已实车验证前方 ±30°、30 cm 内触发低速后退、障碍移开后停止；继续补可配置参数、带时间戳的重复测试、检测→零速度延迟、实际刹停距离/后退总位移、误/漏触发与失败模式，参数硬编码、无后向保护/独立扫描丢失 watchdog 的边界仍须处理。
- [ ] M1.5 EKF 对比实验：上游预置 EKF 已运行，但原始里程计与融合结果对比、误差和异常场景尚未验证。
- [ ] M1.6 SLAM 建图：2027-01-01 上午打通最小链路，晚间已实车低速走图、回环并保存一次地图与 RViz2 配置到 `maps/leap_lab_v1.{pgm,yaml}`、`config/leap_slam.rviz`。继续做重启后 `map_server` 重载、重复建图/回环、质量/覆盖/闭环与资源量化；保存完成不等于 M1.6 全部过关。
- [ ] M1.7 Nav2 点到点导航：`odom` TF 阻塞已解除，已保存地图；Nav2 尚未启动验证。下一步 P3：停掉 mapping，加载已保存地图启动 Nav2 并发 `2D Goal Pose`，记录路径、代价地图、恢复与失败模式；同时保留 M1.6 重载/质量与 M1.8 量化安全待办。
- [ ] M1.8 30 cm 障碍急停闭环（与上面的最小安全闭环是同一项）：基本后退/停止响应已实车验证，但尚未满足全部量化、可重复性与安全验收条件。
