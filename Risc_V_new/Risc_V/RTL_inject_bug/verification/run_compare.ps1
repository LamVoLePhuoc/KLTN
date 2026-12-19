param(
    [string]$VivadoDir = 'E:\Xilinx\Vivado\2022.2'
)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$bench = Join-Path $PSScriptRoot 'tb_cache_accounting.v'
$globalReset = Join-Path $VivadoDir 'data/verilog/src/glbl.v'

function Invoke-XsimTool {
    param([string]$ToolName, [string[]]$ToolArgs)
    $tool = Join-Path $VivadoDir "bin/$ToolName.bat"
    $outputLines = & $tool @ToolArgs 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "$ToolName failed in $PWD`n$($outputLines -join [Environment]::NewLine)"
    }
    $outputLines -join [Environment]::NewLine
}

foreach ($variant in 'RTL_clock_gating', 'RTL_inject_bug') {
    $rtl = Join-Path $project $variant
    $sources = Get-Content -LiteralPath (Join-Path $rtl 'files.f') |
        Where-Object { $_.Trim() } |
        ForEach-Object { Join-Path $rtl $_.Trim() }
    $work = Join-Path $project "build/cache_accounting/$variant"
    New-Item -ItemType Directory -Path $work -Force | Out-Null
    Push-Location -LiteralPath $work
    try {
        Write-Host "Simulating $variant"
        Invoke-XsimTool 'xvlog' ($sources + @($globalReset, $bench)) | Out-Null
        Invoke-XsimTool 'xelab' @('-s', 'accounting', 'work.tb_cache_accounting',
            'work.glbl', '-L', 'unisims_ver', '-L', 'xpm') | Out-Null
        # XSim 2022.2 can exit with status 0 even after a Verilog $fatal.
        $log = Invoke-XsimTool 'xsim' @('accounting', '-runall')
        $log -split '\r?\n' | Select-String 'READERS_OK|WORKLOAD_OK|CACHE_ACCOUNTING_PASS|Fatal:'
        if ($log -notmatch 'READERS_OK observed=6 reported=6') {
            throw "Reader check failed in $work`n$log"
        }
        if ($variant -eq 'RTL_clock_gating') {
            if ($log -notmatch 'CACHE_ACCOUNTING_PASS' -or $log -match 'Fatal:|ERROR:') {
                throw "Reference failed in $work`n$log"
            }
        } elseif ($log -notmatch 'WORKLOAD_OK readers=1111 observed=10 reported=6' -or
                  $log -notmatch 'Fatal: SNOOP_COUNT_MISMATCH' -or $log -match 'CACHE_ACCOUNTING_PASS|ERROR:') {
            throw "Expected mismatch missing in $work`n$log"
        }
    } finally {
        Pop-Location
    }
}
Write-Host 'Reproduced the expected mismatch only in RTL_inject_bug.'
