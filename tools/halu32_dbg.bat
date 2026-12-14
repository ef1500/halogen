@echo off
rem Batch script to clean, analyze, elaborate and run the halu32 testbench
rem Usage: run_halu.bat [clmul_latency]      (default 5)
rem Uses the precompiled Xilinx libraries in xilinx_libs\unisim and xilinx_libs\unimacro

if "%~1"=="" (set LCLM=5) else (set LCLM=%~1)

set XLIBS=-Pxilinx_libs -Pxilinx_libs\unisim -Pxilinx_libs\unimacro
set FLAGS=--std=08 -fsynopsys -frelaxed %XLIBS%

rem Clean: --remove deletes compiled objects and the work library (work-obj08.cf)
ghdl --remove --std=08

rem Analyze, dependencies first
ghdl -a %FLAGS% ../src/register.vhdl   || goto :fail
ghdl -a %FLAGS% ../src/xorpress.vhdl   || goto :fail
ghdl -a %FLAGS% ../src/clmul32.vhdl    || goto :fail
ghdl -a %FLAGS% ../src/popcnt32.vhdl   || goto :fail
ghdl -a %FLAGS% ../src/mul32.vhdl      || goto :fail
ghdl -a %FLAGS% ../src/halu32.vhdl     || goto :fail
ghdl -a %FLAGS% ../src/halu32_tb.vhdl  || goto :fail

rem Elaborate and run
ghdl -e %FLAGS% halu32_tb || goto :fail
ghdl -r %FLAGS% halu32_tb -gLAT_CLMUL=%LCLM% || goto :fail
exit /b 0

:fail
echo GHDL step failed.
exit /b 1