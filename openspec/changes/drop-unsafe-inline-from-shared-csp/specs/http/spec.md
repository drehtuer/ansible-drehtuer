## MODIFIED Requirements

### Requirement: Same-origin Content-Security-Policy
The shared CSP SHALL restrict every source to this origin (`default-src 'self'`, plus `data:` for images and fonts, `frame-ancestors`, `base-uri` and `form-action` all `'self'`) and SHALL NOT permit `'unsafe-inline'` for script or style. A vhost whose application needs inline script or style SHALL NOT include the shared file and SHALL send its own complete header set with its own CSP, since two CSP headers are both enforced.

#### Scenario: Third-party script
- **WHEN** a page served with the shared CSP loads a script from another origin
- **THEN** the browser blocks it

#### Scenario: Inline script on a static vhost
- **WHEN** a page on a vhost using the shared CSP contains an inline `<script>`
- **THEN** the browser refuses to run it

#### Scenario: RSpamd web UI
- **WHEN** a browser loads the RSpamd UI at `spam.<domain>`
- **THEN** the response carries exactly one CSP, which permits the UI's inline script and style, and the UI works
