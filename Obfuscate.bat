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

if exist "%HERE%prometheus.exe" set RUN="%HERE%prometheus.exe"
if defined RUN goto :have_runner

if not exist "%HERE%cli.lua" goto :no_cli

if exist "%HERE%luajit.exe" set RUN="%HERE%luajit.exe" "%HERE%cli.lua"
if defined RUN goto :have_runner
if exist "%HERE%lua5.1.exe" set RUN="%HERE%lua5.1.exe" "%HERE%cli.lua"
if defined RUN goto :have_runner
if exist "%HERE%lua51.exe" set RUN="%HERE%lua51.exe" "%HERE%cli.lua"
if defined RUN goto :have_runner

where luajit >nul 2>nul
if not errorlevel 1 set RUN=luajit "%HERE%cli.lua"
if defined RUN goto :have_runner
where lua5.1 >nul 2>nul
if not errorlevel 1 set RUN=lua5.1 "%HERE%cli.lua"
if defined RUN goto :have_runner
where lua51 >nul 2>nul
if not errorlevel 1 set RUN=lua51 "%HERE%cli.lua"
if defined RUN goto :have_runner

rem plain "lua" only counts if it is Lua 5.1 (5.2+ can't run the obfuscator)
if exist "%HERE%lua.exe" goto :check_local_lua
goto :check_path_lua

:check_local_lua
"%HERE%lua.exe" -v 2>&1 | findstr /c:"Lua 5.1" >nul
if not errorlevel 1 set RUN="%HERE%lua.exe" "%HERE%cli.lua"
if defined RUN goto :have_runner

:check_path_lua
where lua >nul 2>nul
if errorlevel 1 goto :no_lua
lua -v 2>&1 | findstr /c:"Lua 5.1" >nul
if errorlevel 1 goto :wrong_lua
set RUN=lua "%HERE%cli.lua"
goto :have_runner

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
echo    1 = Roblox  - encrypts strings, fast, works in executors (best for Roblox)
echo    2 = Minify  - only shortens names and removes spaces, no real protection
echo    3 = Weak    - custom VM + hidden strings
echo    4 = Medium  - stronger, bigger file
echo    5 = Strong  - strongest, biggest and slowest
echo.
choice /c 12345 /n /m " Press 1, 2, 3, 4 or 5: "
set "PRESET=Roblox"
if errorlevel 2 set "PRESET=Minify"
if errorlevel 3 set "PRESET=Weak"
if errorlevel 4 set "PRESET=Medium"
if errorlevel 5 set "PRESET=Strong"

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

:wrong_lua
echo  Found Lua, but it's not version 5.1:
lua -v
echo.
echo  This obfuscator needs Lua 5.1 or LuaJIT. Lua 5.2, 5.3 and 5.4 don't work.
goto :lua_help

:no_lua
echo  No Lua found. This obfuscator needs Lua 5.1 or LuaJIT to run.

:lua_help
echo.
echo  Easiest fix, pick one:
echo   A) Download the ready-made zip from the Releases page (nothing to install):
echo      https://github.com/NotMe2007/ZenX-Obfuscator/releases/latest
echo   B) Download Lua 5.1 for Windows and put its files in this folder:
echo      https://sourceforge.net/projects/luabinaries/files/5.1.5/Tools%%20Executables/lua5_1_5_Win64_bin.zip/download
echo   C) In Command Prompt run:  winget install --id DEVCOM.LuaJIT
echo      then close this window and try again.
echo.
pause
exit /b 1
