param(
    [Parameter(Mandatory)]
    [string]$SourceDirectory,
    [Parameter(Mandatory)]
    [string]$OutputDirectory,
    [Parameter(Mandatory)]
    [int]$CommitYear,
    [Parameter(Mandatory)]
    [int]$RollingCommits,
    [Parameter(Mandatory)]
    [int]$YearToDateCommits
)

$ErrorActionPreference = 'Stop'
$svgNamespace = 'http://www.w3.org/2000/svg'
$tileWidth = 510
$tileHeight = 216
$gutter = 4
$inset = 16
$cards = [ordered]@{
    'github-stats.svg' = 'GitHub stats'
    'github-top-languages.svg' = 'Most used languages'
    'github-streak.svg' = 'Contribution streak'
}

foreach ($card in $cards.GetEnumerator()) {
    $source = [xml](Get-Content -LiteralPath (Join-Path $SourceDirectory $card.Key) -Raw)
    $inner = $source.DocumentElement
    if ($inner.LocalName -ne 'svg' -or $inner.NamespaceURI -ne $svgNamespace) {
        throw "Expected an SVG for $($card.Key)"
    }

    $viewBox = $inner.GetAttribute('viewBox').Trim() -split '[\s,]+'
    if ($viewBox.Count -ne 4 -or [double]$viewBox[2] -le 0 -or [double]$viewBox[3] -le 0) {
        throw "Invalid viewBox for $($card.Key)"
    }

    $width = [double]$viewBox[2]
    $height = [double]$viewBox[3]
    if ($card.Key -eq 'github-stats.svg') {
        $commitValue = $inner.SelectSingleNode(".//*[@data-testid='commits']")
        $rollingLabel = 'Commits (past 12 months):'
        $commitValue.PreviousSibling.InnerText = $rollingLabel
        $commitValue.InnerText = [string]$RollingCommits
        $commitRow = $commitValue.ParentNode.ParentNode
        $yearRow = $commitRow.CloneNode($true)
        $yearValue = $yearRow.SelectSingleNode(".//*[@data-testid='commits']")
        $yearLabel = "Commits since Jan 1, ${CommitYear}:"
        $yearValue.PreviousSibling.InnerText = $yearLabel
        $yearValue.SetAttribute('data-testid', 'year-to-date-commits')
        $yearValue.InnerText = [string]$YearToDateCommits

        $rows = $commitRow.ParentNode
        $firstY = [double]([regex]::Match($rows.FirstChild.GetAttribute('transform'), '[\d.]+(?=\))').Value)
        $commitY = [double]([regex]::Match($commitRow.GetAttribute('transform'), '[\d.]+(?=\))').Value)
        $rowSpacing = $commitY - $firstY
        if ($rowSpacing -le 0) {
            throw 'Could not determine the stats card row spacing'
        }

        [void]$rows.InsertAfter($yearRow, $commitRow)
        for ($row = $yearRow; $null -ne $row; $row = $row.NextSibling) {
            $y = [double]([regex]::Match($row.GetAttribute('transform'), '[\d.]+(?=\))').Value)
            $row.SetAttribute('transform', "translate(0, $($y + $rowSpacing))")
        }

        $description = $inner.SelectSingleNode("./*[@id='descId']")
        $description.InnerText = ($description.InnerText -replace 'Total Commits\s+\(last year\)\s*:[^,]*', "$rollingLabel $RollingCommits") + ", $yearLabel $YearToDateCommits"
        $height += $rowSpacing
        $inner.SetAttribute('viewBox', "0 0 $width $height")
    }

    $scale = [Math]::Min(($tileWidth - 2 * $inset) / $width, ($tileHeight - 2 * $inset) / $height)
    $scaledWidth = [Math]::Round($width * $scale, 2)
    $scaledHeight = [Math]::Round($height * $scale, 2)

    $background = $inner.SelectSingleNode("./*[@data-testid='card-bg']")
    if ($null -ne $background) {
        [void]$inner.RemoveChild($background)
    }

    $inner.SetAttribute('x', [string](($tileWidth - $scaledWidth) / 2))
    $inner.SetAttribute('y', [string](($tileHeight - $scaledHeight) / 2))
    $inner.SetAttribute('width', [string]$scaledWidth)
    $inner.SetAttribute('height', [string]$scaledHeight)

    $tile = [xml]@"
<svg xmlns="$svgNamespace" width="$tileWidth" height="$tileHeight" viewBox="0 0 $tileWidth $tileHeight" role="img" aria-label="$($card.Value)">
    <rect x="$($gutter + 0.5)" y="$($gutter + 0.5)" width="$($tileWidth - 2 * $gutter - 1)" height="$($tileHeight - 2 * $gutter - 1)" rx="28" fill="#0B1220" stroke="#1E293B"/>
</svg>
"@
    [void]$tile.DocumentElement.AppendChild($tile.ImportNode($inner, $true))
    $path = Join-Path $OutputDirectory $card.Key
    $tile.Save($path)
}
