param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('ai', 'app')]
    [string]$Name,
    [string]$Branch,
    [switch]$Remove
)

$ErrorActionPreference = 'Stop'

$repoRoot = (git rev-parse --show-toplevel).Trim()
$parent = Split-Path -Parent $repoRoot
$wt = Join-Path $parent "smartledger-$Name-wt"

if ($Remove) {
    if (Test-Path -LiteralPath $wt) {
        git worktree remove -- $wt
        if ($LASTEXITCODE -ne 0) {
            throw "Cannot remove worktree (uncommitted or generated files). Clean it first: $wt"
        }
        Write-Host "Removed worktree: $wt"
    }
    else {
        Write-Host "Worktree not found: $wt"
    }
    exit 0
}

if (-not $Branch) {
    throw 'Branch is required unless -Remove is used.'
}
$branchName = "feat/$Name-$Branch"

git show-ref --verify --quiet "refs/heads/$branchName"
if ($LASTEXITCODE -ne 0) {
    git branch $branchName main
    Write-Host "Created branch: $branchName"
}

if (-not (Test-Path -LiteralPath $wt)) {
    git worktree add -- $wt $branchName
    Write-Host "Created worktree: $wt"
}

git config extensions.worktreeConfig true
git -C $wt sparse-checkout init --cone
if ($Name -eq 'ai') {
    git -C $wt sparse-checkout set ai-service eval docs/api docs/adr .github
}
else {
    git -C $wt sparse-checkout set app docs/api docs/adr eval/text .github
}

Write-Host "Worktree: $wt"
Write-Host "cd $wt"
