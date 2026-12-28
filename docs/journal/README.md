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
| 2026-12-29 | bringup、完整 TF、`/odom` 与 `/scan`：感知链路首次接通 | M1.3 进行中；M1.4 部分完成；TF 前置推进 | `chuyun_bringup` 构建并启动，预置 EKF 发布 `odom → base_footprint`（约 29 Hz），完整 TF 已见；`/odom` 有 pose/twist，`/scan` 约 10 Hz、`laser_frame`；`odom` 缺失阻塞解除，但最小避障闭环、SLAM 与正式 Nav2 验证仍未完成 | [bringup 与感知链路](2026-12-29-bringup-tf-odom-scan.md) |

## 当前还没有完成的实验

- [ ] M1.3 每日 runbook 完整冷启动走查（剩余 USB/Agent/状态脚本与电池数据）；补 `move.sh` 定量记录和车边急停确认。
- [ ] M1.4 传感器接入：`/scan` 已首次实测（约 10 Hz）；继续归档雷达/IMU 型号、接口、供电、安装外参及 `/imu` 实际数据，并完成两传感器稳定运行 5 分钟的验收。
- [x] TF 前置：启动 `chuyun_bringup` 后，预置 EKF 已提供 `odom → base_footprint`，完整 TF 已由 `view_frames` 和 `/odom` 数据确认；不再需要自写动态 TF 节点。
- [ ] 最小安全闭环：`/scan` 数据已确认，但尚未实现或实车验证“前方 30 cm 障碍 → 停车/后退”；完成后才回到完整 Nav2。
- [ ] M1.5 EKF 对比实验：上游预置 EKF 已运行，但原始里程计与融合结果对比、误差和异常场景尚未验证。
- [ ] M1.6 SLAM 建图。
- [ ] M1.7 Nav2 点到点导航：`odom` TF 阻塞已解除，但尚未正式跑完整导航。
- [ ] M1.8 30 cm 障碍急停闭环（与上面的最小安全闭环是同一项）。
