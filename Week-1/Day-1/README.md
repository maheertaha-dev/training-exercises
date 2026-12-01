# Week 1 — Day 1: HTTP with curl

Goal: call two real APIs with `curl` (a GET, a POST with a JSON body, and a request that fails), read
the status codes and headers, then explain what the server does when the app calls one of its endpoints.

All requests were run on 2026-12-01 with `curl -i` (`-i` prints the response headers with the body).

---

## Part 1 — GitHub REST API

### 1. GET: read a repository

```bash
curl -i \
  -H "Accept: application/vnd.github+json" \
  -H "X-GitHub-Api-Version: 2022-11-28" \
  https://api.github.com/repos/maheertaha-dev/training-exercises
```

```http
HTTP/2 200
content-type: application/json; charset=utf-8
cache-control: public, max-age=60, s-maxage=60
etag: W/"b13b38c4c15687c884efa10fbe0e4aac9a984366e717f14b35cd8c7c8144e646"
last-modified: Tue, 01 Dec 2026 06:44:37 GMT
x-github-api-version-selected: 2022-11-28
x-ratelimit-limit: 60
x-ratelimit-remaining: 57
x-ratelimit-used: 3
x-ratelimit-resource: core
x-ratelimit-reset: 1796109983
x-github-request-id: CAB2:3E0A5F:BED5AD:12783C4:6B0E6DD8

{
  "id": 1478918194,
  "name": "training-exercises",
  "full_name": "maheertaha-dev/training-exercises",
  "private": false,
  ...
}
```

**Status `200 OK`**: the repository exists and is public, so no login is needed to read it.

| Header | Why it matters |
| --- | --- |
| `content-type: application/json` | Tells the client to parse the body as JSON. |
| `cache-control: public, max-age=60` | Any cache (browser, CDN) may reuse this response for 60 s. |
| `etag` / `last-modified` | Version stamps for the response. A client can send `If-None-Match: <etag>` next time and get a bodyless `304 Not Modified` if nothing changed, which saves bandwidth and rate limit. |
| `x-ratelimit-*` | An anonymous client gets **60 requests/hour**. `remaining` counts down and `reset` is the Unix time when the quota refills. A real client should watch these. |
| `x-github-api-version-selected` | Confirms which API version answered, because the request pinned one with `X-GitHub-Api-Version`. |
| `x-github-request-id` | The ID to quote when reporting a problem to GitHub, because it finds this exact request in their logs. |

### 2. POST with a JSON body: render Markdown

```bash
curl -i -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Content-Type: application/json" \
  https://api.github.com/markdown \
  -d '{"text":"Hello **world** from `curl`","mode":"markdown"}'
```

```http
HTTP/2 200
content-type: text/html;charset=utf-8
content-length: 59
x-commonmarker-version: 0.23.13
x-ratelimit-remaining: 58

<p>Hello <strong>world</strong> from <code>curl</code></p>
```

**Status `200 OK`**: this POST doesn't create anything. The server only transforms the body, so it
returns 200 rather than `201 Created`.

| Header | Why it matters |
| --- | --- |
| `Content-Type: application/json` (request) | Tells GitHub how to parse what was sent. Without it the server can't read the JSON body reliably. |
| `content-type: text/html` (response) | The request was JSON, but the response is HTML. The request and response content types don't have to match. |
| `content-length: 59` | Body size in bytes, so the client knows where the response ends. |
| `x-commonmarker-version` | A server-specific header naming the Markdown engine that rendered the text. Useful when output differs between environments. |

### 3. Failing request: create a repo without logging in

```bash
curl -i -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Content-Type: application/json" \
  https://api.github.com/user/repos \
  -d '{"name":"should-not-exist"}'
```

```http
HTTP/2 401
content-type: application/json; charset=utf-8
x-ratelimit-remaining: 56

{
  "message": "Requires authentication",
  "documentation_url": "https://docs.github.com/rest",
  "status": "401"
}
```

**Status `401 Unauthorized`**: the request had no `Authorization: Bearer <token>` header, so GitHub
doesn't know who is asking and can't create a repo for anyone.

- **401 vs 403**: 401 means "I don't know who you are". 403 means "I know who you are, but you're not
  allowed". With a valid token that lacked the `repo` scope, this request would return 403.
- The error body is still JSON (`message` plus a docs link), so a client can show a useful message.
- `x-ratelimit-remaining` still went down. **Failed requests count against the quota too.**

---

## Part 2 — Carforce API (our project's Rails backend)

Base URL: `https://prelivev2-dubizzle-cars.empgautos.com` (pre-live environment).

### 1. GET: public tenant details (no login needed)

```bash
curl -i https://prelivev2-dubizzle-cars.empgautos.com/current/public_details
```

```http
HTTP/2 200
content-type: application/json; charset=utf-8
vary: Accept,Origin,Accept-Encoding
etag: W/"e5cdc4a90ef285be41d6e6df43c18a6d"
cache-control: max-age=0, private, must-revalidate
x-request-id: 861231cf-0d76-48c6-b4ff-c164897385dc
x-runtime: 0.022929
cf-cache-status: DYNAMIC
server: cloudflare

{"success":true,"tenant":{"id":4,"name":"Dubizzle Cars","domain":"empgautos.com","cities":[{"id":10,"name":"Abu Dhabi"}, ...]}, ...}
```

**Status `200 OK`**: this is one of the few endpoints that skips the login check
(`skip_before_action :authenticate_user!`). The login screen needs the tenant's logo and settings
before anyone has signed in. The tenant is picked from the **domain** of the URL, so no ID is sent.

| Header | Why it matters |
| --- | --- |
| `cache-control: max-age=0, private, must-revalidate` | Rails' default. Shared caches must not store the response, and the browser must check with the server again every time. Compare GitHub's `public, max-age=60`. |
| `etag` | Rails computes a hash of the body, so a repeat request with `If-None-Match` can get `304`. |
| `x-request-id` | A unique ID that Rails tags every log line with. Give it to a backend dev to find this request in the logs. |
| `x-runtime` | Seconds Rails spent on the request (23 ms). Network time is not included. |
| `server: cloudflare`, `cf-cache-status: DYNAMIC` | The request passed through Cloudflare first, which didn't cache it because it's an API response. |
| `success: true` in the body | Carforce's own convention: the frontend checks `success` in addition to the status code. |

### 2. POST with a JSON body: sign in (wrong password on purpose)

```bash
curl -i -X POST \
  -H "Content-Type: application/json" \
  -H "Accept: application/json" \
  https://prelivev2-dubizzle-cars.empgautos.com/auth/sign_in \
  -d '{"email":"curl-exercise@example.com","password":"wrong-password"}'
```

```http
HTTP/2 401
content-type: application/json; charset=utf-8
vary: Accept,Origin,Accept-Encoding
cache-control: no-cache
x-request-id: 399b9b89-ff8c-4f02-845c-be41f42120db
x-runtime: 0.023337

{"success":false,"errors":["Invalid login credentials. Please try again."]}
```

**Status `401 Unauthorized`**: the JSON body was parsed (the server read the email and password),
but the credentials are wrong. I used fake credentials on purpose, so no real account was used
and nothing was written to the pre-live database.

- `Content-Type: application/json` is what makes Rails parse the body into `params[:email]` and
  `params[:password]`.
- The message doesn't say whether the email exists or only the password was wrong. That prevents
  checking which emails have accounts.
- With valid credentials the response is `200` and carries the tokens in **response headers**
  (`Authorization: Bearer …`, `Refresh-Token`), not only in the body. The frontend saves them in
  cookies and sends them on every later request.
- `x-runtime` is about 10x the GET's, because checking a password hash (bcrypt) is deliberately slow.

### 3. Failing request: a protected endpoint without a token

```bash
curl -i https://prelivev2-dubizzle-cars.empgautos.com/api/crm/banks
```

```http
HTTP/2 401
content-type: application/json; charset=utf-8
cache-control: no-cache
x-request-id: fe5e0ae9-7379-4f5a-85c9-d5f1a318cc56
x-runtime: 0.002246

{"errors":["You need to sign in or sign up before continuing."]}
```

**Status `401 Unauthorized`**: every `/api/...` controller requires a logged-in user. There was no
`Authorization` header, so the request was stopped by the very first filter.

- `x-runtime: 0.002246`, about **2 ms**: the request never reached a database query or the
  controller action, because it was rejected first. Compare it with the 23 ms requests above.
- The error shape is `{"errors": [...]}` without `success`, unlike the sign-in error. Different
  layers (the Devise auth gem vs. our own controllers) format errors differently, which is why the
  frontend's `getErrorString` reads `error`, `errors` and `message`.

### Bonus: the CORS preflight a browser sends first

```bash
curl -i -X OPTIONS \
  -H "Origin: https://example.com" \
  -H "Access-Control-Request-Method: GET" \
  -H "Access-Control-Request-Headers: authorization" \
  https://prelivev2-dubizzle-cars.empgautos.com/api/crm/banks
```

```http
HTTP/2 200
access-control-allow-origin: *
access-control-allow-methods: GET, POST, OPTIONS, DELETE, PUT
access-control-allow-headers: authorization
access-control-expose-headers: access-token, expiry, token-type, uid, client, Authorization, Refresh-Token
access-control-max-age: 7200
```

The browser asks first: "may a page from another origin send a GET with an `authorization`
header?" `Rack::Cors` answers yes. Without `access-control-expose-headers`, JavaScript could not
read the `Authorization` / `Refresh-Token` headers that sign-in returns. `max-age: 7200` lets the
browser skip asking again for 2 hours.

---

## Part 3 — What happens on the server when the app calls an endpoint

Example: the CRM leads page in the admin web app loads its table with
`GET /api/crm/crm_leads?page=1&f[status.slug][]=new`.

**1. The browser sends the request.** The React app builds the call with `axios`. It adds the
`authorization: Bearer <JWT>` and `refresh-token` headers, which it takes from cookies set at login.
The API is on a different origin from the web app, so the browser may first send an `OPTIONS`
*preflight* request to ask whether this cross-origin call is allowed.

**2. Load balancer → Puma.** The request reaches a **Puma** server process. Puma runs several worker
processes (`WEB_CONCURRENCY`, default 2), each with a pool of threads (`RAILS_MAX_THREADS`, default 5),
so one server handles about 10 requests at once. A free thread picks this one up.

**3. Rack middleware.** Before Rails code runs, the request passes through a stack of middleware. The
key one here is **`Rack::Cors`**: it answers the preflight and adds `Access-Control-Allow-Origin`
and `Access-Control-Expose-Headers` (`authorization`, `refresh-token`, …) so the browser lets the app
read the response. Other middleware parses the query string and JSON body into `params`, logs the
request, and catches crashes.

**4. Routing.** `config/routes.rb` maps `GET /api/crm/crm_leads` to
`Api::Crm::CrmLeadsController#index`. If no route matches, the server returns 404 here.

**5. Controller filters (`before_action`), in order.** `CrmLeadsController` inherits from
`CrmApiController`, which inherits from `Api::ApiController`. The filters run one after another, and
any of them can stop the request early:

- **Authentication** (`authenticate_user!`): decodes the JWT from `Authorization` and checks that it is
  an access token. It then looks up the session (`UserAuth` by its `jti`) and makes sure it hasn't
  expired. If any check fails, the server **stops here with `401`**. Otherwise `current_user` is set.
- **Tenant** (`set_current_tenant_manually`): finds which tenant (dubizzle, olx, …) owns the
  request's domain. From then on every database query is automatically limited to that tenant's rows.
  If no tenant matches, the server returns **404**.
- **Time zone and locale** (`around_action`): the whole request runs in the tenant country's time
  zone and in the requested language, so dates and labels come out right.
- **Authorization** (CanCanCan `load_and_authorize_resource`): checks that the user's role allows
  `index` on `CrmLead`. If not, `CanCan::AccessDenied` is rescued into **`403 {success:false, error}`**.
- **Params clean-up** (`sanitize_search_params` etc.): turns the URL filters (`f[...]`, `s[...]`,
  `q[...]`) into a safe search query.

**6. The action runs.** `index` builds an **Elasticsearch** query through Searchkick from the filters,
paging and sort order. Then:

- Elasticsearch returns the matching lead IDs plus the total count, and optional aggregations
  (per-status counts for the tabs).
- Rails loads the full records from **PostgreSQL** through ActiveRecord, already limited to the tenant.
- Extra lookups fill in the dropdown data the page needs: call outcomes, statuses, services, and
  any lead still pending for the user.

**7. Serialization.** Each lead is turned into JSON by a serializer. Columns the user isn't allowed
to see come back as the string `"Restricted"`. `permitted_meta` tells the frontend which table
columns to show.

**8. Response.** The action renders
`{ crm_leads: [...], pagination: {...}, permitted_meta: {...}, success: true, message: "..." }` with
`200 OK`. On the way out:

- `set_jwt_response_headers` echoes the `Authorization` and `Refresh-Token` headers.
- `Rack::Cors` adds its headers.
- Rails sets `Content-Type: application/json`.

Puma writes the bytes back, and the thread is free again.

**9. Back in the browser.** `axios` resolves the promise and the Redux thunk stores the list and the
pagination. `DataTable` renders the rows. On a `401`, a response interceptor tries to refresh the
token once and then repeats the request.

**Failure map.** Each failure returns a different status, which is why the frontend can react to
each one differently:

| Where it fails | Status |
| --- | --- |
| Bad or expired token | 401 |
| Unknown tenant domain | 404 |
| Role not allowed | 403 |
| Record not found | 404 |
| Unhandled exception | 500 |
