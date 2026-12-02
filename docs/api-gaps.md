# API and Flutter status for issues #25 and #26

This note records the API contract and implementation status for Flutter issues #25 and #26. Verify exact paths and schemas in [`api/openapi.yaml`](../api/openapi.yaml), and mounted behavior in `api/src/app.ts` and the module routes/services.

## Existing contract and runtime

| Need | Contract | Request / response | Runtime and validation |
|---|---|---|---|
| Read or create owner profile | `GET` / `PUT /api/tutors/me/profile` | GET returns owner profile; PUT `{displayName,bio,universityId?}` and returns owner profile (`201` create, `200` update). | Both handlers are mounted. `displayName` is trimmed, 1–120 chars; `bio` is required, trimmed, max 5,000 chars, empty allowed for draft. No profile returns 404 on GET. `api/src/modules/tutors/tutor.schemas.ts:5-11`, `tutor.routes.ts:28-29`, `tutor.service.ts:47-102`, tests `api/test/tutors.test.ts:211-274`. |
| Select subjects | `PUT /api/tutors/me/subjects`; catalogue `GET /api/subjects` | `{subjectIds:[id,...]}` replaces the list; catalogue is paginated. | Mounted at `tutor.routes.ts:30` and `api/src/modules/subjects/subject.routes.ts:6-10`; validates active and in-scope IDs. Publish requires at least one. Tests `api/test/tutors.test.ts:322-419,737-831`. |
| Manage recurring availability | GET/POST `/api/tutors/me/availabilities`; PATCH/DELETE `/api/tutors/me/availabilities/{availabilityId}` | POST `{dayOfWeek,startTime,endTime,timeZone}`; PATCH partial form; list `{items:[...]}`. `dayOfWeek` 0 Sunday–6 Saturday; times `HH:mm`; IANA timezone. | All four routes mounted `tutor.routes.ts:31-34`; schemas `api/src/modules/tutors/tutor.schemas.ts:23-62`; tests `api/test/tutors.test.ts:420-487`. Overlap returns 409. |
| Manage dated exceptions | GET/POST `/api/tutors/me/exceptions`; PATCH/DELETE `/api/tutors/me/exceptions/{exceptionId}` | `BLOCK_DAY`: `{date,kind,timeZone}`; `BLOCK_TIME`: same plus `startTime,endTime`; list `{items:[...]}`. Dates are `YYYY-MM-DD`, today or future in the timezone. | Routes mounted `tutor.routes.ts:35-38`; schemas `api/src/modules/availability/availability.schemas.ts:3-75`; service validates merged PATCH values `api/src/modules/availability/availability.service.ts:34-75`; tests `api/test/tutors.test.ts:1078-1256`. Exceptions only block recurring time. |
| Publish / hide | POST `/api/tutors/me/publish` and `/api/tutors/me/unpublish`, no body | Return the updated owner profile. Publish requires non-empty bio, an active in-scope subject and recurring availability. | Mounted `tutor.routes.ts:39-40`; service enforces DRAFT→ACTIVE and ACTIVE→DRAFT, 409 for invalid transition and 422 for missing requirements (`api/src/modules/tutors/tutor.service.ts:200-250`). Tests `api/test/tutors.test.ts:488-568`. Status values are `DRAFT`, `ACTIVE`, `SUSPENDED` (`api/src/modules/tutors/models/tutor-profile.ts:3,33-35`). SUSPENDED is read-only for the owner. |

## Missing or incomplete for the designs

| Gap | Smallest proposal for Dan | State |
|---|---|---|
| Study level used by tutor setup. | `TutorProfile.studyLevel` is optional/null for legacy profiles and accepts `LICENCE`, `MASTER`, or `DOCTORAT` in profile writes and responses. Flutter sends it when saving the profile; it is descriptive only and is not a publication requirement or credential verification. | **IMPLEMENTED** |
| Recurring availability has no `validFrom`/`validUntil`. | Issue #26 covers recurring weekly availability and date-specific exceptions, but does not require date-bounded recurring windows. The API continues to accept weekday, local start/end and time zone. | **OUT OF SCOPE FOR #26** |
| Availability exceptions have no user-entered reason field. | Issue #26 requires date/time exceptions; a reason field is not in the issue acceptance criteria. The API represents `BLOCK_DAY` and `BLOCK_TIME`. | **OUT OF SCOPE FOR #26** |
| Owners cannot inspect administrative suspension rationale or request reinstatement. | The owner profile exposes `SUSPENDED` and disables editing/publication. Admin moderation and appeal workflow is outside issue #26; tutor moderation routes remain planned. | **OUT OF SCOPE** |

The implemented profile editor supports bio, saved study level, subjects, weekly availability, dated exceptions, publication preview/confirmation, and DRAFT/ACTIVE/SUSPENDED states. The study-level enum is documented in `api/openapi.yaml` and `docs/backend-architecture.md`.

## Issue #25 status: session interactions

The request, session, review, dispute, participant dispute-detail and notification endpoints are implemented in the API and consumed by the Flutter app. See [`api/openapi.yaml`](../api/openapi.yaml) for request/response DTOs and [`frontend-architecture.md`](frontend-architecture.md) for the client integration map. The ADMIN dispute queue/detail/resolve API is implemented; a Flutter admin dashboard and tutor moderation endpoints are not part of these issues.

The frontend presents status-dependent request and session actions, gates reviews to the assigned learner for eligible HELD sessions, supports learner dispute reporting, and displays paginated notifications with recipient read-state controls. Notification and dispute DTOs expose only minimal references needed by participants; administrative dispute data remains confined to ADMIN endpoints.
