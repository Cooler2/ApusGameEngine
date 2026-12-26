@echo off
REM ============================================================================
REM test.bat - Compile and run Pascal tests with FPC or Delphi (32-bit and 64-bit)
REM ============================================================================
REM
REM Usage:
REM   test.bat              - compile and run TestCore.dpr (default)
REM   test.bat Types delphi - dcc64 and dcc32 on PATH (run rsvars.bat first)
REM   test.bat TestStrings  - compile and run TestStrings.dpr
REM   test.bat GfxFormats -dWEBP 64only - optional define and x64-only runtime
REM
REM Output:
REM   test_results_64.txt - 64-bit compilation and test results
REM   test_results_32.txt - 32-bit compilation and test results
REM
REM Requirements:
REM   - FPC 3.2.2 installed at g:\lazarus\fpc\3.2.2\
REM
REM ============================================================================
setlocal
cd /d "%~dp0"
set FPC32=ppc386.exe
set FPC64=fpc.exe
set FLAGS=-MDelphi -Sd -Sa -RIntel -Fu.. -Ct -Cr -CR -dTIME_OVERRIDE %2
if /I "%~2"=="delphi" (
  set FLAGS=-B -Q -$C+ -$R+ -DTIME_OVERRIDE;LODEPNG -NSSystem;Winapi;System.Win;Data;Xml;Vcl -U..;..\extra
)
set FAILED=0
set LOG64=test_results_64.txt
set LOG32=test_results_32.txt

REM Capture current git revision for result headers (+dirty if uncommitted changes)
set REV=unknown
for /f "delims=" %%i in ('git rev-parse --short HEAD 2^>nul') do set REV=%%i
for /f "delims=" %%i in ('git status --porcelain 2^>nul') do set REV=%REV%+dirty

if "%1"=="" (
  set TEST=TestCore
) else (
  set TEST=%~1
  if not exist "%~1.dpr" set TEST=Test%~1
)

REM BuildTest links the FreeType bindings for both platforms.
if /I "%TEST%"=="BuildTest" (
  set "PATH=%~dp0..\..\bin64;%~dp0..\..\bin;%PATH%"
  if /I not "%~2"=="delphi" set "FLAGS=%FLAGS% -Fu..\extra"
)

REM Delete old results and stale .ppu/.o from Base/ (left by IDE)
del /q %LOG64% 2>nul
del /q %LOG32% 2>nul
del /q ..\*.ppu ..\*.o 2>nul

REM === 64-bit ===
echo Testing %TEST% (64-bit) - %date% %time% > %LOG64%
echo Revision: %REV%  Flags: %FLAGS% >> %LOG64%
echo. >> %LOG64%
echo === Compiling === >> %LOG64%
REM Clean 64-bit output directory
if exist out64 rmdir /s /q out64 2>nul
mkdir out64 2>nul
mkdir bin64 2>nul
if /I "%~2"=="delphi" (
  dcc64.exe %FLAGS% -N0out64 -Ebin64 %TEST%.dpr >> %LOG64% 2>&1
) else (
  %FPC64% %FLAGS% -FU"out64" -FE"bin64" %TEST%.dpr >> %LOG64% 2>&1
)
if errorlevel 1 (
  set FAILED=1
  echo COMPILE FAILED >> %LOG64%
  goto compile32
)
echo. >> %LOG64%
echo === Running === >> %LOG64%
bin64\%TEST%.exe %REV% >> %LOG64% 2>&1
echo Exit code: %errorlevel% >> %LOG64%
if not "%errorlevel%"=="0" set FAILED=1

:compile32
if /I "%3"=="64only" (
  echo 32-bit run SKIPPED - 64only > %LOG32%
  goto done
)
REM === 32-bit ===
echo Testing %TEST% (32-bit) - %date% %time% > %LOG32%
echo Revision: %REV%  Flags: %FLAGS% >> %LOG32%
echo. >> %LOG32%
echo === Compiling === >> %LOG32%
REM Clean 32-bit output directory
if exist out32 rmdir /s /q out32 2>nul
mkdir out32 2>nul
mkdir bin32 2>nul
if /I "%~2"=="delphi" (
  dcc32.exe %FLAGS% -N0out32 -Ebin32 %TEST%.dpr >> %LOG32% 2>&1
) else (
  %FPC32% %FLAGS% -FU"out32" -FE"bin32" %TEST%.dpr >> %LOG32% 2>&1
)
if errorlevel 1 (
  set FAILED=1
  echo COMPILE FAILED >> %LOG32%
  goto done
)
echo. >> %LOG32%
echo === Running === >> %LOG32%
bin32\%TEST%.exe %REV% >> %LOG32% 2>&1
echo Exit code: %errorlevel% >> %LOG32%
if not "%errorlevel%"=="0" set FAILED=1

:done
echo.
echo === 64-bit results ===
type %LOG64%
echo.
echo === 32-bit results ===
type %LOG32%
exit /b %FAILED%
