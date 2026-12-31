# GoldCraft API List

Base URL: `https://api.iqonixlabs.io/api/v1`

Protected endpoints require `Authorization: Bearer <accessToken>`. This is the complete list of routes currently mounted by the backend.

## Authentication

- `POST /auth/login`
- `POST /auth/refresh`
- `GET /auth/me`
- `POST /auth/logout`
- `POST /auth/seed` — development/demo only; replaces demo users

## Users

- `GET /users`
- `POST /users`
- `PATCH /users/:userId/password`
- `DELETE /users/:userId`

## Karagars

- `GET /karagars`
- `GET /karagars/:karagarId`
- `POST /karagars`
- `PATCH /karagars/:karagarId`
- `DELETE /karagars/:karagarId`

## Jobs

- `GET /jobs`
- `GET /jobs/my-jobs`
- `GET /jobs/:jobId`
- `POST /jobs`
- `POST /jobs/:jobId/verify-ocr`
- `POST /jobs/:jobId/status`
- `PATCH /jobs/:jobId`

## Material Issuance

- `GET /material-issuance`
- `GET /material-issuance/my`
- `POST /material-issuance`
- `POST /material-issuance/:issuanceId/verify-ocr`
- `DELETE /material-issuance/:issuanceId` — requires a non-empty `reason` in the JSON body

## Material Receipts

- `GET /material-receipts`
- `GET /material-receipts/my`
- `POST /material-receipts`
- `POST /material-receipts/:receiptId/verify-ocr`

## Advances

- `GET /advances`
- `GET /advances/my`
- `GET /advances/karagar/:karagarId/balance`
- `GET /advances/:advanceId`
- `POST /advances`
- `POST /advances/:advanceId/repay`

## Payroll

- `POST /payroll/generate`
- `POST /payroll`
- `GET /payroll`
- `GET /payroll/my`
- `GET /payroll/:payrollId`
- `POST /payroll/:payrollId/approve`
- `POST /payroll/:payrollId/payment`
- `PATCH /payroll/:payrollId`
- `DELETE /payroll/:payrollId`

## Treasury

- `GET /treasury/summary`
- `PATCH /treasury/reserve`
- `POST /treasury/adjustment`
- `GET /treasury/transactions`

## Dashboard and Reports

- `GET /dashboard/summary`
- `GET /reports/dashboard`
- `GET /reports/melting-groups`

## OCR and Health

- `POST /ocr/read-scale`
- `GET /ocr/health`
- `POST /health/readings`
- `GET /health/latest`
- `GET /health`

## Uploaded Files

- `GET /uploads/:folder/:filename`
- `GET /api/v1/uploads/:folder/:filename`
