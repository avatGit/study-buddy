# API gaps for the Flutter tutor profile

This issue-specific note records only gaps affecting Flutter issue #26. The routes below were checked against both `api/openapi.yaml` and the mounted handlers/services. OpenAPI documents `GET/PUT /api/tutors/me/profile`, `PUT /api/tutors/me/subjects`, weekly availability CRUD, exception CRUD, `POST /api/tutors/me/publish` and `POST /api/tutors/me/unpublish` (`api/openapi.yaml:384-818`). Runtime mounts `/api/tutors` and `/api/subjects` (`api/src/app.ts:35-36`) and registers the owner routes (`api/src/modules/tutors/tutor.routes.ts:24-42`).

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
| “Study level” shown during tutor setup is absent from `TutorProfile`, OpenAPI profile schema and profile write schema. | Confirm whether to add an enum/string field, allowed values and response/write behavior. Until decided, the API client must not send it or claim it was saved. | **ABSENT** |
| Recurring availability designs show `validFrom`/`validUntil`; API accepts only weekday, local start/end and timezone. | Confirm whether recurring windows are indefinite in V1. If not, add optional dates with clear inclusive/exclusive semantics and update validation/docs. | **ABSENT** |
| Exception design shows a user-entered reason; API has no `reason` property in schemas or model. | Confirm if reason is required/optional and add it to request/response/model if approved. | **ABSENT** |
| Owner has no route to view/manage administrative suspension details or request reinstatement. Existing profile GET returns status, but no admin action routes are defined in this issue’s contract. | Keep the suspended state informational and owner actions disabled; decide administrative workflow separately. | **EXISTS but incomplete** |

No fields or routes above the “Missing” table are sent by the Flutter API implementation. These proposals require Dan/team confirmation before being treated as API behavior.

## V2 decision: requests, sessions, reviews, disputes, notifications and administration

The team deferred Flutter issue #25 to **V2** because its API routes are not present in `api/openapi.yaml` or the runtime mounted by `api/src/app.ts`. No request, session, review, dispute, in-app notification or administration workflow is implemented in the V1 Flutter app. The app uses a shared “Bientôt disponible” screen or disabled buttons only; it defines no repositories, Cubits or mock data for these journeys. Method, request/response bodies and business errors are intentionally unspecified until the V2 API contract exists.

| Area | State in OpenAPI | State in API runtime | V1 frontend |
|---|---|---|---|
| Requests and counter-proposals | ABSENT | ABSENT | V2 |
| Sessions, cancellation and outcomes | ABSENT | ABSENT | V2 |
| Reviews and review listing | ABSENT | ABSENT | V2 |
| Disputes and administrative resolution | ABSENT | ABSENT | V2 |
| In-app notification inbox and read state | ABSENT | ABSENT | V2 |
| Administration screens/actions | ABSENT | ABSENT | V2 |
