# 진담컴 입력방식 3 진단 (v2) - 테스트 PC 관리자 PowerShell에서 실행
$ErrorActionPreference = 'SilentlyContinue'
Write-Host "===== 진담컴 입력방식 3 진단 v2 =====" -ForegroundColor Cyan
$svc = Get-CimInstance Win32_Service | Where-Object { $_.PathName -match 'sunshine' } | Select-Object -First 1
if (-not $svc) { Write-Host "Sunshine 서비스 없음!" -ForegroundColor Red; return }
$svcExe = ($svc.PathName -replace '^"','' -split '"')[0]
if (-not (Test-Path $svcExe)) { $svcExe = ($svc.PathName -split ' ')[0] }
$dir = Split-Path $svcExe -Parent
if ((Split-Path $dir -Leaf) -ieq 'tools') { $dir = Split-Path $dir -Parent }
if (-not (Test-Path (Join-Path $dir 'sunshine.exe'))) {
  $f = Get-ChildItem (Split-Path $dir -Parent) -Recurse -Filter 'sunshine.exe' -EA SilentlyContinue | Where-Object { $_.Directory.Name -ne 'tools' } | Select-Object -First 1
  if ($f) { $dir = $f.Directory.FullName }
}
Write-Host "서비스 상태  : $((Get-Service $svc.Name).Status)"
Write-Host "실제 설치폴더: $dir"
Write-Host ("sunshine.exe : " + $(if (Test-Path (Join-Path $dir 'sunshine.exe')) { "있음" } else { "없음(!)" }))

$dll = Join-Path $dir 'interception.dll'
Write-Host ("interception.dll(상위) : " + $(if (Test-Path $dll) { "있음" } else { "없음 (!) - 설치 스크립트 다시 실행 필요" })) -ForegroundColor $(if (Test-Path $dll) {'Green'} else {'Red'})

# ---- 드라이버 실제 작동 테스트 ----
Write-Host "----- Interception 드라이버 live 테스트 -----" -ForegroundColor Cyan
$testDll = if (Test-Path $dll) { $dll } else { 'C:\jindam-input\interception.dll' }
if (Test-Path $testDll) {
  try {
    $code = @"
using System; using System.Runtime.InteropServices;
public static class IcT {
 [DllImport(@"$testDll", CallingConvention=CallingConvention.Cdecl)] public static extern IntPtr interception_create_context();
 [DllImport(@"$testDll", CallingConvention=CallingConvention.Cdecl)] public static extern void interception_destroy_context(IntPtr c);
 [DllImport(@"$testDll", CallingConvention=CallingConvention.Cdecl)] public static extern uint interception_get_hardware_id(IntPtr c,int d,byte[] b,uint s);
}
"@
    Add-Type -TypeDefinition $code
    $ctx = [IcT]::interception_create_context()
    if ($ctx -eq [IntPtr]::Zero) {
      Write-Host "  컨텍스트 생성 실패 → 드라이버 미설치 또는 재부팅 필요!" -ForegroundColor Red
    } else {
      $b = New-Object byte[] 512; $kb=0; $ms=0
      1..10  | % { if (!$kb -and [IcT]::interception_get_hardware_id($ctx,$_,$b,512) -gt 0) { $kb=$_ } }
      11..20 | % { if (!$ms -and [IcT]::interception_get_hardware_id($ctx,$_,$b,512) -gt 0) { $ms=$_ } }
      [IcT]::interception_destroy_context($ctx)
      Write-Host "  컨텍스트 OK. 키보드장치=$kb 마우스장치=$ms" -ForegroundColor $(if ($kb -and $ms) {'Green'} else {'Yellow'})
      if (!$kb -or !$ms) { Write-Host "  장치 미검출 → 키보드/마우스가 PC에 물려있어야 함, 또는 재부팅 필요" -ForegroundColor Yellow }
    }
  } catch { Write-Host "  테스트 오류: $($_.Exception.Message)" -ForegroundColor Red }
} else { Write-Host "  interception.dll 없어서 테스트 불가" -ForegroundColor Red }

# ---- 설정 ----
$conf = Join-Path $dir 'config\sunshine.conf'
$m = Select-String -Path $conf -Pattern 'jindam_interception' -EA SilentlyContinue
Write-Host ("입력방식3 설정(상위 config) : " + $(if ($m) { $m.Line } else { "없음 (!)" })) -ForegroundColor $(if ($m -match 'true') {'Green'} else {'Red'})

# ---- 호스트 실행/포트 상태 ----
Write-Host "----- Sunshine 호스트 상태 -----" -ForegroundColor Cyan
$proc = Get-Process sunshine -EA SilentlyContinue
Write-Host ("sunshine.exe 프로세스 : " + $(if ($proc) { "실행중 (" + ($proc | % { $_.Path } | Select -First 1) + ")" } else { "안 돌고 있음 (!)" })) -ForegroundColor $(if ($proc) {'Green'} else {'Red'})
foreach ($port in 47984,47989,47990) {
  $lis = Get-NetTCPConnection -LocalPort $port -State Listen -EA SilentlyContinue
  Write-Host ("포트 $port : " + $(if ($lis) { "열림" } else { "닫힘" })) -ForegroundColor $(if ($lis) {'Green'} else {'Yellow'})
}

# ---- 로그 ----
$log = Join-Path $dir 'config\sunshine.log'
if (-not (Test-Path $log)) { $log = Join-Path $dir 'sunshine.log' }
Write-Host "----- 로그 중 입력방식3/interception 줄 -----" -ForegroundColor Cyan
Write-Host "[입력방식3 관련 줄]" -ForegroundColor DarkCyan
$hit = Get-Content $log -EA SilentlyContinue | Select-String '진담|nterception|jindam' | Select-Object -Last 10
if ($hit) { $hit | % { Write-Host $_.Line } } else { Write-Host "(입력방식3 관련 로그 없음)" -ForegroundColor Yellow }
Write-Host "[로그 마지막 20줄]" -ForegroundColor DarkCyan
Get-Content $log -Tail 20 -EA SilentlyContinue | % { Write-Host $_ }
Write-Host "===== 끝 =====" -ForegroundColor Cyan
