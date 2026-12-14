$ErrorActionPreference='Stop'
$engine='E:\Neptune-Custom'
foreach($folder in 'logs','backups'){
 [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot $folder))|Out-Null
}
foreach($folder in 'temp','cache','logs','user-data','runtime'){
 [IO.Directory]::CreateDirectory((Join-Path $engine $folder))|Out-Null
}
$env:TEMP=Join-Path $engine 'temp'
$env:TMP=$env:TEMP
$csc=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$pslib=Get-ChildItem "$env:WINDIR\Microsoft.NET\assembly\GAC_MSIL\System.Management.Automation" -Recurse -Filter System.Management.Automation.dll |Select-Object -First 1
if(!$pslib){throw 'Install Windows PowerShell 5.1.'}
$src=Join-Path $PSScriptRoot 'source'
$out=Join-Path $PSScriptRoot 'Miogames.exe'
& $csc /nologo /target:winexe /platform:x64 "/out:$out" "/win32icon:$src\Miogames.ico" "/reference:$($pslib.FullName)" /reference:System.Windows.Forms.dll "$src\Bootstrap.cs"
if($LASTEXITCODE){throw 'Launcher compilation failed.'}
