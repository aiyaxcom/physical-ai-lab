# 建图与 Nav2 启动封装：mapping 更名、Nav2 新脚本与隔离回归

## 基本信息

- 日期：2027-01-01 更深夜
- 当前里程碑：M1.3 日常操作与安全基线（进行中）；M1.7 Nav2 尚未启动验收
- 本次目标：把原有栈脚本整理为建图入口，并新增加载已保存地图的 Nav2 入口
- 代码或文档版本：基于 `79db5d6` 的本地修改（本次尚未提交）

## 起因

P3 的下一步是停掉 mapping，再加载已保存地图启动 Nav2。用户给出四步脚本设计：清掉旧会话、把 `start_leap_stack.sh` 更名为 `start_leap_mapping.sh`、增加 `start_leap_nav2.sh`、给两个 shell 脚本可执行权限。本次保留原 mapping 脚本已有的参数和环境校验，在其上修改，而不是用简化草案覆盖；没有删除 `start_leap_core.sh`（仓库中原本不存在），也没有对真实 tmux 会话执行清理。

## 1. 两个入口

从仓库根目录运行：

```bash
bash scripts/start_leap_mapping.sh
bash scripts/start_leap_nav2.sh
bash scripts/start_leap_nav2.sh --map ~/physical-ai-lab/maps/leap_lab_v1.yaml
bash scripts/start_leap_nav2.sh "maps/有空格的地图.yaml"
```

- **`scripts/start_leap_mapping.sh`**：由 `scripts/start_leap_stack.sh` 经 `git mv` 更名。默认会话 `leap`，三窗口 `agent`、`bringup`、`mapping`；第三条命令仍是 `ros2 launch chuyun_navigation2 slam_toolbox_mapping.launch.py`。保留 `--dev`、`--baud`、`--session`、`--replace`、`--print`、`--help` 及 `LEAP_PORT`、`LEAP_BAUD`、`LEAP_STACK_SESSION`、`LEAP_ROS_SETUP`、`MICROROS_WS`、`LEAP_ROS_WS` 等覆盖。环境变量名中的 `STACK` 是兼容接口，不表示还在使用旧文件名。
- **`scripts/start_leap_nav2.sh`**：默认会话 `leap`，三窗口 `agent`、`bringup`、`nav2`；第三条命令是 `ros2 launch chuyun_navigation2 navigation2.launch.py map:=<地图 YAML>`。默认地图 `~/physical-ai-lab/maps/leap_lab_v1.yaml`，可用唯一位置参数、`--map <路径>`、`--map=<路径>` 或 `LEAP_MAP_YAML` 覆盖。地图参数作为单个 tmux 命令参数下发，相对路径会 `realpath` 规范化，带空格的路径不会被拆词，打印给手动终端时会用 shell 转义。重复/冲突/空地图、未知选项和非法会话名会被拒绝。`--print` 只打印手动命令，不检查文件存在也不启动；同样支持 `--dev`、`--baud`、`--session`、`--replace`、`--print`、`--help`。
- **同名会话策略**：两脚本发现同名 tmux 会话时，默认结束该会话并重建；`--no-replace` 改为拒绝覆盖并保留旧会话，`--replace` 保留为显式兼容选项，两者同时出现时以后者为准。所有工具、环境、包、串口（以及 Nav2 的地图存在、可读）检查在**结束或创建任何会话之前**完成，预检失败不会误杀旧会话。只处理指定的同名 tmux 会话，不扫描或停止其他会话/终端里的节点，不保证小车已停；默认自动替换不等于安全清场。

tmux 第三窗只负责启动/预热，脚本不等 Agent 建连、bringup、slam_toolbox 或 Nav2 健康就绪，不发零速度，不启动 RViz2，也不验证地图重载或导航结果。启动后先 `tmux attach -t leap` 查三窗日志；确认单套栈并 `bash scripts/move.sh stop`，再另开终端用 `bash scripts/start_rviz2.sh -d ~/physical-ai-lab/config/leap_slam.rviz`，按每日 runbook 在清场、低速和可立即物理断电的条件下发目标。回退可看 `--print` 输出的手动命令；软件操作或关闭 WSL 都不能替代急停。

## 2. 验证与边界

- WSL 中给两脚本设置可执行权限；`bash -n` 语法检查、mapping/Nav2 的 `--help` 与 `--print` 均通过，打印的默认 Nav2 命令把地图展开为用户主目录下的 `physical-ai-lab/maps/leap_lab_v1.yaml`。仓库索引保留 mapping 脚本 `100755`；本次新增的 `start_leap_nav2.sh` 提交时也应设为 `100755`。
- **14 组隔离行为回归全部通过**：在临时目录启动独立 tmux socket，使用 mock `ros2` 和 `fuser`、临时 setup 脚本，不接真实 ROS、不碰真实串口或用户真实 tmux 会话。覆盖语法/帮助/旧脚本不再存在、Nav2 参数解析和默认/环境变量/位置路径覆盖、带空格相对路径、非法参数、三窗口名与下发命令、默认替换、`--no-replace` 保护、预检失败不杀旧会话、清理本次未完成创建等。mock 日志按整行写入，避免并发交错造成假阴性；这只证明脚本编排与隔离交互，**不证明真实 ROS 包、串口、EKF/SLAM/Nav2 健康**。
- **没有**用封装运行真实三进程、启动真实 Nav2、加载真实地图或驱动小车。`start_leap_nav2.sh` 的封装、地图存在性和真正 Nav2 导航验收是三件不同的事；M1.7 仍待实车验证，既有自动驾驶/导航安全边界不变。
- 随脚本同步了入口教程、状态、路线图历史注记、每日 runbook、环境与重建手册、故障排查及旧 SLAM 建图记录中的脚本名称和当前默认行为；旧记录保留当时手动建图的证据，不回写为封装已验证。

## 结论与下一步

- 本次交付：更名后的 `scripts/start_leap_mapping.sh`、新增的 `scripts/start_leap_nav2.sh`、隔离回归和文档一致性修订；不把脚本可用写成导航通过。
- 下一步：在清场、可急停条件下先 `tmux attach` 逐窗确认真实栈，再加载已保存地图做定位/P3 低速导航；保留 M1.6 重载与地图质量量化、M1.8 独立安全验收。

## 需要同步更新

- [x] [教程入口](<../../README.md>)、[当前状态](<../../STATUS.md>)、[路线图](<../../ROADMAP.md>)
- [x] [每日 runbook](<../runbooks/leap-ros2-daily.md>)、[故障排查](<../runbooks/leap-ros2-troubleshooting.md>)
- [x] [环境与重建记录](<../setup/environment.md>)、[新电脑重建手册](<../setup/rebuild-wsl2-ros2-jazzy.md>)
- [x] [实验记录索引](README.md)
