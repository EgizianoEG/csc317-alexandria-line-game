# Run from PowerShell 7. Each Godot command starts a fresh process.
param(
    [string]$Godot = "godot",
    [ValidateSet("All","Editor","Gameplay")]
    [string]$Suite = "All"
)
$ErrorActionPreference = "Stop"
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    function Invoke-GodotCheck {
        param([string]$Name, [string[]]$Options, [string]$Expected)
        Write-Host "Checking $Name"
        $lines = & $Godot --headless --path . @Options 2>&1
        $result = $LASTEXITCODE
        $output = $lines -join [Environment]::NewLine
        if ($result -ne 0 -or $output -match '(?m)^\s*(SCRIPT ERROR|ERROR|WARNING):' -or
            ($Expected -and $output -notmatch $Expected)) {
            Write-Host $output
            throw "$Name failed (exit code $result)"
        }
        if ($Expected) { Write-Host ($lines | Select-Object -Last 1) }
    }

    if ($Suite -ne "Gameplay") {
        Invoke-GodotCheck "editor import and shutdown" @("--editor","--quit")
        Invoke-GodotCheck "scene boot" @("--quit-after","12")
        Invoke-GodotCheck "visual audit syntax" @("--check-only","--script","res://scripts/world/qa/render_qa_views.gd")
        Invoke-GodotCheck "project scripts and runtime node paths" @("--script","res://tools/editor_check.gd") "Project scripts and nodes passed"
        python -B tools/map_compiler/verify_compiled.py
        if ($LASTEXITCODE -ne 0) { throw "Compiled map failed" }
    }
    if ($Suite -ne "Editor") {
        $tests = [ordered]@{
            station = "Inspected azarita_bahri"
            preview = "Compact preview .* 0 failures"
            network = "Network checks: 0 failures"
            turnout = "Turnout checks: 0 failures"
            editable = "Editable scene failures 0"
            departure = "Departure failures 0"
            audio = "Tram audio failures 0"
            free_drive = "Free drive failures 0"
        }
        foreach ($test in $tests.Keys) {
            Invoke-GodotCheck $test @("--script","res://tools/east/${test}_check.gd","--quit-after","600") $tests[$test]
        }
    }
    Write-Host "$Suite checks passed."
} finally {
    Pop-Location
}
