@echo off
chcp 65001 >nul
setlocal EnableExtensions EnableDelayedExpansion
rem 让 wsl.exe 的提示按 UTF-8 输出，与上面的代码页一致，避免重定向时出现乱码。
set "WSL_UTF8=1"

rem 启动 WSL 中的 Ubuntu 交互终端。
rem 用法: start_ubuntu.bat [发行版名称]
rem 不传发行版名称时使用 Ubuntu-24.04；也可用环境变量 UBUNTU_WSL_DISTRO 指定。

set "DEFAULT_DISTRO=Ubuntu-24.04"
set "DISTRO=%UBUNTU_WSL_DISTRO%"
if not defined DISTRO set "DISTRO=%DEFAULT_DISTRO%"

if /i "%~1"=="-h" goto :usage
if /i "%~1"=="--help" goto :usage
if /i "%~1"=="help" goto :usage
if not "%~2"=="" goto :bad_args
if not "%~1"=="" set "DISTRO=%~1"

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

rem Ubuntu 启动后直接停在仓库根目录，便于接着运行 bash scripts/start_agent.sh。
for %%I in ("%~dp0..") do set "REPO_ROOT=%%~fI"

where wsl.exe >nul 2>&1
if errorlevel 1 (
  echo [错误] 找不到 wsl 命令，请确认已安装并启用 WSL。
  goto :fail
)

echo === 启动 Ubuntu（WSL） ===
echo 发行版: !DISTRO!
echo 仓库目录: %REPO_ROOT%
echo.

echo [1/2] 检查 WSL 发行版并定位到仓库根目录...
rem 注意: 这个版本的 wsl.exe 不接受发行版名称两侧的引号，名称已在上面校验为安全字符。
rem 探测时把标准输入接到 nul，避免占用调用方通过管道或重定向传给交互终端的内容。
wsl.exe -d !DISTRO! --cd "%REPO_ROOT%" --exec true <nul
if not "%ERRORLEVEL%"=="0" (
  echo.
  echo [错误] 无法在该 WSL 发行版中启动并进入仓库根目录。
  echo        请确认发行版名称正确且 WSL 可用，用 "wsl -l -v" 查看已安装的发行版。
  echo        如果上面的报错指向 WSL 本身，请先按故障排查文档处理。
  goto :fail
)

echo [2/2] 正在打开 !DISTRO! 交互终端，输入 exit 或按 Ctrl+D 结束。
echo.
echo 下一步: 在新的 Windows 终端里运行 scripts\attach_leap_usb.bat 映射小车 USB，
echo 然后在本终端里运行 bash scripts/start_agent.sh。
echo.

rem 前台运行交互终端；此窗口会一直保留到 Ubuntu 会话结束。
wsl.exe -d !DISTRO! --cd "%REPO_ROOT%"
set "WSL_EXIT=%ERRORLEVEL%"

echo.
if "%WSL_EXIT%"=="0" (
  echo Ubuntu 会话已结束。
) else (
  echo Ubuntu 会话已结束，退出码: %WSL_EXIT%
)
endlocal & exit /b %WSL_EXIT%

:invalid_distro
echo [错误] 发行版名称无效: !DISTRO!
echo        只支持字母、数字、点、下划线和连字符，且以字母或数字开头，例如 Ubuntu-24.04。
echo        请用 "wsl -l -v" 查看已安装的发行版名称。
goto :fail

:bad_args
echo [错误] 参数过多。最多接受一个发行版名称。
echo 运行 "scripts\start_ubuntu.bat --help" 查看用法。
goto :fail

:fail
echo.
echo 未启动 Ubuntu。请根据上面的提示处理后重新运行。
pause
exit /b 1

:usage
echo 用法: start_ubuntu.bat [发行版名称]
echo.
echo 在 Windows 中启动 WSL 的 Ubuntu 交互终端，默认发行版为 Ubuntu-24.04。
echo 终端会直接进入仓库根目录；退出 Ubuntu 用 exit 或 Ctrl+D。
echo.
echo 参数:
echo   发行版名称   要启动的 WSL 发行版，省略时使用 Ubuntu-24.04
echo                只能包含字母、数字、点、下划线和连字符，不能有空格
echo                且以字母或数字开头
echo.
echo 选项:
echo   -h, --help   显示本帮助
echo.
echo 环境变量:
echo   UBUNTU_WSL_DISTRO   默认发行版名称，传入的发行版名称会覆盖它
echo.
echo 示例:
echo   start_ubuntu.bat
echo   start_ubuntu.bat Ubuntu-22.04
echo   start_ubuntu.bat --help
echo.
echo 说明: 本脚本只启动 Ubuntu 并停在仓库根目录，不会映射 USB、启动 Agent 或发送速度命令。
echo.
exit /b 0
