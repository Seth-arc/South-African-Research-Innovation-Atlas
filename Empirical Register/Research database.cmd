@echo off
setlocal
cd /d "%~dp0Database" || exit /b 1
:main
echo.
echo   EMPIRICAL RESEARCH DATABASE   /   R01 to R11
echo.
echo   1   Show database status
echo   2   Search canonical sources
echo   3   Validate saved Working register without importing
echo   4   Import new rows from saved Working register
echo   5   Make a database snapshot
echo   6   Check database integrity
echo   7   Exit
echo.
choice /c 1234567 /n /m "Choose an option [1-7] "
if errorlevel 7 exit /b 0
if errorlevel 6 goto check
if errorlevel 5 goto backup
if errorlevel 4 goto import
if errorlevel 3 goto validate
if errorlevel 2 goto search
if errorlevel 1 goto status
exit /b 1
:check
py -3.11 -B research.py check
goto main
:backup
py -3.11 -B research.py backup
goto main
:import
py -3.11 -B research.py import
goto main
:validate
py -3.11 -B research.py validate
goto main
:search
py -3.11 -B research.py search
goto main
:status
py -3.11 -B research.py status
goto main
