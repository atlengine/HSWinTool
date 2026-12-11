@echo off
setlocal enabledelayedexpansion

set "SRC=%~dp0RefreshOnPlay.cs"
set "HS_ROOT=%~dp0..\Hearthstone"

if not exist "%SRC%" (
    echo [ERROR] RefreshOnPlay.cs not found: %SRC%
    exit /b 1
)

if not exist "%HS_ROOT%" (
    echo [ERROR] Hearthstone folder not found: %HS_ROOT%
    exit /b 1
)

echo Source: %SRC%
echo.

for /d %%B in ("%HS_ROOT%\*") do (
    set "EDITOR=%%B\Pegasus\Client\Assets\Editor"
    if exist "!EDITOR!" (
        copy /y "%SRC%" "!EDITOR!\" >nul
        if !errorlevel! equ 0 (
            echo [OK]   %%~nxB
        ) else (
            echo [FAIL] %%~nxB - copy failed
        )
    ) else (
        echo [SKIP] %%~nxB - Pegasus\Client\Assets\Editor not found
    )
)

echo.
echo Done.
endlocal
