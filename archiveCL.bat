@echo off
setlocal enabledelayedexpansion

rem Archives the local files of a Perforce changelist. See :usage for details.
rem The archiving logic lives in archiveCL.ps1 (same folder).

call :main %*
set "EXIT_CODE=%errorlevel%"
echo.
<nul set /p "=Press any key to close..."
pause >nul
echo.
exit /b %EXIT_CODE%

:main
if /i "%~1"=="--help" goto :show_usage
if /i "%~1"=="-h" goto :show_usage
if not "%~2"=="" (
    call :usage >&2
    exit /b 1
)

set "CL_NUMBER=%~1"
if not defined CL_NUMBER set /p "CL_NUMBER=Perforce changelist number: "
echo(!CL_NUMBER!| findstr /r /c:"^[0-9]*[1-9][0-9]*$" >nul
if errorlevel 1 (
    echo A positive changelist number is required. >&2
    exit /b 1
)

cd /d "%~dp0"
if errorlevel 1 exit /b 1

set "P4_BIN="
for /f "delims=" %%P in ('where p4 2^>nul') do if not defined P4_BIN set "P4_BIN=%%P"
if not defined P4_BIN (
    echo p4 command not found. Install the Perforce CLI or add it to PATH. >&2
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0archiveCL.ps1" -P4Bin "%P4_BIN%" -ChangeList "%CL_NUMBER%"
exit /b %errorlevel%

:show_usage
call :usage
exit /b 0

:usage
echo Usage: %~nx0 [changelist-number]
echo Copies current local CL files, relative to the active Perforce workspace root.
for %%I in ("%~dp0..\Archive") do echo Destination: %%~fI\^<YYMMDD_HHMM^>_^<first line of CL description^>
echo The timestamp uses the local archive creation time (24-hour clock).
echo Unsafe folder-name characters are replaced with underscores.
echo Missing/unmapped files are reported and skipped. Existing archives are not overwritten.
echo Requires p4. Uses Windows PowerShell (built in). Uses the script directory's Perforce configuration.
exit /b 0
