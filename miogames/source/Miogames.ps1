param([switch]$SelfTest)
$ErrorActionPreference='Stop'
$script:Root=Split-Path -Parent $PSScriptRoot
$script:EngineRoot='E:\Neptune-Custom'
$env:TEMP=Join-Path $script:EngineRoot 'temp';$env:TMP=$env:TEMP
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase,System.Windows.Forms
trap {
 $_ | Out-String | Add-Content (Join-Path $script:Root 'logs\launcher-errors.log')
 if(-not $SelfTest){[System.Windows.MessageBox]::Show($_.Exception.Message,'Miogames startup error') | Out-Null}
 exit 1
}
$script:ConfigPath=Join-Path $script:Root 'settings.json'
. (Join-Path $PSScriptRoot 'FrameGen.ps1')
$script:Config=@{Mfg='Off';Game='';Profile='Balanced';Resolution='1920x1080';Dlss='Balanced';Fps='30';World='Standard'}
. (Join-Path $PSScriptRoot 'Tuning.ps1')
Read-Tuning @{} $script:Config
if(Test-Path -LiteralPath $script:ConfigPath){
 try{$saved=Get-Content -Raw -LiteralPath $script:ConfigPath | ConvertFrom-Json;foreach($key in @($script:Config.Keys)){if($saved.PSObject.Properties.Name -contains $key){$script:Config[$key]=[string]$saved.$key}}}catch{}
}
Read-Tuning $script:Config $script:Config
foreach($rule in @(@('Mfg','Off','2x','3x','4x'),@('Resolution','1280x720','1920x1080','2560x1440'),@('Dlss','Performance','Balanced','Quality'),@('Fps','30','40','60'),@('World','Reduced','Standard','City 30'))){if($script:Config[$rule[0]] -notin $rule[1..($rule.Count-1)]){$script:Config[$rule[0]]=$rule[1]}}
$script:Process=$null;$script:Mode='';$script:Started=Get-Date;$script:CurrentLog='';$script:StopRequested=$false
$script:Window=[Windows.Markup.XamlReader]::Load([Xml.XmlReader]::Create((Join-Path $PSScriptRoot 'Launcher.xaml')))
$script:UI=@{}
foreach($name in @('TuneDistance','TunePedestrians','TuneVehicles','TuneTextures','TuneClarity','TuneFilterMode','TuneScreenMode','TuneLatency','TuneStreaming','CityTune','SharpTune','ClearTune','TuneHint','ApplyTune','Motion','QuickOff','Quick2x','Quick3x','Quick4x','QuickModes','ModCaption','VerifySetup','FgMode','FgStatus','ApplyFg','Tabs','Sun','AdaptiveCard','Now','FpsGraph','TimeGraph','Loads','Budgets','ShaderInfo','ShaderBar','AdaptiveStatus','Optimize','Recover','Comparison','EngineBadge','HomeSummary','SmoothCard','BalancedCard','QualityCard','BrowseGame','GamePath','Play','Menyoo','Stop','Status','Fps','Ram','FrameTime','GpuName','CpuName','MemoryName','Resolution','DlssMode','FrameCap','WorldDetail','SaveGraphics','OpenSaves','BackupSaves','OpenBackups','Snapshots','RestoreSave','SaveStatus','LogPath','Pacing','Workload','OpenLogs','LogText','CheckEngine','OpenProject','SystemStatus')){
 $script:UI[$name]=$script:Window.FindName($name);if(-not $script:UI[$name]){throw "Missing UI element $name"}
}
. (Join-Path $PSScriptRoot 'Monitor.ps1')
$script:MotionFile=Join-Path $script:Root 'pause-scene.flag'
$script:SceneEnabled=!(Test-Path -LiteralPath $script:MotionFile)
$script:ScenePlaying=$null
$script:SceneAllowed=$true
function Set-Sunset([bool]$animate){
 $script:SceneAllowed=$animate
 Update-ViceScene
}
function Update-ViceScene {
 $run=$script:Window.IsActive -and $script:SceneAllowed -and $script:SceneEnabled -and $script:Window.WindowState -ne 'Minimized' -and $script:UI.Tabs.SelectedIndex -le 0 -and [Windows.SystemParameters]::ClientAreaAnimation
 $script:UI.Motion.Content=if(!$script:SceneEnabled){'Play scene'}elseif($run){'Pause scene'}else{'Scene paused'}
 if($script:ScenePlaying -eq $run){return}
 $script:ScenePlaying=$run
 foreach($row in @(@('Gulls',-48,52,28),@('East',-1380,1600,62))){
  $name=$row[0];$node=$script:Window.FindName($name)
  $anim=$null
  if($run){
   $anim=[Windows.Media.Animation.DoubleAnimation]::new()
   $anim.From=$row[1];$anim.To=$row[2];$anim.Duration=[Windows.Duration]::new([timespan]::FromSeconds($row[3]))
   $anim.AutoReverse=$name -notin 'East','West'
   $anim.RepeatBehavior=[Windows.Media.Animation.RepeatBehavior]::Forever
   if(!$anim.AutoReverse){$anim.BeginTime=[timespan]::FromSeconds(-$row[3]*0.47)}
   [Windows.Media.Animation.Timeline]::SetDesiredFrameRate($anim,8)
  }
  if($name -eq 'Sun'){$node.BeginAnimation([Windows.UIElement]::OpacityProperty,$anim)}
  else{
   if($node.RenderTransform.IsFrozen){$node.RenderTransform=$node.RenderTransform.Clone()}
   $node.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::XProperty,$anim)
  }
 }
}
$script:UI.Motion.Add_Click({
 try{
  if($script:SceneEnabled){[IO.File]::WriteAllText($script:MotionFile,'paused')}
  elseif([IO.File]::Exists($script:MotionFile)){[IO.File]::Delete($script:MotionFile)}
  $script:SceneEnabled=!$script:SceneEnabled; Update-ViceScene
 }catch{Show-Error $_}
})
$script:Window.Add_StateChanged({Update-ViceScene})
$script:Window.Add_Activated({Update-ViceScene})
$script:Window.Add_Deactivated({Update-ViceScene})
$script:UI.Tabs.Add_SelectionChanged({param($sender,$e) if($e.OriginalSource -eq $script:UI.Tabs){Update-ViceScene}})
function Get-EngineEnvironment($cfg) {
 $vars=@{
 MIO_MONITOR_DIR=(Join-Path $script:Root 'logs');MIO_ADAPTIVE=$(if($cfg.Profile -eq 'Adaptive' -and $cfg.Fps -eq '30'){'1'}else{'0'});LARP_WARM_MANIFEST='1'
 LARP_GAME_DIR=$(if($cfg.Game){Split-Path -Parent $cfg.Game}else{""});LARP_CACHE_DIR=(Join-Path $script:EngineRoot 'cache');LARP_DATA_DIR=(Join-Path $script:EngineRoot 'user-data')
 LARP_DLSS_PATH=(Join-Path $script:EngineRoot 'runtime\dlss');LARP_SHADER_REPLACE=(Join-Path $script:EngineRoot 'runtime\shader-replace-055')
 LARP_RESOLUTION=$cfg.Resolution;LARP_UPSCALER='dlss';LARP_UPSCALER_SCALE=@{Performance='0.5';Balanced='0.58';Quality='0.6667'}[$cfg.Dlss]
 LARP_FRAME_RATE=$cfg.Fps;LARP_FRAME_GENERATION='off';LARP_RT='hardware';LARP_NO_MODS='1';LARP_PROMPTS='xbox';RUST_LOG='info'
 }
 if($cfg.World -eq 'City 30'){$vars.LARP_DSTORAGE_WORKERS='2';$vars.LARP_INFLATE_STATS='0';$vars.LARP_DRAW_SCALE='0.7';$vars.LARP_CROWD_DENSITY='0.65';$vars.LARP_TRAFFIC_DENSITY='0.65'} elseif($cfg.World -eq 'Reduced'){$vars.LARP_DRAW_SCALE='0.8';$vars.LARP_CROWD_DENSITY='0.85';$vars.LARP_TRAFFIC_DENSITY='0.85'}
 else{$vars.LARP_DRAW_SCALE='1';$vars.LARP_CROWD_DENSITY='1';$vars.LARP_TRAFFIC_DENSITY='1'}
 if($vars.MIO_ADAPTIVE -eq '1' -or ($cfg.Profile -eq 'Smooth' -and $cfg.World -eq 'City 30')){
  $vars.LARP_ARENA_KEEP='64'
  $vars.LARP_INFLATE_CACHE_MB='16'
  $vars.LARP_INFLATE_STATS='0'
  $vars.LARP_PIPELINE_WORKERS='3'
  $vars.LARP_IN_WORLD_PIPELINE_WORKERS='2'
  $vars.MIO_POLICY='ram16-v3'
  if($cfg.World -eq 'City 30'){
   $vars.LARP_DRAW_SCALE='0.625'
   $vars.LARP_CROWD_DENSITY='0.57'
   $vars.LARP_TRAFFIC_DENSITY='0.57'
  }
 }
 Add-Tuning $cfg $vars
 return $vars
}
function Parse-Meter([string]$text) {
 $m=[regex]::Matches($text,'(?m)\b(?<fps>\d+\.\d+) fps, (?<ms>\d+\.\d+) ms/frame')
 if($m.Count){return @{Fps=$m[$m.Count-1].Groups['fps'].Value;Ms=$m[$m.Count-1].Groups['ms'].Value}}
 return $null
}
function Update-Performance([string]$text){
 $script:UI.Pacing.Text='Waiting for frame samples'
 $script:UI.Workload.Text='No draw data yet'
 $rows=[regex]::Matches($text,'(?m)host: ([0-9.]+) fps, ([0-9.]+) ms/frame[^\r\n]*?(\d+) draws/frame; dropped per frame: (\d+) without a host pipeline \((\d+) being made\), (\d+) indirect')
 if(!$rows.Count){return}
 $r=$rows[$rows.Count-1]
 $g=$r.Groups
 $line="Latest sample   $($g[1].Value) FPS   /   $($g[2].Value) ms"
 $times=[regex]::Matches($text.Substring(0,$r.Index),'(?m)times between presents over (\d+) frames:[^\r\n]*?95th percentile ([0-9.]+), 99th ([0-9.]+), longest ([0-9.]+)')
 if($times.Count){
  $last=$times[$times.Count-1]
  if(($r.Index-$last.Index) -lt 600){
   $v=$last.Groups
   $line+="   /   P95 $($v[2].Value) ms   /   Worst $($v[4].Value) ms"
  }
 }
 $script:UI.Pacing.Text=$line
 $script:UI.Workload.Text="$($g[3].Value) draws/frame   ·   $($g[5].Value) pipelines building   ·   Dropped/frame   $($g[4].Value) pipeline, $($g[6].Value) indirect"
}
function Read-PreviousPlay {
 $file=Get-ChildItem -LiteralPath (Join-Path $script:Root 'logs') -Filter '*.log' -File | Where-Object Name -Match '^(play|menyoo-test)-\d{8}-' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
 if(!$file){return}
 $text=((Get-Content -LiteralPath $file.FullName -Tail 300 -ErrorAction SilentlyContinue) -join [Environment]::NewLine) -replace '\x1B\[[0-9;]*m',''
 $script:UI.LogPath.Text="Previous run  /  $($file.Name)"
 $script:UI.LogText.Text=$text
 Update-Performance $text;Show-Meters $text
}
function Save-Config {
 $tmp=$script:ConfigPath+'.tmp';$script:Config | ConvertTo-Json | Set-Content -LiteralPath $tmp -Encoding UTF8
 Move-Item -LiteralPath $tmp -Destination $script:ConfigPath -Force
}
function Set-Combo($combo,[string]$value){foreach($item in $combo.Items){if([string]$item.Content -eq $value){$combo.SelectedItem=$item;break}}}
function Show-QuickModes {
 $m=$script:Config.Mfg
 foreach($choice in 'Off','2x','3x','4x'){
  $b=$script:UI['Quick'+$choice]
  $b.Background=if($choice -eq $m){$script:Window.FindResource('Accent')}else{[Windows.Media.BrushConverter]::new().ConvertFromString('#30233F')}
 }
 $script:UI.Play.Content=if($m -eq 'Off'){'▶   PLAY MIOGAMES'}else{"▶   PLAY   /   MFG $m"}
 $script:UI.ModCaption.Text=if($m -eq 'Off'){'Play + Menyoo'}else{"Menyoo + MFG $m"}
}
# Inspired by DarlingLucia launcher hardware.rs. On demand only.
function Get-MioReadiness {
 $lines=@()
 try {
  $mem=Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 3
  $lines+=('Free RAM {0:N1} GB  /  Virtual memory available {1:N1} GB' -f ($mem.FreePhysicalMemory/1MB),($mem.FreeVirtualMemory/1MB))
  if($mem.FreeVirtualMemory -lt 6*1024*1024){$lines+='Below launch threshold. Close other apps before playing.'}
  elseif($mem.FreePhysicalMemory -lt 1536*1024){$lines+='Low free RAM. Close unused apps or try Adaptive.'}
 }catch{$lines+='Memory information unavailable.'}
 try{
  $drive=[IO.DriveInfo]::new([IO.Path]::GetPathRoot($script:EngineRoot))
  $lines+=('{0} free space {1:N1} GB' -f $drive.Name,$($drive.AvailableFreeSpace/1GB))
 }catch{$lines+='Disk information unavailable.'}
 $missing=@()
 foreach($name in 'vodka.exe','D3D12\D3D12Core.dll','dlss\nvngx_dlss.dll','SDL3.dll'){
  if(!(Test-Path -LiteralPath (Join-Path $script:EngineRoot "runtime\$name") -PathType Leaf)){$missing+=$name}
 }
 if(!(Test-Path -LiteralPath $script:Config.Game -PathType Leaf)){$missing+='game executable'}
 if($missing.Count){$lines+=('Missing files: '+($missing -join ', '))}
 else{$lines+='Engine, game executable, D3D12, DLSS and SDL3 found.'}
 try{$lines+=Test-PlayFiles}catch{$lines+=$_.Exception.Message}
 return ($lines -join [Environment]::NewLine)
}
function Test-PlayFiles {
 $v=Get-EngineEnvironment $script:Config
 Set-FgLaunch $v $script:Config.Mfg
 $normal=$v.LARP_DATA_DIR
 Set-MenyooEnvironment $v $false
 if($normal -eq $v.LARP_DATA_DIR -or $v.LARP_NO_MODS -ne '0' -or $v.LARP_FRAME_GENERATION -ne $script:Config.Mfg){throw 'Combined launch settings failed'}
 if(!(Test-Path -LiteralPath (Join-Path $v.LARP_DATA_DIR '7952987A'))){
  if(Test-Path -LiteralPath $v.LARP_DATA_DIR){throw 'Menyoo save missing. Check the separate save folder.'}
  if(!(Test-Path -LiteralPath (Join-Path $normal '7952987A'))){throw 'No story save to copy.'}
  $save='Save will be copied on first launch.'
 }else{$save='Separate save found.'}
 $result=if($script:Config.Mfg -eq 'Off'){'MFG off'}else{"MFG $($script:Config.Mfg) files verified"}
 return "$result. Menyoo files verified. $save"
}
function Refresh-Profile {
 Show-QuickModes;Show-Tuning
 Set-Combo $script:UI.FgMode $script:Config.Mfg
 if(!(Is-Running)){$script:UI.FgStatus.Text="Next Play / MFG $($script:Config.Mfg)  |  Engine FPS excludes generated frames"}
 $script:UI.GamePath.Text=$script:Config.Game
 Set-Combo $script:UI.Resolution $script:Config.Resolution;Set-Combo $script:UI.DlssMode $script:Config.Dlss
 Set-Combo $script:UI.FrameCap $script:Config.Fps;Set-Combo $script:UI.WorldDetail $script:Config.World
 $label=switch($script:Config.Profile){'Smooth'{'Performance'} 'Quality'{'Cinematic'} default{$script:Config.Profile}}
 $script:UI.HomeSummary.Text="$label  /  $($script:Config.Resolution)  /  DLSS $($script:Config.Dlss)  /  $($script:Config.Fps) FPS target"
 if(@($script:Tuning.Keys|Where-Object {$script:Config[$_] -ne 'Default'}).Count){$script:UI.HomeSummary.Text+='  /  Tuned'}
 foreach($p in @('Adaptive','Smooth','Balanced','Quality')){$script:UI[$p+'Card'].Background=[Windows.Media.BrushConverter]::new().ConvertFromString($(if($script:Config.Profile -eq $p){'#66365E'}else{'#30233F'}))}
}
function Choose-Profile([string]$profile) {
 foreach($k in 'Distance','Pedestrians','Vehicles'){$script:Config[$k]='Default'}
 $script:Config.Profile=$profile;$script:Config.Resolution='1920x1080';$script:Config.Fps='30'
 $script:Config.Dlss=@{Adaptive='Performance';Smooth='Performance';Balanced='Balanced';Quality='Quality'}[$profile]
 $script:Config.World=$(if($profile -in @('Smooth','Adaptive')){'City 30'}else{'Standard'})
 Save-Config;Refresh-Profile;$script:UI.Status.Text="Settings saved for the next launch."
}
function Show-Error($errorRecord){$script:UI.Status.Text=[string]$errorRecord.Exception.Message;[Windows.MessageBox]::Show($script:Window,[string]$errorRecord.Exception.Message,'Miogames') | Out-Null}
function Is-Running {return ($null -ne $script:Process -and -not $script:Process.HasExited)}
function Get-MioSha256([string]$FilePath) {
 $hash=[Security.Cryptography.SHA256]::Create()
 try{
  $stream=[IO.File]::OpenRead($FilePath)
  try{return [BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-','')}
  finally{$stream.Dispose()}
 }finally{$hash.Dispose()}
}

function Set-MenyooEnvironment($vars,[bool]$prepare){
 $dir='E:\Neptune-Custom\mods\MenyooVI'
 $hashes=@{'ViceHook.dll'='8FA18BCB25CFAE32BA243EAEAAC2CC0BCC85A6316BC8F8BC5D1478B4FA289DE2';'Menyoo.asi'='5490A8C6C1C70E11185FB0761AA0B84C38F3C51F97D7DA94D9A4603D814B882F'}
 foreach($name in $hashes.Keys){
  if((Get-MioSha256 (Join-Path $dir $name)) -ne $hashes[$name]){throw "Menyoo file changed: $name"}
 }
 foreach($location in @($dir,(Join-Path $script:EngineRoot 'runtime\mods'))){
  if(Test-Path -LiteralPath $location){
   foreach($file in (Get-ChildItem -Force -LiteralPath $location -File)){
    if($file.Extension -in '.dll','.asi' -and ($location -ne $dir -or !$hashes.ContainsKey($file.Name))){throw "Unexpected mod: $($file.Name). Use normal Play."}
   }
  }
 }
 if(!(Test-Path "$dir\menyooStuff\locations.txt")){throw 'Menyoo data missing'}
 $save=Join-Path $script:EngineRoot 'menyoo-data'
 if($prepare -and !(Test-Path $save)){
  $tmp=$save+'-'+[guid]::NewGuid()
  $null=New-Item -ItemType Directory -Path $tmp
  Copy-Item -LiteralPath (Join-Path $vars.LARP_DATA_DIR '7952987A') -Destination $tmp -Recurse -Force
  [IO.Directory]::Move($tmp,$save)
 }
 if($prepare -and !(Test-Path "$save\7952987A")){throw 'Menyoo save copy unavailable'}
 $vars.LARP_DATA_DIR=$save
 $vars.LARP_MODS_DIR=$dir
 $vars.LARP_NO_MODS='0'
 $vars.MIO_POLICY=([string]$vars.MIO_POLICY)+'-MenyooVI'
}
function Start-Engine([bool]$checkOnly=$false,[bool]$menyoo=$false) {
 if(Is-Running){return}
 $exe=Join-Path $script:EngineRoot 'runtime\vodka.exe'
 if(-not (Test-Path -LiteralPath $exe)){throw 'Custom engine not found. Open System to check the configured engine folder.'}
 if(!$script:Config.Game -or !(Test-Path -LiteralPath $script:Config.Game -PathType Leaf)){throw 'Choose your game executable with Browse first.'}
 if(-not $checkOnly){
  if(Get-Process vodka,larp,neptune-engine -ErrorAction SilentlyContinue){throw 'Another engine is running. Close the game before starting a new session.'}
  $vertexGame=Get-CimInstance Win32_Process -Filter "Name='Vertex.exe'" | Where-Object CommandLine -match '--engine'
  if($vertexGame){throw 'A Vertex game session is running. Close it before starting Miogames.'}
  $mem=Get-CimInstance Win32_OperatingSystem
  if($mem.FreeVirtualMemory -lt 6*1024*1024){throw 'Less than 6 GB commit headroom. Close other apps before playing.'}
 }
 Save-Config
 $digest=Get-MioSha256 $exe
 $vars=Get-EngineEnvironment $script:Config
 if(!$checkOnly){Set-FgLaunch $vars $script:Config.Mfg}
 if($menyoo -and !$checkOnly){Set-MenyooEnvironment $vars $true}
 Get-ChildItem Env: | Where-Object Name -match '^(MIO_|LARP_|VERTEX_|VICTORY_|NEPTUNE_VERIFY_ONLY)' | ForEach-Object {Remove-Item -LiteralPath ('Env:\'+$_.Name)}
 foreach($key in $vars.Keys){[Environment]::SetEnvironmentVariable($key,[string]$vars[$key],'Process')}
 $script:Mode=$(if($checkOnly){'check'}else{'play'})
 $script:CurrentLog=Join-Path $script:Root ('logs\'+$script:Mode+'-'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff')+'.log')
 $arguments=$(if($checkOnly){@('config')}else{@('run',('"'+$script:Config.Game+'"'),'--execute','--console','series-s','--card-budget','11264','--','-skipToIIS')})
 $script:Process=Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory (Join-Path $script:EngineRoot 'runtime') -RedirectStandardError $script:CurrentLog -RedirectStandardOutput ($script:CurrentLog+'.stdout.txt') -PassThru -WindowStyle Hidden
 $script:Timer.Start();$script:FgRequested=$vars.LARP_FRAME_GENERATION
 if(!$checkOnly){$script:UI.FgStatus.Text="MFG $script:FgRequested / Engine FPS excludes generated frames"}
 Set-Sunset $false;$script:MaxQueue=0
 $null=$script:Process.Handle;$script:Started=Get-Date;$script:StopRequested=$false
 $script:UI.QuickModes.IsEnabled=$false;$script:UI.Menyoo.IsEnabled=$false;$script:UI.Play.IsEnabled=$false;$script:UI.CheckEngine.IsEnabled=$false;$script:UI.Stop.IsEnabled=-not $checkOnly
 $script:UI.Status.Text=$(if($checkOnly){'Checking engine paths. No game will launch.'}elseif($menyoo){'Menyoo / F3 or RB + D-pad left / Launcher closes on game start'}else{'Preparing shaders. Miogames closes when the game window opens.'})
 Update-Performance '';$script:UI.LogText.Clear();$script:UI.LogPath.Text=$script:CurrentLog;$script:UI.Fps.Text='—';$script:UI.Ram.Text='—'
 @{Started=$script:Started.ToString('o');Mode=$script:Mode;Pid=$script:Process.Id;Engine=$exe;EngineSHA256=$digest;Config=$script:Config;Environment=$vars;Log=$script:CurrentLog} | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $script:Root 'last-session.json')
}
function Refresh-Snapshots {
 $script:UI.Snapshots.Items.Clear()
 Get-ChildItem -LiteralPath (Join-Path $script:Root 'backups') -Directory | Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'complete')} | Sort-Object Name -Descending | ForEach-Object {$null=$script:UI.Snapshots.Items.Add($_.Name)}
}
function New-Snapshot {
 if((Is-Running) -or (Get-Process vodka,larp,neptune-engine -ErrorAction SilentlyContinue)){throw 'Close the game before copying saves.'}
 $source=Join-Path $script:EngineRoot 'user-data\7952987A'
 $folder=Join-Path $script:Root ('backups\save-'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
 New-Item -ItemType Directory -Path $folder | Out-Null
 Copy-Item -LiteralPath $source -Destination $folder -Recurse -Force
 New-Item -ItemType File -Path (Join-Path $folder 'complete') | Out-Null
 Refresh-Snapshots
 return $folder
}
function Open-Folder([string]$path){Start-Process explorer.exe -ArgumentList ('"'+$path+'"') | Out-Null}
foreach($mode in 'Off','2x','3x','4x'){
 $script:UI['Quick'+$mode].Add_Click({param($sender,$eventArgs)
  try{
   if(Is-Running){return}
   $next=[string]$sender.Content
   if($next -ne 'Off'){Assert-FgFiles}
   $old=$script:Config.Mfg;$script:Config.Mfg=$next
   try{Save-Config}catch{$script:Config.Mfg=$old;throw}
   Refresh-Profile
   $script:UI.Status.Text="MFG $next saved for both Play buttons. Profile unchanged."
  }catch{Show-Error $_}
 })
}
$script:UI.VerifySetup.Add_Click({try{$script:UI.Status.Text=Get-MioReadiness}catch{$script:UI.Status.Text=$_.Exception.Message}})
$script:UI.TuneClarity.Add_SelectionChanged({$script:UI.TuneFilterMode.IsEnabled=$script:UI.TuneClarity.SelectedItem.Content -ne 'Off'})
$script:UI.CityTune.Add_Click({Set-TuneDraft @{Distance='60%';Pedestrians='50%';Vehicles='50%'};$script:UI.TuneHint.Text='Preview / 60% distance, 50% crowds and traffic. Save to apply. Adaptive switches to fixed Performance.'})
$script:UI.SharpTune.Add_Click({Set-TuneDraft @{Clarity='20%';FilterMode='RCAS'};$script:UI.TuneHint.Text='Preview / RCAS at 20%. Save to apply.'})
$script:UI.ClearTune.Add_Click({$reset=@{};Read-Tuning @{} $reset;Set-TuneDraft $reset;$script:UI.TuneHint.Text='Preview / Profile and engine defaults. Save to apply.'})
$script:UI.ApplyTune.Add_Click({try{Save-Tuning}catch{Show-Error $_}})
if($SelfTest){
 $demo=$script:Config.Clone();$demo.Profile='Custom';$demo.Distance='60%';$demo.Vehicles='50%';$demo.Pedestrians='50%';$demo.Textures='-1 level';$demo.Clarity='20%';$demo.FilterMode='RCAS';$demo.Latency='Off';$demo.Mfg='2x';$demo.ScreenMode='Windowed'
 $v=Get-EngineEnvironment $demo
 if($v.LARP_DRAW_SCALE -ne '0.6' -or $v.LARP_TRAFFIC_DENSITY -ne '0.5' -or $v.LARP_CROWD_DENSITY -ne '0.5' -or $v.LARP_SHARPENER -ne 'rcas' -or $v.LARP_SHARPENING -ne '0.2' -or $v.LARP_TEXTURE_DETAIL -ne '1' -or $v.LARP_DISPLAY_MODE -ne 'windowed' -or $v.ContainsKey('LARP_REFLEX')){throw 'Tuning failed'}
 $demo.Mfg='Off';if((Get-EngineEnvironment $demo).LARP_REFLEX -ne 'off'){throw 'Reflex mapping failed'}
 Read-Tuning @{} $script:Config
 $demo.Streaming='Below normal'
 if((Get-EngineEnvironment $demo).LARP_DSTORAGE_PRIORITY -ne 'below'){throw 'Streaming setting failed'}
 $demo.Streaming='Default'
 if((Get-EngineEnvironment $demo).ContainsKey('LARP_DSTORAGE_PRIORITY')){throw 'Streaming reset failed'}
 'PASS: streaming priority, tuning controls and Reflex compatibility'
 if(Test-Path $script:FgRoot){Test-FgMapping}
 if(Test-Path (Join-Path $script:EngineRoot 'mods\MenyooVI')){
 $standard=Get-EngineEnvironment $script:Config
 $modded=Get-EngineEnvironment $script:Config
 Set-MenyooEnvironment $modded $false
 if($standard.LARP_NO_MODS -ne '1' -or $modded.LARP_NO_MODS -ne '0' -or $standard.LARP_DATA_DIR -eq $modded.LARP_DATA_DIR -or !$script:UI.Menyoo){throw 'Menyoo isolation failed'}
 Write-Output 'Menyoo hashes, button and isolated data paths passed'
 }

 Set-Sunset $true;Set-Sunset $false
 $fixed=$script:Config.Clone();$fixed.Profile='Smooth';$fixed.World='City 30';$fixed.Fps='30'
 $envCheck=Get-EngineEnvironment $fixed
 if($envCheck.MIO_ADAPTIVE -ne '0' -or $envCheck.LARP_ARENA_KEEP -ne '64' -or $envCheck.LARP_INFLATE_STATS -ne '0' -or $envCheck.LARP_DRAW_SCALE -ne '0.625' -or $envCheck.LARP_TRAFFIC_DENSITY -ne '0.57'){throw 'Fixed Performance limits failed'}
 Refresh-Profile
 Write-Output $script:UI.HomeSummary.Text
 $sim=$script:Config.Clone();$sim.Profile='Adaptive';$sim.Fps='30'
 if((Get-EngineEnvironment $sim).MIO_ADAPTIVE -ne '1'){throw 'Adaptive missing'}
 $sim.World='City 30';$check=Get-EngineEnvironment $sim
 if($check.LARP_ARENA_KEEP -ne '64' -or $check.LARP_INFLATE_CACHE_MB -ne '16' -or $check.LARP_PIPELINE_WORKERS -ne '3' -or $check.LARP_DRAW_SCALE -ne '0.625' -or $check.LARP_FRAME_GENERATION -ne 'off'){throw 'Adaptive settings failed'}
 $sim.Fps='60';if((Get-EngineEnvironment $sim).ContainsKey('LARP_ARENA_KEEP')){throw 'Adaptive leak'}
 $sim.Fps='60';if((Get-EngineEnvironment $sim).MIO_ADAPTIVE -ne '0'){throw 'Adaptive forced'}
 Show-Meters 'MIO sample fps=28.40 draws=3333 prep=1.20 wait=2.00 vram=6890 budget=9900 free=3000 pending=20 level=1 pressure=false'
 if($script:UI.FpsGraph.Points.Count -ne 1 -or $script:UI.ShaderBar.Value -ne 0){throw 'Meter error'}
 Show-Comparison
 Write-Output $script:UI.Comparison.Text
 $example="host: times between presents over 133 frames: shortest 34.4 ms, median 37.7, 95th percentile 40.4, 99th 40.9, longest 40.9; change from one to the next: median 1.4 ms"+[Environment]::NewLine+"host: 25.9 fps, 38.5 ms/frame (6.5 ms preparing), 4555 draws/frame; dropped per frame: 0 without a host pipeline (3 being made), 2 indirect executions"
 Update-Performance $example
 if($script:UI.Pacing.Text -notmatch 'P95 40.4 ms' -or $script:UI.Workload.Text -notmatch '4555 draws/frame' -or $script:UI.Workload.Text -notmatch '2 indirect'){throw 'Frame sample mismatch'}
 Update-Performance 'loading'
 if($script:UI.Pacing.Text -match '40.4'){throw 'Stale frame data'}

 $cfg=@{Game='E:\Game Folder\game.exe';Resolution='1920x1080';Dlss='Performance';Fps='30';World='Reduced'}
 $v=Get-EngineEnvironment $cfg
 if($v.LARP_UPSCALER_SCALE -ne '0.5' -or $v.LARP_DRAW_SCALE -ne '0.8' -or $v.LARP_FRAME_GENERATION -ne 'off'){throw 'Profile mapping failed'}
 $cfg.World='City 30';$v=Get-EngineEnvironment $cfg;if($v.LARP_DSTORAGE_WORKERS -ne '2' -or $v.LARP_DRAW_SCALE -ne '0.7' -or $v.LARP_CROWD_DENSITY -ne '0.65' -or $v.LARP_TRAFFIC_DENSITY -ne '0.65'){throw 'City profile mismatch'};$cfg.World='Standard';$cfg.Dlss='Quality';$v=Get-EngineEnvironment $cfg
 if($v.LARP_DRAW_SCALE -ne '1' -or $v.LARP_UPSCALER_SCALE -ne '0.6667'){throw 'Profile reset failed'}
 $m=Parse-Meter '20.1 fps, 49.8 ms/frame 30.0 fps, 33.3 ms/frame'
 if($m.Fps -ne '30.0' -or (Parse-Meter 'No samples yet')){throw 'Meter parsing failed'}
 $exe=Join-Path $script:EngineRoot 'runtime\vodka.exe'; & $exe --help | Out-Null;if($LASTEXITCODE -ne 0){throw 'Engine CLI failed'}
 'PASS: XAML load, named controls, profile mappings/reset, last-meter parsing, missing-meter handling, engine --help.'
 exit 0
}
$script:UI.AdaptiveCard.Add_Click({try{Choose-Profile 'Adaptive'}catch{Show-Error $_}})
$script:UI.Optimize.Add_Click({try{Choose-Profile 'Adaptive';$script:UI.Tabs.SelectedIndex=0}catch{Show-Error $_}})
$script:UI.Recover.Add_Click({try{if(Restore-MioSettings){$script:UI.Status.Text='Last stable settings restored.';$script:UI.Tabs.SelectedIndex=0}}catch{Show-Error $_}})
$script:UI.SmoothCard.Add_Click({try{Choose-Profile 'Smooth'}catch{Show-Error $_}})
$script:UI.BalancedCard.Add_Click({try{Choose-Profile 'Balanced'}catch{Show-Error $_}})
$script:UI.QualityCard.Add_Click({try{Choose-Profile 'Quality'}catch{Show-Error $_}})
$script:UI.BrowseGame.Add_Click({try{$dialog=[Microsoft.Win32.OpenFileDialog]::new();$dialog.Filter='Game executable (*.exe)|*.exe';$dialog.Title='Choose your game executable';if($dialog.ShowDialog($script:Window)){$script:Config.Game=$dialog.FileName;Save-Config;Refresh-Profile}}catch{Show-Error $_}})
function Save-FgChoice {
 if(Is-Running){throw 'Close the running session before changing frame generation.'}
 $mode=[string]$script:UI.FgMode.SelectedItem.Content
 if($mode -ne 'Off'){Assert-FgFiles}
 $script:Config.Mfg=$mode
}
$script:UI.ApplyFg.Add_Click({try{
 Save-FgChoice;Save-Config;Refresh-Profile
 $script:UI.Status.Text="MFG $($script:Config.Mfg) saved for next Play. Graphics profile unchanged."
 $script:UI.Tabs.SelectedIndex=0
}catch{Show-Error $_}})
$script:UI.SaveGraphics.Add_Click({try{Save-FgChoice;$script:Config.Resolution=[string]$script:UI.Resolution.SelectedItem.Content;$script:Config.Dlss=[string]$script:UI.DlssMode.SelectedItem.Content;$script:Config.Fps=[string]$script:UI.FrameCap.SelectedItem.Content;$script:Config.World=[string]$script:UI.WorldDetail.SelectedItem.Content;$script:Config.Profile='Custom';Save-Config;Refresh-Profile;$script:UI.Status.Text='Graphics saved for your next launch.';$script:UI.Tabs.SelectedIndex=0}catch{Show-Error $_}})
$script:UI.Menyoo.Add_Click({try{Start-Engine $false $true}catch{Show-Error $_}})
$script:UI.Play.Add_Click({try{Start-Engine $false}catch{Show-Error $_}})
$script:UI.CheckEngine.Add_Click({try{Start-Engine $true}catch{Show-Error $_}})
$script:UI.Stop.Add_Click({try{if(Is-Running){if(-not $script:StopRequested){$script:StopRequested=$true;$null=$script:Process.CloseMainWindow();$script:UI.Status.Text='Close requested. If unresponsive, click Stop again for force-stop options.'}else{if([Windows.MessageBox]::Show($script:Window,'Force stop this session? Unsaved progress may be lost.','Miogames','YesNo','Warning') -eq 'Yes'){$script:Process.Kill()}}}}catch{Show-Error $_}})
$script:UI.OpenSaves.Add_Click({Open-Folder (Join-Path $script:EngineRoot 'user-data\7952987A\saves')})
$script:UI.OpenBackups.Add_Click({Open-Folder (Join-Path $script:Root 'backups')})
$script:UI.OpenProject.Add_Click({Open-Folder $script:Root})
$script:UI.OpenLogs.Add_Click({Open-Folder (Join-Path $script:Root 'logs')})
$script:UI.BackupSaves.Add_Click({try{$folder=New-Snapshot;$script:UI.SaveStatus.Text="Snapshot created: $folder"}catch{Show-Error $_}})
$script:UI.RestoreSave.Add_Click({try{
 if(Is-Running){throw 'Close the game before restoring saves.'}
 $selected=[string]$script:UI.Snapshots.SelectedItem;if(-not $selected){throw 'Select a snapshot first.'}
 $source=Join-Path $script:Root ('backups\'+$selected+'\7952987A');if(-not (Test-Path -LiteralPath $source)){throw 'Snapshot data is missing.'}
 if([Windows.MessageBox]::Show($script:Window,'Restore this snapshot? Current saves will be backed up first.','Restore save','YesNo','Question') -ne 'Yes'){return}
 $backup=New-Snapshot
 $dest=Join-Path $script:EngineRoot 'user-data\7952987A'
 $resolved=[IO.Path]::GetFullPath($dest);if($resolved -ne 'E:\Neptune-Custom\user-data\7952987A'){throw 'Unexpected save path'}
 $retired=Join-Path $script:Root ('backups\retired-'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff'));New-Item -ItemType Directory $retired | Out-Null
 $stage=Join-Path $retired 'incoming'
 Copy-Item -LiteralPath $source -Destination $stage -Recurse -Force
 if(-not (Test-Path -LiteralPath (Join-Path $stage 'saves') -PathType Container)){throw 'Snapshot has no saves folder.'}
 [IO.Directory]::Move($resolved,(Join-Path $retired '7952987A'))
 try{[IO.Directory]::Move($stage,$resolved)}catch{[IO.Directory]::Move((Join-Path $retired '7952987A'),$resolved);throw}
 Refresh-Snapshots;$script:UI.SaveStatus.Text="Restored $selected. Previous data retained in $backup."
}catch{Show-Error $_}})
$script:Detached=$false
function Close-OnGameWindow {
 if($script:Mode -ne 'play' -or $script:StopRequested -or !(Is-Running) -or $script:Process.MainWindowHandle -eq [IntPtr]::Zero){return $false}
 $path=Join-Path $script:Root 'last-session.json'
 $session=Get-Content $path -Raw | ConvertFrom-Json
 if($session.Pid -ne $script:Process.Id -or $session.Log -ne $script:CurrentLog){return $false}
 $session | Add-Member NoteProperty Detached $true -Force
 $data=$session | ConvertTo-Json -Depth 5
 $data | Set-Content -LiteralPath ($script:CurrentLog+'.json') -Encoding UTF8
 $data | Set-Content -LiteralPath $path -Encoding UTF8
 if($script:Process.HasExited){return $false}
 $script:Detached=$true
 $script:Timer.Stop()
 $script:Window.Close()
 return $true
}
function Test-MfgDetachFault([string]$tail){
 $marker='present: game window handle is no longer valid; exiting'
 $pos=$tail.IndexOf($marker)
 if($pos -lt 0 -or $tail -match '(?i)panicked at|DXGI_ERROR_DEVICE_REMOVED|E_OUTOFMEMORY'){return $false}
 if($tail.Substring(0,$pos) -match '(?i)larp: unhandled exception'){return $false}
 $end=$tail.Substring($pos)
 return ($end -match '(?is)larp: unhandled exception 0xc0000005 at 160_E658700\.bin\+0x16c50.*?MFGUnlocker\.dll.*?sl\.dlss_g\.dll')
}
function Read-DetachedResult {
 $path=Join-Path $script:Root 'last-session.json'
 if(!(Test-Path $path)){return}
 $prev=Get-Content $path -Raw | ConvertFrom-Json
 if(!$prev.Detached -or $prev.Reviewed -or $prev.Mode -ne 'play'){return}
 if(Get-Process -Id $prev.Pid -ErrorAction SilentlyContinue){return}
 $leaf=[IO.Path]::GetFileName($prev.Log)
 if($leaf -notmatch '^play-\d{8}-\d{6}-\d{3}\.log$'){return}
 $file=Join-Path $script:Root ('logs\'+$leaf)
 if($prev.Log -ne $file -or !(Test-Path -LiteralPath $file)){return}
 $tail=(Get-Content -LiteralPath $file -Tail 140) -join [Environment]::NewLine
 if($prev.Environment.LARP_FRAME_GENERATION -in '2x','3x','4x' -and (Test-MfgDetachFault $tail)){
  $script:UI.Status.Text='Previous session hit an MFG error after the game window closed. MFG setting retained.'
 }elseif($tail -match '(?i)larp: unhandled exception|panicked at|DXGI_ERROR_DEVICE_REMOVED|E_OUTOFMEMORY'){
  $script:UI.Status.Text='Previous game reported an error. See Logs.'
  if($prev.Environment.LARP_FRAME_GENERATION -in '2x','3x','4x' -and $script:Config.Mfg -eq $prev.Environment.LARP_FRAME_GENERATION){
   $script:Config.Mfg='Off';Save-Config;Refresh-Profile
   $script:UI.Status.Text='Previous game reported an error. MFG paused for the next launch. See Logs.'
  }
 }
 $prev | Add-Member NoteProperty Reviewed $true -Force
 $prev | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $path -Encoding UTF8
}
$script:Timer=[Windows.Threading.DispatcherTimer]::new();$script:Timer.Interval=[TimeSpan]::FromSeconds(2)
$script:Timer.Add_Tick({try{
 if($null -eq $script:Process){return}
 $script:Process.Refresh()
 if(Close-OnGameWindow){return}
 if($script:Mode -eq 'play' -and !$script:Process.HasExited){try{Read-Load}catch{$script:UI.Loads.Text='Hardware counters unavailable'}}
 if($script:CurrentLog -and (Test-Path -LiteralPath $script:CurrentLog)){
  $lines=if($script:Process.HasExited -or $script:UI.LogText.IsVisible -or $script:UI.Now.IsVisible){300}else{60}
  $tail=(Get-Content -LiteralPath $script:CurrentLog -Tail $lines -ErrorAction SilentlyContinue) -join "`n"
  $out=$script:CurrentLog+'.stdout.txt';if(Test-Path -LiteralPath $out){$tail+="`n"+((Get-Content -LiteralPath $out -Tail 20 -ErrorAction SilentlyContinue)-join "`n")}
  $tail=$tail -replace '\x1B\[[0-9;]*m','';if($script:UI.LogText.IsVisible -or $script:Process.HasExited){$script:UI.LogText.Text=$tail;if($script:UI.LogText.IsVisible){$script:UI.LogText.ScrollToEnd()}}
  Update-Performance $tail;Update-FgStatus $tail
  if($script:UI.Now.IsVisible -or $script:Process.HasExited){Show-Meters $tail}else{foreach($sample in [regex]::Matches($tail,$script:SamplePattern)){$script:MaxQueue=[Math]::Max($script:MaxQueue,[int]$sample.Groups[8].Value)}}
  $meter=Parse-Meter $tail;if($meter){$script:UI.Fps.Text=$meter.Fps;$ms=$meter.Ms}else{$ms='—';$script:UI.Fps.Text='—'}
  $elapsed=(Get-Date)-$script:Started;$script:UI.FrameTime.Text="Frametime $ms ms  /  Session $($elapsed.ToString('hh\:mm\:ss'))"
 }
 if($script:Process.HasExited){
  $script:Process.WaitForExit();$code=$script:Process.ExitCode;$script:UI.Status.Text="Session ended (exit $code). Logs are available in the Logs tab."
  if($script:Mode -eq 'play' -and $code -eq 1 -and $script:UI.LogText.Text.Contains('game window handle is no longer valid')){$script:UI.Status.Text='Game window closed or became unavailable (exit 1). See Logs.'}
  if($script:Mode -eq 'check'){$script:UI.SystemStatus.Text=$(if($code -eq 0){'Engine check passed. Game, cache and save paths resolved. No game launched.'}else{"Engine check failed (exit $code). See Logs."})}
  $script:UI.QuickModes.IsEnabled=$true;$script:UI.Menyoo.IsEnabled=$true;$script:UI.Play.IsEnabled=$true;$script:UI.Stop.IsEnabled=$false;$script:UI.CheckEngine.IsEnabled=$true;$script:UI.Ram.Text='—'
  $session=Get-Content -Raw (Join-Path $script:Root 'last-session.json') | ConvertFrom-Json;$session | Add-Member NoteProperty ExitCode $code -Force;$session | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $script:Root 'last-session.json')
  if($script:Mode -eq 'play'){try{Complete-MioPlay $code $session}catch{$script:UI.Status.Text="Exit $code. Report error: $_"}}
  if($script:Sensor){$script:Sensor.Dispose();$script:Sensor=$null}; $script:Process.Dispose();$script:Timer.Stop();$script:Process=$null;Refresh-Profile;Set-Sunset $true
 }else{$script:UI.Ram.Text=('{0:N1}' -f ($script:Process.WorkingSet64/1GB))}
}catch{$script:UI.Status.Text="Status update: $($_.Exception.Message)"}})
$script:Window.Add_Closing({param($sender,$e) if($script:Detached){return};if(Is-Running){$e.Cancel=$true;[Windows.MessageBox]::Show($script:Window,'Close the game or use Stop before closing Miogames.','Session running') | Out-Null}else{$script:Timer.Stop();Save-Config}})
Refresh-Profile;Refresh-Snapshots
try{$gpu=Get-CimInstance Win32_VideoController | Where-Object Name -match 'NVIDIA' | Select-Object -First 1;$cpu=Get-CimInstance Win32_Processor | Select-Object -First 1;$ram=Get-CimInstance Win32_ComputerSystem;$script:UI.GpuName.Text=$gpu.Name;$script:UI.CpuName.Text=$cpu.Name.Trim();$script:UI.MemoryName.Text=('{0:N0} GB installed RAM / 12 GB VRAM profile' -f ($ram.TotalPhysicalMemory/1GB))}catch{$script:UI.GpuName.Text='Hardware detection unavailable';$script:UI.CpuName.Text='RTX 3060 / 16 GB profile'}
if(-not(Test-Path -LiteralPath (Join-Path $script:EngineRoot 'runtime\vodka.exe'))){$script:UI.EngineBadge.Text='ENGINE MISSING';$script:UI.Menyoo.IsEnabled=$false;$script:UI.Play.IsEnabled=$false}
Set-Sunset $true
$script:UI.Recover.IsEnabled=Test-Path $script:Stable
try{Read-PreviousPlay;Show-Comparison;Read-DetachedResult}catch{$script:UI.LogPath.Text='Previous log unavailable'};$null=$script:Window.ShowDialog()













