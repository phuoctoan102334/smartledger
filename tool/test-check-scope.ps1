$check = Join-Path $PSScriptRoot 'check-scope.ps1'

$cases = @(
    @{ Name = 'correct slice'; Slice = 'ai'; Branch = 'feat/ai-demo'; Paths = @('ai-service/app/config.py'); Expected = 0 }
    @{ Name = 'wrong docs/api'; Slice = 'ai'; Branch = 'feat/ai-demo'; Paths = @('docs/api/ai-service.md'); Expected = 1 }
    @{ Name = 'wrong other slice'; Slice = 'ai'; Branch = 'feat/ai-demo'; Paths = @('app/lib/main.dart'); Expected = 1 }
)

$failed = 0
foreach ($case in $cases) {
    & $check -Slice $case.Slice -BranchName $case.Branch -Paths $case.Paths | Out-Null
    $code = $LASTEXITCODE
    if ($code -ne $case.Expected) {
        Write-Host "FAIL: $($case.Name) got $code expected $($case.Expected)"
        $failed++
    }
    else {
        Write-Host "PASS: $($case.Name) -> $code"
    }
}

if ($failed -gt 0) {
    Write-Host "FAILED: $failed case(s)"
    exit 1
}
Write-Host 'OK: 3/3 scope cases passed'
exit 0
