@echo off
chcp 65001 >nul
setlocal EnableExtensions EnableDelayedExpansion
title 打卡闯关 · 启动器
cd /d "%~dp0"

set "ROOT=%~dp0"
set "MARIA_DIR=%ROOT%runtime\mariadb"
set "MARIA_DATA=%ROOT%runtime\mariadb-data"
set "DB_PORT=3306"
set "API_PORT=8080"
set "WEB_PORT=5173"

echo ============================================================
echo    打卡闯关 · 一键启动
echo    项目目录: %ROOT%
echo ============================================================
echo.

call :check_node
if errorlevel 1 goto :failed

call :prepare_env
if errorlevel 1 goto :failed

call :ensure_db
if errorlevel 1 goto :failed

call :ensure_deps
if errorlevel 1 goto :failed

call :init_schema
if errorlevel 1 goto :failed

call :start_services
goto :done

rem ============================================================
rem 1. 检查 Node.js
rem ============================================================
:check_node
where node >nul 2>nul
if errorlevel 1 (
  echo [x] 没有检测到 Node.js
  echo     请先安装 Node.js 18 或更高版本: https://nodejs.org/zh-cn
  exit /b 1
)
for /f "delims=" %%v in ('node -v 2^>nul') do set "NODEVER=%%v"
echo [1/5] Node.js !NODEVER!
exit /b 0

rem ============================================================
rem 2. 准备 server\.env
rem ============================================================
:prepare_env
if exist "server\.env" (
  echo [2/5] 已存在 server\.env，沿用现有配置
  exit /b 0
)
echo [2/5] 未找到 server\.env，按默认配置生成
copy /y "server\.env.example" "server\.env" >nul
node -e "const fs=require('fs');const p='server/.env';let s=fs.readFileSync(p,'utf8');s=s.replace(/^REDIS_URL=.*$/m,'REDIS_URL=memory');fs.writeFileSync(p,s,'utf8')"
if errorlevel 1 (
  echo [x] 生成 server\.env 失败
  exit /b 1
)
echo       默认: 数据库 root/root123，Redis 使用进程内模式
exit /b 0

rem ============================================================
rem 3. 数据库
rem ============================================================
:ensure_db
netstat -ano | findstr /r /c:":%DB_PORT% .*LISTENING" >nul
if not errorlevel 1 (
  echo [3/5] 已有数据库在 %DB_PORT% 端口运行，直接使用
  exit /b 0
)

if exist "%MARIA_DIR%\bin\mysqld.exe" goto :local_db

echo [!] 3306 端口没有数据库在运行
echo     如果本机已安装 MySQL / MariaDB，请先启动它再重试本脚本。
choice /c YN /m "     是否自动下载便携版 MariaDB（约 90MB，仅首次）"
if errorlevel 2 exit /b 1
call :download_db
if errorlevel 1 exit /b 1

:local_db
echo [3/5] 使用项目内便携数据库 runtime\mariadb
if not exist "%MARIA_DATA%\mysql" (
  echo       首次运行，正在初始化数据目录（约 10 秒）...
  node "scripts\db-init.mjs" "%MARIA_DIR%" "%MARIA_DATA%"
  if errorlevel 1 (
    echo [x] 数据库初始化失败
    exit /b 1
  )
)
start "MariaDB" /min "%MARIA_DIR%\bin\mysqld.exe" --no-defaults --basedir="%MARIA_DIR%" --datadir="%MARIA_DATA%" --port=%DB_PORT% --bind-address=127.0.0.1 --character-set-server=utf8mb4 --collation-server=utf8mb4_general_ci
call :wait_port %DB_PORT% 40
if errorlevel 1 (
  echo [x] 数据库启动超时，请检查 runtime\mariadb-data 下的 .err 日志
  exit /b 1
)
echo       数据库已就绪: 127.0.0.1:%DB_PORT%
exit /b 0

rem ============================================================
rem 3.1 下载便携版 MariaDB
rem ============================================================
:download_db
if not exist "%ROOT%runtime" mkdir "%ROOT%runtime"
set "ZIP=%ROOT%runtime\mariadb.zip"
set "URL=https://mirrors.tuna.tsinghua.edu.cn/mariadb/mariadb-10.11.20/winx64-packages/mariadb-10.11.20-winx64.zip"
echo       正在下载（清华 TUNA 镜像）...
curl -L --retry 2 -o "%ZIP%" "%URL%"
if errorlevel 1 (
  echo [x] 下载失败，可手动下载后解压到 runtime\mariadb
  echo     %URL%
  exit /b 1
)
echo       正在解压...
tar -xf "%ZIP%" -C "%ROOT%runtime"
if errorlevel 1 (
  echo [x] 解压失败
  exit /b 1
)
if exist "%MARIA_DIR%" rmdir /s /q "%MARIA_DIR%"
move "%ROOT%runtime\mariadb-10.11.20-winx64" "%MARIA_DIR%" >nul
del "%ZIP%" >nul 2>nul
exit /b 0

rem ============================================================
rem 4. 安装依赖
rem ============================================================
:ensure_deps
if not exist "server\node_modules" (
  echo [4/5] 安装服务端依赖...
  pushd server
  call npm install --no-audit --no-fund
  popd
  if not exist "server\node_modules" (
    echo [x] 服务端依赖安装失败
    exit /b 1
  )
)
if not exist "web\node_modules" (
  echo [4/5] 安装前端依赖...
  pushd web
  call npm install --no-audit --no-fund
  popd
  if not exist "web\node_modules" (
    echo [x] 前端依赖安装失败
    exit /b 1
  )
)
echo [4/5] 依赖已就绪
exit /b 0

rem ============================================================
rem 5. 建表 / 演示数据
rem ============================================================
:init_schema
echo [5/5] 初始化数据库表结构
pushd server
call npm run migrate
set "MIG_ERR=%errorlevel%"
popd
if not "%MIG_ERR%"=="0" (
  echo [x] 建表失败，请检查 server\.env 里的数据库账号密码
  exit /b 1
)
exit /b 0

rem ============================================================
rem 启动 API 与前端
rem ============================================================
:start_services
netstat -ano | findstr /r /c:":%API_PORT% .*LISTENING" >nul
if not errorlevel 1 (
  echo       接口已在 %API_PORT% 运行，跳过启动
) else (
  start "打卡闯关 API" /d "%ROOT%server" cmd /k npm run dev
)
netstat -ano | findstr /r /c:":%WEB_PORT% .*LISTENING" >nul
if not errorlevel 1 (
  echo       前端已在 %WEB_PORT% 运行，跳过启动
) else (
  start "打卡闯关 前端" /d "%ROOT%web" cmd /k npm run dev
)
call :wait_port %WEB_PORT% 60
if errorlevel 1 (
  echo [!] 前端未能就绪，请查看「打卡闯关 前端」窗口的报错
  exit /b 0
)
start "" "http://localhost:%WEB_PORT%/"
exit /b 0

rem ============================================================
rem 等待端口就绪: %1=端口 %2=最多等几秒
rem ============================================================
:wait_port
set "WPORT=%~1"
set /a WTRIES=%~2
:wait_loop
netstat -ano | findstr /r /c:":%WPORT% .*LISTENING" >nul
if not errorlevel 1 exit /b 0
set /a WTRIES-=1
if %WTRIES% leq 0 exit /b 1
ping -n 2 127.0.0.1 >nul
goto :wait_loop

:done
echo.
echo ============================================================
echo   启动完成
echo ------------------------------------------------------------
echo   前端页面   http://localhost:%WEB_PORT%/
echo   接口健康   http://localhost:%API_PORT%/api/health
echo.
echo   主账号  master / 123456     邀请码 DEMO66
echo   从账号  slave  / 123456
echo.
echo   停止服务请运行 stop.bat
echo ============================================================
pause
exit /b 0

:failed
echo.
echo 启动中止，请按上面的提示处理后重试。
pause
exit /b 1
