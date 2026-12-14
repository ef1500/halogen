rem Run vivado on frieren
rem Usage: build_halu.bat [clmul_latency]      (default 5, must match clmul32)
@echo off
setlocal
set HOST=frieren
set RDIR=halu32_build
if "%~1"=="" (set LCLM=5) else (set LCLM=%~1)
rem If vivado is not on the PATH over ssh, put the lab's settings script here, e.g.
rem set VSET=source /tools/Xilinx/Vivado/2024.2/settings64.sh ^&^&
set VSET=source /opt/Xilinx/2026.1/Vivado/settings64.sh ^&^&

ssh %HOST% "mkdir -p %RDIR%/out"
scp ../src/register.vhdl ../src/xorpress.vhdl ../src/clmul32.vhdl ../src/popcnt32.vhdl ../src/mul32.vhdl ../src/halu32.vhdl ../src/halu32_ooc.xdc ../tcl/buildproj_halu.tcl %HOST%:%RDIR%/
ssh %HOST% "bash -lc 'cd %RDIR% && %VSET% vivado -mode batch -source buildproj_halu.tcl -nojournal -log out/vivado.log -tclargs %LCLM%'"

if not exist out mkdir out
scp %HOST%:%RDIR%/out/*.rpt %HOST%:%RDIR%/out/vivado.log out\
type out\fmax.rpt
endlocal