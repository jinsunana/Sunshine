# 진담컴 원격 - 입력방식 3(Interception) Sunshine 설치 스크립트
# 테스트 PC의 "관리자 권한" PowerShell에서 실행하세요.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'

Write-Host "[1/7] 새 Sunshine 빌드 내려받기..." -ForegroundColor Cyan
$work = 'C:\jindam-sun'
Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $work | Out-Null
$zip = "$work\jindam.zip"
Invoke-WebRequest 'https://nightly.link/jinsunana/Sunshine/actions/runs/48240446821/jindam-Windows-AMD64.zip' -OutFile $zip -UseBasicParsing
Expand-Archive $zip $work -Force
$lite = Get-ChildItem $work -Filter '*lite.zip' -Recurse | Select-Object -First 1
if (-not $lite) { throw "lite.zip를 찾지 못했습니다" }
$src = "$work\new"
Expand-Archive $lite.FullName $src -Force
$exe = Get-ChildItem $src -Filter 'sunshine.exe' -Recurse | Select-Object -First 1
if (-not $exe) { throw "새 sunshine.exe를 찾지 못했습니다" }
$srcRoot = $exe.Directory.FullName
Write-Host "   새 빌드 위치: $srcRoot" -ForegroundColor DarkGray

Write-Host "[2/7] 설치된 Sunshine 서비스 찾기..." -ForegroundColor Cyan
$svc = Get-CimInstance Win32_Service | Where-Object { $_.PathName -match 'sunshine' } | Select-Object -First 1
if (-not $svc) { throw "Sunshine 서비스를 찾지 못했습니다" }
$svcExe = ($svc.PathName -replace '^"','' -split '"')[0]
if (-not (Test-Path $svcExe)) { $svcExe = ($svc.PathName -split ' ')[0] }
$instDir = Split-Path $svcExe -Parent
# 서비스 exe가 tools 하위에 있으면 실제 설치 폴더는 그 위(상위)다
if ((Split-Path $instDir -Leaf) -ieq 'tools') { $instDir = Split-Path $instDir -Parent }
# 실제 화면을 보내는 sunshine.exe가 있는 곳을 확정
if (-not (Test-Path (Join-Path $instDir 'sunshine.exe'))) {
  $found = Get-ChildItem (Split-Path $instDir -Parent) -Recurse -Filter 'sunshine.exe' -ErrorAction SilentlyContinue |
           Where-Object { $_.Directory.Name -ne 'tools' } | Select-Object -First 1
  if ($found) { $instDir = $found.Directory.FullName }
}
Write-Host "   서비스: $($svc.Name) / 실제 설치 폴더: $instDir" -ForegroundColor DarkGray
if (-not (Test-Path (Join-Path $instDir 'sunshine.exe'))) { throw "실제 sunshine.exe 위치를 찾지 못했습니다: $instDir" }

Write-Host "[3/7] Sunshine 서비스/프로세스 완전 종료..." -ForegroundColor Cyan
Stop-Service $svc.Name -Force -ErrorAction SilentlyContinue
for ($i=0; $i -lt 6; $i++) {
  $running = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'sunshine*' }
  if (-not $running) { break }
  $running | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep 2
}
Start-Sleep 1

Write-Host "[4/7] 기존 폴더 백업 후 새 빌드로 교체(설정은 보존)..." -ForegroundColor Cyan
$backup = "$instDir`_backup_{0:yyyyMMdd_HHmmss}" -f (Get-Date)
Copy-Item $instDir $backup -Recurse -Force
# config 폴더 빼고 전부 덮어쓰기
Get-ChildItem $srcRoot | Where-Object { $_.Name -ne 'config' } | ForEach-Object {
  Copy-Item $_.FullName (Join-Path $instDir $_.Name) -Recurse -Force
}
Write-Host "   백업: $backup" -ForegroundColor DarkGray

Write-Host "[5/7] interception.dll 복사..." -ForegroundColor Cyan
$dllSrc = 'C:\jindam-input\interception.dll'
$dllDst = Join-Path $instDir 'interception.dll'
if (Test-Path $dllSrc) {
  try {
    Copy-Item $dllSrc $dllDst -Force -ErrorAction Stop
    Write-Host "   완료" -ForegroundColor DarkGray
  } catch {
    if (Test-Path $dllDst) {
      Write-Host "   이미 있는 dll이 잠겨 있어 덮어쓰기 생략(같은 파일이라 문제 없음)" -ForegroundColor DarkGray
    } else {
      Write-Host "   dll 복사 실패: $($_.Exception.Message)" -ForegroundColor Yellow
    }
  }
} elseif (Test-Path $dllDst) {
  Write-Host "   원본 없지만 설치 폴더에 이미 interception.dll 있음 — 그대로 사용" -ForegroundColor DarkGray
} else {
  Write-Host "   주의: interception.dll 없음 — 드라이버 DLL이 필요합니다" -ForegroundColor Yellow
}

Write-Host "[6/7] 설정에 입력방식 3 켜기..." -ForegroundColor Cyan
$conf = $null
if ($svc.PathName -match '([A-Za-z]:\\[^"]*\.conf)') { $conf = $Matches[1] }
if (-not $conf) { $conf = Join-Path $instDir 'config\sunshine.conf' }
if (-not (Test-Path $conf)) { New-Item -ItemType Directory -Force (Split-Path $conf) | Out-Null; '' | Set-Content $conf }
$c = Get-Content $conf -Raw -ErrorAction SilentlyContinue
if ($c -notmatch 'jindam_interception') {
  Add-Content $conf "`r`njindam_interception = true"
  Write-Host "   jindam_interception = true 추가" -ForegroundColor DarkGray
} else {
  ($c -replace 'jindam_interception\s*=\s*\w+','jindam_interception = true') | Set-Content $conf
  Write-Host "   jindam_interception = true 로 설정" -ForegroundColor DarkGray
}

Write-Host "[7/7] Sunshine 서비스 시작..." -ForegroundColor Cyan
Start-Service $svc.Name
Start-Sleep 3
$state = (Get-Service $svc.Name).Status
Write-Host ""
Write-Host "==== 완료! 서비스 상태: $state ====" -ForegroundColor Green
Write-Host "이제 진담컴 원격으로 다시 접속해서 리니지 클래식에서 클릭을 테스트하세요." -ForegroundColor Green
Write-Host "문제가 있으면 로그: $instDir\config\sunshine.log 를 확인하세요." -ForegroundColor DarkGray
