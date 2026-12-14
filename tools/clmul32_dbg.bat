rem Batch script to clean, analyze, elaborate and run the GHDL testbench
@echo off

rem Clean: --remove deletes compiled objects and the work library (work-obj08.cf)
ghdl --remove --std=08

rem Analyze, dependencies first
ghdl -a --std=08 xorpress.vhdl || goto :fail
ghdl -a --std=08 register.vhdl || goto :fail
ghdl -a --std=08 clmul32.vhdl || goto :fail
ghdl -a --std=08 clmul32_tb.vhdl || goto :fail

rem Elaborate and run
ghdl -e --std=08 clmul32_tb || goto :fail
ghdl -r --std=08 clmul32_tb || goto :fail
exit /b 0

:fail
echo GHDL step failed.
exit /b 1