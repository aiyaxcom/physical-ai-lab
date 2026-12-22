@echo off
chcp 65001 >nul
setlocal EnableExtensions EnableDelayedExpansion

rem LEAP 小车 USB -> WSL 一键映射。
rem 用法: attach_leap_usb.bat [BUSID]
rem 不传 BUSID 时自动识别当前已连接的 CH340 / CP210x / USB Serial 设备。

set "ACTION=auto"
set "TARGET_BUSID="
set "TARGET_DESC="
set "TARGET_STATE="
set "CANDIDATE_COUNT=0"
set "CANDIDATE_BUSID="
set "CANDIDATE_DESC="
set "CANDIDATE_STATE="
set "PERSISTED_HINT=0"
set "EXPLICIT_FOUND=0"
set "MATCH_TEXT="
set "REST="

if /i "%~1"=="-h" goto :usage
if /i "%~1"=="--help" goto :usage
if /i "%~1"=="help" goto :usage
if not "%~2"=="" goto :bad_args

if not "%~1"=="" (
  set "ARG_BUSID=%~1"
  echo(!ARG_BUSID!| findstr /r /c:"^[0-9][0-9]*-[0-9][0-9]*$" >nul
  if errorlevel 1 (
    echo [错误] BUSID 格式无效: !ARG_BUSID!
    echo        请使用 usbipd list 中 Connected 段的第一列，例如 1-6。
    echo        注意: Persisted 段的 GUID 不是 BUSID。
    goto :fail
  )
  set "ACTION=explicit"
  set "TARGET_BUSID=!ARG_BUSID!"
)

set "USBIPD="
for /f "delims=" %%P in ('where usbipd 2^>nul') do if not defined USBIPD set "USBIPD=%%P"
if not defined USBIPD (
  echo [错误] 找不到 usbipd 命令，请确认已安装 usbipd-win 并加入 PATH。
  goto :fail
)

echo [1/4] 查找 LEAP 小车 USB 设备...
for /f "usebackq tokens=1,2,*" %%A in (`"!USBIPD!" list 2^>nul`) do (
  set "ROW_BUSID=%%A"
  set "ROW_VIDPID=%%B"
  set "ROW_REST=%%C"
  set "ROW_IS_PERSISTED=0"
  if /i "!ROW_BUSID!"=="GUID" set "ROW_IS_PERSISTED=1"
  echo(!ROW_BUSID!| findstr /r /c:"^[0-9A-Fa-f][0-9A-Fa-f]*-[0-9A-Fa-f][0-9A-Fa-f]*-[0-9A-Fa-f][0-9A-Fa-f]*-[0-9A-Fa-f][0-9A-Fa-f]*-[0-9A-Fa-f][0-9A-Fa-f]*$" >nul
  if not errorlevel 1 set "ROW_IS_PERSISTED=1"

  if "!ROW_IS_PERSISTED!"=="0" (
    echo(!ROW_BUSID!| findstr /r /c:"^[0-9][0-9]*-[0-9][0-9]*$" >nul
    if not errorlevel 1 (
      echo(!ROW_VIDPID!| findstr /r /c:"^[0-9A-Fa-f][0-9A-Fa-f]*:[0-9A-Fa-f][0-9A-Fa-f]*$" >nul
      if not errorlevel 1 (
        if "!ACTION!"=="explicit" (
          if /i "!ROW_BUSID!"=="!TARGET_BUSID!" (
            set "EXPLICIT_FOUND=1"
            set "CANDIDATE_BUSID=!ROW_BUSID!"
            set "CANDIDATE_DESC=!ROW_REST!"
            set "REST=!ROW_REST!"
            call :state_from_rest
            set "CANDIDATE_STATE=!STATE!"
          )
        ) else (
          set "MATCH_TEXT=!ROW_REST! !ROW_VIDPID!"
          call :is_leap_candidate
          if not errorlevel 1 (
            set /a CANDIDATE_COUNT+=1
            echo   候选: !ROW_BUSID!  !ROW_REST!
            if "!CANDIDATE_COUNT!"=="1" (
              set "CANDIDATE_BUSID=!ROW_BUSID!"
              set "CANDIDATE_DESC=!ROW_REST!"
              set "REST=!ROW_REST!"
              call :state_from_rest
              set "CANDIDATE_STATE=!STATE!"
            )
          )
        )
      )
    )
  ) else if "!ACTION!"=="auto" (
    echo(!ROW_VIDPID! !ROW_REST!| findstr /i /c:"CH340" /c:"CP210" /c:"USB-SERIAL" /c:"USB Serial" /c:"1a86:" /c:"10c4:" >nul
    if not errorlevel 1 set "PERSISTED_HINT=1"
  )
)

if "!ACTION!"=="explicit" (
  if "!EXPLICIT_FOUND!"=="0" (
    echo [错误] 在 usbipd list 中没有找到 BUSID !TARGET_BUSID!。
    echo        请确认设备已连接，且该 BUSID 来自 Connected 段。
    goto :fail
  )
  set "TARGET_DESC=!CANDIDATE_DESC!"
  set "TARGET_STATE=!CANDIDATE_STATE!"
) else (
  if "!CANDIDATE_COUNT!"=="0" (
    echo [错误] 没有自动识别到 LEAP 小车串口设备。
    if "!PERSISTED_HINT!"=="1" (
      echo        设备可能曾经绑定过，但当前没有连接，或 Windows 没有识别到。
      echo        请检查小车电源和 USB 数据线；连接后再运行本脚本。
    ) else (
      echo        请确认小车已上电并使用能传数据的 USB 线。
      echo        然后用 usbipd list 查看设备；必要时可手动传入 BUSID。
    )
    echo        如果已经连接但仍识别不到，可运行: attach_leap_usb.bat BUSID
    goto :fail
  )
  if !CANDIDATE_COUNT! GTR 1 (
    echo [错误] 找到多个可能的串口设备，请指定一个 BUSID 重新运行。
    echo        例如: attach_leap_usb.bat 1-6
    goto :fail
  )
  set "TARGET_BUSID=!CANDIDATE_BUSID!"
  set "TARGET_DESC=!CANDIDATE_DESC!"
  set "TARGET_STATE=!CANDIDATE_STATE!"
)

echo 目标设备: !TARGET_BUSID!  !TARGET_DESC!
echo 当前状态: !TARGET_STATE!

if /i "!TARGET_STATE!"=="Attached" (
  echo [信息] 设备已经是 Attached 状态，无需重复转发。
  goto :show_next
)

echo [2/4] 准备设备...
if /i "!TARGET_STATE!"=="Not shared" (
  echo 设备尚未共享，正在执行 usbipd bind。
  call :bind_device
  if errorlevel 1 (
    echo [错误] 绑定设备失败。
    echo        请检查 UAC 是否已确认，或右键以管理员身份运行本脚本重试。
    goto :fail
  )
  call :refresh_target
  echo 绑定后状态: !TARGET_STATE!
  if /i "!TARGET_STATE!"=="Attached" goto :show_next
  if /i not "!TARGET_STATE!"=="Shared" (
    echo [错误] 绑定后设备状态不是 Shared，无法转发。
    echo        请用 usbipd list 查看设备状态。
    goto :fail
  )
) else if /i "!TARGET_STATE!"=="Shared" (
  echo 设备已共享，跳过 bind。
) else (
  echo [错误] 无法识别的设备状态: !TARGET_STATE!
  echo        请用 usbipd list 查看并手动处理。
  goto :fail
)

echo [3/4] 唤醒默认 WSL 并转发设备...
wsl.exe --exec true >nul 2>&1
if errorlevel 1 (
  echo [错误] 无法唤醒 WSL。请确认 WSL 已安装且默认发行版可以启动。
  goto :fail
)

call "!USBIPD!" attach --wsl --busid !TARGET_BUSID!
if errorlevel 1 (
  echo [错误] usbipd attach 失败。
  echo        请确认 WSL 正在运行，然后用 usbipd list 查看设备状态。
  goto :fail
)

echo [4/4] 确认设备状态...
call :refresh_target
if /i not "!TARGET_STATE!"=="Attached" (
  ping -n 2 127.0.0.1 >nul
  call :refresh_target
)
echo 转发后状态: !TARGET_STATE!
if /i not "!TARGET_STATE!"=="Attached" (
  echo [警告] usbipd attach 返回成功，但 usbipd list 没有立即显示 Attached。
  echo        请在 WSL 中执行 ls -l /dev/ttyUSB* 确认。
  echo        如果找不到串口，重新运行本脚本。
) else (
  echo 已确认: 设备已转发到默认 WSL。
)
goto :show_next

rem ---------- 子程序 ----------

:is_leap_candidate
echo(!MATCH_TEXT!| findstr /i /c:"CH340" /c:"CP210" /c:"USB-SERIAL" /c:"USB Serial" /c:"1a86:" /c:"10c4:" >nul
exit /b !errorlevel!

:state_from_rest
set "STATE=未知"
echo(!REST!| findstr /i /c:"Not shared" >nul
if not errorlevel 1 (
  set "STATE=Not shared"
  exit /b 0
)
echo(!REST!| findstr /i /c:"Attached" >nul
if not errorlevel 1 (
  set "STATE=Attached"
  exit /b 0
)
echo(!REST!| findstr /i /c:"Shared" >nul
if not errorlevel 1 (
  set "STATE=Shared"
  exit /b 0
)
exit /b 0

:refresh_target
set "TARGET_FOUND=0"
for /f "usebackq tokens=1,2,*" %%A in (`"!USBIPD!" list 2^>nul`) do (
  if /i "%%A"=="!TARGET_BUSID!" (
    set "TARGET_FOUND=1"
    set "TARGET_DESC=%%C"
    set "REST=%%C"
    call :state_from_rest
    set "TARGET_STATE=!STATE!"
  )
)
if "!TARGET_FOUND!"=="0" set "TARGET_STATE=未找到"
exit /b 0

:bind_device
call net session >nul 2>&1
if not errorlevel 1 (
  call "!USBIPD!" bind --busid !TARGET_BUSID!
  exit /b !errorlevel!
)
echo.
echo 绑定操作需要管理员权限，正在弹出 UAC 确认窗口...
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "try { $p = Start-Process -FilePath '!USBIPD!' -ArgumentList @('bind','--busid','!TARGET_BUSID!') -Verb RunAs -Wait -PassThru; exit $p.ExitCode } catch { Write-Host $_.Exception.Message; exit 1 }"
exit /b !errorlevel!

rem ---------- 结束流程 ----------

:show_next
echo.
echo 说明: 本脚本只完成 USB 映射，不会启动 Agent，也不会发送速度命令。
echo.
echo 下一步，在 WSL 中进入本仓库目录：
echo   bash scripts/start_agent.sh
echo.
echo 另开一个 WSL 终端查看状态和电池：
echo   bash scripts/check_leap_status.sh
echo.
echo 如需确认串口设备：
echo   ls -l /dev/ttyUSB*
echo.
echo 提示: 启动 Agent 后，先在另一个已加载 ROS 2 环境的终端里发零速度，再测试小车。
echo.
pause
exit /b 0

:fail
echo.
echo 未完成。请根据上面的提示处理后重新运行。
pause
exit /b 1

:bad_args
echo [错误] 参数过多。最多接受一个 BUSID。
echo 运行 attach_leap_usb.bat --help 查看用法。
goto :fail

:usage
echo 用法: attach_leap_usb.bat [BUSID]
echo.
echo 不传 BUSID 时，自动寻找当前已连接的 CH340 / CP210x / USB Serial 设备。
echo 传入 BUSID 时，使用 usbipd list 中 Connected 段第一列的 BUSID，例如 1-6。
echo.
echo 脚本会:
echo   1. 检查设备状态；
echo   2. 需要时执行 usbipd bind，非管理员会弹出 UAC 授权；
echo   3. 唤醒默认 WSL 发行版并执行 usbipd attach --wsl；
echo   4. 检查是否变为 Attached，并提示下一步。
echo.
echo 示例:
echo   attach_leap_usb.bat
echo   attach_leap_usb.bat 1-6
echo   attach_leap_usb.bat --help
echo.
pause
exit /b 0
