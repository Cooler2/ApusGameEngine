param(
  [string]$OutDir=$env:OUTDIR,
  [string]$Fpc=$env:FPC,
  [switch]$NoRun
)

# Compile and run Windows/FPC engine smoke targets without touching source dirs.

$ErrorActionPreference='Stop'

$root=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if([string]::IsNullOrWhiteSpace($OutDir)){
  $OutDir=Join-Path $root 'tmp\engine5_fpc_engine_smoke'
}
if([string]::IsNullOrWhiteSpace($Fpc)){
  $Fpc='fpc'
}

$outFull=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
if(Test-Path $outFull){
  Remove-Item -LiteralPath $outFull -Recurse -Force
}
New-Item -ItemType Directory -Path $outFull | Out-Null

$flags=@(
  '-dSDL',
  '-dOPENGL',
  '-MDelphi',
  '-Sd',
  '-Sa',
  '-RIntel',
  "-Fu$root",
  "-Fu$(Join-Path $root 'extra')",
  "-Fu$(Join-Path $root 'extra\sdl2')",
  "-Fu$(Join-Path $root 'Base')",
  "-Fu$(Join-Path $root 'Base\extra')",
  '-Cr',
  '-Se1'
)

function Invoke-LoggedNative {
  param([string]$Command,[string[]]$Arguments)

  # Keep a failure code if the command cannot be started.
  $global:LASTEXITCODE=1
  & {
    # Windows PowerShell turns redirected stderr into non-terminating errors.
    $ErrorActionPreference='Continue'
    & $Command @Arguments
  } 2>&1 | ForEach-Object {
    if($_ -is [System.Management.Automation.ErrorRecord]){
      $_.Exception.Message
    } else {
      $_
    }
  }
}

function Invoke-FpcTarget {
  param(
    [string]$Target,
    [string]$UnitDir,
    [switch]$CompileOnly,
    [string[]]$CompilerFlags=$flags
  )

  $targetPath=Join-Path $root $Target
  $name=[IO.Path]::GetFileNameWithoutExtension($Target)
  $targetOut=Join-Path $outFull $name
  $log=Join-Path $outFull "$name.log"
  $exeName='engine-smoke.exe'
  New-Item -ItemType Directory -Path $targetOut | Out-Null

  $args=@()
  $args+=$CompilerFlags
  if($UnitDir){
    $args+="-Fu$(Join-Path $root $UnitDir)"
  }
  # -FE also for -Cn: without linking FPC leaves link<pid>.res and ppas.bat in the
  # exe output folder, which is otherwise the current one (the repository root)
  if($CompileOnly -or $NoRun){
    $args+='-Cn'
  } else {
    $args+='-gl'
    # A name such as TestNinePatch.exe can trigger Win32 installer detection.
    $args+="-o$exeName"
  }
  $args+="-FE$targetOut"
  $args+="-FU$targetOut"
  $args+=$targetPath

  Invoke-LoggedNative -Command $Fpc -Arguments $args > $log
  if($LASTEXITCODE -ne 0){
    $exitCode=$LASTEXITCODE
    Write-Host "[ FAIL ] $Target"
    Get-Content -LiteralPath $log -Tail 80
    exit $exitCode
  }

  if((-not $CompileOnly) -and (-not $NoRun)){
    $exe=Join-Path $targetOut $exeName
    Invoke-LoggedNative -Command $exe >> $log
    if($LASTEXITCODE -ne 0){
      $exitCode=$LASTEXITCODE
      Write-Host "[ FAIL ] $Target"
      Get-Content -LiteralPath $log -Tail 80
      exit $exitCode
    }
  }

  Write-Host "[ ---- ] $Target"
}

Invoke-FpcTarget 'tests/PlatformTest.dpr' -CompileOnly
Invoke-FpcTarget 'tests/OpenGL.dpr' -CompileOnly
Invoke-FpcTarget 'tests/TestTextEffects.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestTextFXStyle.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestImageReload.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestTextureUnits.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestTextureNPOT.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestShaderCustomization.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestBlendModes.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestFillShapes.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestStyleFill.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestPixelGrid.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestBlitScaled.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestCulling.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestSceneEffectBuffers.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestWindowSceneShow.dpr' -CompileOnly # needs a GL window: run locally
Invoke-FpcTarget 'tests/TestCursorHandles.dpr' -CompileOnly # needs an SDL window: run locally
Invoke-FpcTarget 'tests/TestFill.dpr'
Invoke-FpcTarget 'tests/TestTextMetrics.dpr'
Invoke-FpcTarget 'tests/TestStyle.dpr'
Invoke-FpcTarget 'tests/TestUIHint.dpr'
Invoke-FpcTarget 'tests/TestUIResize.dpr'
Invoke-FpcTarget 'tests/TestUIScript.dpr'
Invoke-FpcTarget 'tests/TestUIInspector.dpr'
Invoke-FpcTarget 'tests/TestUISlider.dpr'
Invoke-FpcTarget 'tests/TestTuner.dpr'
Invoke-FpcTarget 'tests/TestWindowLock.dpr' -CompilerFlags ($flags + '-dFREETYPE')
# Window and API consumers must not require a game loop or a font renderer.
$runtimeUnits=Get-ChildItem (Join-Path $outFull 'TestWindowLock') -Filter '*.ppu' |
  Where-Object { $_.Name -in 'Apus.Engine.Game.ppu','Apus.Engine.TextDraw.ppu' -or $_.Name -like '*freetype*' }
if($runtimeUnits){ throw "Unexpected API dependencies: $($runtimeUnits.Name -join ', ')" }
Invoke-FpcTarget 'tests/TestVirtualMouse.dpr'
Invoke-FpcTarget 'tests/TestNinePatch.dpr'
# build.cfg resolves its unit paths relative to the engine directory.
Push-Location $root
try {
  Invoke-FpcTarget 'tests/TestEngineTypes.dpr' -CompilerFlags @('-dHEADLESS','@build.cfg','-Cr','-Se1')
} finally {
  Pop-Location
}
# A static font import can survive smart linking through unit finalization.
$unexpected=Get-ChildItem (Join-Path $outFull 'TestEngineTypes') -Filter '*.ppu' |
  Where-Object { ($_.Name -like 'Apus.Engine.*' -and $_.Name -ne 'Apus.Engine.Materials.ppu') -or $_.Name -like '*freetype*' }
if($unexpected){ throw "Unexpected dependencies of Engine.Materials: $($unexpected.Name -join ', ')" }
Invoke-FpcTarget 'tests/TestSurface.dpr'
Invoke-FpcTarget 'tests/TestGpuLayout.dpr'
Invoke-FpcTarget 'tests/TestHttpGameClient.dpr'
Invoke-FpcTarget 'tests/TestUdpTransport.dpr'
Invoke-FpcTarget 'tests/TestMesh3D.dpr'
Invoke-FpcTarget 'tests/TestMeshOps.dpr'
Invoke-FpcTarget 'tests/TestTransform.dpr'
Invoke-FpcTarget 'tests/TestObjMesh.dpr'
Invoke-FpcTarget 'tests/TestAemLoader.dpr'
Invoke-FpcTarget 'tests/TestSteam.dpr' # no steam_api library here: checks the unavailable path

Write-Host ''
Write-Host 'SUMMARY: Windows/FPC engine smoke targets passed'
