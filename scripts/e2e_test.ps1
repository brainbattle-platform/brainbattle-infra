# End-to-End Test Script for Auth + Dou Services
# Tests: Login → Get Map → Get Profile Overview

$ErrorActionPreference = "Stop"

# Configuration
$AUTH_URL = "http://localhost:4001"
$DOU_URL = "http://localhost:4003"
$USERNAME = "user1"
$PASSWORD = "123456"

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "E2E Test: Auth + Dou Services" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# Step 1: Login to get userId
Write-Host "[1/4] Logging in to auth-service..." -ForegroundColor Yellow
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
    Write-Host "  Username: $($loginResponse.username ?? $loginResponse.data.username ?? 'N/A')" -ForegroundColor Gray
    Write-Host ""
} catch {
    Write-Host "✗ Login failed: $($_.Exception.Message)" -ForegroundColor Red
    if ($_.ErrorDetails.Message) {
        Write-Host "  Details: $($_.ErrorDetails.Message)" -ForegroundColor Red
    }
    exit 1
}

# Step 2: Get Learning Map
Write-Host "[2/4] Getting learning map from dou-service..." -ForegroundColor Yellow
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
    
    # Extract first lessonId if available
    $firstLessonId = $null
    if ($mapData.units -and $mapData.units.Count -gt 0) {
        $firstUnit = $mapData.units[0]
        if ($firstUnit.planets -and $firstUnit.planets.Count -gt 0) {
            $firstLessonId = $firstUnit.planets[0].lessonId
        }
    }
    Write-Host "  First LessonId: $($firstLessonId ?? 'N/A')" -ForegroundColor Gray
    Write-Host ""
} catch {
    Write-Host "✗ Get map failed: $($_.Exception.Message)" -ForegroundColor Red
    if ($_.ErrorDetails.Message) {
        Write-Host "  Details: $($_.ErrorDetails.Message)" -ForegroundColor Red
    }
    exit 1
}

# Step 3: Get Profile Overview
Write-Host "[3/4] Getting profile overview from dou-service..." -ForegroundColor Yellow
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
    Write-Host ""
} catch {
    Write-Host "✗ Get profile failed: $($_.Exception.Message)" -ForegroundColor Red
    if ($_.ErrorDetails.Message) {
        Write-Host "  Details: $($_.ErrorDetails.Message)" -ForegroundColor Red
    }
    exit 1
}

# Step 4: Get Recent Attempts
Write-Host "[4/4] Getting recent attempts from dou-service..." -ForegroundColor Yellow
try {
    $attemptsHeaders = @{
        "x-user-id" = $userId
        "Content-Type" = "application/json"
    }

    $attemptsResponse = Invoke-RestMethod -Uri "$DOU_URL/api/learning/profile/recent-attempts?limit=5" `
        -Method Get `
        -Headers $attemptsHeaders `
        -ErrorAction Stop

    Write-Host "✓ Recent attempts retrieved successfully" -ForegroundColor Green
    $attemptsData = $attemptsResponse.data ?? $attemptsResponse
    $attemptsCount = if ($attemptsData.items) { $attemptsData.items.Count } else { 0 }
    Write-Host "  Attempts: $attemptsCount" -ForegroundColor Gray
    Write-Host ""
} catch {
    Write-Host "⚠ Get recent attempts failed (non-critical): $($_.Exception.Message)" -ForegroundColor Yellow
    Write-Host ""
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

