$script:FgPins=@{
 'streamline\sl.interposer.dll'='b1d7395aebd7b9722841d64dcf7433680020b6a8e421f851c16d5ba0c2182edf'
 'streamline\sl.common.dll'='38eea3b4209afc455636ea372b5933d65fcc13becec6c84d101dcfc4d8648f75'
 'streamline\sl.dlss_g.dll'='3ed9538df724993bea8a050195a6a78b9c8c8a566d5b05ade477aab3c390e90f'
 'streamline\sl.reflex.dll'='443577e869352436ff7ec8f4d9c90418d3e95368436ce219261e0f4f07a38122'
 'streamline\sl.pcl.dll'='5698c38e722318681f215c9fe68e45b9bedd51378acc699d8eee26e961e57770'
 'streamline\nvngx_dlssg.dll'='8d59d49b36410dd6b62fef2503a5871d347415bd85d943fa0848563a95dd50c7'
 'mfg\MFGUnlocker.dll'='ae31d1d40ad47c017e7a61c94b40ee828475ebc544bf4a84711c70b7fa46db7c'
}
$script:FgRoot=Join-Path $script:Root 'FrameGen-1.7.3'
function Assert-FgFiles {
 foreach($rel in $script:FgPins.Keys){
  $path=Join-Path $script:FgRoot $rel
  if(!(Test-Path -LiteralPath $path -PathType Leaf) -or (Get-MioSha256 $path) -ne $script:FgPins[$rel]){
   throw "MFG verification failed for $rel. Select Off in Graphics to play without MFG."
  }
 }
}
function Set-FgLaunch($vars,[string]$mode){
 if(!$mode -or $mode -eq 'Off'){return}
 if($mode -notin '2x','3x','4x'){throw 'Unsupported MFG mode'}
 Assert-FgFiles
 $vars.LARP_FRAME_GENERATION=$mode
 $vars.LARP_FRAME_GENERATOR='dlss'
 $vars.LARP_REFLEX='on'
 $vars.LARP_DLSS_INT8_FG='0'
 $vars.LARP_STREAMLINE_DIR=Join-Path $script:FgRoot 'streamline'
 $vars.LARP_MFG_UNLOCKER=Join-Path $script:FgRoot 'mfg\MFGUnlocker.dll'
}
function Update-FgStatus([string]$text){
 if(!$script:FgRequested -or $script:FgRequested -eq 'Off'){return}
 $hits=[regex]::Matches($text,'(?im)MFG Unlocker: (?:could not|not loaded|DLL loaded)|Streamline: not set up|DLSS frame generation: (?:running|off|paused|showed one|on, [0-9]+ generated)')
 if(!$hits.Count){return}
 $msg=$hits[$hits.Count-1].Value
 $label=switch -Regex ($msg){
  'running' {'Engine reports FG running';break}
  'on, (\d+) generated' {"Engine configured $([int]$Matches[1]+1)x";break}
  'DLL loaded' {'Mod loaded, waiting for FG';break}
  'paused|showed one' {'Paused or stalled';break}
  default {'Unavailable or off'}
 }
 $script:UI.FgStatus.Text="MFG $script:FgRequested requested / $label"
}
function Test-FgMapping {
 foreach($mode in 'Off','2x','3x','4x'){
  $v=Get-EngineEnvironment $script:Config
  Set-FgLaunch $v $mode
  if($mode -eq 'Off'){
   if($v.LARP_FRAME_GENERATION -ne 'off' -or $v.ContainsKey('LARP_MFG_UNLOCKER') -or $v.ContainsKey('LARP_STREAMLINE_DIR')){throw 'Off mode failed'}
  }elseif($v.LARP_FRAME_GENERATION -ne $mode -or $v.LARP_FRAME_GENERATOR -ne 'dlss' -or $v.LARP_REFLEX -ne 'on' -or !(Test-Path $v.LARP_MFG_UNLOCKER) -or !(Test-Path $v.LARP_STREAMLINE_DIR)){throw 'FG mapping failed'}
 }
 $key='mfg\MFGUnlocker.dll';$savedPin=$script:FgPins[$key];$blocked=$false
 try{$script:FgPins[$key]='wrong';Assert-FgFiles}catch{$blocked=$true}finally{$script:FgPins[$key]=$savedPin}
 if(!$blocked){throw 'Hash rejection failed'}
 $script:FgRequested='2x'
 Update-FgStatus 'DLSS frame generation: on, 1 generated'
 if($script:UI.FgStatus.Text -notmatch 'configured 2x'){throw 'FG status failed'}
 Update-FgStatus 'DLSS frame generation: running'
 if($script:UI.FgStatus.Text -notmatch 'reports FG running'){throw 'FG status failed'}
 $script:FgRequested='Off'
 'PASS: Off/2x/3x/4x, verified packages, bad pin rejection, simulated FG status.'
}
