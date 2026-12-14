@echo off
rem Batch script to clean, analyze, elaborate and run the mul32 testbench
rem Uses the precompiled Xilinx libraries in xilinx_libs\unisim and xilinx_libs\unimacro

set XLIBS=-Pxilinx_libs -Pxilinx_libs\unisim -Pxilinx_libs\unimacro
set FLAGS=--std=08 -fsynopsys -frelaxed %XLIBS%

rem Clean: --remove deletes compiled objects and the work library (work-obj08.cf)
ghdl --remove --std=08

rem Analyze, dependencies first
ghdl -a %FLAGS% register.vhdl  || goto :fail
ghdl -a %FLAGS% mul32.vhdl     || goto :fail
ghdl -a %FLAGS% mul32_tb.vhdl  || goto :fail

rem Elaborate and run
ghdl -e %FLAGS% mul32_tb || goto :fail
ghdl -r %FLAGS% mul32_tb || goto :fail
exit /b 0

:fail
echo GHDL step failed.
exit /b 1