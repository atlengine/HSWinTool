@echo off
setlocal

if "%~1"=="" goto :usage
if not "%~2"=="" goto :usage
set "CURR_BRANCH=%~1"
if "%CURR_BRANCH%"=="." goto :usage
if "%CURR_BRANCH%"==".." goto :usage
if not "%CURR_BRANCH:/=%"=="%CURR_BRANCH%" goto :usage
if not "%CURR_BRANCH:\=%"=="%CURR_BRANCH%" goto :usage

set "SCRIPT_DIR=%~dp0"
set "HEARTHSTONE_ROOT=%SCRIPT_DIR%..\Hearthstone"
for %%I in ("%HEARTHSTONE_ROOT%") do set "HEARTHSTONE_ROOT=%%~fI"

set "BRANCH_PATH=%HEARTHSTONE_ROOT%\%CURR_BRANCH%"
if not exist "%BRANCH_PATH%\" (
    echo Branch directory not found: %BRANCH_PATH% >&2
    exit /b 1
)

where p4 >nul 2>nul
if errorlevel 1 (
    echo p4 command not found. Install the Perforce CLI or add it to PATH. >&2
    exit /b 1
)

cd /d "%BRANCH_PATH%"
if errorlevel 1 exit /b 1
echo Syncing branch: %CURR_BRANCH% (%BRANCH_PATH%)
p4 sync ./...
set "SYNC_EXIT_CODE=%errorlevel%"

echo.
<nul set /p "=Press any key to close..."
pause >nul
echo.
exit /b %SYNC_EXIT_CODE%

:usage
echo Usage: %~nx0 ^<branch^> >&2
exit /b 1
