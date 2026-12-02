# Deploying ResiliCare

ResiliCare consists of three components:

1. **Supabase** — Postgres database, Auth, and Storage (`supabase/migrations/`).
2. **Backend API** — FastAPI + LightGBM triage engine (`src.main:app`, containerized via `Dockerfile`).
3. **Frontend** — Vite + React SPA (`frontend/`, deployable via Docker/Nginx or Vercel).

---

## 1. Set up Supabase (new or restarted project)

1. Create a Supabase project in the Supabase Dashboard.
2. Under **Authentication -> Signing Keys / JWT**, ensure asymmetric JWT signing keys (**ES256** or **RS256**) are active so `SUPABASE_JWKS_URL` (`https://<project-ref>.supabase.co/auth/v1/.well-known/jwks.json`) returns public keys (`src/integrations/supabase_auth.py` verifies `RS256`/`ES256` tokens).
3. Push the 11 SQL migrations in `supabase/migrations/`:
   ```bash
   supabase login
   supabase link --project-ref <your-project-ref>
   supabase db push
   ```
4. *(Optional, only if using profile-image uploads)* Create a private Storage bucket named `profile-images` in the Supabase Dashboard.
5. *(Optional, for non-production demos only)* Seed the synthetic 4-hospital dataset and demo accounts after setting `.env` (`SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, and `RESILICARE_DEMO_PASSWORD`):
   ```bash
   .venv/bin/python scripts/seed_prototype_dataset.py --apply
   .venv/bin/python scripts/provision_demo_auth_users.py --apply
   ```

---

## 2. Configure environment files

Update `.env` (backend) and `frontend/.env` (frontend) with your Supabase project's values:

- `.env`:
  - `APP_ENV=production` (or `development` for local compose)
  - `DATABASE_URL=postgresql+asyncpg://postgres.<ref>:<password>@aws-0-<region>.pooler.supabase.com:5432/postgres` (port `6543` transaction pooler is also supported automatically)
  - `SUPABASE_URL=https://<ref>.supabase.co`
  - `SUPABASE_ANON_KEY=<anon-or-publishable-key>`
  - `SUPABASE_SERVICE_ROLE_KEY=<service-role-or-secret-key>`
  - `SUPABASE_JWKS_URL=https://<ref>.supabase.co/auth/v1/.well-known/jwks.json`
  - `CORS_ORIGINS=https://<your-vercel-domain>` (or `http://localhost:3000,http://127.0.0.1:3000` locally)
- `frontend/.env` (for local Vite dev):
  - `VITE_API_URL=http://127.0.0.1:8000`
  - `VITE_SUPABASE_URL=https://<ref>.supabase.co`
  - `VITE_SUPABASE_ANON_KEY=<anon-or-publishable-key>`

---

## 3. Run anywhere with Docker Compose

Start Docker Desktop (or Docker Engine), ensure `.env` is configured, and run:

```bash
docker compose up --build
```

- Frontend: `http://localhost:3000`
- Backend healthcheck: `http://localhost:8000/health`

To include the optional Whisper/PyTorch audio kiosk pipeline (`--extra nlp`), build with:

```bash
INSTALL_NLP=true docker compose up --build
```

*(Note: `compose.yaml` reads `SUPABASE_URL` and `SUPABASE_ANON_KEY` from `.env` automatically as defaults for `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`, or you can override `VITE_API_URL` in the shell.)*

---

## 4. Deploy Backend to Azure Container Apps

1. Log in to Azure and create a resource group + Container Apps environment:
   ```bash
   az login
   az group create --name resilicare-rg --location centralindia
   ```
2. Build and deploy directly from the root `Dockerfile`:
   ```bash
   az containerapp up \
     --name resilicare-api \
     --resource-group resilicare-rg \
     --source . \
     --ingress external \
     --target-port 8000
   ```
3. Configure secrets/environment variables and set at least `1.0` GiB RAM (and optionally `--min-replicas 1` to avoid cold starts):
   ```bash
   az containerapp update \
     --name resilicare-api \
     --resource-group resilicare-rg \
     --cpu 0.5 --memory 1.0Gi \
     --min-replicas 1 \
     --set-env-vars \
       APP_ENV=production \
       DATABASE_URL="<your-asyncpg-url>" \
       SUPABASE_URL="https://<ref>.supabase.co" \
       SUPABASE_ANON_KEY="<key>" \
       SUPABASE_SERVICE_ROLE_KEY="<key>" \
       SUPABASE_JWT_AUDIENCE="authenticated" \
       SUPABASE_JWKS_URL="https://<ref>.supabase.co/auth/v1/.well-known/jwks.json" \
       CORS_ORIGINS="https://<your-vercel-app>.vercel.app"
   ```
   *(If deploying with `INSTALL_NLP=true`, increase memory to `2.0Gi`–`4.0Gi`.)*

---

## 5. Deploy Frontend to Vercel

`frontend/vercel.json` is configured with an SPA rewrite so React Router routes (`/doctor`, `/patient`, `/admin`) work on refresh.

1. Import the repository in Vercel (or run `npx vercel --cwd frontend`).
2. Set **Root Directory** to `frontend`.
3. Add **Environment Variables** in Vercel (needed at build time):
   - `VITE_API_URL` = `https://<your-azure-container-app-fqdn>`
   - `VITE_SUPABASE_URL` = `https://<ref>.supabase.co`
   - `VITE_SUPABASE_ANON_KEY` = `<anon-or-publishable-key>`
4. Deploy, then ensure the resulting `https://<your-app>.vercel.app` URL is listed in the backend's `CORS_ORIGINS` (and in Supabase Auth **Redirect URLs**).
