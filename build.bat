@echo off
ECHO Building ZenX Obfuscator (based on Prometheus) ...
RMDIR /s /q build
MKDIR build
glue.exe ./srlua.exe prometheus-main.lua build/prometheus.exe
robocopy ./src ./build/lua /E>nul

robocopy . ./build lua51.dll>nul
robocopy . ./build Obfuscate.bat README.md LICENSE>nul

ECHO Done!
