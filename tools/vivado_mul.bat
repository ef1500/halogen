rem Run vivado on frieren
@echo off
setlocal
set HOST=frieren
set RDIR=mul32_build
rem If vivado is not on the PATH over ssh, put the lab's settings script here, e.g.
rem set VSET=source /tools/Xilinx/Vivado/2024.2/settings64.sh ^&^&
set VSET=source /opt/Xilinx/2026.1/Vivado/settings64.sh ^&^&

ssh %HOST% "mkdir -p %RDIR%/out"
scp ../src/register.vhdl ../src/mul32.vhdl ../src/mul32_ooc.xdc ../tcl/buildproj_mul.tcl %HOST%:%RDIR%/
ssh %HOST% "bash -lc 'cd %RDIR% && %VSET% vivado -mode batch -source buildproj_mul.tcl -nojournal -log out/vivado.log'"

if not exist out mkdir out
scp %HOST%:%RDIR%/out/*.rpt %HOST%:%RDIR%/out/vivado.log out\
type out\fmax.rpt
endlocal
