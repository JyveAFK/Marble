@echo off
rem Runs the project's checks (tools\run_checks.gd) and prints a summary to paste back.
rem Drag the Godot .exe onto this file, or run: tools\run_checks.bat [path to Godot] [--full]
rem Without a path it uses the GODOT environment variable, then "godot" on the PATH.
setlocal
set "EXE=%GODOT%"
set "OPTS=%*"
set "FIRST=%~1"
if not defined FIRST goto find
if "%FIRST:~0,2%"=="--" goto find
set "EXE=%~f1"
set "OPTS=%~2 %~3"
:find
if defined EXE goto check
for /f "delims=" %%G in ('where godot 2^>nul') do if not defined EXE set "EXE=%%G"
:check
if not defined EXE goto missing
if not exist "%EXE%" goto missing
cd /d "%~dp0.."
if not exist "build\checks" mkdir "build\checks"
set "SUMMARY=build\checks\summary.txt"
if exist "%SUMMARY%" del "%SUMMARY%"
echo Running the checks. This takes a minute or two, and the summary appears here.
"%EXE%" --headless --path . -s res://tools/run_checks.gd -- %OPTS% > "build\checks\all.log" 2>&1
set "CODE=%ERRORLEVEL%"
echo.
if exist "%SUMMARY%" (type "%SUMMARY%") else (echo The checks did not finish. See build\checks\all.log)
pause
exit /b %CODE%
:missing
echo Can't find Godot. Drag the Godot .exe onto this file.
pause
exit /b 1
