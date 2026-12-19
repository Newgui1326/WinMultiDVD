Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$NL = [Environment]::NewLine
$Q  = [char]34

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -ArgumentList "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File $Q$PSCommandPath$Q" -Verb RunAs
    exit
}

$BaseDir = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$WorkDir = Join-Path $BaseDir "MultiDVD_Output"

$form = New-Object System.Windows.Forms.Form
$form.Text = "WinMultiDVD"
$form.Size = New-Object System.Drawing.Size(640, 465)
$form.StartPosition = "CenterScreen"; $form.FormBorderStyle = "FixedDialog"; $form.MaximizeBox = $false

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "원본 Windows ISO 파일을 선택하세요:"; $lbl.Location = New-Object System.Drawing.Point(20, 15); $lbl.AutoSize = $true
$form.Controls.Add($lbl)

$txt = New-Object System.Windows.Forms.TextBox
$txt.Location = New-Object System.Drawing.Point(20, 40); $txt.Size = New-Object System.Drawing.Size(490, 25); $txt.ReadOnly = $true
$form.Controls.Add($txt)

$btnB = New-Object System.Windows.Forms.Button
$btnB.Text = "찾아보기"; $btnB.Location = New-Object System.Drawing.Point(520, 38); $btnB.Size = New-Object System.Drawing.Size(85, 25)
$btnB.Add_Click({
    $ofd = New-Object System.Windows.Forms.OpenFileDialog; $ofd.Filter = "ISO (*.iso)|*.iso"
    if ($ofd.ShowDialog() -eq "OK") { $txt.Text = $ofd.FileName }
})
$form.Controls.Add($btnB)

$stLbl = New-Object System.Windows.Forms.Label
$stLbl.Text = "ISO 경로 : $WorkDir"; $stLbl.Location = New-Object System.Drawing.Point(20, 75); $stLbl.Size = New-Object System.Drawing.Size(585, 20)
$form.Controls.Add($stLbl)

$pBar = New-Object System.Windows.Forms.ProgressBar
$pBar.Location = New-Object System.Drawing.Point(20, 100); $pBar.Size = New-Object System.Drawing.Size(585, 22)
$form.Controls.Add($pBar)

$log = New-Object System.Windows.Forms.TextBox
$log.Location = New-Object System.Drawing.Point(20, 135); $log.Size = New-Object System.Drawing.Size(585, 235)
$log.Multiline = $true; $log.ScrollBars = "Vertical"; $log.ReadOnly = $true
$log.BackColor = [System.Drawing.Color]::FromArgb(18, 18, 18); $log.ForeColor = [System.Drawing.Color]::FromArgb(0, 255, 102)
$log.Font = New-Object System.Drawing.Font("Consolas", 9)
$log.Text = "[SYSTEM] 준비됨" + $NL
$form.Controls.Add($log)

$btnInfo = New-Object System.Windows.Forms.Button
$btnInfo.Text = "정보"
$btnInfo.Location = New-Object System.Drawing.Point(20, 386)
$btnInfo.Size = New-Object System.Drawing.Size(85, 25)
$btnInfo.Add_Click({
    $msg = "WinMultiDVD는 대용량 Windows 설치 ISO 이미지를 표준 DVD 규격에 맞게 여러 장으로 분할·패키징하는 유틸리티입니다." + $NL + $NL + "Windows는 미국 및 기타 국가에서 등록된 Microsoft Corporation의 등록상표이며, 본 프로젝트는 Microsoft와 무관한 오픈소스 도구입니다."
    [System.Windows.Forms.MessageBox]::Show($msg, "프로그램 정보", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information)
})
$form.Controls.Add($btnInfo)

$btnClose = New-Object System.Windows.Forms.Button
$btnClose.Text = "닫기"
$btnClose.Location = New-Object System.Drawing.Point(520, 386)
$btnClose.Size = New-Object System.Drawing.Size(85, 25)
$btnClose.Add_Click({
    if ($Sync.Running) {
        $ans = [System.Windows.Forms.MessageBox]::Show("현재 ISO 생성 작업이 진행 중입니다. 정말 종료하시겠습니까?", "종료 확인", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
        if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    }
    $form.Close()
})
$form.Controls.Add($btnClose)

$Sync = [hashtable]::Synchronized(@{
    Logs = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
    Status = "ISO 경로 : $WorkDir"
    Progress = 0
    Running = $false
    Done = $false
    ErrorMsg = ""
})

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 150
$timer.Add_Tick({
    while ($Sync.Logs.Count -gt 0) {
        $line = $Sync.Logs.Item(0)
        $Sync.Logs.RemoveAt(0)
        $log.AppendText($line + $NL)
        $log.SelectionStart = $log.Text.Length
        $log.ScrollToCaret()
    }
    $stLbl.Text = $Sync.Status
    if ($Sync.Progress -ge 0 -and $Sync.Progress -le 100) { $pBar.Value = $Sync.Progress }
    if ($Sync.Done) {
        $Sync.Done = $false
        $btnS.Enabled = $true
        $btnB.Enabled = $true
        if ($Sync.ErrorMsg) {
            [System.Windows.Forms.MessageBox]::Show($Sync.ErrorMsg, "오류")
        } else {
            [System.Windows.Forms.MessageBox]::Show("디스크를 다만들었습니다. MultiDVD_Output 폴더에서 ISO 파일을 확인하세요.", "완료")
        }
    }
})
$timer.Start()

$btnS = New-Object System.Windows.Forms.Button
$btnS.Text = "시작"
$btnS.Location = New-Object System.Drawing.Point(425, 386)
$btnS.Size = New-Object System.Drawing.Size(85, 25)

$btnS.Add_Click({
    if (-not $txt.Text -or $Sync.Running) { return }
    $IsoPath = $txt.Text
    $IsoSize = (Get-Item $IsoPath).Length
    $IsoSizeGB = [math]::Round($IsoSize / 1GB, 2)
    if ($IsoSize -le 4670000000) {
        $log.AppendText(("[INFO] 선택하신 ISO 용량({0} GB)은 표준 4.7GB DVD 1장에 그대로 들어갑니다." -f $IsoSizeGB) + $NL)
        [System.Windows.Forms.MessageBox]::Show(("선택하신 파일({0} GB)은 분할 없이 공DVD 1장에 그대로 구우시면 됩니다." -f $IsoSizeGB), "분할 불필요")
        return
    }

    $btnS.Enabled = $false; $btnB.Enabled = $false; $log.Clear()
    $Sync.Running = $true; $Sync.Done = $false; $Sync.ErrorMsg = ""; $Sync.Progress = 5

    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = "STA"
    $rs.ThreadOptions = "ReuseThread"
    $rs.Open()
    $rs.SessionStateProxy.SetVariable("Sync", $Sync)
    $rs.SessionStateProxy.SetVariable("IsoPath", $IsoPath)
    $rs.SessionStateProxy.SetVariable("IsoSizeGB", $IsoSizeGB)
    $rs.SessionStateProxy.SetVariable("WorkDir", $WorkDir)

    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    $ps.AddScript({
        $NL = [Environment]::NewLine
        function BLog($m) { [void]$Sync.Logs.Add($m) }

        Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
public class IsoWriter {
    [DllImport("shlwapi.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHCreateStreamOnFileEx(string pszFile, uint grfMode, uint dwAttributes, bool fCreate, IStream pstmTemplate, out IStream ppstm);
    public static void Save(object comStream, string path) {
        IStream src = (IStream)comStream; IStream dst;
        SHCreateStreamOnFileEx(path, 0x1002, 0x80, true, null, out dst);
        src.CopyTo(dst, long.MaxValue, IntPtr.Zero, IntPtr.Zero);
        dst.Commit(0);
        Marshal.ReleaseComObject(dst); Marshal.ReleaseComObject(src);
    }
    public static void InjectUefiBoot(string isoPath, string efisysPath) {
        if (!File.Exists(efisysPath)) return;
        byte[] efiBytes = File.ReadAllBytes(efisysPath);
        if (efiBytes.Length < 512) return;
        byte[] sig = new byte[512];
        Array.Copy(efiBytes, 0, sig, 0, 512);

        using (FileStream fs = new FileStream(isoPath, FileMode.Open, FileAccess.ReadWrite)) {
            uint efiLba = 0;
            byte[] buf = new byte[2048];
            long totalSectors = fs.Length / 2048;
            for (long s = 20; s < totalSectors; s++) {
                fs.Seek(s * 2048, SeekOrigin.Begin);
                if (fs.Read(buf, 0, 2048) < 512) break;
                bool match = true;
                for (int i = 0; i < 512; i++) {
                    if (buf[i] != sig[i]) { match = false; break; }
                }
                if (match) { efiLba = (uint)s; break; }
            }
            if (efiLba == 0) return;

            fs.Seek(17L * 2048, SeekOrigin.Begin);
            fs.Read(buf, 0, 2048);
            uint catLba = BitConverter.ToUInt32(buf, 71);

            byte[] cat = new byte[2048];
            fs.Seek((long)catLba * 2048, SeekOrigin.Begin);
            fs.Read(cat, 0, 2048);

            ushort efiSectors = (ushort)((efiBytes.Length + 2047) / 2048);
            cat[64] = 0x91;
            cat[65] = 0xEF;
            cat[66] = 0x01; cat[67] = 0x00;

            cat[96] = 0x88;
            cat[97] = 0x00;
            Array.Copy(BitConverter.GetBytes(efiSectors), 0, cat, 102, 2);
            Array.Copy(BitConverter.GetBytes(efiLba), 0, cat, 104, 4);

            fs.Seek((long)catLba * 2048, SeekOrigin.Begin);
            fs.Write(cat, 0, 2048);
        }
    }
}
"@

        function New-DualBootIso {
            param ([string]$Src, [string]$Out, [string]$Vol, [bool]$Boot = $false)
            $fsi = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
            $fsi.FileSystemsToCreate = 7
            $fsi.ChooseImageDefaultsForMediaType(12)
            $fsi.VolumeName = $Vol

            if ($Boot) {
                $biosBoot = Join-Path $Src "boot\etfsboot.com"
                if (Test-Path $biosBoot) {
                    $st1 = New-Object -ComObject ADODB.Stream
                    $st1.Open(); $st1.Type = 1; $st1.LoadFromFile($biosBoot)
                    $bo1 = New-Object -ComObject IMAPI2FS.BootOptions
                    $bo1.PlatformId = 0
                    $bo1.AssignBootImage($st1)
                    $fsi.BootImageOptions = $bo1
                }
            }

            $fsi.Root.AddTree($Src, $false)
            $res = $fsi.CreateResultImage()
            [IsoWriter]::Save($res.ImageStream, $Out)
            [System.Runtime.InteropServices.Marshal]::ReleaseComObject($res) | Out-Null
            [System.Runtime.InteropServices.Marshal]::ReleaseComObject($fsi) | Out-Null
            [System.GC]::Collect()

            if ($Boot) {
                $uefiBoot = Join-Path $Src "efi\microsoft\boot\efisys.bin"
[IsoWriter]::InjectUefiBoot($Out, $uefiBoot)
}
}
try {
$Sync.Status = "[0/5] 기존 임시 파일 초기화 청소 중... 잠시만 기다려 주세요."
BLog "[INIT] 기존 작업 폴더 및 마운트 잔여물을 정리중입니다."
if (Test-Path "$WorkDir\Mount") {
dism.exe /Unmount-Image /MountDir:"$WorkDir\Mount" /Discard | Out-Null
dism.exe /Cleanup-Wim | Out-Null
}
if (Test-Path $WorkDir) { Remove-Item $WorkDir -Recurse -Force }
$Ext = "$WorkDir\Extract"; $Mnt = "$WorkDir\Mount"
New-Item -ItemType Directory -Path $Ext, $Mnt -Force | Out-Null
$Sync.Status = "[1/5] ISO를 추출 중입니다."; $Sync.Progress = 15
BLog ("[STEP 1] ISO를 마운트후 복사중입니다. ({0} GB) -> {1}" -f $IsoSizeGB, $Ext)
$m = Mount-DiskImage -ImagePath $IsoPath -PassThru
$drv = ($m | Get-Volume).DriveLetter + ":"
robocopy "$drv" "$Ext" /E /NJH /NJS /NP | ForEach-Object { if ($PSItem) { BLog ("  " + $PSItem) } }
Dismount-DiskImage -ImagePath $IsoPath | Out-Null
Get-ChildItem $Ext -Recurse -File | ForEach-Object { $PSItem.IsReadOnly = $false }
$Sync.Progress = 35
$Sync.Status = "[2/5] 이미지를 최적 용량으로 분할 중입니다."; $Sync.Progress = 45
BLog "[STEP 2] install.esd / install.wim 확인 및 최적 분할을 계산 중입니다."
$wim = "$Ext\sources\install.wim"; $esd = "$Ext\sources\install.esd"; $swm = "$Ext\sources\install.swm"
if ((Test-Path $esd) -and (-not (Test-Path $wim))) {
Get-WindowsImage -ImagePath $esd | ForEach-Object {
$idx = $PSItem.ImageIndex
BLog (" -> Index {0} 추출 중입니다." -f $idx)
dism.exe /Export-Image /SourceImageFile:"$esd" /SourceIndex:$idx /DestinationImageFile:"$wim" /Compress:max | ForEach-Object { if ($PSItem) { BLog ("  " + $PSItem) } }
}
Remove-Item $esd -Force
}
$WimSizeMB = [math]::Ceiling((Get-Item $wim).Length / 1MB)
$SplitMB = 3750
if ($WimSizeMB -le 7900) {
$HalfMB = [math]::Ceiling($WimSizeMB / 2) + 50
if ($HalfMB -le 3750) { $SplitMB = $HalfMB }
}
BLog (" -> WIM 총 용량: {0} MB / 디스크당 최적 분할 크기: {1} MB" -f $WimSizeMB, $SplitMB)
dism.exe /Split-Image /ImageFile:"$wim" /SWMFile:"$swm" /FileSize:$SplitMB | ForEach-Object { if ($PSItem) { BLog ("  " + $PSItem) } }
Remove-Item $wim -Force
$SwmFiles = @(Get-ChildItem "$Ext\sources\install*.swm" | Sort-Object Name)
$TotalDiscs = $SwmFiles.Count
BLog (" -> 총 {0} 장의 디스크 구성이 감지되었습니다." -f $TotalDiscs)
$Sync.Progress = 65
if ($TotalDiscs -le 1) {
BLog "[INFO] 1장 분량이므로 순정 듀얼 부트 DVD1.iso만 생성합니다."
$Sync.Status = "[4/5] 단일 DVD1.iso 생성 중..."
New-DualBootIso $Ext "$WorkDir\DVD1.iso" "WIN_DVD1" $true
Remove-Item "$WorkDir\Extract", "$WorkDir\Mount" -Recurse -Force -ErrorAction SilentlyContinue
$Sync.Progress = 100
$Sync.Status = "[5/5] 완료! DVD 1장 분량으로 생성됨"
return
}
$Sync.Status = "[3/5] 부팅 이미지를 수정중입니다."
BLog ("[STEP 3] boot.wim을 패치중입니다.")
dism.exe /Mount-Image /ImageFile:"$Ext\sources\boot.wim" /Index:2 /MountDir:"$Mnt" | ForEach-Object { if ($PSItem) { BLog ("  " + $PSItem) } }
$IniContent = "[LaunchApps]" + $NL + "%SYSTEMDRIVE%\Windows\System32\cmd.exe, /c %SYSTEMDRIVE%\Windows\System32\Loader.bat"
Set-Content "$Mnt\Windows\System32\winpeshl.ini" $IniContent -Encoding ASCII
$OemDir = [System.IO.Path]::Combine($Ext, 'sources', '$OEM$', '$$', 'Setup', 'Scripts')
[System.IO.Directory]::CreateDirectory($OemDir) | Out-Null
$CleanCmd = '@echo off' + $NL + 'reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce" /v "CleanWinTemp" /t REG_SZ /d "cmd.exe /c rmdir /s /q C:\Win_Temp" /f'
$CmdFile = [System.IO.Path]::Combine($OemDir, 'SetupComplete.cmd')
[System.IO.File]::WriteAllText($CmdFile, $CleanCmd, [System.Text.Encoding]::ASCII)
$bat = @(
'@echo off',
'if "%1"=="RUN" goto :MAIN',
'reg add HKCU\Console /v QuickEdit /t REG_DWORD /d 0 /f > nul 2>&1',
'start "" /wait cmd.exe /c "%~f0" RUN',
'exit',
':MAIN',
'title WinMultiDVD ',
'color 1F',
'cls',
'set DVD=',
'for %%d in (D E F G H I J K L M N O P Q R S T U V W Y Z) do if exist %%d:\sources\install.swm set DVD=%%d:',
'set TGT=',
'for /f "tokens=3" %%v in (''echo list volume ^| diskpart ^| find /i "Partition"'') do (',
'    if not "%%v"=="" if not "%%v"=="X" if not exist %%v:\sources\install.swm (',
'        set TGT=%%v:',
'        goto :CP',
'    )',
')',
'echo 새 내장 디스크가 감지됐습니다. 부팅 모드(UEFI/BIOS) 확인 후 파티션을 자동으로 생성 하고있습니다.',
'wpeutil UpdateBootInfo > nul 2>&1',
'reg query HKLM\System\CurrentControlSet\Control /v PEFirmwareType | find "0x2" > nul',
'if %errorlevel%==0 (',
'    echo  -> UEFI 모드가 감지되었습니다. GPT 파티션 구조를 생성 중입니다.',
'    (echo select disk 0&echo clean&echo convert gpt&echo create partition efi size=200&echo format quick fs=fat32&echo create partition msr size=16&echo create partition primary&echo format quick fs=ntfs&echo assign letter=C&echo exit) > X:\dp.txt',
') else (',
'    echo  -> Legacy BIOS 모드가 감지됐습니다. MBR 파티션 구조를 생성하고 있습니다.',
'    (echo select disk 0&echo clean&echo create partition primary&echo format quick fs=ntfs&echo assign letter=C&echo active&echo exit) > X:\dp.txt',
')',
'diskpart /s X:\dp.txt > nul',
'set TGT=C:',
':CP',
("echo [1/{0}] DVD 1번 파일을 %TGT%\Win_Temp 로 복사 중입니다." -f $TotalDiscs),
'mkdir %TGT%\Win_Temp > nul 2>&1',
'robocopy %DVD%\ %TGT%\Win_Temp /E /NDL /NJH /NJS'
)
for ($n = 2; $n -le $TotalDiscs; $n++) {
$prev = $n - 1
$bat += @(
'cls',
'echo ============================================================================',
("echo   디스크 교체를 대기중입니다. DVD {0}번 복사가 완료되었습니다." -f $prev),
("echo   기존 디스크를 빼고 [DVD {0} 번]을 삽입하면 자동으로 다음 단계로 넘어갑니다." -f $n),
'echo ============================================================================',
(":WAIT{0}" -f $n),
("set DVD{0}=" -f $n),
("for %%d in (D E F G H I J K L M N O P Q R S T U V W Y Z) do if exist %%d:\sources\install{0}.swm set DVD{0}=%%d:" -f $n),
('if "%DVD{0}%"=="" (ping -n 2 127.0.0.1 > nul & goto :WAIT{0})' -f $n),
'echo.',
("echo [디스크를 감지했습니다. DVD {0} 번(install{0}.swm) 복사를 시작합니다." -f $n),
('robocopy %DVD{0}%\sources %TGT%\Win_Temp\sources install{0}.swm /NDL /NJH /NJS' -f $n)
)
}
$bat += @(
'cls',
'echo ============================================================================',
'echo   설치준비가 완료되었습니다. 파티션 선택 화면에서 %TGT% 드라이브를',
'echo   절대 [포맷]하거나 [삭제]하지 말고 바로 [다음]을 누르세요',
'echo ============================================================================',
'ping -n 4 127.0.0.1 > nul',
'%TGT%\Win_Temp\setup.exe'
)
Set-Content "$Mnt\Windows\System32\Loader.bat" ($bat -join $NL) -Encoding Default
dism.exe /Unmount-Image /MountDir:"$Mnt" /Commit | ForEach-Object { if ($PSItem) { BLog ("  " + $PSItem) } }
$Sync.Progress = 80
$Sync.Status = ("[4/5] 총 {0} 장의 ISO를 생성 중입니다." -f $TotalDiscs)
BLog ("[STEP 4] DVD1.iso ~ DVD{0}.iso 패키징 중입니다." -f $TotalDiscs)
for ($n = 2; $n -le $TotalDiscs; $n++) {
$DiscDir = Join-Path $WorkDir ("Disc" + $n)
$DiscSrc = Join-Path $DiscDir "sources"
New-Item -ItemType Directory $DiscSrc -Force | Out-Null
Move-Item ("$Ext\sources\install{0}.swm" -f $n) ($DiscSrc + "")
BLog (" -> DVD{0}.iso 생성 중..." -f $n)
New-DualBootIso $DiscDir (Join-Path $WorkDir ("DVD{0}.iso" -f $n)) ("WIN_DVD{0}" -f $n) $false
}
BLog " -> DVD1.iso 생성 중..."
New-DualBootIso $Ext (Join-Path $WorkDir "DVD1.iso") "WIN_DVD1" $true
BLog "[CLEAN] 임시 작업 폴더 정리 중..."
Remove-Item "$WorkDir\Extract", "$WorkDir\Mount", "$WorkDir\Disc*" -Recurse -Force -ErrorAction SilentlyContinue
$Sync.Progress = 100
$Sync.Status = "[5/5] 디스크를 다만들었습니다. $WorkDir 을 확인하세요."
BLog ("[SUCCESS] 총 {0} 장의 ISO를 만들었습니다." -f $TotalDiscs)
} catch {
$Sync.ErrorMsg = $PSItem.Exception.Message
BLog ("[ERROR] " + $Sync.ErrorMsg)
} finally {
if ($IsoPath) { Dismount-DiskImage -ImagePath $IsoPath -ErrorAction SilentlyContinue | Out-Null }
$Sync.Running = $false
$Sync.Done = $true
$ps.Dispose()
$rs.Close()
$rs.Dispose()
}
}) | Out-Null
[void]$ps.BeginInvoke()
})
$form.Controls.Add($btnS)
$form.ShowDialog()