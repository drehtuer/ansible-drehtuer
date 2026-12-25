## ADDED Requirements

### Requirement: Webhooks reach only listed addresses
The `forgejo` role SHALL write `forgejo.webhook.allowed_hosts` to `[webhook] ALLOWED_HOST_LIST` when it is set, and SHALL leave Forgejo's own default otherwise, which refuses private addresses. The production list SHALL name only the address the agent worker's webhook daemon listens on, so public addresses are refused as well, and never all of loopback, because anyone who may create a webhook could otherwise reach every loopback service through Forgejo and read its answers.

#### Scenario: Agent worker
- **WHEN** a webhook to `http://127.0.0.9:9000/<path>` is triggered
- **THEN** Forgejo delivers it

#### Scenario: Public address
- **WHEN** a webhook to a public host is triggered on production
- **THEN** Forgejo refuses to deliver it

#### Scenario: Another loopback service
- **WHEN** a webhook to a port on `127.0.0.1` is triggered
- **THEN** Forgejo refuses to deliver it
