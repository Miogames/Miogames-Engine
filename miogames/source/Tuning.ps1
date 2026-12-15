$script:Tuning=[ordered]@{
Distance=@{Env='LARP_DRAW_SCALE';Values=@{'50%'='0.5';'60%'='0.6';'70%'='0.7';'80%'='0.8';'90%'='0.9';'100%'='1'}}
Pedestrians=@{Env='LARP_CROWD_DENSITY';Values=@{'40%'='0.4';'50%'='0.5';'65%'='0.65';'80%'='0.8';'100%'='1'}}
Vehicles=@{Env='LARP_TRAFFIC_DENSITY';Values=@{'40%'='0.4';'50%'='0.5';'65%'='0.65';'80%'='0.8';'100%'='1'}}
Textures=@{Env='LARP_TEXTURE_DETAIL';Values=@{'Full'='0';'-1 level'='1';'-2 levels'='2'}}
Clarity=@{Env='LARP_SHARPENING';Values=@{'Off'='off';'10%'='0.1';'20%'='0.2';'30%'='0.3';'40%'='0.4';'50%'='0.5'}}
FilterMode=@{Env='LARP_SHARPENER';Values=@{'RCAS'='rcas';'CAS'='cas'}}
ScreenMode=@{Env='LARP_DISPLAY_MODE';Values=@{'Borderless'='borderless';'Windowed'='windowed'}}
Streaming=@{Env='LARP_DSTORAGE_PRIORITY';Values=@{'Normal'='normal';'Below normal'='below'}}
Latency=@{Env='LARP_REFLEX';Values=@{'On'='on';'Boost'='boost';'Off'='off'}}
}
function Read-Tuning($from,$to){
 foreach($k in $script:Tuning.Keys){
  $choice=[string]$from.$k
  $to[$k]=if($script:Tuning[$k].Values.ContainsKey($choice)){$choice}else{'Default'}
 }
}
function Add-Tuning($cfg,$vars){
 foreach($k in $script:Tuning.Keys){
  $item=$script:Tuning[$k]
  $choice=[string]$cfg.$k
  if(!$item.Values.ContainsKey($choice)){continue}
  if($k -eq 'Latency' -and $cfg.Mfg -in '2x','3x','4x'){continue}
  if($k -eq 'FilterMode' -and $cfg.Clarity -eq 'Off'){continue}
  if($k -in 'Distance','Vehicles','Pedestrians' -and $cfg.Profile -eq 'Adaptive'){continue}
  $vars[$item.Env]=$item.Values[$choice]
 }
}
function Show-Tuning {
 foreach($k in $script:Tuning.Keys){Set-Combo $script:UI['Tune'+$k] $script:Config[$k]}
 $script:UI.TuneLatency.IsEnabled=$script:Config.Mfg -eq 'Off'
 $script:UI.TuneFilterMode.IsEnabled=$script:Config.Clarity -ne 'Off'
 $script:UI.TuneHint.Text='Lighter city adjusts distance, crowds and traffic. Manual city settings replace Adaptive when saved.'
}
function Set-TuneDraft($values){
 foreach($k in $values.Keys){Set-Combo $script:UI['Tune'+$k] $values[$k]}
}
function Save-Tuning {
 if(Is-Running){throw 'Close the game before saving tuning.'}
 $draft=$script:Config.Clone()
 foreach($k in $script:Tuning.Keys){$draft[$k]=[string]$script:UI['Tune'+$k].SelectedItem.Content}
 if($draft.Profile -eq 'Adaptive' -and ($draft.Distance -ne 'Default' -or $draft.Pedestrians -ne 'Default' -or $draft.Vehicles -ne 'Default')){$draft.Profile='Smooth'}
 $previous=$script:Config;$script:Config=$draft
 try{Save-Config}catch{$script:Config=$previous;throw}
 Refresh-Profile
 $script:UI.TuneHint.Text="Saved for next Play / $($draft.Profile) / $($draft.Resolution) / MFG $($draft.Mfg)"
}
