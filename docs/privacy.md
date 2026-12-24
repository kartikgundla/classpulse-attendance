# ClassPulse — Privacy & Responsible Smart Attendance Policy

## 1. Data Minimization

- ClassPulse collects only what is required to track institutional attendance: name, roll number, optional institutional email/enrollment number, class/batch membership, and session attendance outcomes.
- No real student records or biometric artifacts may ever be committed to GitHub.
- Offline IndexedDB storage (Phase 10) stores only unsent attendance drafts—never authentication tokens, passwords, or biometric data.

## 2. Location Verification Limitations & Safeguards (Phase 8)

- **Approximate evidence only:** Ordinary browser GPS cannot reliably distinguish an indoor classroom from an adjacent room or corridor. It must never be presented as foolproof room-level proof.
- **No background tracking:** Location is requested only when a student explicitly taps to check into an active smart-attendance session.
- **No raw coordinate retention:** After evaluating proximity against the classroom's configured coordinates and tolerance radius, ClassPulse stores only the coarse verification outcome (`passed` / `failed` / `needs_review`) and reason code in `verification_events`.
- **Manual fallback:** Students whose GPS check fails, is unavailable, or who decline permission always have an authorized manual review path.
- **Future infrastructure:** Higher-confidence indoor verification requires institution-owned Wi-Fi or Bluetooth beacon infrastructure; ordinary browsers cannot freely scan arbitrary nearby Wi-Fi BSSIDs or beacons without platform support.

## 3. Consent-Based Face Verification Policy (Phase 9)

- **Disabled by default** behind the `face_verification_enabled` class policy flag.
- **1:1 verification only:** Authenticated students opt in to verify against their own reference—never classroom-wide identification or scraping of public photos.
- **Explicit informed consent:** Clear notice of purpose, retention, deletion rights, and non-biometric alternative.
- **No raw face photos retained** by default; no biometric data in logs, URLs, analytics, browser storage, or GitHub.
- **No liveness guarantees assumed:** Basic face detection (e.g., MediaPipe) does **not** guarantee anti-spoofing or liveness.
- **Institutional approval prerequisite:** Production biometric deployment requires written institutional authorization, legal/privacy review (including applicable Indian data protection obligations such as the DPDP Act), bias/accuracy testing, accessibility accommodations, and secure isolated storage.
- **Development default:** Until approved, only the consent UI, database state, feature flag, and a clearly labeled **disabled/mock** provider interface are shipped.
