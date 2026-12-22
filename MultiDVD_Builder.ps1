Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}

$NL = [Environment]::NewLine
$BaseDir = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$WorkDir = Join-Path $BaseDir "MultiDVD_Work"

$Sync = [hashtable]::Synchronized(@{
    Logs = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
    Status = "ISO 저장 위치 : $BaseDir"; Progress = 0; Running = $false; Done = $false; ErrorMsg = ""; Discs = 0; Cancel = $false
})

function New-Control($type, $text, $x, $y, $w, $h) {
    $c = New-Object "System.Windows.Forms.$type"
    $c.Text = $text
    $c.Location = New-Object System.Drawing.Point($x, $y)
    $c.Size = New-Object System.Drawing.Size($w, $h)
    $form.Controls.Add($c)
    return $c
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "WinMultiDVD v1.5.1"
$form.Size = New-Object System.Drawing.Size(640, 465)
$form.StartPosition = "CenterScreen"; $form.FormBorderStyle = "FixedDialog"; $form.MaximizeBox = $false

$null = New-Control Label "원본 Windows ISO 파일을 선택하세요:" 20 15 585 20
$txt = New-Control TextBox "" 20 40 490 25
$txt.ReadOnly = $true
$btnB = New-Control Button "찾아보기" 520 38 85 25
$stLbl = New-Control Label $Sync.Status 20 75 585 20
$pBar = New-Control ProgressBar "" 20 100 585 22
$log = New-Control TextBox "" 20 135 585 235
$log.Multiline = $true; $log.ScrollBars = "Vertical"; $log.ReadOnly = $true
$log.BackColor = [System.Drawing.Color]::FromArgb(18, 18, 18)
$log.ForeColor = [System.Drawing.Color]::FromArgb(0, 255, 102)
$log.Font = New-Object System.Drawing.Font("Consolas", 9)
$log.Text = "[SYSTEM] 준비됨 (v1.5.1)$NL"
$btnInfo = New-Control Button "정보" 20 386 85 25
$btnS = New-Control Button "시작" 425 386 85 25
$btnClean = New-Control Button "기존 DVD 청소" 115 386 110 25
$btnClose = New-Control Button "닫기" 520 386 85 25

$btnB.Add_Click({
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Filter = "ISO (*.iso)|*.iso"
    if ($ofd.ShowDialog() -eq "OK") { $txt.Text = $ofd.FileName }
})

$btnInfo.Add_Click({
    $msg = "WinMultiDVD v1.5.1$NL대용량 Windows 설치 ISO를 여러 장의 DVD용 ISO로 분할합니다.$NL$NL" +
           "Windows는 Microsoft Corporation의 등록상표이며, 본 프로젝트는 Microsoft와 무관한 오픈소스 도구입니다."
    [void][System.Windows.Forms.MessageBox]::Show($msg, "프로그램 정보")
})

$btnClose.Add_Click({ $form.Close() })

$btnClean.Add_Click({
    $files = @(Get-ChildItem -LiteralPath $BaseDir -File | Where-Object { $_.Extension -eq ".iso" })
    if (-not $files) {
        [void][System.Windows.Forms.MessageBox]::Show("지울 ISO 파일이 없습니다.", "청소")
        return
    }
    $list = ($files | ForEach-Object { $_.Name }) -join $NL
    $ans = [System.Windows.Forms.MessageBox]::Show("이 폴더의 모든 ISO를 삭제할까요? 원본 ISO도 포함됩니다.$NL$NL$list", "기존 DVD 청소", "YesNo", "Warning")
    if ($ans -ne "Yes") { return }
    foreach ($f in $files) {
        try { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop; $log.AppendText("[청소] 삭제: $($f.Name)$NL") }
        catch { $log.AppendText("[청소] 삭제 실패: $($f.Name) (사용 중인지 확인하세요)$NL") }
    }
})

function Confirm-Cancel {
    $d = New-Object System.Windows.Forms.Form
    $d.Text = "취소 확인"; $d.ClientSize = New-Object System.Drawing.Size(300, 110)
    $d.StartPosition = "CenterParent"; $d.FormBorderStyle = "FixedDialog"
    $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $l = New-Object System.Windows.Forms.Label
    $l.Text = "만들기가 취소됩니다."; $l.AutoSize = $true; $l.Location = New-Object System.Drawing.Point(20, 25)
    $quit = New-Object System.Windows.Forms.Button
    $quit.Text = "끝내기"; $quit.Location = New-Object System.Drawing.Point(110, 65); $quit.DialogResult = "Yes"
    $keep = New-Object System.Windows.Forms.Button
    $keep.Text = "계속하기"; $keep.Location = New-Object System.Drawing.Point(200, 65); $keep.DialogResult = "No"
    $d.Controls.AddRange(@($l, $quit, $keep))
    $d.AcceptButton = $keep; $d.CancelButton = $keep
    $answer = $d.ShowDialog($form)
    $d.Dispose()
    return ($answer -eq "Yes")
}

$form.Add_FormClosing({
    param($s, $e)
    if (-not $Sync.Running) { return }
    $e.Cancel = $true
    if ($Sync.Cancel -or -not (Confirm-Cancel) -or -not $Sync.Running) { return }
    $Sync.Cancel = $true
    $btnClose.Enabled = $false
    $Sync.Status = "취소하는 중입니다. 정리가 끝날 때까지 기다려 주세요."
    Get-CimInstance Win32_Process -Filter "ParentProcessId=$PID" |
        Where-Object { $_.Name -in "dism.exe", "robocopy.exe" } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
})

$Worker = {
    $ErrorActionPreference = 'Stop'
    $Limit = 4700000000
    $Ext = Join-Path $WorkDir "Extract"
    $Mnt = Join-Path $WorkDir "Mount"
    $isoMounted = $false
    $wimMounted = $false

    function BLog($m) { [void]$Sync.Logs.Add($m) }

    function Test-Cancel { if ($Sync.Cancel) { throw "사용자가 취소했습니다." } }

    function Invoke-Native([string]$Exe, [string[]]$ArgList, [int]$MaxOk = 0) {
        Test-Cancel
        & $Exe @ArgList | ForEach-Object { if ($_) { BLog "  $_" } }
        Test-Cancel
        if ($LASTEXITCODE -lt 0 -or $LASTEXITCODE -gt $MaxOk) { throw "$Exe 실패 (코드 $LASTEXITCODE)" }
    }

    function Copy-AsCp949([string]$Src, [string]$Dst) {
        $bytes = [IO.File]::ReadAllBytes($Src)
        $cp949 = [Text.Encoding]::GetEncoding(949)
        try { $text = (New-Object Text.UTF8Encoding($false, $true)).GetString($bytes) }
        catch { $text = $cp949.GetString($bytes) }
        $text = $text.TrimStart([char]0xFEFF) -replace "`r?`n", "`r`n"
        [IO.File]::WriteAllText($Dst, $text, $cp949)
    }

    function New-Iso([string]$Src, [string]$Out, [string]$Vol, [bool]$Boot) {
        $fsi = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
        $fsi.ChooseImageDefaultsForMediaType(12)
        $fsi.FileSystemsToCreate = 4
        $fsi.FreeMediaBlocks = 4000000
        $fsi.VolumeName = $Vol
        Test-Cancel
        $streams = @()
        $res = $null
        try {
        if ($Boot) {
            $list = New-Object System.Collections.ArrayList
            foreach ($b in @(@(0, "boot\etfsboot.com"), @(0xEF, "efi\microsoft\boot\efisys.bin"))) {
                $path = Join-Path $Src $b[1]
                if (-not (Test-Path -LiteralPath $path)) {
                    if ($b[0] -eq 0) { BLog "[INFO] BIOS 부팅 파일 없음. UEFI 전용으로 만듭니다."; continue }
                    throw "UEFI 부팅 파일이 없습니다: $path"
                }
                $st = New-Object -ComObject ADODB.Stream
                $st.Open(); $st.Type = 1; $st.LoadFromFile($path)
                $streams += $st
                $bo = New-Object -ComObject IMAPI2FS.BootOptions
                $bo.PlatformId = $b[0]
                $bo.AssignBootImage($st)
                $bo.Emulation = 0
                [void]$list.Add($bo.PSObject.BaseObject)
            }
            $fsi.BootImageOptionsArray = [object[]]$list.ToArray()
        }
        $fsi.Root.AddTree($Src, $false)
        $res = $fsi.CreateResultImage()
        [IsoSaver]::Save($res.ImageStream, $Out, $Sync)
        } finally {
            foreach ($st in $streams) { $st.Close() }
            if ($res) { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($res) }
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($fsi)
            [GC]::Collect(); [GC]::WaitForPendingFinalizers()
        }
        Test-Cancel
        $len = (Get-Item -LiteralPath $Out).Length
        if ($len -gt $Limit) { throw ("{0} 용량이 DVD 한도를 넘습니다 ({1:N0} 바이트)" -f (Split-Path $Out -Leaf), $len) }
    }

    try {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
public class IsoSaver {
    [DllImport("shlwapi.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHCreateStreamOnFileEx(string file, uint mode, uint attr, bool create, IStream template, out IStream stream);
    public static void Save(object comStream, string path, System.Collections.Hashtable sync) {
        IStream src = (IStream)comStream;
        IStream dst;
        SHCreateStreamOnFileEx(path, 0x1002, 0x80, true, null, out dst);
        IntPtr written = Marshal.AllocHGlobal(8);
        try {
            do {
                if ((bool)sync["Cancel"]) throw new OperationCanceledException();
                src.CopyTo(dst, 4194304, IntPtr.Zero, written);
            } while (Marshal.ReadInt64(written) > 0);
            dst.Commit(0);
        }
        finally { Marshal.FreeHGlobal(written); Marshal.ReleaseComObject(dst); Marshal.ReleaseComObject(src); }
    }
}
"@
        $LoaderSrc = Join-Path $BaseDir "payloads\Loader.bat"
        $CleanSrc = Join-Path $BaseDir "payloads\SetupComplete.cmd"
        if (-not (Test-Path -LiteralPath $LoaderSrc) -or -not (Test-Path -LiteralPath $CleanSrc)) {
            throw "payloads 폴더에 Loader.bat 과 SetupComplete.cmd 가 필요합니다."
        }

        $Sync.Status = "[0/5] 기존 작업 폴더 정리 중..."
        if (Test-Path -LiteralPath $Mnt) {
            & dism.exe /Unmount-Image "/MountDir:$Mnt" /Discard | Out-Null
            & dism.exe /Cleanup-Wim | Out-Null
        }
        if (Test-Path -LiteralPath $WorkDir) { Remove-Item -LiteralPath $WorkDir -Recurse -Force }
        New-Item -ItemType Directory -Path $Ext, $Mnt -Force | Out-Null

        $Sync.Status = "[1/5] ISO 추출 중..."; $Sync.Progress = 15
        BLog "[STEP 1] ISO를 마운트해 복사합니다."
        $img = Mount-DiskImage -ImagePath $IsoPath -PassThru
        $isoMounted = $true
        $letter = ($img | Get-Volume).DriveLetter
        if (-not $letter) { throw "마운트한 ISO의 드라이브 문자를 찾을 수 없습니다." }
        Invoke-Native robocopy.exe @("${letter}:\", $Ext, "/E", "/R:3", "/W:5", "/NJH", "/NJS", "/NP", "/NDL") 7
        Dismount-DiskImage -ImagePath $IsoPath | Out-Null
        $isoMounted = $false
        Test-Cancel
        Get-ChildItem -LiteralPath $Ext -Recurse -File -Force | ForEach-Object { $_.IsReadOnly = $false }

        $Sync.Status = "[2/5] 설치 이미지 확인 및 분할 중..."; $Sync.Progress = 40
        $wim = Join-Path $Ext "sources\install.wim"
        $esd = Join-Path $Ext "sources\install.esd"
        $swm = Join-Path $Ext "sources\install.swm"
        $bootWim = Join-Path $Ext "sources\boot.wim"
        if (-not (Test-Path -LiteralPath $bootWim)) { throw "boot.wim 이 없습니다. Windows 설치 ISO인지 확인하세요." }
        if ((Test-Path -LiteralPath $esd) -and -not (Test-Path -LiteralPath $wim)) {
            foreach ($i in (Get-WindowsImage -ImagePath $esd)) {
                BLog (" -> Index {0} 변환 중" -f $i.ImageIndex)
                Invoke-Native dism.exe @("/Export-Image", "/SourceImageFile:$esd", "/SourceIndex:$($i.ImageIndex)", "/DestinationImageFile:$wim", "/Compress:max")
            }
            Remove-Item -LiteralPath $esd -Force
        }
        if (-not (Test-Path -LiteralPath $wim)) { throw "install.wim 또는 install.esd 가 없습니다." }

        $total = (Get-ChildItem -LiteralPath $Ext -Recurse -File -Force | Measure-Object Length -Sum).Sum
        if ($total -le ($Limit - 60MB)) {
            $Sync.Status = "[4/5] 단일 DVD1.iso 생성 중..."; $Sync.Progress = 70
            New-Iso $Ext (Join-Path $WorkDir "DVD1.iso") "WIN_DVD1" $true
            $count = 1
        } else {
            $other = $total - (Get-Item -LiteralPath $wim).Length
            $splitMB = [int][math]::Min(3750, [math]::Floor(($Limit - $other) / 1MB) - 60)
            if ($splitMB -lt 500) { throw "install 이미지를 제외한 파일이 너무 커서 DVD1에 담을 수 없습니다." }
            BLog " -> 분할 크기: $splitMB MB"
            Invoke-Native dism.exe @("/Split-Image", "/ImageFile:$wim", "/SWMFile:$swm", "/FileSize:$splitMB")
            Remove-Item -LiteralPath $wim -Force
            $count = @(Get-ChildItem -Path (Join-Path $Ext "sources") -Filter "install*.swm").Count
            if ($count -lt 2) { throw "분할 결과가 올바르지 않습니다." }
            BLog " -> 총 $count 장"

            $Sync.Status = "[3/5] 부팅 이미지 수정 중..."; $Sync.Progress = 60
            $wimMounted = $true
            Invoke-Native dism.exe @("/Mount-Image", "/ImageFile:$bootWim", "/Index:2", "/MountDir:$Mnt")
            $sys = Join-Path $Mnt "Windows\System32"
            $ini = "[LaunchApps]", "%SYSTEMDRIVE%\Windows\System32\wpeinit.exe",
                   "%SYSTEMDRIVE%\Windows\System32\cmd.exe, /c %SYSTEMDRIVE%\Windows\System32\Loader.bat"
            Set-Content -LiteralPath (Join-Path $sys "winpeshl.ini") -Value $ini -Encoding ASCII
            Copy-AsCp949 $LoaderSrc (Join-Path $sys "Loader.bat")
            $oem = [IO.Path]::Combine($Ext, 'sources', '$OEM$', '$$', 'Setup', 'Scripts')
            [void][IO.Directory]::CreateDirectory($oem)
            Copy-AsCp949 $CleanSrc (Join-Path $oem "SetupComplete.cmd")
            Invoke-Native dism.exe @("/Unmount-Image", "/MountDir:$Mnt", "/Commit")
            $wimMounted = $false

            $Sync.Status = "[4/5] ISO $count 장 생성 중..."; $Sync.Progress = 75
            for ($n = 2; $n -le $count; $n++) {
                $disc = Join-Path $WorkDir "Disc$n"
                $src = Join-Path $disc "sources"
                New-Item -ItemType Directory -Path $src -Force | Out-Null
                Move-Item -LiteralPath (Join-Path $Ext "sources\install$n.swm") -Destination $src
                if ($n -eq $count) { New-Item -ItemType File -Path (Join-Path $src "LAST_DISC.TAG") | Out-Null }
                BLog " -> DVD$n.iso 생성 중..."
                New-Iso $disc (Join-Path $WorkDir "DVD$n.iso") "WIN_DVD$n" $false
                Remove-Item -LiteralPath $disc -Recurse -Force
            }
            BLog " -> DVD1.iso 생성 중..."
            New-Iso $Ext (Join-Path $WorkDir "DVD1.iso") "WIN_DVD1" $true
        }

        Test-Cancel
        # ISO는 Start.bat 폴더에 저장한다. 같은 이름이 있으면 덮어쓰지 않고 (2), (3)을 붙인다.
        $base = [IO.Path]::GetFileNameWithoutExtension($IsoPath)
        $prefix = $base
        $k = 2
        while (Get-ChildItem -LiteralPath $BaseDir | Where-Object { $_.Name -match ('^' + [regex]::Escape($prefix) + '_DVD\d+\.iso$') }) {
            $prefix = "$base ($k)"
            $k++
        }
        foreach ($n in 1..$count) {
            Move-Item -LiteralPath (Join-Path $WorkDir "DVD$n.iso") -Destination (Join-Path $BaseDir "${prefix}_DVD$n.iso")
        }
        Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction SilentlyContinue
        $Sync.Prefix = $prefix
        $Sync.Discs = $count; $Sync.Progress = 100
        $Sync.Status = "[5/5] 완료: $BaseDir"
        BLog "[SUCCESS] 총 $count 장의 ISO를 만들었습니다."
    } catch {
        if ($Sync.Cancel) { BLog "[CANCEL] 취소 요청을 처리합니다." }
        else {
        $Sync.ErrorMsg = $_.Exception.Message
        $Sync.Status = "오류가 발생했습니다."
        BLog "[ERROR] $($Sync.ErrorMsg)"
        }
    } finally {
        if ($wimMounted) { & dism.exe /Unmount-Image "/MountDir:$Mnt" /Discard | Out-Null }
        if ($isoMounted) { Dismount-DiskImage -ImagePath $IsoPath -ErrorAction SilentlyContinue | Out-Null }
        if ($Sync.Cancel) {
            & dism.exe /Cleanup-Wim | Out-Null
            [GC]::Collect(); [GC]::WaitForPendingFinalizers()
            Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction SilentlyContinue
            if (Test-Path -LiteralPath $WorkDir) { $Sync.ErrorMsg = "취소했지만 일부 파일이 남았습니다: $WorkDir" }
        }
        $Sync.Done = $true
    }
}

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 150
$timer.Add_Tick({
    while ($Sync.Logs.Count -gt 0) {
        $log.AppendText([string]$Sync.Logs[0] + $NL)
        $Sync.Logs.RemoveAt(0)
    }
    $stLbl.Text = $Sync.Status
    $pBar.Value = $Sync.Progress
    if ($Sync.Done) {
        $Sync.Done = $false
        $Sync.Running = $false
        $script:ps.Dispose(); $script:rs.Dispose()
        $btnS.Enabled = $true; $btnB.Enabled = $true; $btnClean.Enabled = $true
        $btnClose.Text = "닫기"; $btnClose.Enabled = $true
        if ($Sync.Cancel) {
            if ($Sync.ErrorMsg) { [void][System.Windows.Forms.MessageBox]::Show($Sync.ErrorMsg, "취소") }
            $form.Close()
            return
        }
        if ($Sync.ErrorMsg) { [void][System.Windows.Forms.MessageBox]::Show($Sync.ErrorMsg, "오류") }
        else { [void][System.Windows.Forms.MessageBox]::Show("$($Sync.Prefix)_DVD1.iso 부터 $($Sync.Discs)장을 만들었습니다.", "완료") }
    }
})

$btnS.Add_Click({
    if (-not $txt.Text -or $Sync.Running) { return }
    $size = (Get-Item -LiteralPath $txt.Text).Length
    if ($size -le 4700000000) {
        [void][System.Windows.Forms.MessageBox]::Show("이 ISO는 분할 없이 4.7GB DVD 1장에 구우면 됩니다.", "분할 불필요")
        return
    }
    $btnS.Enabled = $false; $btnB.Enabled = $false; $btnClean.Enabled = $false; $log.Clear()
    $Sync.Running = $true; $Sync.Done = $false; $Sync.ErrorMsg = ""; $Sync.Progress = 5; $Sync.Cancel = $false
    $btnClose.Text = "취소"

    $script:rs = [runspacefactory]::CreateRunspace()
    $script:rs.ApartmentState = "STA"
    $script:rs.ThreadOptions = "ReuseThread"
    $script:rs.Open()
    foreach ($v in @{ Sync = $Sync; IsoPath = $txt.Text; BaseDir = $BaseDir; WorkDir = $WorkDir }.GetEnumerator()) {
        $script:rs.SessionStateProxy.SetVariable($v.Key, $v.Value)
    }
    $script:ps = [powershell]::Create()
    $script:ps.Runspace = $script:rs
    [void]$script:ps.AddScript($Worker.ToString())
    [void]$script:ps.BeginInvoke()
})

$timer.Start()
[void]$form.ShowDialog()
