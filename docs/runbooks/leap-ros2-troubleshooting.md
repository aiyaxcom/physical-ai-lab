# LEAP ROS 2 小车：故障排查

> 原则：**先分层，再下结论。** ESP32 负责实时反射，上位机负责 ROS 2 决策。不要因为上层 Topic 没数据就重装整套环境。
>
> 相关文档：[每日 runbook](leap-ros2-daily.md) · [环境记录](<../setup/environment.md>) · [项目状态](<../../STATUS.md>)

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

先解决连接层，不要在这时改 ROS 2 导航参数。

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
- 已改用北外镜像完成 `rosdep update`。
- `rosdepc` 也是可考虑的替代方案。

### 9. Ubuntu 24.04 安装不到 `ros-jazzy-micro-ros-agent`

**已确认情况**：当时 Ubuntu 24.04 的官方源中没有可直接安装的 `ros-jazzy-micro-ros-agent` 包。

**解决方式**：通过源码编译 `micro_ros_setup`，Agent 已在 `~/microros_ws` 编译成功。启动方式见[每日 runbook](leap-ros2-daily.md)。完整的源码编译步骤尚未归档到本仓库。

### 10. ROS 工作空间编译失败

**约束**：不要在 `/mnt/c` 下编译 ROS 工作空间。Windows 文件系统会带来权限、大小写、性能和符号链接等问题。

在 Linux 主目录操作，例如：

```bash
cd ~/microros_ws
```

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
