@echo off
setlocal
title ZenX Obfuscator
rem ZenX Obfuscator - drag and drop helper
rem Based on Prometheus by Elias Oelschner, https://github.com/prometheus-lua/Prometheus
rem
rem How to use: drag one or more .lua files onto this file.
rem Or double-click it and drag a file into the window.

echo.
echo  ZenX Obfuscator
echo  Based on Prometheus by Elias Oelschner, https://github.com/prometheus-lua/Prometheus
echo.

rem ---------- find something that can run the obfuscator ----------
set RUN=
set "ZXFILE="
set "HERE=%~dp0"

rem the ready-made release build
if exist "%HERE%prometheus.exe" set RUN="%HERE%prometheus.exe"
if defined RUN goto :have_runner

if not exist "%HERE%cli.lua" goto :no_cli

rem a Lua program copied into this folder
for %%L in (luajit.exe lua.exe lua5.1.exe lua51.exe lua54.exe lua5.4.exe lua53.exe lua5.3.exe) do if not defined RUN if exist "%HERE%%%L" set RUN="%HERE%%%L" "%HERE%cli.lua"
if defined RUN goto :have_runner

rem a Lua program that is installed (on the PATH)
for %%L in (luajit lua lua5.1 lua51 lua54 lua5.4 lua53 lua5.3) do if not defined RUN (where %%L >nul 2>nul && set RUN=%%L "%HERE%cli.lua")
if defined RUN goto :have_runner
goto :no_lua

rem ---------- got a runner: get the file(s) ----------
:have_runner
if not "%~1"=="" goto :ask_options

:ask_file
echo  Drag your .lua file into this window, then press Enter:
set "ZXFILE="
set /p "ZXFILE=> "
if not defined ZXFILE goto :ask_file
set "ZXFILE=%ZXFILE:"=%"
if not exist "%ZXFILE%" (
    echo.
    echo  Can't find that file. Try again.
    echo.
    goto :ask_file
)

:ask_options
echo.
choice /c YN /n /m " Is this a Roblox script? [Y/N] "
if errorlevel 2 (set "LUAVER=--Lua51") else (set "LUAVER=--LuaU")

echo.
echo  Pick a protection level:
echo    1 = Roblox  - fake code + encrypted strings, fast, works in executors. Best for Roblox.
echo    2 = Minify  - only shortens names and removes spaces, no real protection
echo    3 = Weak    - fake code + scrambled code order + hidden strings
echo    4 = Medium  - custom VM + tamper lock, bigger file
echo    5 = Strong  - strongest, biggest and slowest
echo    6 = RobloxVM - custom VM + tamper lock for Roblox, lighter and faster to start than Medium
echo.
choice /c 123456 /n /m " Press 1, 2, 3, 4, 5 or 6: "
set "PRESET=Roblox"
if errorlevel 2 set "PRESET=Minify"
if errorlevel 3 set "PRESET=Weak"
if errorlevel 4 set "PRESET=Medium"
if errorlevel 5 set "PRESET=Strong"
if errorlevel 6 set "PRESET=RobloxVM"

set /a OK=0
set /a FAILED=0

if defined ZXFILE (
    call :obfuscate "%ZXFILE%"
    goto :summary
)

:next_file
if "%~1"=="" goto :summary
call :obfuscate "%~1"
shift
goto :next_file

:summary
echo.
echo  ------------------------------------------------------------
if %FAILED%==0 echo  All done. Files obfuscated: %OK%
if not %FAILED%==0 echo  Done. Worked: %OK%  Failed: %FAILED%  - the error is shown above.
echo  The new files end in .obfuscated.lua and are next to the originals.
echo  ------------------------------------------------------------
echo.
pause
exit /b 0

rem ---------- obfuscate one file ----------
:obfuscate
if not exist "%~1" goto :obf_missing
echo.
echo  [%PRESET%] "%~nx1"
%RUN% --nocolors --preset %PRESET% %LUAVER% --out "%~dpn1.obfuscated.lua" "%~1"
if errorlevel 1 goto :obf_failed
echo  Saved: "%~n1.obfuscated.lua"
set /a OK+=1
goto :eof

:obf_failed
echo.
echo  FAILED: "%~nx1"
echo  Read the error above. "Parsing Error at Position X:Y" means line X, column Y of your script.
echo  If it's a Roblox script, try level 1 - Roblox.
set /a FAILED+=1
goto :eof

:obf_missing
echo.
echo  Can't find: "%~1"
set /a FAILED+=1
goto :eof

rem ---------- problems ----------
:no_cli
echo  cli.lua is missing from this folder.
echo  Download the full obfuscator again from:
echo  https://github.com/NotMe2007/ZenX-Obfuscator
echo.
pause
exit /b 1

:no_lua
echo  No Lua found. This obfuscator needs Lua to run: 5.1, 5.4 or LuaJIT.
echo.
echo  Easiest fix, pick one:
echo   A. Download the ready-made zip from the Releases page, nothing to install:
echo      https://github.com/NotMe2007/ZenX-Obfuscator/releases/latest
echo   B. In Command Prompt run:  winget install --id DEVCOM.LuaJIT
echo      then close this window and try again.
echo   C. Download Lua for Windows and put its files in this folder:
echo      https://sourceforge.net/projects/luabinaries/files/5.1.5/Tools%%20Executables/lua5_1_5_Win64_bin.zip/download
echo.
pause
exit /b 1
