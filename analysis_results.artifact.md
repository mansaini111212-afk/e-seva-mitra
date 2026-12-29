# SevaSetu Backend Phase 1 Architecture Plan

This plan outlines the architecture for the SevaSetu backend, designed to support the current Android app and ensure seamless future migration to Kotlin Multiplatform (KMP) and iOS.

## 1. Backend Technology Stack

- **Language**: Kotlin
- **Framework**: Ktor Server (Asynchronous, non-blocking, and KMP-friendly)
- **Database**: PostgreSQL
- **ORM/Database Access**: Exposed (Kotlin SQL library) or SQLDelight (to maintain parity with the mobile app)
- **Dependency Injection**: Koin (matching the Android app)
- **Authentication**: JWT (JSON Web Tokens) for session management
- **Serialization**: Kotlinx Serialization (shared models)
- **Hosting**: Docker-ready for cloud deployment (AWS/GCP/Azure)

## 2. Database Schema (PostgreSQL)

### Table: `users`
| Column | Type | Description |
| :--- | :--- | :--- |
| `id` | UUID (PK) | Primary Key |
| `mobile_number` | VARCHAR(15) | Unique, Verified mobile number |
| `role` | VARCHAR(20) | 'CUSTOMER' or 'PROVIDER' |
| `is_verified` | BOOLEAN | OTP verification status |
| `created_at` | TIMESTAMP | Registration timestamp |

### Table: `customer_profiles`
| Column | Type | Description |
| :--- | :--- | :--- |
| `id` | UUID (PK) | Primary Key |
| `user_id` | UUID (FK) | Reference to `users.id` |
| `full_name` | VARCHAR(100) | |
| `email` | VARCHAR(255) | Optional |
| `profile_photo_url`| TEXT | S3/Storage link |
| `address_line` | TEXT | |
| `city` | VARCHAR(100) | |
| `state` | VARCHAR(100) | |
| `pin_code` | VARCHAR(6) | |
| `latitude` | DECIMAL | For service matching |
| `longitude` | DECIMAL | For service matching |

### Table: `service_categories`
| Column | Type | Description |
| :--- | :--- | :--- |
| `id` | SERIAL (PK) | |
| `name` | VARCHAR(100) | e.g., 'Government Services' |
| `icon_key` | VARCHAR(50) | Key to map to client-side icons |
| `description` | TEXT | |

### Table: `service_requests`
| Column | Type | Description |
| :--- | :--- | :--- |
| `id` | UUID (PK) | |
| `customer_id` | UUID (FK) | Reference to `users.id` |
| `category_id` | INT (FK) | Reference to `service_categories.id` |
| `description` | TEXT | Request details |
| `status` | VARCHAR(20) | 'PENDING', 'ACCEPTED', 'COMPLETED', 'CANCELLED' |
| `created_at` | TIMESTAMP | |

## 3. REST API Structure

### Auth Endpoints
- `POST /v1/auth/register`: Register mobile and role. Triggers OTP.
- `POST /v1/auth/verify-otp`: Validates code, returns JWT.
- `POST /v1/auth/login`: Mobile-based login. Triggers OTP.
- `POST /v1/auth/resend-otp`: Resets timer and sends new code.

### Profile Endpoints
- `GET /v1/customer/profile`: Fetch current profile.
- `PUT /v1/customer/profile`: Update details/photo.

### Service Endpoints
- `GET /v1/services/categories`: List categories for the Home screen.
- `POST /v1/services/request`: Create a new service request.
- `GET /v1/services/my-requests`: List user's active/past requests.

## 4. Authentication & OTP Strategy

1.  **Request**: User enters mobile -> Backend generates a 6-digit code.
2.  **Storage**: OTP stored in Redis or a `verification_codes` table with a 5-minute TTL.
3.  **Verification**: User submits OTP -> Backend checks TTL and value -> Marks user as `is_verified`.
4.  **Session**: Backend issues a JWT containing `user_id` and `role`. The Android app stores this securely in EncryptedSharedPreferences.

## 5. Security Architecture

- **Transport**: Mandatory HTTPS (TLS 1.3).
- **Secrets Management**: API keys and DB credentials stored in environment variables (never in code).
- **Rate Limiting**: Throttling on OTP and login endpoints to prevent brute-force attacks.
- **Input Validation**: Strict server-side validation for all fields (regex, length, types).

## 6. Environment Structure

- **Development**: Local machine, H2 or local PostgreSQL.
- **Staging**: Cloud environment (e.g., Heroku/Render) for testing with the Android app.
- **Production**: Scalable cloud cluster with managed PostgreSQL (RDS/Cloud SQL).

## 7. App vs. Backend Responsibility

| Feature | Android App (Client) | Backend (Server) |
| :--- | :--- | :--- |
| **Logic** | UI State, Input Format Validation | Data Persistence, Auth Validation, Matching |
| **Storage**| Local cache (SQLDelight), Session Token | Central Database (PostgreSQL), Files (S3) |
| **Security**| Secure Token Storage, Biometrics | JWT Signing, Permission Checks, Encryption |

## 8. KMP & iOS Compatibility

To ensure future migration:
1.  **Shared Module**: We will move the `core.model` package into a new `shared` KMP module. Both the Android app and the Ktor Backend will depend on this.
2.  **DTOs**: Use the same `@Serializable` classes for API requests/responses in both client and server.
3.  **Ktor Client**: The Ktor client used in Android is already KMP-compatible. Moving it to `commonMain` later will require zero changes to the networking logic.

## 9. Proposed File/Module Changes

### New Module: `:backend`
- `src/main/kotlin/com/sevasetu/backend/Application.kt`: Server entry point.
- `src/main/kotlin/com/sevasetu/backend/plugins/`: Auth, Routing, and Serialization config.
- `src/main/kotlin/com/sevasetu/backend/routes/`: API endpoint logic.

### New Module: `:shared` (KMP)
- `commonMain/kotlin/com/sevasetu/app/core/model/`: Move existing domain models here.

### Android Modifications
- `core.data.remote`: Replace mock implementations with real Ktor `HttpClient` calls.
- `core.data.auth`: Update `AuthRepositoryImpl` to call `/v1/auth` endpoints.
- `core.data.repository`: Update `CustomerProfileRepositoryImpl` to sync with the backend.
