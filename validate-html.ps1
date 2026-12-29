[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Root,[switch]$RequireBilingual)
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath $Root).Path.TrimEnd('\','/')
$files=@(Get-ChildItem -LiteralPath $root -Recurse -Filter '*.html' -File)
if(!$files.Count){throw 'No rendered HTML files found.'}
if($RequireBilingual){
    if(!(Test-Path -LiteralPath (Join-Path $root 'index.html')) -or !(Test-Path -LiteralPath (Join-Path $root 'en/index.html'))){throw 'Both edition landing pages must exist.'}
    $enRoot=Join-Path $root 'en'
    $deCount=@($files|Where-Object {!$_.FullName.StartsWith($enRoot+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)}).Count
    $enCount=$files.Count-$deCount
    if($deCount -ne $enCount){throw "Edition HTML counts differ: $deCount German, $enCount English."}
}
$ids=@{}
$text=@{}
$issues=[Collections.Generic.List[object]]::new()
foreach($f in $files){
    $html=[IO.File]::ReadAllText($f.FullName)
    $text[$f.FullName]=$html
    $set=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach($m in [regex]::Matches($html,'(?i)(?<![\w-])id=["'']([^"'']+)["'']')){
        [void]$set.Add([Net.WebUtility]::HtmlDecode($m.Groups[1].Value))
    }
    $ids[$f.FullName]=$set
}
$links=0
foreach($f in $files){
    $html=$text[$f.FullName];$page=$f.FullName.Substring($root.Length+1)
    foreach($m in [regex]::Matches($html,'(?is)<span\b[^>]*class=["''][^"'']*quarto-unresolved-ref[^"'']*["''][^>]*>.*?</span>')){
        $issues.Add([pscustomobject]@{Page=$page;Problem='Unresolved Quarto reference';Target=$m.Value})
    }
    foreach($m in [regex]::Matches($html,'(?is)<div\s+id=["''](?<id>(?:tbl|fig)-[^"'']+)["''][^>]*>\s*<figure[^>]*>(?<body>.*?)</figure>')){
        $body=$m.Groups['body'].Value
        if($body -match '(?is)<div\s+aria-describedby=["''][^"'']+["'']>\s*</div>'){
            $issues.Add([pscustomobject]@{Page=$page;Problem='Empty captioned figure or table';Target=$m.Groups['id'].Value})
        }
    }
    foreach($m in [regex]::Matches($html,'(?is)<(?:embed|object)\b[^>]*(?:src|data)=["'']([^"'']+\.pdf)["''][^>]*>')){
        $issues.Add([pscustomobject]@{Page=$page;Problem='Embedded PDF rather than a responsive web image';Target=$m.Groups[1].Value})
    }
    foreach($m in [regex]::Matches($html,'(?i)(?<![\w-])(?:href|src)=["'']([^"'']+)["'']')){
        $url=[Net.WebUtility]::HtmlDecode($m.Groups[1].Value)
        if($url -match '^(https?:|//|mailto:|data:|javascript:|tel:)' -or !$url){continue}
        $links++
        $parts=$url -split '#',2
        $u=($parts[0] -split '\?',2)[0]
        try{
            $anchor=if($parts.Count -gt 1){[Uri]::UnescapeDataString($parts[1])}else{''}
            $full=if(!$u){$f.FullName}elseif($u.StartsWith('/')){Join-Path $root ([Uri]::UnescapeDataString($u.TrimStart('/')))}else{[IO.Path]::GetFullPath((Join-Path $f.DirectoryName ([Uri]::UnescapeDataString($u))))}
            if((Test-Path -LiteralPath $full -PathType Container)){$full=Join-Path $full 'index.html'}
            if(!(Test-Path -LiteralPath $full -PathType Leaf)){
                $issues.Add([pscustomobject]@{Page=$page;Problem='Missing local target';Target=$url})
            }elseif($anchor -and $full.EndsWith('.html') -and $ids.ContainsKey($full) -and !$ids[$full].Contains($anchor)){
                $issues.Add([pscustomobject]@{Page=$page;Problem='Missing local anchor';Target=$url})
            }
        }catch{$issues.Add([pscustomobject]@{Page=$page;Problem='Invalid local URI';Target=$url})}
    }
}
Write-Host "Checked $($files.Count) HTML pages and $links local references."
if($issues.Count){
    $issues|Format-Table -Wrap|Out-Host
    throw "HTML validation failed: $($issues.Count) issue(s)."
}
Write-Host 'HTML validation passed.'
