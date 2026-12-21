$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Find-SdkBinDir {
    $kitsRoot = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
    if (Test-Path $kitsRoot) {
        $candidates = Get-ChildItem -Path $kitsRoot -Directory |
            Where-Object { $_.Name -match '^\d+\.\d+\.\d+\.\d+$' } |
            Sort-Object { [version]$_.Name } -Descending
        foreach ($dir in $candidates) {
            $x64 = Join-Path $dir.FullName 'x64'
            if ((Test-Path (Join-Path $x64 'MakePri.exe')) -and (Test-Path (Join-Path $x64 'MakeAppX.exe'))) {
                return $x64
            }
        }
    }

    $makePri = Get-Command 'MakePri.exe' -ErrorAction SilentlyContinue
    $makeAppx = Get-Command 'MakeAppX.exe' -ErrorAction SilentlyContinue
    if ($makePri -and $makeAppx) {
        return Split-Path -Parent $makeAppx.Source
    }

    throw 'Windows SDK tools (MakePri.exe and MakeAppX.exe) not found. Install the Windows 10/11 SDK.'
}

$sdkBinDir = Find-SdkBinDir
$makePriExe = Join-Path $sdkBinDir 'MakePri.exe'
$makeAppxExe = Join-Path $sdkBinDir 'MakeAppX.exe'

$solutionPath = $PSScriptRoot
$sourcePath = Join-Path $solutionPath 'src'
$appVDrive = Join-Path $sourcePath 'VFS\AppVPackageDrive'
$outputDir = Join-Path $solutionPath 'AppPackages'
$msixPath = Join-Path $outputDir 'UnikeyVietnameseKeyboard.msix'

$unikeyReleaseRoot = 'https://www.unikey.org/assets/release/'
$unikeyFileName = 'unikey46RC2-230919-win64.zip'
$zipPath = Join-Path $sourcePath $unikeyFileName

Push-Location $solutionPath
try {
    if (Test-Path $appVDrive) {
        Remove-Item -Path $appVDrive -Recurse -Force
    }
    New-Item -Path $appVDrive -ItemType Directory -Force | Out-Null

    Invoke-WebRequest -Uri "$unikeyReleaseRoot$unikeyFileName" -OutFile $zipPath -UseBasicParsing
    Expand-Archive -Path $zipPath -DestinationPath $appVDrive -Force
    Remove-Item -Path $zipPath -Force

    if (-not (Test-Path (Join-Path $appVDrive 'UniKeyNT.exe'))) {
        throw "Expected UniKeyNT.exe not found in $appVDrive after extracting $unikeyFileName."
    }

    Set-Location $sourcePath
    Get-ChildItem -Path $sourcePath -Filter 'resources*.pri' -ErrorAction SilentlyContinue | Remove-Item -Force
    & $makePriExe new /pr . /cf (Join-Path $solutionPath 'config\priconfig.xml') /o
    if ($LASTEXITCODE -ne 0) {
        throw "MakePri failed with exit code $LASTEXITCODE."
    }

    Set-Location $solutionPath
    New-Item -Path $outputDir -ItemType Directory -Force | Out-Null
    & $makeAppxExe pack /d $sourcePath /p $msixPath /o
    if ($LASTEXITCODE -ne 0) {
        throw "MakeAppX failed with exit code $LASTEXITCODE."
    }

    Write-Host "Successfully built $msixPath"
}
finally {
    if (Test-Path $zipPath) {
        Remove-Item -Path $zipPath -Force -ErrorAction SilentlyContinue
    }
    Pop-Location
}
