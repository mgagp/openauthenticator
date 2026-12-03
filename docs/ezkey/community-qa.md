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

## Coming API change

EzKey is changing the Authentication API so that the code shown on the sign-in screen selects the attempt (mgagp/ezkey#1646). Phase mgagp/ezkey#1651 is additive. After mgagp/ezkey#1652 is deployed, clients that do not send the code fail, this app included: update `ezkey_dart` and the approval screens in that window.
