# تنصيب NixSuite أو إعادة تنصيبه بدون ملف exe غير موقّع:
#   irm https://raw.githubusercontent.com/QusaiGhanem94/nixsuite-updates/main/install.ps1 | iex
# ينزّل آخر إصدار من GitHub ويتحقق من بصمته، ويشغّله عبر node.exe الموقّع من OpenJS. لا يغيّر أي إعداد حماية في Windows.
# للتنصيب بدون نافذة: $env:NIXSUITE_DIR = 'D:\NixSuite' قبل الأمر.
function Install-NixSuite {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  Add-Type -AssemblyName System.Windows.Forms, System.Drawing
  $api = if ($env:NIXSUITE_UPDATE_API) { $env:NIXSUITE_UPDATE_API } else { 'https://api.github.com' }
  $repo = 'QusaiGhanem94/nixsuite-updates'
  $rtl = [Windows.Forms.MessageBoxOptions]::RtlReading -bor [Windows.Forms.MessageBoxOptions]::RightAlign
  $quiet = [bool]$env:NIXSUITE_DIR

  function Test-Folder($p) {
    if (-not $p -or $p -notmatch '^[A-Za-z]:\\[^<>:"/|?*]+$') { return 'اكتب مساراً كاملاً، مثل: C:\NixSuite' }
    foreach ($b in $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:windir) {
      if ($b -and ($p.TrimEnd('\') + '\').StartsWith($b + '\', 'OrdinalIgnoreCase')) { return 'لا يمكن التثبيت داخل Program Files أو Windows لأن البرنامج يحفظ بياناته داخل مجلده.' }
    }
  }
  function Select-Folder {
    $f = New-Object Windows.Forms.Form -Property @{ Text = 'تثبيت NixSuite'; ClientSize = '460,150'; StartPosition = 'CenterScreen'; FormBorderStyle = 'FixedDialog'
      MaximizeBox = $false; MinimizeBox = $false; RightToLeft = 'Yes'; RightToLeftLayout = $true; TopMost = $true; Font = (New-Object Drawing.Font 'Segoe UI', 10) }
    $l = New-Object Windows.Forms.Label -Property @{ Text = 'مجلد التثبيت (تُحفظ قاعدة البيانات داخله):'; Location = '15,15'; AutoSize = $true }
    $t = New-Object Windows.Forms.TextBox -Property @{ Text = "$env:SystemDrive\NixSuite"; Location = '15,45'; Width = 330; RightToLeft = 'No' }
    $b = New-Object Windows.Forms.Button -Property @{ Text = 'تصفح...'; Location = '355,43'; Size = '90,28' }
    $ok = New-Object Windows.Forms.Button -Property @{ Text = 'تثبيت'; Location = '15,100'; Size = '110,32' }
    $no = New-Object Windows.Forms.Button -Property @{ Text = 'إلغاء'; Location = '135,100'; Size = '90,32'; DialogResult = 'Cancel' }
    $b.Add_Click({ $d = New-Object Windows.Forms.FolderBrowserDialog; if ($d.ShowDialog($f) -eq 'OK') { $t.Text = Join-Path $d.SelectedPath 'NixSuite' } })
    $ok.Add_Click({ $e = Test-Folder $t.Text.Trim(); if ($e) { [void][Windows.Forms.MessageBox]::Show($f, $e, 'NixSuite', 'OK', 'Warning', 'Button1', $rtl) } else { $f.DialogResult = 'OK' } })
    $f.Controls.AddRange(@($l, $t, $b, $ok, $no)); $f.AcceptButton = $ok; $f.CancelButton = $no
    if ($f.ShowDialog() -eq 'OK') { $t.Text.Trim().TrimEnd('\') }
  }

  $tmp = Join-Path ([IO.Path]::GetTempPath()) ('NixSuite-' + [Guid]::NewGuid().ToString('N'))
  try {
    $dir = if ($quiet) { $env:NIXSUITE_DIR.TrimEnd('\') } else { Select-Folder }
    if (-not $dir) { Write-Host 'Cancelled.'; return }
    $bad = Test-Folder $dir; if ($bad) { throw $bad }

    Write-Host 'NixSuite: downloading...'
    $h = @{ 'User-Agent' = 'NixSuite-Installer' }
    $rel = Invoke-RestMethod "$api/repos/$repo/releases/latest" -Headers $h -UseBasicParsing
    $asset = $rel.assets | Where-Object { $_.name -like '*-win-x64.zip' } | Select-Object -First 1
    if (-not $asset) { throw 'لم يُعثر على ملفات البرنامج في آخر إصدار.' }
    [void](New-Item -ItemType Directory $tmp)
    Invoke-WebRequest $asset.browser_download_url -OutFile "$tmp\p.zip" -Headers $h -UseBasicParsing
    if ($asset.digest -ne ('sha256:' + (Get-FileHash "$tmp\p.zip" -Algorithm SHA256).Hash.ToLower())) { throw 'الملف المنزَّل غير مكتمل أو غير مطابق. حاول مرة أخرى.' }
    Expand-Archive "$tmp\p.zip" "$tmp\x"

    Write-Host 'NixSuite: installing...'
    # إيقاف النسخة المثبتة في هذا المجلد فقط إن كانت تعمل
    Get-Process node -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq "$dir\node\node.exe" } | Stop-Process -Force
    Start-Sleep -Milliseconds 700
    [void](New-Item -ItemType Directory -Force "$dir\data")
    foreach ($d in 'app', 'node') { if (Test-Path "$dir\$d") { Remove-Item "$dir\$d" -Recurse -Force } }
    Copy-Item "$tmp\x\*" $dir -Recurse -Force

    $run = "`"$dir\app\server.js`" --app `"--data=$dir\data`""
    # Shell.Application يدعم المسارات العربية، بعكس WScript.Shell
    $sh = New-Object -ComObject Shell.Application
    # اختصاران: البرنامج، ونقطة البيع (نفس البرنامج في نافذة POS مستقلة)
    $links = @(@{ Name = 'NixSuite.lnk'; Args = $run; Icon = 'icon.ico' },
      @{ Name = 'NixSuite POS.lnk'; Args = "`"$dir\app\server.js`" --app --pos `"--data=$dir\data`""; Icon = 'pos.ico' })
    foreach ($folder in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) {
      foreach ($l in $links) {
        [IO.File]::WriteAllBytes((Join-Path $folder $l.Name), @())
        $s = $sh.NameSpace($folder).ParseName($l.Name).GetLink
        $s.Path = "$dir\node\node.exe"; $s.Arguments = $l.Args; $s.WorkingDirectory = "$dir\app"; $s.SetIconLocation("$dir\app\$($l.Icon)", 0); $s.ShowCommand = 7
        $s.Save()
      }
    }
    $k = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\NixSuite'
    [void](New-Item $k -Force)
    $v = @{ DisplayName = 'NixSuite'; DisplayIcon = "$dir\app\icon.ico"; InstallLocation = $dir; Publisher = 'NixSuite'
      UninstallString = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$dir\uninstall.ps1`"" }
    foreach ($n in $v.Keys) { [void](New-ItemProperty $k -Name $n -Value $v[$n]) }
    foreach ($n in 'NoModify', 'NoRepair') { [void](New-ItemProperty $k -Name $n -Value 1 -PropertyType DWord) }

    Start-Process "$dir\node\node.exe" $run -WorkingDirectory "$dir\app" -WindowStyle Hidden
    Write-Host "NixSuite $($rel.tag_name) installed: $dir" -ForegroundColor Green
  } catch {
    Write-Host "NixSuite: $($_.Exception.Message)" -ForegroundColor Red
    if (-not $quiet) { [void][Windows.Forms.MessageBox]::Show("لم يكتمل التثبيت:`n$($_.Exception.Message)", 'NixSuite', 'OK', 'Error', 'Button1', $rtl) }
  } finally { if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue } }
}
Install-NixSuite
