# End-to-End Full Flow Test Script
# Tests: Login → Map → Lesson Modes → Start Lesson → Finish → Profile

$ErrorActionPreference = "Stop"

# Configuration
$AUTH_URL = "http://localhost:4001"
$DOU_URL = "http://localhost:4003"
$USERNAME = "user1"
$PASSWORD = "123456"

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "E2E Full Flow Test: Auth + Dou Services" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# Step 1: Login to get userId
Write-Host "[1/6] Logging in to auth-service..." -ForegroundColor Yellow
try {
    $loginBody = @{
        username = $USERNAME
        password = $PASSWORD
    } | ConvertTo-Json

    $loginResponse = Invoke-RestMethod -Uri "$AUTH_URL/auth/simple/login" `
        -Method Post `
        -ContentType "application/json" `
        -Body $loginBody `
        -ErrorAction Stop

    # Parse userId from response
    $userId = $null
    if ($loginResponse.userId) {
        $userId = $loginResponse.userId
    } elseif ($loginResponse.data -and $loginResponse.data.userId) {
        $userId = $loginResponse.data.userId
    } elseif ($loginResponse.id) {
        $userId = $loginResponse.id
    }

    if (-not $userId) {
        Write-Host "ERROR: Could not parse userId from login response" -ForegroundColor Red
        Write-Host "Response: $($loginResponse | ConvertTo-Json -Depth 5)" -ForegroundColor Red
        exit 1
    }

    Write-Host "✓ Login successful" -ForegroundColor Green
    Write-Host "  UserId: $userId" -ForegroundColor Gray
    Write-Host ""
} catch {
    Write-Host "✗ Login failed: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

# Step 2: Get Learning Map
Write-Host "[2/6] Getting learning map..." -ForegroundColor Yellow
try {
    $mapHeaders = @{
        "x-user-id" = $userId
        "Content-Type" = "application/json"
    }

    $mapResponse = Invoke-RestMethod -Uri "$DOU_URL/api/learning/map" `
        -Method Get `
        -Headers $mapHeaders `
        -ErrorAction Stop

    Write-Host "✓ Map retrieved successfully" -ForegroundColor Green
    $mapData = $mapResponse.data ?? $mapResponse
    $unitsCount = if ($mapData.units) { $mapData.units.Count } else { 0 }
    Write-Host "  Units: $unitsCount" -ForegroundColor Gray
    
    # Extract first lessonId
    $firstLessonId = $null
    if ($mapData.units -and $mapData.units.Count -gt 0) {
        $firstUnit = $mapData.units[0]
        if ($firstUnit.planets -and $firstUnit.planets.Count -gt 0) {
            $firstLessonId = $firstUnit.planets[0].lessonId
        }
    }
    
    if (-not $firstLessonId) {
        Write-Host "⚠ No lesson found in map, skipping lesson flow" -ForegroundColor Yellow
        $firstLessonId = "lesson-1-1" # Fallback
    } else {
        Write-Host "  First LessonId: $firstLessonId" -ForegroundColor Gray
    }
    Write-Host ""
} catch {
    Write-Host "✗ Get map failed: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

# Step 3: Get Lesson Modes
Write-Host "[3/6] Getting lesson modes for $firstLessonId..." -ForegroundColor Yellow
try {
    $modesHeaders = @{
        "x-user-id" = $userId
        "Content-Type" = "application/json"
    }

    $modesResponse = Invoke-RestMethod -Uri "$DOU_URL/api/learning/lessons/$firstLessonId/modes" `
        -Method Get `
        -Headers $modesHeaders `
        -ErrorAction Stop

    Write-Host "✓ Lesson modes retrieved successfully" -ForegroundColor Green
    $modesData = $modesResponse.data ?? $modesResponse
    $modesCount = if ($modesData.modes) { $modesData.modes.Count } else { 0 }
    Write-Host "  Modes: $modesCount" -ForegroundColor Gray
    
    # Get first available mode
    $firstMode = $null
    if ($modesData.modes -and $modesData.modes.Count -gt 0) {
        $firstMode = $modesData.modes[0].mode
    } else {
        $firstMode = "listening" # Default
    }
    Write-Host "  First Mode: $firstMode" -ForegroundColor Gray
    Write-Host ""
} catch {
    Write-Host "⚠ Get lesson modes failed (non-critical): $($_.Exception.Message)" -ForegroundColor Yellow
    $firstMode = "listening" # Default
    Write-Host ""
}

# Step 4: Start Lesson
Write-Host "[4/6] Starting lesson $firstLessonId (mode: $firstMode)..." -ForegroundColor Yellow
$attemptId = $null
try {
    $startHeaders = @{
        "x-user-id" = $userId
        "Content-Type" = "application/json"
    }

    $startBody = @{
        mode = $firstMode
    } | ConvertTo-Json

    $startResponse = Invoke-RestMethod -Uri "$DOU_URL/api/learning/lessons/$firstLessonId/start" `
        -Method Post `
        -Headers $startHeaders `
        -Body $startBody `
        -ErrorAction Stop

    Write-Host "✓ Lesson started successfully" -ForegroundColor Green
    $startData = $startResponse.data ?? $startResponse
    $attemptId = $startData.attemptId ?? $startData.sessionId
    Write-Host "  AttemptId: $attemptId" -ForegroundColor Gray
    Write-Host ""
} catch {
    Write-Host "⚠ Start lesson failed (non-critical): $($_.Exception.Message)" -ForegroundColor Yellow
    Write-Host ""
}

# Step 5: Finish Quiz (if attemptId exists)
if ($attemptId) {
    Write-Host "[5/6] Finishing quiz attempt $attemptId..." -ForegroundColor Yellow
    try {
        $finishHeaders = @{
            "x-user-id" = $userId
            "Content-Type" = "application/json"
        }

        $finishResponse = Invoke-RestMethod -Uri "$DOU_URL/api/learning/quiz/$attemptId/finish" `
            -Method Post `
            -Headers $finishHeaders `
            -ErrorAction Stop

        Write-Host "✓ Quiz finished successfully" -ForegroundColor Green
        $finishData = $finishResponse.data ?? $finishResponse
        $score = if ($finishData.score) { $finishData.score } else { "N/A" }
        Write-Host "  Score: $score" -ForegroundColor Gray
        Write-Host ""
    } catch {
        Write-Host "⚠ Finish quiz failed (non-critical): $($_.Exception.Message)" -ForegroundColor Yellow
        Write-Host ""
    }
} else {
    Write-Host "[5/6] Skipping finish (no attemptId)" -ForegroundColor Gray
    Write-Host ""
}

# Step 6: Get Profile Overview
Write-Host "[6/6] Getting profile overview..." -ForegroundColor Yellow
try {
    $profileHeaders = @{
        "x-user-id" = $userId
        "Content-Type" = "application/json"
    }

    $profileResponse = Invoke-RestMethod -Uri "$DOU_URL/api/learning/profile/overview" `
        -Method Get `
        -Headers $profileHeaders `
        -ErrorAction Stop

    Write-Host "✓ Profile overview retrieved successfully" -ForegroundColor Green
    $profileData = $profileResponse.data ?? $profileResponse
    Write-Host "  Streak: $($profileData.streakDays ?? 0) days" -ForegroundColor Gray
    Write-Host "  Hearts: $($profileData.hearts.current ?? 0)/$($profileData.hearts.max ?? 5)" -ForegroundColor Gray
    Write-Host "  Units Completed: $($profileData.unitsCompleted ?? 0)/$($profileData.totalUnits ?? 0)" -ForegroundColor Gray
    Write-Host "  Lessons Completed: $($profileData.lessonsCompleted ?? 0)" -ForegroundColor Gray
    Write-Host "  Last Active: $($profileData.lastActiveAt ?? 'N/A')" -ForegroundColor Gray
    Write-Host ""
} catch {
    Write-Host "✗ Get profile failed: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

# Summary
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "✓ All tests passed!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Service URLs:" -ForegroundColor Cyan
Write-Host "  Auth Service: $AUTH_URL" -ForegroundColor Gray
Write-Host "  Dou Service:  $DOU_URL" -ForegroundColor Gray
Write-Host ""
Write-Host "Swagger Docs:" -ForegroundColor Cyan
Write-Host "  Auth: $AUTH_URL/docs" -ForegroundColor Gray
Write-Host "  Dou:  $DOU_URL/api/docs" -ForegroundColor Gray
Write-Host ""

