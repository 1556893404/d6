@echo off
chcp 65001 >nul
setlocal EnableExtensions
title 打卡闯关 · 停止服务
cd /d "%~dp0"

echo 正在停止服务...

rem ---- 结束占用 8080 / 5173 的进程（API 与前端）----
for %%P in (8080 5173) do (
  for /f "tokens=5" %%A in ('netstat -ano ^| findstr /r /c:":%%P .*LISTENING"') do (
    if not defined KILLED_%%A (
      set "KILLED_%%A=1"
      echo   结束端口 %%P 上的进程 PID %%A
      taskkill /PID %%A /F >nul 2>nul
    )
  )
)

rem ---- 只结束项目内 runtime 目录下的 mysqld，避免误杀本机其他数据库 ----
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "Get-CimInstance Win32_Process -Filter \"Name='mysqld.exe'\" | Where-Object { $_.ExecutablePath -like '*runtime\mariadb*' } | ForEach-Object { Write-Host ('  结束数据库进程 PID ' + $_.ProcessId); Stop-Process -Id $_.ProcessId -Force }"

echo.
echo 已停止。数据库数据仍保留在 runtime\mariadb-data。
pause
