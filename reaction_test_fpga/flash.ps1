param(
    [Parameter(Mandatory=$true,Position=0)]
    [ValidateSet('m1','m2','m3','m4')][string]$Module,
    [string]$Cable='USB-Blaster [USB-0]'
)
$ErrorActionPreference='Stop'
$paths=@{
    m1='output_files/pker.sof'
    m2='proj_stroop/output_files/pker_stroop.sof'
    m3='proj_dual/output_files/pker_dual.sof'
    m4='proj_adaptive/output_files/pker_adaptive.sof'
}
$sof=Join-Path $PSScriptRoot $paths[$Module]
if (!(Test-Path -LiteralPath $sof -PathType Leaf)) { throw "Missing bitstream $sof" }
$pgm=(Get-Command quartus_pgm.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (!$pgm -and $env:QUARTUS_ROOTDIR) {
    $pgm=Join-Path $env:QUARTUS_ROOTDIR 'bin64/quartus_pgm.exe'
}
if (!$pgm -or !(Test-Path -LiteralPath $pgm -PathType Leaf)) { throw 'Add quartus_pgm.exe to PATH or set QUARTUS_ROOTDIR.' }
& $pgm -c $Cable -m jtag -o "p;$sof"
if ($LASTEXITCODE -ne 0) { throw "Programming failed ($LASTEXITCODE)" }
