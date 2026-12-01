# Week 1 - Day 1: curl

## GitHub API

### GET

```bash
curl -i https://api.github.com/repos/maheertaha-dev/training-exercises
```

```
HTTP/2 200
content-type: application/json; charset=utf-8
cache-control: public, max-age=60, s-maxage=60
etag: W/"b13b38c4c15687c884efa10fbe0e4aac9a984366e717f14b35cd8c7c8144e646"
x-ratelimit-limit: 60
x-ratelimit-remaining: 57
```

200 because the repo is public, so no token is needed.

- `content-type` - the body is JSON.
- `cache-control` - the response can be cached for 60 seconds.
- `etag` - version of the response. Sending it back in `If-None-Match` gets a 304 if nothing changed.
- `x-ratelimit-*` - without a token you get 60 requests per hour. This shows how many are left.

### POST

```bash
curl -i -X POST https://api.github.com/markdown \
  -H "Content-Type: application/json" \
  -d '{"text":"Hello **world**"}'
```

```
HTTP/2 200
content-type: text/html;charset=utf-8

<p>Hello <strong>world</strong></p>
```

200 and not 201 because nothing is created, it just converts the markdown to HTML.

- `Content-Type: application/json` (request) - tells the server the body is JSON.
- `content-type: text/html` (response) - the response is HTML, it doesn't have to match the request.

### Failing request

```bash
curl -i -X POST https://api.github.com/user/repos \
  -H "Content-Type: application/json" \
  -d '{"name":"test"}'
```

```
HTTP/2 401
x-ratelimit-remaining: 56

{"message": "Requires authentication", "status": "401"}
```

401 because I didn't send a token, so GitHub doesn't know who I am. With a token that doesn't have permission it would be 403. The failed request still counted against the rate limit.

## Carforce API

### GET

```bash
curl -i https://prelivev2-dubizzle-cars.empgautos.com/current/public_details
```

```
HTTP/2 200
content-type: application/json; charset=utf-8
cache-control: max-age=0, private, must-revalidate
x-request-id: 861231cf-0d76-48c6-b4ff-c164897385dc
x-runtime: 0.022929

{"success":true,"tenant":{"id":4,"name":"Dubizzle Cars", ...}}
```

200 because this endpoint doesn't need login. The login page uses it to load the logo and settings. The tenant is picked from the domain.

- `x-request-id` - used to find this request in the server logs.
- `x-runtime` - how long Rails took (23ms).
- `cache-control` - not cached, browser checks with the server every time.

### POST

```bash
curl -i -X POST https://prelivev2-dubizzle-cars.empgautos.com/auth/sign_in \
  -H "Content-Type: application/json" \
  -d '{"email":"test@example.com","password":"wrong"}'
```

```
HTTP/2 401
content-type: application/json; charset=utf-8

{"success":false,"errors":["Invalid login credentials. Please try again."]}
```

I used a wrong password on purpose. The body was read fine, but the login failed so it's 401. On a successful login the tokens come back in the `Authorization` and `Refresh-Token` response headers.

### Failing request

```bash
curl -i https://prelivev2-dubizzle-cars.empgautos.com/api/crm/banks
```

```
HTTP/2 401
x-runtime: 0.002246

{"errors":["You need to sign in or sign up before continuing."]}
```

401 because there's no token. `x-runtime` is only 2ms, so the request was stopped before it reached the database.

## What happens on the server

Example: the CRM leads page calls `GET /api/crm/crm_leads`.

1. The frontend sends the request with the `authorization` and `refresh-token` headers from the cookies.
2. The request goes through Cloudflare to Puma, the Rails server. Puma gives it to a free thread.
3. Middleware runs first. Rack::Cors adds the CORS headers, and the params are parsed.
4. The router matches the URL to `CrmLeadsController#index`.
5. The before_actions run:
   - check the token and set `current_user` (401 if invalid)
   - find the tenant from the domain (404 if not found)
   - set the time zone and language for the tenant
   - check the user's role is allowed to see leads (403 if not)
6. The action runs. It searches Elasticsearch with the filters, then loads the leads from Postgres.
7. The leads are converted to JSON. Fields the user isn't allowed to see come back as "Restricted".
8. Rails sends back `{ crm_leads, pagination, permitted_meta, success: true }` with status 200.
9. The frontend saves the data in redux and shows it in the table.
