@echo off
REM run.bat — Run a benchmark model on Windows
REM Usage: run.bat <MODEL_SLUG>
REM        run.bat --list
REM
REM API keys must be set as environment variables:
REM   setx ANTHROPIC_API_KEY "sk-ant-..."    (Claude Code models + audit judge)
REM   setx OPENROUTER_API_KEY "sk-or-..."    (OpenRouter models)
REM   setx OPENAI_API_KEY "sk-..."           (Codex/GPT models)

if "%~1"=="" goto :usage
if "%~1"=="--list" goto :list
if "%~1"=="-l" goto :list
if "%~1"=="--help" goto :usage
if "%~1"=="-h" goto :usage

set "MODEL_SLUG=%~1"

REM ===== Find Python =====
set "PY="
"%LOCALAPPDATA%\Python\bin\python.exe" --version >nul 2>&1
if %errorlevel%==0 (
    set "PY=%LOCALAPPDATA%\Python\bin\python.exe"
    goto :found_py
)
python --version >nul 2>&1
if %errorlevel%==0 (
    set "PY=python"
    goto :found_py
)
echo [run.bat] ERROR: Python not found
exit /b 2

:found_py
echo [run.bat] Python: %PY%

REM ===== Lookup model =====
echo [run.bat] Looking up model: %MODEL_SLUG%

"%PY%" scripts/lookup_model.py %MODEL_SLUG% > "%TEMP%\run_bat_lookup.txt" 2>nul
if %errorlevel% neq 0 (
    echo [run.bat] ERROR: Model '%MODEL_SLUG%' not found.
    echo.
    goto :list
)

set "CONFIG_FILE="
set "RUNNER_TYPE="
set "PROVIDER="
for /f "tokens=1-3 delims=|" %%a in (%TEMP%\run_bat_lookup.txt) do (
    set "CONFIG_FILE=%%a"
    set "RUNNER_TYPE=%%b"
    set "PROVIDER=%%c"
)

echo [run.bat] Config: %CONFIG_FILE%
echo [run.bat] Runner: %RUNNER_TYPE%
echo [run.bat] Provider: %PROVIDER%

REM ===== Validate required API keys =====
set "KEY_OK=1"

if "%RUNNER_TYPE%"=="claude" (
    if "%ANTHROPIC_API_KEY%"=="" (
        echo [run.bat] ERROR: ANTHROPIC_API_KEY not set. Run: setx ANTHROPIC_API_KEY "sk-ant-..."
        set "KEY_OK=0"
    )
)
if "%RUNNER_TYPE%"=="opencode" (
    if "%OPENROUTER_API_KEY%"=="" (
        echo [run.bat] ERROR: OPENROUTER_API_KEY not set. Run: setx OPENROUTER_API_KEY "sk-or-..."
        set "KEY_OK=0"
    )
)
if "%RUNNER_TYPE%"=="codex" (
    if "%OPENAI_API_KEY%"=="" (
        echo [run.bat] WARNING: OPENAI_API_KEY not set. Codex may fail.
    )
)

if "%KEY_OK%"=="0" exit /b 1

REM ===== Vendor lib_source if needed =====
"%PY%" scripts/fetch_lib_source.py

REM ===== Run benchmark =====
echo.
echo ========================================
echo   BENCHMARK: %MODEL_SLUG%
echo ========================================

"%PY%" scripts/run_benchmark.py --model %MODEL_SLUG% --models-config %CONFIG_FILE%

REM ===== Run audit =====
if not "%ANTHROPIC_API_KEY%"=="" (
    echo.
    echo ========================================
    echo   AUDIT: %MODEL_SLUG%
    echo ========================================
    "%PY%" scripts/run_audit.py --model %MODEL_SLUG%
) else (
    echo.
    echo [run.bat] Skipping audit (ANTHROPIC_API_KEY not set)
)

echo.
echo [run.bat] Done. Results in results\%MODEL_SLUG%\
goto :eof

REM ===== Help =====
:usage
echo Usage: run.bat ^<MODEL_SLUG^>
echo        run.bat --list
echo.
echo API keys (set once with setx, then reopen terminal):
echo   setx ANTHROPIC_API_KEY "sk-ant-..."    Claude Code models + audit judge
echo   setx OPENROUTER_API_KEY "sk-or-..."    OpenRouter models (most)
echo   setx OPENAI_API_KEY "sk-..."           Codex/GPT models
echo.
echo Examples:
echo   run.bat claude_code_opus_4_7
echo   run.bat deepseek_v4_flash
echo   run.bat gemini_3_1_pro
echo   run.bat gpt_5_5_codex
goto :eof

REM ===== List models =====
:list
echo.
echo Available models:
echo.
echo   Runner: claude (needs ANTHROPIC_API_KEY)
echo     claude_code_opus_4_7             Claude Code Opus 4.7            ~$8-15
echo     claude_code_opus_sonnet          Claude Code Opus+Sonnet         ~$8-15
echo     claude_code_deepseek_v4_pro_or   DeepSeek via Claude Code        ~$0.50-2
echo.
echo   Runner: opencode (needs OPENROUTER_API_KEY)
echo     deepseek_v4_flash                DeepSeek V4 Flash               ~$0.01
echo     qwen3_6_plus                     Qwen 3.6 Plus                   ~$0.05
echo     deepseek_v4_pro                  DeepSeek V4 Pro                 ~$0.50-2
echo     minimax_m2_7                     MiniMax M2.7                    ~$0.50-2
echo     glm_5_1                          Z.ai GLM 5.1                    ~$0.50-2
echo     kimi_k2_6                        Kimi K2.6                       ~$1-3
echo     gemini_3_1_pro                   Gemini 3.1 Pro                  ~$1-4
echo     grok_4_3                         Grok 4.3                        ~$2-5
echo     claude_sonnet_4_6                Claude Sonnet 4.6               ~$3-5
echo     claude_opus_4_7                  Claude Opus 4.7                 ~$8-15
echo.
echo   Runner: codex (needs OPENAI_API_KEY)
echo     gpt_5_5_codex                    GPT 5.5 (xhigh reasoning)      ~$10-16
goto :eof
