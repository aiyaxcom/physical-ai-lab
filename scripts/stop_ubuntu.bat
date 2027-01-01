@echo off
chcp 65001 >nul
setlocal EnableExtensions EnableDelayedExpansion
rem 让 wsl.exe 的提示按 UTF-8 输出，与上面的代码页一致，避免重定向时出现乱码。
set "WSL_UTF8=1"

rem 关闭 WSL 中指定的 Ubuntu 发行版，终止其中所有会话和进程。
rem 用法: stop_ubuntu.bat [发行版名称] [-y^|--yes]
rem 不传发行版名称时使用 Ubuntu-24.04；也可用环境变量 UBUNTU_WSL_DISTRO 指定。

set "DEFAULT_DISTRO=Ubuntu-24.04"
set "DISTRO=%UBUNTU_WSL_DISTRO%"
if not defined DISTRO set "DISTRO=%DEFAULT_DISTRO%"
set "ASSUME_YES=0"
set "DISTRO_ARG="

:parse_args
if "%~1"=="" goto :args_done
if /i "%~1"=="-h" goto :usage
if /i "%~1"=="--help" goto :usage
if /i "%~1"=="help" goto :usage
if /i "%~1"=="-y" (
  set "ASSUME_YES=1"
  shift
  goto :parse_args
)
if /i "%~1"=="--yes" (
  set "ASSUME_YES=1"
  shift
  goto :parse_args
)
if defined DISTRO_ARG goto :bad_args
set "DISTRO_ARG=%~1"
shift
goto :parse_args

:args_done
if defined DISTRO_ARG set "DISTRO=%DISTRO_ARG%"

rem 先校验发行版名称：只允许字母、数字、点、下划线和连字符，且以字母或数字开头。
rem 用延迟展开做逐字符检查，并在后续命令行里只用 !DISTRO!，避免特殊字符被 cmd 当成命令分隔符。
if not defined DISTRO goto :invalid_distro
rem 开头留一个哨兵字符 #，这样检查变量在整个循环里都不会变成空值。
set "DISTRO_CHECK=#!DISTRO!"
set "DISTRO_FIRST_CHECK=#!DISTRO:~0,1!"
for %%C in (a b c d e f g h i j k l m n o p q r s t u v w x y z A B C D E F G H I J K L M N O P Q R S T U V W X Y Z 0 1 2 3 4 5 6 7 8 9) do (
  set "DISTRO_CHECK=!DISTRO_CHECK:%%C=!"
  set "DISTRO_FIRST_CHECK=!DISTRO_FIRST_CHECK:%%C=!"
)
for %%C in (. _ -) do set "DISTRO_CHECK=!DISTRO_CHECK:%%C=!"
if not "!DISTRO_CHECK!"=="#" goto :invalid_distro
if not "!DISTRO_FIRST_CHECK!"=="#" goto :invalid_distro
set "DISTRO_CHECK="
set "DISTRO_FIRST_CHECK="

where wsl.exe >nul 2>&1
if errorlevel 1 (
  echo [错误] 找不到 wsl 命令，请确认已安装并启用 WSL。
  goto :fail
)

echo === 关闭 Ubuntu（WSL） ===
echo 发行版: !DISTRO!
echo.

rem 默认要求确认，避免误双击直接终止正在运行的 ROS、建图或未保存的工作。
if "!ASSUME_YES!"=="0" (
  echo [警告] 将终止 !DISTRO! 中所有正在运行的终端、节点和进程。
  echo        未保存的工作会丢失；本脚本不会保存地图、停止节点或发送零速度。
  set /p "CONFIRM=确认关闭? 输入 y 后回车继续，其他输入取消: "
  if /i not "!CONFIRM!"=="y" goto :cancelled
  echo.
)

echo [1/2] 正在终止 WSL 发行版 !DISTRO! ...
rem 注意: 这个版本的 wsl.exe 不接受发行版名称两侧的引号，名称已在上面校验为安全字符。
wsl.exe --terminate !DISTRO! <nul
set "WSL_EXIT=!ERRORLEVEL!"

if not "!WSL_EXIT!"=="0" (
  echo.
  echo [错误] 无法关闭 !DISTRO!，wsl.exe 退出码: !WSL_EXIT!。
  echo        请确认发行版名称正确且 WSL 可用，用 "wsl -l -v" 查看已安装的发行版。
  echo        如果上面的报错指向 WSL 本身，请先按故障排查文档处理。
  goto :fail
)

echo [2/2] 命令已完成；!DISTRO! 的终端和进程应已结束。
echo 需要再次进入 Ubuntu 时运行 scripts\start_ubuntu.bat。
echo.
endlocal & exit /b 0

:invalid_distro
echo [错误] 发行版名称无效: !DISTRO!
echo        只支持字母、数字、点、下划线和连字符，且以字母或数字开头，例如 Ubuntu-24.04。
echo        请用 "wsl -l -v" 查看已安装的发行版名称。
goto :fail

:bad_args
echo [错误] 参数过多。最多接受一个发行版名称和一个 -y/--yes 选项。
echo 运行 "scripts\stop_ubuntu.bat --help" 查看用法。
goto :fail

:cancelled
echo 已取消，未关闭任何 WSL 发行版。
endlocal & exit /b 0

:fail
echo.
echo 未关闭 Ubuntu。请根据上面的提示处理后重新运行。
if "!ASSUME_YES!"=="0" pause
endlocal & exit /b 1

:usage
echo 用法: stop_ubuntu.bat [发行版名称] [-y^|--yes]
echo.
echo 关闭 WSL 中指定的 Ubuntu 发行版，终止其中所有终端、节点和进程。
echo 默认发行版为 Ubuntu-24.04；只影响指定发行版，不会执行 wsl --shutdown。
echo.
echo 参数:
echo   发行版名称    要关闭的 WSL 发行版，省略时使用 Ubuntu-24.04
echo                 只能包含字母、数字、点、下划线和连字符，不能有空格
echo                 且以字母或数字开头
echo.
echo 选项:
echo   -y, --yes     跳过确认提示，直接关闭（适合确认过的自动化操作）
echo   -h, --help    显示本帮助
echo.
echo 环境变量:
echo   UBUNTU_WSL_DISTRO   默认发行版名称，传入的发行版名称会覆盖它
echo.
echo 示例:
echo   stop_ubuntu.bat
echo   stop_ubuntu.bat Ubuntu-22.04
echo   stop_ubuntu.bat --yes
echo   stop_ubuntu.bat Ubuntu-22.04 -y
echo   stop_ubuntu.bat --help
echo.
echo 警告: 这是强制终止，不会等待程序保存。请先保存地图和配置，正常停止遥测/运动；
echo       有未保存的工作时先在 Ubuntu 终端中保存或退出。脚本不发送零速度，
echo       关闭前请确认小车已停稳或已断电。
echo.
exit /b 0
