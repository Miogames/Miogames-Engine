$script:Stable=Join-Path $script:Root 'stable-settings.json'
$script:MaxQueue=0
$script:Sensor=$null
$script:SamplePattern='MIO sample fps=([\d.]+) draws=(\d+) prep=([\d.]+) wait=([\d.]+) vram=(\d+) budget=(\d+) free=(\d+) pending=(\d+) level=(\d+) pressure=(\w+)'
$script:PlayPattern='host: ([\d.]+) fps, ([\d.]+) ms/frame[^\r\n]*?(\d+) draws/frame;'
function Get-RunSummary($file){
 $raw=[IO.File]::ReadAllText($file) -replace '\x1B\[[0-9;]*m',''
 $rows=[regex]::Matches($raw,$script:SamplePattern)
 $drawIndex=2
 if(!$rows.Count){$rows=[regex]::Matches($raw,$script:PlayPattern);$drawIndex=3}
 $n=0;$sum=0.0;$below=0
 foreach($r in $rows){if([int]$r.Groups[$drawIndex].Value -ge 3000){$fps=[double]$r.Groups[1].Value;$sum+=$fps;$n++;if($fps -lt 25){$below++}}}
 if(!$n){return}
 $label=[IO.Path]::GetFileNameWithoutExtension($file) -replace '^play-','' -replace '^menyoo-test-','Menyoo test '
 $key='';$build='unknown build'
 if(Test-Path -LiteralPath ($file+'.json')){
  $info=Get-Content -Raw -LiteralPath ($file+'.json') | ConvertFrom-Json
  $key=@($info.Config.Resolution,$info.Config.Dlss,$info.Config.World,$info.Config.Fps,$info.Config.Profile) -join '/'
  if($info.Environment.MIO_POLICY){$key+='/'+$info.Environment.MIO_POLICY}
  if($info.Environment.LARP_FRAME_GENERATION -in '2x','3x','4x'){$key+="/MFG-$($info.Environment.LARP_FRAME_GENERATION)"}
  foreach($k in $script:Tuning.Keys){if($info.Config.$k -and $info.Config.$k -ne 'Default'){$key+="/$k-$($info.Config.$k)"}}
  $key+="/meter$drawIndex"
  $build=$info.EngineSHA256.Substring(0,8)
 }
 [pscustomobject]@{Count=$n;Average=$sum/$n;Key=$key;Text=('{0}   ·   {1}   ·   {2:N1} FPS mean   ·   {3}/{4} below 25   {5}' -f $label,$build,($sum/$n),$below,$n,$key)}
}
function Show-Comparison {
 $reports=@(foreach($f in (Get-ChildItem (Join-Path $script:Root 'logs') -Filter '*.log' -File | Where-Object Name -Match '^(play|menyoo-test)-\d{8}-' | Sort-Object LastWriteTime -Descending | Select-Object -First 4)){
  try{Get-RunSummary $f.FullName}catch{}
 })
 if(!$reports.Count){return}
 $text=$reports[0].Text
 if($reports.Count -gt 1){
  $text+=[Environment]::NewLine+$reports[1].Text
  $delta=if($reports[0].Key -and $reports[0].Key -eq $reports[1].Key -and [Math]::Min($reports[0].Count,$reports[1].Count) -ge 12){'Matching settings  /  {0:+0.0;-0.0;0.0} FPS difference' -f ($reports[0].Average-$reports[1].Average)}else{'Different or unknown settings, or too few samples. No direct comparison.'}
  $text+=[Environment]::NewLine+$delta
 }
 $script:UI.Comparison.Text=$text
}
function Read-Load {
 if($script:Sensor){
  if(!$script:Job.IsCompleted){return}
  try{
   $data=$script:Sensor.EndInvoke($script:Job) | Select-Object -Last 1
   if($data -and $data.GameId -eq $script:Process.Id){
    $gpu=if($null -eq $data.Gpu){'—'}else{"$($data.Gpu)%"}
    $script:UI.Loads.Text="System CPU $($data.Cpu)%     Game GPU 3D $gpu"
    if($null -ne $data.Gpu){[IO.File]::WriteAllText((Join-Path $script:Root "logs\gpu-$($data.GameId).txt"),[string]$data.Gpu)}
   }
  }catch{$script:UI.Loads.Text='Hardware counters unavailable'}finally{$script:Sensor.Commands.Clear();$script:Sensor.Streams.ClearStreams()}
 }
 if(!$script:Sensor){$script:Sensor=[powershell]::Create()}
 $null=$script:Sensor.AddScript({
  param($gameId)
  $cpu=(Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -OperationTimeoutSec 3).PercentProcessorTime
  $load=Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -Filter "Name LIKE 'pid_$($gameId)_%engtype_3D%'" -OperationTimeoutSec 3 | Where-Object {$_.Name.StartsWith("pid_$($gameId)_")} | Measure-Object UtilizationPercentage -Maximum
  [pscustomobject]@{GameId=$gameId;Cpu=$(if($null -eq $cpu){'—'}else{$cpu});Gpu=$load.Maximum}
 }.ToString()).AddArgument($script:Process.Id)
 $script:Job=$script:Sensor.BeginInvoke()
}
function Show-Meters([string]$text){
 $rows=[regex]::Matches($text,$script:SamplePattern)
 $legacy=$false
 if(!$rows.Count){$rows=[regex]::Matches($text,$script:PlayPattern);$legacy=$true}
 if(!$rows.Count){return}
 $f=[Windows.Media.PointCollection]::new();$m=[Windows.Media.PointCollection]::new()
 $start=[Math]::Max(0,$rows.Count-60)
 for($i=$start;$i -lt $rows.Count;$i++){
  $v=[double]$rows[$i].Groups[1].Value;$x=580.0*(59-$rows.Count+1+$i)/59
  $ms=if($legacy){[double]$rows[$i].Groups[2].Value}else{1000.0/[Math]::Max(0.1,$v)}
  $f.Add([Windows.Point]::new($x,88.0-88.0*[Math]::Min(60.0,$v)/60))
  $m.Add([Windows.Point]::new($x,88.0-88.0*[Math]::Min(100.0,$ms)/100))
 }
 $script:UI.FpsGraph.Points=$f;$script:UI.TimeGraph.Points=$m
 $tag=if($script:Process){'Live'}else{'Last run'}
 $script:UI.Now.Text='{0}    {1:N1} FPS   /   {2:N1} ms' -f $tag,$v,$ms
 if($legacy){return}
 $g=$rows[$rows.Count-1].Groups
 $script:UI.Budgets.Text='RAM free {0:N1} GB   /   VRAM {1:N1} GB of {2:N1} GB target' -f ([double]$g[7].Value/1024),([double]$g[5].Value/1024),([double]$g[6].Value/1024)
 $pending=[int]$g[8].Value
 foreach($r in $rows){$script:MaxQueue=[Math]::Max($script:MaxQueue,[int]$r.Groups[8].Value)}
 $script:UI.ShaderBar.Value=if($script:MaxQueue){100*(1-$pending/$script:MaxQueue)}else{100}
 $script:UI.ShaderInfo.Text="Pipelines pending   $pending   /   Peak seen $script:MaxQueue"
 $script:UI.AdaptiveStatus.Text="Detail reduction $($g[9].Value)/4   ·   Memory pressure $($g[10].Value)"+[Environment]::NewLine+"CPU prep $($g[3].Value) ms   /   GPU wait $($g[4].Value) ms"
}
function Restore-MioSettings {
 if(!(Test-Path $script:Stable)){return $false}
 $good=Get-Content $script:Stable -Raw | ConvertFrom-Json
 if($good.Resolution -notin @('1280x720','1920x1080','2560x1440') -or $good.Fps -notin @('30','40','60') -or $good.Dlss -notin @('Performance','Balanced','Quality') -or $good.World -notin @('City 30','Reduced','Standard')){return $false}
 foreach($k in 'Profile','Resolution','Fps','Dlss','World'){$script:Config[$k]=[string]$good.$k}
 Read-Tuning $good $script:Config
 $script:Config.Mfg='Off'
 Save-Config;Refresh-Profile;return $true
}
function Complete-MioPlay($code,$session){
 $file=$session.Log
 $session | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath ($file+'.json') -Encoding UTF8
 $closed=$script:UI.LogText.Text.Contains('game window handle is no longer valid')
 $fatal=$script:UI.LogText.Text -match '(?i)device removed|panicked at|out of memory|access violation'
 if($session.Environment.LARP_FRAME_GENERATION -in '2x','3x','4x'){
  if(!$script:StopRequested -and ($fatal -or ($code -ne 0 -and !($code -eq 1 -and $closed)))){
   $script:Config.Mfg='Off';Save-Config;Refresh-Profile
   $script:UI.Status.Text="Exit $code. MFG turned off for next Play. See Logs."
  }
  $script:UI.Loads.Text='MFG session ended';Show-Comparison;return
 }
 if($session.Environment.LARP_MODS_DIR){$script:UI.Loads.Text="Menyoo session ended";Show-Comparison;return}
 if(($code -eq 0 -or ($code -eq 1 -and $closed)) -and !$fatal){
  $summary=Get-RunSummary $file
  if($code -eq 0 -and $summary.Count -ge 12){$session.Config | ConvertTo-Json | Set-Content $script:Stable -Encoding UTF8}
 }elseif(!$script:StopRequested){
  $session.Config | ConvertTo-Json | Set-Content (Join-Path $script:Root 'failed-settings.json') -Encoding UTF8
  if(Restore-MioSettings){$script:UI.Status.Text="Exit $code. Last stable graphics restored. See Logs."}
  else{Choose-Profile 'Smooth';$script:UI.Status.Text="Exit $code. Performance preset restored. See Logs."}
 }
 $script:UI.Recover.IsEnabled=Test-Path $script:Stable
 $script:UI.Loads.Text='Session ended'
 Show-Comparison
}




