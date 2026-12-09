# 진담컴 입력방식 3 설정을 "호스트가 실제로 읽는 config"에 넣고 재시작
$ErrorActionPreference = 'SilentlyContinue'
Write-Host "===== 입력방식3 설정 적용 =====" -ForegroundColor Cyan

# 1) 돌고 있는 sunshine.exe의 실행 인자에서 config 경로 찾기
$p = Get-CimInstance Win32_Process -Filter "Name='sunshine.exe'" | Select-Object -First 1
$cmd = $p.CommandLine
Write-Host "실행 명령줄: $cmd" -ForegroundColor DarkGray
$conf = $null
if ($cmd -match '([A-Za-z]:\\[^"]*\.conf)') { $conf = $Matches[1] }

# 2) 인자에 없으면 후보들 중 실제 설정이 든 conf를 찾기
$cands = @()
if ($p.Path) {
  $d = Split-Path $p.Path -Parent
  $cands += (Join-Path $d 'config\sunshine.conf')
  $cands += (Join-Path $d 'sunshine.conf')
}
$cands += 'C:\Program Files\Sunshine\config\sunshine.conf'
$cands += "$env:ProgramData\Sunshine\sunshine.conf"
if (-not $conf) {
  # 내용이 가장 많은(진짜 쓰이는) conf 선택
  $best = $cands | Where-Object { Test-Path $_ } | Sort-Object { (Get-Item $_).Length } -Descending | Select-Object -First 1
  if ($best) { $conf = $best }
}
if (-not $conf) { $conf = $cands[0] }
Write-Host "대상 config: $conf" -ForegroundColor Yellow

# 3) 설정 쓰기 (실제 conf + 혹시 몰라 exe 옆 config 둘 다)
$targets = @($conf) + ($cands | Where-Object { Test-Path $_ })
$targets = $targets | Select-Object -Unique
foreach ($t in $targets) {
  $dirp = Split-Path $t -Parent
  if (-not (Test-Path $dirp)) { New-Item -ItemType Directory -Force $dirp | Out-Null }
  $c = if (Test-Path $t) { Get-Content $t -Raw } else { '' }
  if ($c -match 'jindam_interception') {
    ($c -replace 'jindam_interception\s*=\s*\w+', 'jindam_interception = true') | Set-Content $t -NoNewline
  } else {
    if ($c -and -not $c.EndsWith("`n")) { Add-Content $t "" }
    Add-Content $t "jindam_interception = true"
  }
  Write-Host "  적용: $t" -ForegroundColor Green
}

# 4) 서비스 재시작
$svc = Get-CimInstance Win32_Service | Where-Object { $_.PathName -match 'sunshine' } | Select-Object -First 1
Write-Host "서비스 재시작: $($svc.Name)..." -ForegroundColor Cyan
Restart-Service $svc.Name -Force
Start-Sleep 4

# 5) 확인
Write-Host "----- 적용 확인 -----" -ForegroundColor Cyan
foreach ($t in $targets) {
  $m = Select-String -Path $t -Pattern 'jindam_interception' -EA SilentlyContinue
  Write-Host ("  $t => " + $(if ($m) { $m.Line } else { "없음(!)" }))
}
Write-Host "서비스 상태: $((Get-Service $svc.Name).Status)" -ForegroundColor Green
Write-Host "===== 끝. 이제 진담컴 원격으로 재접속해서 리니지 클릭을 테스트하세요 =====" -ForegroundColor Green
