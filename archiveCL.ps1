[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$P4Bin,
    [Parameter(Mandatory = $true)][string]$ChangeList
)

$ErrorActionPreference = 'Stop'

function Invoke-P4 {
    param([string[]]$P4Args)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $P4Bin
    $psi.Arguments = ($P4Args | ForEach-Object { '"{0}"' -f ($_ -replace '"', '\"') }) -join ' '
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $process = [System.Diagnostics.Process]::Start($psi)
    $stderrTask = $process.StandardError.ReadToEndAsync()
    $stdout = $process.StandardOutput.ReadToEnd()
    $process.WaitForExit()
    [pscustomobject]@{
        Stdout   = $stdout
        Stderr   = $stderrTask.Result.Trim()
        ExitCode = $process.ExitCode
    }
}

# Parses "p4 -ztag" text output into a list of records (one hashtable per record).
function ConvertFrom-ZTagRecords {
    param([string]$Text)
    $records = New-Object System.Collections.ArrayList
    $current = @{}
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line -match '^\.\.\. (\S+)( (.*))?$') {
            $current[$Matches[1]] = if ($null -ne $Matches[3]) { $Matches[3] } else { '' }
        }
        elseif ($line.Trim() -eq '' -and $current.Count -gt 0) {
            [void]$records.Add($current)
            $current = @{}
        }
    }
    if ($current.Count -gt 0) { [void]$records.Add($current) }
    return , $records
}

try {
    # Changelist description; its first line becomes the archive folder name.
    $describeDesc = Invoke-P4 @('-ztag', '-F', '%desc%', 'describe', '-s', $ChangeList)
    if ($describeDesc.ExitCode -ne 0) {
        $detail = if ($describeDesc.Stderr) { $describeDesc.Stderr } else { 'no error details' }
        throw "p4 describe -s $ChangeList failed: $detail"
    }
    if ($describeDesc.Stderr) { [Console]::Error.WriteLine($describeDesc.Stderr) }
    if (-not $describeDesc.Stdout.Trim()) {
        throw 'Perforce did not return a changelist description.'
    }
    $firstLine = ($describeDesc.Stdout -split "`r?`n")[0]
    $name = ($firstLine -replace '[/\\:*?"<>|\x00-\x1f\x7f]', '_').Trim()
    if ($name -in @('', '.', '..')) {
        throw 'The first line of the CL description is not a valid folder name.'
    }

    $archiveRoot = Join-Path (Split-Path -Parent $PSScriptRoot) 'Archive'
    $destination = Join-Path $archiveRoot ('{0:yyMMdd_HHmm} {1}' -f (Get-Date), $name)
    if (Test-Path -LiteralPath $destination) {
        throw "Archive already exists; nothing was overwritten: $destination"
    }

    $info = Invoke-P4 @('-ztag', '-F', '%clientRoot%', 'info')
    if ($info.ExitCode -ne 0) {
        $detail = if ($info.Stderr) { $info.Stderr } else { 'no error details' }
        throw "p4 info failed: $detail"
    }
    $root = $info.Stdout.Trim()
    if (-not $root) {
        throw 'No active Perforce workspace root was found.'
    }
    if (-not [System.IO.Path]::IsPathRooted($root) -or -not (Test-Path -LiteralPath $root -PathType Container)) {
        throw "Invalid Perforce workspace root: $root"
    }
    $resolvedRoot = [System.IO.Path]::GetFullPath($root).TrimEnd('\')

    $describe = Invoke-P4 @('-ztag', 'describe', '-s', $ChangeList)
    if ($describe.ExitCode -ne 0) {
        $detail = if ($describe.Stderr) { $describe.Stderr } else { 'no error details' }
        throw "p4 describe -s $ChangeList failed: $detail"
    }
    $depotFiles = @()
    foreach ($line in ($describe.Stdout -split "`r?`n")) {
        if ($line -match '^\.\.\. depotFile\d+ (.+)$') { $depotFiles += $Matches[1] }
    }
    if ($depotFiles.Count -eq 0) {
        throw 'This changelist contains no files.'
    }

    $files = [ordered]@{}
    $skipped = 0
    foreach ($depotFile in $depotFiles) {
        $where = Invoke-P4 @('-ztag', 'where', $depotFile)
        $records = ConvertFrom-ZTagRecords $where.Stdout
        $mapped = @($records | Where-Object {
                -not $_.Contains('unmap') -and $_['depotFile'] -and
                -not $_['depotFile'].StartsWith('-') -and $_['path']
            })
        if ($mapped.Count -eq 0) {
            # A depot path outside the client view is reported and skipped.
            if ($where.ExitCode -ne 0 -and $where.Stderr -notmatch 'not in client view') {
                $detail = if ($where.Stderr) { $where.Stderr } else { 'no error details' }
                throw "p4 where $depotFile failed: $detail"
            }
            [Console]::Error.WriteLine("Skip (not mapped): $depotFile")
            $skipped++
            continue
        }
        foreach ($mapping in $mapped) {
            $source = $mapping['path']
            if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
                [Console]::Error.WriteLine("Skip (no local file): $source")
                $skipped++
                continue
            }
            $full = [System.IO.Path]::GetFullPath($source)
            if (-not $full.StartsWith($resolvedRoot + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
                throw "Local file is outside the workspace root: $source"
            }
            $relative = $full.Substring($resolvedRoot.Length + 1)
            $files[$relative] = $full
        }
    }

    if ($files.Count -eq 0) {
        throw 'No local files to archive; no archive was created.'
    }

    New-Item -ItemType Directory -Force -Path $archiveRoot | Out-Null
    $temporary = Join-Path $archiveRoot ('.archiveCL-' + [System.IO.Path]::GetRandomFileName())
    $staging = Join-Path $temporary 'files'
    New-Item -ItemType Directory -Force -Path $staging | Out-Null
    try {
        foreach ($relative in @($files.Keys)) {
            $target = Join-Path $staging $relative
            $targetDir = Split-Path -Parent $target
            if (-not (Test-Path -LiteralPath $targetDir)) {
                New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
            }
            Copy-Item -LiteralPath $files[$relative] -Destination $target
        }
        if (Test-Path -LiteralPath $destination) {
            throw "Archive already exists: $destination"
        }
        Move-Item -LiteralPath $staging -Destination $destination
    }
    finally {
        if (Test-Path -LiteralPath $temporary) {
            Remove-Item -LiteralPath $temporary -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Write-Output ('Archived CL {0}: {1} file(s), {2} skipped.' -f $ChangeList, $files.Count, $skipped)
    Write-Output ('Archive: {0}' -f $destination)
    exit 0
}
catch {
    [Console]::Error.WriteLine("Archive failed: $($_.Exception.Message)")
    exit 1
}
