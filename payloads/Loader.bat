@echo off
setlocal enabledelayedexpansion
chcp 949 >nul
if "%~1"=="RUN" goto :MAIN
reg add HKCU\Console /v QuickEdit /t REG_DWORD /d 0 /f >nul 2>&1
reg add HKCU\Console /v InsertMode /t REG_DWORD /d 1 /f >nul 2>&1
start "" /wait cmd.exe /c ""%~f0" RUN"
exit /b

:MAIN
title WinMultiDVD v1.5.1
color 1F
cls
rem 임시 공간 최소 여유: 10GB
set "NEED=10737418240"
set "DVD_LTR="
for %%d in (C D E F G H I J K L M N O P Q R S T U V Y Z) do if exist "%%d:\sources\install.swm" set "DVD_LTR=%%d"
if not defined DVD_LTR (
    echo [오류] 설치 DVD 1번을 넣은 뒤 아무 키나 누르세요.
    pause >nul
    goto :MAIN
)
>X:\ld.txt echo list disk
diskpart /s X:\ld.txt
set "ANS="
set /p ANS="디스크를 새로 초기화할까요? 기존 데이터가 있으면 N (Y/N) : "
if /i "!ANS!"=="Y" goto :DO_INIT
if /i "!ANS!"=="N" goto :SELECT_PART
goto :MAIN

:DO_INIT
set "D_NUM="
set /p D_NUM="초기화할 디스크 번호 (취소: R) : "
if not defined D_NUM goto :DO_INIT
if /i "!D_NUM!"=="R" goto :MAIN
set "OK="
for /l %%N in (0,1,15) do if "!D_NUM!"=="%%N" set "OK=1"
if not defined OK goto :DO_INIT
set "ANS="
set /p ANS="디스크 !D_NUM! 의 모든 데이터가 삭제됩니다. 계속할까요? (Y/N) : "
if /i not "!ANS!"=="Y" goto :MAIN
call :FREE_W
if exist W:\ goto :W_BUSY
wpeutil UpdateBootInfo >nul 2>&1
set "UEFI="
reg query HKLM\System\CurrentControlSet\Control /v PEFirmwareType 2>nul | find "0x2" >nul && set "UEFI=1"
>X:\dp.txt echo select disk !D_NUM!
>>X:\dp.txt echo clean
if defined UEFI (
    >>X:\dp.txt echo convert gpt
    >>X:\dp.txt echo create partition efi size=300
    >>X:\dp.txt echo format quick fs=fat32
    >>X:\dp.txt echo create partition msr size=16
    >>X:\dp.txt echo create partition primary
    >>X:\dp.txt echo format quick fs=ntfs
) else (
    >>X:\dp.txt echo convert mbr noerr
    >>X:\dp.txt echo create partition primary
    >>X:\dp.txt echo format quick fs=ntfs
    >>X:\dp.txt echo active
)
>>X:\dp.txt echo assign letter=W
diskpart /s X:\dp.txt
if errorlevel 1 goto :INIT_FAIL
if not exist W:\ goto :INIT_FAIL
goto :CHECK_SPACE

:INIT_FAIL
echo [오류] 디스크 초기화에 실패했습니다.
pause
goto :MAIN

:W_BUSY
echo [오류] W 드라이브 문자를 해제할 수 없습니다.
pause
goto :MAIN

:SELECT_PART
cls
>X:\lv.txt echo list volume
diskpart /s X:\lv.txt >X:\lv_out.txt
type X:\lv_out.txt
set "V_NUM="
set /p V_NUM="임시 폴더를 만들 NTFS 볼륨 번호 (처음으로: R) : "
if not defined V_NUM goto :SELECT_PART
if /i "!V_NUM!"=="R" goto :MAIN
set "OK="
for /l %%N in (0,1,99) do if "!V_NUM!"=="%%N" set "OK=1"
if not defined OK goto :SELECT_PART
rem 문자를 바꾸기 전에 NTFS인지 먼저 확인
set "REST="
for /f "tokens=2,*" %%a in (X:\lv_out.txt) do if "%%a"=="!V_NUM!" set "REST=%%b"
if not defined REST goto :SELECT_PART
if "!REST:NTFS=!"=="!REST!" (
    echo [오류] NTFS 볼륨이 아닙니다. 이 볼륨은 변경하지 않았습니다.
    pause
    goto :SELECT_PART
)
call :FREE_W
if exist W:\ goto :W_BUSY
>X:\as.txt echo select volume !V_NUM!
>>X:\as.txt echo assign letter=W
diskpart /s X:\as.txt >nul
if not exist W:\ (
    echo [오류] 이 볼륨에는 드라이브 문자를 할당할 수 없습니다.
    pause
    goto :SELECT_PART
)
fsutil fsinfo volumeinfo W: 2>nul | find "NTFS" >nul
if not errorlevel 1 goto :CHECK_SPACE
echo [오류] NTFS 볼륨이 아닙니다.
if exist W:\sources\install.swm (
    >X:\rem.txt echo select volume W
    >>X:\rem.txt echo assign letter=!DVD_LTR!
    diskpart /s X:\rem.txt >nul
) else (
    call :FREE_W
)
pause
goto :SELECT_PART

:CHECK_SPACE
if not exist W:\Win_Temp goto :SPACE
echo 이전 임시 폴더를 삭제합니다...
rmdir /s /q W:\Win_Temp
if exist W:\Win_Temp (
    echo [오류] 이전 임시 폴더를 삭제하지 못했습니다.
    pause
    goto :MAIN
)

:SPACE
fsutil file createnew W:\space.tmp %NEED% >nul 2>&1
if errorlevel 1 (
    echo [오류] 여유 공간이 부족하거나 쓸 수 없는 볼륨입니다.
    pause
    goto :MAIN
)
del W:\space.tmp

:COPY_FIRST
echo [1단계] DVD 1번을 W:\Win_Temp 로 복사합니다...
robocopy !DVD_LTR!:\ W:\Win_Temp /E /A-:R /R:3 /W:5 /NDL /NJH /NJS
if errorlevel 8 (
    echo [오류] 복사 실패. 디스크를 확인한 뒤 아무 키나 누르면 다시 시도합니다.
    pause >nul
    goto :COPY_FIRST
)
>W:\Win_Temp\winmultidvd.tag echo 1
if exist W:\Win_Temp\sources\LAST_DISC.TAG goto :START_SETUP
set "DISC_NUM=2"

:NEXT_DISC
set "SWM=install!DISC_NUM!.swm"
cls
echo DVD !DISC_NUM!번을 넣어 주세요. 자동으로 감지합니다.

:WAIT_DISC
set "L="
for %%d in (C D E F G H I J K L M N O P Q R S T U V Y Z) do if exist "%%d:\sources\!SWM!" set "L=%%d"
if not defined L (
    ping -n 3 127.0.0.1 >nul
    goto :WAIT_DISC
)
robocopy !L!:\sources W:\Win_Temp\sources !SWM! /A-:R /R:3 /W:5 /NDL /NJH /NJS
if errorlevel 8 (
    echo [오류] 복사 실패. 디스크를 확인한 뒤 아무 키나 누르면 다시 시도합니다.
    pause >nul
    goto :WAIT_DISC
)
if exist "!L!:\sources\LAST_DISC.TAG" goto :START_SETUP
set /a DISC_NUM+=1
goto :NEXT_DISC

:START_SETUP
cls
if not exist W:\Win_Temp\sources\setup.exe (
    echo [오류] setup.exe 가 없습니다.
    pause
    exit /b 1
)
echo 임시 파일이 있는 파티션은 절대 포맷하거나 삭제하지 마세요.
pause
cd /d W:\Win_Temp\sources
start "" /wait setup.exe
pause
exit /b

:FREE_W
>X:\unw.txt echo select volume W
>>X:\unw.txt echo remove letter=W noerr
diskpart /s X:\unw.txt >nul 2>&1
exit /b
