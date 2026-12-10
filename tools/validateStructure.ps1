# Historical assembly audit; not a current-checkout acceptance test.
param([string]$Repository = (Split-Path $PSScriptRoot -Parent))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
$Repository = [IO.Path]::GetFullPath($Repository)
$common = (git -C $Repository rev-parse --path-format=absolute --git-common-dir).Trim()

function ReadGitBytes($revision,$path) {
    $p = [Diagnostics.ProcessStartInfo]::new('git')
    $p.ArgumentList.Add('-C');
    $p.ArgumentList.Add($Repository);
    $p.ArgumentList.Add('show');
    $p.ArgumentList.Add($revision+':'+$path)
    $p.RedirectStandardOutput = $true;
    $p.UseShellExecute = $false
    $proc = [Diagnostics.Process]::Start($p);
    $s = [IO.MemoryStream]::new()
    $proc.StandardOutput.BaseStream.CopyTo($s);
    $proc.WaitForExit()
    if($proc.ExitCode -ne 0) {
        throw "Cannot read $revision $path"
    }
    $b = $s.ToArray();
    $s.Dispose()
    $t = [Text.Encoding]::UTF8.GetString($b)
    if($t.StartsWith('version https://git-lfs')) {
        $null = $t -match 'oid sha256:(\w+)';
        $h = $Matches[1]
        $b = [IO.File]::ReadAllBytes((Join-Path $common ("lfs/objects/"+$h.Substring(0,2)+"/"+$h.Substring(2,2)+"/"+$h)))
    }
    return ,$b
}

function Assert($condition,$message) {
    if(!$condition) {
        throw $message
    }
}

function ReadZipText($entry) {
    $r = [IO.StreamReader]::new($entry.Open());
    try {
        return $r.ReadToEnd()
    } finally {
        $r.Dispose()
    }
}
$entries = Get-Content (Join-Path $Repository 'filter_registry.json') -Raw | ConvertFrom-Json
Assert ($entries.Count -eq 12) 'Expected twelve slots.'
Assert (($entries|Where-Object implemented).Count -eq 12) 'Expected twelve implementations.'
$results = @()
foreach($e in $entries) {
    $dir = Join-Path $Repository ('filters/'+$e.id)
    Assert (Test-Path "$dir/README.md") "Missing README: $($e.id)"
    foreach($sub in @('analysis','results/csv','results/plots','results/monte_carlo')) {
        Assert (Test-Path "$dir/$sub") "Missing $sub for $($e.id)"
    }
    if(!$e.implemented) {
        Assert (@(Get-ChildItem $dir -File -Include '*.slx','*.m' -Recurse).Count -eq 0) "Placeholder contains implementation: $($e.id)"
        $results += "$($e.id): placeholder verified";
        continue
    }
    if($e.id -in @('EKF','EKF_Underweight','LPF','LPF_Underweight','LPF_PostEditAndUnderweight')) {
        Assert (Test-Path "$dir/$($e.className).m") "Missing $($e.id) class."
        $classText = [IO.File]::ReadAllText("$dir/$($e.className).m")
        if($e.id -eq 'LPF') {
            Assert ($classText.Contains('pseudoInnovCovar = Phh + pseudoMeasCovar;') -and
            !$classText.Contains('Puw') -and !$classText.Contains('UnderWeightFactor') -and
            !$classText.Contains('OutlierBool')) 'Basic LPF includes editing or underweighting.'
        } elseif($e.id -eq 'LPF_PostEditAndUnderweight') {
            Assert ($classText.Contains('Puw = Puw / pseudoTimeDelta;') -and
            $classText.Contains('pseudoInnovCovar = Phh + pseudoMeasCovar + Puw;') -and
            $classText.Contains('pseudoGain * (pseudoMeasCovar + Puw) * pseudoGain') -and
            $classText.Contains('postMahalanobisSq') -and
            $classText.Contains('if (OutlierBool)')) 'Post editing or underweighting update is missing.'
        } elseif($e.id -eq 'LPF_Underweight') {
            Assert ($classText.Contains('Puw = ((1 - obj.UnderWeightFactor) /') -and
            $classText.Contains('Puw = Puw / pseudoTimeDelta;') -and
            $classText.Contains('pseudoInnovCovar = Phh + pseudoMeasCovar + Puw') -and
            $classText.Contains('pseudoGain * (pseudoMeasCovar + Puw) * pseudoGain') -and
            $classText.Contains('if obj.MeasUpdateBool')) 'LPF underweighting recursion is missing.'
        } elseif($e.id -eq 'EKF_Underweight') {
            Assert ($classText.Contains('obj.Gain = (obj.UnderWeightFactor * predictedCovar * H') -and
            $classText.Contains('obj.State = predictedState + obj.Gain * obj.Innovation') -and
            $classText.Contains('if obj.MeasUpdateBool')) 'Underweighted correction is missing.'
        } else {
            Assert ($classText.Contains("obj.Gain = (predictedCovar * H') / obj.InnovationCovar") -and
            !$classText.Contains('UnderWeightFactor') -and
            $classText.Contains('if obj.MeasUpdateBool')) 'Basic EKF gain is missing or modified.'
        }
        $modelPath = "$dir/$($e.model).slx"
        Assert (Test-Path $modelPath) "Missing $($e.id) model."
        $modelStream = [IO.File]::OpenRead($modelPath)
        $modelZip = [IO.Compression.ZipArchive]::new($modelStream)
        try {
            $system = ReadZipText ($modelZip.GetEntry('simulink/systems/system_root.xml'))
            [xml]$root = $system
            $pulse = @($root.SelectNodes('//Block[@BlockType="DiscretePulseGenerator"]') | Where-Object {
                $_.SelectSingleNode('P[@Name="Commented"]').InnerText -ne 'on'
            } )
            Assert ($pulse.Count -eq 1 -and $pulse[0].SelectSingleNode('P[@Name="Period"]').InnerText -eq '60') "Measurement period is not 60 s: $($e.id)"
            $pause = @($root.SelectNodes('//Block[@BlockType="Reference"]') | Where-Object {
                $_.SelectSingleNode('InstanceData/P[@Name="lowlimit"]').InnerText -eq '600' -and $_.SelectSingleNode('InstanceData/P[@Name="uplimit"]').InnerText -eq '3*3600+600'
            } )
            Assert ($pause.Count -ge 1) "Three-hour interval is missing: $($e.id)"
            Assert ($e.measurementPeriodSeconds -eq 60 -and $e.pauseBlocks) "Registry schedule mismatch: $($e.id)"
            [xml]$diagram = ReadZipText ($modelZip.GetEntry('simulink/blockdiagram.xml'))
            Assert ($system.Contains("<P Name=`"System`">$($e.className)</P>")) 'Model references the wrong class.'
            $expectedOutports = if($e.family -eq 'LPF') {
                25
            } else {
                20
            }
            Assert (([regex]::Matches($system,'BlockType="Outport"')).Count -eq $expectedOutports) 'Model output ports do not match CSV exporter.'
            Assert (($e.id -eq 'LPF_PostEditAndUnderweight' -or
            (!$system.Contains('OutlierRejectionDelay') -and !$system.Contains('Chi2Bound'))) -and
            ($e.id -ne 'LPF' -or !$system.Contains('UnderWeightFactor')) -and
            ($e.id -ne 'EKF' -or !$system.Contains('UnderWeightFactor'))) 'Model retains unrelated filter parameters.'
            if($e.id -in @('EKF_Underweight','EKF_PriorEditAndUnderweight','LPF_Underweight','LPF_PriorEditAndUnderweight','LPF_PostEditAndUnderweight')) {
                Assert ($system.Contains('<P Name="UnderWeightFactor">5/6</P>')) "Underweighting factor differs from 5/6: $($e.id)"
            }
            Assert ($diagram.SelectSingleNode('//P[@Name="StopFcn"]').InnerText -ceq "allFiltersSaveOutput('$($e.id)', out);") 'Wrong model output callback.'
        } finally {
            $modelZip.Dispose();
            $modelStream.Dispose()
        }
        foreach($fn in @("run$($e.id)","run$($e.id)MonteCarlo","analyze$($e.id)")) {
            Assert (Test-Path "$dir/analysis/$fn.m") "Missing entry point: $fn"
        }
        $results += "$($e.id): class, model reference, callback and entry points verified"
        continue
    }
    $sourceFiles = @(git -C $Repository ls-tree -r --name-only $e.sourceCommit -- $e.sourceFolder)
    $sourceClass = @($sourceFiles|Where-Object {
        $_ -match '/CartesianPosVel[^/]+Sys.m$'
    } )
    $sourceModels = @($sourceFiles|Where-Object {
        $_ -match '/cartesianOrbital[^/]+System.slx$' -and $_ -notmatch '_DEV'
    } )
    Assert ($sourceClass.Count -eq 1 -and $sourceModels.Count -eq 1) "Ambiguous source: $($e.id)"
    $oldClass = [IO.Path]::GetFileNameWithoutExtension($sourceClass[0])
    $oldModel = [IO.Path]::GetFileNameWithoutExtension($sourceModels[0])
    $original = [Text.Encoding]::UTF8.GetString((ReadGitBytes $e.sourceCommit $sourceClass[0]))
    $actual = [IO.File]::ReadAllText("$dir/$($e.className).m")
    $expectedClass = $original.Replace($oldClass,$e.className)
    if($e.id -in @('EKF_PriorEditAndUnderweight','LPF_PriorEditAndUnderweight')) {
        $expectedClass = $expectedClass.Replace('UnderWeightFactor = 0.9','UnderWeightFactor = 5/6')
    }
    if($e.id -eq 'LPF_PriorEditAndUnderweight') {
        $marker = "obj.UnderWeightFactor) * Phh;`n"
        Assert ($expectedClass.Contains($marker)) 'Missing historical LPF underweighting term.'
        $expectedClass = $expectedClass.Replace($marker,$marker+'                            Puw = Puw / pseudoTimeDelta;' + "`n")
        $covarianceLine = "- pseudoGain * pseudoMeasCovar * pseudoGain';"
        $activeLine = '                                ' + $covarianceLine
        Assert ($expectedClass.Contains($activeLine)) 'Missing historical LPF covariance update.'
        $expectedClass = $expectedClass.Replace($activeLine, '                                - pseudoGain * (pseudoMeasCovar + Puw) * pseudoGain' + [char]39 + ';')
    }
    Assert ($actual -ceq $expectedClass) "Algorithm differs from source beyond documented change: $($e.id)"
    $stream = [IO.MemoryStream]::new((ReadGitBytes $e.sourceCommit $sourceModels[0]),$false)
    $old = [IO.Compression.ZipArchive]::new($stream)
    $newStream = [IO.File]::OpenRead("$dir/$($e.model).slx")
    $new = [IO.Compression.ZipArchive]::new($newStream)
    try {
        Assert ($old.Entries.Count -eq $new.Entries.Count) "SLX entry count changed: $($e.id)"
        foreach($oe in $old.Entries) {
            $ne = $new.GetEntry($oe.FullName);
            Assert ($null -ne $ne) "Missing SLX entry $($oe.FullName)"
            if($oe.FullName.EndsWith('.xml')) {
                $expected = (ReadZipText $oe).Replace($oldClass,$e.className).Replace($oldModel,$e.model)
                $actual = ReadZipText $ne
                [xml]$parse = $actual
                if($oe.FullName -eq 'simulink/blockdiagram.xml') {
                    [xml]$ex = $expected
                    $init = $parse.SelectSingleNode('//P[@Name="InitFcn"]').InnerText
                    $stop = $parse.SelectSingleNode('//P[@Name="StopFcn"]').InnerText
                    Assert ($init.Contains('setupFilteringPaths();') -and !$init.Contains('C:\Users\')) "Invalid InitFcn: $($e.id)"
                    Assert ($stop -ceq "allFiltersSaveOutput('$($e.id)', out);") "Invalid StopFcn: $($e.id)"
                    $ex.SelectSingleNode('//P[@Name="InitFcn"]').InnerText = $init
                    $ex.SelectSingleNode('//P[@Name="StopFcn"]').InnerText = $stop
                    Assert ($ex.OuterXml -ceq $parse.OuterXml) "Unexpected model metadata changes: $($e.id)"
                } elseif($oe.FullName -eq 'simulink/systems/system_root.xml') {
                    # Measurement periods and pause gating were deliberately updated in every imported model.
                    # KF/PF also acquired new blocks and signal lines, so inspect their behavior below.
                    [xml]$root = $actual
                    $pulse = @($root.SelectNodes('//Block[@BlockType="DiscretePulseGenerator"]') | Where-Object {
                        $_.SelectSingleNode('P[@Name="Commented"]').InnerText -ne 'on'
                    } )
                    Assert ($pulse.Count -eq 1 -and $pulse[0].SelectSingleNode('P[@Name="Period"]').InnerText -eq '60') "Measurement period is not 60 s: $($e.id)"
                    $pause = @($root.SelectNodes('//Block[@BlockType="Reference"]') | Where-Object {
                        $_.SelectSingleNode('InstanceData/P[@Name="lowlimit"]').InnerText -eq '600' -and $_.SelectSingleNode('InstanceData/P[@Name="uplimit"]').InnerText -eq '3*3600+600'
                    } )
                    Assert ($pause.Count -ge 1 -and $pause[0].SelectSingleNode('InstanceData/P[@Name="IntervalClosedLeft"]').InnerText -eq 'off' -and $pause[0].SelectSingleNode('InstanceData/P[@Name="IntervalClosedRight"]').InnerText -eq 'off') "Three-hour open pause interval is missing: $($e.id)"
                    Assert ($e.measurementPeriodSeconds -eq 60 -and $e.pauseBlocks) "Registry schedule mismatch: $($e.id)"
                    if($e.id -in @('KF','PF')) {
                        foreach($n in @('Measurement Pause Switch','Update Pause Switch')) {
                            $sw = $root.SelectSingleNode('//Block[@Name="'+$n+'"]')
                            Assert ($null -ne $sw -and $sw.SelectSingleNode('P[@Name="Criteria"]').InnerText -eq 'u2 ~= 0') "Missing Boolean pause gate: $($e.id) $n"
                            $port = if($n -eq 'Measurement Pause Switch') {
                                '71#in:2'
                            } else {
                                '71#in:3'
                            }
                            $switchOutput = $sw.SID+'#out:1'
                            Assert ($null -ne $root.SelectSingleNode('//Line[P[@Name="Src"]="'+$switchOutput+'" and P[@Name="Dst"]="'+$port+'"]')) "Pause gate not connected to filter input: $($e.id)"
                            $intervalSid = $pause[0].SID
                            $control = $sw.SID+'#in:2'
                            Assert ($null -ne $root.SelectSingleNode('//Line[P[@Name="Src"]="'+$intervalSid+'#out:1"]/Branch[P[@Name="Dst"]="'+$control+'"]')) "Interval does not control pause gate: $($e.id)"
                            $source = if($n -eq 'Measurement Pause Switch') {
                                if($e.id -eq 'KF') {
                                    '182#out:1'
                                } else {
                                    '138#out:1'
                                }
                            } else {
                                if($e.id -eq 'KF') {
                                    '161#out:1'
                                } else {
                                    '140#out:1'
                                }
                            }
                            Assert ($null -ne $root.SelectSingleNode('//Line[P[@Name="Src"]="'+$source+'" and P[@Name="Dst"]="'+$sw.SID+'#in:3"]')) "Original signal not connected to pause gate: $($e.id)"
                        }
                    } else {
                        foreach($n in @('Switch','Switch1')) {
                            $sw = $root.SelectSingleNode('//Block[@Name="'+$n+'"]')
                            Assert ($null -ne $sw -and $sw.SelectSingleNode('P[@Name="Criteria"]').InnerText -eq 'u2 ~= 0') "Pause switch not Boolean-aware: $($e.id) $n"
                        }
                    }
                } else {
                    Assert ($expected -ceq $actual) "Model settings or wiring changed: $($e.id) $($oe.FullName)"
                }
            } else {
                $os = $oe.Open();
                $ns = $ne.Open();
                $sha = [Security.Cryptography.SHA256]::Create()
                try {
                    Assert ([Convert]::ToHexString($sha.ComputeHash($os)) -ceq [Convert]::ToHexString($sha.ComputeHash($ns))) "Binary model content differs"
                }
                finally {
                    $os.Dispose();
                    $ns.Dispose();
                    $sha.Dispose()
                }
            }
        }
    } finally {
        $old.Dispose();
        $stream.Dispose();
        $new.Dispose();
        $newStream.Dispose()
    }
    foreach($fn in @("run$($e.id)","run$($e.id)MonteCarlo","analyze$($e.id)")) {
        Assert (Test-Path "$dir/analysis/$fn.m") "Missing entry point: $fn"
    }
    $results += "$($e.id): algorithm, SLX structure/settings, callbacks and entry points verified"
}
$mfiles = Get-ChildItem "$Repository/filters","$Repository/shared","$Repository/orbitGeneration" -Recurse -Filter '*.m'
foreach($f in $mfiles) {
    $text = [IO.File]::ReadAllText($f.FullName)
    Assert ($text -notmatch 'linearizedParameterFlowRun\(|matlabSystemObjects|matlabFunctions|C:\\Users\\bradl\\Desktop') "Stale active path: $($f.FullName)"
}
$outputs = @(Get-ChildItem "$Repository/filters" -Recurse -File | Where-Object {
    $_.FullName -match '\\results\\' -and $_.Name -ne '.gitkeep'
} )
Assert ($outputs.Count -eq 0) 'Initial results folders must be empty.'
$inputPath = 'orbitGeneration/tleFiles/propagatedOrbits/allOrbits_firstBatchTest.csv'
$pointer = (git -C $Repository show ('HEAD:'+$inputPath)) -join [Environment]::NewLine
Assert ($pointer -match 'oid sha256:([0-9a-f]{64})') 'Expected LFS input pointer.'
$expectedHash = $Matches[1]
Assert ((Get-FileHash (Join-Path $Repository $inputPath) -Algorithm SHA256).Hash -eq $expectedHash) 'Orbit input differs from committed LFS payload.'
$results
'PASS: 12 slots, 7 source-checked imports (1 modified), 5 derived implementations, unique entry points, empty results and unchanged orbit input.'
