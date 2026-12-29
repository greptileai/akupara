# Single sign-on (SSO)

Greptile uses Polis, Greptile's fork of BoxyHQ Jackson, for SAML SSO and optional [directory sync and group mapping](#directory-sync-and-group-mapping). The service names (`jackson` in Helm and `saml-jackson` in Compose) and the existing `JACKSON_*` and `AUTH_BOXYHQ_*` settings stay the same. Set up HTTPS for the admin console as described in [Networking](./networking.md) before continuing.

An organization admin with a verified email address can generate a Jackson setup link in Greptile. The legacy authentication service does not provide an email-verification flow, so the manual bootstrap path below is also supported.

## Docker Compose

### 1. Environment variables

In `deploy/docker-compose/.env`:

```bash
# Required to start Jackson and use SAML
AUTH_SAML_ONLY="true"
AUTH_BOXYHQ_SAML_ID=""       # optional, e.g. my_company_name
AUTH_BOXYHQ_SAML_SECRET=""   # openssl rand -base64 32
AUTH_BOXYHQ_API_KEY=""       # openssl rand -base64 32
AUTH_BOXYHQ_URL="https://sso.example.com"

JACKSON_DB_ENCRYPTION_KEY=<openssl rand -base64 32>
JACKSON_HOST_URL="sso.example.com"
JACKSON_ADMIN_CREDENTIALS="admin@example.com:password"
JACKSON_PUBLIC_KEY=""   # https://boxyhq.com/docs/jackson/deploy/env-variables#public_key
JACKSON_PRIVATE_KEY=""  # https://boxyhq.com/docs/jackson/deploy/env-variables#private_key
JACKSON_IDP_ENABLED=true
```

If you do not use SSO, keep the default `AUTH_BOXYHQ_URL=http://saml-jackson:5225`. It cannot be blank. For SSO, replace the example hostname and keep `AUTH_SAML_ONLY=true` on its own line without a trailing comment so `./bin/start-greptile.sh` starts the `saml` profile.

### 2. Choose a setup path

#### Preferred: use the application settings page

After the services are running, an organization admin can open **Settings → Organization → SSO** and select **Set up SSO**. The application validates the admin and domain, creates the SAML connection, and opens the Jackson setup link.

If the page says **Email verification required**, use the controlled workaround below or follow the manual database bootstrap path. Do not create a second connection for the same tenant or domain.

#### Controlled self-hosted email-verification workaround

The SSO settings page requires `User.email_confirmed=true`. On the default self-hosted legacy auth path, a password signup can leave this field false because email verification is not configured. An operator may mark the known bootstrap administrator as verified directly in Postgres:

```sql
BEGIN;

SELECT id, email, email_confirmed
FROM "User"
WHERE email = 'admin@example.com';

UPDATE "User"
SET email_confirmed = true
WHERE id = <bootstrap_admin_user_id>
  AND email = 'admin@example.com'
  AND email_confirmed = false;

COMMIT;
```

Replace the email and user ID after checking the `SELECT` result. This is a narrowly scoped operator bootstrap action: it only unlocks the SSO settings page for that administrator. It does not configure SSO, verify a customer domain, or mark other users as verified. Take the normal database backup/change-control precautions before running it.

#### Manual database bootstrap

Log in to the Postgres database.

1. Locate the `Tenant` that should use SSO and note its numeric `id`:

   ```sql
   SELECT id, external_id, name, slug
   FROM "Tenant"
   WHERE slug = 'your-tenant-slug';
   ```

2. Check whether a SAML connection already exists for the tenant or domain:

   ```sql
   SELECT id, tenant_id, saml_tenant_id
   FROM "SamlConnection"
   WHERE tenant_id = <tenant_id>
      OR saml_tenant_id = 'example.com';
   ```

   Stop if the query returns a connection. A tenant can have one SAML connection, and a Jackson tenant/domain must not be assigned to two tenants.

3. If no connection exists, create one using the current column meanings:

   ```sql
   INSERT INTO "SamlConnection" (tenant_id, saml_tenant_id)
   VALUES (<tenant_id>, 'example.com');
   ```

   Here, `tenant_id` is the Greptile `Tenant.id`; `saml_tenant_id` is the Jackson tenant key and should normally be the users' email domain. An `InternalApiKey` is not required for the current SSO connection.

### 3. Jackson setup link

1. Open the Jackson admin console on the HTTPS hostname and sign in with `JACKSON_ADMIN_CREDENTIALS`.
2. Go to **Enterprise SSO → Connections**.
3. Click **New Setup Link**.
   - **Tenant:** the same value as `saml_tenant_id` above, for example `example.com`
   - **Product:** `greptile`
   - **Allowed redirect URLs:** your web URL, for example `https://app.example.com`
   - **Default redirect URL:** `<web_service>/login/saml` for the default self-hosted legacy auth path, for example `https://app.example.com/login/saml`

4. Send the generated setup link to the person who will configure the identity provider.

After they complete setup, the first successful SAML login enables domain auto-join by default unless an administrator has selected invite-only. Users are added when they sign in with a verified matching domain email. Use invitations while setup is incomplete or auto-join is disabled. Older self-hosted image versions may not include the auto-join behavior.

## Kubernetes

Enable Jackson and SAML in values:

```yaml
saml:
  enabled: true
  hostUrl: "sso.example.com"
  externalUrl: "https://sso.example.com"
components:
  jackson:
    enabled: true
```

Provide Jackson secrets (`JACKSON_*`, BoxyHQ keys) through `secrets.native` or your external secret store. Then follow the same `Tenant`, `SamlConnection`, and Jackson setup-link steps as Docker Compose. If the SSO settings page is blocked by email verification, use the controlled workaround or manual bootstrap path above.

Confirm `network.appUrl` is the HTTPS URL you add to Jackson's allowed redirect list.

## Directory Sync and Group Mapping

Choose how people get team access in **Settings → Organization → Enterprise SSO**. Both options work with legacy auth and auth v2. [Migrating to auth v2](../operations/upgrade.md#migrating-to-auth-v2) does not turn on directory sync.

- **Give everyone the same teams on auto-join.** Follow **member invite link** to the organization's **People** page. Select **Invite people → Member link**, choose teams, and click **Copy link** to save. Changing the selection replaces the old link. With auto-join enabled, eligible users receive those teams when they sign in, without opening the link. You can stop here.
- **Assign teams by identity provider group.** Connect a directory to provision and deprovision organization members. Map its groups to Greptile teams and roles. Review auto-join and invite-link grants first. A user can retain access through a separate grant after leaving a mapped group.

### Prepare the deployment

1. Complete SAML setup and verify sign-in for the organization.
2. Use the bundled `greptileai/polis` image. The pinned release supports `linux/amd64`. The upstream `boxyhq/jackson:26.2.0` image can silently drop group membership updates. When upgrading, remove old image overrides, preserve the database and secrets, and verify Docker Hub access or mirror the pinned image in your registry. In Helm, use `global.imagePullSecrets` for registry credentials and `components.jackson.image.repository` for a mirror.
3. Check that your identity provider, `web`, and `jobs` can reach the Polis HTTPS URL (`saml.externalUrl` in Helm or `AUTH_BOXYHQ_URL` in Compose). If you set an [internal URL](#put-polis-behind-a-login-proxy), `web` and `jobs` need to reach that one instead. Restrict access to the admin console.
4. Set a nonempty `AUTH_BOXYHQ_API_KEY` for `web` and `jobs`. Both deployment methods pass it to Polis as `JACKSON_API_KEYS`. Verify that Polis can POST to `/api/scim/events` on your Greptile web origin (`network.appUrl` or `APP_URL`).

### Enable provisioning

Both settings default to `"false"`. Set them together for `web`, which handles configuration and incoming events, and `jobs`, which reconciles memberships hourly. For organization membership alone, leave `DIRECTORY_GROUP_MAPPING_ENABLED` off. Keep the shared `BILLING` setting at `"false"` so both services use the self-hosted entitlement rules.

**Kubernetes** — merge these values into `values.user.yaml` and run your usual Helm upgrade.

```yaml
env:
  shared:
    DIRECTORY_SYNC_ENABLED: "true"
    DIRECTORY_GROUP_MAPPING_ENABLED: "true"
```

**Docker Compose** — set these values in `deploy/docker-compose/.env` and run `./bin/start-greptile.sh` from that directory to recreate the services.

```dotenv
DIRECTORY_SYNC_ENABLED='true'
DIRECTORY_GROUP_MAPPING_ENABLED='true'
```

### Connect your provider

As an organization admin, open **Settings → Organization → Enterprise SSO → Directory sync**. Each organization can connect one directory.

**SCIM 2.0** — choose **Okta**, **Microsoft Entra ID**, or **Other (SCIM 2.0)** and click **Connect directory**. Copy the **SCIM base URL** exactly, including any query string, and store the **Bearer token** securely. It is shown only once. Enter both in your identity provider's provisioning settings. Assign a test user and push a group with its membership if you plan to map teams.

**Google Workspace** uses polling instead of a SCIM token.

1. Enable the Admin SDK API for your OAuth client and register `https://<broker-host>/api/scim/oauth/callback` as its redirect URI.
2. Supply `DSYNC_GOOGLE_CLIENT_ID` and `DSYNC_GOOGLE_CLIENT_SECRET` to Polis through a secret store. In Helm, reference a dedicated Secret in `components.jackson.envFromSecret`. Set `DSYNC_GOOGLE_CRON_INTERVAL=300` on Polis for five-minute polling.
3. Set `DIRECTORY_SYNC_GOOGLE_ENABLED=true` on `web` and restart both services. Select **Google Workspace**, scope **Groups to sync** to the intended group email addresses, then connect and authorize as a Workspace super administrator. **Leaving the scope empty syncs the entire Workspace.**

### Map groups and verify access

1. Wait for **Last synced**. Under **Group mappings**, click **Add**, select the destination team, directory group, and role, then click **Add**. The button appears after the directory supplies a group.
2. Sign in with a non-admin test account in the group. Confirm organization membership and the expected role in the team's **People** page. Remove the user from the group and verify that the directory-granted team access disappears. Deactivate the test user in the provider and verify that directory-managed organization access is removed.
3. If changes are missing, confirm the provider has pushed them or wait for the next Google poll. **Sync now** reconciles what Polis has received. Check **Last sync failed** and the `web` and `jobs` logs for errors. To change the hourly reconciliation schedule, set `SCIM_RECONCILE_CRON` on `jobs` (default `23 * * * *`).

**Disconnect** stops future synchronization and leaves existing access in place. Reconnecting a SCIM directory issues a new URL and token. Update both in the identity provider.

## Put Polis Behind a Login Proxy

A proxy that requires a login on the public Polis host, such as Google IAP, also blocks the calls Greptile's own servers make to Polis. Give Greptile a second address that skips the proxy:

| | Docker Compose | Kubernetes |
| --- | --- | --- |
| Public URL, for browsers | `AUTH_BOXYHQ_URL="https://sso.example.com"` | `saml.externalUrl: "https://sso.example.com"` |
| Internal URL, for Greptile's servers | `AUTH_BOXYHQ_INTERNAL_URL="http://saml-jackson:5225"` | `saml.internalUrl: "http://greptile-jackson:5225"` |

The Kubernetes host is the name of the Polis Service, which depends on your Helm release name. Find yours with `kubectl get service -l app.kubernetes.io/component=jackson`. Leave the internal URL empty to use the public URL for both.

Before you turn on the proxy, upgrade to a release whose notes list `AUTH_BOXYHQ_INTERNAL_URL`. Older images ignore it and keep calling the public URL, so sign-in would fail.

If you connect a SCIM directory, let `/api/scim/*` through the proxy. Your identity provider's servers call it and can't pass the login. Polis checks their bearer token.
