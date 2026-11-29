@echo off
setlocal EnableDelayedExpansion

set "GRAPHIFY_EXE=E:\Orca\tools\uv-bin\graphify.exe"
set "GRAPH_CACHE_DIR=E:\Orca\DATN_GRAPHIFY_CACHE"
set "GRAPH_JSON=%GRAPH_CACHE_DIR%\graphify-out\graph.json"
set "GRAPH_REPORT=%GRAPH_CACHE_DIR%\graphify-out\GRAPH_REPORT.md"
set "REPO_ROOT=%~dp0"
if "%REPO_ROOT:~-1%"=="\" set "REPO_ROOT=%REPO_ROOT:~0,-1%"

if not exist "%GRAPHIFY_EXE%" (
    where graphify.exe >nul 2>&1
    if %ERRORLEVEL% equ 0 (
        set "GRAPHIFY_EXE=graphify.exe"
    ) else (
        echo [ERROR] Graphify executable not found at "%GRAPHIFY_EXE%".
        echo Please ensure Graphify is installed in E:\Orca\tools\uv-bin\ or in system PATH.
        exit /b 1
    )
)

if "%~1"=="" goto :usage
if "%~1"=="help" goto :usage
if "%~1"=="-h" goto :usage
if "%~1"=="--help" goto :usage
if "%~1"=="/?" goto :usage

if /i "%~1"=="explain" goto :cmd_explain
if /i "%~1"=="query" goto :cmd_query
if /i "%~1"=="path" goto :cmd_path
if /i "%~1"=="extract" goto :cmd_extract
if /i "%~1"=="build" goto :cmd_extract
if /i "%~1"=="html" goto :cmd_html
if /i "%~1"=="report" goto :cmd_report

echo [ERROR] Unknown command: %~1
echo.
goto :usage

:cmd_explain
if "%~2"=="" (
    echo [ERROR] Symbol name required. Example: GRAPHIFY.cmd explain Camera2Pipeline
    exit /b 1
)
if not exist "%GRAPH_JSON%" (
    echo [ERROR] Graph file not found: "%GRAPH_JSON%". Run "GRAPHIFY.cmd extract" first.
    exit /b 1
)
"%GRAPHIFY_EXE%" explain "%~2" --graph "%GRAPH_JSON%" --all
exit /b %ERRORLEVEL%

:cmd_query
if "%~2"=="" (
    echo [ERROR] Query text required. Example: GRAPHIFY.cmd query "PlateDetector midline"
    exit /b 1
)
if not exist "%GRAPH_JSON%" (
    echo [ERROR] Graph file not found: "%GRAPH_JSON%". Run "GRAPHIFY.cmd extract" first.
    exit /b 1
)
"%GRAPHIFY_EXE%" query "%~2" --graph "%GRAPH_JSON%" --budget 2000
exit /b %ERRORLEVEL%

:cmd_path
if "%~3"=="" (
    echo [ERROR] Two symbols required. Example: GRAPHIFY.cmd path "MainWindow" "UnifiedCameraService"
    exit /b 1
)
if not exist "%GRAPH_JSON%" (
    echo [ERROR] Graph file not found: "%GRAPH_JSON%". Run "GRAPHIFY.cmd extract" first.
    exit /b 1
)
"%GRAPHIFY_EXE%" path "%~2" "%~3" --graph "%GRAPH_JSON%"
exit /b %ERRORLEVEL%

:cmd_html
if not exist "%GRAPH_JSON%" (
    echo [ERROR] Graph file not found: "%GRAPH_JSON%". Run "GRAPHIFY.cmd extract" first.
    exit /b 1
)
echo Exporting HTML visualization to %GRAPH_CACHE_DIR%\graphify-out\graph.html...
"%GRAPHIFY_EXE%" export html --graph "%GRAPH_JSON%"
echo NOTE: graph.html references unpkg.com vis-network CDN when opened in a browser.
exit /b %ERRORLEVEL%

:cmd_report
if not exist "%GRAPH_REPORT%" (
    echo [ERROR] Report file not found: "%GRAPH_REPORT%". Run "GRAPHIFY.cmd extract" first.
    exit /b 1
)
type "%GRAPH_REPORT%"
exit /b 0

:cmd_extract
echo [INFO] Extracting scoped AST knowledge graph for DATN...
echo [INFO] Root: %REPO_ROOT%
echo [INFO] Output Cache: %GRAPH_CACHE_DIR%
echo [INFO] Excluded: Docs/**, PLC/**, Release/**, Runtime/**, bin/**, obj/**, backups, media.
echo.
set "GRAPHIFY_BACKEND=none"
"%GRAPHIFY_EXE%" extract "%REPO_ROOT%" ^
  --out "%GRAPH_CACHE_DIR%" ^
  --code-only ^
  --no-cluster ^
  --exclude "Docs/**" ^
  --exclude "PLC/**" ^
  --exclude "Release/**" ^
  --exclude "ReleaseCandidate/**" ^
  --exclude "Runtime/**" ^
  --exclude "**/bin/**" ^
  --exclude "**/obj/**" ^
  --exclude "**/Backups/**" ^
  --exclude "**/backup/**" ^
  --exclude "**/*.pfx" ^
  --exclude "**/*.p12" ^
  --exclude "**/*.key" ^
  --exclude "**/*.pem" ^
  --exclude "**/*.env*" ^
  --exclude "**/*.bmp" ^
  --exclude "**/*.jpg" ^
  --exclude "**/*.png" ^
  --exclude "**/*.mp4" ^
  --exclude "**/*.avi"

if %ERRORLEVEL% neq 0 (
    echo [ERROR] Extraction failed with exit code %ERRORLEVEL%.
    exit /b %ERRORLEVEL%
)

echo.
echo [INFO] Clustering graph into communities...
"%GRAPHIFY_EXE%" cluster-only "%GRAPH_CACHE_DIR%" --graph "%GRAPH_JSON%" --no-label
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Clustering failed with exit code %ERRORLEVEL%.
    exit /b %ERRORLEVEL%
)

echo.
echo [SUCCESS] DATN Knowledge Graph updated:
echo   - Graph JSON:   %GRAPH_JSON%
echo   - Graph Report: %GRAPH_REPORT%
exit /b 0

:usage
echo ===============================================================================
echo DATN GRAPHIFY CLI - Codebase Knowledge Graph Explorer
echo ===============================================================================
echo Pinned Version : graphify 0.9.102 (strictly local AST, 0 tokens, no LLM required)
echo Graph Location : %GRAPH_JSON%
echo.
echo Usage:
echo   GRAPHIFY.cmd explain ^<symbol^>       Show incoming/outgoing references of a symbol
echo   GRAPHIFY.cmd query ^<text^>          Search related components and concepts
echo   GRAPHIFY.cmd path ^<from^> ^<to^>       Find shortest dependency path between 2 symbols
echo   GRAPHIFY.cmd html                 Export interactive HTML visualization
echo   GRAPHIFY.cmd report               Print GRAPH_REPORT.md summary to console
echo   GRAPHIFY.cmd extract              Re-run scoped AST code extraction safely
echo.
echo Examples:
echo   GRAPHIFY.cmd explain Camera2Pipeline
echo   GRAPHIFY.cmd explain PlateDetector
echo   GRAPHIFY.cmd path "MainWindow" "UnifiedCameraService"
echo   GRAPHIFY.cmd query "tray allocator"
echo ===============================================================================
exit /b 0
