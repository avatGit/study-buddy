# StudyBuddy frontend architecture

## Purpose and stack

This document defines the Flutter V1 structure and integration conventions. The app serves learners and tutors and includes a responsive, Web-first administrator portal in this Flutter project. Administrators use the same login API; there is no separate admin login or student-facing Admin link. ADMIN sessions on Web enter `/admin`; ADMIN sessions on Android/iOS see a Web-portal notice and are not given admin navigation. Non-admin users are redirected away from `/admin`. The backend remains the source of truth for permissions, statuses, ratings and university scope; client guards are only a UX boundary.

Use Flutter with Dart, feature-first organization, BLoC/Cubit for state management, a declarative router, Dio (or the selected HTTP client), JSON serialization, and secure platform storage for refresh credentials. Confirm exact package versions in `pubspec.yaml` and the course guide before implementation.

## App layers

```text
lib/
  app/                 # app bootstrap, router, theme
  core/                # API client, auth storage, errors, shared widgets
  features/
    auth/               # pages, bloc, repository, models, api service
    home/
    tutor_search/
    tutor_profile/
    tutor_editor/
    availability/
    session_requests/
    sessions/
    reviews/
    notifications/
    admin/               # Web-only administrator workflows
```

Feature flow: **Page/Widgets -> BLoC/Cubit -> Repository contract -> Repository implementation -> API service/client -> REST API**. UI widgets do not call Dio or parse HTTP responses. Repositories map DTOs to app models and isolate transport details.

## Feature and BLoC map

| Feature              | BLoC/Cubit                                  | Main responsibility                                                                  |
| -------------------- | ------------------------------------------- | ------------------------------------------------------------------------------------ |
| Authentication       | `AuthCubit`                                 | Register, login, restore session, refresh credentials, reload current user, logout.  |
| Home                 | `HomeCubit`                                 | Load upcoming sessions, shortcuts and notification count from existing repositories. |
| Tutor discovery      | `TutorSearchCubit`                          | Search, filters, pagination, retry and empty results.                                |
| Public tutor profile | `TutorProfileCubit`                         | Load public tutor data and availability; the page loads public reviews.              |
| Tutor profile editor | `TutorProfileCubit`                         | Edit bio/study level/subjects/availability/exceptions, preview and publish/unpublish.|
| Requests and sessions | `SessionsPage`, `ApiInteractionsRepository` | List requests/sessions and perform status-dependent request/session actions.         |
| Reviews              | `SessionsPage`, `ApiInteractionsRepository` | Submit eligible learner reviews and list public tutor reviews.                       |
| Notifications        | `NotificationsBloc`                         | Load/filter own notifications, optimistically mark read with rollback and deep-link.  |
| Admin portal          | `AdminDisputesCubit`, `AdminModerationCubit` | Web-only dispute queue/detail/resolution and supported tutor/review moderation actions. |
| Account              | `AuthCubit`                                 | Read account details, update the account full name/avatar, change the password, and log out. |

Avoid a global BLoC for unrelated feature state. Reuse shared auth/session state only for cross-cutting identity and token lifecycle.

## Navigation map

```text
Startup -> refresh-token restore -> Sign in / Register
                                   -> Home tab
Home tab -> nested destinations (when implemented): Tutor Search -> Tutor Profile -> Session Request
Search tab -> tutor discovery and nested tutor/profile flows
My Sessions tab -> session list and nested session detail/actions
Profile tab -> compact identity header -> Manage Account (name, read-only email, avatar) or Password & Security
Tutor profile -> nested Tutor Space -> Profile Editor -> Subjects -> Availability -> Preview -> Publish
```

The only student top-level destinations are **Home**, **Search**, **My Sessions**, and **Profile**. Other student destinations are nested flows, not additional tabs. The current app implements the four-tab shell, authentication, tutor discovery/profile, tutor profile editor, requests, sessions, reviews, participant disputes, and notification inbox. Notification links route to their request/session context; participant dispute detail uses `GET /api/disputes/:id`. Tutor functions are enabled for a user who has a tutor profile. Navigation guards improve UX but do not replace API authorization. The admin portal is a separate guarded Web route, not a student navigation destination.

Android push uses Firebase Cloud Messaging (FCM) only as a supplement to MongoDB-backed in-app notifications. `main.dart` initializes Firebase with the Android options explicitly and registers the background handler only on Android; the app does not initialize Firebase for Web. `firebase_messaging`'s FID `onRegistered` stream is used instead of deprecated registration-token APIs. Users opt in from the Notifications screen, after which the authenticated client posts the FID to `/api/push-installations`; the API derives ownership from the access token. Logout attempts an authenticated removal before clearing credentials, and registration after an account switch reassigns that FID to the new account. Foreground pushes show a generic in-app prompt; Android displays notification payloads in the background. Tap navigation is held until auth restoration finishes, then opens the existing session/request or dispute route. Push payloads contain only a notification ID and resource reference; the inbox remains available if push delivery fails. The generated FlutterFire options file may contain other platform configuration, but Android push code reads only `DefaultFirebaseOptions.android`.

## API integration

Use `API_BASE_URL` for environment-specific base URL configuration. The Dio interceptor adds the short-lived bearer access token. Concurrent `401` responses share one refresh future; the client calls `POST /api/auth/refresh` outside the authenticated interceptor, securely stores both rotated tokens before retrying, and retries each eligible request at most once. Login, registration, and refresh requests are never recursively refreshed. A failed refresh clears stored credentials and transitions to sign-in once. Store access and refresh credentials together in platform secure storage; never log them. On Web, the existing `flutter_secure_storage` implementation uses WebCrypto and stores encrypted values in browser storage; its Web implementation is experimental and only works on HTTPS or localhost. This does not make browser tokens immune to same-origin script compromise, so production must use HTTPS and a strong Content Security Policy.

The admin portal uses the same API auth repository, verified API role, secure-token abstraction and logout flow as the student client. A successful login or restored session with role `ADMIN` routes to `/admin` only on Web. Signed-out users are sent to `/auth`; authenticated `USER` accounts are sent back to `/home` if they request an admin route. On mobile, an ADMIN receives a brief Web-only notice with a sign-out action. All admin requests continue to rely on backend authorization.

The implemented admin API supports:

- Dispute queue (`GET /api/admin/disputes`, optional `OPEN`/`RESOLVED` filter and pagination), investigation detail (`GET /api/admin/disputes/:id`), and transactional resolution (`POST /api/admin/disputes/:id/resolve`, outcome and rationale required).
- Tutor suspension (`POST /api/admin/tutors/:id/suspend`, reason required) and restoration (`POST /api/admin/tutors/:id/restore`, no body).
- Review hiding (`POST /api/admin/reviews/:id/hide`, reason required) and restoration (`POST /api/admin/reviews/:id/restore`, no body). Public review browse uses `GET /api/tutors/:id/reviews` and only returns visible reviews.

The current API has no admin list/detail endpoint for suspended tutor profiles or hidden reviews. The UI can browse the existing active tutor catalogue and its visible, in-scope reviews, but restoration requires a known record ID. The tutor catalogue and review-list operations retain the authenticated user's university/global scope; the client does not bypass that contract. There is no admin overview/statistics endpoint, so the portal overview contains navigation and workflow descriptions only, not fabricated counts.

On startup, restore a stored session by rotating its refresh token. Persist the returned access/refresh tokens in secure storage and place the returned user in the in-memory authenticated state; do not call `/api/users/me` again during that restore. Use authenticated `GET /api/users/me` only when explicitly reloading the current profile. The General Profile form updates only `fullName` through `PATCH /api/users/me`; email is shown read-only and cannot be changed. Changing a password sends the current and new passwords to `POST /api/users/me/password`; confirmation stays client-side. After a successful `204`, the API has revoked every `authSessions` record for the user and checks session activity on each protected request, so their existing access tokens are also invalid immediately. Flutter cancels pending API requests, clears in-memory and secure credentials, and the auth router redirects to `/auth`. On validation/network failure, the form stays on screen with its values intact. Registration requires a trimmed `fullName` (1–120 characters), email and password, and may submit an optional `universityId` selected from the complete paginated public `GET /api/universities` catalogue; university names are never free-text input. Missing `fullName` on legacy accounts is represented as `null`, not inferred from email. Public registration cannot set `ADMIN`.

The “Forgot password?” action is visible only as disabled “Coming soon” UI. Password recovery and its API contract are deferred until email delivery and a secure reset-token flow are available; see [`frontend-api-needs.md`](frontend-api-needs.md).

Map the backend error envelope `{ error: { code, message, status, details } }` into typed app failures. Handle `401` by refreshing once then signing out, `403` as forbidden, `404` as unavailable/out of scope, `409 SLOT_CONFLICT` as a slot-selection conflict, `422` as field/domain validation, and network/5xx as retryable where safe. Never display raw stack traces or assume a button being hidden grants permission.

## UX state and behavior

Every network-backed screen defines loading, content, empty, and failure states. Forms preserve values after recoverable errors, disable duplicate submissions while a request is pending, show field errors for validation and a clear retry action for transient failures. Render actions from the backend resource status and current actor. Update UI only after a successful response, except deliberate optimistic changes that can be rolled back.

Cache the main session list for a short, explicit TTL and invalidate it after successful session mutations. Do not persist private requests, disputes or notifications outside the active user's session. Notification filters are sent to the API and the paginated inbox loads additional pages from the server. Disable duplicate mutations while requests are in flight; status and ownership checks remain authoritative on the backend. Provide accessible labels, readable contrast, keyboard support and responsive layouts for common student phones.

## Core endpoint integration map

| App feature          | Implemented API endpoints used by this flow                                                                                                                       |
| -------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Auth/onboarding      | `POST /api/auth/register`, `/login`, `/refresh`, `/logout`; public `GET /api/universities`; authenticated `GET`/`PATCH /api/users/me`, `PUT`/`DELETE /api/users/me/avatar`, and `POST /api/users/me/password` |
| Tutor search/profile | `GET /api/subjects`, `GET /api/tutors`, `GET /api/tutors/:id`                                                                                                      |
| Tutor profile setup  | `/api/tutors/me/profile`, `/subjects`, `/availabilities`, `/exceptions`, `/publish`, `/unpublish`; `studyLevel` persists as `LICENCE`, `MASTER`, or `DOCTORAT` |
| Requests             | `/api/session-requests` list/create and participant actions for accept, reject, counter-propose, accept counter-proposal, and cancel                          |
| Sessions and disputes | `/api/sessions` list/detail/cancel/complete/open dispute; `GET /api/disputes/:id` participant detail                                                        |
| Reviews              | `/api/sessions/:id/reviews`, `GET /api/tutors/:id/reviews`                                                                                                      |
| Notifications         | `GET /api/notifications`, `PATCH /api/notifications/:id/read`; paginated and read-filtered inbox; Android FID registration/removal at `/api/push-installations` |

Implemented student endpoints are documented in [`api/openapi.yaml`](../api/openapi.yaml). The Flutter admin portal consumes only the documented dispute, tutor and review operations listed above. It does not expose a moderation queue for suspended tutors or hidden reviews because the API has no corresponding list/detail operations; restore actions therefore require a known record ID. The client never sends dispute reason or account details in notification links or notification DTOs.

Use generated or hand-maintained typed DTOs aligned with the API specification. On Android, request notification permission only after a user action from the Notifications screen, subscribe to FID changes, and register/unregister the installation through the authenticated API. Do not send a user ID in the registration request. Do not use the legacy `getToken`/`onTokenRefresh` APIs, initialize Firebase for Web, or make push delivery a prerequisite for loading the inbox.

## Testing and acceptance

- Unit test BLoCs/Cubits for event-to-state behavior, pagination and failures.
- Test repositories and API serialization with mocked HTTP responses, including each shared error code.
- Widget test loading/empty/error/content, form validation and status-dependent actions.
- Admin tests cover the supported request paths/payloads, forbidden-error mapping, dispute resolution refresh, moderation refresh, admin route guards, and queue retry/empty states.
- Android push tests cover FID registration/account reassignment/logout, foreground messages, authenticated tap routing, and cold-start taps queued during auth restoration. Real-device checks are still required for Android 13+ permission prompts, background system notifications, notification taps after process termination, and end-to-end FCM delivery.
- Integration test: sign in, search, view tutor, send request, accept/counter-propose, create session, complete, review; separately test tutor profile publication and dispute reporting.
- Never put production credentials, real student data or tokens in fixtures, logs or screenshots.

## Delivery ownership and handoff

Marieta owns Flutter authentication and discovery, then contributes to interaction flows. Francine owns tutor profile/availability and notifications after her API contribution and review. Dan owns backend and joins Flutter integration after core API delivery. Use the GitHub issues as the task source of truth and keep the Figma link and approved wireframes in the design document.

## Profile avatar flow

Manage Account uses the platform image picker for JPEG, PNG and WebP selection, shows a local preview, and uploads the selected bytes through the auth repository as multipart field `avatar`. The API limits files to 5 MiB, validates actual image data, strips metadata and normalizes to a 512×512 WebP. Upload progress and retryable provider/validation failures remain on the account screen. Removal requires confirmation and uses the authenticated `DELETE /api/users/me/avatar` route. Successful upload returns the updated safe current-user DTO; successful removal is followed by authenticated `GET /api/users/me` so the AuthCubit is refreshed. The client never sends Cloudinary credentials, a Cloudinary public ID, or an arbitrary avatar URL.

Tutor search cards and public tutor profiles render `avatarUrl` only when the authorized API response includes it. Missing URLs and network image failures fall back to the tutor's initials. The API applies its existing ACTIVE-profile and university-scope checks before including the avatar; learner and draft avatars are not exposed by public tutor routes.
