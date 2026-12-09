# 진담컴 입력방식 3 진단 - 테스트 PC 관리자 PowerShell에서 실행
$ErrorActionPreference = 'SilentlyContinue'
Write-Host "===== 진담컴 입력방식 3 진단 =====" -ForegroundColor Cyan
$svc = Get-CimInstance Win32_Service | Where-Object { $_.PathName -match 'sunshine' } | Select-Object -First 1
if (-not $svc) { Write-Host "Sunshine 서비스 없음!" -ForegroundColor Red; return }
$svcExe = ($svc.PathName -replace '^"','' -split '"')[0]
if (-not (Test-Path $svcExe)) { $svcExe = ($svc.PathName -split ' ')[0] }
$dir = Split-Path $svcExe -Parent
Write-Host "서비스 상태 : $((Get-Service $svc.Name).Status)"
Write-Host "설치 폴더   : $dir"

# 1) interception.dll 있나
$dll = Join-Path $dir 'interception.dll'
Write-Host ("interception.dll : " + $(if (Test-Path $dll) { "있음 ($([math]::Round((Get-Item $dll).Length/1kb)) KB)" } else { "없음 (!)" })) -ForegroundColor $(if (Test-Path $dll) {'Green'} else {'Red'})

# 2) Interception 드라이버 설치됐나
$drv = Get-ChildItem C:\Windows\System32\drivers\ -Filter 'keyboard.sys','mouse.sys' -ErrorAction SilentlyContinue
$icept = (Get-CimInstance Win32_SystemDriver | Where-Object { $_.Name -match 'keyboard|mouse' -and $_.PathName -match 'ercept' })
Write-Host ("Interception 드라이버 : " + $(if ($icept) { "설치됨" } else { "확인안됨(재부팅 필요할 수 있음)" })) -ForegroundColor $(if ($icept) {'Green'} else {'Yellow'})

# 3) 설정값
$conf = $null
if ($svc.PathName -match '([A-Za-z]:\\[^"]*\.conf)') { $conf = $Matches[1] }
if (-not $conf) { $conf = Join-Path $dir 'config\sunshine.conf' }
Write-Host "설정 파일   : $conf"
$m = Select-String -Path $conf -Pattern 'jindam_interception' -ErrorAction SilentlyContinue
Write-Host ("입력방식3 설정 : " + $(if ($m) { $m.Line } else { "없음 (!)" })) -ForegroundColor $(if ($m -match 'true') {'Green'} else {'Red'})

# 4) 로그에서 입력방식3 흔적
$log = Join-Path (Split-Path $conf) 'sunshine.log'
if (-not (Test-Path $log)) { $log = Join-Path $dir 'sunshine.log' }
Write-Host "로그 파일   : $log"
Write-Host "----- 로그 중 입력방식3/interception 줄 (최근) -----" -ForegroundColor Cyan
$hit = Get-Content $log -ErrorAction SilentlyContinue | Select-String '진담|interception|input.*method|jindam' | Select-Object -Last 15
if ($hit) { $hit | ForEach-Object { Write-Host $_.Line } } else { Write-Host "(입력방식3 관련 로그 없음 - 아직 접속 안 했거나 설정 안 읽힘)" -ForegroundColor Yellow }
Write-Host "===== 진단 끝 =====" -ForegroundColor Cyan
