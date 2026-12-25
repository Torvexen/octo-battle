param(
	[string]$GodotExe = "C:\Users\Ilann\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$TestsDir = Join-Path $ProjectRoot "tests"

if (-not (Test-Path $GodotExe)) {
	Write-Error "Godot console executable not found at: $GodotExe"
	exit 1
}

$suites = @(
	@{ Name = "verify_pillars_1235.gd"; Args = @() },
	@{ Name = "verify_phase1_fx.gd"; Args = @() },
	@{ Name = "verify_phase2_balance.gd"; Args = @() },
	@{ Name = "verify_phase3_audio.gd"; Args = @() },
	@{ Name = "verify_gameplay_upgrade.gd"; Args = @() },
	@{ Name = "verify_input_latch.gd"; Args = @() },
	@{ Name = "verify_ui_overhaul.gd"; Args = @() },
	@{ Name = "verify_safe_area.gd"; Args = @("--", "--language", "he") },
	@{ Name = "verify_cinematics.gd"; Args = @() },
	@{ Name = "verify_stage_25d.gd"; Args = @() }
)

$results = @()
$failed = 0

foreach ($s in $suites) {
	$scriptPath = Join-Path $TestsDir $s.Name
	if (-not (Test-Path $scriptPath)) {
		Write-Host "MISSING: $($s.Name)"
		$results += [PSCustomObject]@{ Test = $s.Name; Status = "MISSING"; Time = "0.0s" }
		$failed++
		continue
	}

	Write-Host "=== $($s.Name) ==="
	$sw = [System.Diagnostics.Stopwatch]::StartNew()
	$cmdArgs = @("--headless", "--path", $ProjectRoot, "-s", $scriptPath) + $s.Args
	& $GodotExe @cmdArgs
	$code = $LASTEXITCODE
	$sw.Stop()
	$elapsed = "{0:N1}s" -f $sw.Elapsed.TotalSeconds

	if ($code -eq 0) {
		$results += [PSCustomObject]@{ Test = $s.Name; Status = "PASS"; Time = $elapsed }
	} else {
		$results += [PSCustomObject]@{ Test = $s.Name; Status = "FAIL ($code)"; Time = $elapsed }
		$failed++
	}
}

Write-Host ""
Write-Host "=== TEST SUMMARY ==="
$results | Format-Table -AutoSize

if ($failed -gt 0) {
	Write-Error "$failed test suite(s) failed."
	exit 1
}

Write-Host "ALL $($suites.Count)/$($suites.Count) TEST SUITES PASSED."
exit 0
