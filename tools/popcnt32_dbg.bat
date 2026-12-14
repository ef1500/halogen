@echo off
rem Batch script to clean, analyze, elaborate and run the popcnt32 testbench
rem Usage: run_tb.bat [width]      (default 32)

if "%~1"=="" (set W=32) else (set W=%~1)

rem Clean: --remove deletes compiled objects and the work library (work-obj08.cf)
ghdl --remove --std=08

rem Analyze, dependencies first
ghdl -a --std=08 tripress.vhdl    || goto :fail
ghdl -a --std=08 register.vhdl    || goto :fail
ghdl -a --std=08 popcnt32.vhdl    || goto :fail
ghdl -a --std=08 popcnt32_tb.vhdl || goto :fail

rem Elaborate and run
ghdl -e --std=08 popcnt32_tb || goto :fail
ghdl -r --std=08 popcnt32_tb -gW=%W% || goto :fail
exit /b 0

:fail
echo GHDL step failed.
exit /b 1