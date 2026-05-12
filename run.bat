@echo off
REM run.bat — Run a benchmark model on Windows
REM Usage: run.bat <API_KEY> <MODEL_SLUG> [MODELS_CONFIG]
REM Example: run.bat sk-ant-... claude_code_opus_4_7 config/claude_code_models.json

if "%~1"=="" (
    echo Usage: run.bat ^<ANTHROPIC_API_KEY^> ^<MODEL_SLUG^> [MODELS_CONFIG]
    echo.
    echo Models config defaults to config/models.json
    echo For Claude Code models use: config/claude_code_models.json
    exit /b 1
)
if "%~2"=="" (
    echo Usage: run.bat ^<ANTHROPIC_API_KEY^> ^<MODEL_SLUG^> [MODELS_CONFIG]
    exit /b 1
)

set "ANTHROPIC_API_KEY=%~1"
set "MODEL_SLUG=%~2"
set "MODELS_CONFIG=%~3"
if "%MODELS_CONFIG%"=="" set "MODELS_CONFIG=config/models.json"

echo [run.bat] Model: %MODEL_SLUG%
echo [run.bat] Config: %MODELS_CONFIG%

REM Find Python
where python >nul 2>&1
if %errorlevel%==0 (
    set "PY=python"
    goto :found
)
if exist "%LOCALAPPDATA%\Python\bin\python.exe" (
    set "PY=%LOCALAPPDATA%\Python\bin\python.exe"
    goto :found
)
echo [run.bat] ERROR: Python not found
exit /b 2

:found
echo [run.bat] Python: %PY%

REM 1. Vendor lib_source if needed
%PY% scripts/fetch_lib_source.py

REM 2. Run benchmark
echo.
echo ========== BENCHMARK ==========
%PY% scripts/run_benchmark.py --model %MODEL_SLUG% --models-config %MODELS_CONFIG%

REM 3. Run audit
echo.
echo ========== AUDIT ==========
%PY% scripts/run_audit.py --model %MODEL_SLUG%

echo.
echo [run.bat] Done. Results in results\%MODEL_SLUG%\
