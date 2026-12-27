@echo off
rem Compiles the FPGA design and writes paper_numbers.txt (Quartus II 13.1).
cd /d "%~dp0"
set "Q=quartus_sh"
if exist "C:\altera\13.1\quartus\bin\quartus_sh.exe" set "Q=C:\altera\13.1\quartus\bin\quartus_sh.exe"
if exist "C:\altera\13.1\quartus\bin64\quartus_sh.exe" set "Q=C:\altera\13.1\quartus\bin64\quartus_sh.exe"
"%Q%" -t compile.tcl
echo.
if exist paper_numbers.txt (echo Done: paper_numbers.txt) else (echo Compilation failed. See the messages above.)
pause
