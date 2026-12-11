param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('ai', 'app')]
    [string]$Slice,
    [string[]]$Paths,
    [string]$BranchName
)

$ErrorActionPreference = 'Stop'

if (-not $BranchName) {
    $BranchName = (git branch --show-current).Trim()
}
if (-not $Paths -or $Paths.Count -eq 0) {
    $Paths = @(git diff --name-only main...HEAD | Where-Object { $_.Trim() -ne '' })
}

function Test-Prefix([string]$Path, [string]$Prefix) {
    $dir = $Prefix.TrimEnd('/')
    return ($Path -eq $dir -or $Path.StartsWith($dir + '/'))
}

$violations = @()
Write-Host "check-scope: branch=$BranchName slice=$Slice paths=$($Paths.Count)"

if ($BranchName -like 'contract/*') {
    foreach ($path in $Paths) {
        if (-not (Test-Prefix $path 'docs/api')) {
            $violations += "contract branch may only change docs/api: $path"
        }
    }
}
elseif ($BranchName -like 'feat/ai-*') {
    if ($Slice -ne 'ai') {
        $violations += "slice mismatch: branch requires ai, got $Slice"
    }
    foreach ($path in $Paths) {
        if (Test-Prefix $path 'docs/api') {
            $violations += "feat/ai-* may not change docs/api: $path"
        }
        elseif (-not (Test-Prefix $path 'ai-service') -and -not (Test-Prefix $path 'eval')) {
            $violations += "feat/ai-* may only change ai-service or eval: $path"
        }
    }
}
elseif ($BranchName -like 'feat/app-*') {
    if ($Slice -ne 'app') {
        $violations += "slice mismatch: branch requires app, got $Slice"
    }
    foreach ($path in $Paths) {
        if (Test-Prefix $path 'docs/api') {
            $violations += "feat/app-* may not change docs/api: $path"
        }
        elseif (-not (Test-Prefix $path 'app') -and -not (Test-Prefix $path 'eval/text')) {
            $violations += "feat/app-* may only change app or eval/text: $path"
        }
    }
}

if ($violations.Count -eq 0) {
    Write-Host 'OK: scope clean'
    exit 0
}
foreach ($violation in $violations) {
    Write-Host "VIOLATION: $violation"
}
exit 1
