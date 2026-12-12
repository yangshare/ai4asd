@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul
title ai4asd - MuMu dev launcher

rem Run from the project root even when double-clicked.
cd /d "%~dp0"

rem ------------------------------------------------------------------
rem Toolchain paths (see README). Edit these if your folders differ.
rem ------------------------------------------------------------------
set "FLUTTER_HOME=E:\flutter"
set "JAVA_HOME=E:\jdk17"
set "ANDROID_HOME=E:\android-sdk"
set "PATH=%FLUTTER_HOME%\bin;%JAVA_HOME%\bin;%ANDROID_HOME%\platform-tools;%PATH%"

where flutter >nul 2>&1
if errorlevel 1 (
    echo [ERROR] flutter was not found.
    echo         Edit FLUTTER_HOME at the top of this file.
    pause
    exit /b 1
)

set "LOCK_FILE=%TEMP%\ai4asd_mumu.lock"

rem ------------------------------------------------------------------
rem Refuse to start a second flutter run for the same project window.
rem ------------------------------------------------------------------
if not exist "%LOCK_FILE%" goto :lock_ok

set "OLD_PID="
for /f "usebackq delims=" %%P in ("%LOCK_FILE%") do if not defined OLD_PID set "OLD_PID=%%P"
if not defined OLD_PID goto :lock_stale

tasklist /FI "PID eq %OLD_PID%" /NH 2>nul | findstr /I "cmd.exe" >nul
if errorlevel 1 goto :lock_stale

echo.
echo [SKIP] Another mumu.bat window is already running.
echo        Switch to that window and press r to hot reload, or q to quit.
echo.
echo        If that window is gone, close it or delete this file and retry:
echo        %LOCK_FILE%
echo.
pause
exit /b 0

:lock_stale
del "%LOCK_FILE%" >nul 2>&1

:lock_ok
set "PID_TMP=%TEMP%\ai4asd_mumu_pid.txt"
powershell -NoProfile -Command "(Get-CimInstance Win32_Process -Filter ('ProcessId=' + $PID)).ParentProcessId" > "%PID_TMP%"
set "MY_PID="
set /p MY_PID=<"%PID_TMP%"
del "%PID_TMP%" >nul 2>&1
if not defined MY_PID goto :pid_written
> "%LOCK_FILE%" echo %MY_PID%
:pid_written

rem ------------------------------------------------------------------
rem Find MuMu: reuse an online emulator, otherwise probe known ADB ports.
rem ------------------------------------------------------------------
echo.
echo === ai4asd dev launcher ===
echo [1/2] Looking for MuMu emulator...
set "SERIAL="

for /f "skip=1 tokens=1,2" %%A in ('adb devices') do (
    if "%%B"=="device" (
        set "DEV=%%A"
        if "!DEV:~0,10!"=="127.0.0.1:" if not defined SERIAL set "SERIAL=!DEV!"
        if "!DEV:~0,9!"=="emulator-" if not defined SERIAL set "SERIAL=!DEV!"
    )
)

if not defined SERIAL (
    echo       Not connected yet, probing ADB ports...
    for %%P in (16384 16416 16448 7555 5555) do (
        if not defined SERIAL (
            adb connect 127.0.0.1:%%P >nul 2>&1
            for /f "skip=1 tokens=1,2" %%A in ('adb devices') do (
                if "%%B"=="device" if "%%A"=="127.0.0.1:%%P" set "SERIAL=%%A"
            )
        )
    )
)

if not defined SERIAL (
    echo.
    echo [ERROR] MuMu emulator not found.
    echo         1. Start MuMu and wait for the Android home screen.
    echo         2. Keep ADB debugging enabled in MuMu settings.
    echo         3. Check the ADB port in MuMu's Network Info panel.
    echo.
    adb devices
    del "%LOCK_FILE%" >nul 2>&1
    pause
    exit /b 1
)

echo       Device: !SERIAL!

if /i "%~1"=="--check" (
    echo [OK] Emulator connection works.
    del "%LOCK_FILE%" >nul 2>&1
    exit /b 0
)

rem ------------------------------------------------------------------
rem Start the hot-reload session. Keep this window open.
rem ------------------------------------------------------------------
echo [2/2] Starting flutter run...
echo.
echo   Hot reload : press r   ^(after saving your changes^)
echo   Hot restart: press R
echo   Quit       : press q
echo.
echo   Keep this window open while editing code.
echo   Do not double-click mumu.bat again while it is open.
echo.

flutter run -d !SERIAL! --debug

del "%LOCK_FILE%" >nul 2>&1
echo.
echo flutter run has ended.
pause
