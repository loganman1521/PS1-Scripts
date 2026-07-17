<#
Countdown timer: prompts for (or accepts via -At) a clock time, computes
how long until then based on the current system time, and displays a
live, big, green, full-screen countdown until it arrives.

Run multiple instances in separate terminal windows/tabs to have several
independent timers going at once -- each keeps its own countdown and sets
its own window title so you can tell them apart.

Usage:
  .\timer.ps1                  # interactive prompt
  .\timer.ps1 -At "10:13am"    # non-interactive, handy for opening several at once
  timer                        # if the profile launcher function is installed
#>

param(
    [string]$At
)

$Theme = 'Green'

# 5-row block font for the digits/colon used by the big countdown display.
$BigFont = @{
    '0' = @('█████', '█   █', '█   █', '█   █', '█████')
    '1' = @('  █  ', ' ██  ', '  █  ', '  █  ', '█████')
    '2' = @('█████', '    █', '█████', '█    ', '█████')
    '3' = @('█████', '    █', '█████', '    █', '█████')
    '4' = @('█   █', '█   █', '█████', '    █', '    █')
    '5' = @('█████', '█    ', '█████', '    █', '█████')
    '6' = @('█████', '█    ', '█████', '█   █', '█████')
    '7' = @('█████', '    █', '    █', '    █', '    █')
    '8' = @('█████', '█   █', '█████', '█   █', '█████')
    '9' = @('█████', '█   █', '█████', '    █', '█████')
    ':' = @('   ', ' █ ', '   ', ' █ ', '   ')
}

function Get-BigTextLines {
    param([string]$Text)

    $rows = @('', '', '', '', '')
    foreach ($ch in $Text.ToCharArray()) {
        $glyph = $BigFont[[string]$ch]
        if (-not $glyph) { $glyph = @('  ', '  ', '  ', '  ', '  ') }
        for ($i = 0; $i -lt 5; $i++) {
            $rows[$i] += $glyph[$i] + ' '
        }
    }
    return $rows
}

# Expands the base 5-row glyph lines by CellWidth/CellHeight so the countdown
# can be scaled up to fill however much of the window is available.
function Get-ScaledBigTextLines {
    param(
        [string]$Text,
        [int]$CellWidth,
        [int]$CellHeight
    )

    $baseRows = Get-BigTextLines -Text $Text
    $scaled = New-Object System.Collections.Generic.List[string]

    foreach ($row in $baseRows) {
        $chars = $row.ToCharArray()
        $sb = New-Object System.Text.StringBuilder
        foreach ($c in $chars) {
            [void]$sb.Append([string]$c * $CellWidth)
        }
        $expanded = $sb.ToString()
        for ($r = 0; $r -lt $CellHeight; $r++) {
            $scaled.Add($expanded)
        }
    }

    return $scaled
}

function Read-TargetTime {
    param([string]$InputText)

    if ([string]::IsNullOrWhiteSpace($InputText)) {
        return $null
    }

    $formats = @(
        'h:mmtt', 'h:mm tt', 'hh:mmtt', 'hh:mm tt',
        'H:mm', 'HH:mm', 'htt', 'h tt'
    )

    $parsed = [datetime]::MinValue
    if ([datetime]::TryParse($InputText, [System.Globalization.CultureInfo]::CurrentCulture, [System.Globalization.DateTimeStyles]::None, [ref]$parsed)) {
        return $parsed
    }

    foreach ($fmt in $formats) {
        if ([datetime]::TryParseExact($InputText.Trim(), $fmt, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$parsed)) {
            return $parsed
        }
    }

    return $null
}

$timeOfDay = $null
if ($At) {
    $timeOfDay = Read-TargetTime -InputText $At
    if (-not $timeOfDay) {
        Write-Host "Couldn't understand '-At $At' -- falling back to interactive prompt." -ForegroundColor Yellow
    }
}

while (-not $timeOfDay) {
    Write-Host "What time should the timer go off? (e.g. 10:13am, 22:13)" -ForegroundColor $Theme
    $userInput = Read-Host ">"
    $timeOfDay = Read-TargetTime -InputText $userInput
    if (-not $timeOfDay) {
        Write-Host "Sorry, I couldn't parse that. Try formats like '10:13am', '10:13 PM', or '22:13'." -ForegroundColor Yellow
    }
}

$now = Get-Date
$target = Get-Date -Hour $timeOfDay.Hour -Minute $timeOfDay.Minute -Second 0 -Millisecond 0

if ($target -le $now) {
    $target = $target.AddDays(1)
}

$targetLabel = $target.ToString('h:mm tt')

# Clear the prompt/setup text away and switch into full-screen countdown mode.
# Not every host supports cursor positioning (e.g. output redirected to a
# file), so fall back gracefully to plain scrolling output if it fails.
$canRedrawInPlace = $true
try {
    Clear-Host
    $startPos = $Host.UI.RawUI.CursorPosition
}
catch {
    $canRedrawInPlace = $false
    Write-Host "Timer set for $($target.ToString('dddd, MMM d h:mm tt'))." -ForegroundColor $Theme
    Write-Host ""
}

while ((Get-Date) -lt $target) {
    $remaining = $target - (Get-Date)
    $totalHours = [int][math]::Floor($remaining.TotalHours)
    $countdownText = '{0:D2}:{1:D2}:{2:D2}' -f $totalHours, $remaining.Minutes, $remaining.Seconds

    $Host.UI.RawUI.WindowTitle = "Timer -> $targetLabel ($countdownText left)"

    if ($canRedrawInPlace) {
        $size = $Host.UI.RawUI.WindowSize
        $winW = [Math]::Max(20, $size.Width)
        $winH = [Math]::Max(10, $size.Height)

        $headerLine = "Timer -> $targetLabel  |  $($target.ToString('dddd, MMM d'))"
        $reservedTop = 2
        $reservedBottom = 1
        $availableH = [Math]::Max(5, $winH - $reservedTop - $reservedBottom)
        $availableW = [Math]::Max(10, $winW - 2)

        $baseRows = Get-BigTextLines -Text $countdownText
        $baseH = $baseRows.Count
        $baseW = $baseRows[0].Length

        # Scale width and height independently to stretch the digits across
        # the full available area, rather than preserving their aspect ratio.
        $cellH = [Math]::Max(1, [int][Math]::Floor($availableH / $baseH))
        $cellW = [Math]::Max(1, [int][Math]::Floor($availableW / $baseW))

        $scaledLines = Get-ScaledBigTextLines -Text $countdownText -CellWidth $cellW -CellHeight $cellH
        $renderedW = if ($scaledLines.Count -gt 0) { $scaledLines[0].Length } else { 0 }
        $renderedH = $scaledLines.Count

        $leftPad = [Math]::Max(0, [int][Math]::Floor(($winW - $renderedW) / 2))
        $topPadInner = [Math]::Max(0, [int][Math]::Floor(($availableH - $renderedH) / 2))

        $frame = New-Object System.Collections.Generic.List[string]

        $headerTrimmed = if ($headerLine.Length -gt $winW) { $headerLine.Substring(0, $winW) } else { $headerLine }
        $frame.Add($headerTrimmed.PadRight($winW))
        $frame.Add(''.PadRight($winW))

        for ($i = 0; $i -lt $topPadInner; $i++) { $frame.Add(''.PadRight($winW)) }
        foreach ($line in $scaledLines) {
            $padded = (' ' * $leftPad) + $line
            if ($padded.Length -gt $winW) { $padded = $padded.Substring(0, $winW) }
            $frame.Add($padded.PadRight($winW))
        }

        while ($frame.Count -lt ($winH - $reservedBottom)) { $frame.Add(''.PadRight($winW)) }
        for ($i = 0; $i -lt $reservedBottom; $i++) { $frame.Add(''.PadRight($winW)) }
        while ($frame.Count -gt $winH) { $frame.RemoveAt($frame.Count - 1) }
        while ($frame.Count -lt $winH) { $frame.Add(''.PadRight($winW)) }

        try {
            $Host.UI.RawUI.CursorPosition = New-Object System.Management.Automation.Host.Coordinates(0, $startPos.Y)

            $lastIndex = $frame.Count - 1
            $lastLine = $frame[$lastIndex]
            if ($lastLine.Length -ge $winW) { $lastLine = $lastLine.Substring(0, $winW - 1) }

            if ($lastIndex -gt 0) {
                $body = [string]::Join("`n", $frame.GetRange(0, $lastIndex))
                Write-Host $body -ForegroundColor $Theme
            }
            Write-Host $lastLine -ForegroundColor $Theme -NoNewline
        }
        catch {
            $canRedrawInPlace = $false
        }
    }
    else {
        foreach ($line in (Get-BigTextLines -Text $countdownText)) {
            Write-Host $line.PadRight(60) -ForegroundColor $Theme
        }
    }

    Start-Sleep -Seconds 1
}

$Host.UI.RawUI.WindowTitle = "Timer -> $targetLabel (done)"

if ($canRedrawInPlace) {
    try {
        Clear-Host
        $size = $Host.UI.RawUI.WindowSize
        $winW = [Math]::Max(20, $size.Width)
        $winH = [Math]::Max(10, $size.Height)

        $message = "*** TIME'S UP -- it's now $targetLabel ***"
        $topPad = [Math]::Max(0, [int][math]::Floor(($winH - 1) / 2))
        $leftPad = [Math]::Max(0, [int][math]::Floor(($winW - $message.Length) / 2))

        1..$topPad | ForEach-Object { Write-Host "" }
        Write-Host ((' ' * $leftPad) + $message) -ForegroundColor $Theme
    }
    catch {
        Write-Host ""
        Write-Host "*** TIME'S UP -- it's now $targetLabel ***" -ForegroundColor $Theme
    }
}
else {
    Write-Host ""
    Write-Host "*** TIME'S UP -- it's now $targetLabel ***" -ForegroundColor $Theme
}
