@echo off
ECHO Building ZenX Obfuscator (based on Prometheus) ...
IF EXIST build RMDIR /s /q build
MKDIR build

glue.exe ./srlua.exe prometheus-main.lua build/prometheus.exe
IF NOT EXIST build\prometheus.exe (
    ECHO glue.exe failed, build\prometheus.exe was not made
    EXIT /b 1
)

rem robocopy exit codes below 8 mean success
robocopy ./src ./build/lua /E >nul
IF ERRORLEVEL 8 (
    ECHO Copying src failed
    EXIT /b 1
)
robocopy . ./build lua51.dll Obfuscate.bat README.md LICENSE >nul
IF ERRORLEVEL 8 (
    ECHO Copying files failed
    EXIT /b 1
)

ECHO Done!
EXIT /b 0
