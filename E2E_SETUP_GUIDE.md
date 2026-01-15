# End-to-End Setup Guide

## PHẦN A — Docker Infrastructure

### A1) Docker Compose Configuration

Services configured in `docker-compose.yml`:

- **auth-service**: Port `4001:3000` (external:internal)
- **dou-service**: Port `4003:3001` (external:internal)
- **auth-db**: PostgreSQL on port `5433:5432`
- **dou-db**: PostgreSQL on port `5436:5432`
- **bb-minio**: MinIO on ports `9000:9000` and `9001:9001`
- All services on `brainbattle-net` network

### A2) Start Command

```bash
# From brainbattle-infra directory
cd brainbattle-infra

# Start services
docker compose up -d auth-service auth-db dou-service dou-db bb-minio

# View logs
docker compose logs -f auth dou-service

# Stop services
docker compose down
```

### A3) Expected Logs

**Auth Service:**
```
auth     | Prisma migrations applied successfully
auth     | Application is running on port 3000
auth     | Swagger running at http://0.0.0.0:3000/docs
```

**Dou Service:**
```
dou-service | Prisma migrations applied successfully
dou-service | BrainBattle Duo service is running on port 3001
dou-service | Swagger UI available at http://0.0.0.0:3001/api/docs
dou-service | MinIO bucket 'bb-learning' is ready
```

### A4) Swagger URLs

- **Auth Service**: http://localhost:4001/docs
- **Dou Service**: http://localhost:4003/api/docs

---

## PHẦN B — Test bằng userId thật từ auth (curl)

### B1) Login Response Format

```json
{
  "userId": "123e4567-e89b-12d3-a456-426614174000",
  "username": "user1",
  "displayName": "User 1"
}
```

### B2) Test Script

**File**: `brainbattle-infra/scripts/e2e_test.ps1`

**Usage:**
```powershell
# From brainbattle-infra directory
cd scripts
.\e2e_test.ps1
```

**What it does:**
1. Login to auth-service and extract userId
2. Call `/api/learning/map` with `x-user-id` header
3. Call `/api/learning/profile/overview` with `x-user-id` header
4. Call `/api/learning/profile/recent-attempts` with `x-user-id` header

### B3) Expected Output

```
========================================
E2E Test: Auth + Dou Services
========================================

[1/4] Logging in to auth-service...
✓ Login successful
  UserId: 123e4567-e89b-12d3-a456-426614174000

[2/4] Getting learning map from dou-service...
✓ Map retrieved successfully
  Units: 20

[3/4] Getting profile overview from dou-service...
✓ Profile overview retrieved successfully
  Streak: 0 days
  Hearts: 5/5
  Units Completed: 0/20
  Lessons Completed: 0

[4/4] Getting recent attempts from dou-service...
✓ Recent attempts retrieved successfully
  Attempts: 0

========================================
✓ All tests passed!
========================================
```

---

## PHẦN C — Mobile: login → lưu session → call /learning/map

### C1) Files Created/Modified

**Created:**
- `lib/core/network/dou_api_client.dart` - Dio client với interceptor tự động thêm `x-user-id`
- `lib/features/learning/data/learning_map_repository.dart` - Repository cho learning map

**Modified:**
- `lib/features/auth/login/login_repository.dart` - Lưu userId sau login
- `lib/features/auth/splash/splash_page.dart` - Check session và auto navigate
- `lib/features/learning/ui/galaxy_map_screen.dart` - Dùng DouApiClient mới

### C2) Login Handler Snippet

```dart
// In login_page.dart - _submit() method
final ok = await _vm.login(_username.text.trim(), _password.text);
if (ok) {
  // userId is automatically saved to UserSession (SharedPreferences)
  // via LoginRepository.login()
  
  if (kDebugMode) {
    final userId = await UserSession.instance.getUserId();
    print('[LoginPage] Login successful, userId: $userId');
  }
  
  Navigator.of(context).pushReplacementNamed(
    MainShell.routeName,
    arguments: {'initialIndex': 2}, // Feed tab
  );
}
```

### C3) Splash/Init Load Session Snippet

```dart
// In splash_page.dart - _goNext() method
Future<void> _goNext() async {
  if (!mounted || _navigated) return;
  _navigated = true;
  
  // Check if user is already logged in
  final isLoggedIn = await UserSession.instance.isLoggedIn();
  final userId = await UserSession.instance.getUserId();
  
  if (isLoggedIn && userId != null) {
    // User is logged in, go to MainShell
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const MainShell(initialIndex: 2),
        transitionDuration: const Duration(milliseconds: 300),
        transitionsBuilder: (context, animation, secondary, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  } else {
    // User not logged in, go to StarterPage
    Navigator.of(context).pushReplacement(...);
  }
}
```

### C4) Dio Interceptor Code

```dart
// In dou_api_client.dart
_dio.interceptors.add(
  InterceptorsWrapper(
    onRequest: (options, handler) async {
      // Get userId from UserSession
      final userId = await UserSession.instance.getUserId();
      if (userId != null && userId.isNotEmpty) {
        options.headers['x-user-id'] = userId;
        if (kDebugMode) {
          debugPrint('[DouApiClient] Request: ${options.method} ${options.path}');
          debugPrint('[DouApiClient] Headers: x-user-id=$userId');
        }
      }
      return handler.next(options);
    },
  ),
);
```

### C5) Map Screen Usage

```dart
// In galaxy_map_screen.dart
Future<void> _load() async {
  try {
    // Call GET /api/learning/map using DouApiClient (automatically includes x-user-id)
    final mapResponse = await _mapRepo.getMap();
    final mapData = mapResponse['data'] ?? mapResponse;
    
    // Process map data...
  } catch (e) {
    // Handle error...
  }
}
```

---

## PHẦN D — End-to-End: map → lesson → profile

### D1) Endpoint Flow

1. **GET /api/learning/map** - Get map with units and lessons
2. **GET /api/learning/lessons/:lessonId/modes** - Get mode states for a lesson
3. **POST /api/learning/lessons/:lessonId/start** - Start a lesson (creates attempt)
4. **POST /api/learning/quiz/:attemptId/finish** - Finish quiz (updates progress)
5. **GET /api/learning/profile/overview** - Get profile with updated progress

### D2) Full Flow Test Script

**File**: `brainbattle-infra/scripts/e2e_full_flow.ps1`

**Usage:**
```powershell
cd brainbattle-infra/scripts
.\e2e_full_flow.ps1
```

### D3) Curl Command Sequence

```bash
# 1. Login
USER_ID=$(curl -s -X POST http://localhost:4001/auth/simple/login \
  -H "Content-Type: application/json" \
  -d '{"username": "user1", "password": "123456"}' \
  | jq -r '.userId // .data.userId')

echo "UserId: $USER_ID"

# 2. Get Map
curl -X GET "http://localhost:4003/api/learning/map" \
  -H "x-user-id: $USER_ID" \
  -H "Content-Type: application/json"

# 3. Get Lesson Modes
LESSON_ID="lesson-1-1"
curl -X GET "http://localhost:4003/api/learning/lessons/$LESSON_ID/modes" \
  -H "x-user-id: $USER_ID" \
  -H "Content-Type: application/json"

# 4. Start Lesson
ATTEMPT_ID=$(curl -s -X POST "http://localhost:4003/api/learning/lessons/$LESSON_ID/start" \
  -H "x-user-id: $USER_ID" \
  -H "Content-Type: application/json" \
  -d '{"mode": "listening"}' \
  | jq -r '.data.attemptId // .data.sessionId // .attemptId')

echo "AttemptId: $ATTEMPT_ID"

# 5. Finish Quiz
curl -X POST "http://localhost:4003/api/learning/quiz/$ATTEMPT_ID/finish" \
  -H "x-user-id: $USER_ID" \
  -H "Content-Type: application/json"

# 6. Get Profile Overview (should show updated progress)
curl -X GET "http://localhost:4003/api/learning/profile/overview" \
  -H "x-user-id: $USER_ID" \
  -H "Content-Type: application/json"
```

### D4) Expected Responses

**Map Response:**
```json
{
  "success": true,
  "data": {
    "units": [
      {
        "unitId": "unit-1",
        "title": "Unit 1",
        "planets": [
          {
            "lessonId": "lesson-1-1",
            "title": "Lesson 1",
            "state": "available"
          }
        ]
      }
    ]
  }
}
```

**Lesson Modes Response:**
```json
{
  "success": true,
  "data": {
    "modes": [
      {
        "mode": "listening",
        "state": "available",
        "bestScore": 0,
        "completedAt": null
      }
    ]
  }
}
```

**Start Lesson Response:**
```json
{
  "success": true,
  "data": {
    "attemptId": "clxyz123",
    "lessonId": "lesson-1-1",
    "mode": "listening",
    "question": { ... }
  }
}
```

**Finish Quiz Response:**
```json
{
  "success": true,
  "data": {
    "attemptId": "clxyz123",
    "score": 8,
    "total": 10,
    "accuracy": 0.8
  }
}
```

**Profile Overview Response:**
```json
{
  "success": true,
  "data": {
    "userId": 1,
    "streakDays": 0,
    "hearts": { "current": 5, "max": 5 },
    "unitsCompleted": 0,
    "totalUnits": 20,
    "lessonsCompleted": 1,
    "lastActiveAt": "2024-01-15T10:30:00.000Z"
  }
}
```

---

## Checklist

### ✅ PHẦN A — Docker infra
- [x] auth-service + auth-db configured
- [x] dou-service + dou-db configured
- [x] Ports mapped: auth 4001, dou 4003
- [x] Services on same network
- [x] No hardcoded localhost in containers

### ✅ PHẦN B — Test bằng userId thật
- [x] Script `e2e_test.ps1` created
- [x] Login endpoint returns userId
- [x] Map endpoint works with x-user-id
- [x] Profile endpoints work with x-user-id

### ✅ PHẦN C — Mobile login → map
- [x] AuthApiService saves userId to UserSession
- [x] UserSession persists to SharedPreferences
- [x] Splash checks session and auto-navigates
- [x] DouApiClient with Dio interceptor adds x-user-id
- [x] GalaxyMapScreen uses DouApiClient

### ✅ PHẦN D — End-to-end flow
- [x] All endpoints available: map, modes, start, finish, profile
- [x] Full flow script `e2e_full_flow.ps1` created
- [x] Curl commands documented

---

## Quick Start

1. **Start services:**
   ```bash
   cd brainbattle-infra
   docker compose up -d auth-service auth-db dou-service dou-db bb-minio
   ```

2. **Run test script:**
   ```powershell
   cd scripts
   .\e2e_test.ps1
   ```

3. **Run full flow:**
   ```powershell
   .\e2e_full_flow.ps1
   ```

4. **Test in mobile app:**
   - Login with username/password
   - Navigate to Learn tab (index 3)
   - Map should load automatically with x-user-id header

---

## Troubleshooting

### Services not starting
- Check logs: `docker compose logs auth dou-service`
- Check ports: `netstat -an | findstr "4001 4003"`

### Login fails
- Ensure auth-db is running: `docker compose ps auth-db`
- Check if user exists: `docker compose exec auth-db psql -U postgres -d brainbattle_auth -c "SELECT username FROM \"User\" LIMIT 5;"`

### Map API fails
- Check dou-db is running: `docker compose ps dou-db`
- Check x-user-id header is sent: Look for logs in dou-service

### Mobile can't connect
- Android emulator: Use `http://10.0.2.2:4003`
- iOS simulator: Use `http://localhost:4003`
- Physical device: Update `DOU_BASE_URL` constant in `dou_api_client.dart`

