param([string]$Repository=(Split-Path $PSScriptRoot -Parent))
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression
$entries=Get-Content (Join-Path $Repository 'filter_registry.json') -Raw | ConvertFrom-Json

function ReadEntry($archive,$name) {
    $reader=[IO.StreamReader]::new($archive.GetEntry($name).Open())
    try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
}
function ReplaceEntry($archive,$name,$contents) {
    $archive.GetEntry($name).Delete()
    $entry=$archive.CreateEntry($name,[IO.Compression.CompressionLevel]::Optimal)
    $writer=[IO.StreamWriter]::new($entry.Open(),[Text.UTF8Encoding]::new($false))
    try { $writer.Write($contents) } finally { $writer.Dispose() }
}
function SetBlockProperty($xml,$blockName,$property,$value) {
    $name=[regex]::Escape($blockName)
    $pattern='(?s)(<Block BlockType="Switch" Name="'+$name+'" SID="\d+">.*?<P Name="'+$property+'">)(.*?)(</P>.*?</Block>)'
    $matches=[regex]::Matches($xml,$pattern)
    if($matches.Count -ne 1) { throw "Expected one $blockName $property block property; found $($matches.Count)." }
    return [regex]::Replace($xml,$pattern,{
        param($match) $match.Groups[1].Value+$value+$match.Groups[3].Value
    })
}

# Reuse the actual Interval Test reference block and Digital Clock saved by Simulink.
$templatePath=Join-Path $Repository 'filters/EKF/cartesianOrbitalEKFSystem.slx'
$templateZip=[IO.Compression.ZipFile]::OpenRead($templatePath)
try { $template=ReadEntry $templateZip 'simulink/systems/system_root.xml' }
finally { $templateZip.Dispose() }
$intervalTemplate=[regex]::Match($template,'(?s)<Block BlockType="Reference" Name="Interval Test" SID="290">.*?</Block>').Value
$clockTemplate=[regex]::Match($template,'(?s)<Block BlockType="DigitalClock" Name="Digital Clock" SID="279">.*?</Block>').Value
if(!$intervalTemplate -or !$clockTemplate) { throw 'Missing Simulink pause block templates.' }

foreach($entry in $entries) {
    $model=Join-Path $Repository "filters/$($entry.id)/$($entry.model).slx"
    $archive=[IO.Compression.ZipFile]::Open($model,[IO.Compression.ZipArchiveMode]::Update)
    try {
        $xml=ReadEntry $archive 'simulink/systems/system_root.xml'
        [xml]$parsed=$xml
        $pulses=@($parsed.SelectNodes('//Block[@BlockType="DiscretePulseGenerator"]') |
            Where-Object { $_.SelectSingleNode('P[@Name="Commented"]').InnerText -ne 'on' })
        if($pulses.Count -ne 1) { throw "$($entry.id): expected one active measurement pulse." }
        $pulse=$pulses[0]
        $period=$pulse.SelectSingleNode('P[@Name="Period"]').InnerText
        if($period -notin @('60','600')) { throw "$($entry.id): unexpected pulse period $period." }
        $pulsePattern='(?s)(<Block BlockType="DiscretePulseGenerator"[^>]*SID="'+$pulse.SID+'">.*?<P Name="Period">)'+$period+'(</P>.*?</Block>)'
        $xml=[regex]::Replace($xml,$pulsePattern,'${1}60${2}')

        if($entry.id -in @('KF','PF')) {
            if($xml.Contains('Name="Measurement Pause Switch"')) {
                Write-Output "$($entry.id): already has measurement pause gates"
                continue
            }
            [xml]$parsed=$xml
            $high=[int]$parsed.SelectSingleNode('/System/P[@Name="SIDHighWatermark"]').InnerText
            $clock=$high+1; $interval=$high+2; $zero=$high+3
            $disabled=$high+4; $measurementSwitch=$high+5; $updateSwitch=$high+6
            $xml=$xml.Replace("<P Name=`"SIDHighWatermark`">$high</P>",
                "<P Name=`"SIDHighWatermark`">$updateSwitch</P>")
            $clockBlock=$clockTemplate.Replace('Name="Digital Clock" SID="279"',"Name=`"Measurement Pause Clock`" SID=`"$clock`"")
            $clockBlock=[regex]::Replace($clockBlock,'(<P Name="Position">)[^<]+(</P>)','${1}[330, 710, 395, 734]${2}')
            $intervalBlock=$intervalTemplate.Replace('Name="Interval Test" SID="290"',"Name=`"Measurement Pause Interval`" SID=`"$interval`"")
            $intervalBlock=[regex]::Replace($intervalBlock,'(<P Name="Position">)[^<]+(</P>)','${1}[420, 705, 455, 739]${2}')
            $blocks=@"
  $clockBlock
  $intervalBlock
  <Block BlockType="Constant" Name="Paused Measurement" SID="$zero">
    <P Name="Position">[475, 270, 510, 290]</P>
    <P Name="Value">zeros(6,1)</P>
  </Block>
  <Block BlockType="Constant" Name="Paused Update Flag" SID="$disabled">
    <P Name="Position">[475, 485, 510, 505]</P>
    <P Name="Value">false</P>
  </Block>
  <Block BlockType="Switch" Name="Measurement Pause Switch" SID="$measurementSwitch">
    <P Name="Position">[545, 285, 595, 325]</P>
    <P Name="Criteria">u2 ~= 0</P>
    <P Name="Threshold">0</P>
    <P Name="InputSameDT">off</P>
  </Block>
  <Block BlockType="Switch" Name="Update Pause Switch" SID="$updateSwitch">
    <P Name="Position">[545, 480, 595, 520]</P>
    <P Name="Criteria">u2 ~= 0</P>
    <P Name="Threshold">0</P>
    <P Name="InputSameDT">off</P>
  </Block>
"@
            $firstLine=$xml.IndexOf('  <Line>')
            if($firstLine -lt 0) { throw "$($entry.id): missing root-level signal lines." }
            $xml=$xml.Insert($firstLine,$blocks+"`n")
            $measurementSource=if($entry.id -eq 'KF'){'182#out:1'}else{'138#out:1'}
            $updateSource=if($entry.id -eq 'KF'){'161#out:1'}else{'140#out:1'}
            foreach($connection in @(@('71#in:2',"$measurementSwitch#in:3"),@('71#in:3',"$updateSwitch#in:3"))) {
                $oldDest='<P Name="Dst">'+$connection[0]+'</P>'
                if(([regex]::Matches($xml,[regex]::Escape($oldDest))).Count -ne 1) {
                    throw "$($entry.id): expected one existing destination $($connection[0])."
                }
                $xml=$xml.Replace($oldDest,'<P Name="Dst">'+$connection[1]+'</P>')
            }
            $newLines=@"
  <Line><P Name="Src">$clock#out:1</P><P Name="Dst">$interval#in:1</P></Line>
  <Line><P Name="Src">$interval#out:1</P><Branch><P Name="Dst">$measurementSwitch#in:2</P></Branch><Branch><P Name="Dst">$updateSwitch#in:2</P></Branch></Line>
  <Line><P Name="Src">$zero#out:1</P><P Name="Dst">$measurementSwitch#in:1</P></Line>
  <Line><P Name="Src">$disabled#out:1</P><P Name="Dst">$updateSwitch#in:1</P></Line>
  <Line><P Name="Src">$measurementSwitch#out:1</P><P Name="Dst">71#in:2</P></Line>
  <Line><P Name="Src">$updateSwitch#out:1</P><P Name="Dst">71#in:3</P></Line>
"@
            $xml=$xml.Replace('</System>',$newLines+"`n</System>")
        } else {
            # Both existing pause switches receive Boolean control from Interval Test.
            foreach($switch in @('Switch','Switch1')) {
                $xml=SetBlockProperty $xml $switch 'Criteria' 'u2 ~= 0'
                $xml=SetBlockProperty $xml $switch 'Threshold' '0'
            }
        }
        [xml]$null=$xml
        ReplaceEntry $archive 'simulink/systems/system_root.xml' $xml
    } finally { $archive.Dispose() }
    Write-Output "$($entry.id): 60 s trigger and three-hour pause configured"
}
