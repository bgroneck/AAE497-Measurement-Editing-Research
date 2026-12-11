param([string]$Repository=(Split-Path $PSScriptRoot -Parent))
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression
$entries=Get-Content (Join-Path $Repository 'filter_registry.json') -Raw | ConvertFrom-Json

function SeedOffset([string]$family,[string]$type,[string]$name) {
    if($type -eq 'UniformRandomNumber') { return 3001 }
    if($name -notmatch 'Random\s+Number(\d*)$') { throw "Unknown random block: $name" }
    $n=if($Matches[1] -eq '') {0} else {[int]$Matches[1]}
    if($family -in @('EKF','LPF')) {
        $seeds=@{21=1201;22=1101;23=1102;24=1202;25=1103;26=1203}
        if(!$seeds.ContainsKey($n)) {throw "Unknown range/angle random block: $name"}
        return $seeds[$n]
    }
    if($family -eq 'KF' -and $n -eq 9){return 2201}
    if($n -in @(0,1,2,9,10,11,20) -or ($family -eq 'KF' -and $n -in @(6,7,8))) {
        if($n -eq 20){return 2101}
        if($n -ge 9){return 2101+$n-9}
        if($n -ge 6){return 2101+$n-6}
        return 2101+$n
    }
    if($n -in @(3,4,5,15,16)) {
        if($n -ge 15){return 2202+$n-15}
        return 2201+$n-3
    }
    if(($family -eq 'PF' -and $n -in @(6,7,8)) -or $n -in @(17,18,19)) {
        if($n -ge 17){return 2301+$n-17}
        return 2301+$n-6
    }
    if($n -in @(12,13,14)){return 2401+$n-12}
    throw "Unknown Cartesian random block: $name"
}
function ReadEntry($archive,$name) {
    $reader=[IO.StreamReader]::new($archive.GetEntry($name).Open())
    try {return $reader.ReadToEnd()} finally {$reader.Dispose()}
}
function ReplaceEntry($archive,$name,$contents) {
    $archive.GetEntry($name).Delete()
    $entry=$archive.CreateEntry($name,[IO.Compression.CompressionLevel]::Optimal)
    $writer=[IO.StreamWriter]::new($entry.Open(),[Text.UTF8Encoding]::new($false))
    try {$writer.Write($contents)} finally {$writer.Dispose()}
}
function SetParam($xml,$blockType,$sid,$key,$value) {
    $pattern='(?s)(<Block BlockType="'+[regex]::Escape($blockType)+'"[^>]*SID="'+$sid+'">.*?<P Name="'+[regex]::Escape($key)+'">)(.*?)(</P>.*?</Block>)'
    $found=[regex]::Matches($xml,$pattern)
    if($found.Count -ne 1){throw "Expected one property $blockType $sid $key, found $($found.Count)"}
    return [regex]::Replace($xml,$pattern,{
        param($m) $m.Groups[1].Value+$value+$m.Groups[3].Value
    })
}

# Validate all twelve archives and every active system object's baseline before modifying any.
if($entries.Count -ne 12){throw "Expected 12 models, found $($entries.Count)"}
foreach($entry in $entries){
    $path=Join-Path $Repository "filters/$($entry.id)/$($entry.model).slx"
    $zip=[IO.Compression.ZipFile]::OpenRead($path)
    try {
        [xml]$root=ReadEntry $zip 'simulink/systems/system_root.xml'
        $sys=@($root.SelectNodes('//Block[@BlockType="MATLABSystem"]'))
        if($sys.Count -ne 1){throw "$($entry.id): expected one MATLAB System block"}
        $random=@($root.SelectNodes('//Block[@BlockType="RandomNumber" or @BlockType="UniformRandomNumber"]'))
        if($random.Count -lt 9 -and $entry.family -in @('EKF','LPF')){throw "$($entry.id): missing random blocks"}
        foreach($b in $random){$null=SeedOffset $entry.family $b.BlockType $b.Name}
        $active=@($root.SelectNodes('//Block[@BlockType="DiscretePulseGenerator"]')|Where-Object {$_.SelectSingleNode('P[@Name="Commented"]').InnerText -ne 'on'})
        if($active.Count -ne 1 -or $active[0].SelectSingleNode('P[@Name="Period"]').InnerText -ne '60'){throw "$($entry.id): pulse mismatch"}
        if($sys[0].SelectSingleNode('P[@Name="TimeStep"]').InnerText -ne '1'){throw "$($entry.id): propagation step mismatch"}
    } finally {$zip.Dispose()}
}
foreach($entry in $entries){
    $id=$entry.id
    $path=Join-Path $Repository "filters/$id/$($entry.model).slx"
    $zip=[IO.Compression.ZipFile]::Open($path,[IO.Compression.ZipArchiveMode]::Update)
    try {
        $xml=ReadEntry $zip 'simulink/systems/system_root.xml'
        [xml]$root=$xml
        foreach($b in $root.SelectNodes('//Block[@BlockType="RandomNumber" or @BlockType="UniformRandomNumber"]')){
            $offset=SeedOffset $entry.family $b.BlockType $b.Name
            $xml=SetParam $xml $b.BlockType $b.SID 'Seed' "$offset"
            $sample=$b.SelectSingleNode('P[@Name="SampleTime"]').InnerText
            if($sample -notin @('60','600')){throw "$id : unexpected random sample time $sample"}
            if($sample -ne '60'){$xml=SetParam $xml $b.BlockType $b.SID 'SampleTime' '60'}
        }
        $sys=$root.SelectSingleNode('//Block[@BlockType="MATLABSystem"]')
        if($entry.family -in @('EKF','LPF')) {
            $xml=SetParam $xml 'MATLABSystem' $sys.SID 'MeasNoiseSD' '[1000, 0.00014286, 0.00014286]'
            $xml=SetParam $xml 'MATLABSystem' $sys.SID 'ProcNoiseSD' '[0.5, 0.5, 0.5, 3, 3, 3]'
            if($sys.SelectSingleNode('P[@Name="Chi2Bound"]')){
                $xml=SetParam $xml 'MATLABSystem' $sys.SID 'Chi2Bound' '16.266'
            }
        } elseif($id -eq 'KF') {
            $velocityX=$root.SelectSingleNode('//Block[@BlockType="RandomNumber" and @Name="Random'+"`n"+'Number9"]')
            if($null -eq $velocityX){throw 'KF: missing active first velocity noise block'}
            $variance=$velocityX.SelectSingleNode('P[@Name="Variance"]').InnerText
            if($variance -notin @('1000^2','150^2')){throw "KF: unexpected first velocity variance $variance"}
            $xml=SetParam $xml 'RandomNumber' $velocityX.SID 'Variance' '150^2'
        }
        [xml]$null=$xml
        ReplaceEntry $zip 'simulink/systems/system_root.xml' $xml
        $config=ReadEntry $zip 'simulink/configSet0.xml'
        $matches=[regex]::Matches($config,'(<P Name="StopTime">)([^<]+)(</P>)')
        if($matches.Count -ne 1 -or $matches[0].Groups[2].Value -notin @('36000','86400')){throw "$id : unexpected stop time"}
        if($matches[0].Groups[2].Value -ne '86400'){
            $config=[regex]::Replace($config,'(<P Name="StopTime">)([^<]+)(</P>)','${1}86400${3}')
            ReplaceEntry $zip 'simulink/configSet0.xml' $config
        }
    } finally {$zip.Dispose()}
    Write-Output "$id configured"
}
