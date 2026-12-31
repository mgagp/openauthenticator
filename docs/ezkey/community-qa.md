# QA against the EzKey community instance

Since 2026-12-03, this fork's checks favor the EzKey community instance (`ezkey.online`) over a local stack: it is durable, it runs a version that was tested before being deployed, and it leaves the local stack to EzKey's own sessions. It is alpha, without SLA, and may be recreated without notice: only test data goes there.

## What is there

| Item | Value |
|---|---|
| Admin UI | `https://admin-ui.ezkey.online` |
| Auth API | `https://auth-api.ezkey.online` (version: `/api/v1/public/instance-info`) |
| Tenant | `QA-open-authenticator` |
| Tenant administrator | `qa-claude`, its device being the dedicated Demo Device below |

No secret is in this repo. The access notes stay on the lab Mac, in `~/.config/openauthenticator-lab/`.

## Dedicated Demo Device

EzKey's Demo Device (a simulated phone) holds the administrator's enrollment, so sign-ins do not depend on a person's phone or on the app under test.

```sh
scripts/qa_demo_device/run.sh          # build and start: http://localhost:3590/phone/ezkey
scripts/qa_demo_device/run.sh logs
scripts/qa_demo_device/run.sh down     # the enrollments stay
```

- **Apart from EzKey's own labs:** its own Compose project (`oa-qa-demo-device`) and port 3590. EzKey uses 3080 (standalone Demo Device), 8083 (stack) and 3090 (Admin UI).
- **Loopback only:** it stores device private keys in clear.
- **Storage:** `~/.config/openauthenticator-lab/demo-device-data`, on the host. Losing it loses the administrator's access: keep a copy.
- **Version:** built from the commit the instance runs (`EZKEY_REF`). After a deployment there, rebuild with the new commit.

## Signing in as `qa-claude`

In a browser profile of its own (never the maintainer's session): type the username, **check "Require challenge code"**, then approve on the dedicated Demo Device with the code shown.

With the box unchecked, when the enrollment requires a code, the sign-in fails at once with "Invalid username" (seen 2026-12-03 on `28a1adb`): the attempt carries a code (`AuthAttemptService` adds the enrollment's requirement), but the login answer does not return it. mgagp/ezkey#1648 makes the code mandatory on every admin sign-in and should close this.

## Enrolling the app under test

1. In the tenant, the integration `OA Android` (`oa-android`). Create an enrollment, and **set its user identifier** (here `oa-emulator`): without it, an integration that looks the user up by name cannot reach the enrollment.
2. The maintainer copies the enrollment code from the enrollment page, pastes it into the app (home +, paste), then gives the server `https://auth-api.ezkey.online` and the 6-digit binding code. The agent may do it alone within limits decided by the maintainer (2026-12-31): invitations of the `QA-open-authenticator` tenant only, in the app on an emulator only, never printing the invitation. Anywhere else, the maintainer pastes.
3. Requests come from "Test authentication" on the enrollment page.

Traps: a pending request is read only once, and reading it can take more than 10 s; after several refusals or wrong codes the server suspends new requests for a few minutes; sign out of the Admin UI at the end, or the session stays.

## Rounds

**2026-12-03, Android emulator (`Medium_Phone_API_37.0`), debug build, app code of `main` after #175, instance at `28a1adb`.**

| Check | Result |
|---|---|
| Enroll by pasting the invitation | pass: enrollment verified and active |
| Approve | pass |
| Deny | pass |
| Approve with the challenge code asked for that request | pass; Approve stays disabled until a code is typed |
| Wrong challenge code | pass: refused, the app says so. The Admin UI blames the device binding instead (EzKey finding) |
| Leave the request screen (Back) | pass: sent as a refusal |
| "Confirm before approvals" on, emulator without screen lock, no app unlock method | finding (#177): approved with no prompt (attempt 324). The code lets it through when there is nothing to confirm with (`confirmWithDevice`), though a master password exists and the setting says it is asked |
| Same, with a screen lock (PIN): Approve | pass: the PIN is asked, then accepted (attempt 326) |
| Same, PIN prompt cancelled | pass: back on the request, nothing sent, the attempt expired (327). The page keeps offering Approve after expiry; tapping it says the request has expired |

## Coming API change

EzKey is changing the Authentication API so that the code shown on the sign-in screen selects the attempt (mgagp/ezkey#1646). Phase mgagp/ezkey#1651 is additive. After mgagp/ezkey#1652 is deployed, clients that do not send the code fail, this app included: update `ezkey_dart` and the approval screens in that window.
