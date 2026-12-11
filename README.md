# HTX Inspect

The current app routes large scratches and dents to the backend's selected CarDD configuration. Use the backend `improve-large-damage-detection` branch. For local Xcode runs set `HTX_BACKEND_BASE_URL` in the scheme, or update `HTXBackendBaseURL` for a device build. A simulator can use the default localhost URL when the backend runs on the same Mac. Physical devices need their backend's reachable address. Follow the backend setup for the Annotation History TLS certificate.

The registration function uses the `BREVO_SMTP_KEY` Secret Manager secret and three Firebase runtime parameters: `BREVO_SMTP_LOGIN`, `BREVO_SENDER`, and `REGISTRATION_REQUEST_RECIPIENT`. Set all three parameters for the target project before deployment. Keep SMTP and backend credentials in their approved secret stores.

Account-management requests use the Firebase API key from the app configuration. For local testing with a separate Identity Toolkit key, set `HTX_IDENTITY_TOOLKIT_API_KEY` in the Xcode scheme.

The backend README records the image-level and box F1 for the large-damage CarDD benchmark and describes the local inspection data.
