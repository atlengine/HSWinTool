@echo off
setlocal

set "SCRIPT_DIR=%~dp0"
set "HEARTHSTONE_ROOT=%SCRIPT_DIR%..\Hearthstone"
for %%I in ("%HEARTHSTONE_ROOT%") do set "HEARTHSTONE_ROOT=%%~fI"

set "SYNC_SCRIPT=%SCRIPT_DIR%syncBranch.bat"

if not exist "%SYNC_SCRIPT%" (
    echo Sync script not found: %SYNC_SCRIPT% >&2
    exit /b 1
)

if not exist "%HEARTHSTONE_ROOT%\" (
    echo Hearthstone root not found: %HEARTHSTONE_ROOT% >&2
    exit /b 1
)

for /d %%B in ("%HEARTHSTONE_ROOT%\*") do (
    call :create_wrapper sync "%SYNC_SCRIPT%" "%%~nxB"
)
exit /b 0

:create_wrapper
set "WRAPPER_PREFIX=%~1"
set "TARGET_SCRIPT=%~2"
set "BRANCH_NAME=%~3"
set "SAFE_BRANCH=%BRANCH_NAME:.=_%"
set "WRAPPER_NAME=%WRAPPER_PREFIX%_%SAFE_BRANCH%.bat"
set "WRAPPER_PATH=%HEARTHSTONE_ROOT%\%WRAPPER_NAME%"

if exist "%WRAPPER_PATH%" (
    echo Skip existing: %WRAPPER_NAME%
    exit /b 0
)

(
    echo @echo off
    echo call "%TARGET_SCRIPT%" "%BRANCH_NAME%"
    echo exit /b %%errorlevel%%
) > "%WRAPPER_PATH%"

echo Created: %WRAPPER_NAME%
exit /b 0
