# ClassPulse — REST API Specification (`/api/v1`)

> Currently implemented: `GET /api/v1/health`. All other routes are planned for Phases 2–9 and will be served with full OpenAPI schemas at `/docs` (development only).

## Conventions

- **Base path:** `/api/v1`
- **Auth header:** `Authorization: Bearer <supabase_access_token>` (required on all routes except `/health`)
- **Content type:** `application/json` (except Excel `.xlsx` binary downloads and CSV/XLSX import uploads)
- **Error shape:**
  ```json
  {
    "error": {
      "code": "validation_error",
      "message": "Human-readable error summary",
      "request_id": "uuid"
    }
  }
  ```
- **Pagination:** `?page=1&page_size=50` (max `200`) returning `{ items, page, page_size, total }`.

## Endpoints

| Group | Method & Path | Access | Status |
| --- | --- | --- | --- |
| System | `GET /api/v1/health` | Public | **Implemented** |
| Auth | `GET /api/v1/auth/me` | Authenticated | **Implemented (P2)** |
| | `GET /api/v1/classes/{class_id}/membership` | Class Member | **Implemented (P2)** |
| Classes | `GET /api/v1/classes` | Authenticated | Planned (P3) |
| | `POST /api/v1/classes` | Authenticated (becomes Primary CR) | Planned (P3) |
| | `GET /api/v1/classes/{class_id}` | Class Member | Planned (P3) |
| | `PATCH /api/v1/classes/{class_id}` | Primary CR | Planned (P3) |
| Students | `GET /api/v1/classes/{class_id}/students` | CR / Assistant CR | Planned (P3) |
| | `POST /api/v1/classes/{class_id}/students` | CR (with permission) | Planned (P3) |
| | `PATCH /api/v1/students/{student_id}` | CR (with permission) | Planned (P3) |
| | `POST /api/v1/classes/{class_id}/students/import` | CR (with permission) | Planned (P3) |
| Subjects | `GET /api/v1/classes/{class_id}/subjects` | Class Member | Planned (P3) |
| | `POST /api/v1/classes/{class_id}/subjects` | Primary CR | Planned (P3) |
| | `PATCH /api/v1/subjects/{subject_id}` | Primary CR | Planned (P3) |
| Batches | `GET /api/v1/classes/{class_id}/batches` | Class Member | Planned (P3) |
| | `POST /api/v1/classes/{class_id}/batches` | Primary CR | Planned (P3) |
| | `POST /api/v1/batches/{batch_id}/members` | CR (with permission) | Planned (P3) |
| Sessions | `GET /api/v1/classes/{class_id}/sessions` | Class Member (students see finalized/open-smart only) | Planned (P4) |
| | `POST /api/v1/classes/{class_id}/sessions` | CR / Assistant CR | Planned (P4) |
| | `GET /api/v1/sessions/{session_id}` | Class Member (scoped) | Planned (P4) |
| | `PATCH /api/v1/sessions/{session_id}` | CR / Assistant CR | Planned (P4) |
| | `POST /api/v1/sessions/{session_id}/submit` | CR / Assistant CR | Planned (P4) |
| | `POST /api/v1/sessions/{session_id}/lock` | Primary CR | Planned (P4) |
| | `POST /api/v1/sessions/{session_id}/reopen` | Primary CR | Planned (P4) |
| Attendance | `GET /api/v1/sessions/{session_id}/attendance` | CR / Assistant CR | Planned (P4) |
| | `PUT /api/v1/sessions/{session_id}/attendance` | CR / Assistant CR | Planned (P4) |
| Student Self | `GET /api/v1/me/attendance` | Student (own records only) | Planned (P5) |
| | `GET /api/v1/me/attendance/summary` | Student (own records only) | Planned (P5) |
| | `GET /api/v1/me/attendance/calendar` | Student (own records only) | Planned (P5) |
| Reports | `GET /api/v1/classes/{class_id}/reports/summary` | CR / Assistant CR | Planned (P6) |
| | `GET /api/v1/classes/{class_id}/reports/export` | CR / Assistant CR (`can_export_reports`) | Planned (P6) |
| | `GET /api/v1/students/{student_id}/reports/export` | CR (with export) or owning Student | Planned (P6) |
| Corrections | `POST /api/v1/corrections` | Student (own session only) | Planned (P5) |
| | `GET /api/v1/corrections` | Student (own) / CR (class) | Planned (P5) |
| | `PATCH /api/v1/corrections/{request_id}` | CR (approve/reject) or Student (cancel own) | Planned (P5) |
| Classrooms | `GET /api/v1/classes/{class_id}/classrooms` | Class Member | Planned (P8) |
| | `POST /api/v1/classes/{class_id}/classrooms` | Primary CR | Planned (P8) |
| Smart | `GET /api/v1/smart-attendance/sessions/{session_id}` | Eligible Student | Planned (P8–9) |
| | `POST /api/v1/smart-attendance/sessions/{session_id}/verify` | Eligible Student | Planned (P8–9) |
