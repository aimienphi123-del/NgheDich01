# Dựng bản máy tính: lõi Java + JRE rút gọn + ffmpeg + maytieng + app Flutter → một bộ cài .exe
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$goc = Split-Path $PSScriptRoot -Parent; $may = $PSScriptRoot; $ra = "$may\ra"
function Chay { param([scriptblock]$l) & $l; if ($LASTEXITCODE -ne 0) { throw "Lỗi: $l (mã $LASTEXITCODE)" } }
Remove-Item -Recurse -Force $ra -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force "$ra\tam" | Out-Null
$ban = (Select-String "$goc\pubspec.yaml" -Pattern '^version: *([^+]+)').Matches[0].Groups[1].Value

Write-Host "== Lõi"; Push-Location "$may\loi"; Chay { ./gradlew.bat installDist --console=plain -q }; Pop-Location

Write-Host "== App"; Push-Location "$may\app"
Chay { flutter config --enable-windows-desktop }
Chay { flutter pub get --enforce-lockfile }
Chay { flutter build windows --release "--dart-define=HOP_DEN=$(if ($env:HOP_DEN) { $env:HOP_DEN } else { 'false' })" }
Pop-Location
$app = "$ra\NgheDich01"; Copy-Item -Recurse "$may\app\build\windows\x64\runner\Release" $app
New-Item -ItemType Directory "$app\loi" | Out-Null; Copy-Item -Recurse "$may\loi\build\install\loi\lib" "$app\loi\lib"

Write-Host "== Bỏ phần của máy khác trong các gói (nhẹ hơn 150 MB)"
foreach ($j in Get-ChildItem "$app\loi\lib" -Include 'onnxruntime-*.jar', 'vosk-*.jar', 'jna-5*.jar' -Recurse) {
  7z d $j.FullName -r 'ai/onnxruntime/native/linux*' 'ai/onnxruntime/native/osx*' '*.pdb' 'linux-x86-64/*' 'darwin/*' 'com/sun/jna/aix*' 'com/sun/jna/darwin*' 'com/sun/jna/dragonfly*' 'com/sun/jna/freebsd*' 'com/sun/jna/linux*' 'com/sun/jna/openbsd*' 'com/sun/jna/sunos*' | Out-Null
}
Write-Host "== JRE rút gọn"
$mod = 'java.base,java.desktop,java.net.http,java.naming,java.xml,java.logging,java.management,java.sql,java.security.jgss,java.security.sasl,jdk.unsupported,jdk.crypto.ec,jdk.crypto.mscapi,jdk.crypto.cryptoki'
Chay { & "$env:JAVA_HOME\bin\jlink.exe" --add-modules $mod --strip-debug --no-header-files --no-man-pages --compress=2 --output "$app\loi\jre" }

Write-Host "== ffmpeg"   # bản LGPL dựng sẵn của BtbN; soát mã băm trước khi dùng
$z = "$ra\tam\ffmpeg.zip"; $ten = 'ffmpeg-n8.1-latest-win64-lgpl-8.1.zip'; $kho = 'https://github.com/BtbN/FFmpeg-Builds/releases/download/latest'
Invoke-WebRequest "$kho/$ten" -OutFile $z; Invoke-WebRequest "$kho/checksums.sha256" -OutFile "$ra\tam\bam.txt"
$dung = (Select-String "$ra\tam\bam.txt" -Pattern ([regex]::Escape($ten) + '$')).Line.Split(' ')[0]
if ((Get-FileHash $z -Algorithm SHA256).Hash -ne $dung) { throw 'ffmpeg tải về sai mã băm' }
Expand-Archive $z "$ra\tam\ff"; Copy-Item (Get-ChildItem -Recurse "$ra\tam\ff" -Filter ffmpeg.exe)[0].FullName "$app\loi\ffmpeg.exe"

Write-Host "== maytieng"
$vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -property installationPath
cmd /c "`"$vs\VC\Auxiliary\Build\vcvars64.bat`" >nul && cl /nologo /std:c++20 /EHsc /O2 /MT /utf-8 /Fo`"$ra\tam\\`" /Fe`"$app\loi\maytieng.exe`" `"$may\maytieng\maytieng.cpp`" ole32.lib mmdevapi.lib user32.lib crypt32.lib windowsapp.lib"
if ($LASTEXITCODE -ne 0) { throw 'maytieng không biên dịch được' }

Write-Host "== Thư viện chạy C++ đi kèm (máy chưa cài vẫn mở được)"
$crt = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory | Select-Object -Last 1
Copy-Item "$($crt.FullName)\msvcp140.dll", "$($crt.FullName)\vcruntime140.dll", "$($crt.FullName)\vcruntime140_1.dll" $app -Force
Copy-Item "$goc\LICENSE", "$goc\NOTICE.md" $app -ErrorAction SilentlyContinue

Write-Host "== Bộ cài"
$iscc = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { choco install innosetup -y --no-progress | Out-Null; $iscc = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" }
$duoi = if ($env:HOP_DEN -eq 'true') { '-ban-thu' } else { '' }
Chay { & $iscc /Q "/DBan=$ban" "/DDuoi=$duoi" "$may\bo_cai.iss" }
Get-ChildItem $ra -Filter *.exe | ForEach-Object { "{0} {1:N1} MB" -f $_.Name, ($_.Length / 1MB) }
"Thư mục app: {0:N1} MB" -f ((Get-ChildItem -Recurse $app | Measure-Object Length -Sum).Sum / 1MB)
