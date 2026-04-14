# GitHub OAuth App Setup

## 1. Create the OAuth App

1. Go to **github.com → Settings → Developer settings → OAuth Apps**
2. Click **New OAuth App**
3. Fill in:
   - **Application name:** `Dev Dashboard (local)` (or whatever you like)
   - **Homepage URL:** `http://localhost:3000`
   - **Authorization callback URL:** `http://localhost:3000/auth/github/callback`
4. Click **Register application**
5. On the app page:
   - Copy the **Client ID**
   - Click **Generate a new client secret** and copy it immediately

## 2. Add credentials to Rails

Run:

```bash
EDITOR="vim" bin/rails credentials:edit
```

Add the following block:

```yaml
github:
  client_id: YOUR_CLIENT_ID
  client_secret: YOUR_CLIENT_SECRET
```

Save and close. The file is encrypted and safe to commit.

## 3. Restart the server

```bash
touch tmp/restart.txt
```

Or restart `bin/dev`. The dev bypass will no longer activate since
credentials are now present — you'll see the "Sign in with GitHub"
login page.

## 4. Production (Fly.io)

Create a **second** OAuth App for production:
- **Homepage URL:** `https://your-app.fly.dev`
- **Callback URL:** `https://your-app.fly.dev/auth/github/callback`

Set production credentials:

```bash
EDITOR="vim" bin/rails credentials:edit --environment production
```

Or use Fly.io secrets:

```bash
fly secrets set GITHUB_CLIENT_ID=xxx GITHUB_CLIENT_SECRET=xxx
```

(Requires updating the initializer to read from ENV as fallback.)

## Access Control

Only GitHub users listed in `config/initializers/allowed_users.rb` can log in:

```ruby
ALLOWED_GITHUB_USERS = %w[g-pavlik].freeze
```

Edit this file to add or remove users.
