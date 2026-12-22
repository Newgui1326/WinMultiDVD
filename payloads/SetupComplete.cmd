@echo off
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce" /v "CleanWinTemp" /t REG_SZ /d "cmd.exe /c for %%d in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do if exist %%d:\Win_Temp rmdir /s /q %%d:\Win_Temp" /f
