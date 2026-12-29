# SevaSetu Backend & Shared Module Design Specification

This document details the architecture for the SevaSetu `:shared` Kotlin Multiplatform (KMP) module and the `:backend` Ktor Server module.

---

## 1. `:shared` KMP Module Structure

The `:shared` module serves as the single source of truth for business models and logic common to both the Backend and Mobile (Android/iOS) clients.

### Package Structure
- `com.sevasetu.shared.model`: Pure Kotlin data classes (POJOs).
- `com.sevasetu.shared.dto`: Data Transfer Objects for API requests/responses.
- `com.sevasetu.shared.validation`: Shared validation rules (e.g., Email regex, Phone length).
- `com.sevasetu.shared.util`: Constants and shared utilities.

### Models vs. DTOs
- **Models**: Internal representation of entities (e.g., `User`, `ServiceRequest`).
- **DTOs**: Versioned objects for JSON serialization (e.g., `RegisterRequestV1`, `ProfileResponseV1`). This allows the backend to change its internal DB structure without breaking older app versions.

### Serialization Strategy
- Use **Kotlinx Serialization** with the `@Serializable` annotation.
- Shared logic will include custom serializers for types like `Instant` (timestamp) to ensure consistent date formatting across platforms.

---

## 2. `:backend` Ktor Module Structure

### Architecture (Clean Architecture)
- **Routes Layer**: Handlers for HTTP requests (Ktor Routing).
- **Service/Use Case Layer**: Business logic (e.g., `VerifyOtpUseCase`, `MatchProviderService`).
- **Repository Layer**: Database abstraction (using **Exposed**).
- **Data Layer**: Direct SQL execution and mapping to DTOs.

### Core Components
- **Authentication**: JWT-based session management with role-based access control (RBAC).
- **Error Handling**: Centralized `StatusPages` plugin to map exceptions to standard JSON error responses.
- **Configuration**: HOCON (`application.conf`) and Environment Variables for secrets.

---

## 3. PostgreSQL Database Schema

### Table: `users`
- `id`: UUID (PK, non-nullable)
- `mobile_number`: VARCHAR(15) (Unique, Indexed, non-nullable)
- `role`: VARCHAR(20) (Constraint: 'CUSTOMER', 'PROVIDER')
- `is_active`: BOOLEAN (Default: false)
- `created_at`: TIMESTAMP (Default: now())

### Table: `otp_verifications`
- `mobile_number`: VARCHAR(15) (PK)
- `otp_hash`: VARCHAR(128) (Salted hash of the 6-digit code)
- `attempts`: INT (Default: 0)
- `expires_at`: TIMESTAMP (non-nullable)
- `cooldown_until`: TIMESTAMP (For resend throttling)

### Table: `customer_profiles`
- `id`: UUID (PK)
- `user_id`: UUID (FK -> users.id, Unique, non-nullable)
- `full_name`: VARCHAR(100)
- `email`: VARCHAR(255) (Indexed)
- `address_line`: TEXT
- `city`: VARCHAR(100)
- `state`: VARCHAR(100)
- `pin_code`: VARCHAR(6)
- `location`: GEOMETRY(POINT) (For spatial queries)

### Table: `service_providers`
- `id`: UUID (PK)
- `user_id`: UUID (FK -> users.id, Unique)
- `business_name`: VARCHAR(150)
- `category_id`: INT (FK -> service_categories.id)
- `is_verified`: BOOLEAN (Default: false)
- `rating`: DECIMAL(3,2) (Default: 0.0)

### Table: `service_categories`
- `id`: SERIAL (PK)
- `name`: VARCHAR(100)
- `icon_key`: VARCHAR(50)
- `is_active`: BOOLEAN

### Table: `service_requests`
- `id`: UUID (PK)
- `customer_id`: UUID (FK -> users.id)
- `category_id`: INT (FK -> service_categories.id)
- `provider_id`: UUID (FK -> users.id, nullable)
- `status`: VARCHAR(20) ('PENDING', 'ACCEPTED', 'COMPLETED')
- `description`: TEXT
- `price_offered`: DECIMAL(10,2)

---

## 4. Entity Relationships
- **Customer → Service Request**: One-to-Many. A customer creates multiple requests.
- **Service Request → Service Category**: Many-to-One. Each request belongs to a category.
- **Service Request → Provider**: Many-to-One (nullable). A provider accepts a request.

---

## 5. Authentication Flow
1. **Register**: Client sends `mobile` + `role`. Backend creates user (inactive) and generates OTP.
2. **OTP Request**: Code is sent (mocked initially). Entry created in `otp_verifications`.
3. **Verification**: Client sends `mobile` + `otp`. Backend validates hash and expiry.
4. **Activation**: On success, `users.is_active` set to true.
5. **Session**: Backend issues an **Access JWT** (1 hour) and **Refresh Token** (30 days).
6. **Logout**: Refresh token is deleted from the server-side `sessions` table.

---

## 6. OTP Security
- **Expiry**: 5 minutes.
- **Attempts**: Max 3 failed attempts before the OTP is invalidated.
- **Cooldown**: 60 seconds between resend requests.
- **Hashing**: OTPs are stored as Argon2 or BCrypt hashes; never plain text.
- **Rate Limiting**: Throttling by IP and Mobile Number to prevent brute-force.

---

## 7. JWT Security
- **Access Token**: Short-lived, stored in memory or secure storage on mobile.
- **Refresh Token**: Long-lived, stored in `EncryptedSharedPreferences` (Android) or `Keychain` (iOS).
- **Revocation**: The server maintains a list of active refresh tokens; clearing one effectively logs the user out.

---

## 8. Data Protection
- **Encryption at Rest**: PII (Personally Identifiable Information) like addresses can be encrypted using AES-256 before being stored in PostgreSQL.
- **Transit Security**: Strict TLS 1.3 for all API communication.

---

## 9 & 10. App Communication (Android & iOS)
- Both will use the **Ktor HTTP Client**.
- The `HttpClient` configuration (auth headers, JSON serialization, logging) will reside in the `:shared` module.
- iOS will use the `Darwin` engine, and Android will use the `OkHttp` engine, both wrapped by the shared core.

---

## 11. Code Sharing Strategy
- **Shared**: DTOs, Validation Logic, API Client config, Error constants.
- **Android-Specific**: UI (Compose), GPS Permission handling, Image cropping.
- **Backend-Specific**: DB Migrations, SQL execution, SMS Gateway integration, JWT Signing.

---

## 12. Database Recommendation
- **Client**: Stay with **SQLDelight** for local caching (offline support).
- **Backend**: Use **JetBrains Exposed**. It provides a typesafe Kotlin DSL for PostgreSQL and handles server-side features (like `JOIN` optimizations and `POINT` geometry) better than SQLDelight.

---

## 13. Environment Configuration
- **Dev**: `localhost:8080`, H2/Local Postgres, Mock SMS.
- **Staging**: `api-staging.sevasetu.com`, Cloud Postgres, Sandbox SMS.
- **Prod**: `api.sevasetu.com`, Managed RDS, Real SMS Provider.

---

## 14. Database Migration
- Use **Flyway** or **Liquibase**. Migration scripts (`V1__Initial_Setup.sql`) will be stored in `:backend/resources/db/migration`.

---

## 15. Backup & Recovery
- Daily automated snapshots of PostgreSQL.
- Point-in-time recovery (PITR) enabled for production.

---

## 16. Future Extensibility
- **Provider Verification**: Add a `verification_documents` table linked to `service_providers`.
- **Matching**: Use PostGIS queries in the Repository layer to find providers within X km.
- **Payments**: Add a `transactions` table linked to `service_requests`.
- **Chat**: Integrate Ktor WebSockets.
