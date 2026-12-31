# ADR-0008: The sign-in code is typed in a dialog, before the check

- **Status:** Accepted (2026-12-31, chosen by the maintainer)
- **Issue:** #197. Refines ADR-0006: its rules stay, but a check now needs a code.

## Context

Since EzKey v0.3.1, the code shown on the sign-in screen selects the request (EzKey ADR-0021). The person types it on the device before the check: the device signs it with the call, and the server returns the one live request that holds it, or nothing. The same code is then sent with the approval. A check without a code is refused.

ADR-0006 put a "Check" button on each home row so that a login stayed one tap. That is no longer possible: every check needs 2 to 6 digits. What remains to decide is where they are typed, so that the passage stays short and the person still knows which service they are answering.

Three facts weigh on the choice:

- **"Nothing" is now a common answer.** The server gives the same one for a wrong code, an expired or already read request, and no request. A typo must be cheap to fix.
- **A claim is still one-shot.** A check that is under way must not be abandoned halfway, or its request is lost.
- **The keyboard takes half of a phone screen,** and the home zone is short and shares its height with the TOTP list.

## Decision

1. **"Check" opens a dialog that asks for the code,** from the home row and from the enrollment page alike. One tap, the code, then Approve.
2. **The dialog names the service** as its row does: purpose, account or role, and the server when there are several installations (ADR-0007).
3. **It accepts 2 to 6 digits without a leading zero,** on a numeric keyboard, and sends on the button or the Enter key. It never sends by itself, since the length is not known in advance.
4. **It runs the check and stays open when nothing matches,** with the text kept and one neutral sentence that claims no cause. It closes only for a request found, which opens the approval page, or when the person cancels. It cannot be dismissed while a check runs.
5. **The approval page shows the code that was typed,** to compare with the sign-in screen, and asks for nothing more. The context title and message are gone from the protocol.
6. **The code is never stored, logged or offered again.**

## Alternatives

- **Type in the home row.** One screen fewer. Rejected: a field per row, or a row that grows, in a zone that is short, scrolls, and disappears behind the keyboard on a phone. It also changes the layout of the TOTP list next to it.
- **Type on the enrollment page only,** as the reference app does. Rejected as the only path, for the reason given in ADR-0006: one more screen on every login. The page keeps its check, with the same dialog.
- **A full page for the code.** Rejected: it does what the dialog does, with a navigation step, and hides the row the person chose.
- **Upstream's `TextInputDialog`, then a toast when nothing matches.** Less code. Rejected: the dialog closes before the answer, so each typo means tapping "Check" and typing the code again.

## Consequences

- **A login costs one more step than in ADR-0006.** It comes from the protocol, and it buys something: while the person's request is live, nobody can put another one in its place.
- **ADR-0006 stays in force:** one enrollment per check, on user action only, no scan, and a tap that reads details never claims.
- **No upstream file changes.** The dialog is a new file under `lib/ezkey/widgets/`.
- **QR sign-in is not decided here and not blocked.** The dialog can later offer "scan instead", as the reference app does, and lead to the same approval page.

## References

- EzKey ADR-0021 (`product-docs/global/architecture-decisions.md`), client behaviour contract §1, `ezkey_dart/README.md` § 4.4, `ezkey_mobile/app/screens/EnrollmentDetail/EnrollmentDetailScreen.tsx`.
- ADR-0003 (home screen), ADR-0006 (a check per enrollment), ADR-0007 (identity).
