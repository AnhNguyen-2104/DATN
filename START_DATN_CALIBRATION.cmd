@echo off
setlocal
set "ROOT=%~dp0"
echo ======================================================================
echo DATN ^| INTEGRATED WPF CALIBRATION ^& PREVIEW LAUNCHER (OFFLINE)
echo ======================================================================
echo.
echo Mode: OFFLINE CALIBRATION (Zero ADS sockets, zero heartbeats, no robot writers)
echo.

rem Add installed Basler pylon x64 runtime to PATH if present
if exist "C:\Program Files\Basler\pylon\Runtime\x64" (
    set "PATH=C:\Program Files\Basler\pylon\Runtime\x64;%PATH%"
)

rem Build existing project in Debug configuration (avoiding active Release runtime overwrite)
echo Building Debug target: App\Vision\PlateVision50.csproj ...
dotnet build "%ROOT%App\Vision\PlateVision50.csproj" -c Debug -p:PylonRoot="C:\Program Files\Basler\pylon" --nologo
if errorlevel 1 (
    echo.
    echo [ERROR] Build failed! Please review build output above.
    pause
    exit /b 1
)

set "EXE=%ROOT%App\Vision\bin\Debug\net8.0-windows\PlateVision50_V2.exe"
if not exist "%EXE%" (
    echo.
    echo [ERROR] Compiled binary not found at: %EXE%
    pause
    exit /b 1
)

echo.
echo Launching PlateVision50_V2.exe --offline-calibration ...
pushd "%ROOT%App\Vision\bin\Debug\net8.0-windows"
start "DATN Offline Calibration" "%EXE%" --offline-calibration
popd
endlocal
