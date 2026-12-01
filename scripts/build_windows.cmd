@echo off
rem Build OpenUSD for Windows: monolithic, no imaging, Python or MaterialX, with oneTBB. What
rem sparkcore's USD layer links on Windows (its cmake/FindSparkUSD.cmake) and sparkpy's
rem Windows wheel carries. Through OpenUSD's own build_usd.py, like the other platforms.
rem
rem   scripts\build_windows.cmd [INSTALL_DIR]     (default: .work\install\windows)
rem
rem Run it from an x64 developer prompt (or after vcvars64.bat). Needs git, Python 3 (it only
rem drives CMake; PYTHON= picks one) and CMake 3.27 or later. About 15 minutes on 16 cores.
rem SPARKUSD_WORK= puts the sources and build trees somewhere else: a short path such as C:\w
rem keeps USD's deepest files under Windows' path limit.
setlocal EnableExtensions

for %%I in ("%~dp0..") do set "ROOT=%%~fI"

rem usd.env (comments start with #)
for /f "usebackq eol=# tokens=1,* delims==" %%A in ("%ROOT%\usd.env") do set "%%A=%%B"
if "%OPENUSD_TAG%"=="" (echo usd.env has no OPENUSD_TAG 1>&2 & exit /b 1)
if "%OPENUSD_COMMIT%"=="" (echo usd.env has no OPENUSD_COMMIT 1>&2 & exit /b 1)

set "USD_REPO=https://github.com/PixarAnimationStudios/OpenUSD.git"
if "%SPARKUSD_WORK%"=="" (set "WORK=%ROOT%\.work") else (set "WORK=%SPARKUSD_WORK%")
for %%I in ("%WORK%") do set "WORK=%%~fI"
if "%~1"=="" (set "INSTALL=%WORK%\install\windows") else (set "INSTALL=%~1")
for %%I in ("%INSTALL%") do set "INSTALL=%%~fI"
set "SRC=%WORK%\OpenUSD"
if "%PYTHON%"=="" set "PYTHON=python"

rem Tools
if /i not "%VSCMD_ARG_TGT_ARCH%"=="x64" (
  echo needs an x64 developer prompt: run vcvars64.bat first 1>&2
  exit /b 1
)
where cl >nul 2>nul || (echo needs cl, the MSVC compiler, on PATH 1>&2 & exit /b 1)
where git >nul 2>nul || (echo needs git 1>&2 & exit /b 1)
"%PYTHON%" -c "import sys; sys.exit(sys.version_info[0] != 3)" 2>nul || (echo needs Python 3, or set PYTHON= 1>&2 & exit /b 1)
cmake -P "%~dp0check_cmake_version.cmake" || exit /b 1

rem OpenUSD at the tag, only that commit, checked against usd.env
if not exist "%SRC%\.git" (
  git init --quiet "%SRC%" || exit /b 1
  git -C "%SRC%" remote add origin "%USD_REPO%" || exit /b 1
)
git -C "%SRC%" fetch --quiet --depth 1 origin "+refs/tags/%OPENUSD_TAG%:refs/tags/%OPENUSD_TAG%" || exit /b 1
git -C "%SRC%" checkout --quiet --detach "refs/tags/%OPENUSD_TAG%" || exit /b 1
for /f %%C in ('git -C "%SRC%" rev-parse HEAD') do set "HEAD=%%C"
if not "%HEAD%"=="%OPENUSD_COMMIT%" (
  echo OpenUSD's %OPENUSD_TAG% is %HEAD% now, usd.env says %OPENUSD_COMMIT% 1>&2
  exit /b 1
)
git -C "%SRC%" diff --quiet HEAD || (echo %SRC% has changes to OpenUSD's own files 1>&2 & exit /b 1)

rem A fresh install: build_usd.py installs over what's there. Only the default one is cleared;
rem somewhere else is yours to clear.
if /i "%INSTALL%"=="%WORK%\install\windows" if exist "%INSTALL%" rmdir /s /q "%INSTALL%"

rem Build
"%PYTHON%" "%SRC%\build_scripts\build_usd.py" ^
  --build-monolithic ^
  --onetbb ^
  --no-python ^
  --no-imaging ^
  --no-materialx ^
  --no-examples ^
  --no-tutorials ^
  --no-tools ^
  --no-docs ^
  --no-tests ^
  --src "%WORK%\deps-windows" ^
  --build "%WORK%\build-windows" ^
  "%INSTALL%" || exit /b 1

findstr /r /c:"#define PXR_[A-Z]*_VERSION " "%INSTALL%\include\pxr\pxr.h"
echo OpenUSD %OPENUSD_TAG% for Windows installed in %INSTALL%
